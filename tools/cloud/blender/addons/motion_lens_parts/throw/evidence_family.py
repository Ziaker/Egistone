"""O conjunto em uma imagem: os gestos de cada slot juntos, para se ver se a força e o rumo do gesto mudam o voo.

Uma gravação sozinha não mostra que soltar parado e puxar com força dão o mesmo pico, nem que a carta sai sempre pelo
mesmo lado: isso só aparece com os gestos lado a lado.
"""
from __future__ import annotations

import math

import numpy as np

from .evidence_draw import (
    BG, FAINT, GRID, INK, MARGIN, PANEL, SOFT, SPACING, WIDE, Labels, Shot, header, header_height, outward, paint_place, round_ticks, slots_of,
)
from .evidence_view import AFTER, BEFORE, JUDGE, Look, View, number, slot_name
from .evidence_words import accents
from .influence import Flight
from .raster import Canvas, Color, fit, mix
from .track import MotionTrack


MOST = 5                                   # gestos por slot: com mais que isso as linhas se confundem
MOST_SLOTS = 4
SPEED, LINE = 130, 18                      # altura do gráfico de velocidade e de cada linha da tabela
COLUMNS = (("gesto, px/s", 0.52), ("no 1º quadro", 0.72), ("no pico", 0.86), ("voltas", 1.0))      # título e borda direita na tabela


def _families(tracks: dict[str, MotionTrack]) -> dict[int, list[str]]:
    """Nomes das gravações de cada slot, do gesto mais fraco ao mais forte, no máximo `MOST` espalhados pela força."""
    slots: dict[int, list[str]] = {}
    for name, track in tracks.items():
        slots.setdefault(int(track.meta.get("slot", track.slot_side + 1)), []).append(name)
    out = {}
    for slot in sorted(slots)[:MOST_SLOTS]:
        names = sorted(slots[slot], key=lambda n: View(tracks[n]).take.hand_speed)
        pick = np.unique(np.linspace(0, len(names) - 1, min(len(names), MOST)).round().astype(int))
        out[slot] = [names[k] for k in pick]
    return out if any(len(names) > 1 for names in out.values()) else {}


def write_family(
    tracks: dict[str, MotionTrack], path: str, before: dict[str, MotionTrack] | None = None, slots=None, title: str = ""
) -> str | None:
    """Rotas e velocidades dos gestos de cada slot, juntas, e a tabela do que cada gesto deu. `before`: as mesmas gravações em
    outra versão, em cima. Sem dois gestos no mesmo slot não há o que comparar: devolve None."""
    families = _families(tracks)
    if not families:
        return None
    versions = ([(before, BEFORE)] if before else []) + [(tracks, AFTER)]
    cells = [
        (slot, look, [View(each[name], None, look) for name in names if name in each])
        for each, look in versions for slot, names in families.items()
    ]
    cells = [cell for cell in cells if cell[2]]
    # Um slot só: as versões ficam lado a lado; vários: uma fileira por versão
    columns = len(versions) if len(families) == 1 else len(families)
    wide = min((WIDE - 2 * MARGIN - SPACING * (columns - 1)) // columns, 640)
    seen = np.concatenate([view.track.px[view.start:view.contact + 1] for _slot, _look, views in cells for view in views])
    lo, hi = seen.min(axis=0) - 60.0, seen.max(axis=0) + 60.0

    many = sum(len(names) for names in families.values())
    text = (
        "Os gestos de cada slot na mesma tela e no mesmo tempo. Quanto mais clara a linha, mais forte o gesto; na rota, um ponto por quadro. Se "
        "a velocidade de quem soltou parado e a de quem puxou com força têm o mesmo pico, a força não manda no voo; se as rotas saem "
        "todas pelo mesmo lado, o lado também não vem do gesto. Na tabela, gesto é a velocidade do dedo no fim do arraste (sem dedo gravado, a da carta)."
        + (f" Aqui estão {many} das {len(tracks)} gravações." if many < len(tracks) else "")
    )
    width = 2 * MARGIN + columns * wide + SPACING * (columns - 1)
    top, rows = header_height(text, width) + 8, math.ceil(len(cells) / columns)
    rest = 26 + 8 + SPEED + 16 + LINE * (max(len(views) for *_rest, views in cells) + 1) + 24
    route = int(min((WIDE - top - 22) / rows - rest, 1.25 * wide * (hi[1] - lo[1]) / (hi[0] - lo[0]), 560))     # a altura que sobra
    canvas = Canvas(width, top + (route + rest) * rows + 22, BG)
    header(canvas, title or "O conjunto dos gestos", text)
    # Cada versão na sua escala: a pergunta é se os gestos diferem entre si
    fastest = {look: max(float(np.nanmax(view.speed[:view.contact + 1])) for _s, other, views in cells for view in views if other is look)
               for _each, look in versions}
    for k, (slot, look, views) in enumerate(cells):
        x, y = MARGIN + (k % columns) * (wide + SPACING), top + (k // columns) * (route + rest)
        canvas.disc((x + 6, y + 11), 5.0, look.color)
        canvas.text(x + 18, y + 16, slot_name(views[0].track).capitalize() + (f", {look.name.lower()}" if before else ""), 13, INK, bold=True)
        plot = canvas.view(x, y + 26, wide, route)
        _paint_routes(plot, views, look, 0.5 * (lo + hi), min(wide / (hi[0] - lo[0]), route / (hi[1] - lo[1])), slots)
        _paint_speeds(canvas.view(x, y + 26 + route + 8, wide, SPEED), views, look, fastest[look])
        _paint_table(canvas, x, y + 26 + route + 8 + SPEED + 16, wide, views, look)
    canvas.text(MARGIN, canvas.height - 12, JUDGE, 12, FAINT)
    return canvas.save(path)


def _shades(look: Look, count: int) -> list[Color]:
    """Da cor apagada, para o gesto mais fraco, à clara, para o mais forte."""
    steps = np.linspace(0.0, 1.0, count) if count > 1 else [0.5]
    return [mix(mix(PANEL, look.color, 0.55), mix(look.color, INK, 0.45), s) for s in steps]


def _gesture_name(view: View) -> str:
    return accents(str(view.track.meta.get("gesto") or view.track.name).replace("_", " "))


def _paint_table(canvas: Canvas, x: int, y: int, wide: int, views: list[View], look: Look) -> None:
    """O que cada gesto deu: a velocidade do gesto, a do primeiro quadro e a do pico, e quantas voltas a carta girou."""
    canvas.text(x, y + 13, "gesto", 11, FAINT)
    for name, edge in COLUMNS:
        canvas.text(x + wide * edge, y + 13, name, 11, FAINT, align="right")
    for view, shade in zip(views, _shades(look, len(views))):
        y += LINE
        first = max(view.track.cut, 1)
        speed = view.speed[first:max(view.contact, first) + 1]
        canvas.disc((x + 5, y + 8), 4.0, shade)
        canvas.text(x + 15, y + 13, fit(_gesture_name(view), 11.5, 0.38 * wide), 11.5, INK)
        released = number(view.take.hand_speed, 0) if view.track.has_gesture else "sem arraste"
        values = (released, number(speed[0], 0), number(speed.max(), 0), number(abs(Flight(view.take).turns), 1))
        for (_name, edge), value in zip(COLUMNS, values):
            canvas.text(x + wide * edge, y + 13, value, 11.5, INK, align="right")


def _paint_routes(area: Canvas, views: list[View], look: Look, center, scale: float, slots) -> None:
    track, shades = views[-1].track, _shades(look, len(views))
    shot = Shot(area, center, scale)
    paint_place(shot, track, -1, slots_of(track, slots))
    avoid = []
    for view, shade in zip(views, shades):
        way, cut = shot.at(view.track.px[: view.contact + 1]), max(view.track.cut, 1)
        area.line(way[view.start:cut], 1.4, SOFT, 0.7)
        area.line(way[cut - 1:], 1.8, shade)
        for p in way[cut:]:
            area.disc(p, 2.6, shade)
        area.ring(way[cut - 1], 5.0, 1.5, INK)
        avoid += list(way)
    labels = Labels(area, avoid)
    for view, shade in zip(views, shades):
        # O nome fica onde a rota mais se afasta do lugar de chegada, que é onde elas menos se cruzam
        way = shot.at(view.track.px[: view.contact + 1])
        far = max(view.track.cut, 1) + int(np.argmax(np.linalg.norm(way[max(view.track.cut, 1):] - way[-1], axis=1)))
        name = _gesture_name(view)
        name = name if len(name) <= 14 else f"{number(view.take.hand_speed, 0)} px/s"
        labels.put(way[far], name, outward(way, far), 11.5, mix(shade, INK, 0.35), far=120.0)


def _paint_speeds(area: Canvas, views: list[View], look: Look, fastest: float) -> None:
    """Velocidade de cada gesto no tempo, de 0,1 s antes de soltar até o contato."""
    area.rgb[:] = PANEL
    end = max(view.ms(view.contact) for view in views) + 10.0
    begin = max(min(view.ms(view.start) for view in views), -110.0)

    def at(ms, speed) -> np.ndarray:
        return np.stack(((np.asarray(ms) - begin) / (end - begin) * area.width,
                         area.height - 4.0 - np.asarray(speed) / fastest * (area.height - 24.0)), axis=-1)

    for value in round_ticks(0.0, fastest, 3)[1:]:
        y = float(at(0.0, value)[1])
        area.rect(0, y - 0.5, area.width, y + 0.5, GRID)
        area.text(4, y - 4, f"{value:.0f} px/s", 10.5, FAINT)
    x = float(at(0.0, 0.0)[0])
    area.rect(x - 1.0, 0, x + 1.0, area.height, INK, 0.8)
    area.text(x + 6, 13, "soltou", 10.5, SOFT)
    for view, shade in zip(views, _shades(look, len(views))):
        ms = (view.track.t - view.track.release_time) * 1000.0
        ok = np.isfinite(view.speed) & (ms >= begin) & (np.arange(len(ms)) <= view.contact)
        area.line(at(ms[ok], view.speed[ok]), 2.0, shade)
