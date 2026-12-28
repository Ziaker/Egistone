"""O que todas as evidências desenham do mesmo jeito: as cores, a carta em perspectiva, a mesa, o dedo, o cabeçalho e a legenda."""
from __future__ import annotations

import math
import os
from typing import Sequence

import numpy as np

from .evidence_view import Look, View
from .mathx import angle_deg, area, norm
from .raster import Canvas, Color, Layer, mix, text_width, wrap
from .track import MotionTrack


WIDE = 1568                                # maior lado de uma imagem: acima disso a IA a recebe reduzida
MARGIN, SPACING = 24, 16

BG: Color = (13, 17, 23)
PANEL: Color = (24, 29, 37)
OUTSIDE: Color = (8, 11, 15)
GRID: Color = (43, 50, 60)
INK: Color = (240, 239, 236)
SOFT: Color = (176, 182, 190)
FAINT: Color = (122, 130, 141)
FINGER: Color = (25, 158, 112)
ALERT: Color = (250, 178, 25)
GHOST = 0.30                               # opacidade da pose do quadro anterior


# ---------------------------------------------------------------------- recorte da tela do jogo

class Shot:
    """Recorte da tela do jogo dentro da imagem. `at` leva pixels do jogo aos da imagem."""

    def __init__(self, canvas: Canvas, center, scale: float) -> None:
        self.canvas, self.scale = canvas, scale
        self.shift = np.array([canvas.width, canvas.height]) * 0.5 - np.asarray(center, dtype=np.float64) * scale

    def at(self, px) -> np.ndarray:
        return np.asarray(px, dtype=np.float64) * self.scale + self.shift

    def onto(self, layer: Layer) -> "Shot":
        """O mesmo recorte, desenhando em uma camada."""
        out = Shot(layer, (0.0, 0.0), self.scale)
        out.shift = self.shift - (layer.x, layer.y)
        return out


# ---------------------------------------------------------------------- a carta

# Pontos da face da carta, em largura e altura de -1 a 1, vista de frente
ROWS = np.linspace(-1.0, 1.0, 7)
MESH = np.stack((np.tile([-1.0, 1.0], (7, 1)), np.tile(ROWS[:, None], (1, 2))), axis=-1)       # (7, 2, 2)
CORNER = np.array([[-1.0, 1.0], [-1.0, 0.51], [-0.30, 1.0]])                                   # onde fica o número
FRAME = np.concatenate((np.column_stack((np.full(7, 0.8), ROWS * 0.86)), np.column_stack((np.full(7, -0.8), ROWS[::-1] * 0.86))))
DIAMOND = np.array([[0.0, -45], [22, -22], [45, 0.0], [22, 22], [0.0, 45], [-22, 22], [-45, 0.0], [-22, -22]]) * 0.01


def _signed_areas(shapes) -> np.ndarray:
    p = np.asarray(shapes)
    q = np.roll(p, -1, axis=-2)
    return 0.5 * np.sum(p[..., 0] * q[..., 1] - q[..., 0] * p[..., 1], axis=-1)


def _rim(grid: np.ndarray) -> np.ndarray:
    return np.concatenate((grid[:, 0], grid[::-1, 1]))


def _tones(look: Look, face: float) -> tuple[Color, Color]:
    """Cores da frente e do verso. Quanto mais de perfil, mais escura: é o que diz ao olho que ela está virando."""
    light = 0.70 + 0.30 * abs(face)
    return mix(BG, mix(INK, look.color, 0.20), light), mix(BG, look.color, 0.62 * light)


def _pen(size: float) -> float:
    return min(max(size / 70.0, 1.0), 2.5)


def paint_card(canvas: Canvas, place, look: Look, face: float = 1.0) -> None:
    """Desenha a carta. `place` leva pontos da face para a imagem.

    A frente é clara e o verso é escuro; o canto do número é marcado nos dois lados, para o giro se ler.
    """
    grid = place(MESH)
    front, back = _tones(look, face)
    strips = np.stack((grid[:-1, 0], grid[:-1, 1], grid[1:, 1], grid[1:, 0]), axis=1)
    areas = _signed_areas(strips)
    # De frente, a faixa corre no sentido anti-horário, que na tela (Y para baixo) tem área negativa
    canvas.patches(strips, [front if one < 0.0 else back for one in areas])
    size = math.sqrt(float(np.abs(areas).sum()))
    if size > 14.0:
        mark = place(CORNER)
        canvas.polygon(mark, mix(BG, look.color, 0.45) if _signed_areas(mark) < 0.0 else front)
    canvas.line(_rim(grid), _pen(size), mix(look.color, INK, 0.35), closed=True)


def placer(shot: Shot, track: MotionTrack, i: int):
    """Função que leva pontos da face do objeto, na amostra `i`, para a imagem, em perspectiva."""
    cam = track.camera.at_sample(i)

    def place(uv) -> np.ndarray:
        uv = np.asarray(uv, dtype=np.float64)
        local = np.zeros(uv.shape[:-1] + (3,))
        local[..., :2] = uv * np.asarray(track.size_m) * 0.5
        if track.bend is not None:
            local[..., 2] = float(track.bend[i]) * (uv[..., 1] ** 2 - 0.33)
        if track.corpo is not None:
            local[..., :2] *= track.corpo[i]
        return shot.at(cam.project(local @ track.base[i].T + track.pos[i])[0])

    return place


def pose(shot: Shot, view: View, i: int) -> Layer:
    """O objeto da amostra `i` em fundo transparente, no lugar dele no recorte: a carta, ou o contorno de um objeto qualquer com o
    topo marcado por uma seta. Carimbe na tela, inteiro ou como fantasma."""
    tr, look, face = view.track, view.look, view.face(i)
    seen = shot.at(tr.silhouettes[i])
    lo = np.maximum(np.floor(seen.min(axis=0)) - 3.0, 0.0)
    hi = np.minimum(np.ceil(seen.max(axis=0)) + 3.0, (shot.canvas.width, shot.canvas.height))
    layer = Layer(*lo, *np.maximum(hi - lo, 0.0))
    place = placer(shot.onto(layer), tr, i)
    if view.is_card:
        paint_card(layer, place, look, face)
        return layer
    shape = seen - lo
    layer.polygon(shape, mix(INK, look.color, 0.20) if face > 0.0 else mix(BG, look.color, 0.62))
    layer.line(shape, 1.5, mix(look.color, INK, 0.35), closed=True)
    layer.arrow(place([0.0, 0.0]), place([0.0, 0.9]), 2.0, BG if face > 0.0 else INK)
    return layer


def paint_details(shot: Shot, view: View, i: int) -> None:
    """A moldura da carta e, no verso, o losango. Vão só na pose do quadro: sem eles, um fantasma não se confunde com a carta."""
    size = math.sqrt(area(shot.at(view.track.silhouettes[i])))
    if not view.is_card or size < 30.0:
        return
    place, face = placer(shot, view.track, i), view.face(i)
    front, back = _tones(view.look, face)
    ink = mix(front, view.look.color, 0.75) if face > 0.0 else mix(back, front, 0.45)
    shot.canvas.line(place(FRAME), _pen(size) * 0.8, ink, 0.8, closed=True)
    if face <= 0.0:
        shot.canvas.line(place(DIAMOND), _pen(size), ink, 0.8, closed=True)


def paint_strobe(shot: Shot, view: View, i: int, color: Color, alpha: float = 1.0) -> None:
    """A pose da amostra `i` como na fotografia estroboscópica: só o contorno e o canto do número."""
    tr = view.track
    shape = rim = shot.at(tr.silhouettes[i])
    if view.is_card:
        place = placer(shot, tr, i)
        rim = _rim(place(MESH))
        shot.canvas.polygon(place(CORNER), color, 0.55 * alpha)
    shot.canvas.polygon(shape, color, 0.06 * alpha)
    shot.canvas.line(rim, 1.2, color, 0.42 * alpha, closed=True)


# ---------------------------------------------------------------------- mesa, lugares de pouso, dedo e rastro

def slots_of(track: MotionTrack, slots) -> list:
    """Lugares de pouso a desenhar: os pedidos (posição, base), ou só o desta trilha."""
    return list(slots) if slots else [(track.goal_pos, track.goal_base)]


def slot_rims(shot: Shot, track: MotionTrack, i: int, slots) -> list[np.ndarray]:
    w, h = np.array(track.size_m) * 0.5
    rim = np.array([[-w, -h, 0.0], [w, -h, 0.0], [w, h, 0.0], [-w, h, 0.0]])
    return [shot.at(track.camera.at_sample(i).project(rim @ np.asarray(base).T + np.asarray(pos))[0]) for pos, base in slots]


def paint_place(shot: Shot, track: MotionTrack, i: int, slots) -> None:
    """Fundo discreto: a tela do jogo, a mesa em perspectiva (1 m por quadrado, para uma carta) e os lugares de pouso."""
    c, cam = shot.canvas, track.camera.at_sample(i)
    c.rgb[:] = OUTSIDE
    corner, far = shot.at((0.0, 0.0)), shot.at(cam.screen)
    c.rect(*corner, *far, PANEL)
    square = 10.0 ** round(math.log10(max(track.size_m) * float(track.size[-1])))
    middle = np.round(track.goal_pos[:2] / square) * square
    along = np.linspace(-9.0, 9.0, 37)
    lines = []
    for k in range(-9, 10):
        for x, y in ((np.full(37, k), along), (along, np.full(37, k))):
            table = np.column_stack((x * square + middle[0], y * square + middle[1], np.full(37, track.goal_pos[2])))
            px, depth = cam.project(table)
            seen = px[depth > 0.5 * square]
            if len(seen) > 1:
                lines.append(shot.at(seen[[0, -1]]))       # reta no mundo é reta na tela
    c.lines(lines, 1.0, GRID, 0.7)
    c.frame(*corner, *far, FAINT, 0.6)
    for rim in slot_rims(shot, track, i, slots):
        c.line(rim, 1.5, FAINT, 0.9, closed=True)


def paint_finger(canvas: Canvas, at, radius: float, lifted: bool = False) -> None:
    """Dedo na tela. `lifted`: já levantou, e ali foi o último lugar em que encostou."""
    if not lifted:
        canvas.disc(at, radius, FINGER, 0.45)
    canvas.ring(at, radius, 2.0, FINGER, 0.6 if lifted else 1.0)


def paint_trail(shot: Shot, view: View, i: int) -> None:
    """O rastro que o jogo desenha atrás da carta, se a gravação o traz."""
    if view.track.trails is not None:
        shot.canvas.lines([shot.at(line) for line in view.track.trails[i] if len(line)], 3.0, view.look.color, 0.45)


def paint_cone(shot: Shot, px, gesture: np.ndarray, degrees: float, size: float) -> None:
    """Rumo do gesto a partir do ponto de soltar, aberto pelo limite de direção."""
    turn = np.radians(float(angle_deg(gesture)) + np.linspace(-degrees, degrees, 9))
    fan = np.asarray(px) + size * np.stack((np.cos(turn), np.sin(turn)), axis=1)
    shot.canvas.polygon(shot.at(np.concatenate((np.asarray(px)[None], fan))), INK, 0.10)
    shot.canvas.lines([shot.at([px, fan[0]]), shot.at([px, fan[-1]])], 1.0, INK, 0.45)


def warning_sign(canvas: Canvas, x: float, y: float, size: float) -> None:
    """Triângulo de alerta com a base em `y`: a cor nunca é o único sinal."""
    mid = x + size * 0.575
    canvas.polygon([[x, y], [x + size * 1.15, y], [mid, y - size]], ALERT)
    canvas.line([[mid, y - size * 0.62], [mid, y - size * 0.32]], max(size * 0.13, 1.2), BG)
    canvas.disc((mid, y - size * 0.15), max(size * 0.08, 0.8), BG)


# ---------------------------------------------------------------------- cabeçalho, legenda e páginas

def legend(canvas: Canvas, items: Sequence[tuple[str, str]], y: float, looks: Sequence[Look]) -> None:
    """Legenda alinhada à direita. Cada item é (texto, desenho); `looks` são as cores de "antes" e "depois", nessa ordem."""
    x = canvas.width - float(MARGIN)
    look = looks[-1]
    for label, what in reversed(items):
        x -= text_width(label, 12) + 2
        canvas.text(x, y + 5, label, 12, SOFT)
        x -= 14
        if what == "topo":                                 # como no desenho: seta escura em cima do objeto
            canvas.rect(x - 14, y - 8, x + 5, y + 8, look.color)
            canvas.arrow((x - 4.5, y + 6), (x - 4.5, y - 7), 2.0, BG, head=7.0)
        elif what == "aviso":
            canvas.ring((x - 4, y), 4.5, 1.5, SOFT)
        elif what == "passo":
            canvas.arrow((x - 14, y), (x + 6, y), 1.6, INK, head=9.0)
        elif what == "dedo":
            paint_finger(canvas, (x - 2, y), 7.0)
        elif what == "alerta":
            warning_sign(canvas, x - 9, y + 6, 13)
        elif what == "limite":
            canvas.rect(x - 14, y - 6, x + 5, y + 6, INK, 0.16)
            canvas.frame(x - 14, y - 6, x + 5, y + 6, INK, 0.5)
        elif what == "rastro":
            canvas.line([[x - 14, y + 4], [x - 4, y - 3], [x + 5, y - 5]], 3.0, look.color, 0.45)
        elif what == "seguiria":
            canvas.ring((x - 4, y), 5.0, 1.5, INK)
        elif what in ("antes", "depois", "mao"):
            color = SOFT if what == "mao" else looks[-1 if what == "depois" else 0].color
            canvas.line([[x - 14, y], [x + 4, y]], 3.0, color)
            canvas.disc((x - 5, y), 4.5, color)
        else:                                              # a carta: "frente", "verso" ou "fantasma"
            w = -9.0 if what == "verso" else 9.0
            icon = Layer(int(x) - 18, int(y) - 18, 36, 36)
            paint_card(icon, lambda uv: np.asarray(uv) * np.array([w, -13.0]) + np.array([14.0, 18.0]), look)
            canvas.stamp(icon, GHOST if what == "fantasma" else 1.0)
        x -= 34


def header(canvas: Canvas, title: str, text: str) -> int:
    """Título e explicação. Devolve a altura ocupada."""
    canvas.text(MARGIN, 42, title, 18, INK, bold=True)
    y = 69
    for line in wrap(text, 12.5, canvas.width - 2 * MARGIN):
        canvas.text(MARGIN, y, line, 12.5, SOFT)
        y += 21
    return y - 5


def header_height(text: str, width: int) -> int:
    return 64 + 21 * len(wrap(text, 12.5, width - 2 * MARGIN))


def round_ticks(lo: float, hi: float, count: int) -> np.ndarray:
    """Perto de `count` valores redondos entre `lo` e `hi`, para um eixo."""
    raw = (hi - lo) / count
    base = 10.0 ** math.floor(math.log10(raw))
    step = next(m * base for m in (1.0, 2.0, 2.5, 5.0, 10.0) if m * base >= raw * 0.999)
    return np.arange(math.ceil(lo / step - 1e-6), math.floor(hi / step + 1e-6) + 1) * step


def pages(path: str, count: int) -> list[str]:
    stem, ext = os.path.splitext(path)
    return [path] if count == 1 else [f"{stem}_{k + 1}{ext}" for k in range(count)]


# ---------------------------------------------------------------------- rótulos

class Labels:
    """Rótulos que não caem uns sobre os outros nem sobre o caminho: cada um procura lugar em volta do seu ponto."""

    def __init__(self, canvas: Canvas, avoid) -> None:
        self.canvas = canvas
        self.avoid = np.asarray(avoid, dtype=np.float64).reshape(-1, 2)      # pontos que nenhum rótulo pode cobrir
        self.boxes: list[tuple[float, float, float, float]] = []

    def _free(self, box) -> bool:
        x0, y0, x1, y1 = box
        if x0 < 4 or y0 < 4 or x1 > self.canvas.width - 4 or y1 > self.canvas.height - 4:
            return False
        if any(x0 < b[2] and b[0] < x1 and y0 < b[3] and b[1] < y1 for b in self.boxes):
            return False
        p = self.avoid
        return not np.any((p[:, 0] > x0 - 2) & (p[:, 0] < x1 + 2) & (p[:, 1] > y0 - 2) & (p[:, 1] < y1 + 2))

    def put(self, at, text: str, away, size: float = 12.0, color: Color = INK, bold: bool = False, far: float = 90.0,
            sign: bool = False) -> bool:
        """Escreve perto de `at`, de preferência para o lado `away`. Longe do ponto, liga os dois com um fio."""
        w = text_width(text, size, bold) + (size + 9.0 if sign else 0.0)
        heading = math.atan2(away[1], away[0])
        for gap in np.arange(11.0, far, 9.0):
            for turn in (0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4, math.pi):
                ux, uy = math.cos(heading + turn), math.sin(heading + turn)
                cx, cy = at[0] + ux * (gap + w * 0.5 * abs(ux)), at[1] + uy * (gap + size * 0.5 * abs(uy))
                box = (cx - w * 0.5 - 2, cy - size * 0.5 - 3, cx + w * 0.5 + 2, cy + size * 0.5 + 4)
                if not self._free(box):
                    continue
                if gap > 25.0:
                    edge = (min(max(at[0], box[0]), box[2]), min(max(at[1], box[1]), box[3]))
                    self.canvas.line([at, edge], 1.0, color, 0.45)
                x = cx - w * 0.5
                if sign:
                    warning_sign(self.canvas, x, cy + size * 0.5, size)
                    x += size + 9.0
                self.canvas.text(x, cy + size * 0.5, text, size, color, bold=bold, halo=PANEL)
                self.boxes.append(box)
                return True
        return False


def outward(points: np.ndarray, i: int) -> np.ndarray:
    """Lado de fora da curva no ponto `i`: para lá um rótulo atrapalha menos."""
    a, b, c = points[max(i - 1, 0)], points[i], points[min(i + 1, len(points) - 1)]
    out, along = b - 0.5 * (a + c), c - a
    if norm(out) < 0.05 * float(norm(along)):
        out = np.array([-along[1], along[0]]) * (1.0 if along[1] < 0.0 else -1.0)
    return out if norm(out) > 1e-9 else np.array([1.0, 0.0])
