"""Antecipação e continuidade: o recuo antes da ação, o quanto ela passa do ponto, como assenta e em que ordem as partes param.

Distâncias em tamanhos do corpo (S) e tempos em segundos. `intencionais` são trechos parados ou de volta que fazem parte da ação:
[linha inicial, linha final, recuo | segurada | ultrapassagem | assentamento | repouso], para outras medidas não os acusarem.

Lê do contrato: ciclo, mecanico, vivo, passivas, ativas, rigidas (nomes de correntes) e contatos (segundos).
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any

import numpy as np

from .clip import EPS, Clip, alert, drawings, smooth, unit
from .poses import Poses, find_poses

LIMITS: dict[str, tuple[float, str, str]] = {
    "acao_velocidade": (.5, "S/s", "movimento mais lento que isto é atuação ou respiração, não uma ação"),
    "acao_tamanho": (.08, "S", "deslocamento mínimo de uma ação"),
    "rapida_s": (.25, "s", "Lasseter: quanto mais rápida a ação, maior o preparo; a saída de 3 a 4 quadros dele cabe aqui com folga"),
    "rapida_velocidade": (3.0, "S/s", "velocidade que pede preparo mesmo numa ação mais longa"),
    "saida_seca_s": (.08, "s", "de 10% a 50% da velocidade máxima; saída mais macia que isto, ou uma queda livre, já avisa sozinha"),
    "preparo": (.03, "fração da ação", "acima do maior resíduo medido em movimentos sem preparo (1,5%)"),
    "vaivem": (.6, "fração da ação", "recuo deste tamanho é balanço ou mudança de direção, não preparo"),
    "olhar_antes_s": (1.0, "s", "qualquer mudança de pose neste tempo conta como preparo"),
    "buscar_recuo_s": (3.0, "s", "um golpe carregado pode segurar o recuo por mais de 2 s"),
    "recuo_dura_s": (1.0, "s", "recuo mais longo que isto é deriva da pose e não entra nos trechos intencionais"),
    "propria": (.5, "fração da ação", "a corrente que faz menos da metade do que anda está sendo levada pelo corpo"),
    "segurada_anda": (.1, "fração da ação", "a parte que anda mais que isto entre o recuo e a ação não está segurada"),
    "leva_a_outra_s": (.5, "s", "ação seguida de outra maior neste tempo é o preparo dela (agachar e pular)"),
    "clipe_antes_s": (.25, "s", "com menos que isto antes da ação, o preparo pode estar fora do clipe"),
    "espalhamento_s": (.034, "s", "2 quadros a 60 fps; bacia e tronco param a cerca de 0,033 s um do outro num arremesso real"),
    "queda_seca_s": (.08, "s", "de 50% a 10% da velocidade máxima; freada mais longa que isto é macia e não lê como parada seca"),
    "ultrapassa": (.02, "fração da ação", "faixa de 2% usada para dizer que algo assentou"),
    "repouso_s": (.25, "s", "corpo quieto por este tempo é um repouso de verdade"),
    "rebotes": (3, "vezes", "mais voltas que isto parecem mola solta"),
    "decaimento": (.8, "fração", "cada volta com mais de 80% da anterior: amortecimento perto de 0,07"),
    "padrao": (.8, "fração das ações", "o mesmo alerta em quase tudo é estilo ou chave automática: vira um aviso só"),
    "base_anda": (.15, "S", "a base da corrente precisa andar isto para a corrente ter o que arrastar"),
    "dobra_minima": (3.0, "graus", "abaixo disto a corrente anda como uma peça só"),
    "dobra_por_elo": (10.0, "graus", "dobra a partir da qual se compara o instante de cada elo"),
    "juntos_s": (.01, "s", "erro da medida de atraso entre elos a 24 fps, com folga"),
    "correlacao": (.94, "0 a 1", "elos com o mesmo movimento"),
    "ponta_lidera_s": (.02, "s por elo", "meio quadro a 24 fps"),
    "fps_ordem": (20, "desenhos/s", "abaixo disto a diferença entre as partes é menor que um desenho"),
}


def limit(name: str) -> float:
    return LIMITS[name][0]


def _n(value: Any, places: int = 3) -> float | None:
    return None if value is None or not np.isfinite(value) else round(float(value), places)


# ---------------------------------------------------------------- dados: desenhos reais, voltas e canais

@dataclass
class _Track:
    """O clipe em tamanhos do corpo, um passo por desenho; em ciclo, três voltas, e vale a do meio."""
    fps: float
    start: float                          # linha do clipe no passo 0 da volta que vale
    step: float                           # linhas do clipe por passo
    lap: int                              # passos de uma volta; 0 = não é ciclo
    heads: np.ndarray
    tails: np.ndarray
    spin: np.ndarray                      # (n-1, B, 3) rotação de cada passo, no mundo, em rad

    def row(self, i: float) -> float:
        return self.start + self.step * (i - self.lap)


def _log(turns: np.ndarray) -> np.ndarray:
    d = turns[1:] @ np.swapaxes(turns[:-1], -1, -2)
    v = np.stack([d[..., 2, 1] - d[..., 1, 2], d[..., 0, 2] - d[..., 2, 0], d[..., 1, 0] - d[..., 0, 1]], -1) / 2
    s = np.linalg.norm(v, axis=-1)
    return v * (np.arctan2(s, (np.trace(d, axis1=-2, axis2=-1) - 1) / 2) / np.maximum(s, EPS))[..., None]


def _swing(ahead: np.ndarray) -> np.ndarray:
    c = np.cross(ahead[:-1], ahead[1:])
    s = np.linalg.norm(c, axis=-1)
    return c * (np.arctan2(s, (ahead[:-1] * ahead[1:]).sum(-1)) / np.maximum(s, EPS))[..., None]


def _track(clip: Clip, cycle: bool) -> _Track:
    n, d = clip.count, drawings(clip)
    k = max(1, int(round(clip.fps / d.per_second))) if d.stepped else 1
    heads, tails, turns, at = clip.heads / clip.size, clip.tails / clip.size, clip.turns, np.arange(n, dtype=float)
    if k > 1:
        at = np.linspace(0, n - 1, int(round((n - 1) / k)) + 1) if cycle else np.arange(d.rows[1] % k, n, k, dtype=float)
        x, y = [], []                     # cada desenho vale no quadro em que aparece; segurado além do passo, só muda no último passo
        for a, b in zip(d.rows, np.r_[d.rows[1:], n]):
            x, y = x + [a], y + [a]
            if b - a > k:
                x, y = x + [b - k], y + [a]
        i = np.clip(np.searchsorted(x, at, "right") - 1, 0, len(x) - 2)
        x, y = np.array(x, float), np.array(y)
        f = np.clip((at - x[i]) / (x[i + 1] - x[i]), 0, 1)
        mix = lambda v: v[y[i]] * (1 - f).reshape(-1, *[1] * (v.ndim - 1)) + v[y[i + 1]] * f.reshape(-1, *[1] * (v.ndim - 1))    # noqa: E731
        heads, tails, turns = mix(heads), mix(tails), None if turns is None else mix(turns)
        if turns is not None:
            u, _, v = np.linalg.svd(turns)
            turns = u @ v
    spin = _swing(unit(tails - heads)) if turns is None else _log(turns)
    step = (at[-1] - at[0]) / max(len(at) - 1, 1) if cycle else float(k)
    lap = len(at) - 1 if cycle else 0
    if lap:
        three = lambda v: np.concatenate([v[:-1] - (v[-1] - v[0]), v[:-1], v + (v[-1] - v[0])])      # noqa: E731
        heads, tails, spin = three(heads), three(tails), np.concatenate([spin] * 3)
    return _Track(clip.fps / step, float(at[0]), step, lap, heads, tails, spin)


def _calm(v: np.ndarray, fps: float) -> np.ndarray:
    return smooth(v, .02 * fps) if .02 * fps >= .95 else v


def _velocity(y: np.ndarray, fps: float) -> np.ndarray:
    return _calm(np.diff(y, axis=0) * fps, fps)


def _names(clip: Clip, key: str) -> set[str]:
    return set(clip.contract.get(key) or ())


def _passive(clip: Clip) -> set[str]:
    auto = {c for c in clip.chains if c.startswith(("Tail", "Secondary_"))}
    return (auto | (_names(clip, "passivas") & set(clip.chains))) - _names(clip, "ativas") - _names(clip, "rigidas")


def _before(clip: Clip) -> list[int]:
    """A peça a que cada osso se compara: o elo anterior da corrente, mesmo que os elos sejam irmãos; fora dela, o pai."""
    out = list(clip.parents)
    done: set[int] = set()
    for chain in clip.chains.values():
        for a, b in zip(chain, chain[1:]):
            i, j = clip.index(a), clip.index(b)
            up, k = {j}, i
            while k >= 0 and k not in up:
                up.add(k)
                k = out[k]
            if j not in done and k < 0:
                out[j] = i
                done.add(j)
    return out


@dataclass
class _Own:
    """Movimento próprio: quanto cada osso gira e se desloca em relação à peça anterior, em S."""
    spin: np.ndarray                      # (n-1, B, 3) rad por passo
    parts: list[tuple[int, np.ndarray]]   # osso, velocidade (n-1, 3) em S/s
    before: list[int]                     # a peça anterior de cada osso; -1 = nenhuma


def _own(clip: Clip, t: _Track, before: list[int]) -> _Own:
    spin, parts = t.spin.copy(), []
    lever = np.zeros(len(before))
    for b in range(len(before)):
        k = b
        while k >= 0:
            lever[k] = max(lever[k], np.median(np.linalg.norm(t.tails[:, b] - t.heads[:, k], axis=1)))
            k = before[k]
    for b, p in enumerate(before):
        slide = np.diff(t.heads[:, b], axis=0)
        if p >= 0:
            spin[:, b] -= t.spin[:, p]
            arm = t.heads[:, b] - t.heads[:, p]
            slide = np.diff(arm, axis=0) - np.cross(t.spin[:, p], (arm[1:] + arm[:-1]) / 2)
        parts += [(b, _calm(spin[:, b] * lever[b] * t.fps, t.fps)), (b, _calm(slide * t.fps, t.fps))]
    return _Own(spin, parts, before)


def _root(clip: Clip) -> str:
    return clip.role("Hips") or next((c[0] for c in (clip.chains.get("Spine"),) if c), clip.names[clip.parents.index(-1)])


def _channels(clip: Clip, t: _Track) -> dict[str, np.ndarray]:
    """O que o olho segue: a raiz, o giro dela, a ponta de cada corrente e as peças soltas (andam sozinhas, sem pender de nada que ande)."""
    h = clip.index(_root(clip))
    out = {"raiz": t.heads[:, h]}
    if clip.turns is not None:
        out["giro"] = .5 * np.r_[np.zeros((1, 3)), np.cumsum(t.spin[:, h], 0)]
    for name, chain in clip.chains.items():
        out[f"cadeia:{name}"] = t.tails[:, clip.index(chain[-1])] - t.heads[:, clip.index(chain[0])]
    used = {h} | {clip.index(b) for c in clip.chains.values() for b in c}
    travel = np.ptp(t.heads, axis=0).max(1)
    reach = np.maximum(travel, np.ptp(t.tails, axis=0).max(1))

    def free(b: int) -> bool:
        p = clip.parents[b]
        while p >= 0 and travel[p] < .02:
            p = clip.parents[p]
        return p < 0

    def base(b: int) -> bool:             # corrente que não pende do corpo: segundo personagem, mão flutuante
        p, up = clip.parents[b], clip.parents[h]
        while up >= 0 and up != b:
            up = clip.parents[up]
        while p >= 0 and reach[p] < .02:
            p = clip.parents[p]
        return b not in (h, up) and p < 0
    first = {clip.index(c[0]) for c in clip.chains.values()} | {b for b in used if clip.parents[b] < 0}
    loose = [b for b in range(len(clip.names)) if travel[b] >= limit("acao_tamanho") and (base(b) if b in first else b not in used and free(b))]
    for b in sorted(loose, key=lambda b: -travel[b])[:4]:
        out[f"solta:{clip.names[b]}"] = t.heads[:, b]
    return out


# ---------------------------------------------------------------- ações

def _bursts(y: np.ndarray, fps: float) -> tuple[list[dict[str, Any]], np.ndarray]:
    """Surtos de velocidade: do pico até 10% dele, enquanto o sentido for o mesmo. Índices em passos; `v` em S/s."""
    v = _velocity(y, fps)
    sp, n = np.linalg.norm(v, axis=1), len(v)
    raw = np.linalg.norm(np.diff(y, axis=0), axis=1)
    used, found, top = np.zeros(n, bool), [], 0.0                   # um salto de pose não serve de régua para as outras ações
    for p in np.argsort(-sp, kind="stable"):
        if sp[p] < max(limit("acao_velocidade"), .25 * top):
            break
        if used[p]:
            continue
        u, h, a, b = v[p] / sp[p], .1 * sp[p], p, p
        goes = lambda i: sp[i] >= h and v[i] @ u > 0 and not used[i]                                  # noqa: E731
        while a > 0 and goes(a - 1):
            a -= 1
        while b < n - 1 and goes(b + 1):
            b += 1
        used[a:b + 1] = True
        move = y[b + 1] - y[a]
        size = float(np.linalg.norm(move))
        if size < limit("acao_tamanho"):
            continue
        ta = 0.0 if a == 0 else a if v[a - 1] @ u <= 0 or sp[a - 1] >= h else a - .5 + (h - sp[a - 1]) / max(sp[a] - sp[a - 1], EPS)
        tb = n if b == n - 1 else b + 1 if v[b + 1] @ u <= 0 or sp[b + 1] >= h else b + .5 + (sp[b] - h) / max(sp[b] - sp[b + 1], EPS)

        def half(way: int, end: int) -> float:
            i = p
            while i != end and sp[i + way] >= .5 * sp[p]:
                i += way
            j = i + way
            return i + .5 if not 0 <= j < n else i + .5 + way * float(np.clip((sp[i] - .5 * sp[p]) / max(sp[i] - sp[j], EPS), 0, 1))
        found.append({"a": a, "b": b, "p": int(p), "ta": float(ta), "tb": float(tb), "D": size, "d": move / size, "v": float(sp[p]), "papel": "acao",
                      "sobe": max(0.0, half(-1, a) - ta) / fps, "desce": max(0.0, tb - half(1, b)) / fps, "corte0": a == 0, "corte1": b == n - 1,
                      "salto": b == a or raw[a:b + 1].max() >= .85 * size})
        top = top or (0.0 if found[-1]["salto"] else float(sp[p]))
    return sorted(found, key=lambda q: q["a"]), sp


def _roles(found: list[dict[str, Any]], fps: float) -> None:
    """Separa a ação do recuo que a prepara e das voltas que a assentam, da maior para a menor."""
    for i in sorted(range(len(found)), key=lambda i: -found[i]["D"]):
        main = found[i]
        if main["papel"] != "acao":
            continue
        near = lambda j: (found[j]["ta"] - found[j - 1]["tb"]) / fps <= .15                            # noqa: E731
        j = i + 1
        while j < len(found) and near(j) and found[j]["D"] <= .97 * found[j - 1]["D"] and found[j]["d"] @ found[j - 1]["d"] < -.7:
            j += 1
        if j - i <= 3:                    # menos de 3 voltas que só diminuem não é mola: cada uma precisa ser pequena
            j = i + 1
            while j < len(found) and near(j) and found[j]["D"] <= .5 * main["D"] and found[j]["v"] <= .5 * main["v"]:
                j += 1
        for q in found[i + 1:j]:
            q["papel"] = "assentamento"
        q = found[i - 1] if i else None
        if q and q["papel"] == "acao" and q["d"] @ main["d"] < 0 and q["D"] < limit("vaivem") * main["D"] and (main["ta"] - q["tb"]) / fps <= 2.5:
            q["papel"] = "antecipacao"


def _retreat(y: np.ndarray, fps: float, q: dict[str, Any]) -> dict[str, Any] | None:
    """O caminho no sentido contrário antes da ação, pela posição: um recuo lento antes de um golpe rápido também conta."""
    a, size = q["a"], q["D"]
    s = (y - y[a]) @ q["d"]
    low, top, first = a, None, a - int(round(limit("buscar_recuo_s") * fps))
    for i in range(a, -1, -1):
        if top is None:
            if i < first:
                break
            if s[i] < s[low]:
                low = i
            elif s[i] - s[low] >= .02 * size:
                top = i
        elif s[i] > s[top]:
            top = i
        elif s[top] - s[i] >= max(.02 * size, .5 * (s[top] - s[low])):
            break
    if top is None:
        return None
    back = s[top] - s[low]
    cross = lambda level: next((i + (s[i] - level) / (s[i] - s[i + 1]) for i in range(top, low) if s[i] >= level > s[i + 1]), float(top))    # noqa: E731
    end = cross(s[low] + .05 * back)
    begin = [i + (s[i] - s[low] - .95 * back) / (s[i] - s[i + 1]) for i in range(top, low) if s[i] >= s[low] + .95 * back > s[i + 1]]
    begin = max([b for b in begin if b <= end], default=float(top))
    ratio, wait = back / max(s[q["b"] + 1] - s[low], EPS), max(0.0, q["ta"] - end) / fps
    if ratio >= limit("vaivem") and wait > limit("olhar_antes_s"):
        return None                       # outra ação, já encerrada
    drift = float(np.linalg.norm(y[int(np.ceil(end)):a + 1] - y[a], axis=1).max(initial=0)) / size
    return {"razao": float(ratio), "parado": drift <= limit("segurada_anda"), "de": begin, "ate": end, "dura": (end - begin) / fps, "segura": wait, "vaivem": ratio >= limit("vaivem")}


def _quiet(speed: float) -> float:
    """Velocidade de repouso: 3% da ação, sem passar de um movimento que o olho já vê."""
    return float(np.clip(.03 * speed, .03, .08))


def _settle(y: np.ndarray, sp: np.ndarray, fps: float, q: dict[str, Any], last: int, stop: int, ringing: bool) -> dict[str, Any] | None:
    """Depois da ação: o ponto de repouso, o quanto passa dele e as voltas até assentar."""
    w, still = max(2, int(np.ceil(.15 * fps))), sp < _quiet(q["v"])
    rest = next((i for i in range(last + 1, min(stop, len(sp) - w + 1, len(sp) if ringing else last + 1 + int(1.5 * fps))) if still[i:i + w].all()), None)
    if rest is None:
        return None
    goal = np.median(y[rest:rest + w + 1], axis=0)
    way = goal - y[q["a"]]
    size = float(np.linalg.norm(way))
    if size < limit("acao_tamanho"):
        return None
    e, c = (y - goal) @ way / size ** 2, q["p"]
    while c < rest and e[c] < 0:
        c += 1
    shake = np.linalg.norm(np.diff(y[rest:rest + w + 1], 2, axis=0), axis=1)
    floor = max(.01, 3 * float(np.median(shake)) / np.sqrt(6) / size) if len(shake) else .01          # tremor do próprio dado não é rebote
    peaks: list[tuple[float, float]] = []
    for k in range(max(c - 1, 1), min(rest + w, len(y) - 2) + 1):
        g = np.sign(e[k])
        if abs(e[k]) < floor or g * e[k] < max(g * e[k - 1], g * e[k + 1]) or e[k - 1] == e[k] == e[k + 1]:
            continue
        den = e[k - 1] - 2 * e[k] + e[k + 1]
        off = .5 * (e[k - 1] - e[k + 1]) / den if abs(den) > EPS else 0.0
        value = e[k] - .25 * (e[k - 1] - e[k + 1]) * off
        if peaks and np.sign(peaks[-1][1]) == g:
            if abs(value) > abs(peaks[-1][1]):
                peaks[-1] = (k + off, value)
        else:
            peaks.append((k + off, value))
    big = [abs(v) for _, v in peaks]
    fade = float(np.median([b / a for a, b in zip(big, big[1:])])) if len(big) > 1 else None
    if len(big) > 2:                      # num arco, um lado parece maior que o outro: compara cada volta com a anterior do mesmo lado
        fade = float(np.sqrt(np.median([b / a for a, b in zip(big, big[2:])])))
    out = np.flatnonzero(np.abs(e[c:rest + w + 1]) > limit("ultrapassa"))
    end = c + int(out[-1]) + 1 if len(out) else c
    top = next((k for k, v in peaks if v > 0), None)
    back = next((i for i in range(int(top) + 1, end) if e[i] <= limit("ultrapassa")), end) if top is not None else c
    r = {"passa": max([v for _, v in peaks if v > 0], default=0.0), "serie": [_n(v) for _, v in peaks[:8]],
         "rebotes": max(0, int(sum(v >= limit("ultrapassa") for v in big)) - 1), "decai": fade, "assenta": (end - c) / fps,
         "cruza": c, "volta": back, "quieto": end, "repouso": rest,
         "some": fade is not None and fade <= .95 and all(b <= 1.03 * a for a, b in zip(big, big[2:]) if a >= .04),    # aceno de tamanho igual não é mola
         "lado": float(np.linalg.norm((y[c:rest + w + 1] - goal) - e[c:rest + w + 1, None] * way, axis=1).max() / size)}
    if fade is not None and 0 < fade < 1:
        delta = -np.log(fade)
        r |= {"amortecimento": delta / np.hypot(np.pi, delta), "hz": fps / (2 * float(np.mean(np.diff([k for k, _ in peaks]))))}
    return r


def _prepared(ch: dict[str, np.ndarray], fps: float, group: list[dict[str, Any]]) -> float:
    """A maior mudança de pose antes da ação, em qualquer canal e sentido, menos a própria arrancada."""
    lead = group[0]
    a = min(q["a"] for q in group if q["ta"] > lead["ta"] - .15 * fps)
    ways, best = {q["canal"]: q["d"] for q in group}, 0.0
    for name, y in ch.items():
        at = a
        if a and name in ways:            # o passo que já segue o caminho da ação é a arrancada dela, não preparo
            step, go = y[a] - y[a - 1], y[a + 1] - y[a]
            at -= int(step @ go > .7 * np.linalg.norm(step) * np.linalg.norm(go))
        q = y[max(0, a - int(round(limit("olhar_antes_s") * fps))):at + 1] - y[at]
        if name in ways:
            q = q - np.minimum(q @ ways[name], 0)[:, None] * ways[name]
        best = max(best, float(np.linalg.norm(q, axis=1).max()))
    return best / lead["D"]


# ---------------------------------------------------------------- ordem das partes

def _mover(clip: Clip, t: _Track, own: _Own, y: np.ndarray, q: dict[str, Any]) -> int | None:
    """O osso que mais faz esta ação; None = a corrente é levada pelo corpo. `y`: o canal dela."""
    kind, _, name = q["canal"].partition(":")
    if kind != "cadeia":
        return clip.index(name or _root(clip))
    bones = [clip.index(b) for b in clip.chains[name]]
    path = lambda v: float(np.linalg.norm(np.cumsum(v[q["a"]:q["b"] + 1], 0), axis=1).max())          # noqa: E731
    up = own.before[bones[0]]
    if up >= 0 and path(np.diff(y, axis=0) - np.cross(t.spin[:, up], (y[1:] + y[:-1]) / 2)) < limit("propria") * q["D"]:
        return None
    return max((path(own.parts[2 * b + k][1]), b) for i, b in enumerate(bones) for k in range(2 if i else 1))[1]      # a base que desliza não move o canal


def _stops(own: _Own, fps: float, a: int, end: int, size: float) -> dict[int, tuple[float, float]]:
    """Osso -> passo em que ele começa e em que para o próprio movimento; só os que andam ao menos 10% da ação."""
    out: dict[int, tuple[float, float, float]] = {}
    for b, v in own.parts:
        w = v[a:end]
        path = np.cumsum(w, 0) / fps
        big = float(np.linalg.norm(path, axis=1).max(initial=0))
        if big < .1 * size or big <= out.get(b, (0, 0, 0))[2]:
            continue
        sp = np.linalg.norm(w, axis=1)
        h = .1 * sp.max()
        over = np.flatnonzero(sp >= h)
        i, j = over[0], over[-1]
        begin = i + .5 - ((sp[i] - h) / max(sp[i] - sp[i - 1], EPS) if i else .5)
        close = j + .5 + ((sp[j] - h) / max(sp[j] - sp[j + 1], EPS) if j + 1 < len(sp) else .5)
        out[b] = (a + begin, a + close, big)
    return {b: (s, e) for b, (s, e, _) in out.items()}


def _lag(a: np.ndarray, b: np.ndarray, w0: int, w1: int, fps: float) -> tuple[float, float] | None:
    """Atraso de b em relação a a, em segundos, e a correlação. None: não dá para dizer."""
    x = a[w0:w1]
    power = float((x * x).sum())
    if power < EPS or w1 - w0 < 4:
        return None
    reach = int(np.floor(.25 * fps))
    for s in range(1, reach + 1):         # um quarto do período do próprio movimento: além disso, não se sabe quem vem antes
        if s >= len(x) or (x[s:] * x[:-s]).sum() <= 0:
            reach = s
            break
    score = np.full(2 * reach + 1, -1.0)
    for s in range(-reach, reach + 1):
        i0, i1 = max(w0, -s), min(w1, len(b) - s)
        if i1 - i0 >= max(4, .6 * (w1 - w0)):
            p, q = a[i0:i1], b[i0 + s:i1 + s]
            score[s + reach] = (p * q).sum() / max(np.sqrt((p * p).sum() * (q * q).sum()), EPS)
    k = int(np.argmax(score))
    if score[k] <= 0 or k in (0, 2 * reach):
        return None
    den = score[k - 1] - 2 * score[k] + score[k + 1]
    return (k - reach + (.5 * (score[k - 1] - score[k + 1]) / den if abs(den) > EPS else 0.0)) / fps, float(score[k])


def _order(values: list[float]) -> float:
    """Kendall: 1 = da base para a ponta, -1 = ao contrário."""
    s = [np.sign(b - a) for i, a in enumerate(values) for b in values[i + 1:]]
    return float(np.mean(s)) if s else 0.0


def _chain(t: _Track, own: _Own, bones: list[int], a: int, end: int, stops: dict[int, tuple[float, float]]) -> dict[str, Any]:
    """Uma corrente num trecho: quanto a base anda, quanto cada elo dobra e com que atraso."""
    base, w0, w1 = bones[0], a, min(end, len(t.spin))
    path = t.heads[w0:w1 + 1, base]
    if t.lap:                             # a viagem do ciclo é constante: não arrasta nada
        path = path - np.arange(len(path))[:, None] * ((t.heads[t.lap, base] - t.heads[0, base]) / t.lap)
    angle = np.degrees(np.linalg.norm(np.cumsum(own.spin[w0:w1][:, bones], 0), axis=2).max(0))
    turned = np.linalg.norm(np.cumsum(t.spin[w0:w1, base], 0), axis=1).max()
    out = {"base": float(np.linalg.norm(path - path[0], axis=1).max() + .5 * turned), "dobra": float(angle[1:].max()), "por_elo": float(np.median(angle)),
           "atraso": None, "ordem": None, "corr": None, "atraso_parada": None}
    if t.fps < limit("fps_ordem"):
        return out
    pad = 0 if t.lap else int(round(.3 * t.fps))
    v = [_calm(own.spin[:, b] * t.fps, t.fps) for b in bones]
    moving = [i for i in range(len(bones)) if angle[i] >= limit("dobra_minima")]
    pairs = [_lag(v[i], v[i + 1], max(0, w0 - pad), min(len(t.spin), w1 + pad), t.fps) for i in range(len(bones) - 1) if i in moving and i + 1 in moving]
    known = [p for p in pairs if p]
    if len(known) >= max(2, .6 * len(pairs)):
        lags = [p[0] for p in known]
        out |= {"atraso": float(np.median(lags)), "maior": float(np.abs(lags).max()), "corr": min(p[1] if p else 0.0 for p in pairs),
                "tipica": float(np.median([p[1] for p in known])), "ordem": _order([0.0, *np.cumsum(lags)])}
    ends = [(j, stops[b][1] / t.fps) for j, b in enumerate(bones) if b in stops]
    if len(ends) >= 3:
        j, e = np.array(ends).T
        out |= {"atraso_parada": float(np.polyfit(j, e, 1)[0]), "ordem_parada": _order(list(e))}
    return out


def _status(m: dict[str, Any]) -> str:
    lag, order = (m["atraso"], m["ordem"]) if m["atraso"] is not None and m["corr"] >= .75 else (m["atraso_parada"], m.get("ordem_parada"))
    if lag is None:
        return "nao_avaliada"
    if abs(lag) <= limit("juntos_s"):
        return "juntas"
    return "base_para_ponta" if lag > 0 and order >= .5 else "ponta_primeiro" if lag < 0 and order <= -.5 else "misturada"


# ---------------------------------------------------------------- análise

def _pt(value: float, places: int = 2) -> str:
    return f"{value:.{places}f}".replace(".", ",")


def _label(clip: Clip, channel: str) -> str:
    kind, _, name = channel.partition(":")
    return name or (("o objeto" if clip.rigid else "corpo") + (" (giro)" if kind == "giro" else ""))


def _intervals(clip: Clip, t: _Track, marks: list[tuple[float, float, str]]) -> list[list[Any]]:
    """Passos -> linhas do clipe; em ciclo, o que passa da emenda continua no começo; trechos iguais que se tocam viram um."""
    last, rows = clip.count - 1, []
    for a, b, role in marks:
        a, b = int(round(t.row(a))), int(round(t.row(b)))
        if b <= a:
            continue
        shifts = (-last, 0, last) if t.lap else (0,)
        rows += [(role, max(0, a + s), min(last, b + s)) for s in shifts if min(last, b + s) > max(0, a + s)]
    out: list[list[Any]] = []
    for role, a, b in sorted(rows):
        if out and out[-1][2] == role and a <= out[-1][1] + 1:
            out[-1][1] = max(out[-1][1], b)
        else:
            out.append([a, b, role])
    return sorted(out)


def _actions(clip: Clip, t: _Track, ch: dict[str, np.ndarray], own: _Own, passive: set[str]) -> tuple[list[dict[str, Any]], int, list]:
    fps, everything, jumps, marks = t.fps, [], 0, []
    inside = lambda i: not t.lap or t.lap <= i < 2 * t.lap                                            # noqa: E731
    for name, y in ch.items():
        found, sp = _bursts(y, fps)
        _roles(found, fps)
        for i, q in enumerate(found):
            if q["papel"] != "acao":
                continue
            if q["salto"]:
                jumps += inside(q["ta"])
                continue
            j = i + 1
            while j < len(found) and found[j]["papel"] == "assentamento":
                j += 1
            q |= {"canal": name, "solto": name.partition(":")[2] in passive, "recuo": _retreat(y, fps, q), "fim": found[j - 1]["b"],
                  "depois": _settle(y, sp, fps, q, found[j - 1]["b"], found[j]["a"] if j < len(found) else len(sp), j - i > 3)}
            everything.append(q)
    everything.sort(key=lambda q: (q["solto"], -round(q["D"], 4)))       # empate entre os dois lados: não pode mudar com o rumo do corpo
    groups: list[list[dict[str, Any]]] = []
    for q in everything:
        for g in groups:
            lead = g[0]
            if min(lead["tb"], q["tb"]) - max(lead["ta"], q["ta"]) > .5 * min(lead["tb"] - lead["ta"], q["tb"] - q["ta"]):
                if q["canal"] not in [x["canal"] for x in g]:
                    g.append(q)
                    break
        else:
            groups.append([q])
    groups.sort(key=lambda g: g[0]["ta"])
    everyone = np.stack([np.linalg.norm(_velocity(t.tails[:, b], fps), axis=1) for b in range(t.tails.shape[1])]).max(0)
    w, out = max(2, int(np.ceil(limit("repouso_s") * fps))), []
    for i, g in enumerate(groups):
        lead = g[0]
        if not inside(lead["ta"]):
            continue
        ahead = [h[0] for h in groups[i + 1:]]
        until, still = min([q["a"] for q in ahead if q["tb"] > lead["tb"]], default=len(everyone)), everyone < _quiet(lead["v"])
        rest = next((k for k in range(lead["b"] + 1, min(until, len(still) - w + 1)) if still[k:k + w].all()), None)
        a = max(0, min(q["a"] for q in g) - 1)
        for q in g:
            q["move"] = _mover(clip, t, own, ch[q["canal"]], q)
        name = _label(clip, next((q for q in g if q["move"] is not None and q["solto"] == lead["solto"]), lead)["canal"])
        act: dict[str, Any] = {"lider": lead, "nome": name, "grupo": g, "repouso": rest, "preparo": _prepared(ch, fps, g), "partes": {}, "espalha": None}
        if rest is not None and fps >= limit("fps_ordem"):
            act["partes"] = _stops(own, fps, a, rest + w, lead["D"])
            if len(act["partes"]) >= 3:
                ends = [e for _, e in act["partes"].values()]
                act["espalha"] = (max(ends) - min(ends)) / fps
        backs = [(q["recuo"]["razao"] * q["D"] / lead["D"], q) for q in g if q["recuo"] and q["solto"] == lead["solto"]]
        act["razao"], act["quem"] = max(backs, key=lambda x: x[0], default=(0.0, None))
        act["vaivem"] = any(q["recuo"]["vaivem"] for _, q in backs if q is lead or q is act["quem"])
        act["passa"] = max([q["depois"]["passa"] * q["D"] / lead["D"] for q in g if q["depois"]], default=0.0)
        act["leva"] = any(lead["p"] < q["ta"] <= lead["tb"] + limit("leva_a_outra_s") * fps and q["D"] >= 1.25 * lead["D"] for q in ahead if not q["solto"])
        act["estado"] = "repouso" if rest is not None else "emenda na próxima" if ahead and not t.lap else "ciclo" if t.lap else "cortada no fim"
        out.append(act)
        r, s = act["quem"] and act["quem"]["recuo"], max([q for q in g if q["depois"]], key=lambda q: q["depois"]["passa"] * q["D"], default=None)
        if r and not act["vaivem"] and r["dura"] <= limit("recuo_dura_s"):
            marks += [(r["de"], r["ate"], "recuo")] + [(r["ate"], act["quem"]["ta"], "segurada")] * r["parado"]
        if s and s["depois"]["passa"] >= limit("ultrapassa"):
            s = s["depois"]
            marks += [(s["cruza"], s["volta"], "ultrapassagem"), (s["volta"], s["quieto"], "assentamento")]
        if rest is not None:
            end = rest
            while end < len(still) and still[end]:
                end += 1
            marks.append((rest, end, "repouso"))
    return out, jumps, marks


def _report(clip: Clip, t: _Track, act: dict[str, Any]) -> dict[str, Any]:
    q, who = act["lider"], act["quem"]
    second = lambda i: clip.second(t.row(i))                                                          # noqa: E731
    out = {"parte": act["nome"], "canais": [_label(clip, x["canal"]) for x in act["grupo"]],
           "inicio_s": second(q["ta"]), "pico_s": second(q["p"] + .5),
           "fim_s": second(q["tb"]), "quadros": [clip.frame(t.row(q["ta"])), clip.frame(t.row(q["tb"]))], "tamanho": _n(q["D"]), "velocidade": _n(q["v"], 2),
           "saida_s": _n(q["sobe"]), "freada_s": _n(q["desce"]), "cortada_inicio": bool(q["corte0"]), "cortada_fim": bool(q["corte1"]),
           "antecipacao_razao": _n(act["razao"]), "antecipacao_s": _n(who["recuo"]["dura"]) if who else 0.0,
           "segurada_s": _n(who["recuo"]["segura"]) if who and who["recuo"]["segura"] >= .1 else 0.0,
           "antecipacao_parte": _label(clip, who["canal"]) if who else None,
           "vaivem": bool(act["vaivem"]), "preparo": _n(act["preparo"]), "prepara_outra": bool(act["leva"]), "ultrapassagem": _n(act["passa"]),
           "repouso": act["estado"], "repouso_s": None if act["repouso"] is None else second(act["repouso"]), "espalhamento_s": _n(act["espalha"]),
           "paradas": {clip.names[b]: second(e) for b, (_, e) in sorted(act["partes"].items(), key=lambda x: x[1][1])}}
    s = next((x["depois"] for x in act["grupo"] if x["depois"]), None)
    if s:
        out |= {"rebotes": s["rebotes"], "serie": s["serie"], "decaimento": _n(s["decai"]), "assentamento_s": _n(s["assenta"]), "desvio_lateral": _n(s["lado"]),
                "amortecimento": _n(s.get("amortecimento")), "amortecimento_impreciso": bool((s.get("amortecimento") or 0) > .5),
                "frequencia_hz": _n(s.get("hz"), 2)}
    return out


def _gather(clip: Clip, t: _Track, kind: str, found: list[tuple[str, dict[str, Any], float]], write) -> list[dict[str, Any]]:
    """Um alerta por parte, com a lista dos momentos."""
    out = []
    for part in dict.fromkeys(p for p, _, _ in found):
        mine = [(a, v) for p, a, v in found if p == part]
        rows = [t.row(a["lider"]["ta" if kind == "sem_antecipacao" else "tb"]) for a, _ in mine]
        when = " e ".join(filter(None, [", ".join(_pt(clip.second(r)) for r in rows[:-1]), _pt(clip.second(rows[-1]))])) + " s"
        text, fix = write(part, when, *mine[0])
        out.append(alert(clip, kind, rows[0], text, fix, mine[0][1], part=part, vezes=[{"quadro": clip.frame(r), "segundo": clip.second(r), "valor": _n(v)}
                                                                                        for r, (_, v) in zip(rows, mine)]))
    return out


def _judge(clip: Clip, t: _Track, acts: list[dict[str, Any]], skipped: dict[str, str]) -> list[dict[str, Any]]:
    fps, body = t.fps, [a for a in acts if not a["lider"]["solto"]]
    hits = [float(c) for c in np.atleast_1d(clip.contract.get("contatos") or [])]
    sharp, dead, loose, early = [], [], [], []
    for a in body:
        q = a["lider"]
        name, stop = a["nome"], clip.second(t.row(q["tb"]))
        fast = q["sobe"] <= max(limit("saida_seca_s"), 1.2 / fps) and ((q["tb"] - q["ta"]) / fps <= limit("rapida_s") or q["v"] >= limit("rapida_velocidade"))
        start, room = clip.second(t.row(q["ta"])), t.lap or q["ta"] >= limit("clipe_antes_s") * fps
        bare = fast and not (a["vaivem"] or a["leva"]) and max(a["preparo"], a["razao"]) < limit("preparo")
        if bare and not room:
            early.append(start)
        if bare and room and not q["corte0"] and not any(-.04 <= start - c <= .1 for c in hits):      # a pancada recebida não tem preparo
            sharp.append((name, a, max(a["preparo"], a["razao"])))
        if a["espalha"] is not None and a["espalha"] <= limit("espalhamento_s") and a["passa"] < limit("ultrapassa") and q["desce"] <= limit("queda_seca_s") \
                and not (t.lap or a["leva"] or any(abs(stop - c) <= .1 for c in hits)):
            dead.append((name, a, a["espalha"]))
        told: set[int] = set()            # o mesmo osso balançando aparece em vários canais: conta uma vez, e nunca em quem só é levado
        for x in a["grupo"]:
            s = x["depois"]
            if x["solto"] or x["move"] is None or x["move"] in told:
                continue
            if s and s["some"] and s["rebotes"] >= 2 and (s["rebotes"] > limit("rebotes") or s["decai"] > limit("decaimento")):
                loose.append((_label(clip, x["canal"]), {"lider": x}, s["rebotes"]))
                told.add(x["move"])
    dead = [x for x in dead if x[1]["lider"]["D"] == max(y[1]["lider"]["D"] for y in dead if y[1]["repouso"] == x[1]["repouso"])]    # a mesma parada, uma vez
    robot = clip.contract.get("mecanico")
    if robot:
        skipped |= {"sem_antecipacao": "movimento declarado mecânico", "parada_morta": "movimento declarado mecânico"}
    elif clip.rigid and not clip.contract.get("vivo"):
        skipped["sem_antecipacao"] = "objeto único: quem o move pode dar o preparo; declare vivo se ele se move sozinho"
        sharp = []
    if early and "sem_antecipacao" not in skipped:
        skipped["sem_antecipacao_no_inicio"] = f"a ação de {_pt(early[0])} s começa com o clipe; um preparo antes dele não apareceria"

    def back(part: str) -> str:
        what = "o " * part.startswith("corpo") + part.removesuffix(" (giro)")
        return f"girar {what} para o lado contrário" if part.endswith(" (giro)") else f"recuar {what}"

    def also(a: dict[str, Any]) -> str:
        rest = [n for n in dict.fromkeys(_label(clip, x["canal"]) for x in a["grupo"] if x["move"] is not None) if n != a["nome"]][:3]
        return f" (com {', '.join(rest)})" if rest else ""
    out = []
    for kind, found, write in (("sem_antecipacao", sharp, lambda p, when, a, v: (
            f"{p}{also(a)}: a ação que começa em {when} sai de uma pose parada, sem nenhum preparo antes (dura {_pt((a['lider']['tb'] - a['lider']['ta']) / fps)} s, "
            f"{_pt(a['lider']['v'], 1)} tamanhos/s).",
            f"Escolha um: {back(p)} antes de sair, pôr 1 ou 2 quadros de pose de preparo, ou deixar a ação mais lenta.")),
            ("parada_morta", dead, lambda p, when, a, v: (
                f"{p}: em {when} todas as {len(a['partes'])} partes param no mesmo instante e nada passa do ponto "
                f"({', '.join(clip.names[b] for b in list(a['partes'])[:6])}).",
                "Escolha um: atrasar a última chave de cada elo, da base para a ponta, com pelo menos 0,04 s entre a primeira e a última parte; "
                "deixar uma parte passar do ponto e voltar; ou manter uma parte solta em movimento."))):
        if robot or not found:
            continue
        if len(body) >= 3 and len(found) >= limit("padrao") * len(body):
            what = "saem sem preparo" if kind == "sem_antecipacao" else "param em seco"
            rows = [t.row(a["lider"]["ta"]) for _, a, _ in found]
            out.append(alert(clip, "padrao_mecanico", rows[0], f"{len(found)} de {len(body)} ações {what}: é um padrão mecânico.",
                             "Se for de propósito, declare o movimento como mecânico no contrato; se não, varie o preparo e a parada de cada ação.",
                             len(found) / len(body), rows[-1], level="aviso", origem=kind, vezes=[clip.second(r) for r in rows]))
        else:
            out += _gather(clip, t, kind, found, write)
    seen = lambda s: ", ".join(f"{100 * v:+.0f}%" for v in s[:6])                                     # noqa: E731
    return out + _gather(clip, t, "oscila_demais", loose, lambda p, when, a, v: (
        f"{p}: depois da ação que termina em {when}, balança {v} vezes em volta do ponto final ({seen(a['lider']['depois']['serie'])}).",
        "Aumente o amortecimento, ou deixe só uma passada do ponto e uma volta menor."))


def _chains(clip: Clip, t: _Track, own: _Own, acts: list[dict[str, Any]], passive: set[str], skipped: dict[str, str]) -> tuple[dict, list]:
    measures, alerts, n = {}, [], len(t.spin)
    windows = [(t.lap, 2 * t.lap, {})] if t.lap else []
    for a, after in zip(acts, [*acts[1:], None]) if not t.lap else ():       # da ação até 0,5 s depois dela, ou até a próxima
        q, stop = a["lider"], n if after is None or after["lider"]["a"] <= a["lider"]["b"] + 2 else after["lider"]["a"]
        windows.append((q["a"], min(q["fim"] + 1 + int(round(.5 * t.fps)), stop), a["partes"]))
    for name, chain in clip.chains.items():
        if len(chain) < 3:
            continue
        bones = [clip.index(b) for b in chain]
        seen = [(a, _chain(t, own, bones, a, b, stops)) for a, b, stops in windows if b - a >= 3]
        if not seen:
            continue
        measures[name] = {"passiva": name in passive, "trechos": [
            {"segundo": clip.second(t.row(a)), "base": _n(m["base"]), "dobra_graus": _n(m["dobra"], 1), "atraso_por_elo_s": _n(m["atraso"]),
             "correlacao_minima": _n(m["corr"], 2), "correlacao_mediana": _n(m.get("tipica"), 2),
             "ordem": _n(m["ordem"], 2), "atraso_parada_s": _n(m["atraso_parada"]), "estado": _status(m)} for a, m in seen]}
        if name not in passive:
            continue
        if t.fps < limit("fps_ordem"):
            skipped["ordem_na_cadeia"] = f"{t.fps:.0f} desenhos por segundo não bastam para comparar os elos"
        moved = [(a, m) for a, m in seen if m["base"] >= limit("base_anda")]
        if moved and all(m["dobra"] < limit("dobra_minima") for _, m in moved):
            a, m = max(moved, key=lambda x: x[1]["base"])
            alerts.append(alert(clip, "cadeia_em_bloco", t.row(a), f"{name}: vai com o corpo como uma peça só; dobra {_pt(m['dobra'], 1)}° enquanto "
                                f"a base anda {_pt(m['base'])} do corpo.",
                                "Faça cada elo seguir o anterior com atraso e assentar depois; se é uma peça dura, declare-a rígida.",
                                m["dobra"], part=name))
            continue
        bent = [(a, m) for a, m in seen if m["por_elo"] >= limit("dobra_por_elo")]      # conta também os trechos que não dá para julgar
        good = [(a, m) for a, m in bent if m["atraso"] is not None and m["corr"] >= .75]
        same = [(a, m) for a, m in good if m["maior"] <= limit("juntos_s") and m["corr"] >= limit("correlacao")]
        if len(same) > .5 * len(bent):
            a, m = same[0]
            alerts.append(alert(clip, "cadeia_em_bloco", t.row(a), f"{name}: todos os elos dobram no mesmo instante.",
                                "Atrase cada elo em relação ao anterior, da base para a ponta; quanto mais pesada a peça, maior o atraso.",
                                m["atraso"], part=name))
        early = [(a, m) for a, m in good if m["atraso"] <= -limit("ponta_lidera_s") and m["ordem"] <= -.5]
        if len(early) > .5 * len(bent):
            a, m = early[0]
            alerts.append(alert(clip, "ponta_lidera", t.row(a), f"{name}: a ponta se move antes da base, {_pt(-m['atraso'], 3)} s por elo.",
                                "Inverta o atraso: a base sai primeiro e a ponta chega por último. Se ela age sozinha, declare-a ativa.",
                                m["atraso"], part=name, vezes=[clip.second(t.row(x)) for x, _ in early]))
    return measures, alerts


def analyze(clip: Clip, poses: Poses | None = None, **options: Any) -> dict[str, Any]:
    if clip.count < 4:
        return {"medidas": {}, "alertas": [], "nao_avaliado": {"tudo": "o clipe tem menos de 4 quadros"}, "intencionais": []}
    cycle = clip.cycle if clip.cycle is not None else (poses or find_poses(clip)).cycle
    t = _track(clip, bool(cycle))
    medidas: dict[str, Any] = {"tamanho": _n(clip.size, 6), "desenhos_por_segundo": _n(t.fps, 2), "ciclo": bool(cycle),
                               "acoes": [], "cadeias": {}, "saltos_de_pose": 0}
    if len(t.heads) < 4:
        return {"medidas": medidas, "alertas": [], "nao_avaliado": {"tudo": "menos de 4 desenhos no clipe"}, "intencionais": []}
    before, passive, skipped = _before(clip), _passive(clip), {}
    hung = {c for c in passive if not any(clip.parents[clip.index(b)] < 0 for b in clip.chains[c])}       # a corrente que tem a raiz é o próprio corpo
    own = _own(clip, t, before)
    ch = _channels(clip, t)
    acts, jumps, marks = _actions(clip, t, ch, own, hung)
    alertas = _judge(clip, t, acts, skipped)
    medidas["cadeias"], more = _chains(clip, t, own, acts, passive, skipped)
    medidas |= {"acoes": [_report(clip, t, a) for a in acts], "saltos_de_pose": int(jumps)}
    if not acts:
        skipped["acoes"] = ("só há saltos de pose, de um desenho para o outro" if jumps else
                            "o personagem não tem correntes de ossos: marque o rig para medir as ações" if not clip.rigid and not clip.chains else
                            "nenhum movimento passa de 0,5 tamanho por segundo e de 0,08 tamanho de distância: atuação lenta, tremor ou parado")
    elif t.fps < limit("fps_ordem"):
        skipped["parada_morta"] = f"{t.fps:.0f} desenhos por segundo não bastam para ver a ordem das paradas"
    elif clip.rigid:
        skipped["parada_morta"] = "objeto único: não há partes para comparar"
    elif t.lap:
        skipped["parada_morta"] = "o clipe é um ciclo"
    elif all(a["repouso"] is None for a in acts):
        skipped["parada_morta"] = "nenhuma ação chega a um repouso de 0,25 s dentro do clipe"
    if clip.turns is None:
        skipped["torcao"] = "só há posições: o giro do osso em torno dele mesmo não aparece"
    return {"medidas": medidas, "alertas": alertas + more, "nao_avaliado": skipped, "intencionais": _intervals(clip, t, marks)}
