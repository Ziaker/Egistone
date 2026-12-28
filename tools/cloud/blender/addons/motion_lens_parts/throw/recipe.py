"""Receita de lançamento: o movimento separado de onde ele começa e de onde ele acaba, para tocar a partir de qualquer gesto.

A receita guarda curvas curtas (progresso, desvio da rota, giro, inclinação, tamanho, esticão, curvatura) para a carta
solta parada (`calmo`) e para o puxão de força máxima (`forte`). No meio, as duas se misturam pela força. O que a carta
trazia da mão (lugar, velocidade, rotação, giro, tamanho e forma) entra inteiro no instante de soltar e se desfaz aos
poucos. O formato do JSON está em `docs/RECEITA.md`; o leitor do jogo, `godot/ml_lancamento.gd`, faz as mesmas contas.
"""
from __future__ import annotations

import copy
from dataclasses import dataclass, field
from functools import cached_property
import json
import math
from typing import Any, Iterable

import numpy as np

from .camera import Camera, Y_TO_Z, camera_from_dict
from .gestures import FULL_FLICK, SLOWEST_FRAME
from .mathx import (
    norm, quat_align, quat_axis, quat_conj, quat_exp, quat_from_matrix, quat_log, quat_mul, quat_to_matrix, smoothstep, split_card, unit,
    wrap_deg,
)
from .track import MotionTrack, read_json


RECIPE_FORMAT = "motion-lens.lancamento"
RECIPE_VERSION = 1

# Vão de 0 a 1. Só a forma conta: o fim é sempre levado a 1, e por isso a pose final é exata em qualquer receita
PROGRESS = ("progresso", "distancia", "giro", "virada")
# Saem de 0 e voltam a 0: quanto a carta se afasta do caminho mais simples
BUMPS = ("desvio_x", "desvio_y", "inclina_x", "inclina_y", "tamanho", "esticao", "curvatura")
CURVES = PROGRESS + BUMPS
# Inclinação zero na primeira chave mantém a velocidade da mão; na última, entrega a carta na velocidade da queda
SMOOTH_START = ("progresso", "desvio_x", "desvio_y", "giro", "virada", "inclina_x", "inclina_y")
SMOOTH_END = ("progresso", "distancia", "desvio_x", "desvio_y")
FADES = ("velocidade", "giro", "inclinacao", "esticao", "curvatura")

LEAVE_PEAK = 0.15              # quanto a velocidade da mão ainda leva a carta: o maior valor de u·(1-u)², arredondado como no jogo
PACE_STEP = 0.01               # fração do voo, para cada lado, em que o ritmo e o sentido da rota são medidos
ROUTE_CHECKS = 32              # em quantos trechos a rota é conferida contra a borda da tela

# Como o jogo mede a carta na mão (card.gd, follow; main.gd, _carry)
HAND_RATE = 40.0               # 1/s: filtro que tira o tremor de um quadro só
HAND_TOP_PX_S = 6000.0
HAND_TOP_SPIN = 12.0           # rad/s
HAND_SHAPE = 0.22              # esticão e curvatura da carta na mão, no puxão de força máxima


# ---------------------------------------------------------------------- início

@dataclass
class Start:
    """A carta no instante de soltar: é tudo que o jogo entrega à receita. Mundo do Blender, Z para cima."""

    pos: np.ndarray                                                    # (3,) m
    rot: np.ndarray                                                    # (4,) quaternion w, x, y, z
    size: float = 1.0                                                  # escala no mundo
    vel: np.ndarray = field(default_factory=lambda: np.zeros(2))       # px/s na tela
    spin: np.ndarray = field(default_factory=lambda: np.zeros(3))      # rad/s, nos eixos da carta
    corpo: np.ndarray = field(default_factory=lambda: np.ones(2))      # esticão em X e Y
    bend: float = 0.0
    flick: np.ndarray = field(default_factory=lambda: np.zeros(2))     # puxão na tela: direção e força, de 0 a 1
    camera: Camera | None = None                                       # None = a da receita

    @classmethod
    def from_track(cls, track: MotionTrack) -> "Start":
        """O estado no fim do arraste de uma gravação, com a velocidade e o giro medidos como o jogo mede."""
        if not track.has_gesture or track.camera is None:
            raise ValueError(f"{track.name}: para tirar o inicio, a trilha precisa do arraste e da camera")
        n = track.cut
        dt = np.diff(track.t[:n])
        moves = np.diff(np.asarray(track.px)[:n], axis=0) / dt[:, None]
        moves *= np.minimum(1.0, HAND_TOP_PX_S / np.maximum(norm(moves), 1e-9))[:, None]
        # O jogo lê só o giro, em torno do eixo da câmera; a inclinação que ainda assentava na mão ele não continua
        seen = np.swapaxes(track.camera.basis, -1, -2) @ track.rot
        rolled = np.degrees(np.arctan2(seen[:n, 1, 0], seen[:n, 1, 1]))
        turns = np.clip(np.radians(wrap_deg(np.diff(rolled))) / dt, -HAND_TOP_SPIN, HAND_TOP_SPIN)
        vel, twirl = np.zeros(2), 0.0
        for move, turn, h in zip(moves, turns, dt):
            w = 1.0 - math.exp(-min(h, SLOWEST_FRAME) * HAND_RATE)
            vel += (move - vel) * w
            twirl += (turn - twirl) * w
        corpo = np.diagonal(track.plane_stretch[n - 1]).copy()
        bend = 0.0 if track.bend is None else float(track.bend[n - 1])
        flick = track.meta.get("flick")
        if flick is None and (abs(corpo[1] - 1.0) > 1e-6 or abs(bend) > 1e-6):
            # Gravação antiga não traz o puxão, mas o jogo estica e enverga a carta na mão na proporção dele
            force, up = (corpo[1] - 1.0) / HAND_SHAPE, bend / HAND_SHAPE
            flick = (math.copysign(math.sqrt(max(force * force - up * up, 0.0)), vel[0]), -up)
        elif flick is None:
            flick = vel / max(FULL_FLICK, float(norm(vel)))
        return cls(
            pos=track.pos[n - 1].copy(), rot=track.quats[n - 1].copy(), size=float(track.size[n - 1]), vel=vel, spin=np.array([0.0, 0.0, twirl]),
            corpo=corpo, bend=bend, flick=np.array(flick, dtype=np.float64), camera=track.camera.at_sample(n - 1),
        )


# ---------------------------------------------------------------------- receita

class Recipe:
    """O JSON da receita, em `data`, exatamente como no arquivo."""

    def __init__(self, data: dict[str, Any]) -> None:
        self.data = data

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> "Recipe":
        found = data.get("formato") if isinstance(data, dict) else type(data).__name__
        if found != RECIPE_FORMAT:
            raise ValueError(f"Nao e uma receita de lancamento: formato {found!r}, esperado {RECIPE_FORMAT!r}")
        if not isinstance(data.get("versao", 0), int):
            raise ValueError(f"versao: precisa de um numero inteiro (esta {data['versao']!r})")
        if data.get("versao", 0) > RECIPE_VERSION:
            raise ValueError(f"Receita versao {data['versao']}; este Motion Lens le ate a {RECIPE_VERSION}")
        return cls(copy.deepcopy(data))

    @classmethod
    def load(cls, path: str) -> "Recipe":
        """Lê e confere. Receita com problema é erro na hora, com a lista do que arrumar."""
        recipe = cls.from_dict(read_json(path))
        problems = check(recipe)
        if problems:
            raise ValueError(f"{path}: " + "; ".join(problems))
        return recipe

    def to_dict(self) -> dict[str, Any]:
        return copy.deepcopy(self.data)

    def copy(self) -> "Recipe":
        return Recipe(self.to_dict())

    def save(self, path: str) -> str:
        with open(path, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(_pretty(self.data) + "\n")
        return path

    @property
    def name(self) -> str:
        return str(self.data.get("nome", "Lancamento"))

    def pair(self, slot: int, name: str) -> tuple[list, list]:
        """As curvas `calmo` e `forte`. A que falta em `forte` é a mesma do `calmo`."""
        item = self.data["slots"][slot]
        calm = item["calmo"][name]
        return calm, item.get("forte", {}).get(name, calm)

    @property
    def _turn(self) -> np.ndarray:
        """Do mundo da receita para o do Blender."""
        return Y_TO_Z if str(self.data["cena"].get("eixo_vertical", "Y")).upper() == "Y" else np.eye(3)

    @cached_property
    def camera(self) -> Camera:
        scene = self.data["cena"]
        return camera_from_dict(scene["camera"], tuple(int(v) for v in scene["tela"]), self._turn is Y_TO_Z)

    def goal(self, slot: int) -> tuple[np.ndarray, np.ndarray]:
        """Pose exata do slot: posição e matriz, no mundo do Blender."""
        item, turn = self.data["cena"]["slots"][slot], self._turn
        return turn @ np.array(item["pos"], dtype=np.float64), turn @ np.array(item["base"], dtype=np.float64).reshape(3, 3).T


def _pretty(value: Any, depth: int = 0) -> str:
    """JSON para gente ler: cada curva em uma linha."""
    items = value.values() if isinstance(value, dict) else value if isinstance(value, list) else ()
    if not any(isinstance(v, dict) or (isinstance(value, dict) and isinstance(v, list)) for v in items):
        return json.dumps(value, ensure_ascii=False)
    pad, end = " " * (depth + 1), "\n" + " " * depth
    if isinstance(value, dict):
        return "{\n" + ",\n".join(f"{pad}{json.dumps(k, ensure_ascii=False)}: {_pretty(v, depth + 1)}" for k, v in value.items()) + end + "}"
    return "[\n" + ",\n".join(pad + _pretty(v, depth + 1) for v in value) + end + "]"


# ---------------------------------------------------------------------- curvas

def curve_at(keys, u) -> np.ndarray:
    """Valor de uma curva `[[u, valor, inclinacao_antes, inclinacao_depois], ...]`: cúbica de Hermite entre as chaves."""
    k = np.asarray(keys, dtype=np.float64)
    u = np.asarray(u, dtype=np.float64)
    i = np.clip(np.searchsorted(k[:, 0], u, side="right") - 1, 0, len(k) - 2)
    a, b = k[i], k[i + 1]
    h = b[..., 0] - a[..., 0]
    x = np.clip((u - a[..., 0]) / h, 0.0, 1.0)
    y = 1.0 - x
    return a[..., 1] * (1.0 + 2.0 * x) * y * y + a[..., 3] * h * x * y * y + b[..., 1] * x * x * (3.0 - 2.0 * x) - b[..., 2] * h * x * x * y


def leave(u, window: float) -> np.ndarray:
    """Quanto anda quem sai com velocidade 1 e para, sem tranco, em `window`."""
    x = np.clip(np.asarray(u, dtype=np.float64) / window, 0.0, 1.0)
    return window * x * (1.0 - x) ** 2


def reach(u) -> np.ndarray:
    """Quanto ainda falta andar para quem chega em 1 com velocidade 1."""
    return u * u * (u - 1.0)


def melt(u, window: float) -> np.ndarray:
    """De 1 a 0 em `window`, liso nas duas pontas."""
    return 1.0 - smoothstep(0.0, window, u)


# ---------------------------------------------------------------------- tocar

@dataclass
class Pose:
    """A carta em cada instante pedido. `base` já traz o tamanho e o esticão da rota; `corpo` é o que vai por dentro."""

    pos: np.ndarray            # (N, 3)
    quat: np.ndarray           # (N, 4)
    base: np.ndarray           # (N, 3, 3)
    corpo: np.ndarray          # (N, 2)
    bend: np.ndarray           # (N,)


class Flight:
    """Um lançamento pronto para tocar: receita, slot e início combinados. `at(t)` dá a pose em qualquer instante."""

    def __init__(self, recipe: Recipe, slot: int, start: Start) -> None:
        data = recipe.data
        self.recipe, self.slot, self.start = recipe, slot, start
        self.camera = cam = start.camera or recipe.camera
        self.end_pos, self.end_base = recipe.goal(slot)
        self.fades, self.land = data["inicio"], data["pouso"]
        self.flight_s = float(data["voo_s"])
        self.fall_s, self.settle_s = float(self.land["queda_s"]), float(self.land["assenta_s"])

        # O gesto escolhe a força, o lado e as voltas
        flick, rule = np.asarray(start.flick, dtype=np.float64), data["lado"]
        self.force = min(float(norm(flick)), 1.0)
        self.side = math.copysign(1.0, flick[0]) if abs(flick[0]) > rule["gesto_minimo"] else float(rule["por_slot"][slot])
        self.turns = [count for least, count in data["voltas"] if self.force >= least][-1]

        # Pontas da rota: lugar na tela, distância da câmera e a velocidade de cada uma, por voo inteiro
        self.enter = self.end_pos + np.array([0.0, 0.0, float(self.land["altura_m"])])
        fall = np.array([0.0, 0.0, -float(self.land["altura_m"]) / self.fall_s])
        px, depth = cam.project(np.stack((start.pos, self.enter, self.enter + fall * 1e-3)))
        self.p0, self.p1, self.d0, self.d1 = px[0], px[1], depth[0], depth[1]
        self.v0 = np.asarray(start.vel, dtype=np.float64) * self.flight_s
        self.v1, self.sink = (px[2] - px[1]) * 1e3 * self.flight_s, (depth[2] - depth[1]) * 1e3 * self.flight_s

        rot, size, _stretch = split_card(self.end_base[None])
        self.q0, self.q1 = unit(start.rot), quat_from_matrix(rot[0])
        self.spin = np.asarray(start.spin, dtype=np.float64) * self.flight_s
        self.seen0, self.seen1 = float(start.size) / self.d0, float(size[0]) / self.d1
        # A carta sai com o valor para o jogador e chega de costas: até a virada, o destino é a pose do slot vista do outro lado
        face = quat_mul(self.q1, quat_axis([0.0, 1.0, 0.0], -180.0 * self.side))
        self.to_face = quat_log(quat_mul(quat_conj(self.q0), face))
        self.room = self.fit_screen()

    @property
    def duration(self) -> float:
        """Do instante de soltar até a carta parar de se mexer."""
        return self.flight_s + self.fall_s + self.settle_s

    def curve(self, name: str, u) -> np.ndarray:
        calm, strong = self.recipe.pair(self.slot, name)
        out = curve_at(calm, u)
        if strong is not calm:
            out = out + (curve_at(strong, u) - out) * self.force
        if name in PROGRESS:
            out = out / (calm[-1][1] + (strong[-1][1] - calm[-1][1]) * self.force)
        return out

    def loop_space(self) -> float:
        """Até onde a volta pode abrir, em px, pela conta do jogo: o espaço no meio do caminho, com folga, e um mínimo."""
        edge = self.recipe.data["borda"]
        push = LEAVE_PEAK * self.fades["velocidade"] * max(self.side * self.v0[0], 0.0)
        free = edge["limite_px"] - self.side * 0.5 * (self.p0[0] + self.p1[0] - self.camera.screen[0]) - push
        return max(free / edge["folga"][self.slot], edge["minimo_px"])

    def fit_screen(self) -> float:
        """Quanto da volta cabe entre a rota e a borda da tela, de 0 a 1. Encolher a volta inteira não mexe na saída."""
        u = np.arange(1, ROUTE_CHECKS) / ROUTE_CHECKS
        edge, middle = self.recipe.data["borda"], self.camera.screen[0] * 0.5
        loop = self.curve("desvio_x", u)
        out = loop > 1e-6
        if not np.any(out):
            return 1.0
        room = min(self.loop_space() / float(loop.max()), 1.0)
        if edge["trava"]:
            # Ponto a ponto: a volta nunca leva a carta além do limite, ou de onde ela já foi solta
            path = self.side * (self.path(u)[0][:, 0] - middle)
            limit = max(edge["limite_px"], self.side * (self.p0[0] - middle))
            room = min(room, float(np.min((limit - path[out]) / loop[out])))
        return max(room, 0.0)

    def path(self, u) -> tuple[np.ndarray, np.ndarray]:
        """O caminho sem a volta, na tela, e a distância da câmera, que muda por fora dele."""
        ahead, far = self.curve("progresso", u)[:, None], self.curve("distancia", u)
        px = self.p0 + (self.p1 - self.p0) * ahead + self.v0 * leave(u, self.fades["velocidade"])[:, None] + self.v1 * reach(u)[:, None]
        return px, self.d0 + (self.d1 - self.d0) * far + self.sink * reach(u)

    def route(self, u) -> tuple[np.ndarray, np.ndarray]:
        px, depth = self.path(u)
        return px + np.stack((self.curve("desvio_x", u) * self.side * self.room, self.curve("desvio_y", u)), axis=-1), depth

    def rotation(self, u) -> np.ndarray:
        right, up = self.camera.basis[:, 0], self.camera.basis[:, 1]
        lean = quat_exp(self.spin * np.array([1.0, 1.0, 0.0]) * leave(u, self.fades["inclinacao"])[:, None])
        hand = quat_mul(quat_mul(self.q0, lean), quat_exp(self.to_face * self.curve("progresso", u)[:, None]))
        spin = -self.side * 360.0 * self.turns * self.curve("giro", u) + np.degrees(self.spin[2]) * leave(u, self.fades["giro"])
        card = quat_mul(quat_axis([0.0, 0.0, 1.0], spin), quat_axis([0.0, 1.0, 0.0], 180.0 * self.side * self.curve("virada", u)))
        tilt = quat_mul(quat_axis(up, self.side * self.curve("inclina_y", u)), quat_axis(right, self.curve("inclina_x", u)))
        return quat_mul(tilt, quat_mul(hand, card))

    def pull(self, u) -> tuple[np.ndarray, np.ndarray]:
        """Sentido da rota no mundo e quanto do esticão a velocidade na tela libera, de 0 a 1."""
        (a, near), (b, far) = self.route(np.maximum(u - PACE_STEP, 0.0)), self.route(np.minimum(u + PACE_STEP, 1.0))
        pace = norm(b - a) / (2.0 * PACE_STEP * self.flight_s)
        return unit(self.camera.unproject(b, far) - self.camera.unproject(a, near)), np.minimum(pace / self.recipe.data["ritmo_cheio_px_s"], 1.0)

    def at(self, t) -> Pose:
        """Pose em `t` segundos depois de soltar. Aceita um número ou uma lista."""
        t = np.atleast_1d(np.asarray(t, dtype=np.float64))
        u = np.clip(t / self.flight_s, 0.0, 1.0)
        px, depth = self.route(u)
        pos, quat = self.camera.unproject(px, depth), self.rotation(u)
        seen = (self.seen0 + (self.seen1 - self.seen0) * self.curve("distancia", u)) * (1.0 + self.curve("tamanho", u))
        base = quat_to_matrix(quat) * (seen * depth)[:, None, None]
        # Estica no sentido da rota, não importa para onde a carta esteja virada, e afina o resto. A normal não muda
        way, pull = self.pull(u)
        long = 1.0 + self.curve("esticao", u) * pull
        thin = 1.0 / np.sqrt(long)
        along = np.einsum("ni,nik->nk", way, base[:, :, :2]) * (long - thin)[:, None]
        base[:, :, :2] = base[:, :, :2] * thin[:, None, None] + way[:, :, None] * along[:, None]
        corpo = 1.0 + (np.asarray(self.start.corpo, dtype=np.float64) - 1.0) * melt(u, self.fades["esticao"])[:, None]
        bend = self.start.bend * melt(u, self.fades["curvatura"]) + self.curve("curvatura", u)

        # Queda reta até o slot e, no contato, o achatamento que assenta
        late = t >= self.flight_s
        down = np.clip((t[late] - self.flight_s) / self.fall_s, 0.0, 1.0)[:, None]
        pos[late] = self.enter * (1.0 - down) + self.end_pos * down
        quat[late], base[late], corpo[late], bend[late] = self.q1, self.end_base, 1.0, 0.0
        hit = t >= self.flight_s + self.fall_s
        x = (t[hit] - self.flight_s - self.fall_s) / self.settle_s
        corpo[hit] += np.stack((curve_at(self.land["achata_x"], x), curve_at(self.land["achata_y"], x)), axis=-1)
        return Pose(pos, quat_align(quat), base, corpo, bend)


def play(recipe: Recipe, slot: int, start: Start, fps: float = 60.0, drag: MotionTrack | None = None, name: str = "") -> MotionTrack:
    """Voo e pouso a partir de `start`. Com `drag`, entram na mesma trilha, logo depois do último instante do arraste."""
    flight = Flight(recipe, slot, start)
    t = np.arange(math.ceil(flight.duration * fps - 1e-6) + 1) / float(fps)
    pose = flight.at(t)
    card = recipe.data["cena"]["carta"]
    parts: dict[str, Any] = {
        "t": t, "pos": pose.pos, "base": pose.base, "corpo": pose.corpo, "bend": pose.bend, "px": flight.camera.project(pose.pos)[0],
    }
    extra: dict[str, Any] = {"cut": 0, "size_m": (float(card["largura"]), float(card["altura"]))}
    meta = {"origem": "receita", "grupo": recipe.name, "slot": slot, "flick": [float(v) for v in start.flick]}
    if drag is not None:
        n = drag.cut
        hand = {
            "t": drag.t, "pos": drag.pos, "base": drag.base, "px": drag.px,
            "corpo": np.ones((n, 2)) if drag.corpo is None else drag.corpo, "bend": np.zeros(n) if drag.bend is None else drag.bend,
        }
        parts["t"] = t + drag.release_time
        parts = {key: np.concatenate((np.asarray(hand[key])[:n], value[1:])) for key, value in parts.items()}
        if drag.finger is not None:
            parts["finger"] = np.concatenate((drag.finger[:n], np.repeat(drag.finger[n - 1:n], len(t) - 1, axis=0)))
        extra = {"cut": n, "size_m": drag.size_m, "outline": drag.outline}
        meta = {**drag.meta, **meta}
    return MotionTrack(
        name=name or (drag.name if drag is not None else f"{recipe.name}_{slot}"),
        camera=flight.camera, end_pos=flight.end_pos, end_base=flight.end_base, meta=meta, **parts, **extra,
    )


def fit(
    tracks: dict[str, MotionTrack] | Iterable[MotionTrack], name: str = "Giro", tolerance: dict[str, float] | None = None,
    rules: dict[str, Any] | None = None,
) -> tuple[Recipe, dict[str, Any]]:
    """Tira a receita de gravações, com o menor número de chaves que respeita a tolerância. Veja `recipe_fit.py`."""
    from .recipe_fit import fit_recipe

    return fit_recipe(tracks, name, tolerance, rules)


# ---------------------------------------------------------------------- conferir

def _curve_problems(where: str, name: str, keys: Any) -> list[str]:
    shaped = isinstance(keys, (list, tuple)) and len(keys) >= 2 and all(isinstance(k, (list, tuple)) and len(k) == 4 for k in keys)
    if not shaped or not all(isinstance(v, (int, float)) and math.isfinite(v) for k in keys for v in k):
        return [f"{where}: precisa de 2 ou mais chaves [u, valor, inclinacao_antes, inclinacao_depois], so com numeros"]
    out, first, last = [], keys[0], keys[-1]
    if first[0] != 0 or last[0] != 1:
        out.append(f"{where}: a primeira chave fica em u = 0 e a ultima em u = 1 (estao em {first[0]:g} e {last[0]:g})")
    if any(b[0] <= a[0] for a, b in zip(keys[:-1], keys[1:])):
        out.append(f"{where}: as chaves precisam estar em ordem, cada uma com u maior que a anterior")
    if name in CURVES and abs(first[1]) > 1e-6:
        out.append(f"{where}: comeca em {first[1]:g} e a carta pularia ao soltar; comece em 0")
    if name in SMOOTH_START and abs(first[3]) > 1e-6:
        out.append(f"{where}: comeca com inclinacao {first[3]:g} e a carta mudaria de velocidade ao soltar; comece com 0")
    if name in SMOOTH_END and abs(last[2]) > 1e-6:
        out.append(f"{where}: termina com inclinacao {last[2]:g} e a queda comecaria com um tranco; termine com 0")
    if name in PROGRESS and last[1] <= 0:
        out.append(f"{where}: termina em {last[1]:g}; esta curva vai de 0 a 1")
    if name not in PROGRESS and abs(last[1]) > 1e-6:
        out.append(f"{where}: termina em {last[1]:g} e a carta pularia no fim; termine em 0")
    return out


def check(recipe: Recipe) -> list[str]:
    """Problemas de formato, em português claro. Lista vazia = a receita toca."""
    data, out = recipe.data, []

    def part(key: str) -> dict[str, Any]:
        return data[key] if isinstance(data.get(key), dict) else {}

    def rows(value: Any) -> list[Any]:
        return value if isinstance(value, list) else []

    def number(where: str, value: Any, least: float, most: float = math.inf) -> None:
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) or not least <= value <= most:
            limits = f"de {least:g} para cima" if most == math.inf else f"entre {least:g} e {most:g}"
            out.append(f"{where}: precisa de um numero {limits} (esta {value!r})")

    number("voo_s", data.get("voo_s"), 0.01)
    number("ritmo_cheio_px_s", data.get("ritmo_cheio_px_s"), 1.0)
    edge = part("borda")
    number("borda.limite_px", edge.get("limite_px"), 1.0)
    number("borda.minimo_px", edge.get("minimo_px"), 0.0)
    slack = rows(edge.get("folga"))
    for i, value in enumerate(slack):
        number(f"borda.folga[{i}]", value, 0.1)
    if not isinstance(edge.get("trava"), bool):
        out.append(f"borda.trava: precisa ser true ou false (esta {edge.get('trava')!r})")
    number("lado.gesto_minimo", part("lado").get("gesto_minimo"), 0.0, 1.0)
    for key in FADES:
        number(f"inicio.{key}", part("inicio").get(key), 0.01, 1.0)
    for key in ("altura_m", "queda_s", "assenta_s"):
        number(f"pouso.{key}", part("pouso").get(key), 0.001)
    for key in ("achata_x", "achata_y"):
        out += _curve_problems(f"pouso.{key}", key, part("pouso").get(key))

    turns = data.get("voltas")
    if not (isinstance(turns, list) and turns and all(
        isinstance(t, list) and len(t) == 2 and all(isinstance(v, (int, float))
                                                    and math.isfinite(v) for v in t) and float(t[1]).is_integer() for t in turns
    )):
        out.append("voltas: precisa de uma lista [[forca_minima, voltas], ...], com voltas inteiras (senao a pose final nao fecha)")
    elif turns[0][0] != 0 or any(b[0] <= a[0] for a, b in zip(turns[:-1], turns[1:])):
        out.append("voltas: a primeira faixa comeca na forca 0 e as outras vem em ordem crescente")

    slots, sides, places = rows(data.get("slots")), rows(part("lado").get("por_slot")), rows(part("cena").get("slots"))
    if not slots or not len(slots) == len(sides) == len(slack) == len(places):
        out.append(f"slots: sao {len(slots)} em slots, {len(sides)} em lado.por_slot, {len(slack)} em borda.folga e {len(places)} em cena.slots; "
                   "precisam ser os mesmos")
    if any(s not in (-1, 1) for s in sides):
        out.append("lado.por_slot: so -1 (esquerda) ou 1 (direita)")
    for i, item in enumerate(slots):
        calm, strong = (item.get("calmo", {}), item.get("forte", {})) if isinstance(item, dict) else (None, None)
        if not isinstance(calm, dict) or not isinstance(strong, dict):
            out.append(f"slots[{i}]: precisa ser {{calmo: {{curva: chaves}}, forte: {{curva: chaves}}}}")
            continue
        missing = [name for name in CURVES if name not in calm]
        if missing:
            out.append(f"slots[{i}].calmo: falta {', '.join(missing)}")
        for label, curves in (("calmo", calm), ("forte", strong)):
            for name, keys in curves.items():
                where = f"slots[{i}].{label}.{name}"
                out += _curve_problems(where, name, keys) if name in CURVES else [f"{where}: curva desconhecida; existem {', '.join(CURVES)}"]
    missing = [key for key in ("tela", "camera", "carta") if key not in part("cena")]
    if missing:
        out.append(f"cena: falta {', '.join(missing)}")
        return out
    scene = part("cena")

    def numbers(where: str, value: Any, count: int) -> bool:
        good = isinstance(value, list) and len(value) == count and all(isinstance(v, (int, float)) and math.isfinite(v) for v in value)
        if not good:
            out.append(f"{where}: precisa de {count} numeros (esta {value!r})")
        return good

    if scene.get("eixo_vertical", "Y") not in ("Y", "Z"):
        out.append(f"cena.eixo_vertical: so \"Y\" ou \"Z\" (esta {scene['eixo_vertical']!r})")
    for key in ("tela", *(("tela_do_jogo",) if "tela_do_jogo" in scene else ())):
        if numbers(f"cena.{key}", scene[key], 2):
            for i, value in enumerate(scene[key]):
                number(f"cena.{key}[{i}]", value, 1.0)
    lens, card = (scene[key] if isinstance(scene[key], dict) else {} for key in ("camera", "carta"))
    number("cena.camera.fov", lens.get("fov"), 1.0, 179.0)
    if lens.get("fov_eixo", "largura") not in ("largura", "altura"):
        out.append(f"cena.camera.fov_eixo: so \"largura\" ou \"altura\" (esta {lens['fov_eixo']!r})")
    for key in ("largura", "altura"):
        number(f"cena.carta.{key}", card.get(key), 1e-4)
    for where, item in (("cena.camera", lens), *((f"cena.slots[{i}]", place if isinstance(place, dict) else {}) for i, place in enumerate(places))):
        numbers(f"{where}.pos", item.get("pos"), 3)
        if numbers(f"{where}.base", item.get("base"), 9) and np.linalg.det(np.array(item["base"], dtype=np.float64).reshape(3, 3)) < 1e-9:
            out.append(f"{where}.base: a matriz esta espelhada ou sem tamanho; a carta nao teria como chegar nela")
    if out:
        return out
    try:
        scene = Recipe(data)                               # outra, para não deixar a câmera desta guardada
        scene.camera, [scene.goal(i) for i in range(len(places))], [float(data["cena"]["carta"][k]) for k in ("largura", "altura")]
    except (AttributeError, LookupError, TypeError, ValueError) as error:
        out.append(f"cena: tela, camera, carta ou slots fora do formato ({type(error).__name__}: {error})")
    return out
