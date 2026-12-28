"""A rota na tela em uma imagem só: o caminho do dedo e o da carta, a passagem de perto, os números e os alertas."""
from __future__ import annotations


import numpy as np

from .evidence_draw import (
    BG, FAINT, FINGER, GRID, INK, MARGIN, PANEL, SOFT, WIDE, Labels, Shot, header, header_height, legend, outward, paint_cone, paint_finger,
    paint_place, paint_strobe, slots_of, warning_sign,
)
from .evidence_view import AFTER, BEFORE, JUDGE, Look, View, alert_text, frame_name, number, passage_numbers, passage_rows, widths_text
from .mathx import norm
from .raster import Canvas, mix, text_width, wrap
from .result import ThrowReport
from .track import MotionTrack


SIDE = 480                                 # coluna da direita: a passagem de perto, os números e os alertas
CLOSE = 400                                # lado do quadro da passagem de perto
GAP = 24
FOOT = 34


def _moved(track: MotionTrack, other: MotionTrack | None) -> bool:
    """O mesmo lugar de pouso aparece em outro ponto da tela na outra gravação?"""
    if other is None or track.camera is None or other.camera is None:
        return False
    here, there = (t.camera.at_sample(-1).project(track.goal_pos)[0] for t in (track, other))
    return float(norm(here - there)) > 4.0


def write_route(
    track: MotionTrack, path: str, other: MotionTrack | None = None, report: ThrowReport | None = None, look: Look = AFTER,
    other_look: Look = BEFORE, slots=None, title: str = "", other_report: ThrowReport | None = None,
) -> str:
    """O caminho do dedo e o da carta, um ponto por quadro, com as poses por baixo e o instante de soltar marcado.

    Ao lado, a passagem de perto, com o lugar em que a carta estaria se seguisse o gesto, os números e os alertas.
    `other`: a mesma gravação em outra versão, na outra cor.
    """
    main = View(track, report, look)
    views = ([View(other, other_report, other_look)] if other is not None else []) + [main]
    tr = main.track
    limit = main.take.limits["handoff_direction_deg"]
    covered = []
    for view in views:
        covered += view.track.silhouettes[max(view.track.cut - 1, 0):view.contact + 1] + [view.track.px[: view.contact + 1]]
        if view.has_finger:
            covered.append(view.track.finger[: view.track.cut])
    covered = np.concatenate(covered)
    lo, hi = covered.min(axis=0) - 40.0, covered.max(axis=0) + 40.0

    text = (
        f"{main.seen.capitalize()}. Cada ponto é um quadro, e o número diz qual quadro do voo. Os contornos são as poses {main.of_thing}"
        + (", com o canto do número cheio" if main.is_card else "") + ". " + " ".join(main.notes)
        + (" A câmera do jogo mudou entre as duas gravações: os lugares de pouso desenhados são os de depois." if _moved(tr, other) else "")
    )
    rows = [passage_rows(passage_numbers(view.track, each)) for view, each in zip(views, (other_report, report)[-len(views):])]
    alerts = sorted(main.alerts, key=lambda a: a.metadata["t"])
    beside = _side_height(main, rows, alerts, bool(report and other_report))
    # A escala decide a largura, a largura decide quantas linhas o texto ocupa, e elas decidem a escala
    scale = 1.0
    for _ in range(3):
        wide = max(int(round((hi[0] - lo[0]) * scale)), 420)
        top = header_height(text, wide + SIDE + GAP + 2 * MARGIN) + 12
        scale = min((WIDE - top - FOOT) / float(hi[1] - lo[1]), (WIDE - SIDE - GAP - 2 * MARGIN) / float(hi[0] - lo[0]), 1.6)
    tall = int(round((hi[1] - lo[1]) * scale))
    canvas = Canvas(wide + SIDE + GAP + 2 * MARGIN, top + max(tall, beside) + FOOT, BG)
    header(canvas, f"{title or track.name}: rota na tela", text)
    names = [("antes", "antes"), ("depois", "depois")] if other is not None else [("voo", "depois")]
    names += ([(f"{main.thing[2:]} na mão", "mao")] if tr.has_gesture else []) + ([("dedo", "dedo")] if main.has_finger else [])
    legend(canvas, names, 36, [other_look, look])

    plot = canvas.view(MARGIN, top, wide, tall)
    shot = Shot(plot, 0.5 * (lo + hi), scale)
    paint_place(shot, tr, -1, slots_of(tr, slots))
    _paint_routes(shot, views, limit)

    x, y = MARGIN + wide + GAP, top
    if tr.has_gesture:
        y = _paint_passage(canvas, x, y, views, limit)
    y = _paint_rows(canvas, x, y, views, rows)
    _paint_alerts(canvas, x, y, main, alerts, views[0] if report and other_report else None)
    canvas.text(MARGIN, canvas.height - 12, JUDGE, 12, FAINT)
    return canvas.save(path)


# ---------------------------------------------------------------------- a rota inteira

def _paint_routes(shot: Shot, views: list[View], limit: float) -> None:
    main, plot = views[-1], shot.canvas
    tr, release = main.track, max(main.track.cut - 1, 0)
    for view in views:
        for i in range(max(view.track.cut - 1, 0), view.contact + 1):
            held = i < view.track.cut
            paint_strobe(shot, view, i, SOFT if held else view.look.color, 1.0 if view is main else 0.75)
    if tr.has_gesture and not main.resting:
        # O tamanho do cone é o que o gesto anda em 0,05 s
        paint_cone(shot, tr.px[release], main.reference, limit, min(max(float(norm(main.reference)) * 0.05, 90.0), 260.0))
    avoid = []
    if main.has_finger:
        finger = shot.at(tr.finger[: tr.cut])
        plot.line(finger, 2.0, FINGER)
        for p in finger:
            plot.disc(p, 3.0, FINGER)
        paint_finger(plot, finger[-1], 34.0 * shot.scale)
        avoid += list(finger)
    for view in views:
        way, cut = shot.at(view.track.px[: view.contact + 1]), max(view.track.cut, 1)
        for part, color in ((way[:cut], SOFT), (way[cut - 1:], view.look.color)):
            plot.line(part, 2.2, color)
        for i, p in enumerate(way):
            plot.disc(p, 5.5, PANEL)
            plot.disc(p, 4.0, SOFT if i < view.track.cut else view.look.color)
        for a, b in zip(way[:-1], way[1:]):
            avoid += [a + (b - a) * k for k in np.linspace(0.0, 1.0, max(int(norm(b - a) / 5.0), 2))]
    labels = Labels(plot, avoid)
    for view in reversed(views):
        _label_route(labels, view, shot, view is main, len(views) == 1)


def _label_route(labels: Labels, view: View, shot: Shot, main: bool, alone: bool) -> None:
    """O instante de soltar, o contato, o maior passo e os números dos quadros; os quadros com alerta vêm primeiro."""
    tr, way = view.track, shot.at(view.track.px)
    begin = max(tr.cut - 1, 0)
    ink = INK if alone else mix(INK, view.look.color, 0.40)     # duas rotas que se cruzam: o número diz de qual delas é
    if main:
        labels.canvas.ring(way[begin], 11.0, 2.0, INK)
        labels.put(way[begin], "soltou" if tr.has_gesture else "início", outward(way, begin), 13, INK, bold=True, far=160.0)
        labels.put(way[view.contact], f"contato, voo+{view.flight(view.contact)}", outward(way, view.contact), 13, INK, bold=True, far=160.0)
    biggest = begin + 1 + int(np.argmax(view.steps[begin + 1:max(view.contact, begin + 1) + 1]))
    name = "maior passo" if alone else f"{view.look.name.lower()}, maior passo"
    # Em larguras o maior passo pode ser outro, porque longe da câmera a carta é menor: os dois estão na coluna ao lado
    both = view.widths(biggest) >= max(map(view.widths, range(begin + 1, max(view.contact, begin + 1) + 1)))
    labels.put(0.5 * (way[biggest - 1] + way[biggest]), f"{name}: {view.steps[biggest]:.0f} "
                                                        f"px" + (f", {widths_text(view.widths(biggest))}" if both else ""),
               outward(way, biggest), 12, ink, far=260.0)
    flagged = [i for i in range(begin + 1, view.contact) if view.alerts_at(i)] if main else []
    round_ones = [begin + 1, *range(begin + 5, view.contact, 5)]
    for i in dict.fromkeys(flagged + round_ones + list(range(begin + 2, view.contact))):
        alarm = i in flagged
        labels.put(way[i], str(view.flight(i)), outward(way, i), 11.5, ink, bold=alarm, far=70.0 if alarm or i in round_ones else 24.0, sign=alarm)


# ---------------------------------------------------------------------- coluna da direita

def _side_height(main: View, rows, alerts, compared: bool) -> int:
    close = 24 + CLOSE + 19 * len(_passage_text(main)) + 20 if main.track.has_gesture else 0
    return close + 28 + (21 if len(rows) == 1 else 40) * len(rows[0]) + (38 + sum(19 * len(lines) + 3 for lines in _alert_blocks(alerts)) if alerts or compared else 0)


def _passage_text(main: View) -> list[str]:
    limit = number(main.take.limits["handoff_direction_deg"])
    text = "Cada seta é o passo de um quadro. " + (
        f"{main.held_still.capitalize()}: não há rumo a continuar." if main.resting else
        f"Os círculos vazios são onde {main.thing} estaria se seguisse o gesto, e o cone é o rumo dele com o limite de {limit} graus."
    )
    return wrap(text, 11.5, SIDE)


def _paint_passage(canvas: Canvas, x: int, y: int, views: list[View], limit: float) -> int:
    """Os dois passos antes e os dois depois de soltar, ampliados: é aqui que o voo continua, ou não, o arraste."""
    main = views[-1]
    tr, k = main.track, main.track.cut - 1
    canvas.text(x, y + 13, "A passagem de perto", 13, INK, bold=True)
    y += 24
    dt = main.take.limits["ref_frame_s"]
    ahead = np.zeros((0, 2)) if main.resting else tr.px[k] + main.reference * dt * np.array([[1.0], [2.0]])
    near = np.concatenate([view.track.px[max(view.track.cut - 3, 0):view.track.cut + 2] for view in views] + [ahead])
    lo, hi = near.min(axis=0), near.max(axis=0)
    wide = float(tr.width_px[k])
    side = min(max(1.4 * float((hi - lo).max()), 0.6 * wide), 3.0 * wide)
    area = canvas.view(x, y, SIDE, CLOSE)
    shot = Shot(area, 0.5 * (lo + hi), CLOSE / side)
    paint_place(shot, tr, k, [])
    if not main.resting:
        paint_cone(shot, tr.px[k], main.reference, limit, max(2.4 * float(norm(main.reference)) * dt, 0.2 * side))
    if main.has_finger:
        area.line(shot.at(tr.finger[: tr.cut]), 2.0, FINGER)
        paint_finger(area, shot.at(tr.finger[k]), 34.0 * shot.scale)
    if len(ahead):
        area.dashes(shot.at(tr.px[k]), shot.at(ahead[-1]), 1.5, INK, 0.6)
        for p in shot.at(ahead):
            area.ring(p, 9.0, 1.8, INK)
    avoid = [*shot.at(ahead), shot.at(tr.px[k])]
    for view in views:
        cut = view.track.cut
        for i in range(max(cut - 4, 0) + 1, min(cut + 3, len(view.track))):
            a, b = shot.at(view.track.px[i - 1:i + 1])
            color = SOFT if i < cut else view.look.color
            area.arrow(a, b, 6.0, PANEL, 0.8, head=14.0)
            area.arrow(a, b, 3.0, color, head=13.0)
            avoid += [a + (b - a) * u for u in np.linspace(0.0, 1.0, max(int(norm(b - a) / 6.0), 2))]
    area.disc(shot.at(tr.px[k]), 5.0, INK)
    area.ring(shot.at(tr.px[k]), 11.0, 2.0, INK)
    labels = Labels(area, avoid)
    labels.put(shot.at(tr.px[k]), "soltou", outward(shot.at(tr.px), k), 12.5, INK, bold=True, far=140.0)
    for view in reversed(views):
        way = shot.at(view.track.px)
        ink = INK if len(views) == 1 else mix(INK, view.look.color, 0.40)
        for i in range(view.track.cut, min(view.track.cut + 3, len(view.track))):
            away = way[i] - shot.at(ahead).mean(axis=0) if len(ahead) else outward(way, i)     # longe dos círculos vazios
            labels.put(way[i], frame_name(view.flight(i)), away, 11.5, ink, far=60.0)
    canvas.frame(x, y, x + SIDE, y + CLOSE, GRID, 1.0)
    y += CLOSE + 4
    for line in _passage_text(main):
        y += 19
        canvas.text(x, y, line, 11.5, SOFT)
    return y + 16


def _paint_rows(canvas: Canvas, x: int, y: int, views: list[View], rows: list[list[tuple[str, str]]]) -> int:
    """Os números da passagem e do voo. Com duas versões, uma ao lado da outra embaixo do nome."""
    canvas.text(x, y + 13, "Em números", 13, INK, bold=True)
    y += 28
    for each in zip(*rows):
        label = each[0][0]
        canvas.text(x, y + 13, label, 11.5, SOFT)
        if len(views) == 1:
            canvas.text(x + SIDE, y + 13, each[0][1], 12, INK, align="right")
            y += 21
            continue
        for k, (view, (_label, value)) in enumerate(zip(views, each)):
            at = x + k * (SIDE // 2)
            canvas.disc((at + 5, y + 26), 4.0, view.look.color)
            canvas.text(at + 15, y + 31, value, 11.5 if text_width(value, 11.5) < SIDE // 2 - 18 else 10.5, INK)
        y += 40
    return y


def _alert_blocks(alerts) -> list[list[str]]:
    return [wrap(alert_text(issue), 12, SIDE - 96) for issue in alerts]


def _paint_alerts(canvas: Canvas, x: int, y: int, main: View, alerts, before: View | None) -> None:
    if not alerts and before is None:
        return
    title = "Alertas" if len(alerts) != 1 else "Alerta"
    canvas.text(x, y + 25, title if before is None else f"{title} do depois: {len(alerts)}. O antes tinha {len(before.alerts)}", 13, INK, bold=True)
    y += 38
    for issue, lines in zip(alerts, _alert_blocks(alerts)):
        warning_sign(canvas, x, y + 14, 13)
        canvas.text(x + 21, y + 13, frame_name(main.flight(main.frame_of(issue.metadata["t"]))), 12, INK, bold=True)
        for line in lines:
            canvas.text(x + 96, y + 13, line, 12, INK)
            y += 19
        y += 3
