"""Linha de ação, contraste entre poses-chave e membros espelhados.

A curva da linha é dita em graus do arco equivalente: 0 é reta, 60 é um arco de 60 graus. Os limites sem fonte saíram dos bonecos de teste.

Contrato, além das chaves de clip.py:
  pares        [[corrente esquerda, corrente direita], ...]
  simetrico    True; ou lista com correntes, pares de correntes ou {"inicio": quadro, "fim": quadro, "pares": [...]} (sem "pares", vale para todos)
  poses_chave  quadros da cena, ou {"quadro": n, "segura": True} quando a pose só segura a anterior
"""
from __future__ import annotations

import re
from typing import Any

import numpy as np

from .clip import EPS, Clip, alert, drawings, unit
from .poses import Key, Poses, _vector, degrees, find_poses, main_chain, pairs

LIMITS: dict[str, tuple[float, str, str]] = {
    "reta": (10.0, "graus de arco", "abaixo disto o corpo le como reto; a pessoa em pe, neutra, mede perto de 5"),
    "vertical": (5.0, "graus", "abaixo disto o corpo le como em pe; uma caminhada inclina de 9 a 18"),
    "segura": (0.15, "s", "largura do filtro de poses em Staggered Poses (2008); mais curta que isto a pose nao e julgada"),
    "neutro": (10.0, "graus", "mais perto que isto da primeira ou da ultima pose e guarda, e nao extremo"),
    "acao_min": (20.0, "graus", "sem duas poses a esta distancia nada grande acontece"),
    "deitada": (45.0, "graus", "corpo mais inclinado que isto esta deitado ou e quadrupede: a linha nao se julga pela vertical"),
    "sobe": (1.0, "corpos/s", "subida ou queda que explica um corpo reto e em pe"),
    "timida_pose": (20.0, "graus", "um soco a 25% da forca mede 16; levantar um braco so mede 27"),
    "timida_silhueta": (0.07, "fracao", "um soco a 25% da forca mede 0,06; levantar um braco so mede 0,09"),
    "repetida_pose": (8.0, "graus", "virar so a cabeca 30 graus mede 7"),
    "repetida_silhueta": (0.03, "fracao", "virar so a cabeca 30 graus mede 0,00"),
    "inverte": (10.0, "graus de arco", "as duas poses precisam desta curva para se dizer que a linha inverteu"),
    "escondida": (8.0, "graus de arco", "curva que a camera mostra; abaixo disto, com 20 no espaco, ela esta escondida na profundidade"),
    "espelho_forma": (0.10, "membro", "diferenca entre um lado e o reflexo do outro; equivale a uns 8 graus do membro inteiro"),
    "espelho_rumo": (0.25, "fracao", "0 = movimentos espelhados, 1 = opostos"),
    "sincronia": (0.03, "s", "menos de um quadro a 24 fps; um quadro de diferenca ja separa os lados (Shawn Kelly, Animation Mentor)"),
    "espelho_curso": (0.35, "membro", "distancia entre as poses mais afastadas de cada lado, perto de 30 graus de giro; respirar e tremer nao contam"),
    "espelho_razao": (0.60, "fracao", "parte do tempo ativo em que os lados se espelham; com 20% menos amplitude de um lado cai para 0,4"),
    "espelho_estatico": (0.06, "membro", "pose parada igual dos dois lados"),
    "copia": (0.03, "membro", "num gesto com menos de 5 desenhos so se acusa quando os lados sao copias"),
    "camera_3_4": (25.0, "graus", "daqui em diante a camera ja desfaz parte do espelhamento (Animator Island, Twinning 102)"),
}
ARC = 8 / 1.032 * 180 / np.pi                      # flecha/comprimento -> graus de arco; 1,032 = seno que melhor cabe numa parábola
_GROW, _THICK, _THIN = .05, .07, .035              # em corpos: folga da silhueta e raio das cápsulas da corrente principal e das outras
_AROUND = (0, 45, 90, 135)                         # graus das vistas quando não há câmera fixa
_WINGS = {"asa", "asas", "ala", "alas", "wing", "wings", "fin", "fins", "nadadeira", "nadadeiras"}
_NAMES = {"Spine": "tronco", "LeftArm": "braço esquerdo", "RightArm": "braço direito", "LeftLeg": "perna esquerda", "RightLeg": "perna direita",
          "Tail": "cauda"}


def limit(name: str) -> float:
    return LIMITS[name][0]


def _r(value: Any, places: int = 1) -> float | None:
    value = float(value)
    return round(value, places) + 0.0 if np.isfinite(value) else None


def _pt(value: float, places: int = 0) -> str:
    return f"{value:.{places}f}".replace(".", ",")


def _called(chain: str) -> str:
    return _NAMES.get(chain, re.sub(r"^(Chain|Secondary)_", "", chain))


def _list(items: list[str]) -> str:
    return items[0] if len(items) == 1 else ", ".join(items[:-1]) + " e " + items[-1]


def _when(clip: Clip, rows: list[int]) -> str:
    if len(rows) > 6:
        return f"em {len(rows)} poses, a primeira " + _when(clip, rows[:1])
    return ("nos quadros " if len(rows) > 1 else "no quadro ") + _list([f"{clip.frame(i)} ({_pt(clip.second(i), 2)} s)" for i in rows])


# ---------------------------------------------------------------- linha de ação

def fit(nodes: np.ndarray) -> dict[str, np.ndarray]:
    """Uma curva por nós (N, k, 3), da base ao topo. C e S: vetores em graus de arco; t: direção da base ao topo; lean: graus da vertical."""
    s = np.linspace(0, 1, 33)
    steps = np.linalg.norm(np.diff(nodes, axis=1), axis=2)
    along = np.concatenate([np.zeros((len(nodes), 1)), np.cumsum(steps, 1)], 1)
    length = np.maximum(along[:, -1], EPS)
    p = np.stack([np.stack([np.interp(s, a / n, q[:, c]) for c in range(3)], 1) for q, a, n in zip(nodes, along, length)])
    span = p[:, -1] - p[:, 0]
    t = unit(span)
    off = p - p[:, :1] - s[None, :, None] * span[:, None]
    off -= np.einsum("nki,ni->nk", off, t)[..., None] * t[:, None]
    weight = np.r_[.5, np.ones(31), .5] / 32
    bow = lambda k: 2 * np.einsum("nki,k->ni", off, weight * np.sin(k * np.pi * s)) / length[:, None] * ARC        # noqa: E731
    return {"C": bow(1), "S": bow(2), "t": t, "lean": np.degrees(np.arctan2(np.linalg.norm(t[:, :2], axis=1), t[:, 2])), "length": length}


def _nodes(clip: Clip, bones: tuple[str, ...]) -> np.ndarray:
    return np.stack([*(clip.head(b) for b in bones), clip.tail(bones[-1])], 1)


def _leg_nodes(clip: Clip, leg: tuple[str, ...], trunk: np.ndarray) -> np.ndarray:
    """Pé, joelho e tronco, com a perna trazida ao meio da bacia: a largura dela fingiria uma curva para o lado."""
    down = [clip.head(b) for b in leg[1:3]] if len(leg) > 2 else [*(clip.head(b) for b in leg[1:]), clip.tail(leg[-1])]
    middle = trunk[:, 0] - clip.head(leg[0])
    return np.concatenate([np.stack([p + middle for p in reversed(down)], 1), trunk], 1)


def _mesh_nodes(clip: Clip, bins: int = 6) -> np.ndarray | None:
    """Linha pelo meio de uma malha comprida sem corrente de ossos. Lê uns 15% abaixo da curva real."""
    first = clip.mesh(0)[0]
    if len(first) < 2 * bins:
        return None
    flat = first - first.mean(0)
    axes = np.linalg.svd(flat[::max(1, len(flat) // 5000)], full_matrices=False)[2]
    reach = np.ptp(flat @ axes.T, axis=0)
    if reach[0] < 1.3 * reach[1]:
        return None
    axis = axes[0] * (1 if axes[0][np.argmax(np.abs(axes[0]))] > 0 else -1)
    axis = axis if axis[2] >= -1e-6 else -axis
    u = flat @ axis
    slot = np.minimum(((u - u.min()) / max(np.ptp(u), EPS) * bins).astype(int), bins - 1)
    share = np.bincount(slot, minlength=bins)
    if (share == 0).any():
        return None
    out = np.empty((clip.count, bins, 3))
    for i in range(clip.count):
        verts = clip.mesh(i)[0]
        if len(verts) != len(first):
            return None
        out[i] = np.stack([np.bincount(slot, verts[:, c], bins) for c in range(3)], 1) / share[:, None]
    return np.concatenate([1.5 * out[:, :1] - .5 * out[:, 1:2], out, 1.5 * out[:, -1:] - .5 * out[:, -2:-1]], 1)


def _screen(clip: Clip, nodes: np.ndarray) -> dict[str, np.ndarray] | None:
    """A mesma curva vista pela câmera, no plano da tela."""
    if clip.view is None:
        return None
    seen = [clip.view.project(p, i) for i, p in enumerate(nodes)]
    if min(float(w.min()) for _, _, w in seen) <= 0:
        return None
    flat = np.stack([p for p, _, _ in seen])
    return fit(np.stack([flat[..., 0], 0 * flat[..., 0], -flat[..., 1]], -1))


def lines(clip: Clip, axes: np.ndarray) -> dict[str, Any] | None:
    """Tronco, uma linha por perna e a linha que se mostra; `bend` é o eixo em torno do qual o tronco curva, nos eixos do corpo."""
    bones = main_chain(clip)
    trunk = _nodes(clip, bones) if bones and not clip.rigid else _mesh_nodes(clip) if clip.mesh is not None else None
    if trunk is None:
        return None
    base = fit(trunk)
    every, shown = [base], trunk
    legs = [clip.chains[k] for k in ("LeftLeg", "RightLeg") if len(clip.chains.get(k, ())) >= 2]
    if legs and len(bones) > 1:
        full = [_leg_nodes(clip, leg, trunk) for leg in legs]
        every = [fit(n) for n in full] + [base]
        shown = full[0]
        if len(full) == 2:
            down = [degrees(np.linalg.norm(unit(n[:, 0] - n[:, 2]) - unit(trunk[:, 0] - trunk[:, 1]), axis=1)) for n in full]
            pick = np.where(np.abs(down[0] - down[1]) < 5, .5, np.where(down[0] < down[1], 1.0, 0.0))[:, None, None]
            shown = pick * full[0] + (1 - pick) * full[1]
    size = lambda f, key: np.linalg.norm(f[key], axis=1)                                                           # noqa: E731
    return {"bones": bones, "trunk": base, "shown": fit(shown), "screen": _screen(clip, shown), "curved": trunk.shape[1] > 2,
            "bend": np.einsum("nij,nj->ni", axes, np.cross(base["t"], base["C"])),
            "most_curve": np.max([np.maximum(size(f, "C"), size(f, "S")) for f in every], 0), "most_lean": np.max([f["lean"] for f in every], 0)}


def _pose_line(clip: Clip, found: dict[str, Any], axes: np.ndarray, key: Key) -> dict[str, Any]:
    """Medianas no trecho segurado."""
    rows = slice(key.start, key.end + 1)
    mid = lambda x: np.median(x[rows], axis=0)                                                                     # noqa: E731
    f = found["shown"]
    t = np.einsum("nij,nj->ni", axes, f["t"])
    out = {"quadro": clip.frame(key.row), "segundo": clip.second(key.row), "inicio": clip.frame(key.start), "fim": clip.frame(key.end), "tipo": key.kind,
           "inclinacao": _r(mid(f["lean"])), "inclinacao_lado": _r(mid(np.degrees(np.arctan2(t[:, 0], t[:, 2])))),
           "inclinacao_frente": _r(mid(np.degrees(np.arctan2(t[:, 1], t[:, 2]))))}
    if found["curved"]:
        size = lambda g, k: _r(mid(np.linalg.norm(g[k], axis=1)))                                                  # noqa: E731
        out |= {"C": size(f, "C"), "S": size(f, "S"), "C_tronco": size(found["trunk"], "C"), "eixo_curva": [_r(v) for v in mid(found["bend"])]}
        if found["screen"] is not None:
            out["C_tela"] = size(found["screen"], "C")
            out["curva_escondida"] = bool(out["C"] >= 20 and out["C_tela"] < limit("escondida"))
    return out


def _stiff(clip: Clip, poses: Poses, found: dict[str, Any]) -> list[Key]:
    """Poses seguradas em que toda linha possível está reta e em pé, longe da guarda e sem subida ou queda que explique.
    Quem se endireita para chegar nela usou o corpo: só conta se a linha está como no começo do clipe, ou como no fim e também na pose anterior."""
    rows = drawings(clip).rows
    height = clip.head(found["bones"][0])[:, 2] / clip.size
    rise = np.abs(np.interp(np.arange(clip.count), rows, np.gradient(height[rows], rows / clip.fps))) if len(rows) > 1 else np.zeros(clip.count)
    near, out = int(round(.15 * clip.fps)), []
    bend, lean, curve = found["bend"], found["trunk"]["lean"], found["most_curve"]
    for before, k in zip([*poses.keys[:1], *poses.keys], poses.keys):
        rows = slice(k.start, k.end + 1)
        axis, tilt, most = (np.median(x[rows], axis=0) for x in (bend, lean, curve))
        same = (np.linalg.norm(bend - axis, axis=1) < limit("reta")) & (np.abs(lean - tilt) < limit("vertical")) & (np.abs(curve - most) < limit("reta"))
        if ((same[0] or same[-1] and same[before.row]) and k.kind != "ponta" and (k.end - k.start) / clip.fps >= limit("segura") - 1e-9
                and min(poses.distance(k.row, 0), poses.distance(k.row, clip.count - 1)) >= limit("neutro")
                and most < limit("reta") and np.median(found["most_lean"][rows]) < limit("vertical")
                and rise[max(0, k.start - near):k.end + near + 1].max() <= limit("sobe")):
            out.append(k)
    return out


# ---------------------------------------------------------------- silhueta

def _flatten(clip: Clip, points: np.ndarray, row: int, origin: np.ndarray, axes: np.ndarray, azimuth: float | None) -> np.ndarray | None:
    """Pontos no plano da vista, em corpos, a partir da raiz. `azimuth` None = pela câmera."""
    if azimuth is None:
        px, _, w = clip.view.project(points, row)
        root, _, depth = clip.view.project(origin, row)
        if depth <= 0 or (w <= 0).any():
            return None
        return (px - root) * (1, -1) / max(np.linalg.norm(clip.view.jacobian(origin, row)) / np.sqrt(2) * clip.size, EPS)
    right = np.cos(np.radians(azimuth)) * axes[0] + np.sin(np.radians(azimuth)) * axes[1]
    return (points - origin) @ np.stack([right, axes[2]], 1) / clip.size


def _capsules(a: np.ndarray, b: np.ndarray, radius: np.ndarray, grid: int = 72) -> tuple[np.ndarray, np.ndarray]:
    side = ((np.arange(grid) + .5) / grid - .5) * 2.4
    x, y = side[None, :] - a[:, :1], side[None, :] - a[:, 1:]
    d = (b - a)[..., None, None]
    u = np.clip((x[:, None, :] * d[:, 0] + y[:, :, None] * d[:, 1]) / np.maximum((d ** 2).sum(1), EPS), 0, 1)
    away = (x[:, None, :] - u * d[:, 0]) ** 2 + (y[:, :, None] - u * d[:, 1]) ** 2
    r = radius[:, None, None]
    return (away < r ** 2).any(0), (away < (r + _GROW) ** 2).any(0)


def _solid(flat: np.ndarray, tris: np.ndarray, grid: int = 96) -> tuple[np.ndarray, np.ndarray]:
    """Malha pintada na grade: cada triângulo vira pontos mais juntos que uma célula; nos miúdos bastam os vértices."""
    mask, cell = np.zeros((grid, grid), bool), 2.4 / grid

    def paint(points: np.ndarray) -> None:
        at = np.floor((points.reshape(-1, 2) + 1.2) / cell).astype(int)
        at = at[((at >= 0) & (at < grid)).all(1)]
        mask[at[:, 1], at[:, 0]] = True

    used = np.zeros(len(flat), bool)
    used[tris.ravel()] = True
    paint(flat[used])
    for block in range(0, len(tris), 50000):
        some = tris[block:block + 50000]
        a, b, c = (flat[some[:, k]] for k in range(3))
        long = np.sqrt(np.max([((p - q) ** 2) @ (1, 1) for p, q in ((a, b), (b, c), (c, a))], 0)) / cell
        corners, long = flat[some[long > .7]], long[long > .7]
        parts = np.minimum(np.ceil(long).astype(int) + 1, 2 * grid)
        for k in np.unique(parts):
            i, j = np.array([(i, j) for i in range(k + 1) for j in range(k + 1 - i)]).T
            lattice = np.stack([i, j, k - i - j], 1) / k
            some, chunk = corners[parts == k], max(1, 400000 // len(lattice))
            for part in range(0, len(some), chunk):
                paint(np.einsum("lc,tcx->tlx", lattice, some[part:part + chunk]))
    reach = int(round(_GROW / cell))
    pad, wide = np.pad(mask, reach), np.zeros_like(mask)
    for y in range(-reach, reach + 1):
        for x in range(-reach, reach + 1):
            if x * x + y * y <= reach * reach:
                wide |= pad[reach + y:reach + y + grid, reach + x:reach + x + grid]
    return mask, wide


class Silhouettes:
    """Diferença entre as silhuetas de dois quadros, com folga de 5% do corpo. Sem câmera fixa, a maior entre quatro vistas,
    paradas para o giro do corpo contar."""

    def __init__(self, clip: Clip, axes: np.ndarray, bones: tuple[str, ...]):
        self.clip, self.axes, self.kept = clip, axes[0], {}
        self.root = clip.head(bones[0]) if bones else clip.heads[:, 0]
        self.radius = np.array([_THICK if b in bones else _THIN for b in clip.names])
        self.by_camera = clip.view is not None and clip.view.fixed

    def _masks(self, row: int, azimuth: float | None):
        if (row, azimuth) not in self.kept:
            c = self.clip
            verts, tris, _ = c.mesh(row) if c.mesh is not None else (np.concatenate([c.heads[row], c.tails[row]]), None, None)
            for view in (None,) if azimuth is None else _AROUND:
                flat = _flatten(c, verts, row, self.root[row], self.axes, view)
                self.kept[row, view] = None if flat is None else _solid(flat, tris) if tris is not None else _capsules(*np.split(flat, 2), self.radius)
        return self.kept[row, azimuth]

    def seen(self, row: int) -> bool:
        """A câmera fixa vê o corpo inteiro neste quadro?"""
        return self.by_camera and self._masks(row, None) is not None

    def distance(self, a: int, b: int) -> float:
        best = 0.0
        for azimuth in (None,) if self.seen(a) and self.seen(b) else _AROUND:
            (one, one_wide), (two, two_wide) = self._masks(a, azimuth), self._masks(b, azimuth)
            best = max(best, .5 * ((one & ~two_wide).sum() / max(one.sum(), 1) + (two & ~one_wide).sum() / max(two.sum(), 1)))
        return float(best)


# ---------------------------------------------------------------- membros espelhados

def _limb(clip: Clip, chain: tuple[str, ...]) -> tuple[np.ndarray, np.ndarray, float]:
    """Raiz (N, 3), quatro pontos presos ao membro (N, 4, 3) e o comprimento."""
    p = _nodes(clip, chain)
    steps = np.median(np.linalg.norm(np.diff(p, axis=1), axis=2), 0)
    s = np.r_[0, np.cumsum(steps)] / max(steps.sum(), EPS)
    out = []
    for f in (.25, .5, .75, 1.0):
        k = int(np.clip(np.searchsorted(s, f - 1e-9) - 1, 0, len(steps) - 1))
        u = (f - s[k]) / max(s[k + 1] - s[k], EPS)
        out.append(p[:, k] * (1 - u) + p[:, k + 1] * u)
    return p[:, 0], np.stack(out, 1), float(steps.sum())


def _rms(x: np.ndarray) -> np.ndarray:
    return np.sqrt((x ** 2).sum(2).mean(1))


def _lag(va: np.ndarray, vb: np.ndarray, a: int, b: int, every: float) -> tuple[float, bool]:
    """Segundos de atraso do segundo lado, onde as velocidades mais se parecem, e se há mesmo um pico de semelhança."""
    reach, rows, score = max(1, int(np.ceil(.2 / every))), np.arange(a, b + 1), []
    for shift in range(-reach, reach + 1):
        ok = (rows + shift >= 0) & (rows + shift < len(va))
        if ok.sum() < max(3, .6 * len(rows)):
            score.append(-1.0)
            continue
        one, two = va[rows[ok]], vb[rows[ok] + shift]
        score.append(float((one * two).sum() / max(np.linalg.norm(one) * np.linalg.norm(two), EPS)))
    k = int(np.argmax(np.round(score, 9) - 1e-9 * np.abs(np.arange(-reach, reach + 1))))
    peak, inside = 0.0, 0 < k < 2 * reach and score[k] >= .8
    if 0 < k < 2 * reach and min(score[k - 1], score[k + 1]) > -1:
        curve = score[k - 1] - 2 * score[k] + score[k + 1]
        peak = .5 * (score[k - 1] - score[k + 1]) / curve if abs(curve) > 1e-12 else 0.0
    return (k - reach + peak) * every, inside


def _runs(on: np.ndarray, calm: np.ndarray, gap: int) -> list[tuple[int, int]]:
    """Trechos ligados, unidos quando a falha entre eles é curta e a forma continua espelhada."""
    out: list[tuple[int, int]] = []
    for i in np.flatnonzero(on).tolist():
        if out and i - out[-1][1] - 1 <= gap and calm[out[-1][1]:i + 1].all():
            out[-1] = (out[-1][0], i)
        else:
            out.append((i, i))
    return out


def _wanted(clip: Clip, pair: tuple[str, str], a: int, b: int) -> bool:
    """O criador declarou esta simetria?"""
    said = clip.contract.get("simetrico")
    if not said or said is True:
        return bool(said)
    names = lambda items: {n for item in items for n in ([item] if isinstance(item, str) else item)}                # noqa: E731
    for item in [said] if isinstance(said, (dict, str)) else said:
        if isinstance(item, dict):
            start, end = item.get("inicio"), item.get("fim")
            inside = (start is None or start <= clip.frame(b)) and (end is None or clip.frame(a) <= end)
            if inside and (not item.get("pares") or names(item["pares"]) & set(pair)):
                return True
        elif names([item]) & set(pair):
            return True
    return False


def _airborne(clip: Clip, root: np.ndarray) -> np.ndarray:
    low = np.minimum(clip.heads[..., 2], clip.tails[..., 2]).min(1)
    ground = clip.contract.get("chao")
    ground = float(np.percentile(low, 5)) if ground is None else float(ground)
    return (low > ground + .06 * clip.size) & (root[:, 2] > np.percentile(root[:, 2], 5) + .06 * clip.size)


def twins(clip: Clip, pair: tuple[str, str], axes: np.ndarray, up: np.ndarray, root: np.ndarray, normal: np.ndarray | None = None) -> dict[str, Any]:
    """Compara um membro com o reflexo do outro, no plano entre as duas raízes: giro e inclinação do tronco não contam."""
    left, right = (_limb(clip, clip.chains[name]) for name in pair)
    n = unit(left[0] - right[0]) if normal is None else normal
    y = np.cross(up, n)
    y = unit(np.where(np.linalg.norm(y, axis=1, keepdims=True) > .2, y, np.cross(axes[:, 1], n)))
    frame = np.stack([n, y, np.cross(n, y)], 1)
    a, b = ((points - start[:, None]) / max(long, EPS) for start, points, long in (left, right))
    b = b - 2 * np.einsum("nki,ni->nk", b, n)[..., None] * n[:, None]
    a, b = np.einsum("nij,nkj->nki", frame, a), np.einsum("nij,nkj->nki", frame, b)
    apart = _rms(a - b)

    rows = drawings(clip).rows
    when, last = rows / clip.fps, len(rows) - 1
    every = float(np.median(np.diff(when))) if last else 1 / clip.fps
    a, b, e = a[rows], b[rows], apart[rows]
    w = max(1, int(round(.04 / every)))
    lo, hi = np.maximum(np.arange(last + 1) - w, 0), np.minimum(np.arange(last + 1) + w, last)
    span = np.maximum(when[hi] - when[lo], EPS)[:, None, None]
    va, vb = (a[hi] - a[lo]) / span, (b[hi] - b[lo]) / span
    speed = _rms(va), _rms(vb)
    active = np.maximum(*speed) > .5
    same = e < limit("espelho_forma")
    twin = active & same & (_rms(va - vb) / np.maximum(speed[0] + speed[1], EPS) < limit("espelho_rumo"))

    limb, tips = (left[2] + right[2]) / 2, [left[1][rows, -1], right[1][rows, -1]]
    between, air = np.linalg.norm(tips[0] - tips[1], axis=1) / max(limb, EPS), _airborne(clip, root)
    farthest = lambda x, p: x[np.argmax(_rms(x - p))]                                                              # noqa: E731
    reach = lambda x: float(_rms(x - farthest(x, x.mean(0))).max())                                                # noqa: E731
    found = []
    for i, j in _runs(twin, same, max(1, int(round(.12 / every)))):
        i2, j2 = max(i - 1, 0), min(j + 1, last)
        travel = min(reach(a[i2:j2 + 1]), reach(b[i2:j2 + 1]))
        if travel < limit("espelho_curso"):
            continue
        late, final = _lag(va, vb, i2, j2, every)[0], int(rows[j])
        first = min(int(rows[min(i + 1, last)]) - 1, final) if i < last else final     # o desenho segurado só começa a mudar no fim dele
        around = air[max(0, first - int(.5 * clip.fps)):final + int(.5 * clip.fps) + 1]
        pace = max(float(np.linalg.norm(np.diff(t[i2:j2 + 1], axis=0), axis=1).sum()) for t in tips) / max(limb * (when[j2] - when[i2]), EPS)
        excuse = ("contrato" if _wanted(clip, pair, first, final) else
                  "natureza" if _WINGS & {t.lower() for name in pair for t in re.findall(r"[A-Z]?[a-zà-ú]+", name)} else
                  "voo" if around.sum() / clip.fps >= .08 else
                  "apoiadas" if pace < .25 else
                  "maos_ligadas" if (between[i:j + 1] < .35).mean() >= .4 or between[i2:j2 + 1].std() < .05 else
                  "atraso" if abs(late) >= limit("sincronia") else
                  "poucos_desenhos" if j2 - i2 + 1 < 5 and e[i:j + 1].max() >= limit("copia") else None)
        found.append({"rows": (first, final), "inicio": clip.frame(first), "fim": clip.frame(final), "segundo": clip.second(first), "curso": _r(travel, 2),
                      "erro": _r(np.median(e[i:j + 1]), 3), "atraso_s": _r(late, 3), "dispensa": excuse})
    on = np.flatnonzero(active)
    late, clear = _lag(va, vb, on[0], on[-1], every) if len(on) > 4 else (0.0, False)
    return {"par": list(pair), "razao": _r(twin.sum() / max(active.sum(), 1), 2), "atraso_s": _r(late, 3) if clear else None,
            "trechos": found, "apart": apart, "normal": n}


def _turned(clip: Clip, normal: np.ndarray, at: np.ndarray, rows: tuple[int, int]) -> float | None:
    """Graus que a linha entre as duas raízes sai do plano da tela: 0 = de frente ou de costas."""
    if clip.view is None or not clip.view.fixed:
        return None
    row = sum(rows) // 2
    jacobian = clip.view.jacobian(at[row], row)
    return float(np.degrees(np.arcsin(np.clip(abs(normal[row] @ unit(np.cross(*jacobian))), 0, 1))))


# ---------------------------------------------------------------- análise

def _least(clip: Clip, axes: np.ndarray, a: int, b: int) -> list[str]:
    """Correntes que menos mudam entre dois quadros."""
    change = {}
    for name, chain in clip.chains.items():
        x = _vector(clip, chain, axes)
        change[name] = float(degrees(np.linalg.norm(x[a] - x[b])))
    return [_called(k) for k in sorted(change, key=change.get)][:2]


def _declared_poses(clip: Clip) -> list[tuple[int, bool]]:
    said = [(p.get("quadro"), bool(p.get("segura"))) if isinstance(p, dict) else (p, False) for p in clip.contract.get("poses_chave") or ()]
    rows = {int(f) - clip.first: held for f, held in said if f is not None}
    return sorted((row, held) for row, held in rows.items() if 0 <= row < clip.count)


def _repeated(clip: Clip, poses: Poses, views: Silhouettes) -> dict[str, Any] | None:
    said = _declared_poses(clip)
    same = [(a, b) for (a, _), (b, held) in zip(said, said[1:]) if not held and poses.distance(a, b) < limit("repetida_pose") and
            views.distance(a, b) < limit("repetida_silhueta")]
    if not same:
        return None
    a, b = same[0]
    which, gap = "; ".join(f"{clip.frame(p)} e {clip.frame(q)}" for p, q in same), _pt(poses.distance(a, b), 1)
    return alert(clip, "poses_repetidas", a, f"Poses-chave declaradas que são quase o mesmo desenho: quadros {which} ({gap}° de diferença).",
                 "Mude uma das duas (quadril e tronco primeiro) ou, se for só para segurar, declare a segunda com \"segura\": true.",
                 poses.distance(a, b), b, "corpo", pares=[[clip.frame(p), clip.frame(q)] for p, q in same])


def _mirrored(clip: Clip, one: dict[str, Any], starts: np.ndarray) -> dict[str, Any] | None:
    free = [r for r in one["trechos"] if r["dispensa"] is None]
    if not free or one["razao"] < limit("espelho_razao") or clip.contract.get("mecanico") or any("Leg" in n for n in one["par"]):
        return None
    run = max(free, key=lambda r: r["rows"][1] - r["rows"][0])
    turned, arms = _turned(clip, one["normal"], starts, run["rows"]), all("Arm" in n for n in one["par"])
    names = _list([_called(n) for n in one["par"]])
    first, final = run["rows"]
    from_to = f"de {_pt(clip.second(first), 2)} a {_pt(clip.second(final), 2)} s"
    others = f" Repete em mais {len(free) - 1} trecho(s)." if len(free) > 1 else ""
    return alert(clip, "membros_espelhados", first,
                 f"{names[0].upper() + names[1:]} fazem a mesma pose espelhada no mesmo instante, {from_to}.{others}",
                 "Atrase um dos lados de 0,04 a 0,12 s ou mude a pose de um deles" + (" (amplitude, cotovelo ou punho)" if arms else "") +
                 ". Se a simetria for escolha, declare \"simetrico\".",
                 one["razao"], final, " / ".join(one["par"]), "alerta" if arms and (turned is None or turned <= limit("camera_3_4")) else "aviso",
                 trechos=[[r["inicio"], r["fim"]] for r in free], atraso_s=run["atraso_s"], angulo_camera=None if turned is None else _r(turned))


def analyze(clip: Clip, poses: Poses | None = None, **options: Any) -> dict[str, Any]:
    out: dict[str, Any] = {"medidas": {}, "alertas": [], "nao_avaliado": {}, "intencionais": []}
    measures, alerts, skipped = out["medidas"], out["alertas"], out["nao_avaliado"]
    if clip.count < 3:
        skipped |= {k: "o clipe tem menos de 3 quadros" for k in ("linha_de_acao", "contraste_de_pose", "espelhamento")}
        return out
    bones = () if clip.rigid else main_chain(clip)
    poses = poses or find_poses(clip)
    axes, action = poses.frame, bool(clip.contract.get("acao"))
    found = lines(clip, axes)
    story = poses.story(clip.fps)
    measures["corpo"] = {"tamanho": _r(clip.size, 4), "corrente": list(bones), "variacao_graus": _r(poses.range),
                         "quadros_por_desenho": int(poses.step), "ciclo": bool(poses.cycle)}

    # linha de ação
    if found is None:
        skipped["linha_de_acao"] = "não há corrente de ossos nem malha comprida para traçar a linha"
    else:
        shown = found["shown"]
        spread = lambda x: {"min": _r(np.min(x)), "mediana": _r(np.median(x)), "max": _r(np.max(x))}                # noqa: E731
        lean = found["trunk"]["lean"]
        line: dict[str, Any] = {"inclinacao": spread(shown["lean"]), "poses": [_pose_line(clip, found, axes, k) for k in poses.keys]}
        if found["curved"]:
            far = found["bend"][np.argmax(np.linalg.norm(found["bend"] - found["bend"].mean(0), axis=1))]
            line |= {"C": spread(np.linalg.norm(shown["C"], axis=1)), "S": spread(np.linalg.norm(shown["S"], axis=1)),
                     "variacao_da_curva": _r(np.linalg.norm(found["bend"] - far, axis=1).max())}
            if found["screen"] is not None:
                line["C_tela"] = spread(np.linalg.norm(found["screen"]["C"], axis=1))
        measures["linha_de_acao"] = line
        why = next((text for no, text in (
            (clip.rigid or not bones, "objeto sem ossos"), (not found["curved"], "a corrente tem um osso só: há inclinação, mas não curva"),
            (clip.contract.get("mecanico"), "movimento declarado mecânico"), (poses.cycle, "ciclo"),
            (np.median(lean) > limit("deitada"), "a linha do corpo passa a maior parte do clipe a mais de 45° da vertical"),
            (poses.range < limit("acao_min"), "movimento pequeno demais para ter poses")) if no), "")
        if why:
            skipped["linha_rija"] = why
        else:
            stiff = _stiff(clip, poses, found)
            if stiff:
                k = stiff[0]
                always = bool(found["most_curve"].max() < limit("reta") and np.ptp(found["most_lean"]) < 5)
                now = [float(np.median(found[key][k.start:k.end + 1])) for key in ("most_curve", "most_lean")]
                base = "do quadril" if {"LeftLeg", "RightLeg"} & set(clip.chains) else "da base"
                where = _when(clip, [s.row for s in stiff])
                alerts.append(alert(
                    clip, "linha_rija", k.row, f"O corpo está reto e em pé {where}: curva de {_pt(now[0], 1)}° e inclinação de "
                    f"{_pt(now[1], 1)}°. A pose muda, mas a linha do corpo não" + (", do começo ao fim do clipe." if always else "."),
                    f"Nessas poses, incline ou curve o corpo a partir {base}, na direção da força. Conta acima de {_pt(limit('vertical'))}° de inclinação "
                    f"ou {_pt(limit('reta'))}° de curva; quanto, é escolha sua.", now[0], k.end, "corpo", "alerta" if action else "aviso",
                    quadros=[clip.frame(s.row) for s in stiff], sempre_reta=always))

    # contraste entre poses
    views = Silhouettes(clip, axes, bones)
    why = next((text for no, text in ((clip.rigid, "objeto sem ossos"), (not action, "a ação não foi declarada no contrato"), (poses.cycle, "ciclo"),
                                      (len(story) < 2, "há menos de duas poses-chave")) if no), "")
    skipped |= {"poses_timidas": why} if why else {}
    table = []
    for a, b in zip(story, story[1:]):
        row = {"de": clip.frame(a.row), "ate": clip.frame(b.row), "d_pose": _r(poses.distance(a.row, b.row)), "d_silhueta": _r(views.distance(a.row, b.row), 3)}
        if found is not None:
            t = np.einsum("nij,nj->ni", axes, found["trunk"]["t"])
            row["d_inclinacao"] = _r(degrees(np.linalg.norm(t[a.row] - t[b.row])))
            if found["curved"]:
                p, q = found["bend"][a.row], found["bend"][b.row]
                sizes = np.linalg.norm(p), np.linalg.norm(q)
                row |= {"d_linha": _r(np.linalg.norm(p - q)), "inverte": bool(min(sizes) >= limit("inverte") and p @ q < -.5 * sizes[0] * sizes[1])}
        table.append(row)
    if table:
        top, seen = max(table, key=lambda r: r["d_pose"]), [views.seen(a.row) and views.seen(b.row) for a, b in zip(story, story[1:])]
        measures["contraste_de_pose"] = {"pares": table, "d_pose_max": top["d_pose"], "d_silhueta_max": max(r["d_silhueta"] for r in table),
                                         "vista": "câmera" if all(seen) else "câmera em parte" if any(seen) else "a maior de quatro",
                                         "por": "malha" if clip.mesh is not None else "ossos"}
        close = max(top["d_pose"], poses.range) < limit("timida_pose") and measures["contraste_de_pose"]["d_silhueta_max"] < limit("timida_silhueta")
        if close and not why:
            a, b = top["de"] - clip.first, top["ate"] - clip.first
            still = _least(clip, axes, a, b)
            alerts.append(alert(
                clip, "poses_timidas", a, f"As poses-chave são quase o mesmo desenho: as duas mais diferentes, quadros {top['de']} e {top['ate']}, "
                f"estão a {_pt(top['d_pose'])}° uma da outra e a silhueta muda {_pt(100 * top['d_silhueta'])}%.",
                "Afaste essas duas poses: quadril e tronco primeiro, membros depois." + (f" O que menos muda entre elas: {_list(still)}." if len(clip.chains) > 1 else ""),
                top["d_pose"], b, "corpo", d_silhueta=top["d_silhueta"]))
    else:
        skipped["contraste_de_pose"] = "movimento pequeno demais para ter poses-chave" if poses.range < 10 else "há menos de duas poses-chave"
    if clip.contract.get("poses_chave") and not clip.rigid:
        again = _repeated(clip, poses, views)
        alerts += [again] if again else []
        if len(_declared_poses(clip)) < 2:
            skipped["poses_repetidas"] = "há menos de duas poses-chave declaradas dentro do clipe"
    else:
        skipped["poses_repetidas"] = "objeto sem ossos" if clip.rigid else "não há poses-chave declaradas no contrato"

    # membros espelhados
    long = lambda name: float(np.median(np.linalg.norm(np.diff(_nodes(clip, clip.chains[name]), axis=1), axis=2), 0).sum()) >= .10 * clip.size      # noqa: E731
    both = [p for p in pairs(clip) if long(p[0]) and long(p[1])]
    if not both:
        skipped["espelhamento"] = "não há par de correntes esquerda e direita"
        return out
    gap = {p: clip.head(clip.chains[p[0]][0]) - clip.head(clip.chains[p[1]][0]) for p in both}
    wide = {p: float(np.median(np.linalg.norm(g, axis=1))) for p, g in gap.items()}
    best = max(both, key=wide.get)
    if wide[best] < .02 * clip.size:
        skipped["espelhamento"] = "as duas correntes nascem no mesmo ponto: não há plano entre elas"
        return out
    up = found["trunk"]["t"] if found is not None else axes[:, 2]
    root = clip.head(bones[0]) if bones else clip.heads[:, 0]
    if clip.contract.get("mecanico"):
        skipped["membros_espelhados"] = "movimento declarado mecânico"
    results = [twins(clip, p, axes, up, root, None if wide[p] >= .02 * clip.size else unit(gap[best])) for p in both]
    for one, p in zip(results, both):
        said = _mirrored(clip, one, (clip.head(clip.chains[p[0]][0]) + clip.head(clip.chains[p[1]][0])) / 2)
        alerts += [said] if said else []
    apart = np.max([one["apart"] for one in results], 0)
    if found is not None:
        for k, pose in zip(poses.keys, measures["linha_de_acao"]["poses"]):
            side = abs(float(np.median(np.einsum("ni,ni->n", found["shown"]["C"], axes[:, 0])[k.start:k.end + 1])))
            pose["pose_espelhada"] = bool(np.median(apart[k.start:k.end + 1]) < limit("espelho_estatico") and side < 5 and abs(pose["inclinacao_lado"]) < 5)
    measures["espelhamento"] = [{"par": one["par"], "razao": one["razao"], "atraso_s": one["atraso_s"],
                                 "trechos": [{k: v for k, v in r.items() if k != "rows"} for r in one["trechos"]]} for one in results]
    return out
