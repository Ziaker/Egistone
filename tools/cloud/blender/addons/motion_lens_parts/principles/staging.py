"""Silhueta e encenação vistas pela câmera de verdade: quem age, se aparece no contorno, se a ação vai de lado ou em profundidade e se cabe no quadro.

O auge de cada parte que age é medido em máscaras de baixa resolução, uma por parte do corpo, com a malha ou, sem ela, com cápsulas nos ossos.
Só a câmera fixa gera alerta. Uma pose fechada pode ser escolha: a medida diz o que não se vê, não o que é bonito.

Declarações de `clip.contract` lidas aqui: "foco" (corrente, osso ou peça que age; nome ou lista), "principal" (vale como foco), "ativas" e "passivas"
(correntes que contam, ou não, como quem age), "ciclo".
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field, replace
from typing import Any

import numpy as np

from .clip import Clip, View, alert, drawings, ortho, unit
from .poses import _TRAILING, _keys, Poses, find_poses, main_chain, pairs

LIMITS: dict[str, tuple[float, str, str]] = {
    "acao": (0.10, "corpos", "a ponta precisa andar isto desde o começo para contar como ação"),
    "ator": (0.67, "fração", "partes que andam pelo menos isto da que mais anda agem juntas"),
    "balanco": (3.0, "vezes", "cauda ou capa cujo pico de velocidade fica abaixo disto da mediana balança o tempo todo: não é a ação"),
    "fora_fim": (0.33, "fração", "mão, pé ou ponta fora do contorno do corpo; no manequim, pose que se lê dá 0,52 ou mais"),
    "fora_ponta": (0.60, "fração", "antebraço e mão fora do contorno; mão na barriga dá de 0,33 a 0,55"),
    "visivel": (0.25, "fração", "abaixo disto a parte está atrás do corpo"),
    "mostra": (0.75, "fração", "acima disto a parte se vê por cor e luz: o alerta de silhueta vira aviso"),
    "clareza": (0.35, "0 a 1", "abaixo disto a ação quase não aparece deste ângulo"),
    "clareza_outra": (0.60, "0 a 1", "e outro ângulo precisa chegar a isto, e ao dobro do atual"),
    "bom_o_bastante": (0.80, "fração", "o menor giro que chega a 80% da melhor vista (Assa 2008)"),
    "profundidade": (0.26, "fração", "seno de 15 graus: menos que isto do caminho aparece na tela"),
    "cresce": (0.22, "ln", "25% de mudança de tamanho já mostra que se aproxima ou se afasta"),
    "corpo_anda": (0.50, "corpos", "deslocamento do corpo inteiro que precisa ser lido"),
    "cortada": (0.50, "fração", "mais da metade da parte que age fora da tela"),
    "borda": (0.035, "fração da tela", "área segura de ação da televisão (EBU R 95)"),
    "dura": (0.10, "s", "tempo mínimo fora ou na borda"),
    "detecta": (2.0, "px", "mais fino que isto não se percebe (Johnson, 1 par de linhas)"),
    "reconhece": (8.0, "px", "abaixo disto se vê, mas não se reconhece (Johnson, 4 pares)"),
    "plano": (0.05, "corpos", "personagem mais fino que isto é um desenho de papel: girar não mostra nada"),
    "grade": (128, "células por corpo", "resolução da máscara; de 64 a 256 a leitura muda no máximo 0,10"),
}
TURNS, HEIGHTS = tuple(range(-180, 180, 30)), (-45, -30, -15, 15, 30)
SWEEP, WINDOW, BLOCK, SMALL = 96, 640, 100_000, 12        # células por corpo na varredura; lado máximo da máscara; células por vez; menor parte julgada
CHORD = .033                                              # segundos entre os pontos do caminho: o tremor de um quadro não conta como movimento
RADII = {"tronco": (.075,) * 3, "cabeca": (.057,) * 3, "braco": (.027, .021, .022), "perna": (.041, .028, .024)}
BODY, HEAD = 0, 1


def limit(name: str) -> float:
    return LIMITS[name][0]


# ---------------------------------------------------------------- partes do corpo

@dataclass
class Piece:
    """Uma parte que pode agir: braço, perna, cauda ou peça solta."""
    name: str
    bones: tuple[int, ...]
    kind: str                             # braco, perna, cauda ou solta
    paired: bool
    ids: tuple[int, int, int]             # começo, meio e fim nas máscaras; começo = BODY quando ele é a massa do corpo
    tip: np.ndarray                       # (N, 3) no mundo
    base: np.ndarray                      # (N, 3) primeira junta
    reach: float
    held: list[int] = field(default_factory=list)            # máscaras das peças que ela segura


@dataclass
class Parts:
    of_bone: np.ndarray                   # (B,) máscara de cada osso
    count: int
    pieces: list[Piece]
    root: np.ndarray                      # (N, 3)
    head: np.ndarray                      # (N, 3) ponta da cabeça, ou do tronco
    human: bool


def find_parts(clip: Clip) -> Parts:
    main, size = main_chain(clip), clip.size
    paired = {n for p in pairs(clip) for n in p}
    roots = {clip.names[i] for i, p in enumerate(clip.parents) if p < 0}
    # sem membros em par, a corrente mais longa pode ser a cauda e o corpo ao mesmo tempo: o começo dela é massa, o fim age
    trunk = main if paired or roots & set(main) or main == clip.chains.get("Spine") else ()
    hips = clip.role("Hips") or (trunk or main or tuple(clip.names))[0]
    top = clip.role("Head") if paired else None
    top = top or (trunk or (hips,))[-1]
    root = clip.head(hips)
    spot = {i: BODY for i, n in enumerate(clip.names) if n in trunk}
    if paired:
        spot[clip.index(top)] = HEAD
    pieces: list[Piece] = []

    def add(name: str, bones: tuple[int, ...], kind: str, tip: np.ndarray, both: bool) -> None:
        k = 2 + 3 * len(pieces)
        length = np.median(np.linalg.norm(clip.tails[:, bones] - clip.heads[:, bones], axis=2), axis=0)
        middle = (np.cumsum(length) - length / 2) / max(length.sum(), 1e-12)
        band = np.where(middle < .5, 0, np.where(middle < .75, 1, 2))
        band[-1] = 2
        ids = (k if both else BODY, k + 1, k + 2)
        if kind == "solta":
            band[:], ids = 2, (k + 2,) * 3
        spot.update({b: ids[j] for b, j in zip(bones, band)})
        gaps = np.linalg.norm(clip.heads[:, bones[1:]] - clip.tails[:, bones[:-1]], axis=2)
        pieces.append(Piece(name, bones, kind, both, ids, tip, clip.heads[:, bones[0]], float(length.sum() + np.median(gaps, axis=0).sum())))

    for name, chain in clip.chains.items():
        bones = tuple(clip.index(b) for b in chain)
        if chain == trunk or set(chain) <= set(trunk) or any(b in spot for b in bones):
            continue
        away = [float(np.median(np.linalg.norm(p - root, axis=1))) for p in (clip.heads[:, bones[0]], clip.tails[:, bones[-1]])]
        if name not in paired and len(bones) > 1 and clip.parents[bones[1]] != bones[0] and away[0] > .5 * away[1]:
            spot.update({b: BODY for b in bones})                       # fileira que atravessa o corpo, como a aba de um chapéu
            continue
        kind = "braco" if "Arm" in name and name in paired else "perna" if "Leg" in name and name in paired else "cauda"
        add(name, bones, kind, clip.tails[:, bones[-1]], name in paired)

    kids: dict[int, list[int]] = {}
    for b, p in enumerate(clip.parents):
        kids.setdefault(p, []).append(b)

    def below(b: int) -> list[int]:
        return [b] + [x for c in kids.get(b, []) for x in below(c)]

    order = [b for r in kids.get(-1, []) for b in below(r)]
    for b in order:
        p = clip.parents[b]
        if b in spot:
            continue
        gap = clip.heads[:, b] - clip.heads[:, p] if p >= 0 else np.zeros((clip.count, 3))
        if p >= 0 and clip.turns is not None:
            gap = np.einsum("nji,nj->ni", clip.turns[:, p], gap)
        elif p >= 0:
            gap = np.linalg.norm(gap, axis=1, keepdims=True)
        if p >= 0 and np.linalg.norm(gap - gap[0], axis=1).max() > limit("acao") * size and clip.names[b] not in (hips, top) and not any(x in spot for x in below(b)):
            add(clip.names[b], tuple(below(b)), "solta", clip.heads[:, b], False)
        else:
            spot[b] = spot.get(p, BODY)
    limbs = [p for p in pieces if p.kind != "solta"]
    for loose in [p for p in pieces if p.kind == "solta"]:
        for limb in limbs:
            far = np.linalg.norm(loose.tip - limb.tip, axis=1)
            if far.std() < .02 * size and far.mean() < .35 * size:      # está na mão: os dois são uma parte só
                limb.held.append(loose.ids[2])
                pieces = [p for p in pieces if p is not loose]
                break
    return Parts(np.array([spot[b] for b in range(len(clip.names))]), 2 + 3 * max(1, max(spot.values(), default=0) // 3 + 1), pieces, root, clip.tail(top), bool(paired))


def group_ids(group: list[Piece]) -> tuple[list[int], list[int], list[int]]:
    """Máscaras do fim, da ponta (meio e fim) e da parte inteira."""
    end = sorted({i for p in group for i in (p.ids[2], *p.held)})
    tip = sorted({*end, *(p.ids[1] for p in group)})
    return end, tip, sorted({*tip, *(p.ids[0] for p in group)} - {BODY})


def _side(name: str, letter: str) -> str:
    """O lado da parte; num par com nomes próprios, o nome dela."""
    return f"esquerd{letter}" if "Left" in name else f"direit{letter}" if "Right" in name else f"({name})"


def spoken(group: list[Piece]) -> tuple[str, str]:
    """Nome de quem age, com artigo e com "de": ("a mão direita", "da mão direita")."""
    if len(group) == 2 and group[0].kind == group[1].kind == "braco":
        return "as duas mãos", "das duas mãos"
    one = []
    for p in group:
        word = {"braco": ("a", f"mão {_side(p.name, 'a')}"), "perna": ("o", f"pé {_side(p.name, 'o')}")}.get(p.kind)
        label = p.name.replace("Chain_", "").replace("Secondary_", "")
        word = word or (("a", "ponta da cauda") if label == "Tail" else ("a", f"ponta de {label}") if p.kind == "cauda" else ("a", f"peça {label}"))
        one.append((f"{word[0]} {word[1]}", f"d{word[0]} {word[1]}"))
    return " e ".join(o[0] for o in one), " e ".join(o[1] for o in one)


# ---------------------------------------------------------------- forma: malha ou cápsulas

def _tubes(a: np.ndarray, b: np.ndarray, r: np.ndarray, sides: int = 8) -> tuple[np.ndarray, np.ndarray]:
    """Tubo fechado de pontas redondas para cada osso: vértices (B·R·S, 3) e triângulos."""
    axis = unit(b - a)
    axis = np.where(np.linalg.norm(b - a, axis=1, keepdims=True) < 1e-9, (0, 0, 1.0), axis)
    side = unit(np.cross(axis, np.where(np.abs(axis[:, 2:]) < .9, (0, 0, 1.0), (1.0, 0, 0))))
    over = np.cross(axis, side)
    turn, curve = np.arange(sides) * 2 * np.pi / sides, np.array([0, np.pi / 6, np.pi / 3, np.pi / 2])
    along = np.r_[-np.cos(curve), np.cos(curve[::-1])]                  # em raios, a partir de a e depois de b
    wide = np.maximum(np.r_[np.sin(curve), np.sin(curve[::-1])], 1e-4)
    origin = np.concatenate([np.repeat(a[:, None], 4, 1), np.repeat(b[:, None], 4, 1)], 1) + along[None, :, None] * (r[:, None] * axis)[:, None]
    ring = np.cos(turn)[:, None] * side[:, None] + np.sin(turn)[:, None] * over[:, None]
    verts = origin[:, :, None] + (wide[None, :, None] * r[:, None, None])[..., None] * ring[:, None]
    i, j = np.meshgrid(np.arange(len(along) - 1), np.arange(sides), indexing="ij")
    p, q = i * sides + j, i * sides + (j + 1) % sides
    one = np.concatenate([np.stack([p, q, p + sides], -1).reshape(-1, 3), np.stack([q, q + sides, p + sides], -1).reshape(-1, 3)])
    step = np.arange(len(a)) * len(along) * sides
    return verts.reshape(-1, 3), (one[None] + step[:, None, None]).reshape(-1, 3)


def _capsules(clip: Clip, parts: Parts, row: int, scale: float) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    heads, tails, size = clip.heads[row], clip.tails[row], clip.size
    length = np.median(np.linalg.norm(clip.tails - clip.heads, axis=2), axis=0)
    radius = np.clip(.2 * length, .015 * size, .06 * size)
    if parts.human:
        radius[parts.of_bone == BODY] = RADII["tronco"][0] * size
        radius[parts.of_bone == HEAD] = RADII["cabeca"][0] * size
    for p in parts.pieces:
        for j, k in enumerate(p.ids):
            if p.kind in RADII:
                radius[parts.of_bone == k] = RADII[p.kind][j] * size
    link = [b for b, p in enumerate(clip.parents) if p >= 0 and parts.human and parts.of_bone[p] == BODY and
            min(np.linalg.norm(heads[b] - heads[p]), np.linalg.norm(heads[b] - tails[p])) > .02 * size and parts.of_bone[b] != BODY and
            np.linalg.norm(heads[b] - heads[p]) < .3 * size]            # ombros e quadris: a massa entre a coluna e o membro
    a = np.concatenate([heads, heads[link]])
    b = np.concatenate([tails, np.array([tails[clip.parents[x]] if np.linalg.norm(heads[x] - tails[clip.parents[x]]) < np.linalg.norm(heads[x] - heads[clip.parents[x]])
                                         else heads[clip.parents[x]] for x in link]).reshape(-1, 3)])
    owner = np.r_[parts.of_bone, np.full(len(link), BODY)].astype(int)
    verts, tris = _tubes(a, b, np.r_[radius, np.full(len(link), .037 * size)] * scale)
    return verts, tris, np.repeat(owner, len(tris) // len(a))


# ---------------------------------------------------------------- máscaras

def raster(points: np.ndarray, depth: np.ndarray | None, tris: np.ndarray, part: np.ndarray, count: int, width: int, height: int) -> tuple[np.ndarray, np.ndarray]:
    """Pontos em células -> máscara inteira de cada parte, mesmo coberta (P, h, w), e a parte mais próxima em cada célula (h, w), -1 = vazio.
    Sem `depth`, só as máscaras inteiras."""
    full, near, best = np.zeros((count, height * width), bool), np.full(height * width, -1, np.int16), np.full(height * width, np.inf)
    a, b, c = (points[tris[:, k]] for k in range(3))
    lo = np.maximum(np.ceil(np.minimum(np.minimum(a, b), c) - .5), 0).astype(int)
    hi = np.minimum(np.floor(np.maximum(np.maximum(a, b), c) - .5), (width - 1, height - 1)).astype(int)
    span = np.maximum(hi - lo + 1, 0)
    cells = span[:, 0] * span[:, 1]
    area = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    keep = np.flatnonzero((cells > 0) & (np.abs(area) > 1e-12))
    total, start = np.cumsum(cells[keep]), 0
    while start < len(keep):
        stop = max(start + 1, int(np.searchsorted(total, (total[start - 1] if start else 0) + BLOCK, "right")))
        k, start = keep[start:stop], stop
        t = np.repeat(k, cells[k])
        off = np.arange(len(t)) - np.repeat(np.cumsum(cells[k]) - cells[k], cells[k])
        x, y = lo[t, 0] + off % span[t, 0], lo[t, 1] + off // span[t, 0]
        px, py = x + .5, y + .5
        u = ((b[t, 0] - px) * (c[t, 1] - py) - (b[t, 1] - py) * (c[t, 0] - px)) / area[t]
        v = ((c[t, 0] - px) * (a[t, 1] - py) - (c[t, 1] - py) * (a[t, 0] - px)) / area[t]
        s = 1 - u - v
        inside = (u >= -1e-9) & (v >= -1e-9) & (s >= -1e-9)
        t, cell = t[inside], (y * width + x)[inside]
        full.reshape(-1)[part[t] * (height * width) + cell] = True
        if depth is None:
            continue
        z = u[inside] * depth[tris[t, 0]] + v[inside] * depth[tris[t, 1]] + s[inside] * depth[tris[t, 2]]
        front = np.flatnonzero(z < best[cell])
        front = front[np.argsort(-z[front], kind="stable")]             # o mais próximo escreve por último
        best[cell[front]], near[cell[front]] = z[front], part[t[front]]
    return full.reshape(count, height, width), near.reshape(height, width)


def outline_length(mask: np.ndarray) -> float:
    """Comprimento do contorno em células (Cauchy-Crofton em 4 direções)."""
    p = np.pad(mask, 1)
    flips = lambda a, b: int(np.count_nonzero(a != b))                                               # noqa: E731
    return math.pi / 8 * (flips(p[:, 1:], p[:, :-1]) + flips(p[1:], p[:-1]) + (flips(p[1:, 1:], p[:-1, :-1]) + flips(p[1:, :-1], p[:-1, 1:])) / math.sqrt(2))


def solidity(mask: np.ndarray) -> float:
    """Área da silhueta sobre a do fecho convexo: 1 = fechada."""
    rows = np.flatnonzero(mask.any(1))
    if not len(rows):
        return 0.0
    left, right = mask.argmax(1)[rows], mask.shape[1] - mask[:, ::-1].argmax(1)[rows]
    pts = sorted({(int(x), int(y + d)) for xs in (left, right) for x, y in zip(xs, rows) for d in (0, 1)})

    def half(points: list) -> list:
        out: list = []
        for p in points:
            while len(out) > 1 and (out[-1][0] - out[-2][0]) * (p[1] - out[-2][1]) - (out[-1][1] - out[-2][1]) * (p[0] - out[-2][0]) <= 0:
                out.pop()
            out.append(p)
        return out[:-1]

    x, y = np.array(half(pts) + half(pts[::-1]), float).T
    return float(mask.sum() / (.5 * abs(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1)))))


class Unreadable(ValueError):
    """A vista não dá para medir; a mensagem diz por quê."""


@dataclass
class Look:
    """O que uma vista mostra em um quadro."""
    full: np.ndarray
    near: np.ndarray
    origin: np.ndarray                    # canto da máscara, em pixels
    cell: float                           # pixels por célula
    whole: bool                           # False: a máscara não alcança o corpo inteiro

    def pixels(self, mask: np.ndarray) -> np.ndarray:
        """(n, 2) centro das células, em pixels da tela."""
        y, x = np.nonzero(mask)
        return self.origin + (np.stack([x, y], 1) + .5) * self.cell

    def split(self, group: list[Piece]) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
        """Fim, ponta, parte inteira e o resto do corpo."""
        end, tip, every = group_ids(group)
        return self.full[end].any(0), self.full[tip].any(0), self.full[every].any(0), np.delete(self.full, every, 0).any(0)

    def read(self, group: list[Piece]) -> dict[str, Any]:
        end, tip, act, rest = self.split(group)
        out, seen = act & ~rest, np.isin(self.near, group_ids(group)[2])
        p, touch = np.pad(rest, 1), 0
        free = ~np.pad(act | rest, 1)
        edge = 0
        for dy, dx in ((0, 1), (2, 1), (1, 0), (1, 2)):
            cut = (slice(dy, dy + out.shape[0]), slice(dx, dx + out.shape[1]))
            touch, edge = touch + int((out & p[cut]).sum()), edge + int((out & free[cut]).sum())
        share = lambda a, b: float(a.sum() / b.sum()) if b.any() else None                             # noqa: E731
        return {"fora_fim": share(end & ~rest, end), "fora_ponta": share(tip & ~rest, tip), "visivel": share(end & seen, end), "area_relativa": share(out, act | rest),
                "saliencia": edge / touch if touch else None, "celulas_fim": int(end.sum()), "fora": int((tip & ~rest).sum()), "ponta": int(tip.sum())}


def pixels_per_unit(view: View, point: np.ndarray, row: int) -> float:
    return float(np.linalg.norm(view.jacobian(point, row)) / math.sqrt(2))


class Stage:
    """O clipe, as partes e a forma de cada quadro pedido."""

    def __init__(self, clip: Clip):
        self.clip, self.parts = clip, find_parts(clip)
        self._shapes: dict[tuple[int, float], tuple] = {}

    def shape(self, row: int, scale: float = 1.0) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        key = (row, scale)
        if key not in self._shapes:
            if len(self._shapes) > 6:
                self._shapes.clear()
            if self.clip.mesh is None:
                self._shapes[key] = _capsules(self.clip, self.parts, row, scale)
            else:
                verts, tris, owner = self.clip.mesh(row)
                verts, tris = np.asarray(verts, float).reshape(-1, 3), np.asarray(tris, int).reshape(-1, 3)
                tris = tris[np.isfinite(verts).all(1)[tris].all(1)]
                if not len(tris):
                    raise Unreadable("a malha está vazia neste quadro")
                o = self.parts.of_bone[np.asarray(owner, int)[tris]]
                self._shapes[key] = verts, tris, np.where(o[:, 1] == o[:, 2], o[:, 1], o[:, 0])
        return self._shapes[key]

    def look(self, view: View, row: int, group: list[Piece] | None = None, grid: float | None = None, scale: float = 1.0, seen: bool = True) -> Look:
        """`seen=False` dispensa a profundidade: só o contorno, sem `visivel`."""
        verts, tris, part = self.shape(row, scale)
        pivot, grid = self.parts.root[row], grid or limit("grade")
        xy, depth, w = view.project(verts, row)
        middle, _, ahead = view.project(pivot, row)
        good = (w[tris] > 1e-6).all(1)
        if ahead <= 1e-6 or good.mean() < .95:
            raise Unreadable("a câmera está dentro ou atrás do personagem")
        cell = pixels_per_unit(view, pivot, row) * self.clip.size / grid
        spots, tris, part = (xy - middle) / cell, tris[good], part[good]
        used = spots[tris].reshape(-1, 2)
        lo, hi = np.floor(used.min(0)) - 2, np.ceil(used.max(0)) + 2
        whole = bool((hi - lo <= WINDOW).all())
        if not whole:                                                   # peça longe do corpo ou perto demais da lente: a máscara fica em volta de quem age
            mine = spots[tris[np.isin(part, group_ids(group)[2])]].reshape(-1, 2) if group else np.zeros((0, 2))
            center = np.round((mine.min(0) + mine.max(0)) / 2) if len(mine) else np.zeros(2)
            lo, hi = np.maximum(lo, center - WINDOW // 2), np.minimum(hi, center + WINDOW // 2)
        width, height = (max(1, int(v)) for v in hi - lo)
        full, near = raster(spots - lo, depth if seen else None, tris, part, self.parts.count, width, height)
        return Look(full, near, middle + lo * cell, cell, whole)

    def flat(self, rows: list[int]) -> bool:
        """Desenho de papel: em algum quadro a malha toda cabe em um plano, mesmo que ele se incline ou dobre em outros."""
        def thin(row: int) -> bool:
            try:
                verts, tris, _ = self.shape(row)
            except Unreadable:
                return False
            sides = np.sqrt(12 * np.maximum(np.linalg.eigvalsh(np.cov(verts[np.unique(tris)].T)), 0))
            return bool(0 < sides[2] and sides[0] <= limit("plano") * min(self.clip.size, sides[2]))         # corpo encolhido a quase nada não é papel
        return self.clip.mesh is not None and any(thin(r) for r in rows)


# ---------------------------------------------------------------- outras vistas

def _around(view: View, row: int, center: np.ndarray, axis: np.ndarray, degrees: float) -> View:
    a, (x, y, z) = math.radians(degrees), unit(np.asarray(axis, float))
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    m = np.eye(4)
    m[:3, :3] += math.sin(a) * k + (1 - math.cos(a)) * k @ k
    m[:3, 3] = center - m[:3, :3] @ center
    return View(view.at(row) @ m, view.width, view.height, view.fixed)


def orbit(view: View, row: int, center: np.ndarray, degrees: float) -> View:
    """Câmera girada em volta do personagem; positivo = anti-horário visto de cima, o mesmo que virar o personagem para o outro lado."""
    return _around(view, row, center, np.array([0, 0, 1.0]), -degrees)


def raised(view: View, row: int, center: np.ndarray, degrees: float) -> View:
    """Câmera levada para cima, em arco, em volta do personagem."""
    return _around(view, row, center, view.jacobian(center, row)[0], degrees)


def elevation(view: View, row: int) -> float:
    """Graus acima do horizonte de onde a câmera olha."""
    m = view.at(row)
    ahead = m[3, :3] if np.linalg.norm(m[3, :3]) > 1e-9 else m[2, :3]
    return math.degrees(math.asin(np.clip(-unit(ahead)[2], -1, 1)))


def lateral(view: View, row: int, paths: list[np.ndarray]) -> float | None:
    """Parte do caminho que aparece na tela: 1 = todo de lado, 0 = todo na direção da câmera. None quando não há caminho."""
    seen = real = 0.0
    for path in paths:
        for p, q in zip(path[:-1], path[1:]):
            j = view.jacobian((p + q) / 2, row)
            seen += np.linalg.norm(j @ (q - p)) / max(np.linalg.norm(j) / math.sqrt(2), 1e-12)
            real += np.linalg.norm(q - p)
    return float(seen / real) if real > 1e-12 else None


# ---------------------------------------------------------------- quem age, e quando

@dataclass
class Act:
    group: list[Piece]
    row: int                              # chegada ao auge
    end: int                              # até onde a pose fica
    since: int                            # de onde o gesto sai
    amount: float                         # quanto a ponta andou desde o começo do clipe, em corpos
    speed: float                          # corpos por segundo, no trecho até o auge
    others: list["Act"] = field(default_factory=list)        # as outras poses em que a mesma parte age


class Actors:
    def __init__(self, stage: Stage, poses: Poses, focus: Any = None):
        self.clip, self.parts, self.poses = stage.clip, stage.parts, poses
        clip, size = self.clip, self.clip.size
        self.local = lambda p: np.einsum("nij,nj->ni", poses.frame, p - self.parts.root) / size        # noqa: E731
        held = drawings(clip)
        self.rows, self.hold = held.rows, poses.step if held.stepped else 1      # quadros por desenho
        wanted = focus if focus is not None else clip.contract.get("foco", clip.contract.get("principal"))
        wanted = [wanted] if isinstance(wanted, str) else list(wanted or ())
        self.focus = self._named([*wanted, *(clip.roles[w] for w in wanted if w in clip.roles)])
        known = {*clip.names, *clip.chains, *clip.roles, "tronco", "corpo"}
        self.unknown = [str(w) for w in wanted if w not in known]
        self.whole = not self.focus and len(self.unknown) < len(wanted)          # a ação declarada é do tronco: nenhuma ponta responde por ela
        self.paths = [self.local(p.tip) for p in self.parts.pieces]
        self.seed = self._first(held.stepped)
        self.reasons: list[str] = []
        self.free = [] if self.focus or self.whole else [i for i, p in enumerate(self.parts.pieces) if self._can_act(p, self.paths[i])]

    def _named(self, wanted: list[str]) -> list[int]:
        """Partes citadas pelo nome da corrente, da peça ou de um osso delas."""
        return [i for i, p in enumerate(self.parts.pieces) if p.name in wanted or any(self.clip.names[b] in wanted for b in p.bones)]

    def _first(self, stepped: bool) -> int:
        """Linha de partida. Uma pose solta no primeiro quadro (T de referência), seguida de parada, não é o começo."""
        clip, paths = self.clip, [*self.paths, self.local(self.parts.head)]
        if stepped or clip.count < 5 or clip.fps < 20:
            return 0
        step = np.max([np.linalg.norm(np.diff(p[:4], axis=0), axis=1) for p in paths], axis=0)
        return 1 if step[0] > 2 * limit("acao") and step[1:].max() < .1 * step[0] else 0

    def _speeds(self, path: np.ndarray, a: int, b: int) -> np.ndarray:
        rows = self.chords(a, b)
        return np.linalg.norm(np.diff(path[rows], axis=0), axis=1) / np.diff(rows) * self.clip.fps

    def chords(self, a: int, b: int) -> np.ndarray:
        """Linhas de a até b, com pelo menos CHORD entre elas."""
        inside = self.rows[(self.rows > a) & (self.rows < b)]
        out = [a]
        for r in inside:
            if (r - out[-1]) / self.clip.fps >= CHORD - 1e-3 and (b - r) / self.clip.fps >= CHORD - 1e-3:
                out.append(int(r))
        return np.array(out + ([b] if b > a else []))

    def _can_act(self, piece: Piece, path: np.ndarray) -> bool:
        contract = self.clip.contract
        listed = lambda key: piece.name in contract.get(key, ()) or any(self.clip.names[b] in contract.get(key, ()) for b in piece.bones)     # noqa: E731
        if listed("ativas") or piece.paired:
            return not listed("passivas")
        if listed("passivas") or (self.parts.human and piece.name.startswith(_TRAILING[1:])):
            return False
        speed = self._speeds(path, 0, self.clip.count - 1)
        if len(speed) < 3 or speed.max() < 1e-9:
            return False
        if speed.max() < limit("balanco") * np.median(speed):
            self.reasons.append(f"{piece.name} balança o tempo todo: não foi tomada como a ação")
            return False
        return True

    def acting(self, row: int) -> tuple[int, ...] | None:
        """Quem age nesta pose; None quando é o corpo inteiro ou ninguém."""
        gone = lambda path: float(np.linalg.norm(path[row] - path[self.seed]))                          # noqa: E731
        if self.focus:
            return tuple(self.focus)
        pieces, small = self.parts.pieces, limit("acao")
        amount = {i: gone(self.paths[i]) for i in self.free}
        first = {i: a for i, a in amount.items() if pieces[i].paired or pieces[i].name in self.clip.contract.get("ativas", ())}
        pool = first if max(first.values(), default=0) >= small else amount       # capa, cauda e peça solta só agem quando nenhum membro age
        top = max(pool.values(), default=0)
        if top < small or gone(self.local(self.parts.head)) >= limit("ator") * top:
            return None
        act = tuple(i for i, a in pool.items() if a >= limit("ator") * top)
        if len(act) > 2 or (len(act) == 2 and all(pieces[i].kind == "perna" for i in act)):
            return None
        if len(act) == 2:
            a, b = (self.paths[i][row] - self.paths[i][self.seed] for i in act)
            across = self.local(pieces[act[0]].base)[row] - self.local(pieces[act[1]].base)[row] if pieces[act[0]].paired else np.zeros(3)
            across = unit(across)
            if (a - (a @ across) * across) @ (b - (b @ across) * across) <= 0:    # um vai e o outro volta: balanço de caminhada
                return None
        return act

    def _reach(self, q: np.ndarray, since: int, start: int, end: int) -> tuple[int, bool]:
        """Linha em que a ponta chega à pose, dentro do trecho dado, e se ela para ou vira ali, em vez de só passar."""
        rows, w = np.arange(max(since + 1, start), end + 1), max(self.hold, math.ceil((CHORD - 1e-3) * self.clip.fps))
        away = np.linalg.norm(q[rows] - q[since], axis=1)
        rows = rows[away >= .5 * away.max()]
        lo, hi = np.maximum(rows - w, since), np.minimum(rows + w, len(q) - 1)
        drift = np.linalg.norm(q[hi] - q[lo], axis=1) / (hi - lo) * self.clip.fps       # deslocamento líquido: numa virada, perto de zero
        fast = self._speeds(q, since, end).max(initial=0)
        k = int(np.argmax(drift <= drift.min() + .05 * fast))
        row = int(rows[k])
        while row - 1 > since and np.linalg.norm(q[row - 1] - q[rows[k]]) <= .01:       # a chegada, não o meio da pausa
            row -= 1
        return row, bool(drift[k] <= .5 * fast)

    def _arrivals(self) -> list[tuple[int, int, tuple[int, ...]]]:
        """(partida, chegada, quem) de cada pose onde uma parte age."""
        n, fps, out = self.clip.count, self.clip.fps, []
        lists, slack = [(self.poses.keys, None)], int(round(.08 * fps))
        known = set(self.poses.actors)
        for i in self.focus or self.free:
            piece = self.parts.pieces[i]
            if piece.kind == "solta" or not {self.clip.names[b] for b in piece.bones} <= known:
                lists.append((_keys(self.paths[i], fps)[0], i))
        for keys, owner in lists:
            since = self.seed
            for k, key in enumerate(keys):
                if key.row <= since or (key.kind == "ponta" and not self._stays(keys, key)):
                    continue
                act = self.acting(key.row)
                if act is None or (owner is not None and owner not in act):
                    since = key.row
                    continue
                last = keys[k + 1].row - 1 if k + 1 < len(keys) else n - 1
                row, stops = self._reach(np.concatenate([self.paths[i] for i in act], 1), since, key.start - slack, min(last, key.end + slack))
                if stops:
                    out.append((since, row, act))
                    since = max(key.row, row)
        return out

    def _stays(self, keys: list, key: Any) -> bool:
        """Clipe de ida só: a última pose conta se o começo e o fim forem segurados. Sem isto, voltar à guarda pareceria um gesto."""
        fps = self.clip.fps
        return key.row > keys[0].row and (keys[0].end - keys[0].start + 1) / fps >= .12 and (key.end - key.start + 1) / fps >= .25

    def find(self) -> list[Act]:
        if self.whole:
            self.reasons.append("a parte declarada é da massa do corpo: a silhueta dela não se mede sozinha")
            return []
        if self.poses.cycle and not self.focus:
            self.reasons.append("ciclo: nenhuma parte conta a ação sozinha")
            return []
        found: dict[tuple[int, ...], list[Act]] = {}
        for since, row, act in self._arrivals():
            q = np.concatenate([self.paths[i] for i in act], 1)
            still = np.flatnonzero(np.linalg.norm(q[since:row] - q[since], axis=1) <= .03)
            go = since + int(still[-1]) if len(still) else since
            stay = row
            while stay + 1 < self.clip.count and np.linalg.norm(q[stay + 1] - q[row]) <= .05:
                stay += 1
            amount = max(float(np.linalg.norm(self.paths[i][row] - self.paths[i][self.seed])) for i in act)
            speed = max(float(self._speeds(self.paths[i], go, row).max(initial=0)) for i in act)
            if amount >= limit("acao") or self.focus:
                found.setdefault(act, []).append(Act([self.parts.pieces[i] for i in act], row, stay, go, amount, speed))
        if self.focus and not found:
            q = np.concatenate([self.paths[i] for i in self.focus], 1)
            row = int(np.linalg.norm(q - q[self.seed], axis=1).argmax())
            found[tuple(self.focus)] = [Act([self.parts.pieces[i] for i in self.focus], row, row, self.seed, float(np.linalg.norm(q[row] - q[self.seed])), 0.0)]
        out = []
        # o auge é a pose a que se chega mais depressa: o golpe, e não a armada. Entre velocidades parecidas, a última: em 12 fps o golpe mede menos
        for acts in found.values():
            fast = max(a.speed for a in acts)
            top = max((a for a in acts if a.speed >= .75 * fast), key=lambda a: a.row)
            if all(p.kind == "solta" for p in top.group):
                last = min(float(np.linalg.norm(self.paths[i][-1] - self.paths[i][self.seed])) for i, p in enumerate(self.parts.pieces) if p in top.group)
                if limit("ator") * last > top.amount:                   # o que veio antes é a mão que a leva, não o voo
                    self.reasons.append(f"{spoken(top.group)[0]} ainda se afasta quando o clipe acaba: não há auge para julgar")
                    continue
            out.append(replace(top, others=[a for a in acts if a is not top]))
        return sorted(sorted(out, key=lambda a: -a.amount)[:3], key=lambda a: a.row)

    def paths_of(self, act: Act) -> list[np.ndarray]:
        """Caminho de cada ponta até o auge, com o corpo parado no lugar do auge."""
        rows = self.chords(act.since, act.row)
        paths = [p.tip[rows] - self.parts.root[rows] + self.parts.root[act.row] for p in act.group]
        far = sum(float(np.linalg.norm(np.diff(p, axis=0), axis=1).sum()) for p in paths)
        if far < .05 * self.clip.size:
            rows = self.chords(self.seed, act.row)
            paths = [p.tip[rows] - self.parts.root[rows] + self.parts.root[act.row] for p in act.group]
            far = sum(float(np.linalg.norm(np.diff(p, axis=0), axis=1).sum()) for p in paths)
        return paths if far >= .05 * self.clip.size else []


# ---------------------------------------------------------------- clareza e correções

def sweep(stage: Stage, view: View, act: Act, paths: list[np.ndarray], flat: bool = False) -> dict[str, Any] | None:
    """Clareza desta vista e das vizinhas, e o menor giro que mostra a ação. None quando a ponta quase não anda."""
    row, center = act.row, stage.parts.root[act.row]
    if not paths:
        return None
    up = elevation(view, row)
    turns = {0: view} if flat else {a: orbit(view, row, center, a) for a in TURNS}
    heights = {} if flat else {a: raised(view, row, center, a) for a in HEIGHTS if -30 <= up + a <= 90}

    def measure(v: View) -> tuple[float, float, float, dict[str, Any]]:
        r = stage.look(v, row, act.group, SWEEP, seen=False).read(act.group)
        return r["fora"], r["ponta"], lateral(v, row, paths) or 0.0, r

    rows = {("giro", a): measure(v) for a, v in turns.items()} | {("altura", a): measure(v) for a, v in heights.items()}
    most = max(r[1] for r in rows.values())
    if not most:
        return None
    clear = {k: math.sqrt(r[0] / most * min(r[2], 1)) for k, r in rows.items()}
    now, best = clear["giro", 0], max(clear.values())
    enough = limit("bom_o_bastante") * best
    ways = [k for k, c in clear.items() if c >= enough]
    way = min(ways, key=lambda k: (abs(k[1]), -round(clear[k], 3))) if ways else ("giro", 0)
    level = {a: clear["giro", a] for a in turns}
    turned = [k for k in ways if k[0] == "giro"]
    return {"agora": now, "melhor": best, "saida": list(way), "saida_clareza": clear[way], "lateral": rows["giro", 0][2], "maior_ponta": most,
            "giro_minimo": min(turned, key=lambda k: (abs(k[1]), -round(clear[k], 3)))[1] if turned else None,
            "pior_giro": min(level, key=level.get), "angulos_legiveis": float(np.mean([c >= .5 * best for c in level.values()])) if best > 0 else 0.0,
            "por_giro": [[a, c] for a, c in level.items()],
            "por_altura": [[a, clear["altura", a], rows["altura", a][3]["fora_fim"], rows["altura", a][3]["fora_ponta"]] for a in heights]}


def open_gesture(stage: Stage, view: View, act: Act, look: Look) -> dict[str, Any] | None:
    """Menor passo na tela que tira o fim do contorno, na mesma profundidade e ao alcance do membro. None: não cabe."""
    end, _, _, rest = look.split(act.group)
    ys, xs = np.nonzero(end)
    if not len(ys):
        return None
    j = view.jacobian(np.mean([p.tip[act.row] for p in act.group], axis=0), act.row)
    back, (height, width) = np.linalg.pinv(j), rest.shape
    grid = limit("grade")
    for d in range(0, int(.35 * grid) + 1, 2):
        for k in range(16):
            dx, dy = round(d * math.cos(k * math.pi / 8)), round(d * math.sin(k * math.pi / 8))
            x, y = xs + dx, ys + dy
            inside = (x >= 0) & (x < width) & (y >= 0) & (y < height)
            if not look.whole and not inside.all():
                continue
            if 1 - rest[y[inside], x[inside]].sum() / len(xs) < .80:
                continue
            move = back @ (np.array([dx, dy]) * look.cell)
            if all(p.kind == "solta" or np.linalg.norm(p.tip[act.row] + move - p.base[act.row]) <= 1.001 * p.reach for p in act.group):
                return {"mover": move, "corpos": float(np.linalg.norm(move) / stage.clip.size), "tela_px": [dx * look.cell, dy * look.cell]}
    return None


def _toward(dx: float, dy: float) -> str:
    big = max(abs(dx), abs(dy), 1e-9)
    words = [("para a direita" if dx > 0 else "para a esquerda") if abs(dx) > .4 * big else "", ("para baixo" if dy > 0 else "para cima") if abs(dy) > .4 * big else ""]
    return " e ".join(w for w in words if w) + " na tela"


# ---------------------------------------------------------------- enquadramento

def framing(stage: Stage, view: View) -> dict[str, Any]:
    """Tamanho na tela e corpo dentro do quadro, em todos os quadros, só pelos ossos."""
    clip, (w, h) = stage.clip, (view.width, view.height)
    m = np.broadcast_to(np.asarray(view.matrix, float), (clip.count, 4, 4))
    points = np.concatenate([clip.heads, clip.tails, stage.parts.root[:, None]], 1)
    q = np.einsum("nij,nbj->nbi", m[:, [0, 1, 3], :3], points) + m[:, None, [0, 1, 3], 3]
    safe = np.where(np.abs(q[..., 2:]) < 1e-9, 1e-9, q[..., 2:])
    xy = (q[..., :2] / safe * (1, -1) + 1) * (w / 2, h / 2)
    root, ahead = xy[:, -1], (q[..., 2] > 1e-6).all(1)
    inside = (q[:, -1, 2] > 1e-6) & ((root >= 0) & (root <= (w, h))).all(1)
    r = int(np.argmax(ahead))
    pad = .06 * clip.size * pixels_per_unit(view, stage.parts.root[r], r) if ahead.any() else 0.0          # a grossura do corpo, por alto
    wide, tall = (((np.ptp(xy[ahead, :-1, k], axis=1) + pad) / size).tolist() if ahead.any() else [] for k, size in ((0, w), (1, h)))
    three = lambda v: {"mediana": float(np.median(v)), "menor": min(v), "maior": max(v)} if v else None     # noqa: E731
    return {"altura_na_tela": three(tall), "largura_na_tela": three(wide), "corpo_no_quadro": float(np.mean(inside))}


def _frame_of(stage: Stage, view: View, act: Act, look: Look) -> dict[str, Any]:
    """Corte, margem e tamanho em pixels da parte que age, no auge."""
    clip, (w, h), edge = stage.clip, (view.width, view.height), limit("borda")
    end, tip, _, _ = look.split(act.group)
    spots, cells = look.pixels(tip), look.pixels(end)
    out = (spots < 0).any(1) | (spots > (w, h)).any(1)
    lo, hi = cells.min(0) - look.cell / 2, cells.max(0) + look.cell / 2
    gaps = {"da esquerda": lo[0] / w, "da direita": 1 - hi[0] / w, "de cima": lo[1] / h, "de baixo": 1 - hi[1] / h}
    side = min(gaps, key=gaps.get)
    move = {k: float((edge - g) * (w if k in ("da esquerda", "da direita") else h)) for k, g in gaps.items() if g < edge}
    for pair in (("da esquerda", "da direita"), ("de cima", "de baixo")):
        if set(pair) <= set(move):                                      # passa dos dois lados: mover não resolve
            move = {k: v for k, v in move.items() if k not in pair}
    away = np.maximum(np.abs(np.stack([lo, hi]) - (w / 2, h / 2)).max(0), 1e-9)
    spot = [[view.project(x, i) for i, x in enumerate(p.tip)] for p in act.group]
    track, behind = np.array([[s[0] for s in p] for p in spot]), np.array([[s[2] <= 1e-6 for s in p] for p in spot]).any(0)       # (pontas, N, 2) e (N,)
    off = behind | ((track < 0) | (track > (w, h))).any((0, 2))
    near = ((track < (edge * w, edge * h)) | (track > ((1 - edge) * w, (1 - edge) * h))).any((0, 2))

    def lasts(flag: np.ndarray) -> float:
        if not flag[act.row]:
            return 0.0
        a = b = act.row
        while a > 0 and flag[a - 1]:
            a -= 1
        while b < clip.count - 1 and flag[b + 1]:
            b += 1
        return (b - a + 1) / clip.fps

    def there(row: int) -> bool:
        """O corpo está em cena: a primeira junta de quem age, ou o centro do corpo no caso da peça solta."""
        spot, _, ahead = view.project(np.stack([stage.parts.root[row] if p.kind == "solta" else p.base[row] for p in act.group]), row)
        return bool(((ahead > 1e-6) & (spot >= 0).all(1) & (spot <= (w, h)).all(1)).all())

    thin = 4 * math.sqrt(max(np.linalg.eigvalsh(np.cov((cells / look.cell).T, bias=True) + np.eye(2) / 12)[0], 0)) * look.cell if len(cells) > 1 else look.cell
    return {"cortada": float(out.mean()), "margem": float(gaps[side]), "lado": side, "mover_px": max(move.values(), default=0.0), "mover": move,
            "escala": float(min(1, ((.5 - edge) * np.array([w, h]) / away).min())), "fora_s": lasts(off), "borda_s": lasts(near), "pausa_s": (act.end - act.row + 1) / clip.fps,
            "presente": there(act.row) and there(0) and not off.all(), "px_fim": float(thin)}


# ---------------------------------------------------------------- profundidade do corpo inteiro

def travel(stage: Stage, view: View) -> dict[str, Any] | None:
    """O corpo inteiro anda: quanto disso aparece e quanto a imagem cresce."""
    clip, root, size = stage.clip, stage.parts.root, stage.clip.size
    far = np.linalg.norm(root - root[0], axis=1)
    b = int(np.argmax(far >= .98 * far.max()))
    if far[b] < limit("corpo_anda") * size:
        return None
    if min(view.project(root[r], r)[2] for r in range(b + 1)) <= 1e-6:
        raise Unreadable("o corpo passa pela câmera ou fica atrás dela")
    rows = np.arange(b + 1)
    step = max(1, int(math.ceil((CHORD - 1e-3) * clip.fps)))
    rows = np.unique(np.r_[rows[::step][:-1] if b % step else rows[::step], b])
    k = pixels_per_unit(view, root[b], b)
    m0, m1 = view.at(0), view.at(b)
    lens = bool(np.linalg.norm(m1[3, :3]) > 1e-9)                       # com perspectiva
    if lens:
        eye = lambda m: -np.linalg.solve(m[[0, 1, 3], :3], m[[0, 1, 3], 3])                              # noqa: E731
        moved = np.linalg.norm(eye(m1) - eye(m0))
    else:
        moved = np.linalg.norm(view.project(root[0], b)[0] - view.project(root[0], 0)[0]) / k
    # membros que se mexem mostram que ele anda, mesmo que a imagem não cresça
    pose = 0.0 if clip.rigid else max(float(np.linalg.norm((p - root)[rows] - (p - root)[0], axis=1).max() / size)
                                      for p in [q.tip for q in stage.parts.pieces] + [stage.parts.head])
    away = float(m1[3 if lens else 2, :3] @ (root[b] - root[0])) > 0
    return {"desde": int(np.flatnonzero(far[:b] <= .02 * size)[-1]), "ate": b, "vai": "para longe da câmera" if away else "na direção da câmera", "perspectiva": lens, "distancia": float(far[b] / size), "lateral": lateral(view, b, [root[rows]]),
            "cresce": math.log(k / pixels_per_unit(view, root[0], 0)), "camera_anda": float(moved / far[b]), "membros_andam": pose}


# ---------------------------------------------------------------- a medida

def _json(x: Any) -> Any:
    if isinstance(x, dict):
        return {str(k): _json(v) for k, v in x.items()}
    if isinstance(x, (list, tuple, np.ndarray)):
        return [_json(v) for v in x]
    if isinstance(x, (bool, np.bool_)):
        return bool(x)
    if isinstance(x, (int, np.integer)):
        return int(x)
    if isinstance(x, (float, np.floating)):
        return round(float(x), 4) if math.isfinite(x) else None
    return x


def _when(clip: Clip, row: int) -> str:
    return f"quadro {clip.frame(row)}, {clip.second(row):.2f} s".replace(".", ",")


def _share(x: float) -> str:
    return f"só {100 * x:.0f}%" if x >= .005 else "nada"


def _turn_text(way: list[Any]) -> str:
    kind, angle = way
    if kind == "altura":
        return f"{'Suba' if angle > 0 else 'Desça'} a câmera {abs(angle)} graus em volta do personagem."
    hand, other = ("horário", "anti-horário") if angle > 0 else ("anti-horário", "horário")
    return f"Vire o personagem {abs(angle)} graus no sentido {hand}, visto de cima, ou leve a câmera {abs(angle)} graus no sentido {other}."


def _once(alerts: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Um alerta por assunto e por parte; os outros momentos ficam em `tambem`."""
    topic = lambda a: "quadro" if a["tipo"] in ("parte_ativa_cortada", "parte_ativa_na_borda") else a["tipo"] if a["tipo"] == "pequena_na_tela" else "silhueta"     # noqa: E731
    kept: list[dict[str, Any]] = []
    for a in sorted(alerts, key=lambda a: (a["nivel"] != "alerta", -a["px"] if topic(a) == "quadro" else 0)):
        same = next((b for b in kept if topic(a) == topic(b) and set(a["parte"].split(" + ")) & set(b["parte"].split(" + "))), None)
        if same is None:
            kept.append(a | {"tambem": []})
        elif a["segundo"] not in (same["segundo"], *same["tambem"]):
            same["tambem"].append(a["segundo"])
    for a in kept:
        if a["tambem"]:
            a["texto"] += " Também em " + ", ".join(f"{s:.2f} s".replace(".", ",") for s in sorted(a["tambem"])) + "."
    return sorted(kept, key=lambda a: a["quadro"])


def default_view(clip: Clip, poses: Poses) -> View:
    """Sem câmera: de frente para o personagem, sem perspectiva. Serve só para os números."""
    side = np.median(poses.frame[:, 0], axis=0)
    ahead = -np.cross(side, (0, 0, 1.0)) if pairs(clip) else np.array([0, 1.0, 0])
    middle = (clip.heads.reshape(-1, 3).min(0) + clip.heads.reshape(-1, 3).max(0)) / 2
    return ortho(ahead, middle, 2 * max(clip.size, float(np.ptp(clip.heads, axis=(0, 1)).max())))


def _spread_rows(poses: Poses, clip: Clip, musts: list[int], most: int = 4) -> list[int]:
    """Até quatro poses bem diferentes para medir o contorno inteiro."""
    rows = [k.row for k in poses.keys]
    if not rows:
        return sorted(set(np.linspace(0, clip.count - 1, most).round().astype(int).tolist()) | set(musts))
    picked = list(dict.fromkeys(musts)) or [rows[0]]
    while len(picked) < most:
        gap = [min(float(np.linalg.norm(poses.vector[r] - poses.vector[p])) for p in picked) for r in rows]
        if max(gap) < .05:
            break
        picked.append(rows[int(np.argmax(gap))])
    return sorted(picked)


def _outline(stage: Stage, view: View, row: int) -> dict[str, Any]:
    look = stage.look(view, row)
    every, pieces = look.full.any(0), [p for p in stage.parts.pieces if p.kind != "solta"]
    reads = [look.read([p]) for p in pieces]
    total = sum(r["ponta"] for r in reads)
    solid = solidity(every)
    return {"quadro": stage.clip.frame(row), "segundo": stage.clip.second(row), "solidez": solid, "abertura": 1 - solid, "comprimento": outline_length(every) / limit("grade"),
            "partes_legiveis": float(np.mean([(r["fora_ponta"] or 0) >= .5 for r in reads])) if reads else None,
            "massa": 1 - sum(r["fora"] for r in reads) / total if total else None}


def _cover(stage: Stage, look: Look, group: list[Piece], seen: bool) -> str:
    """O que está em cima do fim da parte que age: o corpo ou outra parte. `seen`: conta só o que fica na frente dela."""
    end, _, every = group_ids(group)
    mask = look.full[end].any(0)
    size = lambda ids: int((np.isin(look.near, ids) if seen else look.full[ids].any(0))[mask].sum())     # noqa: E731
    others = {id(p): size(sorted(set(p.ids) - {BODY, *every})) for p in stage.parts.pieces if p not in group}
    top = max((p for p in stage.parts.pieces if p not in group), key=lambda p: others[id(p)], default=None)
    if top is None or others[id(top)] <= size([BODY, HEAD]):
        return "o corpo"
    label = top.name.replace("Chain_", "").replace("Secondary_", "")
    return {"braco": f"o braço {_side(top.name, 'o')}", "perna": f"a perna {_side(top.name, 'a')}", "solta": f"a peça {label}"}.get(top.kind, "a cauda" if label == "Tail" else f"a parte {label}")


def _cropped(clip: Clip, act: Act, frame: dict[str, Any], part: str) -> list[dict[str, Any]]:
    """A ação sai da tela, ou encosta na borda."""
    of, when, side = spoken(act.group)[1], _when(clip, act.row), frame["lado"]
    cut, shrink = 100 * frame["cortada"], f"eduza o personagem na tela para {math.floor(100 * frame['escala'])}%."
    pan = " e ".join(f"{math.ceil(px)} px para o lado da borda {k}" for k, px in sorted(frame["mover"].items(), key=lambda m: -m[1]))
    fix = f"Mova a câmera {pan}, ou r{shrink}" if pan else f"R{shrink}"
    lasts = lambda s: max(s, 1 / clip.fps) >= min(limit("dura"), frame["pausa_s"]) - 1e-9                                    # noqa: E731
    if not frame["presente"]:
        return []
    if frame["cortada"] >= limit("cortada"):
        return [alert(clip, "parte_ativa_cortada", act.row, f"A ação ({when}) acontece fora da tela: {cut:.0f}% {of} passa da borda {side}.",
                      fix, frame["cortada"], act.end, part,
                      px=round(frame["mover_px"], 1))] if lasts(frame["fora_s"]) else []
    if frame["margem"] < limit("borda") and lasts(frame["borda_s"]):
        touch = f"passa da borda {side} ({cut:.0f}% cortado)" if cut >= 1 else f"encosta na borda {side}"
        return [alert(clip, "parte_ativa_na_borda", act.row, f"Na ação ({when}) o contorno {of} {touch}.", fix,
                      frame["margem"], act.end, part, "aviso", px=round(frame["mover_px"], 1))]
    return []


def _judge(stage: Stage, view: View, act: Act, paths: list[np.ndarray], flat: bool, fixed: bool) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Leitura, clareza e quadro de quem age, no auge."""
    clip, row = stage.clip, act.row
    look = stage.look(view, row, act.group)
    read = look.read(act.group)
    name, of = spoken(act.group)
    part = " + ".join(p.name for p in act.group)
    out: dict[str, Any] = {"partes": [p.name for p in act.group], "linha": row, "quadro": clip.frame(row), "ate": clip.frame(act.end), "segundo": clip.second(row), "andou": act.amount,
                           "velocidade": act.speed, "leitura": {k: v for k, v in read.items() if k not in ("fora", "ponta")}}
    if read["celulas_fim"] < SMALL:
        return out | {"nota": "a parte é pequena demais, ou está fora do alcance da máscara: silhueta não julgada"}, []
    clear = sweep(stage, view, act, paths, flat)
    out["clareza"] = clear
    if fixed:
        out["quadro_da_camera"] = frame = _frame_of(stage, view, act, look)
        out["leitura_px"] = "não se detecta" if frame["px_fim"] < limit("detecta") else "visível, não reconhecível" if frame["px_fim"] < limit("reconhece") else "reconhecível"
    hidden = lambda r: r["visivel"] < limit("visivel") and r["fora_fim"] < limit("fora_fim")             # noqa: E731
    massed = lambda r: r["fora_fim"] < limit("fora_fim") and r["fora_ponta"] < limit("fora_ponta")       # noqa: E731
    better = clear is not None and clear["melhor"] >= max(limit("clareza_outra"), 2 * clear["agora"])
    unclear = better and clear["agora"] < limit("clareza")
    if clip.mesh is None and (hidden(read) or massed(read) or unclear):   # sem malha a grossura é um palpite: só vale o que resiste a mais ou menos 30%
        both = [stage.look(view, row, act.group, scale=s).read(act.group) for s in (.7, 1.3)]
        sure = {"oculta": all(hidden(r) for r in both), "massa": all(massed(r) for r in both),
                "angulo": all(math.sqrt((r["fora_ponta"] or 0) * min(r["ponta"] / (clear["maior_ponta"] * (limit("grade") / SWEEP) ** 2 * s), 1) * min(clear["lateral"], 1))
                              < limit("clareza") for r, s in zip(both, (.7, 1.3)))} if clear else {"oculta": all(hidden(r) for r in both), "massa": all(massed(r) for r in both)}
    else:
        sure = {"oculta": True, "massa": True, "angulo": True}
    if not fixed:
        return out, []
    alerts, turn = [], _turn_text(clear["saida"]) if better else ""

    def warn(kind: str, value: float, text: str, fix: str, level: str = "alerta", **more) -> None:
        alerts.append(alert(clip, kind, row, text, fix, value, act.end, part, level, **_json(more)))

    def opening(cover: str) -> tuple[str, dict[str, Any]]:
        step = open_gesture(stage, view, act, look)
        if step is None:
            return "Abrir o gesto não basta neste alcance: mude a pose" + ("." if flat else " ou a câmera."), {}
        far = f"{100 * step['corpos']:.0f}% do tamanho do corpo {_toward(*step['tela_px'])}"
        return f"Afaste {name} d{cover}: {far}. Se ficar junto é a história, mantenha a pose.", {"mover": step["mover"], "mover_corpos": step["corpos"], "mover_px": step["tela_px"]}

    if hidden(read) and sure["oculta"]:
        cover = _cover(stage, look, act.group, True)
        fix, more = (turn, {"giro": clear["saida"]}) if better else opening(cover)
        warn("parte_ativa_oculta", read["visivel"], f"No auge da ação ({_when(clip, row)}) {cover} cobre {name}: {_share(read['visivel'])} aparece para a câmera.", fix, **more)
    elif unclear and sure["angulo"]:
        why = "ela vai na direção da câmera" if clear["lateral"] < limit("profundidade") else "deste lado ela fica dentro da massa do corpo"
        if clear["lateral"] >= limit("profundidade") and (read["fora_ponta"] or 0) >= limit("fora_ponta"):
            why = "o gesto aponta para a câmera e fica curto na tela"
        warn("outro_angulo_mais_claro", clear["agora"], f"Deste ângulo quase não se vê a ação {of} ({_when(clip, row)}): {why}.", turn, giro=clear["saida"], clareza=clear["melhor"])
    elif massed(read) and sure["massa"]:
        fix, more = opening(_cover(stage, look, act.group, False))
        warn("parte_ativa_na_massa", read["fora_fim"], f"No auge da ação ({_when(clip, row)}) a silhueta não mostra {name}: {_share(read['fora_fim'])} passa do contorno do corpo.",
             fix, "aviso" if read["visivel"] >= limit("mostra") else "alerta", **more)
    elif hidden(read) or massed(read) or unclear:                                                       # calar aqui passaria por "está bom"
        out["duvida"] = f"{_when(clip, row)}: {name} quase não aparece, mas depende da grossura do corpo, que sem malha é um palpite: olhe a imagem, ou meça com a malha"
    alerts += _cropped(clip, act, frame, part)
    if frame["px_fim"] < limit("detecta"):
        tiny, near = (f"{x:.1f}".replace(".", ",") for x in (frame["px_fim"], limit("detecta") / frame["px_fim"]))
        warn("pequena_na_tela", frame["px_fim"], f"No auge da ação ({_when(clip, row)}) o tamanho {of} é de {tiny} px: nesta resolução não se percebe.",
             f"Aproxime a câmera {near} vezes, ou faça um gesto maior.")
    return out, alerts


def analyze(clip: Clip, poses: Poses | None = None, view: View | None = None, foco: Any = None) -> dict[str, Any]:
    """`view`: outra câmera no lugar da do clipe. `foco`: quem age (corrente, osso ou peça), se a busca não deve decidir."""
    poses = poses or find_poses(clip)
    view = view or clip.view
    fixed = view is not None and view.fixed
    skipped: dict[str, str] = {}
    if not fixed:
        why = "a câmera é livre" if view is not None else "o clipe não tem câmera"
        skipped["alertas_de_camera"] = f"{why}: só os números e o pior ângulo"
        skipped["enquadramento"] = why
    stage, free = Stage(clip), view is not None
    view = view or default_view(clip, poses)
    data: dict[str, Any] = {"vista": "da cena" if fixed else "livre" if free else "de frente, inventada", "malha": clip.mesh is not None}
    alerts: list[dict[str, Any]] = []
    try:
        if not np.isfinite(view.track(stage.parts.root)).all():
            raise Unreadable("a câmera não projeta o personagem")
    except (Unreadable, FloatingPointError) as bad:
        return {"medidas": _json(data), "alertas": [], "nao_avaliado": {**skipped, "silhueta": str(bad)}, "intencionais": []}

    acts: list[Act] = []
    if clip.rigid:
        skipped["parte_ativa"] = "objeto único: não há parte que aja sobre um corpo"
    elif clip.count < 4:
        skipped["parte_ativa"] = "clipe curto demais"
    else:
        actors = Actors(stage, poses, foco)
        acts = actors.find()
        if actors.unknown:
            skipped["foco"] = f"não há parte com o nome {', '.join(actors.unknown)}" + ("" if actors.focus or actors.whole else ": a busca decidiu quem age")
        if not acts:
            skipped["parte_ativa"] = "; ".join(dict.fromkeys(actors.reasons)) or "nenhuma parte age sozinha: o corpo inteiro se move, ou quase nada se move"
    rows = _spread_rows(poses, clip, [a.row for a in acts])
    flat = not clip.rigid and stage.flat([0, *rows])
    if flat:
        skipped["outro_angulo"] = "personagem plano: girar não mostra mais nada"
    data["atores"], data["contorno"] = [], []
    for act in acts:
        try:
            found, raised_alerts = _judge(stage, view, act, actors.paths_of(act), flat, fixed)
        except Unreadable as bad:
            skipped["silhueta " + "+".join(p.name for p in act.group)] = str(bad)
            continue
        data["atores"].append(found)
        alerts += raised_alerts
        if "duvida" in found:
            skipped["silhueta " + "+".join(found["partes"])] = found["duvida"]
        for other in act.others if fixed else ():                       # sair da tela conta em qualquer pose da ação; a silhueta, só no auge
            try:
                look = stage.look(view, other.row, other.group, seen=False)
            except Unreadable:
                continue
            if look.read(other.group)["celulas_fim"] >= SMALL:
                alerts += _cropped(clip, other, _frame_of(stage, view, other, look), " + ".join(p.name for p in other.group))
    alerts = _once(alerts)
    if clip.rigid and clip.mesh is None:
        skipped["contorno"] = "objeto único sem malha"
    else:
        try:
            data["contorno"] = [_outline(stage, view, r) for r in rows]
        except Unreadable as bad:
            skipped["contorno"] = str(bad)
        if clip.mesh is None:
            data["aproximado"] = "sem malha: a grossura do corpo é um palpite"
    if fixed:
        data["enquadramento"] = framing(stage, view)
    try:
        data["corpo"] = body = travel(stage, view)
    except Unreadable as bad:
        data["corpo"], body, skipped["profundidade"] = None, None, str(bad)
    if body and body["lateral"] < limit("profundidade") and abs(body["cresce"]) < .02 and body["camera_anda"] < .5:
        body["nota"] = f"o avanço é {body['vai']} e a imagem não muda de tamanho: só os membros mostram que ele anda"
    if body and fixed and body["lateral"] < limit("profundidade") and abs(body["cresce"]) < limit("cresce") and body["camera_anda"] < .5 and body["membros_andam"] < limit("acao"):
        side = next((a for a in sorted(TURNS, key=lambda a: (abs(a), -a)) if (lateral(orbit(view, body["ate"], stage.parts.root[body["ate"]], a), body["ate"],
                                                                                 [stage.parts.root[[0, body["ate"]]]]) or 0) >= .5), None)
        turn = f", leve a câmera {abs(side)} graus em volta" if side and not flat else ""
        grow = "aproxime a câmera e abra a lente, até o tamanho na tela mudar mais de 25%" if body["perspectiva"] else "use uma câmera com perspectiva: nesta o tamanho nunca muda"
        alerts.append(alert(clip, "acao_na_profundidade", body["desde"], f"Anda {body['distancia']:.1f} corpos {body['vai']}".replace(".", ",") +
                            f" e quase não muda de tamanho ({round(100 * (math.exp(body['cresce']) - 1)) + 0:+d}%): parece que não sai do lugar.",
                            f"Curve o caminho para o lado{turn}, ou {grow}.", body["lateral"], body["ate"], "corpo", cresce=round(body["cresce"], 4)))
    return {"medidas": _json(data), "alertas": alerts, "nao_avaliado": skipped, "intencionais": []}


# ---------------------------------------------------------------- imagem para a página de revisão

def mask_png(clip: Clip, row: int | None = None, parts: Any = None, view: View | None = None, height: int = 540, poses: Poses | None = None) -> np.ndarray:
    """(h, w, 3) uint8: o quadro da câmera com a silhueta cinza; de quem age, verde fora do contorno do corpo, vermelho dentro, vermelho escuro coberto.

    Sem `row` e `parts`, o auge da primeira parte que age. Sem ninguém agindo, só a silhueta.
    """
    poses, view = poses or find_poses(clip), view or clip.view
    view, stage = view or default_view(clip, poses), Stage(clip)
    group: list[Piece] = []
    if not clip.rigid:
        actors = Actors(stage, poses, parts)
        if parts is None and clip.count >= 4:
            acts = actors.find()
            act = min(acts, key=lambda a: abs(a.row - row)) if acts and row is not None else acts[0] if acts else None
            group, row = (act.group, act.row if row is None else row) if act else ([], row)
        elif parts is not None:
            group = [stage.parts.pieces[i] for i in actors.focus]
    row = clip.count // 2 if row is None else row
    verts, tris, part = stage.shape(row)
    xy, depth, w = view.project(verts, row)
    good = (w[tris] > 1e-6).all(1)
    scale = height / view.height
    width, edge = max(1, round(view.width * scale)), max(4, height // 30)
    full, near = raster(xy * scale + edge, depth, tris[good], part[good], stage.parts.count, width + 2 * edge, height + 2 * edge)
    image = np.full((*near.shape, 3), 245, np.uint8)
    image[:edge], image[-edge:], image[:, :edge], image[:, -edge:] = (200,) * 3, (200,) * 3, (200,) * 3, (200,) * 3
    image[full.any(0)] = (70, 72, 78)
    if group:
        every = group_ids(group)[2]
        act, rest, seen = full[every].any(0), np.delete(full, every, 0).any(0), np.isin(near, every)
        image[act & rest & ~seen], image[act & rest & seen], image[act & ~rest] = (120, 20, 25), (225, 60, 50), (60, 170, 80)
    line = (20, 20, 20)
    image[edge - 1, edge - 1:-edge + 1], image[-edge, edge - 1:-edge + 1], image[edge - 1:-edge + 1, edge - 1], image[edge - 1:-edge + 1, -edge] = line, line, line, line
    return image
