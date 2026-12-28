"""O ritmo de um vídeo, medido na imagem.

Um DESENHO é uma imagem que mudou em relação à anterior; ele fica na tela um quadro ou mais. A conta toda é sobre desenhos: assim uma
animação em dois, a câmera lenta e o vídeo convertido de 24 para 30 quadros mostram o mesmo movimento.
"""
from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field, replace
from functools import lru_cache
import math
import os
from typing import Any

import numpy as np

from .clip import BLOCK, Box, Clip, grays, read


SAME = 3.0                          # o bloco que mais mudou, de 0 a 255: abaixo disto é o mesmo desenho, com o ruído da compressão
MOVED = 6.0                         # um bloco que mudou isto está em movimento
LOST = 5.0                          # um bloco que não acha par melhor que isto no desenho vizinho é desenho novo
REACH = 10                          # até onde se procura o par, em pixels da cópia pequena: uns 11% da largura
STRANGE = 1.8                       # desenho com isto de novidade, em vezes o normal alto da tomada, não se parece com nenhum vizinho
LEAST_NEW = 1.2                     # e pelo menos isto, em níveis de cor na média da área: um traço fino que muda não conta
TORN = 1.2                          # rasgo: o desenho tem isto de contorno, em vezes o dos vizinhos. Um golpe que só salta longe fica até 1,13
SOFT = 0.85                         # borrão macio: tem só isto do contorno do vizinho que tem menos
EDGE = 12.0                         # o que é contorno, em níveis de cinza de um pixel ao outro
FAINT = 0.15                        # uma mudança que não chega a isto da mudança comum da tomada é ruído da compressão
BRIEF, BRIEF_S = 3, 0.08            # um borrão ou um clarão dura até isto: em desenhos, ou em segundos se couberem mais
SEARCH = 400                        # maior ciclo procurado, em desenhos
LEVELS = (1, 1.25, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10, 12)       # quadros por desenho; 1,25 é vídeo de 24 convertido para 30
SWITCH = 2.0                        # quanto custa mudar de exposição: um desenho solto não abre outro trecho
STILL_S = 0.2                       # pose parada: um desenho que fica isto, e três vezes mais que os do trecho
LIGHT = 45.0                        # clarão ou quadro escuro: a luz média pula isto e volta
SHAKE = 0.004                       # tremor: a câmera vai e volta mais que isto, em larguras da área


# ---------------------------------------------------------------------------------------------------- blocos

def planes(rgb) -> np.ndarray:
    """Claro-escuro e cor (vermelho contra azul) de uma imagem ou de várias."""
    x = np.asarray(rgb, np.float32)
    return np.stack((x @ np.array((0.299, 0.587, 0.114), np.float32), 0.5 * (x[..., 0] - x[..., 2])), axis=-1)


@lru_cache(maxsize=8)
def _sums(size: int, channels: int) -> np.ndarray:
    """A matriz que soma cada bloco de uma linha de `size` pixels: com ela, a conta é uma multiplicação de matrizes, vinte vezes mais rápida."""
    return np.repeat(np.repeat(np.eye(size // BLOCK, dtype=np.float32), BLOCK, 0), channels, 0) / BLOCK


def _blocks(gap) -> np.ndarray:
    """A diferença média de cada bloco. `gap`: (..., altura, largura, canais), já sem sinal."""
    *many, h, w, channels = gap.shape
    across = gap.reshape(-1, w * channels) @ _sums(w, channels)
    return _sums(h, 1).T @ across.reshape(*many, h, -1)


def change(a, b) -> np.ndarray:
    """Quanto cada bloco mudou de `a` para `b`."""
    return _blocks(np.abs(a - b))


def match(now, other) -> tuple[np.ndarray, np.ndarray]:
    """Procura cada bloco de `now` em `other`: o que sobra de diferença no melhor lugar, e para onde ele estava (x, y)."""
    h, w = now.shape[:2]
    wide = np.pad(other, ((REACH, REACH), (REACH, REACH), (0, 0)), mode="edge")
    steps = np.arange(-REACH, REACH + 1)
    far = 0.02 * np.abs(steps).astype(np.float32)[:, None, None]             # entre dois lugares iguais, o mais perto
    rows = np.lib.stride_tricks.sliding_window_view(wide, w, axis=1).transpose(1, 0, 3, 2)
    gap = np.empty((len(steps), h, w, now.shape[2]), np.float32)
    best = np.full((h // BLOCK, w // BLOCK), np.inf, np.float32)
    where = np.zeros((*best.shape, 2), np.int8)
    for y in steps:
        np.abs(np.subtract(rows[:, REACH + y: REACH + y + h], now, out=gap), out=gap)
        left = _blocks(gap) + far + 0.02 * abs(int(y))
        x = left.argmin(0)
        least = np.take_along_axis(left, x[None], 0)[0]
        better = least < best
        best[better] = least[better]
        where[better] = np.stack((steps[x], np.full_like(x, y)), -1)[better]
    return best, where


# ---------------------------------------------------------------------------------------------------- o que se mede

@dataclass
class Drawing:
    """Uma imagem diferente da anterior. `frame` conta do começo do trecho lido, a partir de 0."""

    frame: int
    hold: int = 1
    changed: float = 0.0                           # parte da área que mudou desde o desenho anterior, de 0 a 1
    speed: float | None = None                     # quanto o que se mexe andou, em larguras da área; None: não se acha para onde foi
    toward: tuple[float, float] = (0.0, 0.0)       # para onde, em larguras; Y para baixo
    camera: tuple[float, float] = (0.0, 0.0)       # quanto a imagem inteira andou
    before: float = 0.0                            # quanto dele não existe no desenho anterior, em níveis de cor
    after: float = 0.0                             # e no seguinte
    light: float = 0.0
    contour: float = 0.0                           # quanto contorno ele tem


@dataclass
class Shot:
    """Uma tomada: o trecho entre dois cortes. `box`: a parte da imagem que se mexe, em pixels do vídeo."""

    first: int
    last: int
    box: Box
    drawings: list[Drawing] = field(default_factory=list)
    cycle: dict[str, Any] | None = None
    sections: list[dict[str, Any]] = field(default_factory=list)
    events: list[dict[str, Any]] = field(default_factory=list)
    others: list[Box] = field(default_factory=list)


def firsts(frames) -> tuple[list[int], list[float], list[float]]:
    """O primeiro quadro de cada desenho, quantos blocos mudaram ali e quanto mudou o que mais mudou."""
    begin, moved, most = [0], [0.0], [0.0]
    base = last = planes(frames[0])
    for i in range(1, len(frames)):
        here = planes(frames[i])
        step, drift = change(here, last), change(here, base)
        if step.max() > SAME or drift.max() > 2 * SAME:                      # o que anda devagar demais para um quadro aparece na soma
            begin.append(i)
            moved.append(float((np.maximum(step, 0.5 * drift) > SAME).sum()))
            most.append(float(step.max()))
            base = here
        last = here
    return begin, moved, most


def _lost(a, b) -> float:
    """Que parte de `a` não se acha em `b`, nem mudando de lugar."""
    if (change(a, b) > 2 * LOST).mean() < 0.3:
        return 0.0
    return float((match(a, b)[0] > 2 * LOST).mean())


def cuts(frames, begin: list[int]) -> list[int]:
    """Os quadros em que começa outra tomada. Um clarão não é corte: a cena volta logo depois."""
    out = []
    for k in range(1, len(begin)):
        if out and begin[k] - out[-1] < 2:
            continue
        if _lost(planes(frames[begin[k]]), planes(frames[begin[k - 1]])) <= 0.5:
            continue
        # Nenhum dos próximos se parece com nenhum dos últimos: num clarão, os de depois se parecem com os de antes dele
        old = [planes(frames[i]) for i in begin[max(k - 1 - BRIEF, 0): k]]
        if all(_lost(planes(frames[i]), o) > 0.4 for i in begin[k: k + 1 + BRIEF] for o in old):
            out.append(begin[k])
    return out


# ---------------------------------------------------------------------------------------------------- onde se mexe

def areas(frames, begin: list[int], clip: Clip) -> list[Box]:
    """As partes da imagem que se mexem, da mais ativa para a menos, em pixels do vídeo. Uma marca d'água que pula uma vez não conta."""
    small = [planes(frames[i]) for i in begin]
    active = sum((change(b, a) > MOVED).astype(np.float32) for a, b in zip(small, small[1:])) if len(small) > 1 else np.zeros((1, 1))
    steps = max(len(small) - 1, 1)
    alive = active >= max(0.06 * steps, 1.0 if steps < 8 else 2.0)
    if not alive.any():
        return [(0, 0, clip.width, clip.height)]
    grown = _grow(alive)
    label, found = np.zeros(alive.shape, int), []
    for start in zip(*np.nonzero(grown)):
        if label[start]:
            continue
        label[start], todo = len(found) + 1, [start]
        while todo:
            y, x = todo.pop()
            for near in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= near[0] < grown.shape[0] and 0 <= near[1] < grown.shape[1] and grown[near] and not label[near]:
                    label[near] = len(found) + 1
                    todo.append(near)
        mine = label == len(found) + 1
        rows, columns = np.nonzero(mine)
        found.append((float(active[mine & alive].sum()), columns.min(), rows.min(), columns.max() + 1, rows.max() + 1))
    found.sort(key=lambda item: -item[0])
    high, wide = frames.shape[1], frames.shape[2]
    out = []
    for much, x0, y0, x1, y1 in found:
        if much < 0.1 * found[0][0]:
            continue
        # Limites pares: vídeo comprimido guarda a cor de dois em dois pixels
        left, right = (int(round(min(v * BLOCK / wide, 1.0) * clip.width / 2)) * 2 for v in (x0, x1))
        top, bottom = (int(round(min(v * BLOCK / high, 1.0) * clip.height / 2)) * 2 for v in (y0, y1))
        right, bottom = min(right, clip.width), min(bottom, clip.height)
        out.append((left, top, right - left, bottom - top))
    return out


def _grow(mask) -> np.ndarray:
    """Junta o que está a um bloco de distância."""
    wide = np.pad(mask, 1)
    return np.logical_or.reduce([np.roll(wide, (y, x), (0, 1)) for y in (-1, 0, 1) for x in (-1, 0, 1)])[1:-1, 1:-1]


# ---------------------------------------------------------------------------------------------------- desenho por desenho

def _merged(frames, begin: list[int], moved: list[float], most: list[float]) -> list[int]:
    """Tira os desenhos falsos: o que a compressão retoca é fraco e não vai a lugar nenhum, ou muda poucos blocos entre dois desenhos que mudaram muitos."""
    if len(begin) < 6:
        return begin
    bar = FAINT * float(np.percentile(most[1:], 75))
    false = set()
    for a, b in _runs([0 < i and value < bar for i, value in enumerate(most)]):
        still = planes(frames[begin[a - 1]])
        if all(change(planes(frames[begin[i]]), still).max() < max(bar, 2 * SAME) for i in range(a, b + 1)):
            false.update(range(a, b + 1))
    begin, moved = ([v for i, v in enumerate(values) if i not in false] for values in (begin, moved))
    if len(begin) < 6:
        return begin
    usual = float(np.median(moved[1:]))
    keep = [begin[0]]
    for i in range(1, len(begin)):
        around = [moved[k] for k in (i - 1, i + 1) if 0 < k < len(begin)]
        if moved[i] < 0.12 * usual and min(around) > 0.5 * usual:
            continue
        keep.append(begin[i])
    return keep


def _camera(now, before, left, where) -> tuple[float, float]:
    """O passo que a imagem inteira deu: só vale se quase tudo que tem textura andou junto."""
    h, w = now.shape[0] // BLOCK, now.shape[1] // BLOCK
    tiles = now[: h * BLOCK, : w * BLOCK, 0].reshape(h, BLOCK, w, BLOCK)
    textured = (tiles.std((1, 3)) > 4.0) & (left < 2 * LOST)
    if textured.sum() < 0.15 * h * w:
        return 0.0, 0.0
    steps = where[textured].astype(np.float32)
    middle = np.median(steps, 0)
    together = (np.abs(steps - middle).max(-1) <= 1.0).mean()
    return (-float(middle[0]), -float(middle[1])) if together > 0.7 else (0.0, 0.0)


def _new(left) -> float:
    """Quanto da imagem não se achou no vizinho, em níveis de cor: a média do que passa do ruído."""
    return float(np.maximum(left - LOST, 0.0).mean())


def measure(frames, begin: list[int]) -> list[Drawing]:
    """O que cada desenho mudou, para onde andou e quanto dele é novo."""
    small = [planes(frames[i]) for i in begin]
    ends = [*begin[1:], len(frames)]
    wide = frames.shape[2]

    def one(i: int) -> Drawing:
        here = small[i]
        item = Drawing(begin[i], ends[i] - begin[i], light=float(here[..., 0].mean()))
        if i:
            step = change(here, small[i - 1])
            left, where = match(here, small[i - 1])
            moving = step > MOVED
            item.changed, item.before = float(moving.mean()), _new(left)
            item.camera = tuple(v / wide for v in _camera(here, small[i - 1], left, where))
            sure = moving & (left < 2 * LOST) & (np.abs(where).max(-1) < REACH)
            if not moving.any():
                item.speed = 0.0
            elif sure.sum() > 0.4 * moving.sum():
                steps = -where[sure].astype(np.float32) / wide
                size = np.linalg.norm(steps, axis=-1)
                far = size >= np.percentile(size, 60)                        # o que mais anda: o resto do corpo pode estar parado
                item.speed, item.toward = float(np.median(size[far])), tuple(float(v) for v in np.median(steps[far], 0))
        if i + 1 < len(small):
            item.after = _new(match(here, small[i + 1])[0])
        return item

    with ThreadPoolExecutor(min(os.cpu_count() or 1, 6)) as pool:            # o NumPy solta o Python durante a conta
        return list(pool.map(one, range(len(small))))


# ---------------------------------------------------------------------------------------------------- ciclo, trechos e acontecimentos

def find_cycle(frames, drawings: list[Drawing]) -> dict[str, Any] | None:
    """De quantos em quantos desenhos o movimento se repete. Conta desenhos, não quadros: uma volta em câmera lenta é a mesma volta."""
    count = len(drawings)
    if count < 6:
        return None
    tiles = np.stack([_tiles(frames[d.frame]) for d in drawings])
    longest = min(SEARCH, count * 2 // 3)                                    # menos que meia volta repetida não prova nada
    cost = np.array([np.inf, *(_unlike(tiles[lag:], tiles[:-lag]) for lag in range(1, longest + 1))])
    usual = float(np.median(cost[1:]))
    if usual < SAME:
        return None
    least = float(cost[2:].min())
    if least > 0.4 * usual:
        return None
    # A primeira volta tão boa quanto a melhor. Tem de ser um vale: num movimento lento, o desenho seguinte também é parecido
    lag = next((k for k in range(2, longest + 1) if cost[k] <= max(1.35 * least, 0.12 * usual) and cost[k] <= min(cost[k - 1], cost[min(k + 1, longest)])), 0)
    if not lag:
        return None
    return {"drawings": lag, "times": round(count / lag, 2), "match": round(1.0 - float(cost[lag]) / usual, 3)}


def _tiles(rgb) -> np.ndarray:
    x = planes(rgb)
    h, w = x.shape[0] // BLOCK, x.shape[1] // BLOCK
    return x[: h * BLOCK, : w * BLOCK].reshape(h, BLOCK, w, BLOCK, 2).mean((1, 3)).reshape(h * w, 2)


def _unlike(a, b) -> float:
    """O quanto dois conjuntos de desenhos diferem, nos blocos em que mais diferem. A mediana perdoa um desenho perdido."""
    gap = np.abs(a - b).sum(-1)
    most = max(gap.shape[1] // 5, 1)
    return float(np.median(np.partition(gap, -most, axis=1)[:, -most:].mean(1)))


def split(drawings: list[Drawing], fps: float) -> list[dict[str, Any]]:
    """Os trechos de exposição igual: em um, em dois, em câmera lenta. O último desenho não conta: o corte pode tê-lo encurtado."""
    holds = np.array([d.hold for d in drawings], float)
    levels = np.log2(np.array(LEVELS))
    cost = np.minimum((np.log2(holds)[:, None] - levels) ** 2, 1.0)
    if len(cost) > 1:
        cost[-1] = 0.0
    total, back = cost[0], np.zeros(cost.shape, int)
    for i in range(1, len(cost)):
        best = int(total.argmin())
        jump = total[best] + SWITCH < total
        back[i] = np.where(jump, best, np.arange(len(levels)))
        total = np.minimum(total, total[best] + SWITCH) + cost[i]
    path = [int(total.argmin())]
    for i in range(len(cost) - 1, 0, -1):
        path.append(int(back[i][path[-1]]))
    path.reverse()
    edges = [0, *(i for i in range(1, len(path)) if path[i] != path[i - 1]), len(path)]
    out = []
    for a, b in zip(edges, edges[1:]):
        near = [h for h in holds[a: max(b - (b == len(holds)), a + 1)] if h <= 3 * LEVELS[path[a]]]
        hold = float(np.mean(near)) if near else float(holds[a])
        out.append({"first": a, "last": b - 1, "frames_per_drawing": round(hold, 2), "drawings_per_s": round(fps / hold, 2)})
    return out


def _runs(flags) -> list[tuple[int, int]]:
    edges = np.flatnonzero(np.diff(np.concatenate(([0], np.asarray(flags, int), [0]))))
    return list(zip(edges[::2].tolist(), (edges[1::2] - 1).tolist()))


def find_events(frames, drawings: list[Drawing], sections: list[dict[str, Any]], fps: float) -> list[dict[str, Any]]:
    """O que foge do normal da tomada: rasgo, borrão macio, salto, clarão, quadro escuro, pose parada e tremor."""
    out, taken, count = [], set(), len(drawings)
    brief = max(BRIEF, round(BRIEF_S * fps / max(float(np.median([d.hold for d in drawings])), 1.0)))
    light = np.array([d.light for d in drawings])
    for i in range(1, count - 1):
        for j in range(i, min(i + brief, count - 1)):
            jump = light[i: j + 1] - max(light[i - 1], light[j + 1]), min(light[i - 1], light[j + 1]) - light[i: j + 1]
            kind = "clarao" if jump[0].min() > LIGHT else "escuro" if jump[1].min() > LIGHT else ""
            if kind and i not in taken:
                out.append({"kind": kind, "first": i, "last": j, "size": round(float(max(jump[0].min(), jump[1].min())), 1)})
                taken.update(range(i, j + 1))
    new = _novelty(frames, drawings, brief)
    usual = float(np.percentile([v for i, v in enumerate(new) if i not in taken] or [0.0], 75))
    for bar in (max(STRANGE * usual, LEAST_NEW), max(0.8 * STRANGE * usual, 0.5 * LEAST_NEW)):       # um rasgo se prova pelo contorno: aceita novidade menor
        for a, b in _runs([v > bar and i not in taken for i, v in enumerate(new)]):
            if b - a >= brief:
                continue
            kind, times = _look(drawings, a, b)
            if kind == "salto" and bar < LEAST_NEW:
                continue
            out.append({"kind": kind, "first": a, "last": b, "size": times})
            taken.update(range(a, b + 1))
    for part in sections:
        for i in range(part["first"], part["last"] + 1):
            if drawings[i].hold >= max(STILL_S * fps, 3 * part["frames_per_drawing"]) or (part["first"] == part["last"] and drawings[i].hold >= STILL_S * fps):
                out.append({"kind": "parada", "first": i, "last": i, "size": round(drawings[i].hold / fps, 3)})
    for a, b in _runs(_shaking(drawings)):
        out.append({"kind": "tremor", "first": a, "last": b, "size": round(max(math.hypot(*d.camera) for d in drawings[a: b + 1]), 4)})
    return sorted(out, key=lambda e: (e["first"], e["kind"]))


def _novelty(frames, drawings: list[Drawing], brief: int) -> list[float]:
    """Quanto de cada desenho não existe nem antes nem depois. Um borrão de vários desenhos se compara com quem está fora dele."""
    out = [min(d.before, d.after) if 0 < i < len(drawings) - 1 else 0.0 for i, d in enumerate(drawings)]
    high = 0.8 * STRANGE * max(float(np.percentile(out, 75)), LEAST_NEW / STRANGE)
    for i in range(1, len(drawings) - 2):
        if drawings[i].before < high or drawings[i].after >= high:
            continue
        for j in range(i + 1, min(i + brief, len(drawings) - 1)):
            if drawings[j].after >= high:
                outside = [planes(frames[drawings[k].frame]) for k in (i - 1, j + 1)]
                inside = [min(_new(match(planes(frames[drawings[k].frame]), other)[0]) for other in outside) for k in range(i, j + 1)]
                if min(inside) >= high:
                    out[i: j + 1] = [max(a, b) for a, b in zip(out[i: j + 1], inside)]
                break
    return out


def _look(drawings: list[Drawing], a: int, b: int) -> tuple[str, float]:
    """O que é um desenho sem par: lascas e cópias têm contorno a mais, um borrão macio perde contorno, e uma peça que só saltou longe fica igual."""
    around = [drawings[max(a - 2, 0)], drawings[min(b + 2, len(drawings) - 1)]]
    contour = max(d.contour for d in drawings[a: b + 1])
    more = contour / max(np.mean([d.contour for d in around]), 1e-6)
    less = contour / max(min(d.contour for d in around), 1e-6)               # menos que os dois: ao lado de um rasgo todo desenho parece macio
    if more >= TORN:
        return "rasgo", round(float(more), 2)
    if less <= SOFT:
        return "macio", round(float(less), 2)
    return "salto", round(float(more), 2)


def _contours(clip: Clip, box: Box, drawings: list[Drawing]) -> None:
    """Mede o contorno de cada desenho, na cópia com mais detalhe."""
    wanted = {d.frame: d for d in drawings}
    for i, image in enumerate(grays(clip, box)):
        if i in wanted:
            x = image.astype(np.float32)
            slope = np.hypot(np.diff(x, axis=1)[:-1], np.diff(x, axis=0)[:, :-1])
            wanted[i].contour = float(slope[slope > EDGE].sum() / slope.size)


def _shaking(drawings: list[Drawing]) -> list[bool]:
    """Três passos seguidos da câmera em que cada um desfaz o anterior."""
    steps = np.array([d.camera for d in drawings])
    turns = [False] * len(steps)
    for i in range(2, len(steps)):
        if all(np.linalg.norm(steps[k]) > SHAKE for k in (i - 2, i - 1, i)) and steps[i] @ steps[i - 1] < 0 and steps[i - 1] @ steps[i - 2] < 0:
            turns[i - 2] = turns[i - 1] = turns[i] = True
    return turns


# ---------------------------------------------------------------------------------------------------- o vídeo inteiro

def read_rhythm(clip: Clip, box: Box | None = None) -> list[Shot]:
    """Lê o trecho e devolve as tomadas. `box`: a parte da imagem que interessa; sem ela, a que mais se mexe em cada tomada."""
    frames = read(clip, box)
    begin = firsts(frames)[0]
    edges = [0, *cuts(frames, begin), len(frames)]
    shots = []
    for a, b in zip(edges, edges[1:]):
        found = [box] if box else areas(frames[a:b], [i - a for i in begin if a <= i < b] or [0], clip)
        mine, piece = frames[a:b], replace(clip, start=clip.start + a / clip.fps, seconds=(b - a) / clip.fps)
        if not box and found[0][2] * found[0][3] < 0.8 * clip.width * clip.height and b - a > 1:
            # Só a parte que se mexe, lida de novo com mais detalhe
            mine = read(piece, found[0])[: b - a]
        shot = Shot(a, b - 1, found[0], others=found[1:])
        shot.drawings = measure(mine, _merged(mine, *firsts(mine)))
        _contours(piece, found[0], shot.drawings)
        shot.cycle = find_cycle(mine, shot.drawings)
        shot.sections = split(shot.drawings, clip.fps)
        shot.events = find_events(mine, shot.drawings, shot.sections, clip.fps)
        shots.append(shot)
    return shots
