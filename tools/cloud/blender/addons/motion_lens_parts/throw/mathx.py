"""Matemática vetorizada dos arremessos: rotações, interpolação sem inventar suavidade e silhuetas."""
from __future__ import annotations

import numpy as np


def wrap_deg(angle):
    """Ângulo equivalente em (-180, 180]."""
    return -((-np.asarray(angle, dtype=np.float64) + 180.0) % 360.0 - 180.0)


def angle_deg(vec) -> np.ndarray:
    """Direção na tela: 0 = direita, -90 = para cima (o Y da tela cresce para baixo)."""
    v = np.asarray(vec, dtype=np.float64)
    return np.degrees(np.arctan2(v[..., 1], v[..., 0]))


def norm(vec) -> np.ndarray:
    return np.linalg.norm(np.asarray(vec, dtype=np.float64), axis=-1)


def nearest_on_segment(p, a, b) -> np.ndarray:
    """Ponto do segmento a-b mais perto de p."""
    way = b - a
    return a + float(np.clip((p - a) @ way / max(float(way @ way), 1e-18), 0.0, 1.0)) * way


def unit(vec) -> np.ndarray:
    v = np.asarray(vec, dtype=np.float64)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def smoothstep(lo: float, hi: float, x):
    u = np.clip((np.asarray(x, dtype=np.float64) - lo) / (hi - lo), 0.0, 1.0)
    return u * u * (3.0 - 2.0 * u)


# ------------------------------------------------------------------ quaternions (w, x, y, z)

def quat_mul(a, b) -> np.ndarray:
    a, b = np.asarray(a, dtype=np.float64), np.asarray(b, dtype=np.float64)
    aw, ax, ay, az = np.moveaxis(a, -1, 0)
    bw, bx, by, bz = np.moveaxis(b, -1, 0)
    return np.stack((
        aw * bw - ax * bx - ay * by - az * bz,
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
    ), axis=-1)


def quat_conj(q) -> np.ndarray:
    return np.asarray(q, dtype=np.float64) * np.array([1.0, -1.0, -1.0, -1.0])


def quat_axis(axis, degrees) -> np.ndarray:
    """Rotação de `degrees` graus em torno de `axis`."""
    half = np.radians(np.asarray(degrees, dtype=np.float64)) * 0.5
    return np.concatenate((np.cos(half)[..., None], np.sin(half)[..., None] * unit(axis)), axis=-1)


def quat_from_matrix(mats) -> np.ndarray:
    """Matrizes de rotação pura (..., 3, 3) para quaternions, estável em qualquer ângulo."""
    m = np.asarray(mats, dtype=np.float64)
    k = np.empty(m.shape[:-2] + (4, 4), dtype=np.float64)
    xx, yy, zz = m[..., 0, 0], m[..., 1, 1], m[..., 2, 2]
    k[..., 0, 0] = xx + yy + zz
    k[..., 1, 1] = xx - yy - zz
    k[..., 2, 2] = yy - xx - zz
    k[..., 3, 3] = zz - xx - yy
    k[..., 0, 1] = k[..., 1, 0] = m[..., 2, 1] - m[..., 1, 2]
    k[..., 0, 2] = k[..., 2, 0] = m[..., 0, 2] - m[..., 2, 0]
    k[..., 0, 3] = k[..., 3, 0] = m[..., 1, 0] - m[..., 0, 1]
    k[..., 1, 2] = k[..., 2, 1] = m[..., 1, 0] + m[..., 0, 1]
    k[..., 1, 3] = k[..., 3, 1] = m[..., 0, 2] + m[..., 2, 0]
    k[..., 2, 3] = k[..., 3, 2] = m[..., 2, 1] + m[..., 1, 2]
    _vals, vecs = np.linalg.eigh(k)
    q = vecs[..., :, 3]
    return np.where(q[..., :1] < 0.0, -q, q)


def quat_to_matrix(q) -> np.ndarray:
    w, x, y, z = np.moveaxis(unit(q), -1, 0)
    out = np.empty(w.shape + (3, 3), dtype=np.float64)
    out[..., 0, 0] = 1.0 - 2.0 * (y * y + z * z)
    out[..., 0, 1] = 2.0 * (x * y - w * z)
    out[..., 0, 2] = 2.0 * (x * z + w * y)
    out[..., 1, 0] = 2.0 * (x * y + w * z)
    out[..., 1, 1] = 1.0 - 2.0 * (x * x + z * z)
    out[..., 1, 2] = 2.0 * (y * z - w * x)
    out[..., 2, 0] = 2.0 * (x * z - w * y)
    out[..., 2, 1] = 2.0 * (y * z + w * x)
    out[..., 2, 2] = 1.0 - 2.0 * (x * x + y * y)
    return out


def quat_align(q) -> np.ndarray:
    """q e -q são a mesma rotação: escolhe os sinais que não pulam de um quadro para o outro."""
    q = np.array(q, dtype=np.float64)
    if len(q) < 2:
        return q
    flips = np.where(np.einsum("ij,ij->i", q[1:], q[:-1]) < 0.0, -1.0, 1.0)
    q[1:] *= np.cumprod(flips)[:, None]
    return q


def quat_log(q) -> np.ndarray:
    """Vetor de rotação (radianos) pelo caminho mais curto."""
    q = np.asarray(q, dtype=np.float64)
    q = np.where(q[..., :1] < 0.0, -q, q)
    s = np.linalg.norm(q[..., 1:], axis=-1, keepdims=True)
    ang = 2.0 * np.arctan2(s, q[..., :1])
    return q[..., 1:] * np.where(s > 1e-12, ang / np.maximum(s, 1e-12), 2.0)


def quat_exp(vec) -> np.ndarray:
    v = np.asarray(vec, dtype=np.float64)
    a = np.linalg.norm(v, axis=-1, keepdims=True)
    k = np.where(a > 1e-9, np.sin(a * 0.5) / np.maximum(a, 1e-12), 0.5)
    return np.concatenate((np.cos(a * 0.5), v * k), axis=-1)


def rotation_steps(quats, local: bool = False) -> np.ndarray:
    """Vetor de rotação (radianos) de cada quadro para o seguinte, no mundo ou nos eixos do objeto. (N-1, 3)"""
    q = np.asarray(quats, dtype=np.float64)
    if local:
        return quat_log(quat_mul(quat_conj(q[:-1]), q[1:]))
    return quat_log(quat_mul(q[1:], quat_conj(q[:-1])))


def whole_steps(dense, each: int) -> np.ndarray:
    """Os passos de rotação entre uma amostra e outra `each` à frente, contando as voltas do caminho: uma peça que gira mais de meia volta por passo
    não vira para o lado contrário. `dense` traz as poses do meio."""
    fine = rotation_steps(dense)
    path = np.add.reduceat(fine, np.arange(0, len(fine), each), axis=0)
    short = rotation_steps(np.asarray(dense)[::each])
    size = norm(short)[:, None]
    way = np.where(size > 1e-9, short / np.maximum(size, 1e-9), unit(path + 1e-30))
    return short + way * 2.0 * np.pi * np.rint(np.sum((path - short) * way, axis=1) / (2.0 * np.pi))[:, None]


def around(t, width: float, rows: int = 256):
    """O peso gaussiano de `width` segundos em volta de cada instante, aos blocos: (linhas, vizinhos, pesos).

    Além de 9 larguras o peso fica abaixo da precisão do número: fora da conta, uma animação longa custa por quadro, e não
    pelo quadrado deles. `t` em ordem crescente.
    """
    for i in range(0, len(t), rows):
        own = slice(i, min(i + rows, len(t)))
        near = slice(int(np.searchsorted(t, t[own.start] - 9.0 * width)), int(np.searchsorted(t, t[own.stop - 1] + 9.0 * width, "right")))
        yield own, near, np.exp(-0.5 * ((t[own, None] - t[None, near]) / width) ** 2)


def outer(vec) -> np.ndarray:
    """Produto de cada vetor por ele mesmo, em linha: (N, 9)."""
    return (vec[:, :, None] * vec[:, None, :]).reshape(-1, 9)


def mean_normals(normals, t, width: float) -> np.ndarray:
    """Normal média do plano de uma carta em volta de cada instante, com peso gaussiano de `width` segundos.

    n e -n contam igual: a carta que vira de costas não troca o sinal nem o eixo, e o giro dela continua sendo lido em
    torno da mesma direção. O sinal do conjunto é livre: quem chama escolhe o lado.
    """
    n, t = np.asarray(normals, dtype=np.float64), np.asarray(t, dtype=np.float64)
    each = outer(n)
    _vals, vecs = np.linalg.eigh(np.concatenate([weight @ each[near] for _own, near, weight in around(t, width)]).reshape(-1, 3, 3))
    axis = vecs[:, :, 2]
    axis[1:] *= np.cumprod(np.where(np.sum(axis[1:] * axis[:-1], axis=1) < 0.0, -1.0, 1.0))[:, None]
    return axis


def angle_between_quats(a, b) -> np.ndarray:
    """Ângulo em graus entre duas rotações, sem se importar com o sinal do quaternion."""
    a, b = unit(a), unit(b)
    # atan2 em vez de acos: exato mesmo para ângulos de milésimos de grau
    diff = quat_mul(quat_conj(a), b)
    return np.degrees(2.0 * np.arctan2(np.linalg.norm(diff[..., 1:], axis=-1), np.abs(diff[..., 0])))


# ------------------------------------------------------------------ rotação de matriz esticada

def _unmirrored(mats) -> np.ndarray:
    """Matriz espelhada não tem rotação própria: o espelho sai pelo eixo X, sempre o mesmo, para o giro não pular."""
    m = np.array(mats, dtype=np.float64)
    m[np.linalg.det(m) < 0.0, :, 0] *= -1.0
    return m


def split_card(base) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Separa rotação, tamanho e esticão de uma carta que o jogo estica no plano dela.

    A normal (eixo Z) nunca é esticada, e o que sobra no plano é rotação vezes uma matriz simétrica: a
    decomposição polar 2D recupera a rotação exata, coisa que ortogonalizar a matriz não faz.
    Devolve rotação (N, 3, 3), tamanho (N,) e a matriz simétrica do esticão no plano (N, 2, 2), já sem o tamanho.
    """
    m = _unmirrored(base)
    size = np.linalg.norm(m[..., :, 2], axis=-1)
    normal = m[..., :, 2] / np.maximum(size, 1e-12)[..., None]
    # Base qualquer do plano, bem condicionada: parte do eixo do mundo menos alinhado com a normal
    pick = np.argmin(np.abs(normal), axis=-1)
    helper = np.eye(3)[pick]
    u = unit(np.cross(helper, normal))
    v = np.cross(normal, u)
    x, y = m[..., :, 0], m[..., :, 1]
    a = np.empty(m.shape[:-2] + (2, 2), dtype=np.float64)
    a[..., 0, 0] = np.sum(u * x, axis=-1)
    a[..., 0, 1] = np.sum(u * y, axis=-1)
    a[..., 1, 0] = np.sum(v * x, axis=-1)
    a[..., 1, 1] = np.sum(v * y, axis=-1)
    uu, _s, vt = np.linalg.svd(a)
    r2 = uu @ vt
    # Plano sem área: a conta pode devolver um espelho em vez de uma rotação
    r2[np.linalg.det(r2) < 0.0, :, 1] *= -1.0
    rot = np.empty_like(m)
    rot[..., :, 0] = u * r2[..., 0, 0, None] + v * r2[..., 1, 0, None]
    rot[..., :, 1] = u * r2[..., 0, 1, None] + v * r2[..., 1, 1, None]
    rot[..., :, 2] = normal
    sym = np.swapaxes(r2, -1, -2) @ a / np.maximum(size, 1e-12)[..., None, None]
    return rot, size, 0.5 * (sym + np.swapaxes(sym, -1, -2))


def split_polar(base) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """O mesmo para um objeto qualquer: polar 3D. O tamanho é a raiz cúbica do volume."""
    m = _unmirrored(base)
    uu, s, vt = np.linalg.svd(m)
    det = np.linalg.det(uu @ vt)
    sign = np.ones(s.shape)
    sign[..., 2] = np.where(det < 0.0, -1.0, 1.0)
    rot = (uu * sign[..., None, :]) @ vt
    size = np.cbrt(np.maximum(np.prod(s, axis=-1), 1e-36))
    sym = np.swapaxes(rot, -1, -2) @ m / size[..., None, None]
    return rot, size, 0.5 * (sym + np.swapaxes(sym, -1, -2))[..., :2, :2]


# ------------------------------------------------------------------ interpolação

def tangents(t, y) -> np.ndarray:
    """Derivada em cada amostra por parábola de 3 pontos; nas pontas, parábola de um lado só."""
    t = np.asarray(t, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    n = len(t)
    if n == 1:
        return np.zeros_like(y)
    shape = (-1,) + (1,) * (y.ndim - 1)
    h = np.diff(t).reshape(shape)
    d = np.diff(y, axis=0) / h
    if n == 2:
        return np.concatenate((d, d), axis=0)
    out = np.empty_like(y)
    out[1:-1] = (d[:-1] * h[1:] + d[1:] * h[:-1]) / (h[1:] + h[:-1])
    out[0] = d[0] + (d[0] - d[1]) * h[0] / (h[0] + h[1])
    out[-1] = d[-1] + (d[-1] - d[-2]) * h[-1] / (h[-1] + h[-2])
    return out


def interp(t, y, at, slope: bool = False) -> np.ndarray:
    """Curva cúbica pelas amostras (Hermite). Fora do intervalo, segura a ponta. `slope` devolve a derivada."""
    t = np.asarray(t, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    at = np.atleast_1d(np.asarray(at, dtype=np.float64))
    shape = (-1,) + (1,) * (y.ndim - 1)
    if len(t) == 1:
        return np.zeros((len(at),) + y.shape[1:]) if slope else np.repeat(y, len(at), axis=0)
    m = tangents(t, y)
    i = np.clip(np.searchsorted(t, at, side="right") - 1, 0, len(t) - 2)
    h = t[i + 1] - t[i]
    u = np.clip((at - t[i]) / h, 0.0, 1.0)
    h, u = h.reshape(shape), u.reshape(shape)
    if slope:
        return (
            y[i] * (6.0 * u * u - 6.0 * u) / h
            + m[i] * (3.0 * u * u - 4.0 * u + 1.0)
            + y[i + 1] * (6.0 * u - 6.0 * u * u) / h
            + m[i + 1] * (3.0 * u * u - 2.0 * u)
        )
    return (
        y[i] * (1.0 + 2.0 * u) * (1.0 - u) ** 2
        + m[i] * h * u * (1.0 - u) ** 2
        + y[i + 1] * u * u * (3.0 - 2.0 * u)
        + m[i + 1] * h * u * u * (u - 1.0)
    )


def interp_quats(t, quats, at) -> np.ndarray:
    """Rotação entre amostras: cúbica no ângulo, sem trocar de caminho nem depender do sinal de q."""
    t = np.asarray(t, dtype=np.float64)
    q = quat_align(quats)
    at = np.atleast_1d(np.asarray(at, dtype=np.float64))
    if len(t) == 1:
        return np.repeat(q, len(at), axis=0)
    h = np.diff(t)
    steps = rotation_steps(q, local=True)          # rotação de cada intervalo, nos eixos do objeto
    rate = steps / h[:, None]
    w = np.empty_like(q[:, 1:])                    # velocidade angular em cada amostra
    if len(t) == 2:
        w[:] = rate[0]
    else:
        w[1:-1] = (rate[:-1] * h[1:, None] + rate[1:] * h[:-1, None]) / (h[1:] + h[:-1])[:, None]
        w[0] = rate[0] + (rate[0] - rate[1]) * h[0] / (h[0] + h[1])
        w[-1] = rate[-1] + (rate[-1] - rate[-2]) * h[-1] / (h[-1] + h[-2])
        # Na ponta a parábola adivinha: um giro que acelera do zero, com poucas amostras, sairia andando para trás.
        # Volta que nenhuma amostra mostra não existe
        for end, inner in ((0, 1), (-1, -2)):
            back = min(float(w[end] @ rate[end]), 0.0)
            w[end] -= rate[end] * back / max(float(rate[end] @ rate[end]), 1e-18)
            # Acima de três vezes o ritmo do intervalo, a cúbica recua antes de avançar (Fritsch-Carlson)
            for k in (end, inner):
                w[k] *= min(1.0, 3.0 * float(norm(rate[end])) / max(float(norm(w[k])), 1e-12))
    i = np.clip(np.searchsorted(t, at, side="right") - 1, 0, len(t) - 2)
    hi = h[i][:, None]
    u = np.clip((at - t[i]) / h[i], 0.0, 1.0)[:, None]
    vec = w[i] * hi * u * (1.0 - u) ** 2 + steps[i] * u * u * (3.0 - 2.0 * u) + w[i + 1] * hi * u * u * (u - 1.0)
    return quat_align(unit(quat_mul(q[i], quat_exp(vec))))


# ------------------------------------------------------------------ silhuetas na tela

def hull(points) -> np.ndarray:
    """Contorno convexo de pontos 2D, no sentido em que a área com sinal é positiva."""
    pts = sorted(set(map(tuple, np.round(np.asarray(points, dtype=np.float64), 6).tolist())))
    if len(pts) < 3:
        return np.array(pts, dtype=np.float64)

    def half(seq):
        out: list[tuple[float, float]] = []
        for p in seq:
            while len(out) >= 2 and (
                (out[-1][0] - out[-2][0]) * (p[1] - out[-2][1]) - (out[-1][1] - out[-2][1]) * (p[0] - out[-2][0])
            ) <= 0.0:
                out.pop()
            out.append(p)
        return out

    lower, upper = half(pts), half(reversed(pts))
    return np.array(lower[:-1] + upper[:-1], dtype=np.float64)


def area(poly) -> float:
    p = np.asarray(poly, dtype=np.float64)
    if len(p) < 3:
        return 0.0
    q = np.roll(p, -1, axis=0)
    return float(0.5 * abs(np.sum(p[:, 0] * q[:, 1] - q[:, 0] * p[:, 1])))


def overlap_area(a, b) -> float:
    """Área comum de dois contornos convexos dados por `hull`."""
    out = [tuple(p) for p in np.asarray(a, dtype=np.float64)]
    clip = np.asarray(b, dtype=np.float64)
    if len(out) < 3 or len(clip) < 3:
        return 0.0
    for i in range(len(clip)):
        p, q = clip[i], clip[(i + 1) % len(clip)]
        ex, ey = q[0] - p[0], q[1] - p[1]
        side = [ex * (v[1] - p[1]) - ey * (v[0] - p[0]) for v in out]
        new: list[tuple[float, float]] = []
        for j, v in enumerate(out):
            w, sv, sw = out[(j + 1) % len(out)], side[j], side[(j + 1) % len(out)]
            if sv >= 0.0:
                new.append(v)
            if (sv > 0.0 > sw) or (sv < 0.0 < sw):
                k = sv / (sv - sw)
                new.append((v[0] + (w[0] - v[0]) * k, v[1] + (w[1] - v[1]) * k))
        out = new
        if len(out) < 3:
            return 0.0
    return area(out)
