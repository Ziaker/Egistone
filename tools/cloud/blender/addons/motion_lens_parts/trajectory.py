"""Trilha de movimento de um objeto rígido ou carta: leitura, câmera, rotação exata e reamostragem.

Tudo é medido em segundos. A trilha é cortada no instante de soltar: a última pose do arraste é também a
primeira do voo, e nenhuma interpolação atravessa esse ponto (senão o defeito some dentro da curva).
"""
from __future__ import annotations

from dataclasses import dataclass, field, replace
import json
import math
import os
import sys
from typing import Any

import numpy as np

if __package__:
    from .throw.camera import Camera, camera_from_dict
    from .throw.track import FORMAT, FORMAT_VERSION, tracks_from_data
else:       # este arquivo também se usa sozinho, sem o Blender: por `import trajectory` ou pelo caminho dele
    _here = os.path.dirname(os.path.abspath(__file__))
    if _here not in sys.path:
        sys.path.append(_here)
    from throw.camera import Camera, camera_from_dict
    from throw.track import FORMAT, FORMAT_VERSION, tracks_from_data


REFERENCE_FPS = 60.0
FINE_RATE = 240.0
CARD_SIZE = (1.0, 1.43)
# Godot (Y para cima) -> Blender (Z para cima): (x, y, z) -> (x, -z, y)
GODOT_TO_BLENDER = np.array(((1.0, 0.0, 0.0), (0.0, 0.0, -1.0), (0.0, 1.0, 0.0)))


@dataclass(slots=True)
class ScreenCamera:
    """Câmera de furo: `basis` tem nas colunas direita, cima e trás; `half_x` é a tangente do meio ângulo horizontal."""

    origin: np.ndarray
    basis: np.ndarray
    half_x: float
    size: tuple[float, float]
    center: tuple[float, float] | None = None
    error_px: float = 0.0

    @property
    def focal(self) -> float:
        return self.size[0] * 0.5 / self.half_x

    def project(self, points: np.ndarray) -> np.ndarray:
        local = (np.asarray(points, dtype=np.float64) - self.origin) @ self.basis
        depth = np.maximum(-local[..., 2], 1e-6)
        cx, cy = self.center or (self.size[0] * 0.5, self.size[1] * 0.5)
        return np.stack((cx + local[..., 0] * self.focal / depth, cy - local[..., 1] * self.focal / depth), axis=-1)

    def depth(self, points: np.ndarray) -> np.ndarray:
        return -((np.asarray(points, dtype=np.float64) - self.origin) @ self.basis)[..., 2]

    def unproject(self, px: np.ndarray, depth: float) -> np.ndarray:
        cx, cy = self.center or (self.size[0] * 0.5, self.size[1] * 0.5)
        px = np.asarray(px, dtype=np.float64)
        local = np.stack(((px[..., 0] - cx) * depth / self.focal, (cy - px[..., 1]) * depth / self.focal,
                          np.full(px.shape[:-1], -depth)), axis=-1)
        return self.origin + local @ self.basis.T

    def transformed(self, matrix: np.ndarray) -> "ScreenCamera":
        return replace(self, origin=matrix @ self.origin, basis=matrix @ self.basis)


@dataclass(slots=True)
class MotionTrack:
    name: str
    t: np.ndarray                       # (n,)
    pos: np.ndarray                     # (n, 3)
    matrix: np.ndarray                  # (n, 3, 3), colunas = eixos, com escala e cisalhamento
    body: np.ndarray                    # (n, 2) esticão extra em X e Y
    bend: np.ndarray | None = None      # (n,) curvatura
    finger: np.ndarray | None = None    # (n, 2) na tela
    release: int | None = None          # índice da última pose com o dedo; o voo começa nela
    camera: ScreenCamera | None = None
    size: tuple[float, float] = CARD_SIZE
    target: dict[str, Any] = field(default_factory=dict)
    first_frame: float = 0.0            # quadro do Blender (ou linha da gravação) da amostra 0
    frame_rate: float = REFERENCE_FPS
    trail: np.ndarray | None = None     # (n,) comprimento em pixels coberto por rastro, se a fonte informar
    # O que a fonte declara e só quem dá a nota usa (`prop_bridge.throw_track`): slot, pose_final, contorno... Em "amostras",
    # o que veio por quadro (px, rastro, câmera): só vale enquanto `pos` for a mesma lista em que foi lido
    extra: dict[str, Any] = field(default_factory=dict)

    @property
    def z_up(self) -> bool:
        """O mundo da trilha: Z para cima (Blender) ou Y para cima (gravação do Godot)."""
        return self.target.get("eixo_vertical", "Y" if self.target.get("source") == "json" else "Z") == "Z"

    @property
    def release_time(self) -> float | None:
        return None if self.release is None else float(self.t[self.release])

    @property
    def duration(self) -> float:
        return float(self.t[-1] - self.t[0])

    def frame_at(self, time: float) -> int:
        """Quadro da fonte em que o instante aparece na tela."""
        if self.target.get("source") == "json":
            return int(min(np.searchsorted(self.t, time - 1e-6), len(self.t) - 1))
        return int(round(self.first_frame + (time - float(self.t[0])) * self.frame_rate))


# ------------------------------------------------------------------ rotação

def decompose(matrix: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Separa rotação de escala e esticão sem que o esticão contamine o giro.

    O eixo Z da carta (a normal) dá a inclinação; o giro no plano sai da decomposição polar 2x2 de X e Y.
    Para uma matriz comum (rotação e escala) o resultado é idêntico ao tradicional.
    Devolve rotações (n, 3, 3) e escalas (n, 3): X, Y do esticão no plano e Z uniforme.
    """
    m = np.asarray(matrix, dtype=np.float64)
    single = m.ndim == 2
    m = m[None] if single else m
    x, y, z = m[:, :, 0], m[:, :, 1], m[:, :, 2]
    length = np.linalg.norm(z, axis=1)
    side = np.cross(x, y)
    gone = ~(length > 1e-9) & ~(np.linalg.norm(side, axis=1) > 1e-12)
    if np.any(gone):                        # sem tamanho não há rotação: vale a do quadro bom mais próximo, com o tamanho que ficou
        good = np.flatnonzero(~gone)
        rot = np.tile(np.eye(3), (len(m), 1, 1))
        scl = np.stack((np.linalg.norm(x, axis=1), np.linalg.norm(y, axis=1), length), axis=1)
        if len(good):
            rot[good], scl[good] = decompose(m[good])
            lost = np.flatnonzero(gone)
            rot[lost] = rot[good[np.argmin(np.abs(lost[:, None] - good[None, :]), axis=1)]]
        return (rot[0], scl[0]) if single else (rot, scl)
    lost = ~(length > 1e-9)                 # sem o eixo Z, a normal sai dos outros dois
    n = np.where(lost[:, None], side / np.maximum(np.linalg.norm(side, axis=1), 1e-12)[:, None], z / np.where(lost, 1.0, length)[:, None])
    u = np.cross(np.where(np.abs(n[:, 1:2]) < 0.9, (0.0, 1.0, 0.0), (1.0, 0.0, 0.0)), n)
    u /= np.linalg.norm(u, axis=1)[:, None]
    plane = np.stack((u, np.cross(n, u)), axis=1)
    flat = plane @ m[:, :, :2]
    flat[np.linalg.det(flat) < 0.0, :, 0] *= -1.0       # espelhada: desfaz sempre no mesmo eixo, senão o giro pularia de um quadro para o outro
    left, _sing, right = np.linalg.svd(flat)
    left[np.linalg.det(left @ right) < 0.0, :, 1] *= -1.0       # achatada: mantém uma rotação própria
    turn = left @ right
    rot = np.concatenate((np.swapaxes(plane, 1, 2) @ turn, n[:, :, None]), axis=2)
    scl = np.concatenate((np.linalg.norm(np.swapaxes(turn, 1, 2) @ flat, axis=1), length[:, None]), axis=1)
    return (rot[0], scl[0]) if single else (rot, scl)


def rest_shape(track: "MotionTrack", varying: float | None = 1.0) -> np.ndarray:
    """Proporção de repouso em X e Y. Escala que nunca muda é o formato da peça, não esticão.

    Quando muda e passa por 1, o repouso é 1; se nunca passa, vale `varying` (None = a mediana).
    """
    scale = decompose(track.matrix)[1]
    ratio = scale[:, :2] / scale[:, 2:] * track.body
    out = np.ones(2)
    for k in (0, 1):
        low, high = float(ratio[:, k].min()), float(ratio[:, k].max())
        if high - low <= 1e-4 * high:
            out[k] = float(np.median(ratio[:, k]))
        elif not low - 1e-3 <= 1.0 <= high + 1e-3:
            out[k] = float(np.median(ratio[:, k])) if varying is None else varying
    return out


def apply_contract(track: "MotionTrack", spec: dict[str, Any] | None) -> "MotionTrack":
    """Aplica `piece_size` e `release` (linha da gravação, contando de 0) do contrato a uma trilha vinda de JSON."""
    spec = spec or {}
    if track.target.get("source") != "json":
        return track
    if spec.get("piece_size"):
        width, height = (float(v) for v in spec["piece_size"])
        if min(width, height) <= 0.0:
            raise ValueError("piece_size precisa de largura e altura maiores que zero")
        track = replace(track, size=(width, height))
    if spec.get("release") is not None:
        row = int(spec["release"])
        if not 0 < row < len(track.t) - 1:
            raise ValueError(f"O instante de soltar (quadro {row}) esta fora da gravacao '{track.name}' (0 a {len(track.t) - 1})")
        track = replace(track, release=row)
    return track


def to_quats(rot: np.ndarray) -> np.ndarray:
    """Matrizes -> quaternions (w, x, y, z), sempre do lado do anterior: q e -q são a mesma rotação."""
    out = np.empty((len(rot), 4))
    for i, m in enumerate(rot):
        k = np.array((
            (m[0, 0] + m[1, 1] + m[2, 2], m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1]),
            (0.0, m[0, 0] - m[1, 1] - m[2, 2], m[0, 1] + m[1, 0], m[0, 2] + m[2, 0]),
            (0.0, 0.0, m[1, 1] - m[0, 0] - m[2, 2], m[1, 2] + m[2, 1]),
            (0.0, 0.0, 0.0, m[2, 2] - m[0, 0] - m[1, 1]),
        ))
        _vals, vecs = np.linalg.eigh(k + np.triu(k, 1).T)
        out[i] = vecs[:, -1]
    return align_quats(out)


def align_quats(quats: np.ndarray) -> np.ndarray:
    out = np.array(quats, dtype=np.float64)
    for i in range(1, len(out)):
        if float(out[i] @ out[i - 1]) < 0.0:
            out[i] = -out[i]
    return out


def quats_to_matrices(q: np.ndarray) -> np.ndarray:
    q = np.asarray(q, dtype=np.float64)
    q = q / np.linalg.norm(q, axis=-1, keepdims=True)
    w, x, y, z = np.moveaxis(q, -1, 0)
    return np.stack((
        np.stack((1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)), -1),
        np.stack((2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)), -1),
        np.stack((2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)), -1),
    ), -2)


def rotation_steps(rot: np.ndarray) -> np.ndarray:
    """Vetor de rotação (graus, no espaço do mundo) entre poses vizinhas, sempre pelo caminho mais curto."""
    q = to_quats(rot)
    a, b = q[:-1], q[1:]
    w = np.einsum("ij,ij->i", a, b)
    vec = a[:, :1] * b[:, 1:] - b[:, :1] * a[:, 1:] - np.cross(b[:, 1:], a[:, 1:])
    sign = np.where(w < 0.0, -1.0, 1.0)
    size = np.linalg.norm(vec, axis=1)
    angle = np.degrees(2.0 * np.arctan2(size, np.abs(w)))
    return vec * (sign * angle / np.maximum(size, 1e-12))[:, None]


# ------------------------------------------------------------------ reamostragem

def _hermite(t: np.ndarray, values: np.ndarray, times: np.ndarray) -> np.ndarray:
    """Cúbica por trechos com derivadas de três pontos (de um lado só nas pontas)."""
    v = np.asarray(values, dtype=np.float64)
    flat = v.reshape(len(v), -1)
    if len(t) == 1:
        return np.repeat(v, len(times), axis=0)
    h = np.diff(t)
    slope = np.diff(flat, axis=0) / h[:, None]
    d = np.empty_like(flat)
    if len(t) == 2:
        d[:] = slope[0]
    else:
        d[1:-1] = (slope[:-1] * h[1:, None] + slope[1:] * h[:-1, None]) / (h[1:] + h[:-1])[:, None]
        d[0] = slope[0] + (slope[0] - slope[1]) * h[0] / (h[0] + h[1])
        d[-1] = slope[-1] + (slope[-1] - slope[-2]) * h[-1] / (h[-1] + h[-2])
    i = np.clip(np.searchsorted(t, times, side="right") - 1, 0, len(t) - 2)
    s = np.clip((times - t[i]) / h[i], 0.0, 1.0)[:, None]
    hh = h[i][:, None]
    out = ((1 + 2 * s) * (1 - s) ** 2 * flat[i] + s * (1 - s) ** 2 * hh * d[i]
           + s * s * (3 - 2 * s) * flat[i + 1] + s * s * (s - 1) * hh * d[i + 1])
    return out.reshape((len(times),) + v.shape[1:])


def _split(track: MotionTrack, times: np.ndarray, values: np.ndarray, side: str) -> np.ndarray:
    cut = track.release
    if cut is None or cut <= 0 or cut >= len(track.t) - 1:
        return _hermite(track.t, values, times)
    edge = track.t[cut]
    before = times < edge if side == "after" else times <= edge
    out = np.empty((len(times),) + np.asarray(values).shape[1:])
    if before.any():
        out[before] = _hermite(track.t[:cut + 1], values[:cut + 1], times[before])
    if (~before).any():
        out[~before] = _hermite(track.t[cut:], values[cut:], times[~before])
    return out


def resample(track: MotionTrack, times: np.ndarray) -> MotionTrack:
    """Trilha nos instantes pedidos. Nas amostras originais devolve exatamente o que foi gravado."""
    times = np.asarray(times, dtype=np.float64)
    rot, _ = decompose(track.matrix)
    quats = to_quats(rot)
    shape = np.einsum("nji,njk->nik", rot, track.matrix)    # esticão no espaço da carta
    new_rot = quats_to_matrices(_split(track, times, quats, "after"))
    matrix = np.einsum("nij,njk->nik", new_rot, _split(track, times, shape, "after"))

    def channel(values):
        return None if values is None else _split(track, times, values, "after")

    release = None
    if track.release is not None:
        release = int(np.argmin(np.abs(times - track.release_time)))
    return replace(track, t=times, pos=channel(track.pos), matrix=matrix, body=channel(track.body),
                   bend=channel(track.bend), finger=channel(track.finger), release=release, trail=channel(track.trail))


def grid(track: MotionTrack, rate: float) -> np.ndarray:
    """Instantes a `rate` por segundo, alinhados ao instante de soltar (ou ao começo)."""
    anchor = track.release_time if track.release is not None else float(track.t[0])
    eps = 1e-6
    back = int(math.floor((anchor - track.t[0]) * rate + eps))
    ahead = int(math.floor((track.t[-1] - anchor) * rate + eps))
    return anchor + np.arange(-back, ahead + 1) / rate


# ------------------------------------------------------------------ gravações JSON

def fit_camera(points: np.ndarray, pixels: np.ndarray, size: tuple[float, float]) -> ScreenCamera:
    """Descobre a câmera a partir dos pares posição no mundo / pixel que a própria gravação traz."""
    p = np.asarray(points, dtype=np.float64)
    q = np.asarray(pixels, dtype=np.float64)
    mean, spread = p.mean(0), max(float(np.abs(p - p.mean(0)).max()), 1e-9)
    homo = np.column_stack(((p - mean) / spread, np.ones(len(p))))
    half = max(size) * 0.5
    qn = (q - np.array(size) * 0.5) / half
    zero = np.zeros_like(homo)
    a = np.vstack((np.hstack((homo, zero, -qn[:, :1] * homo)), np.hstack((zero, homo, -qn[:, 1:] * homo))))
    sing, vh = np.linalg.svd(a, full_matrices=False)[1:]
    if sing[-2] < 1e-7 * sing[0]:
        raise ValueError("As posicoes gravadas estao num plano so: nao da para descobrir a camera")
    proj = vh[-1].reshape(3, 4)
    left, shift = proj[:, :3] / spread, proj[:, 3] - proj[:, :3] @ mean / spread
    origin = -np.linalg.solve(left, shift)
    scale = np.linalg.norm(left[2])
    if float(np.mean((p - origin) @ left[2])) < 0.0:
        scale = -scale
    left = left / scale
    back = -left[2]
    center = np.array((left[0] @ left[2], left[1] @ left[2]))
    rx, ry = left[0] - center[0] * left[2], left[1] - center[1] * left[2]
    focal = 0.5 * (np.linalg.norm(rx) + np.linalg.norm(ry))
    right = rx / np.linalg.norm(rx)
    up = np.cross(back, right)
    camera = ScreenCamera(origin, np.column_stack((right, up, back)), size[0] * 0.5 / (focal * half), tuple(size),
                          (size[0] * 0.5 + center[0] * half, size[1] * 0.5 + center[1] * half))
    camera.error_px = float(np.linalg.norm(camera.project(p) - q, axis=1).max())
    return camera


def _to_godot(row: dict[str, Any]) -> dict[str, Any]:
    """O mesmo quadro com o mundo de Z para cima levado para Y para cima. Os eixos da própria carta não mudam."""
    back = GODOT_TO_BLENDER
    return {**row, "pos": np.asarray(row["pos"], dtype=np.float64) @ back,
            "base": (np.asarray(row["base"], dtype=np.float64).reshape(3, 3) @ back).ravel()}


def _unwrap(data: dict[str, Any]) -> tuple[dict[str, list], dict[str, dict[str, Any]], tuple[float, float], Camera | None]:
    """Abre o formato do gravador (`motion-lens.gesto`): quadros por nome, o que cada trilha declara, tela e câmera parada."""
    if data.get("formato", FORMAT) != FORMAT or int(data.get("versao", FORMAT_VERSION)) > FORMAT_VERSION:
        raise ValueError(f"Formato {data.get('formato')!r} versao {data.get('versao')}; este Motion Lens le {FORMAT!r} ate a {FORMAT_VERSION}")
    screen = tuple(float(v) for v in data.get("tela", (1080.0, 1920.0)))
    y_up = str(data.get("eixo_vertical", "Y")).upper() == "Y"
    camera = camera_from_dict(data["camera"], screen, y_up) if data.get("camera") else None
    rows, known = {}, {}
    for name, item in data["trilhas"].items():
        if not isinstance(item, dict) or not isinstance(item.get("quadros"), list):
            raise ValueError(f"Gravacao '{name}': falta a lista 'quadros'")
        rows[name] = item["quadros"] if y_up else [_to_godot(row) for row in item["quadros"]]
        info = {**{key: data[key] for key in ("objeto", "origem") if key in data}, **{k: v for k, v in item.items() if k != "quadros"}}
        goal = info.get("pose_final")
        if goal and not y_up:
            info["pose_final"] = {k: v.tolist() for k, v in _to_godot({"pos": (0, 0, 0), "base": np.eye(3), **goal}).items() if k in goal}
        if item["quadros"] and all(row.get("camera") for row in item["quadros"]):
            eyes = [camera_from_dict(row["camera"], screen, y_up) for row in item["quadros"]]
            info["camera_por_quadro"] = Camera(np.array([e.origin for e in eyes]), np.array([e.basis for e in eyes]), eyes[0].half, screen)
        info["eixo_gravado"] = "Y" if y_up else "Z"
        known[name] = info
    return rows, known, screen, camera


def _longest_line(lines: list[Any]) -> float:
    """Comprimento, em pixels, da linha mais comprida do rastro de um quadro."""
    return max((float(np.linalg.norm(np.diff(np.asarray(line, dtype=np.float64), axis=0), axis=1).sum()) for line in lines if len(line) > 1),
               default=0.0)


def load_gesture_tracks(source: Any, screen: tuple[float, float] = (1080.0, 1920.0),
                        size: tuple[float, float] = CARD_SIZE) -> dict[str, MotionTrack]:
    """Lê uma gravação (caminho, texto ou dict) e devolve uma trilha por lançamento, no espaço do Godot.

    Aceita os dois formatos: o de `gesto_giro.json`, {nome: [quadro, ...]}, e o do gravador (`motion-lens.gesto`), que já
    traz câmera, tela, medidas da peça e pose do slot. O que ele declara vale mais que `screen` e `size`.
    """
    data = source
    if isinstance(source, str):
        if source.lstrip()[:1] == "{":
            data = json.loads(source)
        else:
            with open(source, "r", encoding="utf-8") as handle:
                data = json.load(handle)
    if not isinstance(data, dict) or not data:
        raise ValueError("Gravacao vazia ou fora do formato: esperado um dicionario de listas")
    known: dict[str, dict[str, Any]] = {}
    declared: Camera | None = None
    # Quem dá a nota lê o mesmo arquivo com o leitor dele, e a regra do que é uma gravação válida é uma só
    wrapped = "formato" in data or isinstance(data.get("trilhas"), dict)
    usual = tuple(map(float, screen)) == (1080.0, 1920.0) and tuple(map(float, size)) == CARD_SIZE
    read = tracks_from_data({"formato": FORMAT, **data} if wrapped else data) if wrapped or usual else {}
    if isinstance(data.get("trilhas"), dict) or "formato" in data:
        if not isinstance(data.get("trilhas"), dict) or not data["trilhas"]:
            raise ValueError(f"Nao e uma gravacao: formato {data.get('formato')!r}, sem 'trilhas'")
        data, known, screen, declared = _unwrap(data)
    rows_all = [row for rows in data.values() for row in rows]
    camera, blind = None, ""
    if declared is not None:
        camera = ScreenCamera(declared.origin, declared.basis, declared.half, screen).transformed(GODOT_TO_BLENDER.T)
    elif all(row.get("px") is not None for row in rows_all) and len(rows_all) >= 8 and not any("camera_por_quadro" in item for item in known.values()):
        try:
            camera = fit_camera([r["pos"] for r in rows_all], [r["px"] for r in rows_all], screen)
        except ValueError as error:
            blind = str(error)
        if camera is not None and camera.error_px > 1.0:
            raise ValueError(f"A camera nao explica os pixels gravados (erro de {camera.error_px:.2f} px)")
    out: dict[str, MotionTrack] = {}
    for name, rows in data.items():
        if len(rows) < 2:
            raise ValueError(f"Gravacao '{name}' tem menos de 2 quadros")
        t = np.array([r["t"] for r in rows], dtype=np.float64)
        if np.any(np.diff(t) <= 0.0):
            raise ValueError(f"Gravacao '{name}': o tempo nao avanca em todos os quadros")
        phases = [r.get("fase", "voo") for r in rows]
        flight = phases.index("voo") if "voo" in phases else None
        release = flight - 1 if flight else None
        info = dict(known.get(name, {}))
        piece, eyes = info.get("objeto") or {}, info.pop("camera_por_quadro", None)
        lines = [r.get("rastro") or [] for r in rows] if any("rastro" in r for r in rows) else None
        trail = np.array([r["rastro_px"] for r in rows], dtype=np.float64) if all("rastro_px" in r for r in rows) else None
        pos = np.array([r["pos"] for r in rows], dtype=np.float64)
        target = {"name": name, "type": "GRAVACAO", "bone": None, "source": "json", "how": "gravacao pedida pelo nome"}
        if eyes is not None:
            target["sem_camera"] = "a camera se move ou troca durante a animacao: esta medida so vale com camera parada"
        elif blind:
            target["sem_camera"] = blind

        def column(key: str) -> np.ndarray | None:
            return np.array([r[key] for r in rows], dtype=np.float64) if all(r.get(key) is not None for r in rows) else None

        samples = {"pos": pos, "rastro": lines, "camera": eyes, "px": column("px")}
        body = column("corpo")
        out[name] = MotionTrack(
            name=name, t=t, pos=pos,
            matrix=np.array([np.array(r["base"], dtype=np.float64).reshape(3, 3).T for r in rows]),
            body=np.ones((len(rows), 2)) if body is None else body, bend=column("bend"), finger=column("dedo"),
            release=release, camera=None if eyes is not None else camera,
            size=(float(piece.get("largura", size[0])), float(piece.get("altura", size[1]))),
            target=target, frame_rate=float(1.0 / np.median(np.diff(t))),
            trail=trail if lines is None or trail is not None else np.array([_longest_line(item) for item in lines]),
            extra={**info, "amostras": samples},
        )
        if name in read:
            samples["lida"], samples["de"] = read[name], parts_of(out[name])
    return out


def parts_of(track: MotionTrack) -> tuple[Any, ...]:
    """O que faz a trilha ser a mesma que foi lida: trocada qualquer uma destas partes, já é outra."""
    return track.t, track.pos, track.matrix, track.body, track.bend, track.finger, track.camera, track.size


def track_to_rows(track: MotionTrack) -> list[dict[str, Any]]:
    """O inverso de load_gesture_tracks: serve para criar trilhas de teste e salvar reamostragens."""
    px = track.camera.project(track.pos) if track.camera else None
    rows = []
    for i, time in enumerate(track.t):
        row: dict[str, Any] = {
            "t": float(time),
            "fase": "arraste" if track.release is not None and i <= track.release else "voo",
            "pos": track.pos[i].tolist(),
            "base": track.matrix[i].T.reshape(-1).tolist(),
            "corpo": track.body[i].tolist(),
        }
        if track.bend is not None:
            row["bend"] = float(track.bend[i])
        if track.finger is not None:
            row["dedo"] = track.finger[i].tolist()
        if px is not None:
            row["px"] = px[i].tolist()
        rows.append(row)
    return rows


# ------------------------------------------------------------------ geometria na tela

def card_points(track: MotionTrack, columns: int = 2, rows: int = 9) -> np.ndarray:
    """Pontos da carta no mundo (n, rows, columns, 3), com esticão e curvatura."""
    xs = np.linspace(-0.5, 0.5, columns) * track.size[0]
    ys = np.linspace(-0.5, 0.5, rows) * track.size[1]
    gx, gy = np.meshgrid(xs, ys)
    n = len(track.t)
    bend = np.zeros(n) if track.bend is None else track.bend
    unit = gy / (track.size[1] * 0.5)
    local = np.stack((
        gx[None] * track.body[:, 0, None, None],
        gy[None] * track.body[:, 1, None, None],
        bend[:, None, None] * (unit ** 2 - 0.33)[None],
    ), axis=-1)
    return np.einsum("nij,nrcj->nrci", track.matrix, local) + track.pos[:, None, None, :]


def path_of(track: MotionTrack) -> tuple[np.ndarray, np.ndarray, str]:
    """Caminho medido, largura da peça na mesma unidade e a unidade: pixels com câmera, senão metros."""
    _rot, scale = decompose(track.matrix)
    width = np.maximum(scale[:, 2] * track.size[0], 1e-9)
    if track.camera is None:
        return track.pos, width, "m"
    return track.camera.project(track.pos), width * track.camera.focal / track.camera.depth(track.pos), "px"
