"""Poses-chave achadas só pelo movimento: os pontos em que a pose vira ou descansa. Não dependem de chaves, de velocidade nem de fps."""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any

import numpy as np

from .clip import Clip, unit

SIDES = ("Left", "Right")
_TRAILING = ("Tail", "Secondary_", "Chain_")


def degrees(chord: Any) -> Any:
    """Distância entre poses (corda) -> graus."""
    return np.degrees(2 * np.arcsin(np.clip(np.asarray(chord, float) / 2, 0, 1)))


def chord(angle: float) -> float:
    return 2 * float(np.sin(np.radians(angle) / 2))


@dataclass
class Key:
    row: int
    start: int                            # trecho segurado em volta da pose
    end: int
    kind: str                             # extremo, pausa ou ponta (primeiro e último quadro)


@dataclass
class Poses:
    vector: np.ndarray                    # (N, 3k) direção ponderada de cada osso, nos eixos do corpo
    frame: np.ndarray                     # (N, 3, 3) eixos do corpo em linhas: lado, frente, alto
    range: float                          # graus entre as poses mais distantes
    keys: list[Key]
    step: int                             # quadros por desenho
    cycle: bool
    actors: tuple[str, ...]

    def distance(self, a: int, b: int) -> float:
        """Graus entre duas poses."""
        return float(degrees(np.linalg.norm(self.vector[a] - self.vector[b])))

    def story(self, fps: float) -> list[Key]:
        """As poses que contam a história: as pontas só entram se forem seguradas."""
        return [k for k in self.keys if k.kind != "ponta" or (k.end - k.start + 1) / fps >= .08 - 1e-9]


def main_chain(clip: Clip) -> tuple[str, ...]:
    """Corrente que carrega o corpo: a declarada, a coluna, a que tem a raiz ou a mais longa. Num bicho sem pernas, segue pela cauda que nasce na ponta dela."""
    named = clip.contract.get("corrente_principal")
    if named in clip.chains or named in clip.names:
        return clip.chains.get(named, (named,))
    if not clip.chains:
        return ()
    roots = {clip.names[i] for i, p in enumerate(clip.parents) if p < 0}
    holders = [c for c in clip.chains.values() if len(c) >= 2 and roots & set(c)]
    reach = lambda c: sum(float(np.median(np.linalg.norm(clip.tail(b) - clip.head(b), axis=1))) for b in c)    # noqa: E731
    main = clip.chains.get("Spine") or max(holders or clip.chains.values(), key=reach)
    if {"LeftLeg", "RightLeg"} & set(clip.chains):
        return main
    top = clip.index(main[-1])
    more = [c for c in clip.chains.values() if not set(c) & set(main) and clip.parents[clip.index(c[0])] == top and
            np.median(np.linalg.norm(clip.head(c[0]) - clip.tails[:, top], axis=1)) < .10 * clip.size]
    return main + max(more, key=len) if more else main


def pairs(clip: Clip) -> list[tuple[str, str]]:
    """Correntes esquerda e direita: as declaradas em `pares` e as que só mudam o lado no nome."""
    found = [tuple(p) for p in clip.contract.get("pares", ()) if p[0] in clip.chains and p[1] in clip.chains]
    for name in clip.chains:
        other = name.replace("Left", "Right")
        if other != name and other in clip.chains and (name, other) not in found:
            found.append((name, other))
    return found


def body_axes(clip: Clip) -> np.ndarray:
    """(N, 3, 3) lado, frente e alto do corpo; sem par esquerda/direita, os eixos do mundo."""
    for left, right in sorted(pairs(clip), key=lambda p: "Leg" not in p[0]):
        across = (clip.head(clip.chains[left][0]) - clip.head(clip.chains[right][0])) * (1, 1, 0)
        if np.median(np.linalg.norm(across, axis=1)) > .02 * clip.size:
            side, up = unit(across), np.tile((0, 0, 1.0), (clip.count, 1))
            return np.stack([side, np.cross(up, side), up], 1)
    return np.tile(np.eye(3), (clip.count, 1, 1))


def _vector(clip: Clip, bones: tuple[str, ...], axes: np.ndarray) -> np.ndarray:
    if clip.rigid and clip.turns is not None:
        return clip.turns[:, 0].transpose(0, 2, 1).reshape(clip.count, -1) / np.sqrt(3)
    reach = np.stack([clip.tail(b) - clip.head(b) for b in bones], 1)
    weight = np.median(np.linalg.norm(reach, axis=2), axis=0)
    local = np.einsum("nij,nbj->nbi", axes, unit(reach))
    return (local * np.sqrt(weight / max(weight.sum(), 1e-12))[None, :, None]).reshape(clip.count, -1)


def _corners(x: np.ndarray, eps: float) -> list[int]:
    """Pontos que sobram ao simplificar a trajetória da pose (Ramer-Douglas-Peucker)."""
    keep, todo = {0, len(x) - 1}, [(0, len(x) - 1)]
    while todo:
        a, b = todo.pop()
        if b - a < 2:
            continue
        v, q = x[b] - x[a], x[a + 1:b] - x[a]
        size = float(v @ v)
        u = np.clip(q @ v / size, 0, 1) if size > 1e-12 else np.zeros(len(q))
        away = np.linalg.norm(q - u[:, None] * v, axis=1)
        i = int(np.argmax(away))
        if away[i] <= eps:                                             # voltar pelo mesmo caminho não afasta da reta: conta o quanto recuou
            along = q @ v / max(size ** .5, 1e-12)
            back = np.maximum.accumulate(along) - along
            i = int(np.argmax(back))
            if back[i] <= eps:
                continue
        keep.add(a + 1 + i)
        todo += [(a, a + 1 + i), (a + 1 + i, b)]
    return sorted(keep)


def _keys(x: np.ndarray, fps: float) -> tuple[list[Key], float, int, bool]:
    n = len(x)
    far = x[np.argmax(np.linalg.norm(x - x.mean(0), axis=1))]
    reach = float(np.linalg.norm(x - far, axis=1).max())
    step = np.linalg.norm(np.diff(x, axis=0), axis=1)
    moved = np.flatnonzero(step > max(1e-5, .002 * step.max())) if n > 1 else np.zeros(0, int)
    m = int(np.median(np.diff(moved))) if len(moved) > 3 else 1
    if degrees(reach) < 10 or n < 4:
        return [], float(degrees(reach)), m, False
    apart = lambda i, j: float(np.linalg.norm(x[i] - x[j]))                                                      # noqa: E731
    w = max(m, int(round(.04 * fps)), 1)
    lo, hi = np.maximum(np.arange(n) - w, 0), np.minimum(np.arange(n) + w, n - 1)
    speed = np.linalg.norm(x[hi] - x[lo], axis=1) / np.maximum(hi - lo, 1)
    noise = float(np.median(np.linalg.norm(x[2:] - 2 * x[1:-1] + x[:-2], axis=1)) / np.sqrt(6)) if fps >= 20 else 0.0
    cycle = bool(apart(0, n - 1) < max(chord(3), .05 * reach) and min(speed[0], speed[-1]) >= max(.2 * speed.max(), 3 * noise / w))

    def prune(keys: list[int]) -> list[int]:
        """Tira a pose por onde o corpo passa sem parar nem virar."""
        while len(keys) > 2:
            ratio = []
            for p, c, q in zip(keys, keys[1:], keys[2:]):
                r = degrees(max(apart(p, c), apart(c, q))) / max(degrees(apart(p, q)), 1e-9)
                ratio.append(r if speed[c] >= .35 * speed[p:q + 1].max() else 9.0)
            j = int(np.argmin(ratio))
            if ratio[j] > .9:
                break
            del keys[j + 1]
        return keys

    keys = prune(_corners(x, max(chord(5), .2 * reach)))
    for _ in range(2):
        for i in range(1, len(keys) - 1):
            a, b = keys[i - 1] + 1, keys[i + 1]
            total = np.linalg.norm(x[a:b] - x[a - 1], axis=1) + np.linalg.norm(x[a:b] - x[b], axis=1)
            keys[i] = a + int(np.argmax(np.round(total, 4)))
        keys = prune(sorted(set(keys)))

    near = min(max(chord(1.5), .03 * reach, 3 * noise), max(chord(1.5), .15 * reach))

    def held(i: int) -> tuple[int, int]:
        a = b = i
        while a > 0 and apart(a - 1, i) < near:
            a -= 1
        while b < n - 1 and apart(b + 1, i) < near:
            b += 1
        return a, b

    found = [Key(i, *held(i), "extremo" if 0 < i < n - 1 else "ponta") for i in keys]
    i = 0
    while i < n:                                                       # descansos no caminho, que não são o ponto mais distante
        j = i
        while j < n - 1 and apart(j + 1, i) < near:
            j += 1
        if (j - i + 1) / fps >= max(.15, 2 * m / fps) - 1e-9 and not any(k.start <= j and k.end >= i for k in found):
            c = (i + j) // 2
            same = [k for k in found if k.kind == "extremo" and min(abs(k.row - i), abs(k.row - j)) <= .1 * fps and apart(k.row, c) < .25 * reach]
            found = [k for k in found if k not in same] + [Key(c, i, j, "extremo" if same else "pausa")]
        i = j + 1
    return sorted(found, key=lambda k: k.row), float(degrees(reach)), m, cycle


def find_poses(clip: Clip) -> Poses:
    axes = body_axes(clip)
    heavy = lambda c: float(sum(np.median(np.linalg.norm(clip.tail(b) - clip.head(b), axis=1)) for b in c)) >= .10 * clip.size    # noqa: E731
    main, paired = main_chain(clip), {name for pair in pairs(clip) for name in pair}
    actors = list(main) + [b for name, c in clip.chains.items() if not set(c) <= set(main) and heavy(c) and (name in paired or not name.startswith(_TRAILING)) for b in c]
    actors = tuple(dict.fromkeys(actors)) or tuple(clip.names)
    everyone = tuple(dict.fromkeys([*actors, *(b for c in clip.chains.values() for b in c)]))
    x = _vector(clip, actors, axes)
    keys, reach, step, cycle = _keys(x, clip.fps)
    if reach < 10 and len(everyone) > len(actors):                     # a cauda pode ser quem atua
        x, actors = _vector(clip, everyone, axes), everyone
        keys, reach, step, cycle = _keys(x, clip.fps)
    return Poses(x, axes, reach, keys, step, cycle if clip.cycle is None else bool(clip.cycle), actors)
