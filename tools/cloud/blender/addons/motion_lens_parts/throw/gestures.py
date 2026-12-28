"""Gestos do jogador: o dedo no tempo, a lista que a varredura testa e o arraste da carta como o Magispelll faz.

Um gesto serve a dois usos. No jogo de verdade: `record_game` abre o Magispelll sem janela, joga a lista inteira e devolve
as gravações. Sem abrir nada: `drag_track` imita a mão do jogo e devolve o arraste, pronto para um voo continuar dele.

Os números da mão e da mira são os do protótipo de 22/12/2026 (prototypes/visual_base/scripts), com o nome da função de onde
cada um saiu. No jogo de hoje (scripts/ui) a carta fica presa na mão até ser solta (main.gd, _hold), a câmera é outra e o voo é
o de giro.gd: `drag_track`, e com ele `play`, `sweep --recipe` e `search`, ainda imitam a mão de antes. Do jogo de hoje, só vale
o que `record_game` grava.
"""
from __future__ import annotations

from collections import Counter, deque
from dataclasses import dataclass, replace
import json
import math
import os
import shutil
import subprocess
import tempfile
from typing import Any, Iterable

import numpy as np

from .camera import Camera, magispelll
from .mathx import norm, quat_axis, quat_conj, quat_exp, quat_log, quat_mul, quat_to_matrix, smoothstep, wrap_deg
from .synth import SLOTS
from .track import MotionTrack, load_tracks, read_json


FORMAT = "motion-lens.lista-de-gestos"
SCREEN = (1080, 1920)

# main.gd, constantes do topo e _carry
DRAG_LIFT = np.array([0.0, -70.0])       # px: a carta anda acima do dedo
MAGNET = 170.0                           # px: a esta distância o slot começa a puxar a carta
FLICK = 450.0                            # px/s: daqui para cima, soltar é arremessar
FULL_FLICK = 3500.0                      # px/s: força 1
FLICK_WINDOW = 0.15                      # s: só o fim do gesto conta para a força
TAP = 24.0                               # px: até aqui o toque só levanta a carta
PATH_POINTS = 24                         # posições do dedo que o jogo guarda
SLOWEST_FRAME = 1.0 / 30.0               # s: mais que isso é engasgo do aparelho e não conta
HAND_DEPTH, HAND_SCALE = 2.87, 0.36      # m da câmera e tamanho da carta na mão
CARRY_DEPTH = HAND_DEPTH - 0.32          # m: a carta arrastada vem um pouco para a frente
TICK = 1e-6                              # s: folga para comparar instantes somados quadro a quadro


@dataclass(frozen=True)
class Gesture:
    """Um lançamento pedido: por onde o dedo passa, em quanto tempo, e para qual slot. Pixels de 1080 x 1920.

    O dedo pega a carta em `start`, vai em linha reta até `end` em `drag_s` segundos, espera `pause_s` e solta. Com
    `turn`, ele muda de direção no fim: passa por esse ponto `turn_s` segundos antes de chegar em `end`.
    """

    name: str                                    # grupo_gesto_slot, ex.: Giro_calmo_0
    slot: int                                    # 0 esquerda, 1 meio, 2 direita
    start: tuple[float, float]
    end: tuple[float, float]
    drag_s: float
    pause_s: float = 0.0
    turn: tuple[float, float] | None = None
    turn_s: float = 0.0
    family: str = "avulso"
    hand: int = 8                                # cartas na mão
    full: bool = False                           # os outros dois slots estão cheios: a mira só pode dar neste
    tap: bool = False                            # por toque: um toque em `start` levanta a carta, outro em `end` a lança

    def __post_init__(self) -> None:
        if not all(math.isfinite(v) for key in self.keys for v in key):
            raise ValueError(f"{self.name}: o gesto tem um valor que nao e numero")
        if self.slot not in (0, 1, 2):
            raise ValueError(f"{self.name}: slot precisa ser 0, 1 ou 2, e veio {self.slot}")
        if not 1 <= self.hand <= 8:
            raise ValueError(f"{self.name}: a mao tem de 1 a 8 cartas, e veio {self.hand}")
        if self.drag_s <= 0.0 or self.pause_s < 0.0:
            raise ValueError(f"{self.name}: o arraste precisa durar mais que zero e a pausa nao pode ser negativa (vieram {self.drag_s:g} "
                             f"s e {self.pause_s:g} s)")
        if self.turn is not None and not 0.0 < self.turn_s < self.drag_s:
            raise ValueError(f"{self.name}: a mudanca de direcao precisa cair dentro do arraste de {self.drag_s:g} s, e veio "
                             f"{self.turn_s:g} s antes do fim")

    @property
    def release_s(self) -> float:
        return self.drag_s + self.pause_s

    @property
    def keys(self) -> list[tuple[float, float, float]]:
        """O dedo em poucos pontos: instante, x e y. Entre eles ele anda em linha reta, sem acelerar."""
        out = [(0.0, *self.start), (self.drag_s, *self.end), (self.release_s, *self.end)]
        if self.turn is not None:
            out.insert(1, (self.drag_s - self.turn_s, *self.turn))
        return out

    def finger(self, t: float) -> np.ndarray:
        """Onde o dedo está `t` segundos depois de encostar."""
        keys = self.keys
        for (t0, *a), (t1, *b) in zip(keys[:-1], keys[1:]):
            if t < t1 - TICK:
                return np.array(a) + (np.array(b) - np.array(a)) * ((t - t0) / (t1 - t0))
        return np.array(self.end)

    def to_dict(self) -> dict[str, Any]:
        return {
            "nome": self.name, "familia": self.family, "slot": self.slot, "mao": self.hand, "cheios": self.full,
            "toque": self.tap, "dedo": [[float(v) for v in key] for key in self.keys],
        }

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> "Gesture":
        keys = data["dedo"]
        if len(keys) not in (3, 4):
            raise ValueError(f"{data['nome']}: 'dedo' precisa de 3 pontos (pega, chega, solta) ou 4 (com a mudanca de direcao)")
        turned = len(keys) == 4
        return cls(
            name=data["nome"],
            slot=int(data["slot"]),
            start=tuple(keys[0][1:]),
            end=tuple(keys[-1][1:]),
            drag_s=keys[-2][0],
            pause_s=keys[-1][0] - keys[-2][0],
            turn=tuple(keys[1][1:]) if turned else None,
            turn_s=keys[2][0] - keys[1][0] if turned else 0.0,
            family=data.get("familia", "avulso"),
            hand=int(data.get("mao", 8)),
            full=bool(data.get("cheios", False)),
            tap=bool(data.get("toque", False)),
        )


def _some(names: list[str], most: int = 8) -> str:
    return ", ".join(names[:most]) + (f" e mais {len(names) - most}" if len(names) > most else "")


def _named(gestures: Iterable[Gesture]) -> list[Gesture]:
    """O nome é a chave da gravação: repetido, um apagaria o outro."""
    gestures = list(gestures)
    twice = [name for name, count in Counter(g.name for g in gestures).items() if count > 1]
    if twice:
        raise ValueError(f"Nome repetido na lista de gestos: {_some(twice)}. De um nome a cada um")
    return gestures


def save_gestures(path: str, gestures: Iterable[Gesture]) -> str:
    """Lista para `godot/magispelll_giro.gd`, um gesto por linha."""
    gestures = _named(gestures)
    lines = ",\n".join(json.dumps(g.to_dict(), ensure_ascii=False) for g in gestures)
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(f'{{"formato": "{FORMAT}", "versao": 1, "gestos": [\n{lines}\n]}}\n')
    return path


def load_gestures(path: str) -> list[Gesture]:
    data = read_json(path)
    if not isinstance(data, dict) or data.get("formato") != FORMAT:
        raise ValueError(f"{path}: nao e uma lista de gestos ({FORMAT})")
    out = []
    for i, item in enumerate(data.get("gestos") or [], 1):
        try:
            out.append(Gesture.from_dict(item))
        except KeyError as error:
            raise ValueError(f"{path}: o gesto {i} nao traz {error}") from None
        except (IndexError, TypeError) as error:
            raise ValueError(f"{path}: o gesto {i} esta fora do formato que save_gestures escreve ({error})") from None
    return _named(out)


def record_game(gestures: Iterable[Gesture], out: str, game: str, godot: str, fps: int = 60, seconds: float = 600.0) -> dict[str, MotionTrack]:
    """Joga os gestos no Magispelll de verdade, sem janela e sem ninguém na frente, grava em `out` e devolve as trilhas.

    `game`: a pasta do projeto Godot do jogo, que só é lida. `godot`: o executável. Se um gesto falhar ou o jogo der erro de
    script vira RuntimeError, com o que o jogo disse. Passou de `seconds`, o processo é morto (subprocess.TimeoutExpired).
    """
    gestures, out = list(gestures), os.path.abspath(out)
    if fps < 1:
        raise ValueError(f"A gravacao precisa de pelo menos 1 quadro por segundo, e veio {fps}")
    if os.path.isdir(out):
        raise ValueError(f"A saida precisa ser um arquivo .json, e isto e uma pasta: {out}")
    if shutil.which(godot) is None:
        raise FileNotFoundError(f"Nao achei o executavel do Godot: {godot}")
    if not os.path.isfile(os.path.join(game, "project.godot")):
        raise FileNotFoundError(f"Nao achei project.godot na pasta do jogo: {game}")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    before = os.stat(out).st_mtime_ns if os.path.isfile(out) else None
    driver = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "godot", "magispelll_giro.gd")
    with tempfile.TemporaryDirectory(prefix="motion_lens_", ignore_cleanup_errors=True) as folder:
        listed = save_gestures(os.path.join(folder, "gestos.json"), gestures)
        done = subprocess.run(
            [godot, "--headless", "--log-file", os.path.join(folder, "godot.log"), "--path", game, "--fixed-fps", str(fps),
             "--script", driver, "--", f"gestos={listed}", f"saida={out}"],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=seconds,
        )
    # Um erro de script só aborta a função em que acontece: o jogo segue, termina com 0 e a gravação sai errada ou incompleta
    broke = done.returncode != 0 or "SCRIPT ERROR" in done.stdout or "ERROR: Motion Lens" in done.stdout
    saved = os.path.isfile(out) and os.stat(out).st_mtime_ns != before
    if broke:
        kept = f"\nO que deu para gravar esta em {out}: nao confie nele" if saved else ""
        raise RuntimeError(f"A gravacao falhou (codigo {done.returncode}). O jogo disse:\n{_trouble(done.stdout)}{kept}")
    tracks = load_tracks(out)
    missing = [g.name for g in gestures if g.name not in tracks]
    if missing:
        raise RuntimeError(f"O jogo nao gravou {len(missing)} de {len(gestures)} gestos: {_some(missing)}. Ele disse:\n{_trouble(done.stdout)}")
    return tracks


def _trouble(said: str, most: int = 15) -> str:
    """As linhas em que o Godot diz o que deu errado, sem repetir; sem nenhuma, as últimas."""
    lines = [line.rstrip() for line in said.splitlines() if line.strip()]
    bad = list(dict.fromkeys(line for line in lines if any(word in line for word in ("PROBLEMA", "PAROU", "NAO SALVOU", "ERROR", "Motion Lens:"))))
    return "\n".join(bad[:most] + ([f"... e mais {len(bad) - most} linhas"] if len(bad) > most else [])) if bad else "\n".join(lines[-most:])


# ---------------------------------------------------------------------- a mão do jogo

def _hand_pose(card: int, cards: int, raised: bool, half: float) -> tuple[np.ndarray, float]:
    """Lugar (nos eixos da câmera) e giro em graus de uma carta parada na mão: _hand_xf."""
    k = card - (cards - 1) * 0.5
    step = min(0.205, 1.36 / max(cards - 1, 1))
    foot = -half * HAND_DEPTH * SCREEN[1] / SCREEN[0]
    pos = np.array([k * step, foot + 0.36 - k * k * 0.0075, -HAND_DEPTH + card * 0.012])
    return (pos + [0.0, 0.13, 0.12], 0.0) if raised else (pos, math.degrees(-k * 0.035))


def hand_point(card: int, cards: int = 8, camera: Camera | None = None) -> tuple[float, float]:
    """Onde o dedo pega a carta: na metade esquerda dela, a que a vizinha não cobre."""
    cam = camera or magispelll()
    pos, turn = _hand_pose(card, cards, False, cam.half)
    local = pos + quat_to_matrix(quat_axis([0.0, 0.0, 1.0], turn)) @ np.array([-0.3, 0.2, 0.0]) * HAND_SCALE
    px, _depth = cam.project(cam.origin + cam.basis @ local)
    return float(px[0]), float(px[1])


def _card_under(p, cards: int, half: float) -> int:
    """A carta que o dedo pega: a de cima, da direita para a esquerda (_hand_at). -1 = nenhuma."""
    for card in reversed(range(cards)):
        pos, turn = _hand_pose(card, cards, False, half)
        k = SCREEN[0] * 0.5 / (half * -pos[2])
        away = np.array([(p[0] - SCREEN[0] * 0.5) / k, (SCREEN[1] * 0.5 - p[1]) / k]) - pos[:2]
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        x, y = np.array([c * away[0] + s * away[1], c * away[1] - s * away[0]]) / HAND_SCALE
        if abs(x) < 0.5 and abs(y) < 0.715 + 0.08:
            return card
    return -1


def _velocity(path, clock: float, p) -> np.ndarray:
    """Velocidade do dedo em px/s como o jogo mede: _velocity.

    Ele conta a distância desde a última posição ANTES da janela, mas divide só pela janela: a força sai até um quadro
    de movimento maior que a real. A 60 por segundo a janela tem 9 quadros certos e a posição cai em cima da borda; no
    jogo quem desempata é o último bit do relógio, aqui e no gravador a posição conta como dentro e a força sai certa.
    """
    start = clock - FLICK_WINDOW
    for when, place in reversed(path):
        since = max(when, start)
        if when <= start + TICK:
            break
    return (p - place) / max(clock - since, 1.0 / 60.0)


def _touch(gesture: Gesture, fps: float) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """O que o jogo sabe do dedo: em cada quadro, o instante, a posição e a velocidade; e as duas últimas ao soltar.

    O dedo anda por tempo e o jogo recebe a posição nova no começo do quadro seguinte.
    """
    dt = 1.0 / fps
    t = clock = 0.0
    p = gesture.finger(0.0)
    path = deque([(clock, p)], maxlen=PATH_POINTS)
    times, places, speeds = [], [], []
    while t < gesture.release_s - TICK:
        t += dt
        clock += min(dt, SLOWEST_FRAME)
        times.append(t)
        places.append(p)
        speeds.append(_velocity(path, clock, p))
        now = gesture.finger(t)
        if np.any(now != p):
            p = now
            path.append((clock, p))
    return np.array(times), np.array(places), np.array(speeds), p, _velocity(path, clock, p)


def aim(gesture: Gesture, fps: float = 60.0, camera: Camera | None = None) -> int:
    """Slot em que o jogo põe a carta com este gesto (_aim). -1 = nenhum: ela volta para a mão."""
    cam = camera or magispelll()
    slots = np.array(SLOTS)
    free = [gesture.slot] if gesture.full else [0, 1, 2]

    def under(p, reach: float) -> int:
        ray = cam.unproject(p, 1.0) - cam.origin
        if ray[2] > -0.01 * norm(ray):
            return -1
        spot = cam.origin - ray * cam.origin[2] / ray[2]
        gap = np.hypot(spot[0] - slots[:, 0], (spot[1] - slots[:, 1]) * 0.8)
        best = int(np.argmin(gap))
        return best if gap[best] < reach and best in free else -1

    if gesture.tap:
        return under(np.array(gesture.end), 0.95)
    *_frames, p, v = _touch(gesture, fps)
    if norm(p - np.array(gesture.start)) <= TAP:
        return -1
    pace = float(norm(v))
    if pace < FLICK or v[1] > -0.35 * pace:
        return under(p + DRAG_LIFT, 1.3)
    # Puxão para a mesa: vale o slot livre mais perto da linha do puxão
    px, _depth = cam.project(slots)
    off = np.abs(p[0] + v[0] / v[1] * np.minimum(px[:, 1] - p[1], 0.0) - px[:, 0])
    return min(free, key=lambda s: off[s])


def _chase(now, goals, share: float) -> np.ndarray:
    """A cada quadro anda uma fração do que falta."""
    out = []
    for goal in goals:
        now = now + (goal - now) * share
        out.append(now)
    return np.array(out)


def _chase_turn(now, goals, share: float) -> np.ndarray:
    out = []
    for goal in goals:
        now = quat_mul(now, quat_exp(quat_log(quat_mul(quat_conj(now), goal)) * share))
        out.append(now)
    return np.array(out)


def _handed_over(px, turns, fps: float) -> tuple[np.ndarray, float]:
    """Velocidade na tela e do giro que a carta entrega ao voo, alisadas pelo jogo: card.gd, follow."""
    share = 1.0 - math.exp(-40.0 * min(1.0 / fps, SLOWEST_FRAME))
    rolled = np.degrees(np.arctan2(turns[:, 1, 0], turns[:, 1, 1]))
    drift, twirl = np.zeros(2), 0.0
    for v, w in zip(np.diff(px, axis=0) * fps, np.radians(wrap_deg(np.diff(rolled))) * fps):
        drift = drift + (v * min(1.0, 6000.0 / max(float(norm(v)), 1e-9)) - drift) * share
        twirl += (min(max(float(w), -12.0), 12.0) - twirl) * share
    return drift, twirl


def drag_track(gesture: Gesture, fps: float = 60.0, camera: Camera | None = None) -> MotionTrack:
    """Só o arraste, como o jogo carrega a carta na mão (_carry): atrasa, inclina, estica e enverga com o dedo.

    A última amostra é o instante de soltar. Em `meta` vai o que o jogo entrega ao voo: `flick` (o puxão, de 0 a 1),
    `drift` (velocidade da carta na tela, px/s) e `twirl` (velocidade do giro, rad/s).
    """
    cam = camera or magispelll()
    t, finger, speed, _last, thrown = _touch(gesture, fps)
    n = len(t)
    if n < 2:
        raise ValueError(f"{gesture.name}: o arraste de {gesture.release_s * 1000.0:.0f} ms cabe em um quadro a {fps:g} FPS: use mais FPS "
                         f"ou um gesto mais longo")
    card = _card_under(gesture.start, gesture.hand, cam.half)
    if card < 0:
        raise ValueError(f"{gesture.name}: nao ha carta da mao em {tuple(round(v) for v in gesture.start)}")
    pos, turn = _hand_pose(card, gesture.hand, False, cam.half)
    place, turn = cam.origin + cam.basis @ pos, quat_axis([0.0, 0.0, 1.0], turn)

    def share(rate: float) -> float:
        return 1.0 - math.exp(-rate / fps)

    if gesture.tap:
        # Ninguém a segura: ela só sobe um pouco e endireita (_process)
        pos, _turn = _hand_pose(card, gesture.hand, True, cam.half)
        world = _chase(place, np.repeat((cam.origin + cam.basis @ pos)[None], n, axis=0), share(13.0))
        turns = quat_to_matrix(_chase_turn(turn, np.repeat([[1.0, 0.0, 0.0, 0.0]], n, axis=0), share(13.0)))
        size, corpo, bend = np.full(n, HAND_SCALE), np.ones((n, 2)), np.zeros(n)
        flick, drift, twirl = np.zeros(2), np.zeros(2), 0.0
    else:
        slots, depths = cam.project(np.array(SLOTS))
        at = finger + DRAG_LIFT
        pulled = np.zeros(n, dtype=bool)
        for s in [gesture.slot] if gesture.full else [0, 1, 2]:
            gap = norm(at - slots[s])
            near = (gap < MAGNET) & ~pulled
            at = at + (slots[s] - at) * np.where(near, 0.6 * (1.0 - gap / MAGNET), 0.0)[:, None]
            pulled |= near
        over = smoothstep(SCREEN[1] - 520.0, SCREEN[1] - 820.0, at[:, 1])      # 0 na mão, 1 sobre a mesa
        tilt = math.degrees(math.asin(cam.basis[2, 2]))
        lean = quat_axis([1.0, 0.0, 0.0], -(90.0 - tilt) * 0.55 * over)
        roll = quat_axis([0.0, 0.0, 1.0], np.degrees(np.clip(speed[:, 0] * -0.0003, -1.3, 1.3)))
        world = _chase(place, cam.unproject(at, np.full(n, CARRY_DEPTH)), share(60.0))
        turns = quat_to_matrix(_chase_turn(turn, quat_mul(roll, lean), share(22.0)))
        size = _chase(HAND_SCALE, HAND_SCALE + (1.15 * CARRY_DEPTH / depths[1] - HAND_SCALE) * over, share(18.0))
        quick = np.minimum(norm(speed) / FULL_FLICK, 1.0)
        corpo = np.stack([1.0 - 0.10 * quick, 1.0 + 0.22 * quick], axis=-1)
        bend = np.clip(-speed[:, 1] / FULL_FLICK, -1.0, 1.0) * 0.22
        flick = thrown / max(float(norm(thrown)), FULL_FLICK)
        drift, twirl = _handed_over(cam.project(world)[0], turns, fps)

    group, _sep, rest = gesture.name.partition("_")
    return MotionTrack(
        name=gesture.name,
        t=t,
        pos=world,
        base=cam.basis @ turns * size[:, None, None],
        cut=n,
        corpo=corpo,
        bend=bend,
        finger=None if gesture.tap else finger,
        camera=cam,
        meta={
            "origem": "arraste simulado", "grupo": group, "gesto": rest.rpartition("_")[0], "slot": gesture.slot,
            "lado_do_slot": gesture.slot - 1, "familia": gesture.family, "flick": flick.tolist(), "drift": drift.tolist(),
            "twirl": twirl, "pedido": gesture.to_dict(),
        },
    )


# ---------------------------------------------------------------------- a lista da varredura

CARDS = {"esq": 1, "centro": 3, "dir": 6}
# Graus na tela: 0 = direita, -90 = para cima. O jogo só aceita como arremesso o puxão que sobe mais de 20,5 graus (_aim)
HEADINGS = {"cima": -90.0, "diag_esq": -125.0, "diag_dir": -55.0, "lado_esq": -153.0, "lado_dir": -27.0}
SIDES = {"cima": -90.0, "baixo": 90.0, "esq": 180.0, "dir": 0.0}
AROUND = {"esq": (-85, 40), "dir": (85, 40), "fora_esq": (-140, 0), "fora_dir": (140, 0), "longe": (0, -100), "perto": (0, 130)}
# Força do puxão -> quanto ele dura: o fraco é devagar, o forte é um peteleco. Os tempos são múltiplos de 1/30 s, para o
# dedo soltar em cima de um quadro a 30, 60, 120 e 240 por segundo
FLICKS = {0.15: 10 / 30, 0.40: 6 / 30, 0.70: 4 / 30, 1.00: 3 / 30, 1.50: 2 / 30}

# O que cada nível percorre. Os dois passam por todas as famílias; `pauses` e `hook_times` em trigésimos de segundo
GRID: dict[str, dict[str, tuple]] = {
    "rapido": {
        "cards": ("centro",), "flicks": (0.40, 1.00), "spots": ((540, 1240),), "pulls": (0.65,), "crossing": ("baixo",),
        "around": ("perto",), "pauses": (3,), "hooks": ("esq", "dir"), "hook_times": (2,),
    },
    "completo": {
        "cards": tuple(CARDS), "flicks": tuple(FLICKS), "spots": tuple((x, y) for x in (220, 540, 860) for y in (1000, 1240)),
        "pulls": (0.30, 0.65, 1.00), "crossing": tuple(SIDES), "around": tuple(AROUND), "pauses": (1, 2, 3, 5, 9),
        "hooks": ("esq", "dir", "baixo"), "hook_times": (1, 2, 3),
    },
}
LEVELS = ("padrao", *GRID)


def _toward(heading: float) -> np.ndarray:
    return np.array([math.cos(math.radians(heading)), math.sin(math.radians(heading))])


def _nine(slots, cam: Camera) -> list[Gesture]:
    """Calmo, medio e rapido nos três slots: os mesmos gestos de `giro_antigo.json` e `giro_jogo.json`."""
    out = []
    # Quadros a 60 por segundo de arraste, fração do caminho até o slot e quadros parado antes de soltar
    for label, frames, part, still in (("calmo", 40, 1.0, 13), ("medio", 16, 0.75, 1), ("rapido", 6, 0.55, 1)):
        for slot in range(3):
            start = np.array(hand_point(3, 8 - slot, cam))
            end = start + (slots[slot] - start) * part
            out.append(Gesture(f"Giro_{label}_{slot}", slot, tuple(start.tolist()), tuple(end.tolist()),
                               frames / 60.0, still / 60.0, family="padrao", hand=8 - slot))
    return out


def standard_gestures(level: str = "rapido", camera: Camera | None = None) -> list[Gesture]:
    """Gestos que a varredura testa: "padrao" (os 9 de sempre), "rapido" (75) ou "completo" (503).

    Famílias: `padrao`; `mao`, puxões que saem da mão; `mesa`, puxões que saem de cima da mesa; `slot`, soltos em cima
    dele; `parado`, soltos sem força perto dele; `pausa`, o dedo para antes de soltar; `gancho`, ele muda de direção no
    fim; `oposto`, o puxão vai para o lado contrário ao do slot; e `toque`, a jogada sem arrastar, que sai da mão parada.
    Só entram gestos que o jogo aceita: o dedo fica na tela e a mira dá no slot pedido, com os outros dois livres ou, se
    só assim, cheios (`full`).
    """
    if level not in LEVELS:
        raise ValueError(f"Nivel desconhecido: {level}. Existem: {', '.join(LEVELS)}")
    cam = camera or magispelll()
    slots, _depth = cam.project(np.array(SLOTS))
    out = _nine(slots, cam)
    if level == "padrao":
        return out
    grid = GRID[level]

    def add(family: str, label: str, slot: int, start, end, drag_s: float, turn=None, **extra: Any) -> None:
        dots = [tuple(float(v) for v in p) for p in (start, end)]
        g = Gesture("", slot, *dots, drag_s, turn=None if turn is None else tuple(float(v) for v in turn), **extra)
        path = np.array([key[1:] for key in g.keys])
        if np.any(path < 12.0) or np.any(path > np.array(SCREEN) - 12.0):
            return
        if aim(g, camera=cam) != slot:
            g = replace(g, full=True)
            if aim(g, camera=cam) != slot:
                return
        to_slot, pull = slots[slot][0] - g.end[0], path[-2] - path[-3]
        if family in ("mao", "mesa") and abs(to_slot) > 60.0 and pull[0] * np.sign(to_slot) < -0.4 * norm(pull):
            family, label = "oposto", f"{family}_{label}"
        out.append(replace(g, name=f"Giro_{family}_{label}_{slot}", family=family))

    for slot in range(3):
        for card in grid["cards"]:
            start = np.array(hand_point(CARDS[card], camera=cam))
            for force in grid["flicks"]:
                for way, heading in HEADINGS.items():
                    add("mao", f"{card}_{way}_f{force * 100:03.0f}", slot, start,
                        start + _toward(heading) * force * FULL_FLICK * FLICKS[force], FLICKS[force])
            add("toque", card, slot, start, slots[slot], 0.4, tap=True)

        start = np.array(hand_point(CARDS["centro"], camera=cam))
        for x, y in grid["spots"]:
            for force in grid["pulls"]:
                for way, heading in HEADINGS.items():
                    # Leva a carta até perto e dá o puxão ali, no último sexto de segundo
                    turn = np.array([x, y]) - _toward(heading) * force * FULL_FLICK / 6.0
                    add("mesa", f"{x}x{y}_{way}_f{force * 100:03.0f}", slot, start, (x, y), 0.3 + 1 / 6, turn, turn_s=1 / 6)

        over = slots[slot] - DRAG_LIFT
        add("slot", "parado", slot, start, over, 0.5, pause_s=0.25)
        for way in grid["crossing"]:
            add("slot", f"{way}_f050", slot, start, over, 0.4, over - _toward(SIDES[way]) * 0.5 * FULL_FLICK * 0.1, turn_s=0.1)
        for label in grid["around"]:
            add("parado", label, slot, start, over + AROUND[label], 0.5, pause_s=0.25)

        for wait in grid["pauses"]:
            add("pausa", f"{wait * 1000 / 30:03.0f}ms", slot, start, start + (slots[slot] - start) * 0.75, 4 / 30, pause_s=wait / 30)
        for way in grid["hooks"]:
            for wait in grid["hook_times"]:
                turn = start + (slots[slot] - start) * 0.65
                add("gancho", f"{way}_{wait * 1000 / 30:03.0f}ms", slot, start, turn + _toward(SIDES[way]) * 0.7 * FULL_FLICK * wait / 30,
                    (5 + wait) / 30, turn, turn_s=wait / 30)
    return out
