"""O caminho de cada ponto na tela e a silhueta da parte fatiada em linhas na direção do movimento.

Tempo em tiques: 1 tique = 1/30 s, um quadro do vídeo de referência. Assim a mesma ação dá o mesmo smear a 24, 30 ou 60 fps.
Comprimento em tamanhos da parte: 1 = o maior lado dela, medido ao longo do movimento e de través.
"""
from __future__ import annotations

import math

import numpy as np

TICK = 1 / 30
RES = 320                           # pixels no lado maior da parte, ao medir a silhueta
SPIN = 0.35                         # movimento médio até esta fração do total: a parte gira em volta de si
JOIN = 0.12                         # vão menor que isto entre dois trechos da mesma linha não separa: dedos borram juntos
TURNED = 0.25                       # se no meio do borrão a parte esconde na profundidade este tanto a mais da forma dela, ela aponta para a câmera
AROUND = 0.2                        # a borda anda como a superfície que aparece em volta dela, até mais ou menos esta distância, em tamanhos da parte
THIN = 0.5                          # se no meio do borrão ela mostra menos que isto da área que mostra em volta, ela está de perfil
EVEN = 0.15                         # um lado corre mais que o outro menos que isto: quase não se vê. Um membro preso na junta passa de 0,4
BENT = 0.02                         # abaixo disto, em relação ao que a parte anda, não há curva nem lado mais rápido
OPEN = 0.4                          # o leque de um membro abre se a ponta nunca fica mais perto da junta, na tela, que esta parte da largura dele


class Path:
    """Posições na tela em instantes igualmente espaçados. Entre eles, Catmull-Rom; fora deles, reta.

    `xy`: (instantes, pontos, 2 ou 3). A terceira coluna, se houver, é a distância até a câmera e só acompanha o movimento.
    """

    def __init__(self, times, xy):
        self.times, self.xy = np.asarray(times, dtype=float), np.asarray(xy, dtype=float)
        if len(self.times) < 2 or len(self.times) != len(self.xy):
            raise ValueError("O caminho precisa de pelo menos dois instantes, com uma posicao para cada um")
        self.step = float(self.times[1] - self.times[0])
        if self.step <= 0 or not np.allclose(np.diff(self.times), self.step):
            raise ValueError("Os instantes do caminho precisam ser crescentes e igualmente espacados")

    def at(self, t, pick):
        """Posição do ponto `pick` no instante `t`; os dois têm a mesma forma."""
        t, pick = np.broadcast_arrays(np.asarray(t, dtype=float), pick)
        last = len(self.times) - 1
        x = (t - self.times[0]) / self.step
        inside = x.clip(0, last)
        i = np.minimum(np.floor(inside).astype(int), last - 1)
        u = (inside - i)[..., None]
        b, c = self.xy[i, pick], self.xy[i + 1, pick]
        a = np.where((i > 0)[..., None], self.xy[np.maximum(i - 1, 0), pick], 2 * b - c)
        d = np.where((i + 2 <= last)[..., None], self.xy[np.minimum(i + 2, last), pick], 2 * c - b)
        spot = 0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u ** 2 + (3 * b - a - 3 * c + d) * u ** 3)
        over = (x - inside)[..., None]
        ends = np.where(over < 0, self.xy[1, pick] - self.xy[0, pick], self.xy[last, pick] - self.xy[last - 1, pick])
        return spot + over * ends

    def pinned(self, corners, weights) -> "Path":
        """O caminho de pontos presos a triângulos. corners e weights: (n, 3)."""
        return Path(self.times, (self.xy[:, corners] * weights[None, ..., None]).sum(-2))


def raster(points, depth, tris, shape) -> np.ndarray:
    """O triângulo que aparece em cada pixel, ou -1. `points` em pixels; o centro do pixel (linha, coluna) é (coluna + .5, linha + .5)."""
    height, width = shape
    ids = np.full(height * width, -1, dtype=np.int32)
    p = points[tris]
    area = (p[:, 1, 0] - p[:, 0, 0]) * (p[:, 2, 1] - p[:, 0, 1]) - (p[:, 2, 0] - p[:, 0, 0]) * (p[:, 1, 1] - p[:, 0, 1])
    y0 = np.ceil(p[..., 1].min(1) - 0.5 - 1e-6).astype(int).clip(0, height)
    y1 = (np.floor(p[..., 1].max(1) - 0.5 + 1e-6).astype(int) + 1).clip(0, height)
    keep = np.flatnonzero((np.abs(area) > 1e-9) & (y1 > y0))
    if not len(keep):
        return ids.reshape(shape)
    count = (y1 - y0)[keep]
    tri = np.repeat(keep, count)                                             # uma entrada por triângulo e por linha que ele cruza
    row = y0[tri] + np.arange(len(tri)) - np.repeat(np.cumsum(count) - count, count)
    y = (row + 0.5)[:, None]
    a, b = p[tri], p[tri][:, (1, 2, 0)]
    dy = b[..., 1] - a[..., 1]
    crosses = (y >= np.minimum(a[..., 1], b[..., 1]) - 1e-6) & (y <= np.maximum(a[..., 1], b[..., 1]) + 1e-6)
    flat = np.abs(dy) < 1e-9
    x = a[..., 0] + (b[..., 0] - a[..., 0]) * ((y - a[..., 1]) / np.where(flat, 1, dy)).clip(0, 1)
    low = np.where(crosses, np.where(flat, np.minimum(a[..., 0], b[..., 0]), x), np.inf).min(1)
    high = np.where(crosses, np.where(flat, np.maximum(a[..., 0], b[..., 0]), x), -np.inf).max(1)
    x0 = np.ceil(np.where(np.isfinite(low), low, 0) - 0.5 - 1e-6).astype(int).clip(0, width)
    x1 = np.where(np.isfinite(high), np.floor(np.where(np.isfinite(high), high, 0) - 0.5 + 1e-6).astype(int) + 1, 0).clip(0, width)
    span = (x1 - x0).clip(0)
    tri, row, first = np.repeat(tri, span), np.repeat(row, span), np.repeat(x0, span)
    col = first + np.arange(len(tri)) - np.repeat(np.cumsum(span) - span, span)
    weights = barycentric(p[tri], np.stack((col + 0.5, row + 0.5), -1))
    far = np.argsort(-(weights * depth[tris[tri]]).sum(1), kind="stable")    # do fundo para a frente: quem está na frente fica por cima
    ids[row[far] * width + col[far]] = tri[far]
    return ids.reshape(shape)


def barycentric(corners, spot) -> np.ndarray:
    ab, ac, ap = corners[..., 1, :] - corners[..., 0, :], corners[..., 2, :] - corners[..., 0, :], spot - corners[..., 0, :]
    area = ab[..., 0] * ac[..., 1] - ab[..., 1] * ac[..., 0]
    area = np.where(np.abs(area) < 1e-12, 1e-12, area)
    v = (ap[..., 0] * ac[..., 1] - ap[..., 1] * ac[..., 0]) / area
    w = (ab[..., 0] * ap[..., 1] - ab[..., 1] * ap[..., 0]) / area
    return np.stack((1 - v - w, v, w), -1)


def _unit(v) -> np.ndarray:
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def _smooth(values, reach: int):
    """Média móvel ao longo do primeiro eixo, sem encolher nas pontas: tira o degrau de pixel da borda."""
    n = len(values)
    reach = min(reach, (n - 1) // 2)
    if reach < 1:
        return values
    total = np.concatenate((np.zeros((1, *values.shape[1:])), np.cumsum(values, 0)))
    at = np.arange(n)
    r = np.minimum(np.minimum(at, n - 1 - at), reach)
    return (total[at + r + 1] - total[at - r]) / (2 * r + 1).reshape(-1, *([1] * (values.ndim - 1)))


def best_poses(path: Path, tris, span: float, persp: bool) -> list[tuple[float, bool]]:
    """Os instantes em que vale tirar o desenho do borrão, do melhor para o pior, e se é para tratar a parte como membro (`Silhouette.limb`).

    É o meio do borrão, a não ser que ali a parte quase não apareça: um braço que num gancho aponta para a câmera, uma carta que vira de perfil.
    Precisa da distância até a câmera na terceira coluna do caminho; `persp` diz se as outras duas já estão divididas por ela.
    """
    times, n = np.linspace(-span, span, 25), path.xy.shape[1]
    middle, spot = len(times) // 2, np.stack([path.at(np.full(n, t), np.arange(n)) for t in times])
    if persp:
        spot[..., :2] *= spot[..., 2:]
    a, b, c = np.moveaxis(spot[:, tris, :2], 2, 0)
    area = np.abs((b - a)[..., 0] * (c - a)[..., 1] - (b - a)[..., 1] * (c - a)[..., 0]).sum(1)
    wide = spot.var(1)
    lost = wide[:, 2] / np.maximum(wide.sum(1), 1e-20)                       # quanto da forma dela está na profundidade, onde não se vê
    nearest = lambda good: float(times[good][np.argmin(np.abs(times[good]))])
    out = [(nearest(lost <= lost.min() + 0.3 * (lost[middle] - lost.min())), True)] if lost[middle] - lost.min() > TURNED else []
    return [*out, (nearest(area >= 0.7 * area.max()) if area[middle] < THIN * area.max() else 0.0, False)]


SAME = 0.2                          # o movimento de uma parte pode fugir do das outras até isto, do que elas andam, e ainda ser o de um corpo só


def as_one(moves) -> list[list[int]]:
    """Quais partes andam como um corpo só: elas borram juntas, como uma. `moves`: por parte, os pontos dela na tela no começo, no meio e no fim do
    borrão, (3, pontos, 2). Vale para partes vizinhas em que um passo, um giro e um crescimento comuns explicam quase todo o movimento."""
    flat = [np.asarray(move, dtype=float)[..., :2] @ np.array((1, 1j)) for move in moves]
    low, top = (np.array([pick(np.asarray(move, dtype=float)[1, :, :2], 0) for move in moves]).reshape(-1, 2) for pick in (np.min, np.max))
    near = lambda i, j: bool((np.maximum(low[i] - top[j], low[j] - top[i]) < 0.1 * min((top - low)[i].max(), (top - low)[j].max())).all())
    groups = [[i] for i in range(len(flat))]
    pairs = lambda: ((a, b) for a in range(len(groups)) for b in range(a + 1, len(groups)))
    while True:
        both = next(((a, b) for a, b in pairs() if any(near(i, j) for i in groups[a] for j in groups[b])
                     and _moves_as_one([flat[i] for i in (*groups[a], *groups[b])])), None)
        if both is None:
            return sorted(sorted(group) for group in groups)
        groups[both[0]] += groups.pop(both[1])


def _moves_as_one(flat) -> bool:
    share = np.concatenate([np.full(part.shape[1], 1 / part.shape[1] / len(flat)) for part in flat])       # cada parte pesa o mesmo
    spots = np.concatenate(flat, 1)
    lost, gone = 0.0, 0.0
    for a, b in zip(spots, spots[1:]):
        p, q = a - a @ share, b - b @ share
        turn = (q * p.conj()) @ share / max(float(np.abs(p) ** 2 @ share), 1e-30)
        lost, gone = lost + np.abs(q - turn * p) ** 2, gone + float(np.abs(b - a) ** 2 @ share)
    return all(part.mean() <= SAME ** 2 * gone for part in np.split(lost, np.cumsum([part.shape[1] for part in flat])[:-1]))


class Silhouette:
    """O desenho da parte no instante `pose`, fatiado em linhas na direção em que ela anda ali. `runs` são os trechos de linhas vizinhas.

    `limb`: tenta fatiar de través do membro, da junta para a ponta. Se deu, `fan` é o leque que ele abre.
    """

    def __init__(self, path: Path, depth, tris, tri_mat, back: float, ahead: float, pose: float = 0.0, limb: bool = False):
        self.path, self.tris, self.tri_mat, self.depth = path, np.asarray(tris), np.asarray(tri_mat), np.asarray(depth, dtype=float)
        self.pose, self._filled = pose, None
        used = np.unique(self.tris)
        n = path.xy.shape[1]
        xy = path.at(np.full(n, pose), np.arange(n))[:, :2]
        move = (path.at(np.full(len(used), pose + ahead), used) - path.at(np.full(len(used), pose - back), used))[:, :2]
        self.fan = Fan.of(path.xy[:, used], xy[used]) if limb else None
        bend = [path.at(np.full(len(used), pose + t), used)[:, :2].mean(0) for t in (-back, 0.0, ahead)]
        self.along, self.across = (self.fan.along, self.fan.across) if self.fan else self._axes(xy[used], move, bend[0] + bend[2] - 2 * bend[1])
        grid = np.stack((xy @ self.along, xy @ self.across), -1)
        low, top = grid[used].min(0), grid[used].max(0)
        self.low, self.corner = float(low[1]), low
        self.size = float((top - low).max())
        if not np.isfinite(self.size) or self.size < 1e-9:
            raise ValueError("a parte nao aparece na camera")
        self.px = (grid - low) / self.size * RES
        self.shape = tuple(int(v) for v in np.ceil((top - low) / self.size * RES)[::-1] + 1)
        self.ids = raster(self.px, self.depth, self.tris, self.shape)
        rays = None if self.fan else self._rays(back, ahead)
        self.runs = [rays] if rays else [Run(self, *run.T) for run in self._link()] if self.fan else [
            r for run in self._link() for r in self._oriented(run, back, ahead)]

    @staticmethod
    def _axes(xy, move, bend):
        """(direção do movimento, direção das linhas): do lado da última linha fica a ponta mais rápida e, em quem anda inteiro quase por igual, o
        lado de fora da curva. Sem curva nem lado mais rápido, o de cima. `bend`: para que lado o caminho faz a curva."""
        speed, mean = np.linalg.norm(move, axis=1), move.mean(0)
        if np.linalg.norm(mean) <= SPIN * speed.mean():                      # gira em volta de si ou está parada: fatia de través no eixo mais comprido
            centered = xy - xy.mean(0)
            across = np.linalg.eigh(centered.T @ centered)[1][:, 1]
            return np.array((across[1], -across[0])), across
        along = mean / max(float(np.linalg.norm(mean)), 1e-12)
        across = np.array((-along[1], along[0]))
        high = xy @ across - (xy @ across).mean()
        side = (high * speed).sum() / max(float((np.abs(high) * speed).sum()), 1e-20)
        if abs(side) < EVEN:
            curve = -(bend @ across) / np.linalg.norm(mean)
            side = curve if abs(curve) > BENT else side if abs(side) > BENT else across @ np.array((0.3, 1.0))
        return along, (across if side >= 0 else -across)

    def _link(self) -> list[np.ndarray]:
        """Junta os segmentos de linhas vizinhas em trechos: (linha, começo, fim). Onde a silhueta se divide, nasce outro."""
        done, open_ = [], []
        for y in range(self.shape[0]):
            edge = np.flatnonzero(np.diff(np.concatenate(([0], self.ids[y] >= 0, [0])).astype(np.int8)))
            free = []
            for a, b in zip(edge[::2], edge[1::2]):
                if free and a - free[-1][1] <= JOIN * RES:
                    free[-1][1] = b
                else:
                    free.append([a, b])
            still = []
            for run in sorted(open_, key=len, reverse=True):
                _y, a, b = run[-1]
                near = max(free, key=lambda s: min(b, s[1]) - max(a, s[0]), default=None)
                if near is not None and min(b, near[1]) > max(a, near[0]):
                    free.remove(near)
                    run.append((y, *near))
                    still.append(run)
                else:
                    done.append(run)
            open_ = still + [[(y, *s)] for s in free]
        runs = [np.array(run, dtype=float) for run in done + open_]
        total = sum((r[:, 2] - r[:, 1]).sum() for r in runs)
        return [r for r in runs if len(r) >= 5 and (r[:, 2] - r[:, 1]).sum() > 0.01 * total]

    def _step(self, y, x, back: float, ahead: float) -> np.ndarray:
        """Quanto andam na tela, em volta da pose, os pontos destes pixels."""
        spot, n = self.pin(y, x), np.arange(len(y))
        return (spot.at(np.full(len(n), self.pose + ahead), n) - spot.at(np.full(len(n), self.pose - back), n))[:, :2]

    def _some(self) -> tuple[np.ndarray, np.ndarray]:
        """(linha, coluna) de uns 400 pixels em grade pelo que aparece da parte: em toda altura, os mesmos lugares da largura."""
        y, x = np.nonzero(self.ids >= 0)
        step = max(round(math.sqrt(len(y) / 400)), 1)
        some = (y % step == step // 2) & (x % step == step // 2)
        return (y[some], x[some] + 0.5) if some.any() else (y, x + 0.5)

    def _rays(self, back: float, ahead: float) -> "Run | None":
        """Quem cresce ou encolhe no lugar, como um soco que vem de frente, abre para todos os lados: cada linha é um raio, do ponto que não anda
        até a borda. Nada, se a parte anda, se gira mais do que cresce ou se só alarga."""
        y, x = self._some()
        move = self._step(y, x, back, ahead) @ np.stack((self.along, self.across), 1) / self.size * RES
        fit = np.linalg.lstsq(np.column_stack((x, y + 0.5, np.ones(len(x)))), move, rcond=None)[0]
        grows, spins = np.linalg.eigvalsh((fit[:2] + fit[:2].T) / 2), abs(fit[0, 1] - fit[1, 0]) / 2
        least = np.abs(grows).min()
        if grows[0] * grows[1] <= 0 or least < 0.4 * np.abs(grows).max() or least < spins:
            return None
        still, turn = -np.linalg.solve(fit[:2].T, fit[2]), np.arange(480) * math.pi / 240
        way, far = np.stack((np.cos(turn), np.sin(turn)), -1), np.arange(0, 1.5 * RES, 0.5)
        col, row = np.moveaxis(np.floor(still + way[:, None] * far[:, None]).astype(int), -1, 0)
        full = (row >= 0) & (row < self.shape[0]) & (col >= 0) & (col < self.shape[1])
        full &= self.ids[row.clip(0, self.shape[0] - 1), col.clip(0, self.shape[1] - 1)] >= 0
        if not full.any(1).all():
            return None
        first, last = far[full.argmax(1)], far[full.shape[1] - 1 - full[:, ::-1].argmax(1)]
        across = np.minimum(last, np.roll(last, 240)) / np.maximum(last, np.roll(last, 240))
        if np.median(across) < 0.3:                                          # o ponto que não anda está quase na beira: ela vai para um lado só
            return None
        high = np.cumsum(last) * math.pi / 240 / RES
        keep = high < high[-1] - 0.03                                        # o último raio não encosta no primeiro
        (x0, y0), (x1, y1) = ((still + way * r[:, None])[keep].T for r in ((first, last) if grows[0] > 0 else (last, first)))
        return Run(self, np.stack((y0, y1), 1), x0, x1, high[keep] - high[0])

    def _oriented(self, run, back: float, ahead: float) -> list["Run"]:
        """Diz de que lado cada linha está vindo. Numa parte que gira em volta de si, uma ponta vai e a outra volta; em cada trecho, a linha 0 é a
        do lado que anda menos, onde fica a junta."""
        n = np.arange(len(run))
        moves = _smooth(self._step(run[:, 0], (run[:, 1] + run[:, 2]) / 2, back, ahead), 6)
        go, far = moves @ self.along, np.linalg.norm(moves, axis=1)
        ahead_of = go >= 0
        out = []
        for rows in np.split(n, np.flatnonzero(np.diff(ahead_of)) + 1):
            if len(rows) >= 4:
                quarter = max(len(rows) // 4, 1)
                if far[rows[:quarter]].mean() > 1.2 * far[rows[-quarter:]].mean():
                    rows = rows[::-1]
                r, forward = run[rows], ahead_of[rows[0]]
                out.append(Run(self, r[:, 0], r[:, 1] if forward else r[:, 2], r[:, 2] if forward else r[:, 1]))
        return out

    def hit(self, y, x) -> np.ndarray:
        """O triângulo embaixo de cada ponto; na borda ou num vão, o do pixel de dentro mais próximo na mesma linha."""
        row = np.clip(np.floor(y).astype(int), 0, self.shape[0] - 1)
        col = np.clip(np.floor(x).astype(int), 0, self.shape[1] - 1)
        if self._filled is None:
            full, cols = self.ids >= 0, np.arange(self.shape[1])
            left = np.maximum.accumulate(np.where(full, cols, -10 ** 6), 1)
            right = np.minimum.accumulate(np.where(full, cols, 10 ** 6)[:, ::-1], 1)[:, ::-1]
            pick = np.where(cols - left <= right - cols, left, right).clip(0, self.shape[1] - 1)
            filled = np.take_along_axis(self.ids, pick, 1)
            self._filled = np.where(filled < 0, max(int(self.ids.max()), 0), filled)
        return self._filled[row, col]

    def weights(self, y, x) -> tuple[np.ndarray, np.ndarray]:
        """(triângulo, pesos dos três cantos) de pontos da silhueta, em pixels. A linha y passa no meio do pixel."""
        tri = self.hit(y, x)
        return tri, barycentric(self.px[self.tris[tri]], np.stack((x, np.floor(y) + 0.5), -1))

    def pin(self, y, x) -> Path:
        """O caminho dos pontos do desenho que estão nestes pixels."""
        tri, w = self.weights(np.asarray(y, dtype=float), np.asarray(x, dtype=float))
        return self.path.pinned(self.tris[tri], w)

    def over(self, xy) -> np.ndarray:
        """A distância até a câmera do que aparece da parte nestes pontos da tela; -inf onde não há nada dela."""
        px = (xy @ np.stack((self.along, self.across), 1) - self.corner) / self.size * RES
        col, row = np.moveaxis(np.floor(px).astype(int), -1, 0)
        inside = (row >= 0) & (row < self.shape[0]) & (col >= 0) & (col < self.shape[1])
        tri = np.where(inside, self.ids[row.clip(0, self.shape[0] - 1), col.clip(0, self.shape[1] - 1)], -1)
        return np.where(tri < 0, -np.inf, (self.depth[self.tris[tri]] * barycentric(self.px[self.tris[tri]], px)).sum(-1))

    def around(self, spots) -> Path:
        """O caminho de pontos da borda, em pixels (x, y), que andam como a superfície que aparece em volta deles.

        Presos ao triângulo de baixo, dariam solavancos: na quina de uma caixa que vira na profundidade, a face da frente vai para um lado e a do
        lado, um fiapo na tela, para o outro. É uma reta ajustada aos pontos em volta: gira, anda e estica exatamente como a parte.
        """
        y, x = self._some()
        d = (np.stack((x, y + 0.5), -1) - spots[:, None]) / (AROUND * RES)
        w = np.exp(-(d ** 2).sum(-1) / 2 + (d ** 2).sum(-1).min(1, keepdims=True) / 2)
        base = np.concatenate((np.ones((*w.shape, 1)), d), -1)
        moment = np.einsum("nk,nki,nkj->nij", w, base, base)
        moment[:, (1, 2), (1, 2)] += 1e-3 * w.sum(1)[:, None]                # num fio, a direção que falta fica parada
        share = np.einsum("nk,nki,ni->nk", w, base, np.linalg.solve(moment, np.tile(np.array((1.0, 0, 0))[:, None], (len(w), 1, 1)))[..., 0])
        return Path(self.path.times, np.einsum("nk,tkc->tnc", share, self.pin(y, x).xy))


class Fan:
    """O leque que um membro abre na tela ao girar numa junta, mesmo quando no meio do golpe ele aponta para a câmera e quase some.

    Cada linha é uma fração do caminho da junta à ponta, pelo meio do membro, e segue o arco dela: as linhas não se cruzam. O fio corre na quina
    de fora da ponta, o limite do que o membro varreu. No vídeo é assim: os tufos do braço ficam no meio dele, e o fio, na quina da mão.
    """

    def __init__(self, track, xy, across):
        high = xy @ across
        rel = high - high.mean()
        tip, middle = (track * rel[:, None]).sum(1) / (rel ** 2).sum(), track.mean(1)          # por instante: quanto se anda na tela ao subir uma linha
        shift, swing = ((v - v.mean(0))[:, :2] for v in (middle, tip))
        rest = -(shift * swing).sum() / max(float((swing ** 2).sum()), 1e-20)                  # a altura que menos anda, contada da do meio
        self.joint = float(high.mean() + np.clip(rest, rel.min(), rel.min() + 0.4 * np.ptp(rel)))
        self.root, self.tall = middle + (self.joint - high.mean()) * tip, float(high.max() - self.joint)
        self.long = self.tall * tip                                          # por instante, da junta à ponta, pelo meio do membro
        self.seen = float(np.linalg.norm(self.long[:, :2], axis=1).min())
        turns = tip[:-1, 0] * tip[1:, 1] - tip[:-1, 1] * tip[1:, 0]
        self.turn, self.steady = (1 if turns.sum() >= 0 else -1), abs(turns.sum()) >= 0.9 * np.abs(turns).sum()
        self.across, self.along = across, self.turn * np.array((-across[1], across[0]))
        self.wide = math.sqrt(12) * float((xy @ self.along).std())
        way, end, chord = _unit(self.long[:, :2]), (self.root + self.long)[:, None, :2], self.long[-1, :2] - self.long[0, :2]
        out = _unit(way + _unit(self.turn * np.array((chord[1], -chord[0]))))                  # para fora do arco: entre o rumo da ponta e o do meio do leque
        more = out * ((track[..., :2] - end) @ out[..., None])[..., 0].max(1)[:, None]
        self.edge = self.long.copy()                                         # por instante, da junta à quina de fora da ponta
        self.edge[:, :2] += more
        self.long[:, :2] += way * (more * way).sum(1)[:, None]

    @classmethod
    def of(cls, track, xy) -> "Fan | None":
        """O leque de pontos que andam por `track` e que na pose do desenho estão em `xy`. Nada, se a parte anda quase por igual, se vai e volta
        no meio do borrão ou se passa na altura da câmera: aí a ponta cruza a junta na tela, e não há leque."""
        far, centered = np.linalg.norm(np.diff(track[..., :2], axis=0), axis=2).sum(0), xy - xy.mean(0)
        slope = np.linalg.lstsq(centered, far - far.mean(), rcond=None)[0]   # a ponta é o lado que anda mais ao todo
        if np.ptp(xy @ slope) <= 0.5 * far.max():
            return None
        across, axis = slope / np.linalg.norm(slope), np.linalg.eigh(centered.T @ centered)[1][:, 1]
        if abs(axis @ across) > 0.8:                                         # o eixo mais comprido, se o membro for mesmo comprido: linhas retas de través
            across = axis * np.sign(axis @ across)
        fan = cls(track, xy, across)
        return fan if fan.steady and fan.seen > OPEN * fan.wide else None

    @property
    def still(self) -> float:
        """A altura em que o rasgo pode começar: em volta da junta o membro nunca sai do lugar, e ali não há o que rasgar."""
        return self.joint + self.tall * min(self.wide / 4 / float(np.linalg.norm(self.long[:, :2], axis=1).min()), 0.5)

    def rows(self, high, long) -> np.ndarray:
        """Por instante, onde ficam na tela as linhas destas alturas, da junta até `long`."""
        return self.root[:, None] + ((high - self.joint) / self.tall).clip(0)[:, None] * long[:, None]


def outlines(inside) -> list[np.ndarray]:
    """Os contornos de fora de uma máscara, em (x, y) de quina de pixel, no sentido dos ponteiros do relógio com y para baixo."""
    full = np.pad(np.asarray(inside, dtype=bool), 1)
    here = full[1:-1, 1:-1]
    nexts: dict[tuple[int, int], list[tuple[int, int]]] = {}
    for beside, (x0, y0), (x1, y1) in ((full[:-2, 1:-1], (0, 0), (1, 0)), (full[1:-1, 2:], (1, 0), (1, 1)),
                                       (full[2:, 1:-1], (1, 1), (0, 1)), (full[1:-1, :-2], (0, 1), (0, 0))):
        for r, c in np.argwhere(here & ~beside).tolist():
            nexts.setdefault((c + x0, r + y0), []).append((c + x1, r + y1))
    out = []
    while nexts:
        start = spot = next(iter(nexts))
        line, way = [], (0, 0)
        while spot in nexts:
            ways = nexts[spot]
            # Onde duas quinas se tocam, vira para dentro: cada pedaço fica com o contorno dele
            pick = max(range(len(ways)), key=lambda i: way[0] * (ways[i][1] - spot[1]) - way[1] * (ways[i][0] - spot[0])) if len(ways) > 1 else 0
            to = ways.pop(pick)
            if not ways:
                del nexts[spot]
            line.append(spot)
            way, spot = (to[0] - spot[0], to[1] - spot[1]), to
            if spot == start:
                break
        ring = np.array(line, dtype=float)
        x, y = ring.T
        if (x * np.roll(y, -1) - np.roll(x, -1) * y).sum() > 0:             # buraco tem o sentido contrário
            out.append(ring)
    return out


class Outline:
    """Um contorno da silhueta: pontos a cada 2 pixels, a normal para fora e o caminho de cada um. É fechado."""

    def __init__(self, cut: Silhouette, ring):
        step = np.linalg.norm(np.roll(ring, -1, 0) - ring, axis=1)
        wide = np.concatenate((ring[-6:], ring, ring[:6]))
        soft = np.stack([np.convolve(wide[:, k], np.ones(9) / 9, "same")[6:-6] for k in range(2)], 1)       # tira a escada dos pixels
        gone = np.concatenate(([0.0], np.cumsum(step)))
        n = max(8, round(gone[-1] / 2))
        at = np.arange(n) * gone[-1] / n
        closed = np.concatenate((soft, soft[:1]))
        self.px = np.stack([np.interp(at, gone, closed[:, k]) for k in range(2)], 1)
        way = np.roll(self.px, -2, 0) - np.roll(self.px, 2, 0)
        way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
        normal = np.stack((way[:, 1], -way[:, 0]), 1)
        self.cut, self.root, self._normal = cut, self.px - normal * 1.5, normal
        self.out, self.way = normal[:, :1] * cut.along + normal[:, 1:] * cut.across, way[:, :1] * cut.along + way[:, 1:] * cut.across
        self.path = cut.around(self.px)
        self.step = float(np.linalg.norm(np.diff(self.px, axis=0), axis=1).mean()) / RES                      # em tamanhos da parte

    def __len__(self) -> int:
        return len(self.px)

    def at(self, t: float) -> np.ndarray:
        return self.path.at(np.full(len(self), t), np.arange(len(self)))

    def back(self, far) -> np.ndarray:
        """De cada ponto, a direção de onde ele estava quando faltava andar `far`, em tamanhos da parte."""
        here = self.at(0.0)[:, :2]
        step = np.linalg.norm(here - self.at(-1.0)[:, :2], axis=1) / self.cut.size
        return _unit(self.path.at(-(far / np.maximum(step, 1e-6)).clip(0.05, 1), np.arange(len(self)))[:, :2] - here)

    def under(self, deep: float) -> np.ndarray:
        """A distância até a câmera da superfície que aparece `deep` para dentro de cada ponto."""
        x, y = (self.px - self._normal * deep * RES).T
        return self.cut.pin(y, x).at(np.zeros(len(self)), np.arange(len(self)))[:, 2:]


class Run:
    """Linhas vizinhas que andam para o mesmo lado: a borda de trás e a da frente de cada uma, e o caminho das duas.

    `tail` e `lead` são colunas da silhueta, e `y`, a linha das duas; nos raios de quem cresce no lugar, cada uma tem a sua, e `high` vem pronto.
    """

    def __init__(self, cut: Silhouette, y, tail, lead, high=None):
        self.cut, self.tail, self.lead, self.rays = cut, tail, lead, high is not None
        self.y = y if self.rays else np.stack((y, y), 1)
        self.high = high if self.rays else np.abs(y - y[0]) / RES            # altura de cada linha, em tamanhos da parte
        self.width = np.hypot(lead - tail, self.y[:, 1] - self.y[:, 0]) / RES
        part = np.linspace(0.02, 0.98, 24)
        tri, w = cut.weights(*(a[:, None] + (b - a)[:, None] * part for a, b in (self.y.T, (tail, lead))))
        self.material = np.array([np.bincount(m).argmax() for m in cut.tri_mat[tri]])
        w = w.clip(0, 1)
        near = ((cut.depth[cut.tris[tri]] * w).sum(-1) / w.sum(-1)).min(1)
        self.root = 0.0                                                      # a altura em que o rasgo pode começar
        if cut.fan is None:
            self.back, self.front = self.outer = tuple(self._edge(cut.pin(y, x), near, cut.pose) for y, x in zip(self.y.T, (tail, lead)))
        else:
            high = cut.low + y / RES * cut.size
            middle, corner = (self._edge(Path(cut.path.times, cut.fan.rows(high, long)), near, cut.pose) for long in (cut.fan.long, cut.fan.edge))
            self.back, self.front, self.outer = middle, middle, (corner, corner)                # as bordas por onde o fio corre
            self.root = float(np.interp(cut.fan.still, high, self.high))

    @staticmethod
    def _edge(path: Path, near, pose: float) -> Path:
        """O caminho de uma borda, sem degrau de pixel e na distância do ponto da linha mais perto da câmera.

        A borda de um membro redondo fica atrás da frente dele: na distância dela, o rasgo entraria no corpo que está atrás.
        """
        xy, n = path.xy.copy(), len(near)
        if xy.shape[2] == 3:
            xy[..., 2] += near - path.at(np.full(n, pose), np.arange(n))[:, 2]
        return Path(path.times, _smooth(xy.transpose(1, 0, 2), 3).transpose(1, 0, 2))

    @property
    def height(self) -> float:
        return float(self.high[-1])

    def edge(self, path: Path, high, t):
        """Um ponto da borda `path` na altura e no instante pedidos."""
        x = np.interp(high, self.high, np.arange(len(self.high)))
        i = np.minimum(np.floor(x).astype(int), len(self.high) - 2).clip(0)
        f = (x - i)[..., None]
        return path.at(t, i) * (1 - f) + path.at(t, i + 1) * f

    def bands(self, least: float) -> list[tuple[float, float]]:
        """As alturas em que o desenho troca de cor. Faixa mais fina que `least` fica com a vizinha."""
        cuts = [0, *(np.flatnonzero(np.diff(self.material)) + 1), len(self.high)]
        spans = [[a, b] for a, b in zip(cuts, cuts[1:])]
        while len(spans) > 1:
            thin = min(range(len(spans)), key=lambda i: spans[i][1] - spans[i][0])
            if (spans[thin][1] - spans[thin][0]) / RES >= least:
                break
            to = max((i for i in (thin - 1, thin + 1) if 0 <= i < len(spans)), key=lambda i: spans[i][1] - spans[i][0])
            spans[to] = [min(spans[to][0], spans[thin][0]), max(spans[to][1], spans[thin][1])]
            del spans[thin]
        return [(float(self.high[a]), float(self.high[b - 1])) for a, b in spans]


class Sweep:
    """O caminho de um trecho, da borda de trás no começo (q = 0) à da frente no fim (q = 1).

    q conta caminho andado, e não tempo: um golpe que acelera não amontoa o rasgo no começo.
    """

    def __init__(self, run: Run, reach: float, wire: bool = False):
        self.run, self.middle, self.half = run, 0.0, reach                   # vai do instante middle - half ao middle + half
        self.first, self.last = run.outer if wire else (run.back, run.front)
        self.turns = run.cut.fan is None and not run.rays and self._turn(reach)
        u = np.linspace(0, 1, 65)
        rows = np.linspace(0, run.height, 17)
        steps = np.linalg.norm(np.diff(self._spot(*np.meshgrid(rows, u, indexing="ij"))[..., :2], axis=1), axis=-1) / run.cut.size
        self.rows, self.length = rows, steps.sum(1)                          # caminho de cada linha, com a largura dela
        gone = np.concatenate(([0.0], np.cumsum(steps.sum(0))))
        self._u, self._q = u, gone / max(gone[-1], 1e-12) + np.arange(65) * 1e-9
        self._q /= self._q[-1]

    def _turn(self, reach: float) -> bool:
        """Quem gira na profundidade alarga e estreita na tela, e as bordas dele trocam de lado ou voltam pelo mesmo caminho. O rasgo vai então do
        ponto mais atrás ao mais à frente a que alguma delas chega. Diz se um deles fica no meio do tempo: a parte gira sem sair muito do lugar."""
        run, t = self.run, np.linspace(-reach, reach, 33)
        n = np.arange(len(run.high))
        back, front = (path.at(np.repeat(t[:, None], len(n), 1), n)[..., :2] for path in (run.back, run.front))
        wide = np.linalg.norm(front - back, axis=2).mean(1)
        if wide.min() > 0.7 * wide.max():
            return False
        way = run.cut.along if (run.lead - run.tail).mean() >= 0 else -run.cut.along
        edges, least = np.stack((back, front)) @ way, 0.05 * run.cut.size
        low, top = (pick(edges.mean(2), 0) for pick in (np.min, np.max))
        i = 0 if low[0] <= low.min() + least else int(low.argmin())
        j = len(t) - 1 if top[-1] >= top.max() - least else int(top.argmax())
        self.first, self.last = ((run.back, run.front)[int(pick(edges.mean(2)[:, k]))] for pick, k in ((np.argmin, i), (np.argmax, j)))
        self.middle, self.half = float(t[i] + t[j]) / 2, float(t[j] - t[i]) / 2
        return bool(i > 0 or j < len(t) - 1)

    def _spot(self, high, u):
        t, w = self.middle + self.half * (2 * u - 1), u.clip(0, 1)[..., None]
        return self.run.edge(self.first, high, t) * (1 - w) + self.run.edge(self.last, high, t) * w

    def u(self, q):
        """A fração do tempo em que a parte chega à fração `q` do caminho."""
        return np.interp(q, self._q, self._u)

    def at(self, high, q):
        """O ponto da tela na altura e na fração do caminho pedidas. Fora de 0 a 1 segue reto: o movimento de antes já é outro."""
        high, q = np.broadcast_arrays(np.asarray(high, dtype=float), np.asarray(q, dtype=float))
        spot, over = self._spot(high, self.u(q)), np.where(q < 0, q, np.maximum(q - 1, 0))
        if over.any():
            near = np.where(q < 0, 0.04, 0.96)
            slope = (spot - self._spot(high, self.u(near))) / np.where(q < 0, -0.04, 0.04)[..., None]
            spot = spot + np.where(over != 0, over, 0)[..., None] * slope
        return spot

    def far(self, high):
        """Quanto a linha percorre, em tamanhos da parte, contando a largura dela."""
        return np.interp(high, self.rows, self.length)

    def moved(self, high):
        """Quanto ela anda de fato, sem a largura."""
        wide = self.run.cut.fan is None and not self.turns and self.first is self.run.back and self.last is self.run.front
        return (self.far(high) - np.interp(high, self.run.high, self.run.width) * wide).clip(0)

    def spread(self, q: float) -> tuple[np.ndarray, np.ndarray]:
        """(alturas, a que distância elas ficam da raiz na tela) num ponto do caminho: no leque de um membro que aponta para a câmera, elas se apertam."""
        rows = np.linspace(self.run.root, self.run.height, 17)
        spot = self.at(rows, np.full(len(rows), q))[:, :2]
        return rows, np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(spot, axis=0), axis=1)))) / self.run.cut.size

    def source(self, high, q):
        """(linha, coluna) do pixel do desenho que dá a cor deste ponto."""
        n, w = np.arange(len(self.run.high)), self.u(q).clip(0, 1)
        x = np.interp(high, self.run.high, n)
        (y0, y1), tail, lead = (np.interp(x, n, y) for y in self.run.y.T), np.interp(x, n, self.run.tail), np.interp(x, n, self.run.lead)
        return np.round(y0 + (y1 - y0) * w), tail + (lead - tail) * w


def sizes(xy) -> np.ndarray:
    """O maior comprimento do desenho em qualquer direção, por instante: não muda se ele gira. xy: (instantes, pontos, 2)."""
    turn = np.linspace(0, math.pi, 16, endpoint=False)
    along = xy @ np.stack((np.cos(turn), np.sin(turn)))
    return np.maximum((along.max(1) - along.min(1)).max(-1), 1e-9)
