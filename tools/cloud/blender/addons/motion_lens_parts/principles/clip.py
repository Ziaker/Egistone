"""O movimento no formato que as medidas de princípios usam: ossos no mundo, em tamanhos do corpo e em segundos. Só NumPy."""
from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass, field
from typing import Any

import numpy as np

EPS = 1e-12
Mesh = Callable[[int], tuple[np.ndarray, np.ndarray, np.ndarray]]     # linha -> vértices (V, 3), triângulos (T, 3), osso de cada vértice (V,)


def unit(v: np.ndarray) -> np.ndarray:
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), EPS)


@dataclass
class View:
    """Uma câmera: matriz do mundo ao recorte, uma só ou uma por quadro, e a resolução de entrega em pixels."""
    matrix: np.ndarray                    # (4, 4) ou (N, 4, 4)
    width: float
    height: float
    fixed: bool = True                    # False: câmera de jogo livre ou vista inventada; não se cobra enquadramento nem ângulo

    def at(self, row: int) -> np.ndarray:
        m = np.asarray(self.matrix, float)
        return m if m.ndim == 2 else m[row]

    def project(self, points: np.ndarray, row: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        """Pontos (..., 3) -> pixels (..., 2), profundidade (menor = mais perto) e `w` (<= 0 está atrás da câmera)."""
        m = self.at(row)
        q = np.asarray(points, float) @ m[:, :3].T + m[:, 3]
        w = q[..., 3]
        ndc = q[..., :3] / np.where(np.abs(w) < 1e-9, 1e-9, w)[..., None]
        return np.stack([(ndc[..., 0] + 1) * self.width / 2, (1 - ndc[..., 1]) * self.height / 2], -1), ndc[..., 2], w

    def jacobian(self, point: np.ndarray, row: int) -> np.ndarray:
        """(2, 3): quantos pixels o ponto anda por unidade do mundo em cada eixo."""
        m = self.at(row)
        q = m[:, :3] @ np.asarray(point, float) + m[:, 3]
        q[3] = q[3] if abs(q[3]) > 1e-12 else np.nan                    # no plano da câmera não há pixel
        x, y = q[0] / q[3], q[1] / q[3]
        return np.stack([(m[0, :3] - x * m[3, :3]) * self.width / 2, -(m[1, :3] - y * m[3, :3]) * self.height / 2]) / q[3]

    def track(self, path: np.ndarray) -> np.ndarray:
        """Caminho (N, 3) visto quadro a quadro, em pixels (N, 2)."""
        return np.stack([self.project(p, i)[0] for i, p in enumerate(path)])


def ortho(direction: Any = (0, 1, 0), center: Any = (0, 0, 0), span: float = 2.0, width: float = 1000, height: float = 1000, fixed: bool = False) -> View:
    """Vista ortogonal que olha na direção dada; `span` = altura do mundo que cabe na tela."""
    ahead = unit(np.asarray(direction, float))
    side = np.cross(ahead, (0, 0, 1.0))
    side = np.array([1.0, 0, 0]) if np.linalg.norm(side) < 1e-6 else unit(side)
    up = np.cross(side, ahead)
    k = 2.0 / span
    rows = np.stack([side * k * height / width, up * k, ahead * k * .01])
    m = np.eye(4)
    m[:3, :3], m[:3, 3] = rows, -rows @ np.asarray(center, float)
    return View(m, width, height, fixed)


@dataclass
class Clip:
    fps: float
    names: list[str]
    parents: list[int]                    # -1 = sem pai
    heads: np.ndarray                     # (N, B, 3) no mundo
    tails: np.ndarray                     # (N, B, 3)
    turns: np.ndarray | None = None       # (N, B, 3, 3) rotação no mundo
    chains: dict[str, tuple[str, ...]] = field(default_factory=dict)     # da base à ponta
    roles: dict[str, str] = field(default_factory=dict)                  # papel -> osso
    first: int = 0                        # quadro da cena na linha 0
    view: View | None = None
    mesh: Mesh | None = None
    size: float = 0.0                     # tamanho do corpo; 0 = calcula
    name: str = ""
    # o que o criador declara: {"ciclo", "mecanico", "acao", "vivo", "pose", "simetrico", "principal", "secundaria", "corrente_principal",
    #  "passivas", "ativas", "rigidas", "poses_chave": [quadros da cena], "foco", "contatos": [segundos do clipe], "chao": z, "pares": [[esquerda, direita]],
    #  "pausas": True ou [[segundo, segundo]], "acento", "trilhos"}
    contract: dict[str, Any] = field(default_factory=dict)

    def __post_init__(self) -> None:
        self.heads, self.tails = np.asarray(self.heads, float), np.asarray(self.tails, float)
        if self.heads.ndim != 3 or self.heads.shape != self.tails.shape or self.heads.shape[1] != len(self.names):
            raise ValueError("heads e tails precisam ser (quadros, ossos, 3), com um nome por osso")
        if not (np.isfinite(self.heads).all() and np.isfinite(self.tails).all()):
            raise ValueError("ha posicao invalida (NaN ou infinito) no clipe")
        if not self.fps > 0:
            raise ValueError("fps precisa ser maior que zero")
        self.chains = {k: tuple(b for b in v if b in self.names) for k, v in self.chains.items()}
        self.chains = {k: v for k, v in self.chains.items() if v}
        self.size = float(self.size or body_size(self))

    @property
    def count(self) -> int:
        return len(self.heads)

    @property
    def rigid(self) -> bool:
        """Um objeto só, sem partes."""
        return len(self.names) == 1

    @property
    def times(self) -> np.ndarray:
        return np.arange(self.count) / self.fps

    @property
    def cycle(self) -> bool | None:
        return self.contract.get("ciclo")

    def index(self, bone: str) -> int:
        return self.names.index(bone)

    def head(self, bone: str) -> np.ndarray:
        return self.heads[:, self.index(bone)]

    def tail(self, bone: str) -> np.ndarray:
        return self.tails[:, self.index(bone)]

    def role(self, name: str) -> str | None:
        """Osso de um papel (Hips, Head, LeftHand...), pelo mapa ou pelo próprio nome."""
        bone = self.roles.get(name, name)
        return bone if bone in self.names else None

    def points(self) -> np.ndarray:
        """(N, 2B, 3) cabeças e pontas; no objeto rígido, o centro e três pontos presos a ele, para o giro contar."""
        if self.rigid and self.turns is not None:
            arms = self.turns[:, 0].transpose(0, 2, 1) * self.size / 2
            return np.concatenate([self.heads, self.heads + arms], 1)
        return np.concatenate([self.heads, self.tails], 1)

    def second(self, row: float) -> float:
        return round(float(row) / self.fps, 3)

    def frame(self, row: float) -> int:
        return int(np.floor(float(row) + .5)) + self.first

    def slice(self, a: int, b: int) -> "Clip":
        """Linhas de a até b, b incluído."""
        rows = slice(a, b + 1)
        view, mesh = self.view, self.mesh
        if view is not None and np.ndim(view.matrix) == 3:
            view = View(view.matrix[rows], view.width, view.height, view.fixed)
        contract, late = dict(self.contract), a / self.fps             # o que é dito em segundos conta do novo começo
        if contract.get("contatos"):
            contract["contatos"] = [float(t) - late for t in np.atleast_1d(contract["contatos"])]
        if isinstance(contract.get("pausas"), (list, tuple)):
            contract["pausas"] = (np.reshape(contract["pausas"], (-1, 2)) - late).tolist()
        return Clip(self.fps, self.names, self.parents, self.heads[rows], self.tails[rows], None if self.turns is None else self.turns[rows], self.chains,
                    self.roles, self.first + a, view, None if mesh is None else lambda i: mesh(i + a), self.size, self.name, contract)


def rigid(path: Any, fps: float, turns: Any = None, size: float = 1.0, **more) -> Clip:
    """Clipe de um objeto só: o caminho do centro (N, 3), a rotação (N, 3, 3) e o maior lado."""
    path = np.asarray(path, float)
    turns = np.broadcast_to(np.eye(3), (len(path), 3, 3)) if turns is None else np.asarray(turns, float)
    return Clip(fps, ["Objeto"], [-1], path[:, None], (path + turns[:, :, 2] * size / 2)[:, None], turns[:, None], size=size, **more)


def from_joints(data: dict[str, Any], **more) -> Clip:
    """Do dicionário {fps, names, parents, heads, tails, turns} do boneco de testes."""
    return Clip(data["fps"], list(data["names"]), list(data["parents"]), data["heads"], data["tails"], data.get("turns"), **more)


def body_size(clip: Clip) -> float:
    """0,8 do maior caminho de ponta a ponta pela árvore de ossos: numa pessoa, perto da altura. Não muda com a pose nem com o tempo parado."""
    length = np.median(np.linalg.norm(clip.tails - clip.heads, axis=2), axis=0)
    kids: dict[int, list[int]] = {}
    for b, p in enumerate(clip.parents):
        kids.setdefault(p, []).append(b)
    order = [b for b in kids.get(-1, [])]
    for b in order:
        order += kids.get(b, [])
    deep, best = np.zeros(len(length)), 0.0
    for b in reversed(order):
        reach = sorted([length[b], *(deep[c] + np.median(np.linalg.norm(clip.heads[:, c] - clip.heads[:, b], axis=1)) for c in kids.get(b, []))])
        deep[b] = reach[-1]
        best = max(best, reach[-1] + (reach[-2] if len(reach) > 2 else 0.0))     # duas pontas diferentes, ou a raiz e uma ponta
    return max(.8 * best, 1e-9)


# ---------------------------------------------------------------- desenho segurado (on 2s, 3s, blocking)

@dataclass
class Drawings:
    """Quantos desenhos por segundo o clipe tem de verdade."""
    stepped: bool
    per_second: float
    repeated: np.ndarray                  # (N-1,) o quadro seguinte é cópia deste
    alone: np.ndarray                     # (N-1,) mudança cercada de cópias
    rows: np.ndarray                      # primeira linha de cada desenho, ou todas

    def around(self, a: int, b: int, reach: int) -> bool:
        """O trecho em volta de [a, b] é de desenhos segurados?"""
        near = np.r_[np.arange(max(0, a - reach), a), np.arange(b, min(len(self.repeated), b + reach))].astype(int)
        changed = int((~self.repeated[near]).sum())
        return changed >= 2 and self.alone[near].sum() >= .7 * changed


def drawings(clip: Clip) -> Drawings:
    x = clip.points()
    n = len(x)
    if n < 2:
        return Drawings(False, clip.fps, np.zeros(0, bool), np.zeros(0, bool), np.arange(n))
    step = np.linalg.norm(np.diff(x, axis=0), axis=2).max(1)
    repeated = step <= max(2e-6 * clip.size, 5e-7 * np.abs(x).max())
    pad = np.r_[True, repeated, True]
    alone = ~repeated & pad[:-2] & pad[2:]
    changes = int((~repeated).sum())
    stepped = changes >= 3 and alone.sum() >= .7 * changes and repeated.sum() >= .7 * changes
    rows = np.r_[0, np.flatnonzero(~repeated) + 1] if stepped else np.arange(n)
    gaps = np.diff(np.flatnonzero(~repeated))
    gaps = gaps[gaps <= max(2, .25 * clip.fps)]
    return Drawings(bool(stepped), clip.fps / float(np.median(gaps)) if stepped and len(gaps) else clip.fps, repeated, alone, rows)


# ---------------------------------------------------------------- filtros e alertas

def smooth(x: np.ndarray, sigma: float, odd: bool = True) -> np.ndarray:
    """Gaussiana ao longo do tempo, `sigma` em quadros. `odd`: reflexão ímpar nas pontas, que mantém a tangente."""
    x = np.asarray(x, float)
    if sigma < .3 or len(x) < 3:
        return x.copy()
    r = int(np.ceil(4 * sigma))
    g = np.exp(-.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    n, i = len(x), np.arange(-r, len(x) + r)
    back = np.abs(np.mod(i, 2 * (n - 1)))
    back = np.where(back >= n, 2 * (n - 1) - back, back)
    pad = x[back]
    if odd:
        pad[i < 0] = 2 * x[0] - pad[i < 0]
        pad[i >= n] = 2 * x[-1] - pad[i >= n]
    flat = pad.reshape(len(pad), -1)
    return np.stack([np.convolve(c, g / g.sum(), "valid") for c in flat.T], 1).reshape(x.shape)


def alert(clip: Clip, kind: str, row: float, text: str, fix: str, value: float | None = None, until: float | None = None, part: str = "", level: str = "alerta",
          **more) -> dict[str, Any]:
    """`level`: "alerta" pesa; "aviso" é informação, não pesa. `more` leva dados próprios da medida."""
    return {"tipo": kind, "nivel": level, "quadro": clip.frame(row), "ate": clip.frame(row if until is None else until), "segundo": clip.second(row), "parte": part,
            "valor": None if value is None else round(float(value), 4), "texto": text, "corrigir": fix, **more}
