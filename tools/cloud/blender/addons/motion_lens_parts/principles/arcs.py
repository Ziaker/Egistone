"""Arcos: o caminho de cada ponta, do centro de um objeto ou de qualquer ponto dado. Quina, desenho fora do caminho, serrilha e membro em linha reta.

Lê de `clip.contract`: "contatos" [segundos], "chao" (altura), "mecanico", e "trilhos" [correntes]: a ponta desliza de propósito em linha reta (corrimão, mesa).
Velocidades em corpos por segundo. A conta é por desenho, e não por quadro do arquivo: um clipe de 60 fps animado em 3 tem 20 desenhos por segundo.
"""
from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass
from typing import Any

import numpy as np

from .clip import EPS, Clip, Drawings, View, alert, drawings, smooth, unit
from .poses import main_chain

LIMITS: dict[str, tuple[float, str, str]] = {
    "desenhos": (20.0, "desenhos/s", "abaixo disto uma curva fechada e uma quina dão os mesmos desenhos"),
    "desenhos_fora": (30.0, "desenhos/s", "abaixo disto um desenho fora do caminho só é medido, sem alerta"),
    "quina": (45.0, "graus", "virada mínima; em 9 mil caminhos lisos sorteados, de 24 a 120 fps, nenhum passou das regras juntas"),
    "excesso": (40.0, "graus", "quanto a virada passa das vizinhas: curva fechada vira em vários desenhos, quina num só"),
    "vizinha_lenta": (0.15, "fração", "virada das vizinhas sobre a da quina, até 45 desenhos/s"),
    "vizinha_rapida": (0.30, "fração", "a mesma conta acima de 45 desenhos/s"),
    "mantem": (0.80, "fração", "velocidade na virada sobre a do 0,1 s antes, e a do 0,1 s depois: frear para virar e arrancar em seguida é natural"),
    "lados": (0.50, "fração", "velocidade do lado lento sobre a do rápido; mais desigual que isto é parada ou arranque"),
    "rapido": (0.50, "corpos/s", "mais lento que isto a quina ocupa poucos pixels"),
    "quina_repartida": (60.0, "graus", "virada mínima quando a quina cai entre dois desenhos: menos que isto pode ser só uma curva rápida"),
    "inversao": (120.0, "graus", "dobra para trás: ida e volta, não arco quebrado"),
    "fora": (0.004, "corpos", "desvio de um desenho: perto de 3 px num corpo de 700 px"),
    "fora_vezes": (6.0, "vezes", "o desvio passa do habitual dos desenhos em volta"),
    "tranco": (0.02, "corpos", "vai e volta num desenho só, em movimento que já é rápido demais para comparar com os vizinhos"),
    "serrilha": (0.0015, "corpos", "desvio lateral mínimo: perto de 1 px num corpo de 700 px"),
    "serrilha_max": (0.015, "corpos", "maior que isto parece movimento de propósito"),
    "serrilha_vezes": (5, "extremos", "alternâncias seguidas, cada uma a até 0,1 s da anterior (5 Hz ou mais)"),
    "viaja": (0.20, "corpos/s", "avanço em 0,3 s; abaixo disto é tremor no lugar ou vaivém, e não caminho serrilhado"),
    "reta": (0.25, "fração", "flecha do trecho sobre a do arco que o giro do membro pede: 1 = arco, 0 = reta"),
    "giro_membro": (30.0, "graus", "com giro menor o arco e a reta quase não diferem"),
    "corda": (0.25, "corpos", "distância mínima do trecho"),
    "contato": (0.05, "s", "folga em volta de um contato declarado"),
    "tela_giro": (20.0, "graus", "a quina precisa aparecer também na câmera"),
    "tela_px": (1.0, "px", "menor deslocamento que a câmera mostra"),
}
_TRAILING = ("Tail", "Secondary_", "Chain_")


def limit(name: str) -> float:
    return LIMITS[name][0]


# ---------------------------------------------------------------- pontos seguidos

@dataclass
class Point:
    name: str                             # osso, ou o nome dado
    part: str                             # corrente, ou a peça solta
    above: str                            # parte que carrega esta; "" = nenhuma
    path: np.ndarray                      # (N, 3)
    start: np.ndarray | None = None       # a outra ponta do osso, para o que encosta no meio dele


def track_points(clip: Clip, extra: Mapping[str, Any] | None = None) -> list[Point]:
    """Raiz e pontas de cada corrente, cada peça solta e os pontos em `extra` {nome: (N, 3)}. Pontos que andam colados entram uma vez."""
    if clip.rigid:
        found = [Point(clip.names[0], clip.names[0], "", clip.heads[:, 0])]
    else:
        chained = {b: c for c, bones in clip.chains.items() for b in bones}
        part = dict(chained)
        parent = {b: clip.names[p] if p >= 0 else "" for b, p in zip(clip.names, clip.parents)}
        for b in clip.names:                                           # peça solta: leva o nome do primeiro osso fora de corrente
            top = b
            while parent[top] and parent[top] not in chained and parent[parent[top]]:
                top = parent[top]
            part.setdefault(b, top)
        above = {}
        for b in clip.names:
            up = parent[b]
            while up and part[up] == part[b]:
                up = parent[up]
            above.setdefault(part[b], part[up] if up else "")
        found = []
        for b in clip.names:
            if not parent[b] or part[parent[b]] != part[b]:
                found.append(Point(f"base de {b}", part[b], above[part[b]], clip.head(b)))
            found.append(Point(b, part[b], above[part[b]], clip.tail(b), clip.head(b)))
        kept: list[Point] = []
        for p in found:
            if not any(np.abs(p.path - q.path).max() <= 1e-3 * clip.size for q in kept):
                kept.append(p)
        found = kept
    for name, path in (extra or {}).items():
        path = np.asarray(path, float)
        if path.shape != (clip.count, 3) or not np.isfinite(path).all():
            raise ValueError(f"o ponto {name} precisa ser (quadros, 3), sem NaN")
        found.append(Point(name, name, "", path))
    return found


@dataclass
class Timeline:
    rows: np.ndarray                      # linha do clipe de cada desenho
    times: np.ndarray
    rate: float                           # desenhos por segundo


def timeline(clip: Clip) -> Timeline:
    """Um instante por desenho. Na conversão 24 -> 60, que segura 2 e 3 quadros, os desenhos contam como igualmente espaçados."""
    rows = drawings(clip).rows
    if len(rows) < 3:
        return Timeline(rows, rows / clip.fps, clip.fps)
    gap = np.diff(rows).astype(float)
    typical = float(np.median(gap))
    usual = (gap >= .6 * typical) & (gap <= 1.6 * typical)
    gap[usual] = gap[usual].mean()
    return Timeline(rows, np.r_[0, np.cumsum(gap)] / clip.fps + rows[0] / clip.fps, clip.fps / float(gap[usual].mean()))


def angle(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    return np.degrees(np.arccos(np.clip((unit(a) * unit(b)).sum(-1), -1, 1)))


# ---------------------------------------------------------------- as quatro medidas; cada uma recebe um caminho qualquer, em 3D ou em pixels

def corners(path: np.ndarray, times: np.ndarray, size: float) -> list[dict[str, float]]:
    """Viradas concentradas num desenho (ou entre dois) sem perder velocidade. `linha` é o desenho que vira mais.
    `balanco`: a até 45 desenhos/s, há virada contrária a menos de 0,17 s; uma onda redonda daria os mesmos desenhos."""
    rate = 1 / float(np.median(np.diff(times))) if len(times) > 1 else 0.0
    if rate < limit("desenhos") - 1e-6:
        return []
    stride, found = max(1, int(round(rate / 60))), []
    r = max(2, int(round(.10 * rate / stride)))
    lonely = limit("vizinha_lenta" if rate < 45 else "vizinha_rapida")
    for phase in range(stride):
        x, t = path[phase::stride], times[phase::stride]
        n = len(x)
        if n < 7:
            continue
        d = np.diff(x, axis=0)
        v = np.linalg.norm(d, axis=1) / np.diff(t) / size
        bend = np.r_[0, angle(d[:-1], d[1:]), 0]
        peak = np.lib.stride_tricks.sliding_window_view(np.pad(v, r), r + 1).max(1)     # peak[i]: maior de i-r a i; peak[i + r]: maior de i a i+r
        for m in (1, 2):
            k = np.arange(2, n - m - 1)                                 # precisa da virada vizinha dos dois lados
            a, b = k - 1, k + m - 1
            before, after = peak[a], peak[b + r]
            top = np.maximum(before, after)
            turn, near = angle(d[a], d[b]), (bend[k - 1] + bend[k + m]) / 2
            ok = (v[a] >= limit("mantem") * before) & (v[b] >= limit("mantem") * after) & (turn >= limit("quina" if m == 1 else "quina_repartida"))
            ok &= np.minimum(v[a], v[b]) >= np.maximum(limit("lados") * top, limit("rapido"))
            ok &= (turn - m * near >= limit("excesso")) & (near <= lonely * turn / m) & (v[k] >= .2 * top)
            ok &= np.minimum(v[a - 1], v[b + 1]) >= .1 * top
            for i in np.flatnonzero(ok):
                moving, i0, i1 = v >= .1 * top[i], a[i], b[i]
                while i0 > 0 and moving[i0 - 1]:
                    i0 -= 1
                while i1 < n - 2 and moving[i1 + 1]:
                    i1 += 1
                if i1 - i0 + 1 >= 6:
                    reach, push = int(round(.17 * rate / stride)), unit(d[b[i]]) - unit(d[a[i]])
                    near_by = [j for j in range(max(1, k[i] - reach), min(n - 2, k[i] + reach + 1)) if abs(j - k[i]) > 1]
                    sway = rate < 45 and any(angle(d[j - 1], d[j + 1]) >= .6 * turn[i] and (unit(d[j + 1]) - unit(d[j - 1])) @ push < 0 for j in near_by)
                    part = bend[k[i] + 1] / max(bend[k[i]] + bend[k[i] + 1], EPS) if m == 2 else 0.0        # entre os dois, conforme quanto cada um vira
                    at = k[i] * stride + phase + round(stride * float(part))
                    found.append({"linha": float(at), "graus": float(turn[i]), "excesso": float(turn[i] - m * near[i]),
                                  "velocidade": float(min(v[a[i]], v[b[i]])),
                                  "antes": int(a[i] * stride + phase), "depois": int((b[i] + 1) * stride + phase), "passo": stride, "balanco": sway})
    kept: list[dict[str, float]] = []
    second = lambda c: float(np.interp(c["linha"], np.arange(len(times)), times))                                # noqa: E731
    for c in sorted(found, key=lambda c: -c["excesso"]):
        if all(abs(second(c) - second(o)) > .08 for o in kept):
            kept.append(c)
    return sorted(kept, key=lambda c: c["linha"])


def off_path(path: np.ndarray, size: float) -> list[dict[str, Any]]:
    """Desenhos fora da cúbica que passa pelos dois vizinhos de cada lado. Um só ponto deslocado deixa o rastro 1 : -1,5 : 1; uma quina, não."""
    n, out = len(path), []
    if n < 9:
        return out
    e = np.zeros_like(path, float)
    e[2:-2] = path[2:-2] - (4 * (path[1:-3] + path[3:-1]) - (path[:-4] + path[4:])) / 6
    m = np.linalg.norm(e, axis=1) / size
    for k in np.flatnonzero(m >= limit("fora")):
        if not 3 <= k < n - 3:
            continue
        if not all(1.25 <= m[k] / max(m[j], EPS) <= 1.8 and e[k] @ e[j] < 0 for j in (k - 1, k + 1)):
            continue
        ring = np.r_[m[max(2, k - 8):k - 2], m[k + 3:min(n - 2, k + 9)]]
        if len(ring) < 4 or m[k] < limit("fora_vezes") * np.median(ring):
            continue
        chord, a, b = path[k + 2] - path[k - 2], path[k - 1] - path[k - 2], path[k + 2] - path[k + 1]
        along = unit(chord) * (np.linalg.norm(chord) > 1e-4 * size)
        if np.linalg.norm(e[k] - (e[k] @ along) * along) < .7 * m[k] * size:       # adiantado ou atrasado no próprio caminho: é espaçamento
            continue
        if min(np.linalg.norm(a), np.linalg.norm(b)) > 1e-4 * size and angle(a, b) > 75:
            continue
        if np.linalg.norm(path[k + 1] - path[k - 1] - a - b) > .7 * m[k] * size:   # sem este desenho o caminho continuaria quebrado
            continue
        out.append({"linha": int(k), "desvio": float(m[k]), "erro": e[k]})
    taken = {c["linha"] for c in out}
    middle = (path[:-2] + path[2:]) / 2
    for k in np.flatnonzero(np.linalg.norm(path[1:-1] - middle, axis=1) >= limit("tranco") * size) + 1:
        if 3 <= k < n - 3 and not taken & {k - 1, k, k + 1} and _jolt(path, int(k)):
            out.append({"linha": int(k), "desvio": float(np.linalg.norm(path[k] - middle[k - 1]) / size), "erro": path[k] - middle[k - 1]})
    return sorted(out, key=lambda c: c["linha"])


def _jolt(path: np.ndarray, k: int) -> bool:
    """Vai e volta ao mesmo lugar em um desenho. No extremo de um gesto os passos vizinhos já vão e voltam na mesma direção; no tremor, os desenhos alternam."""
    off = path[k] - (path[k - 1] + path[k + 1]) / 2
    far = float(np.linalg.norm(off))
    u = off / far
    if np.linalg.norm(path[k + 1] - path[k - 1]) > .7 * far or (path[k - 1] - path[k - 2]) @ u > .25 * far or (path[k + 1] - path[k + 2]) @ u > .25 * far:
        return False
    step = np.diff(path[k - 3:k + 4], axis=0) @ u / far                # 2 e 3 são a ida e a volta; o tremor continua a alternar de um dos lados
    return not ((step[4] > .5 and step[5] < -.5) or (step[1] < -.5 and step[0] > .5))


def sideways(path: np.ndarray, rate: float, size: float) -> tuple[np.ndarray, np.ndarray]:
    """O que sobra de rápido ao lado do caminho liso, e o caminho liso em corpos."""
    calm = smooth(path, .06 * rate)
    v = np.gradient(calm, axis=0) * rate / size if len(path) > 1 else np.zeros_like(calm)
    rest, along = path - calm, unit(v)
    return rest - (rest * along).sum(1)[:, None] * along, calm / size


def wobble(rest: np.ndarray, calm: np.ndarray, rate: float, size: float) -> dict[str, Any] | None:
    """A maior sequência de vaivéns pequenos e rápidos em `rest` (de `sideways`)."""
    if rate < limit("desenhos") - 1e-6 or np.linalg.norm(rest, axis=1).max(initial=0) < limit("serrilha") * size:
        return None
    n, width, best = len(rest), max(4, int(round(.8 * rate))), None
    for a in range(0, max(1, n - width + width // 4), max(1, width // 4)):
        part = rest[a:a + width]
        if len(part) < 5 or np.linalg.norm(part, axis=1).max() < limit("serrilha") * size:
            continue
        s = part @ np.linalg.svd(part - part.mean(0), full_matrices=False)[2][0] / size
        tops = [i for i in range(1, len(s) - 1) if (s[i] - s[i - 1]) * (s[i + 1] - s[i]) < 0 and abs(s[i]) >= limit("serrilha")]
        run: list[int] = []
        for i in tops:
            if run and s[i] * s[run[-1]] > 0:
                if abs(s[i]) > abs(s[run[-1]]):                         # o topo mais alto também precisa estar a até 0,1 s do anterior
                    run = [*run[:-1], i] if len(run) < 2 or (i - run[-2]) / rate <= .1 + 1e-9 else [i]
            elif run and (i - run[-1]) / rate <= .1 + 1e-9:
                run.append(i)
            else:
                run = [i]
            size_of = np.abs(s[run])
            if len(run) >= limit("serrilha_vezes") and size_of.max() <= min(3 * size_of.min(), limit("serrilha_max")) and (
                    best is None or len(run) > best["vezes"]):
                i0, i1 = a + run[0], a + run[-1]
                hop = min(i1 - i0, max(1, int(round(.3 * rate))))
                ahead = float(np.linalg.norm(calm[i0 + hop:i1 + 1] - calm[i0:i1 + 1 - hop], axis=1).mean() * rate / hop)
                best = {"de": i0, "ate": i1, "vezes": len(run), "desvio": float(size_of.mean()), "hz": (len(run) - 1) / 2 / ((i1 - i0) / rate),
                        "viaja": ahead, "morre": bool(size_of[-2:].mean() <= .6 * size_of[:2].mean())}
    return best


def sag(path: np.ndarray) -> tuple[float, float]:
    """Flecha do caminho (maior distância até a corda, sobre a corda) e quanto a corda vale do comprimento."""
    chord = path[-1] - path[0]
    size, length = float(np.linalg.norm(chord)), float(np.linalg.norm(np.diff(path, axis=0), axis=1).sum())
    if size < EPS:
        return 0.0, 0.0
    q = path - path[0]
    return float(np.linalg.norm(q - (q @ chord)[:, None] * chord / size ** 2, axis=1).max() / size), size / max(length, EPS)


def strokes(path: np.ndarray, rate: float, size: float, cuts: tuple[float, ...] = ()) -> list[tuple[int, int]]:
    """Trechos entre paradas: corta onde a velocidade cai a 20% dos picos dos dois lados, e nas linhas de `cuts`."""
    n = len(path)
    if n < 6:
        return []
    v = smooth(np.linalg.norm(np.gradient(path, axis=0), axis=1) * rate / size, .02 * rate)
    marks = {0, n - 1, *(int(round(c)) for c in cuts)}
    low = [i for i in range(1, n - 1) if v[i] <= v[i - 1] and v[i] <= v[i + 1]]
    for j, i in enumerate(low):
        left, right = v[low[j - 1] if j else 0:i + 1].max(), v[i:low[j + 1] + 1 if j + 1 < len(low) else n].max()
        if v[i] <= .2 * min(left, right):
            marks.add(i)
    edge = sorted(marks)
    out = []
    for a, b in zip(edge, edge[1:]):
        go = np.flatnonzero(v[a:b + 1] >= .02 * v[a:b + 1].max()) + a
        a, b = (int(go[0]), int(go[-1])) if len(go) else (a, b)
        if b - a >= 5 and np.linalg.norm(np.diff(path[a:b + 1], axis=0), axis=1).sum() >= .1 * size:
            out.append((a, b))
    return out


def limb_ratio(tip: np.ndarray, base: np.ndarray) -> tuple[float, float, float]:
    """Flecha em volta da base sobre a do arco que o giro pede (1 = arco, 0 = reta), o giro em graus e quanto o alcance encolhe no meio."""
    arm = tip - base
    turn, reach = float(angle(arm[0], arm[-1])), np.linalg.norm(arm, axis=1)
    wanted = np.tan(np.radians(turn) / 4) / 2
    return sag(arm)[0] / max(float(wanted), EPS), turn, float(reach.min() / max(min(reach[0], reach[-1]), EPS))


# ---------------------------------------------------------------- o que explica uma quebra

def seems_mechanical(clip: Clip) -> bool:
    """Dois ou mais movimentos, todos em velocidade constante e com parada seca entre eles."""
    x = clip.points()
    if len(x) < 6:
        return False
    v = np.linalg.norm(np.diff(x, axis=0), axis=2)
    v = v[:, int(v.max(0).argmax())]
    edge = np.flatnonzero(np.diff(np.r_[False, v > .02 * v.max(), False].astype(int)))
    runs = list(zip(edge[::2], edge[1::2]))
    rests = [b - a for (_, a), (b, _) in zip(runs, runs[1:])]
    even = [np.ptp(v[a + 1:b - 1]) <= .1 * v[a:b].max() for a, b in runs if b - a >= 5]
    return bool(len(even) >= 2 and len(even) == len(runs) and all(even) and min(rests) / clip.fps >= .08)


def camera_cuts(view: View, center: np.ndarray, count: int) -> np.ndarray:
    """(N-1,) a câmera salta entre este quadro e o seguinte."""
    if np.ndim(view.matrix) == 2 or count < 3:
        return np.zeros(max(count - 1, 0), bool)
    seen = np.stack([view.project(center, i)[0] for i in range(count)])
    jump = np.linalg.norm(np.diff(seen, axis=0), axis=1)
    pad = np.pad(jump, 1)
    return (jump > .05 * view.height) & (jump > 8 * np.maximum(pad[:-2], pad[2:]))


def held_body(clip: Clip) -> Drawings:
    """Os desenhos do corpo sem a raiz. Corpo em 2s com a raiz andando em todos os quadros: a soma treme em qualquer ponto."""
    x, top = clip.points(), []
    if clip.rigid:
        return drawings(clip)
    for b in range(len(clip.names)):
        while clip.parents[b] >= 0:
            b = clip.parents[b]
        top.append(b)
    both = [*top, *top]
    x, far = x - clip.heads[:, both], np.abs(x).max()
    if clip.turns is not None:
        x = np.einsum("nbji,nbj->nbi", clip.turns[:, both], x)
    x = x + far                                                        # a folga de arredondamento é a das posições no mundo
    half = len(top)
    return drawings(Clip(clip.fps, clip.names, clip.parents, x[:, :half], x[:, half:], size=clip.size))


class _Scene:
    """O clipe por desenho, com o que serve a todos os pontos."""

    def __init__(self, clip: Clip, extra: Mapping[str, Any] | None) -> None:
        self.clip, self.line, self.points = clip, timeline(clip), track_points(clip, extra)
        rows = self.line.rows
        self.paths = [p.path[rows] for p in self.points]
        self.hits = [float(s) for s in np.atleast_1d(clip.contract.get("contatos") or [])]
        self.held = held_body(clip)
        ground = clip.contract.get("chao")
        self.floor = float(min(p.path[:, 2].min() for p in self.points)) if ground is None else float(ground) + (.5 * clip.size if clip.rigid else 0.0)
        self.drawn = drawings(clip)
        still = self.drawn.repeated
        edge = np.flatnonzero(np.diff(np.r_[0, still.astype(int), 0]))
        self.stops = [b / clip.fps for a, b in zip(edge[::2], edge[1::2]) if a > 0 and b < clip.count - 1 and b - a >= 2 and not self.drawn.stepped]
        self.view, self.screen, self.scale = clip.view, None, 0.0
        if self.view is not None:
            center = clip.heads.mean((0, 1))
            self.cut = camera_cuts(self.view, center, clip.count)
            with np.errstate(all="ignore"):
                m = np.stack([self.view.at(int(r)) for r in rows])
                q = [np.einsum("nij,nj->ni", m[:, :, :3], x) + m[:, :, 3] for x in self.paths]
                frame = np.array([self.view.width, self.view.height], float)
                self.screen = [(p[:, :2] / p[:, 3:] * (1, -1) + 1) * frame / 2 for p in q]
                self.shown = [(p[:, 3] > 0) & (s >= 0).all(1) & (s <= frame).all(1) for p, s in zip(q, self.screen)]
                some = rows[::max(1, len(rows) // 20)]
                lens = [j for r in some if np.isfinite(j := self.view.jacobian(clip.heads[r].mean(0), r)).all()]
                self.scale = float(np.median([np.linalg.norm(j, 2) for j in lens])) * clip.size if lens else 0.0
            if not (self.scale > 0 and all(np.isfinite(s).all() for s in self.screen)):
                self.view = self.screen = None

    def row(self, i: float) -> float:
        return float(np.interp(i, np.arange(len(self.line.rows)), self.line.rows))

    def second(self, i: float) -> float:
        return self.row(i) / self.clip.fps

    def on_twos(self, a: int, b: int) -> bool:
        """Entre as linhas a e b do clipe, o corpo está em desenhos segurados e a raiz não?"""
        if self.drawn.stepped:
            return False
        still, alone = self.held.repeated[a:b], self.held.alone[a:b]
        changed = int((~still).sum())
        return self.held.stepped or bool(changed >= 2 and min(alone.sum(), still.sum()) >= .7 * changed)

    def struck(self, i: float, slack: float | None = None) -> bool:
        return any(abs(self.second(i) - s) <= (slack or limit("contato")) + .5 / self.line.rate for s in self.hits)

    def cause(self, which: int, a: int, i: float, b: int, ground: bool = True) -> str:
        """Por que o ponto pode mudar de direção de repente entre os desenhos a, i e b."""
        x, size = self.paths[which], self.clip.size
        if self.struck(i):
            return "contato"
        low = min(range(a, b + 1), key=lambda k: x[k, 2])
        falls, rises = x[a + 1, 2] - x[a, 2], x[b, 2] - x[b - 1, 2]
        if ground and falls < 0 and rises > falls and (x[low, 2] - self.floor <= .03 * size or (self.clip.rigid and rises > 0)):
            return "chão"
        r = max(2, int(round(.15 * self.line.rate)))
        lo, hi = max(0, a - r), min(len(x), b + r + 1)
        mine = self.points[which]
        for p, y in zip(self.points, self.paths):
            if p.part == mine.part or p.part == mine.above or p.above == mine.part:
                continue
            q, near = x[lo:hi], y[lo:hi]
            if p.start is not None:                                    # o ponto mais próximo do osso, e não só a ponta dele
                p0 = p.start[self.line.rows][lo:hi]
                v = near - p0
                near = p0 + np.clip(((q - p0) * v).sum(1) / np.maximum((v * v).sum(1), 1e-30), 0, 1)[:, None] * v
            gap = np.linalg.norm(q - near, axis=1) / size
            k = int(gap.argmin())
            if gap[k] <= .06 and a - 1 <= lo + k <= b + 1 and min(gap[0], gap[-1]) - gap[k] >= .03:
                return f"encosta em {p.part}"
        return ""

    def same_as(self, which: int, i: float, others: dict[int, list[float]]) -> str:
        """Parte que carrega esta e quebrou no mesmo desenho: o defeito é dela."""
        above = {p.part: p.above for p in self.points}
        part, seen = above[self.points[which].part], set()
        while part and part not in seen:
            seen.add(part)
            if any(self.points[j].part == part and any(abs(i - o) <= 1.01 for o in at) for j, at in others.items()):
                return part
            part = above.get(part, "")
        return ""


def _on_screen(scene: _Scene, which: int, a: int, b: int, step: int) -> tuple[float, float] | None:
    """Virada em graus e o menor dos dois passos em pixels, como a câmera vê. None: não há câmera que decida."""
    view = scene.view
    if view is None or not view.fixed or scene.cut[int(scene.line.rows[a]):int(scene.line.rows[b])].any():
        return None
    s = scene.screen[which]
    d0, d1 = s[a + step] - s[a], s[b] - s[b - step]
    return float(angle(d0, d1)), float(min(np.linalg.norm(d0), np.linalg.norm(d1)))


def _pixels(scene: _Scene, which: int, i: int, offset: np.ndarray) -> float | None:
    view, row = scene.view, int(scene.line.rows[i])
    if view is None or not view.fixed:
        return None
    with np.errstate(all="ignore"):
        pixels = float(np.linalg.norm(view.jacobian(scene.paths[which][i], row) @ offset))
    return pixels if np.isfinite(pixels) else None


def _quando(clip: Clip, rows: list[float]) -> str:
    text = [f"{clip.second(r):.2f}".replace(".", ",") + f" s (quadro {clip.frame(r)})" for r in rows[:6]]
    return (", ".join(text[:-1]) + " e " + text[-1] if len(text) > 1 else text[0]) + (f" e mais {len(rows) - 6}" if len(rows) > 6 else "")


def _do(osso: str) -> str:
    return ("da " if osso.startswith("base de ") else "de ") + osso


def _num(value: float, digits: int = 1) -> str:
    return f"{value:.{digits}f}".replace(".", ",")


# ---------------------------------------------------------------- análise

def analyze(clip: Clip, poses: Any = None, points: Mapping[str, Any] | None = None, **options) -> dict[str, Any]:
    """`points`: outros pontos a seguir, {nome: (N, 3) no mundo}, como a ponta de uma arma."""
    skipped: dict[str, str] = {}
    result = {"medidas": {}, "alertas": [], "nao_avaliado": skipped, "intencionais": []}
    if clip.count < 6:
        skipped["arcos"] = "clipe com menos de 6 quadros"
        return result
    scene = _Scene(clip, points)
    rate, size, line = scene.line.rate, clip.size, scene.line
    clear = rate >= limit("desenhos") - 1e-6 and len(line.rows) >= 7
    if not clear:
        why = f"{_num(rate)} desenhos por segundo: abaixo de {limit('desenhos'):.0f} uma curva fechada parece quina"
        why = why if len(line.rows) >= 7 else "menos de 7 desenhos"
        skipped.update(quina=why, quadro_fora_do_arco=why, serrilha=why)
    elif rate < limit("desenhos_fora") - 1e-6:
        skipped["quadro_fora_do_arco"] = f"{_num(rate)} desenhos por segundo: medido, sem alerta abaixo de {limit('desenhos_fora'):.0f}"
    mechanical = clip.contract.get("mecanico")
    mechanical = seems_mechanical(clip) if mechanical is None else bool(mechanical)

    quinas, fora = (_corners(scene), _off(scene)) if clear else ([], [])
    ondas = _wobbles(scene, fora) if clear else []
    trechos = _strokes(scene, quinas)
    if clear and clip.cycle:
        seam = _seam(clip, points, quinas)
        quinas += seam or []
        if seam is None:
            skipped["quina_na_emenda"] = "o último quadro do ciclo não repete o primeiro"
    if clear and scene.held.stepped and not scene.drawn.stepped:
        why = "o corpo está em desenhos segurados e a raiz anda em todos os quadros"
        skipped.update(quina=why, quadro_fora_do_arco=why, serrilha=why)
    if mechanical:
        for item in (*quinas, *fora, *ondas):
            item["motivo"] = "mecânico" if item["motivo"] in ("", "corpo inteiro") else item["motivo"]
    result["medidas"] = {"desenhos_por_segundo": round(rate, 2), "mecanico": mechanical, "pontos": [p.name for p in scene.points], "quina": quinas,
                         "quadro_fora_do_arco": fora, "serrilha": ondas, "flecha_do_trecho": trechos}
    if scene.view is not None and clear:
        result["medidas"]["quina_na_tela"] = [
            {"osso": p.name, "quadro": clip.frame(scene.row(c["linha"])), "graus": round(c["graus"], 1)}
            for p, s in zip(scene.points, scene.screen) for c in corners(s, line.times, scene.scale) if c["graus"] < limit("inversao")]
    result["alertas"] = _alerts(clip, quinas, fora if rate >= limit("desenhos_fora") - 1e-6 else [], ondas, [] if mechanical else trechos)
    return result


def _entry(scene: _Scene, which: int, i: float, reason: str, seen: bool | None, **more) -> dict[str, Any]:
    row = scene.row(i)
    p = scene.points[which]
    more["fora_da_imagem"] = seen is not None and not bool(scene.shown[which][int(i)])
    return {"osso": p.name, "parte": p.part, "linha": round(row, 2), "quadro": scene.clip.frame(row), "segundo": scene.clip.second(row), "motivo": reason,
            "na_tela": seen, **more}


def _corners(scene: _Scene) -> list[dict[str, Any]]:
    clip, found = scene.clip, {}
    for w, path in enumerate(scene.paths):
        found[w] = corners(path, scene.line.times, clip.size)
    at = {w: [c["linha"] for c in cs if c["graus"] < limit("inversao")] for w, cs in found.items()}
    rate = scene.line.rate
    moving = [w for w, x in enumerate(scene.paths) if np.linalg.norm(np.ptp(x, axis=0)) > .02 * clip.size]
    several = len({scene.points[w].part for w in moving}) >= 2         # um braço sozinho não é o corpo inteiro
    out = []
    for w, cs in found.items():
        for c in cs:
            i, a, b = c["linha"], int(c["antes"]), int(c["depois"])
            reason = "dobra para trás" if c["graus"] >= limit("inversao") else scene.cause(w, a, i, b)
            if not reason and scene.on_twos(int(scene.row(max(a - 2, 0))), int(scene.row(b + 2))):
                reason = "desenho segurado"
            if not reason and c["balanco"]:
                reason = "balanço com poucos desenhos"
            if not reason and several and len(moving) >= 3 and sum(any(abs(i - o) <= max(1.01, rate / 60) for o in at[v]) for v in moving) >= .6 * len(moving):
                reason = "corpo inteiro"
            seen = _on_screen(scene, w, a, b, int(c["passo"]))
            if not reason and seen and seen[0] >= limit("inversao"):
                reason = "dobra para trás na tela"
            if not reason:
                up = scene.same_as(w, i, at)
                reason = f"vem de {up}" if up else ""
            out.append(_entry(scene, w, i, reason, None if seen is None else seen[0] >= limit("tela_giro") and seen[1] >= limit("tela_px"),
                              graus=round(c["graus"], 1), excesso=round(c["excesso"], 1), velocidade=round(c["velocidade"], 2)))
    return out


def _seam(clip: Clip, points: Mapping[str, Any] | None, known: list[dict[str, Any]]) -> list[dict[str, Any]] | None:
    """Quinas na emenda do ciclo declarado: o mesmo clipe, começando do meio. None: o último quadro não repete o primeiro."""
    last, half, x = clip.count - 1, (clip.count - 1) // 2, clip.points()
    gap = x[last] - x[0]
    travel = 0 * gap[0] if clip.rigid else gap.mean(0)                 # o personagem pode andar durante o ciclo
    if np.linalg.norm(gap - travel, axis=1).max() > 1e-3 * clip.size:
        return None
    rows = np.r_[half:last, 0:half + 1]
    back = np.where(np.arange(last + 1) < last - half, 1, 0)[:, None] * travel
    turned = lambda y: y[rows] - (back if y.ndim == 2 else back[:, None])                                         # noqa: E731
    more = {k: turned(p) for k, v in (points or {}).items() if np.linalg.norm((p := np.asarray(v, float))[last] - p[0] - travel) <= 1e-3 * clip.size}
    view = clip.view
    if view is not None and np.ndim(view.matrix) == 3:
        view = View(np.asarray(view.matrix)[rows], view.width, view.height, view.fixed)
    contract = {**clip.contract, "contatos": [((s * clip.fps - half) % last) / clip.fps for s in np.atleast_1d(clip.contract.get("contatos") or [])]}
    scene = _Scene(Clip(clip.fps, clip.names, clip.parents, turned(clip.heads), turned(clip.tails), None if clip.turns is None else clip.turns[rows],
                        clip.chains, clip.roles, 0, view, size=clip.size, contract=contract), more)
    near, out = 2 * max(1, round(scene.line.rate / 60)) * clip.fps / scene.line.rate, []
    for q in _corners(scene):
        late = q["linha"] - (last - half)
        row = late if late >= 0 else last + late
        if abs(late) <= near and not any(k["osso"] == q["osso"] and abs(k["linha"] - row) <= .08 * clip.fps for k in known):
            out.append(q | {"linha": round(row, 2), "quadro": clip.frame(row), "segundo": clip.second(row), "emenda_do_ciclo": True})
    return out


def _off(scene: _Scene) -> list[dict[str, Any]]:
    clip, held = scene.clip, scene.drawn
    found = {w: off_path(x, clip.size) for w, x in enumerate(scene.paths)}
    at = {w: [float(c["linha"]) for c in cs] for w, cs in found.items()}
    out = []
    for w, cs in found.items():
        for c in cs:
            i = c["linha"]
            row = int(scene.line.rows[i])
            reason = scene.cause(w, i - 1, i, i + 1, ground=False)
            if not reason and scene.on_twos(max(row - 3, 0), row + 3):
                reason = "desenho segurado"
            if not reason and not held.stepped and held.around(max(row - 1, 0), min(row + 1, clip.count - 1), int(round(.25 * clip.fps))):
                reason = "desenho segurado"
            if not reason:
                up = scene.same_as(w, i, at)
                reason = f"vem de {up}" if up else ""
            px = _pixels(scene, w, i, c["erro"])
            out.append(_entry(scene, w, i, reason, None if px is None else px >= limit("tela_px"), desvio=round(c["desvio"], 4),
                              pixels=None if px is None else round(px, 1),
                              mover=[round(float(-v), 5) for v in c["erro"]]))
    return out


def _wobbles(scene: _Scene, fora: list[dict[str, Any]]) -> list[dict[str, Any]]:
    clip, rate = scene.clip, scene.line.rate
    rests = [sideways(x, rate, clip.size) for x in scene.paths]
    found = {w: hit for w, (r, v) in enumerate(rests) if (hit := wobble(r, v, rate, clip.size)) is not None}
    above = {p.part: p.above for p in scene.points}
    out = []
    for w, hit in found.items():
        a, b, mine = hit["de"], hit["ate"], rests[w][0]
        span, reason = slice(a, b + 1), ""
        alike = [np.linalg.norm(r[span] - mine[span]) <= .5 * np.linalg.norm(mine[span]) for r, _ in rests]
        start = scene.second(a)
        hop = min(b - a, max(1, int(round(.3 * rate))))
        if scene.view is not None and scene.view.fixed:                 # o que só avança em profundidade, na tela treme no lugar
            flat = smooth(scene.screen[w], .06 * rate) / scene.scale
            hit["viaja"] = min(hit["viaja"], float(np.linalg.norm(flat[a + hop:b + 1] - flat[a:b + 1 - hop], axis=1).mean() * rate / hop))
        if hit["viaja"] < limit("viaja"):
            reason = "tremor no lugar"
        elif scene.on_twos(int(scene.row(a)), int(scene.row(b))):
            reason = "desenho segurado"
        elif any(-.05 <= start - s <= .5 for s in (*scene.hits, *scene.stops)):
            reason = "logo depois de um contato"
        elif any(f["osso"] == scene.points[w].name and scene.row(a) <= f["linha"] <= scene.row(b) for f in fora):
            reason = "um desenho fora do caminho"
        elif hit["morre"]:
            reason = "balança e assenta"
        elif len(rests) >= 4 and np.mean(alike) >= .8:
            reason = "corpo inteiro"
        else:
            up, seen = above[scene.points[w].part], set()
            while up and up not in seen and not reason:
                seen.add(up)
                if any(scene.points[j].part == up and h["de"] <= b and h["ate"] >= a for j, h in found.items()):
                    reason = f"vem de {up}"
                up = above.get(up, "")
        k = a + int(np.linalg.norm(mine[span], axis=1).argmax())
        px = _pixels(scene, w, k, mine[k])
        out.append(_entry(scene, w, a, reason, None if px is None else px >= limit("tela_px"), ate=clip.frame(scene.row(b)), vezes=hit["vezes"],
                          hz=round(hit["hz"], 1),
                          desvio=round(hit["desvio"], 4), pixels=None if px is None else round(px, 1), viaja=round(hit["viaja"], 2)))
    return out


def _strokes(scene: _Scene, quinas: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Curvatura de cada trecho da ponta de cada corrente e do centro do objeto; no membro, comparada com o arco do giro dele."""
    clip, rate, rows = scene.clip, scene.line.rate, scene.line.rows
    main, rails = main_chain(clip), clip.contract.get("trilhos") or ()
    rails = {rails} if isinstance(rails, str) else set(rails)
    if clip.rigid:
        tips = [(clip.names[0], clip.names[0], clip.heads[rows, 0], None)]
    else:
        tips = [(name, bones[-1], clip.tail(bones[-1])[rows],
                 None if bones == main or len(bones) < 2 or name.startswith(_TRAILING) else clip.head(bones[0])[rows])
                for name, bones in clip.chains.items()]
    out = []
    for part, bone, tip, base in tips:
        cuts = [float(np.interp(q["linha"], rows, np.arange(len(rows)))) for q in quinas if q["osso"] == bone]
        cuts += [float(np.interp(s * clip.fps, rows, np.arange(len(rows)))) for s in scene.hits]
        for a, b in strokes(tip, rate, clip.size, tuple(cuts)):
            arrow, direct = sag(tip[a:b + 1])
            item = {"parte": part, "osso": bone, "linha": int(rows[a]), "ate_linha": int(rows[b]), "quadro": clip.frame(rows[a]), "ate": clip.frame(rows[b]),
                    "corda": round(float(np.linalg.norm(tip[b] - tip[a]) / clip.size), 4), "tipo": "trecho" if direct >= .5 else "volta",
                    "flecha": round(arrow, 4) if direct >= .5 else None, "razao_arco": None, "giro": None, "reta": False}
            if base is not None and direct >= .5:
                ratio, turn, shrink = limb_ratio(tip[a:b + 1], base[a:b + 1])
                wanted = np.tan(np.radians(turn) / 4) / 2
                on_floor = tip[a:b + 1, 2].max() - scene.floor <= .05 * clip.size
                if turn >= 20:
                    item |= {"razao_arco": round(ratio, 3), "giro": round(turn, 1)}
                # no soco o braço só abre; na reta entre duas poses ele precisa dobrar no meio
                item["reta"] = bool(turn >= limit("giro_membro") and ratio <= limit("reta") and arrow <= limit("reta") * wanted and shrink <= .98
                                    and item["corda"] >= limit("corda") and not on_floor and part not in rails)
            out.append(item)
    return out


def _alerts(clip: Clip, quinas: list, fora: list, ondas: list, trechos: list) -> list[dict[str, Any]]:
    out = []

    def weight(items: list[dict[str, Any]]) -> dict[str, Any]:
        """O que a câmera não enquadra é só aviso."""
        hidden = all(i["fora_da_imagem"] for i in items)
        return {"level": "aviso" if hidden else "alerta", "fora_da_imagem": hidden}

    def by_part(items: list[dict[str, Any]]) -> dict[str, list[dict[str, Any]]]:
        groups: dict[str, list[dict[str, Any]]] = {}
        for item in items:
            if not item["motivo"] and item["na_tela"] is not False:
                groups.setdefault(item["parte"], []).append(item)
        return {part: [i for i in items if not i["fora_da_imagem"]] or items for part, items in groups.items()}

    def moments(items: list[dict[str, Any]], key: str) -> list[dict[str, Any]]:
        """Um por instante: o ponto mais forte da parte."""
        kept: list[dict[str, Any]] = []
        for item in sorted(items, key=lambda i: -i[key]):
            if all(abs(item["linha"] - k["linha"]) > max(1.01, .08 * clip.fps) for k in kept):
                kept.append(item)
        return sorted(kept, key=lambda i: i["linha"])

    for part, items in by_part(quinas).items():
        kept = moments(items, "graus")
        top = max(kept, key=lambda i: i["graus"])
        same = len({k["osso"] for k in kept}) == 1                     # cada instante pode ser de uma ponta diferente da mesma parte
        most = f"{top['graus']:.0f} graus"
        path = f"o caminho {_do(top['osso'])} quebra {most}" if same else f"o caminho quebra até {most} (o maior, {_do(top['osso'])})"
        out.append(alert(clip, "quina_no_arco", top["linha"],
                         f"{part}: {path} de um desenho para o outro sem frear antes, em "
                         f"{_quando(clip, [k['linha'] for k in kept])}.",
                         "Arredonde o caminho entre as chaves vizinhas sem mudar o ritmo, ou freie antes de virar. Se ali houve uma batida, declare o contato.",
                         top["graus"], part=part, osso=top["osso"], quadros=[k["quadro"] for k in kept], **weight(kept)))
    whole = moments([q for q in quinas if q["motivo"] == "corpo inteiro" and q["na_tela"] is not False], "graus")
    if whole:
        top = max(whole, key=lambda i: i["graus"])
        out.append(alert(clip, "quina_no_arco", top["linha"],
                         f"O corpo inteiro muda de direção de uma vez, {top['graus']:.0f} graus, em {_quando(clip, [k['linha'] for k in whole])}.",
                         "Se foi uma batida, declare o contato. Se não, arredonde o caminho do corpo ou freie antes de virar.", top["graus"], part="corpo",
                         level="aviso", quadros=[k["quadro"] for k in whole]))
    for part, items in by_part(fora).items():
        kept = moments(items, "desvio")
        top = max(kept, key=lambda i: i["desvio"])
        first = next(i["osso"] for i in items if abs(i["linha"] - top["linha"]) < .5)       # os itens vêm da base à ponta
        where = "esse quadro" if len(kept) == 1 else f"o quadro de cada instante, o pior é o {top['quadro']}"
        size = f"{_num(top['pixels'])} px" if top["pixels"] is not None else f"{_num(100 * top['desvio'])}% do tamanho do corpo"
        out.append(alert(clip, "quadro_fora_do_arco", top["linha"],
                         f"{part}: um desenho sai do caminho dos vizinhos em {_quando(clip, [k['linha'] for k in kept])}; "
                         f"{top['osso']} se afasta {size} e volta.",
                         f"Corrija só {where}, a partir de {first}: leve-o para a curva entre os vizinhos ou apague a chave solta.", top["desvio"],
                         part=part, osso=first, quadros=[k["quadro"] for k in kept], mover=top["mover"], **weight(kept)))
    for part, items in by_part(ondas).items():
        top = max(items, key=lambda i: i["desvio"])
        out.append(alert(clip, "serrilha_na_rota", top["linha"],
                         f"{part}: o caminho {_do(top['osso'])} serrilha {top['vezes']} vezes seguidas, a {_num(top['hz'])} por segundo, "
                         f"entre os quadros {top['quadro']} e {top['ate']}.",
                         "Tire chaves do meio desse trecho ou alise o caminho, mantendo os contatos.", top["desvio"], until=top["ate"] - clip.first,
                         part=part, osso=top["osso"], quadros=[top["quadro"], top["ate"]], **weight(items)))
    straight: dict[str, list[dict[str, Any]]] = {}
    for item in trechos:
        if item["reta"]:
            straight.setdefault(item["parte"], []).append(item)
    for part, items in straight.items():
        if len(items) >= 2:
            top = min(items, key=lambda i: i["razao_arco"])
            out.append(alert(clip, "membro_em_linha_reta", top["linha"],
                             f"{part}: a ponta vai em linha reta de uma pose a outra em {len(items)} trechos, a começar em "
                             f"{_quando(clip, [i['linha'] for i in items])}, enquanto o membro gira até {max(i['giro'] for i in items):.0f} graus "
                             "e encolhe no meio.",
                             "Dê um arco em volta da base do membro sem mudar o ritmo, ou anime em FK. Se a ponta desliza num trilho ou numa mesa, declare.",
                             top["razao_arco"],
                             until=top["ate_linha"], part=part, level="aviso", quadros=[[i["quadro"], i["ate"]] for i in items]))
    for a in out:
        if a.get("fora_da_imagem"):
            a["texto"] += " Isto acontece fora da imagem desta câmera."
    return out
