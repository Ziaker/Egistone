"""Evidências de um objeto lançado: folha de quadros, caminhos, curvas e vídeo, sem janela e sem placa de vídeo.

As imagens saem da mesma trilha que foi medida, projetada pela câmera da gravação. O que elas mostram é o
movimento, não o acabamento do jogo: rastro, faíscas e giz não aparecem.
"""
from __future__ import annotations

import hashlib
import os
import shutil
import tempfile
from typing import Any

import blf
import bpy
import imbuf
import numpy as np

from .graphs import tick_text
from .models import SEVERITY_INFO
from .throw.evidence_words import accents
from .trajectory import MotionTrack, REFERENCE_FPS, card_points, decompose, grid, path_of, resample, rotation_steps


SURFACE = (0x19, 0x19, 0x19)
PANEL = (0x0E, 0x0F, 0x11)
GRID = (0x38, 0x38, 0x38)
INK = (0xEF, 0xEF, 0xEF)
MUTED = (0x9C, 0x9C, 0x9C)
SERIES = ((0x33, 0x8C, 0xED), (0xE7, 0x66, 0x24), (0x00, 0xA8, 0x88))
ALERT = (0xDC, 0x3C, 0x3D)
FINGER = SERIES[1]
CARD = SERIES[0]


class Canvas:
    """Imagem RGB com a origem no alto à esquerda. O texto é escrito ao salvar."""

    def __init__(self, width: int, height: int, color=SURFACE):
        self.px = np.empty((height, width, 3), np.float32)
        self.px[:] = color
        self.texts: list[tuple[str, float, float, float, tuple, str]] = []

    def text(self, value: str, x: float, y: float, size: float = 18, color=INK, align: str = "left") -> None:
        """`y` é a linha de base."""
        self.texts.append((value, x, y, size, color, align))

    def rect(self, x0: int, y0: int, x1: int, y1: int, color) -> None:
        self.px[max(0, y0):max(0, y1), max(0, x0):max(0, x1)] = color

    def blit(self, image: np.ndarray, x: int, y: int) -> None:
        self.px[y:y + image.shape[0], x:x + image.shape[1]] = image

    def save(self, path: str) -> str:
        h, w = self.px.shape[:2]
        buf = imbuf.new((w, h))
        with buf.with_buffer(write=True) as raw:
            view = np.frombuffer(raw, dtype=np.uint8).reshape(h, w, 4)
            view[..., :3] = np.clip(self.px[::-1] + 0.5, 0, 255).astype(np.uint8)
            view[..., 3] = 255
        with blf.bind_imbuf(0, buf):
            for value, x, y, size, color, align in self.texts:
                blf.size(0, size)
                if align != "left":
                    x -= blf.dimensions(0, value)[0] * (0.5 if align == "center" else 1.0)
                blf.position(0, x, h - y, 0)
                blf.color(0, *(c / 255.0 for c in color), 1.0)
                blf.draw_buffer(0, value)
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        imbuf.write(buf, filepath=path)
        buf.free()
        return path


def draw_lines(px: np.ndarray, points: np.ndarray, color, width: float = 2.0, alpha: float = 1.0, closed: bool = False) -> None:
    """Linha contínua suavizada. Trechos com NaN são pulados."""
    pts = np.asarray(points, dtype=np.float64)
    if closed:
        pts = np.vstack((pts, pts[:1]))
    h, w = px.shape[:2]
    half = width * 0.5
    for a, b in zip(pts[:-1], pts[1:]):
        if not (np.all(np.isfinite(a)) and np.all(np.isfinite(b))):
            continue
        x0, y0 = np.floor(np.minimum(a, b) - half - 1).astype(int)
        x1, y1 = np.ceil(np.maximum(a, b) + half + 2).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w), min(y1, h)
        if x0 >= x1 or y0 >= y1:
            continue
        gx, gy = np.arange(x0, x1) + 0.5 - a[0], (np.arange(y0, y1) + 0.5 - a[1])[:, None]
        d = b - a
        along = np.clip((gx * d[0] + gy * d[1]) / max(float(d @ d), 1e-12), 0.0, 1.0)
        cover = np.clip(half + 0.5 - np.hypot(gx - along * d[0], gy - along * d[1]), 0.0, 1.0)[..., None] * alpha
        px[y0:y1, x0:x1] = px[y0:y1, x0:x1] * (1.0 - cover) + np.array(color, np.float32) * cover


def draw_dots(px: np.ndarray, points: np.ndarray, color, radius: float = 4.0, ring=None) -> None:
    for p in np.atleast_2d(points):
        if np.all(np.isfinite(p)):
            if ring is not None:
                draw_lines(px, np.stack((p, p)), ring, 2.0 * radius + 4.0)
            draw_lines(px, np.stack((p, p)), color, 2.0 * radius)


def load_art(path: str) -> np.ndarray:
    buf = imbuf.load(path)
    w, h = buf.size
    if buf.buffer_type != 'BYTE':
        buf.convert_buffer_type('BYTE')
    with buf.with_buffer() as raw:
        out = np.frombuffer(raw, dtype=np.uint8).reshape(h, w, 4)[::-1, :, :3].astype(np.float32).copy()
    buf.free()
    return out


def shrink(art: np.ndarray, across: float) -> np.ndarray:
    """Reduz a arte para perto do tamanho em que ela aparece, para o traço fino não piscar."""
    n = int(art.shape[1] / across)
    if n < 2:
        return art
    h, w = art.shape[0] // n * n, art.shape[1] // n * n
    return art[:h, :w].reshape(h // n, n, w // n, n, 3).mean(axis=(1, 3))


def plain_art(back: bool) -> np.ndarray:
    """Carta sem arte: a frente tem um canto marcado para o giro ser visível; o verso tem um X."""
    art = np.empty((286, 200, 3), np.float32)
    art[:] = (0x24, 0x28, 0x30) if back else (0x2C, 0x4A, 0x6E)
    edge = np.array(((6, 6), (194, 6), (194, 280), (6, 280)), float)
    draw_lines(art, edge, INK, 6.0, closed=True)
    if back:
        draw_lines(art, edge[[0, 2]], MUTED, 6.0)
        draw_lines(art, edge[[1, 3]], MUTED, 6.0)
    else:
        draw_dots(art, np.array((48.0, 52.0)), INK, 20.0)
        draw_lines(art, np.array(((100.0, 210.0), (100.0, 90.0))), INK, 8.0)
        draw_lines(art, np.array(((70.0, 125.0), (100.0, 90.0), (130.0, 125.0))), INK, 8.0)
    return art


def draw_card(px: np.ndarray, corners: np.ndarray, depth: np.ndarray, front: np.ndarray, back: np.ndarray) -> None:
    """Pinta a carta (malha linhas x colunas já projetada), com perspectiva correta, frente, verso e profundidade."""
    h, w = px.shape[:2]
    rows, cols = depth.shape
    zbuf = np.full((h, w), np.inf, np.float32)
    v, u = np.meshgrid(np.linspace(0.0, 1.0, rows), np.linspace(0.0, 1.0, cols), indexing="ij")
    for r in range(rows - 1):
        for c in range(cols - 1):
            quad = ((r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c))
            for tri in ((0, 1, 2), (0, 2, 3)):
                ids = [quad[k] for k in tri]
                p = np.array([corners[i] for i in ids])
                area = (p[1, 0] - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[1, 1] - p[0, 1]) * (p[2, 0] - p[0, 0])
                if abs(area) < 1e-6:
                    continue
                x0, y0 = np.maximum(np.floor(p.min(0)).astype(int), 0)
                x1, y1 = np.minimum(np.ceil(p.max(0)).astype(int) + 1, (w, h))
                if x0 >= x1 or y0 >= y1:
                    continue
                gx, gy = np.arange(x0, x1) + 0.5, (np.arange(y0, y1) + 0.5)[:, None]
                w0 = ((p[1, 0] - gx) * (p[2, 1] - gy) - (p[1, 1] - gy) * (p[2, 0] - gx)) / area
                w1 = ((p[2, 0] - gx) * (p[0, 1] - gy) - (p[2, 1] - gy) * (p[0, 0] - gx)) / area
                w2 = 1.0 - w0 - w1
                inv = np.array([1.0 / depth[i] for i in ids])
                iz = w0 * inv[0] + w1 * inv[1] + w2 * inv[2]
                z = 1.0 / np.maximum(iz, 1e-9)
                on = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6) & (z < zbuf[y0:y1, x0:x1])
                if not on.any():
                    continue
                facing = area < 0.0
                art = front if facing else back
                tu = (w0 * inv[0] * u[ids[0]] + w1 * inv[1] * u[ids[1]] + w2 * inv[2] * u[ids[2]]) * z
                tv = (w0 * inv[0] * v[ids[0]] + w1 * inv[1] * v[ids[1]] + w2 * inv[2] * v[ids[2]]) * z
                if not facing:
                    tu = 1.0 - tu
                ax = np.clip(tu * art.shape[1], 0, art.shape[1] - 1).astype(int)
                ay = np.clip((1.0 - tv) * art.shape[0], 0, art.shape[0] - 1).astype(int)
                px[y0:y1, x0:x1][on] = art[ay, ax][on]
                zbuf[y0:y1, x0:x1][on] = z[on]


class TakeView:
    """Uma trilha preparada para desenhar, a 60 quadros por segundo e com o quadro 0 no instante de soltar."""

    def __init__(self, track: MotionTrack, result: dict[str, Any], art: tuple[np.ndarray, np.ndarray]):
        if track.camera is None:
            why = track.target.get("sem_camera") or "nao tem camera"
            raise ValueError(f"'{track.name}': {why}. As evidencias precisam de uma camera parada")
        self.source, self.result, self.art = track, result, art
        self.ref = resample(track, grid(track, REFERENCE_FPS))
        self.release = self.ref.release or 0
        self.path, self.width, _unit = path_of(self.ref)
        points = card_points(self.ref, 2, 9)
        self.mesh = self.ref.camera.project(points)
        self.depth = self.ref.camera.depth(points)
        self.step = np.concatenate(([0.0], np.linalg.norm(np.diff(self.path, axis=0), axis=1)))
        self.alerts: dict[int, list[str]] = {}
        for issue in result["all_issues"]:
            if "t" in issue.metadata and issue.severity != SEVERITY_INFO:       # aviso sem peso não pinta quadro de vermelho
                i = int(np.argmin(np.abs(self.ref.t - issue.metadata["t"])))
                self.alerts.setdefault(i, []).append(str(issue.metadata.get("canal")))
        flat = self.mesh[-1]
        self.slot = np.array((flat[0, 0], flat[0, -1], flat[-1, -1], flat[-1, 0]))

    @property
    def count(self) -> int:
        return len(self.ref.t)

    def outline(self, i: int) -> np.ndarray:
        m = self.mesh[i]
        return np.vstack((m[:, 0], m[::-1, -1]))

    def label(self, i: int) -> str:
        return f"q{self.source.frame_at(float(self.ref.t[i]))}"

    def draw(self, i: int, width: int, card: bool = True, trail: bool = True, slots=(), oversample: int = 2) -> np.ndarray:
        """Quadro `i` visto pela câmera, com `width` pixels de largura."""
        size = self.ref.camera.size
        k = width * oversample / size[0]
        px = np.empty((int(round(size[1] * k)), width * oversample, 3), np.float32)
        px[:] = PANEL
        for slot in slots:
            draw_lines(px, slot * k, GRID, 2.0 * oversample, closed=True)
        if trail:
            f = self.ref.finger
            if f is not None:
                end = min(i, self.release) + 1
                draw_lines(px, f[:end] * k, FINGER, 1.5 * oversample, 0.8)
            draw_lines(px, self.path[self.release:i + 1] * k, CARD, 1.0 * oversample, 0.7)
        if card:
            across = max(float(self.width[i]) * k, 8.0)
            draw_card(px, self.mesh[i] * k, self.depth[i], *(shrink(art, across) for art in self.art))
        if trail and self.ref.finger is not None and i <= self.release:
            draw_dots(px, self.ref.finger[i] * k, FINGER, 4.0 * oversample, INK)         # por cima da carta, que está debaixo dele
        if oversample > 1:
            h, w = px.shape[0] // oversample * oversample, px.shape[1]
            px = px[:h].reshape(h // oversample, oversample, w // oversample, oversample, 3).mean(axis=(1, 3))
        return px


# ------------------------------------------------------------------ imagens

def render_sheet(view: TakeView, path: str, columns: int = 11, cell: int = 200, before: int = 8, slots=()) -> str:
    """Todos os quadros, dos últimos do arraste até o fim do pouso. Moldura vermelha = quadro com alerta."""
    first = max(0, view.release - before + 1)
    ids = list(range(first, view.count))
    size = view.ref.camera.size
    ch, foot, top = int(round(cell * size[1] / size[0])), 58, 64
    rows = (len(ids) + columns - 1) // columns
    canvas = Canvas(columns * (cell + 8) + 8, top + rows * (ch + foot + 8), SURFACE)
    canvas.text(f"{view.source.name}: todos os quadros a 60 por segundo", 12, 28, 22)
    canvas.text("Vermelho: quadro com alerta. Laranja: dedo. Azul: caminho da carta. px = distância andada desde o quadro anterior.",
                12, 52, 16, MUTED)
    for n, i in enumerate(ids):
        x, y = 8 + (n % columns) * (cell + 8), top + (n // columns) * (ch + foot + 8)
        found = view.alerts.get(i, [])
        if found:
            canvas.rect(x - 3, y - 3, x + cell + 3, y + ch + 3, ALERT)
        elif i == view.release:
            canvas.rect(x - 3, y - 3, x + cell + 3, y + ch + 3, INK)
        canvas.blit(view.draw(i, cell, slots=slots)[:ch], x, y)
        since = (float(view.ref.t[i]) - float(view.ref.t[view.release])) * 1000.0
        canvas.text(f"{view.label(i)}  {since:+.0f} ms", x, y + ch + 19, 15)
        canvas.text(f"{view.step[i]:.0f} px", x + cell, y + ch + 19, 15, MUTED, "right")
        if i == view.release:
            canvas.text("SOLTOU", x, y + ch + 37, 14)
        elif found:
            names = [accents(name.replace("_", " ")) for name in dict.fromkeys(found)]
            canvas.text(", ".join(names[:2]), x, y + ch + 37, 14, (0xF1, 0x8A, 0x59))
            if len(names) > 2:
                canvas.text(", ".join(names[2:4]) + ("..." if len(names) > 4 else ""), x, y + ch + 53, 14, (0xF1, 0x8A, 0x59))
    return canvas.save(path)


def render_paths(rows: list[tuple[str, list[TakeView]]], path: str, cell: int = 520, slots=()) -> str:
    """Dedo e carta na mesma linha, um ponto por quadro, com o instante de soltar marcado."""
    size = rows[0][1][0].ref.camera.size
    ch, top, gap = int(round(cell * size[1] / size[0])), 58, 12
    cols = max(len(views) for _t, views in rows)
    head = 62           # duas linhas: em uma só, a legenda não cabe em uma coluna
    canvas = Canvas(cols * (cell + gap) + gap, head + len(rows) * (ch + top + gap), SURFACE)
    canvas.text("Laranja: dedo. Azul: carta. Círculo branco: instante de soltar.", gap, 26, 16, MUTED)
    canvas.text("Um ponto por quadro (60 por segundo).", gap, 48, 16, MUTED)
    k = cell / size[0]
    for r, (title, views) in enumerate(rows):
        for c, view in enumerate(views):
            x, y = gap + c * (cell + gap), head + r * (ch + top + gap)
            canvas.text(f"{view.source.name}", x, y + 24, 20)
            canvas.text(title, x, y + 46, 16, MUTED)
            px = view.draw(0, cell, card=False, trail=False, slots=slots[r] if slots else (), oversample=1)
            for i in range(view.release, view.count):
                draw_lines(px, view.outline(i) * k, INK, 1.0, 0.16, closed=True)
            p = view.path * k
            draw_lines(px, p, CARD, 2.0)
            if view.ref.finger is not None:
                f = view.ref.finger[:view.release + 1] * k
                draw_lines(px, f, FINGER, 2.0)
                draw_dots(px, f, FINGER, 3.0)
            draw_dots(px, p, CARD, 4.0, PANEL)
            draw_dots(px, p[view.release], INK, 9.0, PANEL)
            draw_dots(px, p[view.release], PANEL, 5.0)
            canvas.blit(px[:ch], x, y + top)
    return canvas.save(path)


def _nice(top: float) -> float:
    if top <= 0.0:
        return 1.0
    base = 10.0 ** np.floor(np.log10(top))
    return float(next(m * base for m in (1.0, 2.0, 2.5, 5.0, 10.0) if m * base >= top - 1e-9))


def curves_of(view: TakeView) -> dict[str, np.ndarray]:
    """Séries por quadro usadas nos gráficos; o valor do quadro i é o que aconteceu entre i-1 e i."""
    ref = view.ref
    move = np.vstack((np.full((1, 2), np.nan), np.diff(view.path, axis=0)))
    speed = np.linalg.norm(move, axis=1) * REFERENCE_FPS
    heading = np.where(speed > 0.5 * view.width, np.degrees(np.arctan2(move[:, 1], move[:, 0])), np.nan)
    rot, scale = decompose(ref.matrix)
    spin = np.concatenate(([np.nan], np.linalg.norm(rotation_steps(rot), axis=1) * REFERENCE_FPS))
    flat = scale[:, :2] / scale[:, 2:] * ref.body
    return {"t": ref.t - ref.t[view.release], "velocidade": speed, "direcao": heading, "giro": spin,
            "esticao": flat[:, 1] / flat[:, 0], "curvatura": ref.bend if ref.bend is not None else np.full(view.count, np.nan)}


def render_curves(rows: list[tuple[str, list[TakeView]]], path: str, before: float = 0.15) -> str:
    """Cinco curvas atravessando o instante de soltar. Uma coluna por conjunto, com a mesma escala vertical."""
    specs = (("velocidade", "Velocidade na tela (px/s)"), ("direcao", "Direção (graus; 0 = direita, -90 = para cima)"),
             ("giro", "Velocidade de giro (graus/s)"), ("esticao", "Esticão (altura ÷ largura; 1 = normal)"),
             ("curvatura", "Curvatura da carta"))
    data = [[curves_of(view) for view in views] for _t, views in rows]
    end = max(float(d["t"][-1]) for col in data for d in col)
    pw, ph, left, gap, top, head = 760, 200, 86, 30, 120, 40
    canvas = Canvas(len(rows) * (pw + left + gap) + 20, top + len(specs) * (ph + head + 14) + 40, SURFACE)
    x_of = lambda t, c: left + c * (pw + left + gap) + (t + before) / (end + before) * pw  # noqa: E731
    for c, (title, views) in enumerate(rows):
        x0 = left + c * (pw + left + gap)
        canvas.text(title, x0, 30, 22)
        x = x0
        for n, view in enumerate(views):
            draw_lines(canvas.px, np.array(((x, 60.0), (x + 26.0, 60.0))), SERIES[n % 3], 4.0)
            canvas.text(view.source.name, x + 34, 66, 17)
            x += 230
        canvas.text("linha tracejada: instante de soltar", x0, 92, 15, MUTED)
    for s, (key, title) in enumerate(specs):
        values = np.concatenate([d[key][d["t"] >= -before - 1e-6] for col in data for d in col])
        values = values[np.isfinite(values)]
        if key == "direcao":
            lo, hi, ticks = -180.0, 180.0, (-180.0, -90.0, 0.0, 90.0, 180.0)
        else:
            low, high = (float(values.min()), float(values.max())) if len(values) else (0.0, 1.0)
            unit = _nice((high - min(low, 0.0)) / 4.0)
            lo = np.floor(min(low, 0.0 if key != "esticao" else low) / unit) * unit
            hi = max(np.ceil(high / unit) * unit, lo + unit)
            ticks = np.arange(lo, hi + unit * 0.5, unit)
        y0 = top + s * (ph + head + 14) + head
        y_of = lambda v: y0 + ph - (v - lo) / (hi - lo) * ph  # noqa: E731
        for c, col in enumerate(data):
            xa, xb = x_of(-before, c), x_of(end, c)
            canvas.text(title, xa, y0 - 12, 17)
            for tick in ticks:
                draw_lines(canvas.px, np.array(((xa, y_of(tick)), (xb, y_of(tick)))), GRID, 1.0)
                canvas.text(tick_text(tick, ticks[1] - ticks[0]), xa - 8, y_of(tick) + 5, 14, MUTED, "right")
            xr = x_of(0.0, c)
            for y in np.arange(y0, y0 + ph, 10.0):
                draw_lines(canvas.px, np.array(((xr, y), (xr, min(y + 6.0, y0 + ph)))), MUTED, 1.5)
            for n, d in enumerate(col):
                use = d["t"] >= -before - 1e-6
                xs, vs = np.array([x_of(t, c) for t in d["t"][use]]), d[key][use].copy()
                pts = np.column_stack((xs, y_of(vs)))
                if key == "direcao":        # a virada de 180 para -180 não é um movimento
                    for i in np.flatnonzero(np.abs(np.diff(vs)) > 180.0)[::-1]:
                        pts = np.insert(pts, i + 1, np.nan, axis=0)
                draw_lines(canvas.px, pts, SERIES[n % 3], 2.0)
                if key == "direcao":
                    draw_dots(canvas.px, pts, SERIES[n % 3], 2.5)
            if s == len(specs) - 1:
                for t in np.arange(-0.1, end + 1e-6, 0.1):
                    canvas.text(f"{t:.1f} s".replace("-0.0", "0.0"), x_of(t, c), y0 + ph + 24, 14, MUTED, "center")
    return canvas.save(path)


# ------------------------------------------------------------------ vídeo

def _mp4_is_complete(path: str) -> bool:
    """O índice (moov) é a última coisa que o MP4 recebe: sem ele, a gravação foi interrompida."""
    if not os.path.isfile(path):
        return False
    with open(path, "rb") as handle:
        spot, end = 0, os.path.getsize(path)
        while spot + 8 <= end:
            handle.seek(spot)
            head = handle.read(16)
            size = int.from_bytes(head[:4], "big")
            if size == 1:
                size = int.from_bytes(head[8:16], "big")
            if head[4:8] == b"moov":
                return spot + size <= end
            if size < 8:
                return False
            spot += size
    return False


def encode_video(frames: list[str], path: str, size: tuple[int, int], fps: int = 60) -> str:
    """Junta PNGs em um MP4 H.264 pelo próprio Blender. A mesma imagem pode aparecer várias vezes."""
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    scene = bpy.data.scenes.new("ML_Video")
    draft = f"{os.path.abspath(path)}.{os.getpid()}.parcial"     # o nome final só aparece com o vídeo inteiro
    try:
        r = scene.render
        r.resolution_x, r.resolution_y, r.resolution_percentage = size[0], size[1], 100
        r.fps, r.fps_base = fps, 1.0
        scene.view_settings.view_transform = 'Standard'
        scene.sequencer_colorspace_settings.name = 'sRGB'
        r.image_settings.media_type = 'VIDEO'
        r.ffmpeg.format, r.ffmpeg.codec = 'MPEG4', 'H264'
        r.ffmpeg.constant_rate_factor, r.ffmpeg.ffmpeg_preset = 'HIGH', 'GOOD'
        r.ffmpeg.gopsize, r.ffmpeg.audio_codec = 30, 'NONE'
        r.use_file_extension = False
        r.filepath = draft
        strip = scene.sequence_editor_create().strips.new_image("quadros", frames[0], 1, 1)
        for item in frames[1:]:
            strip.elements.append(os.path.basename(item))
        strip.frame_final_duration = len(frames)
        scene.frame_start, scene.frame_end = 1, len(frames)
        r.use_sequencer = True
        bpy.ops.render.render(animation=True, scene=scene.name)
    finally:
        bpy.data.scenes.remove(scene)
    if not _mp4_is_complete(draft):
        raise RuntimeError(f"O video nao foi gravado por inteiro em {path}")
    os.replace(draft, path)
    return path


def short_list(names, room: int) -> str:
    """Nomes sem repetir, inteiros, até caber; o resto vira +N."""
    names = [accents(name.replace("_", " ")) for name in dict.fromkeys(names)]
    for count in range(len(names), 0, -1):
        text = ", ".join(names[:count]) + (f" +{len(names) - count}" if count < len(names) else "")
        if len(text) <= room:
            break
    return text


def render_video(rows: list[tuple[str, list[TakeView]]], path: str, cell: int = 360, before: int = 24, slots=()) -> dict[str, Any]:
    """Todas as trilhas lado a lado, alinhadas ao soltar: duas vezes em velocidade normal e uma em 25%."""
    size = rows[0][1][0].ref.camera.size
    ch, top = int(round(cell * size[1] / size[0])), 66
    cols = max(len(views) for _t, views in rows)
    views_all = [view for _t, views in rows for view in views]
    before = min(before, max(view.release for view in views_all))
    after = max(view.count - 1 - view.release for view in views_all)
    width, height = cols * cell, len(rows) * (ch + top) + 40
    width, height = width + width % 2, height + height % 2
    folder = tempfile.mkdtemp(prefix="ml_video_")
    try:
        names: dict[tuple[int, str], str] = {}
        for k in range(-before, after + 1):
            canvas = Canvas(width, height, SURFACE)
            for r, (title, views) in enumerate(rows):
                y = 40 + r * (ch + top)
                for c, view in enumerate(views):
                    i = min(max(view.release + k, 0), view.count - 1)
                    held = i != view.release + k
                    found = [] if held else view.alerts.get(i, [])
                    canvas.text(f"{view.source.name}", c * cell + 8, y + 20, 16)
                    canvas.text(title, c * cell + 8, y + 38, 13, MUTED)
                    state = "arraste" if i <= view.release else f"{view.step[i]:.0f} px neste quadro"
                    canvas.text(f"{view.label(i)}  {state}", c * cell + 8, y + 57, 14, MUTED)
                    if found:
                        canvas.text("alerta: " + short_list(found, 26), c * cell + cell - 8, y + 20, 14, (0xF1, 0x8A, 0x59), "right")
                    px = view.draw(i, cell, slots=slots[r] if slots else ())[:ch]
                    canvas.blit(px, c * cell, y + top)
                    canvas.rect(c * cell + cell - 1, y + top, c * cell + cell, y + top + ch, GRID)
            for speed in ("normal", "25%"):
                label = f"{'velocidade normal' if speed == 'normal' else 'velocidade 25%'}   {k / REFERENCE_FPS * 1000.0:+.0f} ms"
                canvas.texts.append((label, 8, 27, 18, INK, "left"))
                names[(k, speed)] = canvas.save(os.path.join(folder, f"{'n' if speed == 'normal' else 's'}_{k + before:04d}.png"))
                canvas.texts.pop()
        ks = list(range(-before, after + 1))
        normal = [names[(k, "normal")] for k in ks]
        slow = [names[(k, "25%")] for k in ks for _ in range(4)]
        order = [normal[0]] * 20 + normal + [normal[-1]] * 30 + [normal[0]] * 20 + normal + [normal[-1]] * 30 \
            + [slow[0]] * 20 + slow + [slow[-1]] * 40
        encode_video(order, path, (width, height))
    finally:
        shutil.rmtree(folder, ignore_errors=True)
    return {"arquivo": path, "quadros": len(order), "segundos": round(len(order) / 60.0, 2), "tamanho": [width, height],
            "quadros_de_movimento": len(ks)}


def file_part(name: str, others=()) -> str:
    """Nome que serve de arquivo no Windows; quando muda, ou quando outro só difere em maiúsculas, leva uma marca para dois nomes não
    caírem no mesmo arquivo."""
    safe = "".join(ch if ch.isalnum() or ch in "_-" else "_" for ch in name)
    alone = all(other == name or other.lower() != name.lower() for other in others)
    return safe if safe == name and alone else f"{safe}_{hashlib.sha256(name.encode()).hexdigest()[:6]}"


def build_evidence(sets: list[tuple[str, dict[str, MotionTrack], dict[str, Any]]], out_dir: str, front: str = "", back: str = "",
                   group: str = "", what=("folha", "caminho", "curvas", "video")) -> dict[str, Any]:
    """`sets`: (título, trilhas, resultado de analyze_tracks). Gera tudo por slot e devolve a lista de arquivos."""
    art = (load_art(front) if front else plain_art(False), load_art(back) if back else plain_art(True))
    views = [(title, {name: TakeView(track, result["takes"][name], art) for name, track in tracks.items()}) for title, tracks, result in sets]
    groups: dict[str, list[str]] = {}
    for name in sets[0][1]:
        key = name.rsplit("_", 1)[-1] if "_" in name else name
        groups.setdefault(key, []).append(name)
    if group:
        if group not in groups:
            raise ValueError(f"Grupo '{group}' nao existe; ha: {', '.join(groups)}")
        groups = {group: groups[group]}
    # Cada conjunto tem os slots dele: a mesa e a câmera podem ter mudado entre uma gravação e a outra
    slots: list[list[np.ndarray]] = [[] for _set in views]
    for places, (_title, takes) in zip(slots, views):
        for view in takes.values():
            if not any(np.linalg.norm(view.slot.mean(0) - s.mean(0)) < 20.0 for s in places):
                places.append(view.slot)
    files: dict[str, Any] = {"folha": [], "caminho": [], "curvas": [], "video": []}
    os.makedirs(out_dir, exist_ok=True)
    for key, names in groups.items():
        rows = [(title, [takes[name] for name in names if name in takes]) for title, takes in views]
        if "folha" in what:
            for n, (_title, items) in enumerate(rows):
                for view in items:
                    files["folha"].append(render_sheet(view, os.path.join(out_dir, f"folha_{n}_{file_part(view.source.name, sets[n][1])}.png"), slots=slots[n]))
        if "caminho" in what:
            files["caminho"].append(render_paths(rows, os.path.join(out_dir, f"caminho_{file_part(key, groups)}.png"), slots=slots))
        if "curvas" in what:
            files["curvas"].append(render_curves(rows, os.path.join(out_dir, f"curvas_{file_part(key, groups)}.png")))
        if "video" in what:
            files["video"].append(render_video(rows, os.path.join(out_dir, f"video_{file_part(key, groups)}.mp4"), slots=slots))
    return {"schema": "arenamon.motion-lens-evidence/1.1", "pasta": out_dir, "arquivos": files,
            "observacao": "imagens da trilha medida; quem julga o visual e o criador"}
