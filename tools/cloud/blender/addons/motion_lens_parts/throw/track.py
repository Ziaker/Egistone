"""Trilha de movimento: o arraste e o voo de um objeto na mesma linha do tempo, e a leitura das gravações."""
from __future__ import annotations

from dataclasses import dataclass, field, replace
from functools import cached_property
import json
import math
import re
from typing import Any

import numpy as np

from .camera import Camera, Y_TO_Z, camera_from_dict, find_camera, magispelll, reprojection_error
from .mathx import hull, interp, interp_quats, nearest_on_segment, norm, quat_align, quat_from_matrix, quat_to_matrix, split_card, split_polar


DRAG = "arraste"
FLIGHT = "voo"
TINY = 1e-6                                 # menor tamanho e menor esticão que as contas aceitam
HOP_RATIO = 1.0                             # um passo é pulo se o que sobra dele passa disto vezes o maior passo vizinho
HOP_WIDTHS = 0.5                            # e disto em larguras do objeto
CARD_EDGE = np.array([[x, y, 0.0] for x in (-1.0, 1.0) for y in np.linspace(-1.0, 1.0, 7)])     # bordas da carta, de -1 a 1
SHORT_SIDE = 1080                           # os limites em px são da tela do jogo: outra tela é medida como se o lado menor fosse esse
FORMAT = "motion-lens.gesto"
FORMAT_VERSION = 2


@dataclass
class MotionTrack:
    """Tudo no mundo do Blender (metros, Z para cima); a tela em pixels, com Y para baixo.

    `base` guarda os eixos X (largura), Y (altura) e Z (normal) do objeto nas colunas, com tamanho e cisalhamento.
    `corpo` é o esticão extra que o jogo aplica por dentro, em X e Y. A pose no instante de soltar é a última do
    arraste, em `cut - 1`: o voo começa dela.
    """

    dense = None                               # a mesma trilha em mais quadros, quando a cena do Blender a dá (SceneTrack)

    name: str
    t: np.ndarray                              # (N,) s, crescente
    pos: np.ndarray                            # (N, 3)
    base: np.ndarray                           # (N, 3, 3)
    cut: int = 0                               # primeira amostra do voo; 0 = a gravação não traz o arraste
    corpo: np.ndarray | None = None            # (N, 2)
    bend: np.ndarray | None = None             # (N,)
    finger: np.ndarray | None = None           # (N, 2) px
    camera: Camera | None = None
    px: np.ndarray | None = None               # (N, 2) centro na tela
    size_m: tuple[float, float] = (1.0, 1.43)  # largura e altura do objeto sem escala
    outline: np.ndarray | None = None          # (M, 3) contorno em eixos do objeto; None = carta
    end_pos: np.ndarray | None = None          # pose exata do slot, se declarada
    end_base: np.ndarray | None = None
    trails: list[Any] | None = None            # por amostra: linhas do rastro na tela, [[[x, y], ...], ...]
    stretch_mode: str = "plano"                # "plano": a normal nunca é esticada (carta); "volume": polar 3D
    meta: dict[str, Any] = field(default_factory=dict)

    def __post_init__(self) -> None:
        self.t = np.asarray(self.t, dtype=np.float64)
        self.pos = np.asarray(self.pos, dtype=np.float64)
        self.base = np.asarray(self.base, dtype=np.float64)
        if len(self.t) < 2:
            raise ValueError(f"{self.name}: a trilha precisa de pelo menos 2 amostras")
        if np.any(np.diff(self.t) <= 0.0):
            raise ValueError(f"{self.name}: o tempo precisa crescer a cada amostra")
        for label, value in (
            ("t", self.t), ("pos", self.pos), ("base", self.base), ("corpo", self.corpo), ("bend", self.bend), ("dedo", self.finger), ("px", self.px),
            ("contorno", self.outline), ("pose_final", self.end_pos), ("pose_final", self.end_base),
        ):
            if value is not None and not np.all(np.isfinite(np.asarray(value, dtype=np.float64))):
                raise ValueError(f"{self.name}: {label} tem valor que nao e numero")
        if self.end_base is not None and abs(np.linalg.det(np.asarray(self.end_base, dtype=np.float64))) < TINY ** 3:
            raise ValueError(f"{self.name}: a matriz da pose_final nao tem tamanho")
        if self.px is None and self.camera is not None:
            self.px, _depth = self.camera.project(self.pos)

    # -------------------------------------------------------------- tempo

    def __len__(self) -> int:
        return len(self.t)

    @property
    def has_gesture(self) -> bool:
        return self.cut > 0

    @property
    def release_time(self) -> float:
        """Instante de soltar: o da última pose na mão."""
        return float(self.t[max(self.cut - 1, 0)])

    @property
    def fps(self) -> float:
        return float(1.0 / np.median(np.diff(self.t)))

    @property
    def flight_duration(self) -> float:
        return float(self.t[-1]) - self.release_time

    # -------------------------------------------------------------- forma e rotação

    @cached_property
    def _split(self) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        return split_polar(self.base) if self.stretch_mode == "volume" else split_card(self.base)

    @cached_property
    def quats(self) -> np.ndarray:
        """Rotação pura (w, x, y, z), sem o esticão e sem pulo de sinal."""
        return quat_align(quat_from_matrix(self._split[0]))

    @property
    def rot(self) -> np.ndarray:
        return self._split[0]

    @property
    def size(self) -> np.ndarray:
        """Tamanho do objeto no mundo, sem o esticão. Nunca zero: quem acusa um quadro sem tamanho é a higiene."""
        return np.maximum(self._split[1], TINY)

    @cached_property
    def plane_stretch(self) -> np.ndarray:
        """(N, 2, 2) esticão total no plano do objeto, com o `corpo` e sem o tamanho."""
        s = self._split[2]
        return s if self.corpo is None else s * np.asarray(self.corpo, dtype=np.float64)[:, None, :]

    @cached_property
    def shape(self) -> np.ndarray:
        """(N, 2) quanto a largura e a altura do objeto estão esticadas: 1 = sem esticão."""
        return np.maximum(np.linalg.norm(self.plane_stretch, axis=1), TINY)

    @cached_property
    def stretch(self) -> np.ndarray:
        """(N, 2) maior e menor esticão, em qualquer direção do plano."""
        return np.linalg.svd(self.plane_stretch, compute_uv=False)

    # -------------------------------------------------------------- tela

    @cached_property
    def depth(self) -> np.ndarray | None:
        return None if self.camera is None else self.camera.project(self.pos)[1]

    @cached_property
    def width_px(self) -> np.ndarray | None:
        """Largura da carta na tela em cada amostra, vista de frente e sem esticão."""
        return None if self.camera is None else self.size * self.size_m[0] * self.camera.scale(self.depth)

    def _outline_local(self, i: int) -> np.ndarray:
        if self.outline is not None:
            pts = np.array(self.outline, dtype=np.float64)
        else:
            pts = CARD_EDGE * (0.5 * self.size_m[0], 0.5 * self.size_m[1], 0.0)
            if self.bend is not None:
                pts[:, 2] = float(self.bend[i]) * (CARD_EDGE[:, 1] ** 2 - 0.33)
        if self.corpo is not None:
            pts[:, :2] *= np.asarray(self.corpo, dtype=np.float64)[i]
        return pts

    def silhouette(self, i: int) -> np.ndarray:
        """Contorno convexo do objeto na tela, na amostra `i`."""
        world = self._outline_local(i) @ self.base[i].T + self.pos[i]
        return hull(self.camera.at_sample(i).project(world)[0])

    @cached_property
    def silhouettes(self) -> list[np.ndarray]:
        return [self.silhouette(i) for i in range(len(self))] if self.camera is not None else []

    # -------------------------------------------------------------- pose final

    @property
    def goal_pos(self) -> np.ndarray:
        return self.pos[-1] if self.end_pos is None else np.asarray(self.end_pos, dtype=np.float64)

    @property
    def goal_base(self) -> np.ndarray:
        return self.base[-1] if self.end_base is None else np.asarray(self.end_base, dtype=np.float64)

    @property
    def slot_side(self) -> int:
        """Lado do slot na tela: -1 esquerda, 0 meio, 1 direita."""
        declared = self.meta.get("lado_do_slot")
        if declared is not None:
            return int(declared)
        if self.camera is None:
            return 0
        x = float(self.camera.at_sample(-1).project(self.goal_pos)[0][0]) - self.camera.screen[0] * 0.5
        return 0 if abs(x) < 0.06 * self.camera.screen[0] else int(np.sign(x))

    # -------------------------------------------------------------- amostragem

    def mended(self, frozen, flat) -> "MotionTrack":
        """A mesma trilha com os quadros estragados refeitos entre os vizinhos bons, no mesmo tempo e com a mesma numeração.

        `frozen` marca as amostras em que a pose inteira é refeita; `flat`, aquelas em que só a matriz e o `corpo` são.
        """
        frozen, flat = np.asarray(frozen, dtype=bool), np.asarray(flat, dtype=bool)
        if not np.any(frozen | flat):
            return self
        everything = np.arange(len(self))

        def fix(values, bad, func=interp):
            out, bad = np.array(values, dtype=np.float64), bad.copy()
            for part in (everything[: self.cut], everything[max(self.cut - 1, 0):]):     # a mão primeiro: a pose de soltar é dela
                good, lost = part[~bad[part]], part[bad[part]]
                if len(good) and len(lost):
                    out[lost] = func(self.t[good], out[good], self.t[lost])
                    bad[lost] = False
            return out

        shapeless = frozen | flat
        base = quat_to_matrix(fix(self.quats, shapeless, interp_quats)) @ fix(np.swapaxes(self.rot, 1, 2) @ self.base, shapeless)
        return replace(
            self,
            pos=fix(self.pos, frozen),
            base=np.where(shapeless[:, None, None], base, self.base),
            corpo=None if self.corpo is None else fix(self.corpo, shapeless),
            bend=None if self.bend is None else fix(self.bend, frozen),
            px=None if self.camera is not None or self.px is None else fix(self.px, frozen),
        )

    @cached_property
    def _hops(self) -> np.ndarray:
        """(N, 3) pulos de lugar do voo somados até cada amostra: o passo que nenhum dos dois vizinhos explica."""
        steps = np.diff(self.pos, axis=0)
        rate = steps / np.diff(self.t)[:, None]
        hop = np.zeros_like(steps)
        for k in range(max(self.cut - 1, 1), len(steps) - 1):
            a, b = rate[k - 1], rate[k + 1]
            extra = (rate[k] - nearest_on_segment(rate[k], a, b)) * (self.t[k + 1] - self.t[k])
            around = max(float(norm(steps[k - 1])), float(norm(steps[k + 1])))
            if norm(extra) > HOP_RATIO * around and norm(extra) > HOP_WIDTHS * self.size_m[0] * float(self.size[k]):
                hop[k] = extra
        return np.concatenate((np.zeros_like(hop[:1]), np.cumsum(hop, axis=0)))

    def resampled(self, fps: float, glide: bool = False) -> "MotionTrack":
        """A mesma trilha em outra taxa, com o instante de soltar sempre em cima de uma amostra.

        Cada lado da passagem é interpolado sozinho: alisar por cima do instante de soltar esconderia o tranco.
        `glide`: só para desenhar em câmera lenta. No pulo de lugar a carta vai em linha entre as duas poses gravadas; sem ele, o pulo
        fica inteiro em um passo, que é o que se mede.
        """
        zero = self.release_time
        lo = int(np.ceil((self.t[0] - zero) * fps - 1e-6))
        hi = int(np.floor((self.t[-1] - zero) * fps + 1e-6))
        k = np.arange(lo, hi + 1)
        at = zero + k / float(fps)
        before = k <= 0 if self.has_gesture else np.zeros(len(k), dtype=bool)
        sides = ((before, slice(0, self.cut)), (~before, slice(max(self.cut - 1, 0), len(self))))
        rel = np.swapaxes(self.rot, 1, 2) @ self.base

        def blend(values, func=interp):
            first = np.asarray(values, dtype=np.float64)
            out = np.empty((len(at),) + (first.shape[1:]))
            for mask, part in sides:
                if np.any(mask):
                    out[mask] = func(self.t[part], first[part], at[mask])
            return out

        camera = self.camera
        if camera is not None and camera.moving:
            turn = quat_to_matrix(blend(quat_align(quat_from_matrix(camera.basis)), interp_quats))
            camera = replace(camera, origin=blend(camera.origin), basis=turn)
        nearest = np.clip(np.searchsorted(self.t, at - 1e-6), 0, len(self) - 1)
        # O pulo é de um quadro só em qualquer taxa: alisar por cima dele o repartiria em passos que ninguém gravou
        reached = np.clip(np.searchsorted(self.t, at + 1e-6, side="right") - 1, 0, len(self) - 1)
        rot = quat_to_matrix(blend(self.quats, interp_quats))
        return replace(
            self,
            t=at,
            pos=blend(self.pos) if glide else blend(self.pos - self._hops) + self._hops[reached],
            base=rot @ blend(rel),
            cut=int(np.sum(before)),
            corpo=None if self.corpo is None else blend(self.corpo),
            bend=None if self.bend is None else blend(self.bend),
            finger=None if self.finger is None else blend(self.finger),
            camera=camera,
            px=None if camera is not None or self.px is None else blend(self.px),
            trails=None if self.trails is None else [self.trails[i] for i in nearest],
            meta=dict(self.meta, fps_original=self.meta.get("fps_original", self.fps)),
        )


# ---------------------------------------------------------------------- medidas do objeto e da tela

def at_rest(track: MotionTrack) -> MotionTrack:
    """A proporção que a peça tem parada, na mão e no fim, é o tamanho dela, não esticão: passa da matriz para a largura e a altura.

    Sem isso a mesma carta na tela teria outra nota conforme a escala com que foi modelada. Um plano que só cresce em X e Y
    cresce de tamanho: a normal dele não aparece, e quem a esqueceu em 1 vê a mesma carta.
    """
    track = _whole_growth(track)
    whole = np.swapaxes(track.rot, 1, 2) @ track.base
    whole[:, :, 0] *= np.sign(whole[:, 0, 0:1])                     # espelhada: quem acusa é a higiene
    tall = whole[:, 2, 2]
    seen = tall > 1e-5 * max(float(tall.max()), TINY)
    if not np.any(seen):
        return track
    plane = whole[seen][:, :2, :2] / tall[seen][:, None, None]
    ratio, skew = np.stack((plane[:, 0, 0], plane[:, 1, 1]), axis=1), np.abs(plane[:, 0, 1])
    rest = ratio[-1]
    if np.any(rest <= TINY) or skew[-1] > 1e-4 * rest.min() or np.all(np.abs(rest - 1.0) < 1e-4):
        return track
    known = [(ratio[0], skew[0])]                                  # o que confirma que a peça parada é assim: a mão ou o destino
    if track.end_base is not None:
        end = np.asarray(track.end_base, dtype=np.float64)
        end = split_card(end[None])[0][0].T @ end
        if abs(end[2, 2]) > TINY:
            known.append((np.abs(np.array((end[0, 0], end[1, 1])) / end[2, 2]), abs(end[0, 1] / end[2, 2])))
    if not any(np.all(np.abs(shape - rest) <= 1e-4 * rest) and off <= 1e-4 * rest.min() for shape, off in known):
        return track
    three = np.array((rest[0], rest[1], 1.0))
    return replace(
        track, base=track.base / three, size_m=(track.size_m[0] * float(rest[0]), track.size_m[1] * float(rest[1])),
        outline=None if track.outline is None else np.asarray(track.outline, dtype=np.float64) * three,
        end_base=None if track.end_base is None else np.asarray(track.end_base, dtype=np.float64) / three,
    )


GROWS = math.log(1.3)         # tamanho 30% maior ou menor nas pontas já não é só o esticão da mão


def _whole_growth(track: MotionTrack) -> MotionTrack:
    """Carta que cresce com o Z parado: leva o crescimento também para o Z, que é por onde se lê o tamanho.

    Só quando ela começa e termina em tamanhos diferentes. Com a mesma proporção nas duas pontas, qualquer diferença é crescer; com outra
    proporção (a mão estica a carta), só uma diferença que esticão não dá. Com o mesmo tamanho nas pontas, o que muda no meio é esticão.
    """
    if track.stretch_mode == "volume":
        return track

    def plane(bases, rot) -> np.ndarray:
        whole = np.swapaxes(rot, -1, -2) @ np.asarray(bases, dtype=np.float64)
        return np.stack((np.abs(whole[..., 0, 0]), np.abs(whole[..., 1, 1]), whole[..., 0, 1], whole[..., 2, 2]), axis=-1)

    seen = plane(track.base, track.rot)
    x, y, skew, tall = seen.T
    if tall.max() <= TINY or np.ptp(tall) > 1e-4 * tall.max():
        return track
    (x0, y0), (x1, y1) = seen[0, :2], seen[-1, :2]
    if min(x0, y0, x1, y1) <= TINY or abs(skew[-1]) > 1e-4 * min(x1, y1):
        return track
    size = np.sqrt(np.maximum(x * y - skew ** 2, 0.0) / (x1 * y1))
    alike = abs(x0 * y1 - x1 * y0) <= 1e-4 * x0 * y1 and abs(skew[0]) <= 1e-4 * min(x0, y0)
    if size[0] <= TINY or abs(math.log(size[0])) <= (1e-4 if alike else GROWS):
        return track
    base = np.array(track.base, dtype=np.float64)
    base[:, :, 2] *= size[:, None]
    end = track.end_base
    if end is not None:
        a, b, _skew, _tall = plane(end, split_card(np.asarray(end, dtype=np.float64)[None])[0][0])
        end = np.array(end, dtype=np.float64)
        end[:, 2] *= np.sqrt(a * b / (x1 * y1))
    return replace(track, base=base, end_base=end)


def on_reference_screen(track: MotionTrack, screen) -> MotionTrack:
    """A trilha gravada em uma tela qualquer, com os pixels levados para a tela em que os limites foram medidos."""
    scale = SHORT_SIDE / float(min(screen))
    if abs(scale - 1.0) < 1e-9:
        return track
    wide = tuple(int(round(v * scale)) for v in screen)
    middle, center = np.asarray(screen, dtype=np.float64) * 0.5, np.asarray(wide, dtype=np.float64) * 0.5

    def moved(points):
        return None if points is None else (np.asarray(points, dtype=np.float64) - middle) * scale + center

    return replace(
        track, camera=None if track.camera is None else replace(track.camera, screen=wide), px=moved(track.px), finger=moved(track.finger),
        trails=None if track.trails is None else [[moved(line).tolist() for line in item if len(line)] for item in track.trails],
        meta={**track.meta, "tela_gravada": [int(v) for v in screen]},
    )


# ---------------------------------------------------------------------- leitura e escrita

def _rows_to_track(name: str, rows: list[dict[str, Any]], y_up: bool, camera: Camera | None, screen, info: dict[str, Any]) -> MotionTrack:
    turn = Y_TO_Z if y_up else np.eye(3)
    if not isinstance(rows, list) or not rows or not all(isinstance(row, dict) for row in rows):
        raise ValueError(f"{name}: os quadros precisam ser uma lista de objetos com t, pos e base")
    for i, row in enumerate(rows):
        missing = [key for key in ("t", "pos", "base") if key not in row]
        if missing:
            raise ValueError(f"{name}: o quadro {i} nao traz {', '.join(missing)}")
    phases = [r.get("fase", FLIGHT) for r in rows]
    cut = next((i for i, p in enumerate(phases) if p == FLIGHT), None)
    if cut is None:
        raise ValueError(f"{name}: a gravacao nao tem nenhum quadro de voo")
    if any(p != FLIGHT for p in phases[cut:]):
        raise ValueError(f"{name}: ha arraste depois do voo; grave um lancamento por trilha")

    def column(key: str) -> np.ndarray | None:
        return np.array([r[key] for r in rows], dtype=np.float64) if all(r.get(key) is not None for r in rows) else None

    pos = np.array([r["pos"] for r in rows], dtype=np.float64) @ turn.T
    base = turn @ np.swapaxes(np.array([r["base"] for r in rows], dtype=np.float64).reshape(-1, 3, 3), 1, 2)
    if all(r.get("camera") for r in rows):
        cams = [camera_from_dict(r["camera"], screen, y_up) for r in rows]
        camera = Camera(np.array([c.origin for c in cams]), np.array([c.basis for c in cams]), cams[0].half, screen)
    goal = info.get("pose_final") or {}
    obj = info.get("objeto") or {}
    label = re.fullmatch(r"(.+?)_(.+)_(\d+)", name) or re.fullmatch(r"(.+?)()_(\d+)", name)
    meta = {k: v for k, v in info.items() if k not in ("quadros", "pose_final", "objeto")}
    meta.setdefault("grupo", label.group(1) if label else name)
    meta.setdefault("gesto", label.group(2) if label else "")
    if label:
        meta.setdefault("slot", int(label.group(3)))
    return MotionTrack(
        name=name,
        t=np.array([r["t"] for r in rows], dtype=np.float64),
        pos=pos,
        base=base,
        cut=cut,
        corpo=column("corpo"),
        bend=column("bend"),
        finger=column("dedo"),
        camera=camera,
        px=column("px"),
        size_m=(float(obj.get("largura", 1.0)), float(obj.get("altura", 1.43))),
        stretch_mode=str(obj.get("modo", "plano")),
        outline=np.array(obj["contorno"], dtype=np.float64) if obj.get("contorno") else None,
        end_pos=turn @ np.array(goal["pos"], dtype=np.float64) if goal.get("pos") else None,
        end_base=turn @ np.array(goal["base"], dtype=np.float64).reshape(3, 3).T if goal.get("base") else None,
        trails=[r.get("rastro") or [] for r in rows] if any("rastro" in r for r in rows) else None,
        meta=meta,
    )


def _read_track(name: str, *args) -> MotionTrack:
    try:
        return at_rest(_rows_to_track(name, *args))
    except (TypeError, KeyError, IndexError, AttributeError) as error:
        raise ValueError(f"{name}: campo com valor de tipo ou tamanho errado ({error})") from None


def _find_camera(tracks: dict[str, MotionTrack], screen: tuple[int, int] | None) -> None:
    """A gravação que não diz a câmera, mas traz mundo e tela: confere a do Magispelll e, se não servir, ajusta uma.

    `screen`: a tela da gravação. None é o formato antigo, sempre do Magispelll. No outro, posições em um plano só servem a mais de uma
    câmera, e aí fica sem nenhuma.
    """
    if any(tr.camera is not None or tr.px is None for tr in tracks.values()):
        return
    pos, px = np.concatenate([tr.pos for tr in tracks.values()]), np.concatenate([tr.px for tr in tracks.values()])
    camera = magispelll()
    if screen is not None:
        camera = replace(camera, screen=tuple(int(round(v * SHORT_SIDE / min(screen))) for v in screen))
    error = reprojection_error(camera, pos, px)
    if error > 0.05:
        spread = np.linalg.svd(pos - pos.mean(axis=0), compute_uv=False)
        if screen is not None and (len(pos) < 8 or spread[2] < 1e-3 * spread[0]):
            return
        camera, error = find_camera(pos, px, camera)
    for tr in tracks.values():
        tr.camera = None if error > 2.0 else camera
        tr.meta["erro_camera_px"] = error


def tracks_from_data(data: dict[str, Any], camera: Camera | None = None) -> dict[str, MotionTrack]:
    """Lê os dois formatos: o antigo (nome -> quadros, do Godot, sem câmera) e o `motion-lens.gesto` v2."""
    if not isinstance(data, dict) or data.get("formato", FORMAT) != FORMAT:
        raise ValueError(f"Nao e uma gravacao: formato {data.get('formato')!r}, esperado {FORMAT!r}" if isinstance(data, dict)
                         else "Nao e uma gravacao: o JSON precisa ser um objeto com as trilhas")
    if "formato" in data:
        if int(data.get("versao", 0)) > FORMAT_VERSION:
            raise ValueError(f"Gravacao versao {data['versao']}; este Motion Lens le ate a {FORMAT_VERSION}")
        screen = tuple(int(v) for v in data.get("tela", (1080, 1920)))
        y_up = str(data.get("eixo_vertical", "Y")).upper() == "Y"
        if camera is None and data.get("camera"):
            camera = camera_from_dict(data["camera"], screen, y_up)
        shared = {k: data[k] for k in ("objeto", "origem") if k in data}
        items = data.get("trilhas")
        if not isinstance(items, dict) or not items or not all(isinstance(item, dict) for item in items.values()):
            raise ValueError("A gravacao precisa de 'trilhas': um objeto com pelo menos uma trilha, nome -> quadros")
        tracks = {name: on_reference_screen(_read_track(name, item.get("quadros"), y_up, camera, screen, {**shared, **item}), screen)
                  for name, item in items.items()}
        _find_camera(tracks, screen)
        return tracks

    tracks = {name: _read_track(name, rows, True, None, (1080, 1920), {"origem": "godot"}) for name, rows in data.items()}
    if not tracks:
        raise ValueError("A gravacao nao tem nenhuma trilha")
    if camera is None:
        _find_camera(tracks, None)
    else:
        for tr in tracks.values():
            tr.camera = camera
    return tracks


def read_json(path: str) -> Any:
    """JSON de um arquivo; o erro diz qual arquivo e onde."""
    with open(path, "r", encoding="utf-8") as handle:
        try:
            return json.load(handle)
        except ValueError as error:
            raise ValueError(f"{path} nao e um JSON valido: {error}") from None


def load_tracks(path: str, camera: Camera | None = None) -> dict[str, MotionTrack]:
    return tracks_from_data(read_json(path), camera)


def object_dict(track: MotionTrack) -> dict[str, Any]:
    out = {
        "nome": track.meta.get("objeto_nome", "carta"), "largura": track.size_m[0], "altura": track.size_m[1], "modo": track.stretch_mode,
    }
    if track.outline is not None:
        out["contorno"] = np.asarray(track.outline).tolist()
    return out


def tracks_to_data(tracks: dict[str, MotionTrack], y_up: bool = False) -> dict[str, Any]:
    """Formato v2, sem arredondar: a ida e volta é exata."""
    first = next(iter(tracks.values()))
    back = Y_TO_Z.T if y_up else np.eye(3)

    def nine(m) -> list[float]:
        return (back @ np.asarray(m)).T.ravel().tolist()

    def camera_dict(cam: Camera) -> dict[str, Any]:
        return {**cam.to_dict(), "pos": (back @ cam.origin).tolist(), "base": nine(cam.basis)}

    out: dict[str, Any] = {
        "formato": FORMAT,
        "versao": FORMAT_VERSION,
        "eixo_vertical": "Y" if y_up else "Z",
        "tela": list(first.camera.screen if first.camera is not None else (1080, 1920)),
        "objeto": object_dict(first),
        "trilhas": {},
    }
    if first.camera is not None and not first.camera.moving:
        out["camera"] = camera_dict(first.camera)
    for name, tr in tracks.items():
        rows = []
        for i in range(len(tr)):
            row: dict[str, Any] = {
                "t": float(tr.t[i]),
                "fase": DRAG if i < tr.cut else FLIGHT,
                "pos": (back @ tr.pos[i]).tolist(),
                "base": nine(tr.base[i]),
            }
            for key, values in (("dedo", tr.finger), ("px", tr.px), ("corpo", tr.corpo)):
                if values is not None:
                    row[key] = np.asarray(values[i]).tolist()
            if tr.bend is not None:
                row["bend"] = float(tr.bend[i])
            if tr.trails is not None:
                row["rastro"] = tr.trails[i]
            if tr.camera is not None and tr.camera.moving:
                row["camera"] = camera_dict(tr.camera.at_sample(i))
            rows.append(row)
        item = {k: v for k, v in tr.meta.items() if isinstance(v, (str, int, float, bool, list, dict)) and k != "origem"}
        if object_dict(tr) != out["objeto"]:
            item["objeto"] = object_dict(tr)
        # Só a pose declarada: o último quadro não vale como slot
        goal = {}
        if tr.end_pos is not None:
            goal["pos"] = (back @ tr.goal_pos).tolist()
        if tr.end_base is not None:
            goal["base"] = nine(tr.goal_base)
        if goal:
            item["pose_final"] = goal
        item["quadros"] = rows
        out["trilhas"][name] = item
    return out


def save_tracks(path: str, tracks: dict[str, MotionTrack], y_up: bool = False) -> str:
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(tracks_to_data(tracks, y_up), handle, ensure_ascii=False)
    return path


# ---------------------------------------------------------------------- velocidades

def gesture_velocity(track: MotionTrack, window: float = 0.050, points: np.ndarray | None = None) -> np.ndarray:
    """Velocidade da carta na tela, em px/s, no fim do arraste: reta ajustada à janela, para um quadro ruim não mandar.
    `points`: outro caminho na tela para medir no lugar do da carta, como o do dedo."""
    points = track.px if points is None else points
    if not track.has_gesture or points is None:
        return np.zeros(2)
    i = track.cut
    part = track.t[:i] >= track.release_time - window - 1e-6
    if np.sum(part) < 2:
        part[max(0, i - 2):i] = True
    t, p = track.t[:i][part], np.asarray(points, dtype=np.float64)[:i][part]
    if len(t) < 2:
        return np.zeros(2)
    c = t - t.mean()
    return (c @ p) / max(float(c @ c), 1e-12)


def step_px(track: MotionTrack) -> np.ndarray:
    """Quanto a carta andou na tela para chegar em cada amostra."""
    d = norm(np.diff(np.asarray(track.px), axis=0))
    return np.concatenate(([0.0], d))
