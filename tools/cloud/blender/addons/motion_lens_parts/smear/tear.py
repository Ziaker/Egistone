"""O desenho do rasgo, em (altura ao longo da parte, fração do caminho): tufos com pontas, fio de fora e franja.

O que se vê no vídeo: no quadro do borrão cada membro vira dois ou três tufos altos, com pontas dos dois lados e vazio entre eles,
mais um fio fino por fora. As pontas seguem o arco, têm um lado quase reto e a ponta virada para fora; as longas ficam de um lado só.
"""
from __future__ import annotations

from dataclasses import dataclass, replace

import numpy as np

from .style import Style
from .sweep import RES, Outline, Run, Silhouette, Sweep, _unit, outlines, raster

THICK = 0.25                        # a parte precisa ter ao menos esta altura, de través do movimento, para um fio correr por fora dela
BAND = 0.14                         # faixa de cor mais baixa que isto não tem tufos só dela: divide os da vizinha, cada altura com a sua cor
LONG = 1.4                          # caminho longo: a linha anda ao menos isto vezes a largura dela. Abaixo disso, faixas em vez de tufos
STEP = 0.03                         # largura de cada coluna de uma lasca, em tamanhos da parte: o bastante para a curva do arco


@dataclass
class Shard:
    """Um pedaço do rasgo: grade de linhas por colunas em (altura, fração do caminho). `out` desloca cada ponto para fora da ponta."""

    sweep: Sweep
    high: np.ndarray
    q: np.ndarray
    kind: str
    out: np.ndarray | None = None

    def points(self) -> np.ndarray:
        """A grade na tela, com a distância até a câmera se o caminho tiver: (linhas, colunas, 2 ou 3)."""
        if self.out is None:
            return self.sweep.at(self.high, self.q)
        q = np.linspace(0, 1, 41)                                           # o fio é um traço só: um polinômio alisa o caminho da ponta
        spine = self.sweep.at(np.full(41, self.high.flat[0]), q)
        fit = np.polynomial.Polynomial.fit
        curve = [fit(q, spine[:, k], 5, domain=[0, 1]) for k in range(spine.shape[1])]
        inside = self.q.clip(0, 1)
        ahead = np.stack([c.deriv()(inside) for c in curve], -1)
        spot = np.stack([c(inside) for c in curve], -1) + (self.q - inside)[..., None] * ahead
        side = _unit(np.stack((-ahead[..., 1], ahead[..., 0]), -1))
        inner = (self.sweep.at(np.maximum(self.high - 0.15, 0.0), inside) - spot)[..., :2]
        side = -side if (side * inner).sum() > 0 else side                  # para fora: o lado contrário ao do resto da parte
        spot[..., :2] += side * self.out[..., None] * self.sweep.run.cut.size
        return spot

    def source(self) -> tuple[np.ndarray, np.ndarray]:
        if self.out is None:
            return self.sweep.source(self.high, self.q)
        y, x = self.sweep.source(np.array(self.sweep.run.height), np.array(0.5))               # o fio é o rastro da ponta: uma cor só, a dela
        return np.full(self.high.shape, y), np.full(self.high.shape, x)


def ring(grid) -> np.ndarray:
    """O contorno de uma grade, em ordem."""
    return np.concatenate((grid[0], grid[1:, -1], grid[-1, -2::-1], grid[-2:0:-1, 0]))


def _ease(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


# ---------------------------------------------------------------------------------------------------- pontas e fendas

def _spikes(rng, style: Style, start: float, stop: float, long_share: float, deep: float = 0.45) -> tuple[np.ndarray, np.ndarray]:
    """O lado de um tufo: (altura, quanto ele sai da borda). Pontas longas têm base larga; entre duas pontas há um recuo."""
    high, out, s, since = [start], [0.0], start, 0.0
    while True:
        big = since > 0.05 and rng.random() < long_share
        size = style.long * rng.uniform(0.45, 1.25) if big else style.short * rng.uniform(0.35, 1.45)
        base = style.pitch * rng.uniform(0.55, 1.35) + (0.20 * size if big else 0.0)
        if s + base > stop:
            base = stop - s
            if base < 0.35 * style.pitch:
                break
            size = min(size, 3 * base)
        since = 0.0 if big else since + base
        dent = -rng.uniform(0.0, deep) * style.short
        lean = rng.uniform(0.70, 0.93) if rng.random() < 0.85 else rng.uniform(0.15, 0.4)      # quase sempre a ponta olha para fora
        bend = rng.uniform(1.0, 1.6)
        rise = np.linspace(0, 1, 5)[1:]
        first = out[-1]
        high += list(s + base * lean * rise) + [s + base * (lean + (1 - lean) * 0.5), s + base]
        out += list(first + (size - first) * rise ** bend) + [dent + (size - dent) * 0.42, dent]
        s += base
    high.append(stop)
    out.append(0.0)
    return np.array(high), np.array(out)


def _slits(rng, style: Style, start: float, stop: float) -> list[tuple[float, float, float]]:
    """Fendas de um tufo: (altura, meia abertura, quanto da largura elas cortam). Nenhuma perto da ponta de cima ou da de baixo."""
    room = stop - start - 0.16
    count = int(rng.poisson(style.slits * max(room, 0.0))) if room > 0 else 0
    out: list[tuple[float, float, float]] = []
    for at in sorted(start + 0.10 + room * rng.random(count)):
        if not out or at - out[-1][0] >= 0.10:
            out.append((float(at), rng.uniform(0.008, 0.024), rng.uniform(0.45, 1.25)))
    return out


def _notch(high, slit) -> np.ndarray:
    at, half, _depth = slit
    return (1 - np.abs(high - at) / half).clip(0, 1) ** 0.8


# ---------------------------------------------------------------------------------------------------- tufos

def _rows(sweep: Sweep, q: float):
    """(da altura para a distância na tela, e de volta). As medidas do rasgo valem na tela: num membro que aponta para a câmera as linhas se
    apertam, e um rasgo medido na altura dele viraria fiapo. Nos outros casos as duas coisas são a mesma."""
    if sweep.run.cut.fan is None:
        return (lambda high: high), (lambda far: far)
    rows, gone = sweep.spread(q)
    return (lambda high: np.interp(high, rows, gone)), (lambda far: np.interp(far, gone, rows))


def _tuft(rng, style: Style, sweep: Sweep, left, right, start: float, stop: float, long_left: float, long_right: float, joint: bool) -> list[Shard]:
    """Um tufo entre `left` e `right`, frações do caminho por altura. `joint`: ele nasce na junta, sem ponta em cima."""
    half = np.array((start + stop) / 2)
    seen, high_at = _rows(sweep, float(left(half) + right(half)) / 2)
    start, stop = float(seen(start)), float(seen(stop))
    sides = [_spikes(rng, style, start, stop, share) for share in (long_left, long_right)]
    slits = [(slit, rng.random() < (long_right + 0.1) / (long_left + long_right + 0.2)) for slit in _slits(rng, style, start, stop)]
    wedge = [at + half * k for (at, half, _d), _s in slits for k in (-1, -0.5, 0, 0.5, 1)]
    down = np.unique(np.concatenate((*(h for h, _o in sides), wedge, np.linspace(start, stop, max(4, round((stop - start) / 0.04))))).clip(start, stop))
    high = high_at(down)
    far = np.maximum(sweep.far(high), 1e-6)
    wild = _ease((sweep.moved(high) - 0.05) / 0.45)                          # perto da junta quase nada anda: ali o rasgo é raso
    a, b = left(high), right(high)
    peel_top, peel_low = rng.uniform(0.05, 0.17), rng.uniform(0.01, 0.06)
    top_side = rng.random() < 0.5
    shrink_top = 1 - (0.0 if joint else 1.0) * (1 - ((down - start) / peel_top).clip(0, 1) ** 0.7)
    shrink_low = ((stop - down) / peel_low).clip(0, 1) ** 0.6 * 0.75 + 0.25
    lean = rng.uniform(-0.07, 0.07) * (down - (start + stop) / 2) / far * wild
    wave = [np.interp(down, np.linspace(start, stop, 5), rng.uniform(-0.05, 0.05, 5)) / far * wild for _ in range(2)]
    a, b = a + lean + wave[0], b + lean + wave[1]
    if top_side:
        b = a + (b - a) * shrink_top
    else:
        a = b - (b - a) * shrink_top
    if long_left > long_right:
        b = a + (b - a) * shrink_low
    else:
        a = b - (b - a) * shrink_low
    a -= np.interp(down, *sides[0]) * wild / far
    b += np.interp(down, *sides[1]) * wild / far
    wide = (b - a).clip(0)
    for slit, from_right in slits:
        bite = _notch(down, slit) * slit[2] * wide * wild
        if from_right:
            b = b - bite
        else:
            a = a + bite
    return _split(sweep, high, a, b, "tufo")


def _split(sweep: Sweep, high, a, b, kind: str) -> list[Shard]:
    """Uma fenda que atravessa separa o tufo em duas lascas."""
    solid = b - a > 1e-4
    out = []
    for rows in np.split(np.arange(len(high)), np.flatnonzero(np.diff(solid)) + 1):
        if solid[rows[0]] and len(rows) >= 3 and high[rows[-1]] - high[rows[0]] > 0.01:
            cols = int(np.clip(((b - a) * sweep.far(high))[rows].max() / STEP, 4, 60)) + 1
            out.append(Shard(sweep, np.repeat(high[rows, None], cols, 1), a[rows, None] + (b - a)[rows, None] * np.linspace(0, 1, cols), kind))
    return out


def ribbons(rng, style: Style, sweep: Sweep, start: float, stop: float) -> list[Shard]:
    """Faixas curvas empilhadas, com dentes grandes nas duas pontas: é o rasgo de um caminho curto, em que tufos não caberiam."""
    out: list[Shard] = []
    seen, high_at = _rows(sweep, 0.5)
    s, stop = float(seen(start)), float(seen(stop))
    big = replace(style, short=1.7 * style.short, pitch=1.2 * style.pitch)
    while stop - s > 0.03:
        tall = rng.uniform(0.06, 0.19)
        if stop - s - tall < 0.10:                                           # o que sobraria não teria altura para um dente
            tall = stop - s
        ends = [(rng.uniform(0.0, 0.28), 1 - rng.uniform(0.0, 0.28))]
        if float(sweep.far(high_at(s + tall / 2))) > 1.0 and rng.random() < 0.5:      # num caminho mais comprido, algumas se partem no meio
            at, half = rng.uniform(0.35, 0.65), rng.uniform(0.05, 0.10)
            ends = [(ends[0][0], at - half), (at + half, ends[0][1])]
        for first, last in ends:
            sides = [_spikes(rng, big, s, s + tall, 0.35, 1.0) for _ in range(2)]
            down = np.unique(np.concatenate((*(h for h, _o in sides), np.linspace(s, s + tall, 5))))
            high = high_at(down)
            far = np.maximum(sweep.far(high), 1e-6)
            wild = 0.35 + 0.65 * _ease((sweep.moved(high) - 0.05) / 0.45)
            a, b = (np.interp(down, *side) * wild / far for side in sides)
            out += _split(sweep, high, first - a, last + b, "tufo")
        s += tall + rng.uniform(0.012, 0.045)
    return out


def tufts(rng, style: Style, sweep: Sweep, start: float, stop: float) -> list[Shard]:
    """Os tufos de uma faixa de altura, ou as faixas curvas, se o caminho dela só dá para um."""
    tall = stop - start
    if tall < 0.02:
        return []
    ref = start + 0.65 * tall
    far, moved = float(sweep.far(ref)), float(sweep.moved(ref))
    count = int(np.clip(round(far / style.tuft + rng.uniform(-0.25, 0.25)), 1, 5))
    if count == 1 or moved < LONG * (far - moved):
        return ribbons(rng, style, sweep, start, stop)
    share, holes = rng.uniform(0.65, 1.35, count), rng.uniform(0.7, 1.4, count - 1)
    share *= (1 - style.gap * (count > 1)) / share.sum()
    holes *= style.gap / holes.sum() if count > 1 else 1
    edges = np.concatenate(([0.0], np.cumsum(np.column_stack((share, np.append(holes, 0.0))).ravel())))[:-1]
    first, last = edges[::2], edges[1::2]
    turn = float(np.clip(1 - sweep.moved(start) / max(float(sweep.moved(stop)), 1e-6), 0, 1))              # 1: gira na junta; 0: anda inteira por igual
    aside = np.abs((first + last) / 2 - 0.5)
    middle = int(np.argmin(aside))
    behind = rng.random() < 0.5

    def calm(high):
        """0 na junta, 1 onde a linha anda mais que a largura dela."""
        moved = sweep.moved(high)
        return _ease((moved / np.maximum(sweep.far(high) - moved, 0.05) - 0.4) / 0.9)

    out: list[Shard] = []
    for k in range(count):
        low = stop - rng.uniform(0.0, 0.06) * tall
        # Em leque, os dos lados começam longe da junta: é o vazio em volta dela que deixa ler o arco.
        top = start + tall * (rng.uniform(0.0, 0.15) if k == middle else rng.uniform(0.05, 0.25) + turn * rng.uniform(0.15, 0.32))
        joint = k == middle and float(calm(np.array(top))) < 0.35
        if joint:
            top = start

        def bound(high, right, k=k):
            """A borda no lugar dela onde a parte corre; encostada na vizinha perto da junta."""
            if right:
                shut = 1.0 if k == count - 1 else (last[k] + first[k + 1]) / 2 + 0.004
            else:
                shut = 0.0 if k == 0 else (last[k - 1] + first[k]) / 2 - 0.004
            return shut + ((last[k] if right else first[k]) - shut) * calm(high)

        sides = [0.42, 0.10] if behind or count != 2 else [0.10, 0.42]       # as longas ficam para trás; em dois tufos, podem se encarar
        if count == 2 and k == 1:
            sides = [0.42, 0.10]
        if k == 0:
            sides[0] = 0.0                                                   # por fora do rasgo, só pontas curtas
        if k == count - 1:
            sides[1] = 0.0
        out += _tuft(rng, style, sweep, lambda high: bound(high, False), lambda high: bound(high, True), top, low, *sides, joint)
    return out


# ---------------------------------------------------------------------------------------------------- fio de fora

TURN = 1.6                          # quanto o fio pode virar, em radianos: um quarto de volta. Os três do vídeo viram de 0,5 a 1,15


def _rim(run: Run) -> float:
    """A altura da última linha inteira: numa caixa um pouco torta, as linhas da quina não contam o caminho da ponta."""
    outer = run.high > 0.8 * run.height
    full = np.flatnonzero(outer & (run.width >= 0.6 * np.median(run.width[outer])))
    return float(run.high[full[-1]]) if len(full) else run.height


def crescent(rng, style: Style, sweep: Sweep) -> list[Shard]:
    """O fio que a ponta deixa: o arco inteiro, afinando nos dois lados, que abrem para fora. Às vezes ele se parte em dois."""
    if style.crescent <= 0:
        return []
    rim, x = _rim(sweep.run), np.linspace(0, 1, 61)
    first, last = _open_arc(sweep, rim)
    first, last = first + rng.uniform(-0.03, 0.05), last - rng.uniform(-0.03, 0.05)
    q = first + (last - first) * x
    opens = style.flare * min(last - first, 1.0) * np.where(x < 0.5, rng.uniform(0, 2), rng.uniform(0, 2))
    top = sweep.run.height - rim + opens * np.abs(2 * x - 1) ** 3
    tip = float(np.median(np.interp(np.linspace(0.7, 0.95, 9) * sweep.run.height, sweep.run.high, sweep.run.width)))
    thick = style.crescent * rng.uniform(0.8, 1.2) * np.clip(tip / 0.3, 0.45, 1)          # ponta fina deixa fio fino
    peak = rng.uniform(0.35, 0.65)
    if rng.random() < 0.55:                                                  # dois fios: um acaba por dentro, onde o outro já corre por fora
        cut, cross = rng.uniform(0.55, 0.72), rng.uniform(0.05, 0.08)
        one, two = (x / (cut + cross)), (x - cut + cross) / (1 - cut + cross)
        bands = [(one, 0.02 * _ease((x - cut + 2 * cross) / (3 * cross)), thick, 0.6), (two, 0 * x, 0.6 * thick, 0.35)]
        if rng.random() < 0.5:
            q, top = q[::-1], top[::-1]
    else:
        bands = [(x, 0 * x, thick, peak)]
    out = []
    for along, sink, wide, crest in bands:
        inside = (along >= 0) & (along <= 1)
        body = np.sin(np.pi * along[inside] ** (np.log(0.5) / np.log(crest))) .clip(0, 1) ** 0.85
        out.append(_blade(sweep, rim, q[inside], (top - sink)[inside], wide * body))
    return out


def _open_arc(sweep: Sweep, high: float) -> tuple[float, float]:
    """O trecho do caminho que vira no máximo `TURN`, em volta do meio: num golpe de meia volta, o fio fica só no miolo do arco."""
    q = np.linspace(0, 1, 81)
    ahead = np.gradient(sweep.at(np.full(81, high), q)[:, :2], axis=0)
    turned = np.unwrap(np.arctan2(ahead[:, 1], ahead[:, 0]))
    inside = np.abs(turned - turned[40]) <= TURN / 2
    first = 40 - int(np.argmin(inside[40::-1])) + 1 if not inside[:41].all() else 0
    last = 40 + int(np.argmin(inside[40:])) - 1 if not inside[40:].all() else 80
    return float(q[first]), float(q[last])


def _blade(sweep: Sweep, high: float, q, top, thick) -> Shard:
    return Shard(sweep, np.full((2, len(q)), high), np.stack((q, q)), "fio", np.stack((top - thick, top)))


# ---------------------------------------------------------------------------------------------------- o quadro do borrão

def burst(rng, style: Style, cut: Silhouette) -> list[Shard]:
    """As lascas da parte inteira no quadro do borrão."""
    sweeps = [Sweep(run, style.span) for run in cut.runs]
    fastest = max((float(sweep.moved(sweep.run.height)) for sweep in sweeps), default=0.0)
    out: list[Shard] = []
    for run, sweep in zip(cut.runs, sweeps):
        top = run.height
        # Parte fina no sentido do movimento já é um fio; e em quem cresce ou gira na profundidade sem sair do lugar nenhuma ponta corre por fora
        wire = style.crescent > 0 and top > THICK and not (sweep.turns or run.rays) and float(sweep.moved(top)) > max(0.4, 0.7 * fastest)
        limit = top - (style.crescent * 1.1 + rng.uniform(0.035, 0.075)) * wire
        bands = [(max(low, run.root), min(high, limit)) for low, high in run.bands(BAND) if max(low, run.root) < limit]
        if len(bands) > 1 and bands[-1][1] - bands[-1][0] < BAND:            # o que o fio deixou da ponta daria só farelos: ela vai com a vizinha
            bands[-2:] = [(bands[-2][0], bands[-1][1])]
        for low, high in bands:
            out += tufts(rng, style, sweep, low, high)
        if wire:
            out += crescent(rng, style, Sweep(run, style.reach, wire=True))
    return out


# ---------------------------------------------------------------------------------------------------- a franja dos quadros vizinhos

ROOT = 0.05                         # quanto a franja entra por baixo do desenho, em tamanhos da parte
GROW = 2.2                          # em quem gira, a aba cresce da junta para a ponta com esta força: 0,2 da maior a meio membro, inteira na ponta
WAVE = 0.14                         # a altura da folha oscila a cada tanto de borda, em tamanhos da parte
KNOT = 0.05                         # folha com mais que esta parte do avesso deu um nó
TOOTH = 0.03, 0.12                  # altura dos dentes na beira da aba: um tanto fixo mais esta parte dela. Aba grande é folha cheia, não pente


@dataclass
class Fringe:
    """Dentes num pedaço do contorno. `at`: posição de cada linha na lista de pontos dele; `long`: quanto a borda sai ali."""

    line: Outline
    at: np.ndarray
    long: np.ndarray
    away: np.ndarray
    kind: str = "franja"

    def _on(self, values) -> np.ndarray:
        n = len(self.line)
        i = np.floor(self.at).astype(int)
        f = (self.at - i)[:, None]
        return values[i % n] * (1 - f) + values[(i + 1) % n] * f

    def points(self) -> np.ndarray:
        """A grade na tela: por linha, a raiz por baixo do desenho, a borda e a ponta do dente. O dente que entra por trás da própria parte acaba
        ali: o da cabeça não sai por baixo do tronco."""
        size, edge, out = self.line.cut.size, self._on(self.line.at(0.0)), _unit(self._on(self.line.out))
        grid = np.repeat(edge[:, None], 3, 1)
        grid[:, 0, :2] -= out * ROOT * size
        grid[:, 1, :2] -= out * ROOT * 0.3 * size
        way, far = np.where(self.long[:, None] > 0, _unit(self._on(self.away)), out), np.linspace(0, 1, 25) * self.long[:, None]
        hidden = np.isfinite(self.line.cut.over(edge[:, None, :2] + way[:, None] * far[..., None] * size)) & (far > ROOT)
        long = np.where(hidden.any(1), far[np.arange(len(far)), hidden.argmax(1)], self.long)
        grid[:, 2, :2] += way * long[:, None] * size
        if grid.shape[2] == 3:                                               # por trás do que cobre a raiz e do que mais da parte estiver no caminho
            tooth = grid[:, 1:2, :2] + (grid[:, 2:, :2] - grid[:, 1:2, :2]) * np.linspace(0.2, 1, 5)[:, None]
            grid[..., 2] = np.maximum(np.maximum(edge[:, 2], self._on(self.line.under(ROOT))[:, 0]), self.line.cut.over(tooth).max(1))[:, None]
        return grid

    def source(self) -> tuple[np.ndarray, np.ndarray]:
        x, y = self._on(self.line.root).T
        return np.repeat(y[:, None], 3, 1), np.repeat(x[:, None], 3, 1)


def fringe(rng, style: Style, cut: Silhouette) -> list[Fringe]:
    """A aba rasgada na borda de trás de um quadro vizinho do borrão. Precisa do caminho de um tique antes a um tique depois dele.

    Ela mede `style.fringe` do que a ponta anda no lado mais lento do quadro: grande em quem segue correndo depois do borrão, nenhuma em
    quem parou ou está virando para o outro lado. Vale para as quatro fotos da perna no vídeo.
    """
    lines = [Outline(cut, ring) for ring in outlines(cut.ids >= 0) if len(ring) > 0.15 * RES]
    speeds = [_still_going(line) for line in lines]
    fastest = max((float(speed.max()) for speed in speeds), default=0.0)
    most = min(style.fringe * fastest, style.fringe_max)
    out: list[Fringe] = []
    if fastest <= style.fringe_least:
        return out
    behind = [(line.back(most) * line.out).sum(1) for line in lines]         # 1 onde a borda olha bem para onde ela estava; perto de 0 na face da ponta
    edge = max(float(speed[facing > 0.5].max(initial=0.0)) for speed, facing in zip(speeds, behind))      # numa caixa que gira em pé, só a da frente corre
    most *= float(_ease((edge - style.fringe_least) / 0.08))
    if most <= 0.015:
        return out
    for line, speed, facing, share in zip(lines, speeds, behind, _shares(lines, behind)):
        n = len(line)
        tall = most * share * _ease(speed / (0.3 * fastest)) * _ease((facing - 0.15) / 0.5)
        asked = float(tall.max())
        tall, away = _uncrossed(line, tall)
        least = 0.5 * most * float(tall.max()) / max(asked, 1e-9)            # folha que parou antes de um nó é mais baixa toda ela: não é caco
        live = tall > 0.01
        if not live.any():
            continue
        first = 0 if live.all() else int(np.flatnonzero(live & ~np.roll(live, 1))[0])
        order = (np.arange(n) + first) % n
        parts = [part for part in np.split(np.arange(n), np.flatnonzero(np.diff(live[order])) + 1)
                 if live[order[part[0]]] and len(part) * line.step > 2.5 * style.fringe_pitch]
        whole = max((float(tall[order[part]].sum()) for part in parts), default=0.0)
        for part in parts:                                                   # sem cacos nos cantos; e ou são duas abas parecidas, ou é uma só
            if tall[order[part]].max() > least and tall[order[part]].sum() > 0.6 * whole:
                made = _comb(rng, style, line, tall, away, first + part[0], first + part[-1])
                out += [made] if made is not None else []
    return out


def _uncrossed(line: Outline, tall) -> tuple[np.ndarray, np.ndarray]:
    """(altura, direção) da folha por ponto do contorno: cada um volta pelo caminho que fez. Em quem gira depressa e também anda, esses caminhos podem
    se cruzar e dar um nó; ali, e só ali, a folha para antes do cruzamento."""
    here, size, near = line.at(0.0)[:, :2], line.cut.size, 4
    gap, away = (np.roll(here, -near, 0) - np.roll(here, near, 0)) / size, line.back(tall)
    tip = here / size + away * tall[:, None]
    p, q = np.roll(tip, -1, 0) - here / size, tip - np.roll(here, -1, 0) / size
    area = p[:, 0] * q[:, 1] - p[:, 1] * q[:, 0]
    if (-area * np.sign(area.sum())).clip(0).sum() > KNOT * np.abs(area).sum():
        for _ in range(3):
            a, b = np.roll(away, near, 0), np.roll(away, -near, 0)
            turn = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]
            meet = (gap[:, 0] * b[:, 1] - gap[:, 1] * b[:, 0]) / np.where(np.abs(turn) < 1e-9, 1e-9, turn)
            meet = np.where(meet > 0, meet, np.inf)
            tall = np.minimum(tall, 0.8 * np.min([np.roll(meet, k) for k in range(-3, 4)], axis=0))
            away = line.back(tall)
    return tall, away


def pace(cut: Silhouette) -> float:
    """Quanto a parte ainda anda na tela neste quadro, no lado mais lento dele: serve para comparar partes entre si."""
    return max((float(_still_going(Outline(cut, ring)).max()) for ring in outlines(cut.ids >= 0) if len(ring) > 0.15 * RES), default=0.0) * cut.size


def _shares(lines: list[Outline], behind: list[np.ndarray]) -> list[np.ndarray]:
    """Por ponto do contorno, que parte da aba inteira cabe ali: de 0 na junta a 1 na ponta de quem gira, 1 em toda a borda de quem anda inteiro.

    A escala sai só da borda de trás: numa perna que gira, a quina da frente corre mais que ela inteira.
    """
    ticks = [[np.linalg.norm((line.at(t) - line.at(0.0))[:, :2], axis=1) for line in lines] for t in (-1.0, 1.0)]
    fast = max(ticks, key=lambda side: max(float(far.max()) for far in side))
    edge = np.concatenate([far[facing > 0.5] for far, facing in zip(fast, behind)])
    if not len(edge):
        return [np.zeros(len(far)) for far in fast]
    low, high = float(edge.min()), float(edge.max())
    turns = float(_ease((1 - low / max(high, 1e-9)) / 0.5))
    return [1 - turns * (1 - ((far - low) / max(high - low, 1e-9)).clip(0, 1) ** GROW) for far in fast]


def _still_going(line: Outline) -> np.ndarray:
    """Quanto cada ponto anda no mais lento dos dois tiques em volta do quadro, em tamanhos da parte. Zero em quem inverte o rumo."""
    before, just_before, here, just_after, after = (line.at(t)[:, :2] for t in (-1.0, -0.35, 0.0, 0.35, 1.0))
    slower = np.minimum(np.linalg.norm(here - before, axis=1), np.linalg.norm(after - here, axis=1))
    return slower / line.cut.size * _ease((_unit(here - just_before) * _unit(just_after - here)).sum(1) / 0.5)


def _comb(rng, style: Style, line: Outline, tall, away, start: int, stop: int) -> Fringe | None:
    """Uma aba de `start` a `stop`, pontos do contorno: folha cheia até `tall`, com a beira picotada."""
    n, rise = len(line), np.linspace(0, 1, 6)[1:]
    knots = np.arange(start, stop + WAVE / line.step, WAVE / line.step)
    wave = rng.uniform(0.6, 1.2, len(knots))
    sheet = lambda at: float(tall[int(at) % n] * np.interp(at, knots, wave))
    at, long, s, last = [float(start)], [-0.01], float(start), -0.01
    while stop - s > 0.3 * style.fringe_pitch / line.step:
        base = min(style.fringe_pitch * rng.uniform(0.45, 1.95) / line.step, stop - s)
        middle, end = sheet(s + base / 2), sheet(s + base)
        size = middle + _tooth(middle) * (0.05 + 1.45 * rng.random() ** 1.6)                    # muitos dentes baixos, uns poucos bem longos
        dent = max(end - _tooth(end) * rng.uniform(0.15, 1.0), -0.01) if stop - s - base > 0.3 * style.fringe_pitch / line.step else -0.01
        lean, bend = rng.uniform(0.6, 0.9), rng.uniform(1.3, 1.9)
        if tall[int(s + base) % n] >= tall[int(s) % n]:
            x, y = list(lean * rise) + [(1 + lean) / 2, 1.0], list(last + (size - last) * rise ** bend) + [dent + (size - dent) * 0.4, dent]
        else:                                                                # a ponta do dente olha para onde a aba é maior
            x, y = [(1 - lean) / 2, 1 - lean] + list(1 - lean + lean * rise), [last + (size - last) * 0.4, size] + list(dent + (size - dent) * (1 - rise) ** bend)
        at += [s + base * v for v in x]
        long += y
        s, last = s + base, dent
    long = np.array(long)
    return Fringe(line, np.array(at), long, away) if long.max() > 0.015 else None


def _tooth(tall: float) -> float:
    return min(TOOTH[0] + TOOTH[1] * tall, tall)


# ---------------------------------------------------------------------------------------------------- várias partes no mesmo quadro

CROWD = 0.25                        # lasca com mais que isto por cima do que já foi desenhado não entra
REST = 0.3                          # a parte que fica com menos que isto dos tufos some por inteiro: as sobras seriam cacos soltos
MARGIN = 0.04                       # vão que uma parte guarda em volta das lascas da outra, no tamanho do rasgo inteiro


def grid_tris(rows: int, cols: int) -> np.ndarray:
    n = np.arange(rows * cols).reshape(rows, cols)
    a, b, c, d = (n[s].ravel() for s in (np.s_[:-1, :-1], np.s_[:-1, 1:], np.s_[1:, 1:], np.s_[1:, :-1]))
    return np.concatenate((np.stack((a, b, c), -1), np.stack((a, c, d), -1)))


def settle(groups: list[list[Shard]]) -> list[list[Shard]]:
    """Abre espaço entre as partes que borram no mesmo quadro. `groups`: as lascas de cada uma, da mais perto da câmera para a mais longe.

    Dois membros que se cruzam encheriam o mesmo leque duas vezes; sem o vazio entre os tufos, o rasgo vira mancha. Quem está atrás
    perde as linhas que caem em cima de quem está na frente e, se sobra pouco, a lasca ou a parte inteira. De dois fios quase juntos, fica o
    da frente.
    """
    if sum(map(bool, groups)) < 2:
        return groups
    grids = [[shard.points()[..., :2] for shard in group] for group in groups]
    every = np.concatenate([g.reshape(-1, 2) for group in grids for g in group])
    low, size = every.min(0), max(float(np.ptp(every, axis=0).max()), 1e-9)
    place = lambda xy: (xy - low) / size * (RES - 1)
    cover = lambda xy: raster(place(xy.reshape(-1, 2)), np.zeros(xy.size // 2), grid_tris(*xy.shape[:2]), (RES, RES)) >= 0
    taken = {"tufo": np.zeros((RES, RES), dtype=bool), "fio": np.zeros((RES, RES), dtype=bool)}
    out = []
    for group, shapes in zip(groups, grids):
        masks, drawn = [cover(xy) for xy in shapes], []
        whole_area = sum(int(mask.sum()) for shard, mask in zip(group, masks) if shard.kind == "tufo")
        wire = sum((mask for shard, mask in zip(group, masks) if shard.kind == "fio"), np.zeros((RES, RES), dtype=bool))
        for shard, xy, mask in zip(group, shapes, masks):
            busy, whole = taken[shard.kind], wire if shard.kind == "fio" else mask       # as duas pernas do fio saem ou ficam juntas
            if (whole & busy).sum() > CROWD * whole.sum():
                col, row = (np.clip(place(xy)[..., k].astype(int), 0, RES - 1) for k in (0, 1))
                shard = _keep_rows(shard, busy[row, col].mean(1) <= CROWD) if shard.kind == "tufo" else None
                if shard is None:
                    continue
                mask = cover(shard.points()[..., :2])
            drawn.append((shard, mask))
        if sum(int(mask.sum()) for shard, mask in drawn if shard.kind == "tufo") < REST * whole_area:
            drawn = []
        for shard, mask in drawn:                                            # só depois da parte inteira: as lascas dela não brigam entre si
            taken[shard.kind] |= _grow(mask, round(MARGIN * RES))
        out.append([shard for shard, _mask in drawn])
    return out


def _keep_rows(shard: Shard, free) -> Shard | None:
    """O maior trecho livre da lasca, com a ponta cortada afinando. Trecho baixo demais não vale."""
    high = shard.high[:, 0]
    spans = [r for r in np.split(np.arange(len(free)), np.flatnonzero(np.diff(free)) + 1) if free[r[0]] and len(r) > 2]
    rows = max(spans, key=lambda r: high[r[-1]] - high[r[0]], default=None)
    if rows is None or high[rows[-1]] - high[rows[0]] < 0.14:
        return None
    line, q = high[rows], shard.q[rows]
    fit = np.ones(len(rows))
    if rows[0] > 0:
        fit = np.minimum(fit, 0.25 + 0.75 * _ease((line - line[0]) / 0.07))
    if rows[-1] < len(high) - 1:
        fit = np.minimum(fit, 0.25 + 0.75 * _ease((line[-1] - line) / 0.07))
    middle = q.mean(1, keepdims=True)
    return Shard(shard.sweep, shard.high[rows], middle + (q - middle) * fit[:, None], shard.kind)


def _grow(mask, reach: int) -> np.ndarray:
    out = mask.copy()
    for _ in range(reach):
        wide = out.copy()
        wide[1:] |= out[:-1]
        wide[:-1] |= out[1:]
        wide[:, 1:] |= out[:, :-1]
        wide[:, :-1] |= out[:, 1:]
        out = wide
    return out
