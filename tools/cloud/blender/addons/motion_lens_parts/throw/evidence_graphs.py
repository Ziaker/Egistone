"""Gráficos no tempo: velocidade, direção, giro, esticão e curvatura, atravessando o instante de soltar."""
from __future__ import annotations

from dataclasses import dataclass
import math

import numpy as np

from .evidence_draw import ALERT, BG, FAINT, GRID, INK, MARGIN, PANEL, SOFT, WIDE, header, header_height, legend, round_ticks, warning_sign
from .evidence_view import AFTER, BEFORE, DRAW_FPS, JUDGE, Look, View, alert_text, frame_name, number
from .evidence_words import accents
from .limits import changed_limits
from .mathx import angle_deg, norm, wrap_deg
from .raster import Canvas, Color, text_width
from .result import ThrowReport
from .track import MotionTrack


LEFT, HEIGHT = 96, 176                     # margem dos números e altura de cada gráfico
TITLES = {
    "velocidade": "Velocidade na tela, px/s",
    "rumo": "Direção na tela, graus",
    "giro": "Velocidade de giro, graus por quadro de 1/60 s",
    "forma": "Esticão, vezes o tamanho normal",
    "curva": "Curvatura",
}
ARROWS = {0: "→", 90: "↓", 180: "←", 270: "↑"}
CHANNEL_PLOT = {
    "direcao": "rumo", "lado": "rumo", "trajetoria": "rumo", "rotacao": "giro", "giro": "giro", "inclinacao": "giro", "tamanho": "forma", "esticao": "forma",
    "curvatura": "curva",
}                                          # os outros canais (`posicao`, `velocidade`, `aceleracao`...) vão no de velocidade


@dataclass
class _Curve:
    """Um canal de uma trilha, um valor por quadro. NaN = nesse quadro ele não existe."""

    values: np.ndarray
    extra: np.ndarray | None = None        # segunda linha do mesmo canal, mais fina


def _curves(view: View, anchor: float) -> dict[str, _Curve]:
    """Os cinco canais. `anchor`: rumo de referência, em graus, para o ângulo não dar a volta de um quadro para outro."""
    tr = view.track
    heading, last = view.heading.copy(), anchor
    for i in np.nonzero(np.isfinite(heading))[0]:
        heading[i] = last = last + float(wrap_deg(heading[i] - last))
    frames = np.concatenate(([np.nan], np.diff(tr.t) * DRAW_FPS))      # quantos quadros de 1/60 s dura cada passo
    return {
        "velocidade": _Curve(view.speed),
        "rumo": _Curve(heading),
        "giro": _Curve(view.roll / frames, norm(view.turns) / frames),
        "forma": _Curve(tr.shape[:, 1], tr.shape[:, 0]),
        "curva": _Curve(np.zeros(len(tr)) if tr.bend is None else np.asarray(tr.bend, dtype=np.float64)),
    }


class _Plot:
    """Um gráfico no tempo: milissegundos contados do instante de soltar, na horizontal."""

    def __init__(self, canvas: Canvas, top: int, head: int, span: tuple[float, float], lo: float, hi: float) -> None:
        self.canvas, self.top, self.head, self.span, self.lo, self.hi = canvas, top, head, span, lo, hi
        self.area = canvas.view(LEFT, top, canvas.width - LEFT - MARGIN, head + HEIGHT)
        self.area.rgb[:] = PANEL

    def x(self, ms):
        return (np.asarray(ms, dtype=np.float64) - self.span[0]) / (self.span[1] - self.span[0]) * self.area.width

    def y(self, value):
        return self.head + (self.hi - np.asarray(value, dtype=np.float64)) / (self.hi - self.lo) * HEIGHT

    def grid(self, ticks, label, frames) -> None:
        for ms in frames:
            self.upright(ms, GRID, 0.45, 1.0)
        for value in ticks:
            y = float(self.y(value))
            self.area.rect(0, y - 0.5, self.area.width, y + 0.5, GRID)
            self.canvas.text(LEFT - 8, self.top + min(max(y, 5.0), self.area.height - 6.0) + 5.5, label(value), 11.5, SOFT, align="right")

    def band(self, *corners: tuple[float, float]) -> None:
        """Área de um limite: cantos em (ms, valor)."""
        pts = np.array([[self.x(ms), self.y(v)] for ms, v in corners])
        self.area.polygon(pts, INK, 0.12)
        self.area.line(pts, 1.0, INK, 0.5, closed=True)

    def curve(self, ms, values, color: Color, thin: bool = False) -> None:
        ok = np.isfinite(values)
        pts = np.stack((self.x(ms), self.y(np.where(ok, values, 0.0))), axis=1)
        cuts = np.nonzero(np.diff(np.concatenate(([False], ok, [False])).astype(int)))[0].reshape(-1, 2)
        self.area.lines([pts[a:b] for a, b in cuts], 1.2 if thin else 2.2, color, 0.65 if thin else 1.0)
        if not thin:
            for p in pts[ok]:
                self.area.disc(p, 3.2, color)

    def upright(self, ms: float, color: Color, alpha: float, width: float = 1.5) -> None:
        self.area.rect(self.x(ms) - width * 0.5, 0, self.x(ms) + width * 0.5, self.area.height, color, alpha)


def write_graphs(
    track: MotionTrack, path: str, other: MotionTrack | None = None, report: ThrowReport | None = None, look: Look = AFTER,
    other_look: Look = BEFORE, title: str = "", other_report: ThrowReport | None = None,
) -> str:
    """Velocidade, direção, giro, esticão e curvatura no mesmo eixo do tempo, atravessando o instante de soltar.

    As faixas claras são os limites do criador para a passagem. `other`: a mesma gravação em outra versão, na outra cor.
    """
    main = View(track, report, look)
    views = ([View(other, other_report, other_look)] if other is not None else []) + [main]
    tr = main.track
    last = min(main.contact + 6, len(tr) - 1)
    span = (main.ms(main.start) - 6.0, main.ms(last) + 6.0)
    anchor = float(angle_deg(main.reference)) if not main.resting else -90.0
    curves = [_curves(view, anchor) for view in views]
    frames = [main.ms(i) for i in range(main.start, last + 1)]

    text = (
        "Um ponto por quadro. Ângulo na tela: 0 = direita, -90 = para cima; uma volta (360) mais alto ou mais baixo é o mesmo rumo. Giro "
        "positivo = anti-horário para quem olha; a linha fina é a "
        f"rotação total, com a virada e o balanço. No esticão, a linha grossa é a altura {main.of_thing} e a fina é a largura. "
        f"" + " ".join(main.notes)
        + (f" Os alertas marcados são os do depois ({len(main.alerts)}); o antes tinha {len(views[0].alerts)}." if report and other_report else "")
    )
    top = header_height(text, WIDE) + 38
    notes = _alert_notes(main, span)
    heads = {name: (19 * (max(row for _x, _left, _label, row, _quiet in notes[name]) + 1) + 6 if notes[name] else 0) for name in TITLES}
    canvas = Canvas(WIDE, top + 5 * (HEIGHT + 34) + sum(heads.values()) + 76, BG)
    header(canvas, f"{title or track.name}: gráficos da passagem e do voo", text)
    names = [("antes", "antes"), ("depois", "depois")] if other is not None else [(main.thing[2:], "depois")]
    legend(canvas, names + ([(_limit_name(main), "limite")] if tr.has_gesture else []) + ([("alerta", "alerta")] if main.alerts else [])
           + ([("aviso, sem peso", "aviso")] if any(quiet for each in notes.values() for *_rest, quiet in each) else []),
           36, [other_look, look])

    y = top + 26
    for k, name in enumerate(TITLES):
        plot = _graph(canvas, y, heads[name], name, main, views, [each[name] for each in curves], span, frames)
        if k == 0:
            _phase_strip(canvas, main, plot, top - 6)
        plot.upright(main.ms(main.contact), INK, 0.35)
        plot.upright(0.0, INK, 0.9, 2.0)
        for x, _left, _label, row, quiet in notes[name]:
            plot.area.rect(x - 0.75, 17.0 + 19.0 * row, x + 0.75, plot.area.height, SOFT if quiet else ALERT, 0.55)
        for _x, left, label, row, quiet in notes[name]:
            at = 17.0 + 19.0 * row
            if quiet:
                plot.area.ring((left + 7.0, at - 5.0), 4.5, 1.5, SOFT)
            else:
                warning_sign(plot.area, left, at, 12)
            plot.area.text(left + 19.0, at - 0.5, label, 11.5, SOFT if quiet else INK, halo=PANEL, halo_px=3.0)
        y += HEIGHT + 34 + heads[name]

    y += -34
    for i in range(main.start, last + 1):
        flight = main.flight(i)
        canvas.text(LEFT + float(plot.x(main.ms(i))), y + 19, "soltar" if flight == 0 else str(flight), 11, SOFT if flight else INK,
                    align="center", bold=flight == 0)
    for ms in np.arange(math.ceil(span[0] / 50.0), math.floor(span[1] / 50.0) + 1) * 50.0:
        canvas.text(LEFT + float(plot.x(ms)), y + 40, f"{ms:.0f} ms", 11, FAINT, align="center")
    canvas.text(MARGIN, y + 19, "quadro", 11, FAINT)
    canvas.text(MARGIN, y + 40, "tempo", 11, FAINT)
    canvas.text(MARGIN, canvas.height - 12, JUDGE, 12, FAINT)
    return canvas.save(path)


def _graph(canvas: Canvas, y: int, head: int, name: str, main: View, views: list[View], curves: list[_Curve], span, frames) -> _Plot:
    """Desenha um dos cinco gráficos, com o título, o limite do criador e os valores ao soltar e no primeiro quadro do voo."""
    shown = []
    for view, curve in zip(views, curves):
        ms = (view.track.t - view.track.release_time) * 1000.0
        inside = (ms >= span[0]) & (ms <= span[1])
        shown += [v[inside] for v in (curve.values, curve.extra) if v is not None]
    values = np.concatenate(shown)
    values = values[np.isfinite(values)] if np.any(np.isfinite(values)) else np.zeros(1)
    lo, hi = float(values.min()), float(values.max())
    if name == "velocidade":
        lo, hi = 0.0, max(hi * 1.12, 1.0)
        ticks, label = round_ticks(lo, hi, 4), lambda v: f"{v:.0f}"
    elif name == "rumo":
        lo, hi = math.floor(lo / 45.0 - 0.2) * 45.0, math.ceil(hi / 45.0 + 0.2) * 45.0
        every = next(step for step in (45.0, 90.0, 180.0, 360.0) if (hi - lo) / step <= 6.0)
        ticks = np.arange(math.ceil(lo / every), math.floor(hi / every) + 1) * every
        label = lambda v: f"{number(wrap_deg(v), 0)} {ARROWS.get(int(round(v)) % 360, '')}".strip()  # noqa: E731
    else:
        room = max((hi - lo) * 0.10, {"giro": 2.0, "forma": 0.05, "curva": 0.03}[name])
        lo, hi = lo - room, hi + room
        ticks, label = round_ticks(lo, hi, 4), number
    plot = _Plot(canvas, y, head, span, lo, hi)
    plot.grid(ticks, label, frames)
    limit = _creator_limit(plot, name, main, curves[-1])
    for view, curve in zip(views, curves):
        ms = (view.track.t - view.track.release_time) * 1000.0
        if curve.extra is not None:
            plot.curve(ms, curve.extra, view.look.color, thin=True)
        plot.curve(ms, curve.values, view.look.color)

    x = LEFT + canvas.text(LEFT, y - 9, TITLES[name], 13, INK, bold=True)
    canvas.text(x + 14, y - 9, limit, 12, FAINT)
    x = canvas.width - float(MARGIN)
    for view, curve in reversed(list(zip(views, curves))):
        reading = _reading(name, view, curve.values)
        x -= text_width(reading, 12)
        canvas.text(x, y - 9, reading, 12, SOFT)
        x -= 14
        canvas.disc((x + 4, y - 14), 4.5, view.look.color)
        x -= 26
    return plot


def _reading(name: str, view: View, values: np.ndarray) -> str:
    """Os números que o olho não tira de uma curva: ao soltar, no primeiro quadro do voo e o pico."""
    digits = {"velocidade": 0, "rumo": 0, "giro": 1, "forma": 2, "curva": 2}[name]
    if name == "rumo":
        values = wrap_deg(values)

    def at(i: int) -> str:
        return number(values[i], digits) if np.isfinite(values[i]) else "parada"

    begin = max(view.track.cut - 1, 0)
    text = f"ao soltar {at(begin)}, voo+1 {at(begin + 1)}" if view.track.has_gesture else f"voo+2 {at(1)}"
    if name in ("velocidade", "giro"):
        part = np.nan_to_num(values[begin + 1:view.contact + 1])
        top = begin + 1 + int(np.argmax(np.abs(part)))
        text += f", pico {at(top)} em {frame_name(view.flight(top))}"
    return text


def _limit_name(view: View) -> str:
    """Faixa com outro valor não é o limite do criador, e a legenda não pode dizer que é."""
    drawn = ("ref_frame_s", "handoff_", "spin_reverse_window_s")
    return "limite trocado nesta medida" if any(text.startswith(drawn) for text in changed_limits(view.take.limits)) else "limite do criador"


def _creator_limit(plot: _Plot, name: str, view: View, curve: _Curve) -> str:
    """Desenha a faixa em que o criador quer o canal logo depois de soltar, e devolve o limite escrito."""
    take, lim = view.take, view.take.limits
    if not view.track.has_gesture:
        return ""
    frame, window = lim["ref_frame_s"] * 1000.0, lim["handoff_direction_window_s"] * 1000.0
    release = float(curve.values[view.track.cut - 1])
    if view.resting and name in ("velocidade", "rumo"):
        return f"sem limite: {view.held_still}"
    if name == "velocidade":
        low, high = lim["handoff_speed_min"], lim["handoff_speed_max"]
        pace = float(norm(view.reference))
        a, b = low * pace, high * pace
        plot.band((0.0, a), (frame, a), (frame, b), (0.0, b))
        return f"limite: {number(low)} a {number(high)} vez a velocidade na mão, no 1º quadro"
    if name == "rumo":
        aim, wide = float(angle_deg(view.reference)), lim["handoff_direction_deg"]
        plot.band((0.0, aim - wide), (window, aim - wide), (window, aim + wide), (0.0, aim + wide))
        return f"limite: {number(wide)} graus do gesto por {window:.0f} ms"
    if name == "giro":
        end = lim["spin_reverse_window_s"] * 1000.0
        plot.band((0.0, plot.lo), (end, plot.lo), (end, plot.hi), (0.0, plot.hi))
        return f"limite: sem inverter por {end:.0f} ms"
    if name == "forma":
        grow = lim["handoff_shape_per_frame"] * window / frame
        plot.band((0.0, release), (window, release - grow), (window, release + grow))
        return f"limite: {number(lim['handoff_shape_per_frame'] * 100.0)}% por quadro na passagem"
    return ""


def _phase_strip(canvas: Canvas, view: View, plot: _Plot, y: int) -> None:
    """Fases do lançamento por cima dos gráficos."""
    t0 = view.track.release_time
    for name, (a, b) in view.take.phases.items():
        x0, x1 = (float(np.clip(plot.x((t - t0) * 1000.0), 0.0, plot.area.width)) + LEFT for t in (a, b))
        if x1 - x0 < 3.0:
            continue
        canvas.rect(x0 + 1.0, y - 17, x1 - 1.0, y + 4, GRID, 0.9)
        if text_width(name, 11.5) < x1 - x0 - 6.0:
            canvas.text(0.5 * (x0 + x1), y - 1, name, 11.5, INK, align="center")


def _alert_notes(view: View, span: tuple[float, float]) -> dict[str, list[tuple[float, float, str, int, bool]]]:
    """Alertas de cada gráfico, no canal deles: (x do quadro, x do texto, texto, linha, é só aviso). Um texto nunca cobre
    outro. Entram também os avisos que quebram um limite do criador: o ponto fora da faixa precisa de explicação."""
    wide = WIDE - LEFT - MARGIN
    out: dict[str, list[tuple[float, float, str, int, bool]]] = {name: [] for name in TITLES}
    for issue in sorted(view.alerts + view.quiet, key=lambda a: a.metadata["t"]):
        ms = view.ms(view.frame_of(issue.metadata["t"]))
        if not span[0] <= ms <= span[1]:
            continue
        notes = out[CHANNEL_PLOT.get(issue.bone, "velocidade")]
        x = (ms - span[0]) / (span[1] - span[0]) * wide
        quiet = issue in view.quiet
        cause = issue.metadata.get("reflex_of")
        label = alert_text(issue) + (f", reflexo de {accents(cause.replace('_', ' '))}" if cause
                                     else ", sem peso: medido sem câmera" if quiet else "")
        size = text_width(label, 11.5) + 24.0
        left = min(x + 5.0, wide - size)
        row = 0
        while any(r == row and left < a + text_width(b, 11.5) + 40.0 and a < left + size + 12.0 for _x, a, b, r, _q in notes):
            row += 1
        notes.append((x, left, label, row, quiet))
    return out
