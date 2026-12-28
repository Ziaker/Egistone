"""Folhas quadro a quadro: uma gravação inteira, ou o mesmo gesto em duas versões, uma em cima da outra."""
from __future__ import annotations

import math
from typing import Sequence

import numpy as np

from .evidence_draw import (
    ALERT, BG, FAINT, GHOST, GRID, INK, MARGIN, PANEL, SOFT, SPACING, WIDE, Shot, header, header_height, legend, pages, paint_details,
    paint_finger, paint_place, paint_trail, pose, slot_rims, slots_of, warning_sign,
)
from .evidence_view import AFTER, BEFORE, JUDGE, Look, View, alert_text, frame_name, number, signed, widths_text
from .mathx import overlap_area
from .raster import Canvas, mix, wrap
from .result import ThrowReport
from .track import MotionTrack


PER_PAGE, COLUMNS = 16, 4
CELL = (WIDE - 2 * MARGIN - SPACING * (COLUMNS - 1)) // COLUMNS
SIDE = 76                                  # largura da coluna ao lado do quadro: a miniatura e os números
LINE = 19
MAX_ALERTS = 6                             # por quadro, na folha
ALARM = "Borda amarela: o quadro faz parte de um alerta. "


# ---------------------------------------------------------------------- um quadro

def _span(view: View, first: int, last: int) -> float:
    """Lado da janela, em pixels do jogo, em que cabem a carta e o fantasma do quadro anterior em qualquer quadro."""
    outlines = view.track.silhouettes
    boxes = [np.concatenate((outlines[max(i - 1, 0)], outlines[i])) for i in range(first, last + 1)]
    return 1.06 * max(float(np.ptp(b, axis=0).max()) for b in boxes)


def _window(view: View, i: int, side: float) -> np.ndarray:
    """Cantos da janela que acompanha a carta: o meio entre ela e o fantasma."""
    both = np.concatenate((view.track.silhouettes[max(i - 1, 0)], view.track.silhouettes[i]))
    center = 0.5 * (both.min(axis=0) + both.max(axis=0))
    return np.array([center - side * 0.5, center + side * 0.5])


def _paint_step(canvas: Canvas, view: View, i: int, slots, window: np.ndarray) -> None:
    """A carta no quadro `i`, o fantasma do anterior e a seta do passo."""
    tr = view.track
    shot = Shot(canvas, window.mean(axis=0), canvas.width / float(window[1, 0] - window[0, 0]))
    paint_place(shot, tr, i, slots)
    paint_trail(shot, view, i)
    if i > 0:
        canvas.stamp(pose(shot, view, i - 1), GHOST)
    canvas.stamp(pose(shot, view, i))
    paint_details(shot, view, i)
    if view.has_finger and i < tr.cut:
        paint_finger(canvas, shot.at(tr.finger[i]), 34.0 * shot.scale)
    if i > 0:
        a, b = shot.at(tr.px[i - 1]), shot.at(tr.px[i])
        head = 14.0 * math.sqrt(shot.scale)
        canvas.arrow(a, b, 3.5, BG, 0.75, head=head + 1.0)
        canvas.arrow(a, b, 1.6, INK, head=head)
        canvas.disc(a, 2.5, INK)


def _paint_apart(canvas: Canvas, view: View, i: int, y: float) -> None:
    if view.apart(i):
        canvas.text(canvas.width * 0.5, y, "não encosta na pose anterior", 11, INK, align="center", halo=PANEL, halo_px=3.0)


def _map_size(track: MotionTrack, width: float, tallest: float) -> tuple[int, int]:
    """Largura e altura da miniatura: a tela inteira do jogo em no máximo `width` x `tallest`."""
    wide, tall = track.camera.screen
    k = min(width / wide, tallest / tall)
    return round(wide * k), round(tall * k)


def _paint_map(canvas: Canvas, view: View, i: int, slots, window: np.ndarray) -> None:
    """Miniatura da tela inteira: onde a carta está, por onde veio, por onde ainda vai e o que a janela cobre."""
    tr = view.track
    shot = Shot(canvas, np.array(tr.camera.screen) * 0.5, canvas.width / tr.camera.screen[0])
    canvas.rgb[:] = PANEL
    for rim in slot_rims(shot, tr, i, slots):
        canvas.line(rim, 1.0, FAINT, 0.7, closed=True)
    canvas.line(shot.at(tr.px[view.start:view.contact + 1]), 1.0, view.look.color, 0.45)
    canvas.line(shot.at(tr.px[view.start:max(i, view.start) + 1]), 2.0, view.look.color)
    canvas.polygon(shot.at(tr.silhouettes[i]), INK, 0.95)
    canvas.frame(*shot.at(window[0]), *shot.at(window[1]), SOFT, 0.6)
    canvas.frame(0, 0, canvas.width, canvas.height, FAINT, 0.6)


def _alert_lines(view: View, i: int, width: float) -> list[tuple[str, bool]]:
    """Linhas de texto dos alertas do quadro: (texto, começa um alerta)."""
    alerts = view.alerts_at(i)
    out = []
    for issue in alerts[:MAX_ALERTS]:
        out += [(line, k == 0) for k, line in enumerate(wrap(alert_text(issue), 11, width - 20))]
    if len(alerts) > MAX_ALERTS:
        out.append((f"e mais {len(alerts) - MAX_ALERTS} neste quadro", False))
    return out


def _alert_rooms(view: View, frames: Sequence[int]) -> list[int]:
    """Quantas linhas de alerta cada fileira de quadros precisa."""
    return [max(len(_alert_lines(view, i, CELL)) for i in frames[k:k + COLUMNS]) for k in range(0, len(frames), COLUMNS)]


# ---------------------------------------------------------------------- folha de uma gravação

def write_sheet(
    track: MotionTrack, path: str, report: ThrowReport | None = None, look: Look = AFTER, slots=None, title: str = ""
) -> list[str]:
    """Folha com todos os quadros, dos 8 últimos do arraste até o contato, pela câmera do jogo.

    A janela de cada quadro acompanha a carta, sempre na mesma escala, para ela ficar grande; a miniatura ao lado mostra
    onde isso fica na tela inteira, e os números dizem o que o desenho só sugere. Devolve os arquivos: com mais de 16
    quadros são duas páginas ou mais.
    """
    view = View(track, report, look)
    slots = slots_of(view.track, slots)
    frames = list(range(view.start, view.contact + 1))
    parts = [frames[k:k + PER_PAGE] for k in range(0, len(frames), PER_PAGE)]
    side = _span(view, frames[0], frames[-1])
    texts = [
        f"Quadros {frame_name(view.flight(part[0]))} a {frame_name(view.flight(part[-1]))} (folha {k + 1} de {len(parts)}), {view.seen}. "
        f"A janela acompanha {view.thing}, sempre na mesma escala; a miniatura mostra a tela inteira. Passo: quanto andou desde o quadro "
        "anterior. Rumo do passo: 0° = direita, -90° = para cima. Giro desde o quadro anterior: + = anti-horário. Altura: o esticão no "
        f"comprimento, 1 = normal. Curva: quanto {view.thing} se enverga. " + (ALARM if view.alerts else "") + " ".join(view.notes)
        for k, part in enumerate(parts)
    ]
    # A página mais cheia decide o tamanho do quadro: todas ficam na mesma escala
    image = CELL - SIDE - 8
    for part, text in zip(parts, texts):
        rooms = _alert_rooms(view, part)
        image = min(image, (WIDE - header_height(text, WIDE) - 40 - sum(48 + LINE * n for n in rooms)) // len(rooms))
    files = pages(path, len(parts))
    for file, part, text in zip(files, parts, texts):
        _sheet_page(view, part, f"{title or track.name}: quadro a quadro", text, slots, side, image).save(file)
    return files


def _sheet_page(view: View, frames: list[int], title: str, text: str, slots, side: float, image: int) -> Canvas:
    rooms = _alert_rooms(view, frames)
    canvas = Canvas(WIDE, header_height(text, WIDE) + 40 + sum(48 + image + LINE * n for n in rooms), BG)
    y = header(canvas, title, text) + 12
    items = [("frente (canto = número)", "frente"), ("verso", "verso")] if view.is_card else [("topo do objeto", "topo")]
    items += [("quadro anterior", "fantasma"), ("passo", "passo")] + ([("rastro", "rastro")] if view.track.trails is not None else [])
    legend(canvas, items + ([("dedo", "dedo")] if view.has_finger else []), 36, [view.look])
    small = _map_size(view.track, SIDE, image - 22 - 6 * LINE)
    for row, lines in enumerate(rooms):
        for col, i in enumerate(frames[row * COLUMNS:(row + 1) * COLUMNS]):
            x = MARGIN + col * (CELL + SPACING)
            _sheet_cell(canvas, x, y, view, i, slots, _window(view, i, side), image, small)
        y += 48 + image + LINE * lines
    canvas.text(MARGIN, canvas.height - 13, JUDGE, 12, FAINT)
    return canvas


def _sheet_cell(canvas: Canvas, x: int, y: int, view: View, i: int, slots, window: np.ndarray, image: int, small: tuple[int, int]) -> None:
    canvas.text(x, y + 16, frame_name(view.flight(i)), 14, INK, bold=True)
    if i > 0:
        step = f"passo {view.steps[i]:.0f} px = {widths_text(view.widths(i))}"
        canvas.text(x + image + 8 + SIDE, y + 16, step, 12, SOFT, align="right")
    plot = canvas.view(x, y + 26, image, image)
    _paint_step(plot, view, i, slots, window)
    _paint_apart(plot, view, i, image - 9)
    alarm = view.in_alert(i)
    canvas.frame(x, y + 26, x + image, y + 26 + image, ALERT if alarm else GRID, 1.0, 2.5 if alarm else 1.0)
    _paint_map(canvas.view(x + image + 8, y + 26, *small), view, i, slots, window)
    for k, fact in enumerate(view.facts(i)):
        canvas.text(x + image + 8, y + 26 + small[1] + 18 + LINE * k, fact, 11, SOFT)
    at = y + image + 45
    for line, first in _alert_lines(view, i, CELL):
        if first:
            warning_sign(canvas, x, at + 1, 13)
        canvas.text(x + 20, at, line, 11, INK)
        at += LINE


# ---------------------------------------------------------------------- comparação lado a lado

COMPARE_COLUMNS, COMPARE_ROWS = 7, 2
COMPARE_CELL = (WIDE - 2 * MARGIN - 12 * (COMPARE_COLUMNS - 1)) // COMPARE_COLUMNS
BEFORE_RELEASE = 3                         # quadros do arraste antes do de soltar: até ali as duas são o mesmo gesto


def write_compare(
    before: MotionTrack, after: MotionTrack, path: str, reports: tuple[ThrowReport | None, ThrowReport | None] = (None, None),
    slots=None, title: str = "",
) -> list[str]:
    """O mesmo gesto em duas versões, quadro a quadro, alinhadas pelo instante de soltar: a de antes em cima da de depois.

    As duas usam a mesma escala. Com taxas diferentes, cada coluna é um instante da mais lenta, e o quadro da outra é o desse
    instante. Devolve os arquivos: um lançamento de 0,4 s ocupa duas páginas.
    """
    views = [View(before, reports[0], BEFORE), View(after, reports[1], AFTER)]
    slots = [slots_of(view.track, slots) for view in views]
    rate = min(view.track.fps for view in views)
    by_time = max(view.track.fps for view in views) > 1.05 * rate

    def column(view: View, i: int) -> float:
        return view.ms(i) * rate / 1000.0 if by_time else view.flight(i)

    def frame(view: View, k: int) -> int:
        """O quadro da coluna `k`; fora da gravação, um que não existe."""
        if not by_time:
            return view.track.cut - 1 + k
        half = 0.5 * rate / view.track.fps + 1e-6
        if k < column(view, 0) - half:
            return -1
        return len(view.track) if k > column(view, len(view.track) - 1) + half else view.frame_of(view.track.release_time + k / rate)

    first = max(math.floor(min(column(view, view.start) for view in views) + 1e-6), -BEFORE_RELEASE)
    frames = list(range(first, math.ceil(max(column(view, view.contact) for view in views) - 1e-6) + 1))
    per_page = COMPARE_COLUMNS * COMPARE_ROWS
    parts = [frames[k:k + per_page] for k in range(0, len(frames), per_page)]
    files = pages(path, len(parts))
    side = max(_span(view, max(frame(view, first), 0), view.contact) for view in views)
    notes = " ".join(dict.fromkeys(note for view in views for note in view.notes))
    row_h = 24 + 2 * (COMPARE_CELL + 22) + 14
    for page, (file, part) in enumerate(zip(files, parts)):
        text = (
            f"Mesmo gesto, mesmo {'instante' if by_time else 'quadro'}, mesma escala: antes em cima, depois embaixo (folha {page + 1} de "
            f"{len(parts)}). A janela "
            f"acompanha {views[1].thing}; a miniatura no canto mostra a tela inteira. O fantasma é o quadro anterior e a seta é o passo. "
            + ("As duas foram gravadas em taxas diferentes: cada coluna é um instante, e ao lado dele está o quadro de cada uma. O fantasma e o "
               "passo são os da própria gravação. " if by_time else "") + (ALARM if any(view.alerts for view in views) else "") + notes
        )
        top = header_height(text, WIDE) + 10
        canvas = Canvas(WIDE, top + row_h * math.ceil(len(part) / COMPARE_COLUMNS) + 26, BG)
        header(canvas, f"{title or after.name}: antes e depois", text)
        legend(canvas, [("antes", "antes"), ("depois", "depois"), ("quadro anterior", "fantasma"), ("passo", "passo")], 36, [BEFORE, AFTER])
        for k, flight in enumerate(part):
            x = MARGIN + (k % COMPARE_COLUMNS) * (COMPARE_CELL + 12)
            y = top + (k // COMPARE_COLUMNS) * row_h
            when = f"{signed(flight * 1000.0 / rate)} ms"
            own = [frame(view, flight) for view in views]
            names = " / ".join(frame_name(view.flight(i)) if 0 <= i < len(view.track) else "–" for view, i in zip(views, own))
            canvas.text(x, y + 16, when if by_time else frame_name(flight), 13, INK, bold=True)
            canvas.text(x + COMPARE_CELL, y + 16, names if by_time else when, 11.5, SOFT, align="right")
            for row, (view, i) in enumerate(zip(views, own)):
                at = y + 24 + row * (COMPARE_CELL + 22)
                _compare_cell(canvas, x, at, view, i, slots[row], side, max(frame(view, flight - 1) + 1, 0) if by_time else i)
        canvas.text(MARGIN, canvas.height - 12, JUDGE, 12, FAINT)
        canvas.save(file)
    return files


def _compare_cell(canvas: Canvas, x: int, y: int, view: View, i: int, slots, side: float, since: int) -> None:
    """`since`: o primeiro quadro que esta coluna representa. Os que ficaram entre ela e a anterior não têm desenho, mas têm alerta."""
    size = COMPARE_CELL
    if not 0 <= i < len(view.track):
        canvas.rect(x, y, x + size, y + size, PANEL)
        canvas.text(x + size * 0.5, y + size * 0.5, "fim da gravação" if i > 0 else "sem gravação", 11.5, FAINT, align="center")
        return
    window = _window(view, i, side)
    plot = canvas.view(x, y, size, size)
    _paint_step(plot, view, i, slots, window)
    # A miniatura vai para o canto em que menos cobre a carta, e depois o fantasma
    w, h = _map_size(view.track, 36, 64)
    now, was = ((view.track.silhouettes[k] - window[0]) * size / side for k in (i, max(i - 1, 0)))
    corners = [(size - w - 3, 3), (3, 3), (size - w - 3, size - h - 3), (3, size - h - 3)]
    boxes = [np.array([[a, b], [a + w, b], [a + w, b + h], [a, b + h]], dtype=np.float64) for a, b in corners]
    a, b = corners[int(np.argmin([3.0 * overlap_area(now, box) + overlap_area(was, box) for box in boxes]))]
    _paint_map(canvas.view(x + a, y + b, w, h), view, i, slots, window)
    _paint_apart(plot, view, i, size - 9 if b == 3 else 18)     # longe da miniatura
    here = range(min(since, i), i + 1)
    alarm = any(map(view.in_alert, here))
    canvas.frame(x, y, x + size, y + size, ALERT if alarm else mix(BG, view.look.color, 0.55), 1.0, 2.5 if alarm else 1.0)
    if i > 0:
        canvas.text(x + size, y + size + 15, f"{view.steps[i]:.0f} px = {number(view.widths(i), 2)} larg.", 11, SOFT, align="right")
    count = sum(len(view.alerts_at(k)) for k in here)
    if count:
        warning_sign(canvas, x, y + size + 16, 12)
        canvas.text(x + 18, y + size + 15, f"{count} alerta{'s' if count > 1 else ''}", 11, INK)
