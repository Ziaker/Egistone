"""Pausas (morta, viva, golpe congelado, desenho segurado) e ação secundária (energia, batidas e papel de cada parte). Só NumPy.

Tempo em segundos, distância em tamanhos do corpo (`S`, clip.size). Mede e avisa; não diz que a animação está boa nem quanta deriva é certa.
Lê de clip.contract: "ciclo", "mecanico", "vivo", "pose", "principal", "secundaria" e duas chaves próprias daqui:
  "pausas": True ou [[início, fim], ...] em segundos desde o começo do clipe: congelamentos de propósito.
  "acento": parte ou lista de partes que fazem uma ação pequena para ser vista (piscar, pulso de estrela).
"principal", "secundaria" e "acento" aceitam o nome da parte (a corrente, "tronco" ou o osso de cima de um acessório) ou de um osso dela.
"""
from __future__ import annotations

from typing import Any

import numpy as np

from .arcs import held_body
from .clip import EPS, Clip, Drawings, alert, drawings, smooth, unit
from .poses import Poses, find_poses, main_chain

LIMITS: dict[str, tuple[float, str, str]] = {
    "morto": (5e-5, "S", "0,09 mm em 1,7 m: abaixo disto nada se move"),
    "visivel": (.0015, "S", "perto de 1 minuto de arco, ou 1 px quando o corpo ocupa 700 px"),
    "pose": (.03, "S", "cerca de 3 vezes a respiração: ainda é a mesma pose"),
    "chegada": (.05, "S/s", "acima disto o corpo ainda está chegando ou saindo; a respiração de combate chega a 0,02"),
    "pausa_curta": (.25, "s", "menor tempo que se lê como parado"),
    "pausa_morta": (.5, "s", "o maior congelamento de golpe nos jogos de luta é de 0,5 s"),
    "pausa_invisivel": (2.0, "s", "o extremo de uma respiração de 1 cm em 4 s fica 1,3 s abaixo do visível"),
    "golpe_minimo": (.03, "s", "2 quadros a 60 fps"),
    "golpe_entrada": (1.0, "S/s", "só um movimento rápido que para em seco é golpe congelado"),
    "repetidos": (3, "vezes", "converter de 24 para 30 fps repete 6 quadros por segundo; clipe limpo, nenhum"),
    "corpo_vivo": (.10, "fração", "se só se move menos que isto do comprimento dos ossos, o resto do corpo está congelado"),
    "batida": (.25, "s", "no movimento humano as partes de uma pose cabem em 0,25 s para cada lado"),
    "junto": (.017, "s", "chaves no mesmo quadro abrem até 0,002 s; o menor atraso de propósito, mais de 0,02 s"),
    "parte_minima": (.15, "fração", "parte menor que isto não conta na batida"),
    "domina": (1.0, "fração", "a secundária é sempre menor que a principal"),
    "disputa": (.7, "fração", "tamanho quase igual, no mesmo instante"),
    "principal_agindo": (.5, "fração", "abaixo de metade do maior pico dela, a principal descansa e a outra pode aparecer"),
    "mecanico": (.85, "fração", "velocidade média sobre a máxima: linear dá 0,84 a 0,99; suavizada, 0,53 a 0,80"),
    "desenhos": (20, "por segundo", "com menos desenhos que isto não dá para comparar começos"),
}
TRUNK = "tronco"
NAMES = {"tronco": "o tronco", "LeftArm": "o braço esquerdo", "RightArm": "o braço direito",
         "LeftLeg": "a perna esquerda", "RightLeg": "a perna direita", "Tail": "a cauda"}
Span = tuple[int, int]


def limit(name: str) -> float:
    return LIMITS[name][0]


def _num(value: float, places: int = 2) -> str:
    return f"{value:.{places}f}".replace(".", ",")


def _r(value: float, places: int = 3) -> float:
    return round(float(value), places)


def _list(value: Any) -> list[str]:
    return [] if not value else [value] if isinstance(value, str) else [str(v) for v in value]


def _moments(clip: Clip, spans: list[Span], most: int = 6) -> str:
    text = ", ".join(f"{_num(a / clip.fps)} a {_num(b / clip.fps)} s" for a, b in spans[:most])
    return text + (f" e mais {len(spans) - most}" if len(spans) > most else "")


# ---------------------------------------------------------------- pausas

def _reach(x: np.ndarray) -> np.ndarray:
    """Diagonal da caixa que cada ponto ocupa no trecho."""
    return np.linalg.norm(np.ptp(x, axis=0), axis=-1)


def _window(x: np.ndarray, count: int) -> np.ndarray:
    """(N-count, J) o mesmo que `_reach` para todo trecho de `count` intervalos."""
    low, high, have, need = x, x, 1, count + 1
    while have < need:
        hop = min(have, need - have)
        low, high, have = np.minimum(low[:-hop], low[hop:]), np.maximum(high[:-hop], high[hop:]), have + hop
    return np.linalg.norm(high - low, axis=-1)


def still_spans(x: np.ndarray, box: float, fps: float, seconds: float) -> list[Span]:
    """Trechos máximos, de pelo menos `seconds`, em que nenhum ponto sai de uma caixa de diagonal `box`."""
    n, need, found = len(x), max(1, int(np.ceil(seconds * fps - 1e-6))), []
    if n <= need:
        return []
    fits, i = _window(x, need).max(1) <= box, 0
    while i < len(fits):
        if not fits[i]:
            i += 1
            continue
        j, low, high = i + need, x[i:i + need + 1].min(0), x[i:i + need + 1].max(0)
        while j + 1 < n:
            low, high = np.minimum(low, x[j + 1]), np.maximum(high, x[j + 1])
            if np.linalg.norm(high - low, axis=1).max() > box:
                break
            j += 1
        found.append((i, j))
        i = j
    return found


def _mesh_moves(clip: Clip, a: int, b: int, box: float, bones: set[int] | None = None) -> bool:
    """Alguma parte da malha (rosto, forma) se mexe enquanto os ossos estão parados? `bones`: só os vértices deles."""
    if clip.mesh is None:
        return False
    low = high = None
    for row in sorted({*range(a, b + 1, max(1, int(.08 * clip.fps))), b}):
        verts, _, owner = clip.mesh(row)
        if bones is not None:
            verts = verts[np.isin(owner, list(bones))]
        if low is None:
            low = high = verts
        elif len(verts) != len(low):
            return True
        low, high = np.minimum(low, verts), np.maximum(high, verts)
        if len(low) and np.linalg.norm(high - low, axis=1).max() > box:
            return True
    return False


def _declared(clip: Clip, a: int, b: int) -> bool:
    """O criador disse que este congelamento é de propósito?"""
    said = clip.contract.get("pausas")
    if clip.contract.get("pose") or said is True:
        return True
    said = [said] if said and np.ndim(said[0]) == 0 else said          # um par só, sem a lista em volta
    return any(min(b / clip.fps, z) - max(a / clip.fps, s) >= .5 * (b - a) / clip.fps for s, z in said or ())


def living(clip: Clip) -> bool:
    said = clip.contract.get("vivo")
    return bool(said) if said is not None else len(clip.names) >= 3 and (clip.role("Head") is not None or any(len(c) >= 2 for c in clip.chains.values()))


def mechanical(clip: Clip) -> tuple[bool, float | None, int]:
    """Movimentos em velocidade constante entre paradas: (é mecânico?, preenchimento, movimentos contados). O que o criador declara vale mais."""
    speed = np.linalg.norm(np.diff(clip.points(), axis=0), axis=2)
    v, fills = speed[:, int(np.argmax(speed.max(0)))] if len(speed) else np.zeros(1), []
    edges = np.flatnonzero(np.diff(np.r_[False, v > max(.05 * v.max(), 1e-6 * clip.size), False]))
    for a, b in zip(edges[::2], edges[1::2]):
        top = v[a:b].max()
        if b - a > 5 and top >= .15 * v.max():                         # movimentos lentos ao lado do maior são assentamento, não uma ação
            crisp = min(v[a + 1], v[b - 2]) >= .8 * top                 # o mecânico sai e para em seco; sem isto uma onda lenta passaria
            fill = float(v[a + 1:b - 1].mean() / top)
            fills.append(fill if crisp else min(fill, .8))
    fill = float(np.median(fills)) if fills else None
    likely = len(fills) >= 2 and (min(fills) if len(fills) == 2 else fill) >= limit("mecanico")
    said = clip.contract.get("mecanico")
    return bool(likely if said is None else said), fill, len(fills)


def _slow_turn(x: np.ndarray, a: int, b: int, box: float) -> bool:
    """Extremo de uma onda lenta (respiração), e não duas chaves iguais: com o quádruplo da tolerância, o trecho dobra."""
    near = np.linalg.norm(x - x[(a + b) // 2], axis=2).max(1) <= 4 * box
    outside = np.flatnonzero(~near)
    before, after = outside[outside < a], outside[outside > b]
    return (after[0] if len(after) else len(x)) - (before[-1] if len(before) else -1) - 2 >= 1.7 * (b - a)


def dead_spans(clip: Clip, drawn: Drawings) -> list[dict[str, Any]]:
    """Trechos em que nada se move, cada um com a sua causa provável em `classe`."""
    x, fps, n = clip.points(), clip.fps, clip.count
    box = max(limit("morto") * clip.size, 5e-7 * float(np.abs(x).max()))
    step = np.diff(x, axis=0) * fps / clip.size
    speed = np.linalg.norm(step, axis=2).max(1)
    if n > 1 and _reach(x).max() <= box:
        return [{"classe": "malha_viva" if _mesh_moves(clip, 0, n - 1, box) else "clipe_parado", "a": 0, "b": n - 1, "duracao": _r((n - 1) / fps)}]
    spans = still_spans(x, box, fps, limit("golpe_minimo"))
    ends: list[Span] = []
    if clip.cycle and spans and (spans[0][0] == 0 or spans[-1][1] == n - 1):       # no ciclo, a ponta do clipe é o meio de uma pausa
        ends = [s for s in dict.fromkeys((spans[-1], spans[0])) if s[0] == 0 or s[1] == n - 1]
        spans = [s for s in spans if s not in ends]
    typical, out = 2 / drawn.per_second, []
    for a, b in spans:
        long = (b - a) / fps
        before = speed[max(0, a - max(1, int(round(.25 * fps)))):a]
        peak = float(before.max()) if len(before) else 0.0
        sudden = len(before) > 0 and (before[-1] >= .5 * peak or before[-1 - max(1, round(.034 * fps)):].max() >= .8 * peak)
        row: dict[str, Any] = {"a": a, "b": b, "duracao": _r(long)}
        if a == 0 or b == n - 1:
            kind = "borda"
        elif drawn.stepped or drawn.around(a, b, max(1, int(round(.5 * fps)))):
            if long <= typical + 1e-9:
                continue
            kind = "desenho_segurado"
        elif _declared(clip, a, b):
            kind = "declarada"
        elif drawn.per_second >= limit("desenhos") and sudden and peak >= limit("golpe_entrada") and long <= limit("pausa_morta") + 1e-9:
            kind, point = "hit_stop", int(np.argmax(np.linalg.norm(step[a - 1], axis=1)))
            u, w = step[a - 1, point], step[b, point]
            row["segue_a_direcao"] = _r(u @ w / max(np.linalg.norm(u) * np.linalg.norm(w), EPS), 2)
        elif long >= limit("pausa_morta") - 1e-9:
            kind = "extremo_lento" if _slow_turn(x, a, b, box) else "morta"
        elif long >= limit("pausa_curta") - 1e-9:
            kind = "curta"
        else:
            continue
        if kind in ("morta", "curta") and _mesh_moves(clip, a, b, box):
            kind = "malha_viva"
        out.append({"classe": kind, **row})
    if ends:
        long = sum(b - a for a, b in ends) / fps
        kind = "morta" if long >= limit("pausa_morta") - 1e-9 else "curta"
        kind = "desenho_segurado" if drawn.stepped else "declarada" if any(_declared(clip, *e) for e in ends) else kind
        if kind == "morta" and any(_mesh_moves(clip, *e, box) for e in ends):
            kind = "malha_viva"
        out.append({"classe": kind, "a": ends[0][0], "b": ends[-1][1], "duracao": _r(long), "emenda_do_ciclo": True})
    return out


def _dead_share(dead: list[dict[str, Any]], a: int, b: int) -> float:
    return sum(max(0, min(b, d["b"]) - max(a, d["a"])) for d in dead if d["b"] >= d["a"] and d["classe"] != "extremo_lento") / max(b - a, 1)


def _visible(clip: Clip) -> float:
    """Menor movimento que se vê, em S. Uma câmera de entrega próxima mostra mais que o padrão."""
    if clip.view is None or not clip.view.fixed:
        return limit("visivel")
    middle = clip.points().mean(1)
    rows = range(0, clip.count, max(1, clip.count // 9))
    with np.errstate(all="ignore"):
        seen = [j for i in rows if np.isfinite(j := clip.view.jacobian(middle[i], i)).all()]                     # no plano da câmera não há escala
    pixels = float(np.median([np.linalg.norm(j, 2) for j in seen])) * clip.size if seen else 0.0
    return min(limit("visivel"), 1 / max(pixels, EPS))


def moving_holds(clip: Clip, dead: list[dict[str, Any]], groups: dict[str, list[int]]) -> list[dict[str, Any]]:
    """A pose fica, mas algo continua: deriva, respiração ou mistura. Só medida."""
    x, fps, size, spans = clip.points(), clip.fps, clip.size, []
    for a, b in still_spans(x, limit("pose") * size, fps, limit("pausa_morta")):
        if spans and a - spans[-1][1] <= 1 and _reach(x[spans[-1][0]:b + 1]).max() <= 1.5 * limit("pose") * size:
            a = spans.pop()[0]
        spans.append((a, b))
    speed, out = np.linalg.norm(np.diff(x, axis=0), axis=2).max(1) * fps / size, []
    for a, b in spans:
        while a < b and speed[a] > limit("chegada"):
            a += 1
        while b > a and speed[b - 1] > limit("chegada"):
            b -= 1
        far = _reach(x[a:b + 1]) / size
        if (b - a) / fps < limit("pausa_morta") - 1e-9 or far.max() <= limit("morto") or _dead_share(dead, a, b) >= .5:
            continue
        j = int(np.argmax(far))
        path = x[a:b + 1, j]
        net, length = path[-1] - path[0], float(np.linalg.norm(np.diff(path, axis=0), axis=1).sum())
        axis = np.linalg.svd(path - path.mean(0), full_matrices=False)[2][0]
        s = (path - path.mean(0)) @ axis
        side = np.sign(s[np.abs(s) > .1 * np.abs(s).max()])
        turns = int((np.diff(side) != 0).sum())
        kind = "deriva" if np.linalg.norm(net) >= .7 * length else "respiracao" if turns >= 2 else "mista"
        came = x[a, j] - x[max(0, a - max(1, int(round(.15 * fps)))), j]
        moved = far.reshape(-1, len(clip.names)).max(0) > limit("visivel")
        alive = [name for name, bones in groups.items() if moved[bones].any()]
        out.append({"a": a, "b": b, "duracao": _r((b - a) / fps), "excursao": _r(far.max(), 5), "osso": clip.names[j % len(clip.names)],
                    "velocidade_media": _r(length / size * fps / (b - a), 5), "tipo": kind,
                    "periodo": _r(2 * (b - a) / fps / turns) if kind == "respiracao" else None,
                    "continua_direcao": _r(came @ net / max(np.linalg.norm(came) * np.linalg.norm(net), EPS), 2) if a and kind == "deriva" else None,
                    "partes_vivas": alive, "corpo_vivo": _r(_weights(clip) @ moved, 2)})
    return out


def frozen_body(clip: Clip, groups: dict[str, list[int]]) -> list[dict[str, Any]]:
    """O corpo parado enquanto só um detalhe, ou só acessórios fora das correntes, se mexe: a pausa que esse movimento esconde."""
    need = max(1, int(np.ceil(limit("pausa_morta") * clip.fps - 1e-6)))
    if clip.count <= need or len(groups) < 2:
        return []
    x = clip.points()
    box = max(limit("morto") * clip.size, 5e-7 * float(np.abs(x).max()))
    moved = (_window(x, need) > box).reshape(clip.count - need, 2, -1).any(1)
    body = [i for name, bones in groups.items() if name == TRUNK or name in clip.chains for i in bones]
    lonely = moved.any(1) & ((moved @ _weights(clip) < limit("corpo_vivo")) | ~moved[:, body].any(1))
    edges, out = np.flatnonzero(np.diff(np.r_[False, lonely, False])), []
    for a, b in zip(edges[::2], edges[1::2] - 1 + need):
        live = moved[a:b - need + 1].any(0)
        if not _mesh_moves(clip, int(a), int(b), box, set(np.flatnonzero(~live).tolist())):
            out.append({"a": int(a), "b": int(b), "duracao": _r((b - a) / clip.fps), "partes_vivas": [n for n, bones in groups.items() if live[bones].any()],
                        "corpo_vivo": _r(_weights(clip) @ live)})
    return out


def repeated_frames(clip: Clip, drawn: Drawings) -> list[int]:
    """Linhas repetidas no meio de um movimento contínuo, fora de trechos em 2s ou 3s."""
    v = np.diff(clip.points(), axis=0) * clip.fps / clip.size
    speed, rep, near, out = np.linalg.norm(v, axis=2), drawn.repeated, max(2, int(round(.25 * clip.fps))), []
    for i in range(1, len(rep) - 1):
        if drawn.stepped or not rep[i] or rep[i - 1] or rep[i + 1] or drawn.around(i, i + 1, near):
            continue
        j = int(np.argmax(np.minimum(speed[i - 1], speed[i + 1])))
        p, q = speed[i - 1, j], speed[i + 1, j]
        if min(p, q) >= .2 and .4 <= p / q <= 2.5 and v[i - 1, j] @ v[i + 1, j] >= .7 * p * q:
            out.append(i + 1)
    return out


# ---------------------------------------------------------------- partes e energia

def _trunk(clip: Clip) -> tuple[str, ...]:
    """A coluna, mesmo de um osso só, sem a cauda que a continua; sem coluna, ou com outra declarada, a corrente principal."""
    said = clip.contract.get("corrente_principal")
    return main_chain(clip) if said in clip.chains or said in clip.names or "Spine" not in clip.chains else clip.chains["Spine"]


def body_parts(clip: Clip) -> dict[str, list[int]]:
    """Tronco (corrente principal e os ossos que a carregam), cada outra corrente, e cada acessório solto junto com os filhos dele."""
    at = {name: i for i, name in enumerate(clip.names)}
    main = _trunk(clip)
    chained = {at[b] for chain in clip.chains.values() for b in chain} | {at[b] for b in main}
    if not chained:
        return {TRUNK: list(range(len(clip.names)))}
    carriers = set()
    for i in chained:
        while clip.parents[i] >= 0:
            i = clip.parents[i]
            carriers.add(i)
    under = clip.parents[at[main[0]]]
    above = []
    while under >= 0:                                                  # quem carrega a corrente principal é tronco, mesmo que tenha corrente própria
        above.append(under)
        under = clip.parents[under]
    groups: dict[str, list[int]] = {TRUNK: list(dict.fromkeys([*(at[b] for b in main), *above, *sorted(carriers - chained)]))}
    used = set(groups[TRUNK])
    for name, chain in clip.chains.items():
        own = [at[b] for b in chain if at[b] not in used]
        if own:
            groups[name] = own
            used |= set(own)
    for i in range(len(clip.names)):
        if i in used:
            continue
        top = i
        while clip.parents[top] >= 0 and clip.parents[top] not in used and clip.parents[top] not in chained:
            top = clip.parents[top]
        groups.setdefault(clip.names[top], []).append(i)
    return groups


def _weights(clip: Clip) -> np.ndarray:
    """Fatia de cada osso no comprimento somado de todos."""
    length = np.median(np.linalg.norm(clip.tails - clip.heads, axis=2), axis=0)
    return length / max(length.sum(), EPS)


def _carry(clip: Clip, bone: int) -> tuple[np.ndarray, np.ndarray]:
    """Movimento rígido de um osso de cada quadro ao seguinte: R (N-1, 3, 3) e t (N-1, 3). Sem rotações gravadas, só a que alinha o eixo dele."""
    head = clip.heads[:, bone]
    if clip.turns is not None:
        turn = clip.turns[1:, bone] @ clip.turns[:-1, bone].transpose(0, 2, 1)
    else:
        axis = unit(clip.tails[:, bone] - head)
        c, z = np.cross(axis[:-1], axis[1:]), np.zeros(clip.count - 1)
        cross = np.stack([np.stack([z, -c[:, 2], c[:, 1]], 1), np.stack([c[:, 2], z, -c[:, 0]], 1), np.stack([-c[:, 1], c[:, 0], z], 1)], 1)
        turn = np.eye(3) + cross + cross @ cross / np.maximum(1 + (axis[:-1] * axis[1:]).sum(1), .01)[:, None, None]
    return turn, head[1:] - np.einsum("nij,nj->ni", turn, head[:-1])


def energy(clip: Clip, groups: dict[str, list[int]]) -> tuple[dict[str, np.ndarray], dict[str, float] | None]:
    """Comprimento x velocidade de cada parte (N-1), em 1/s, sem o movimento do osso que a carrega; e a fatia de cada uma na tela, se há câmera."""
    core = groups[TRUNK][:max(1, len(_trunk(clip)))]
    middle, reach = (clip.heads + clip.tails) / 2, clip.tails - clip.heads
    out, screen = {}, {}
    lens = None if clip.view is None else np.broadcast_to(np.asarray(clip.view.matrix, float), (clip.count, 4, 4))[:-1]
    for name, bones in groups.items():
        c = middle[:, bones]
        step, parent = c[1:] - c[:-1], clip.parents[bones[0]]
        # um acessório pode acompanhar o corpo sem ser filho dele: vale o menor entre os movimentos, em relação ao pai e ao meio do tronco
        speed = lambda v: np.linalg.norm(v, axis=2, keepdims=True)                                                              # noqa: E731
        for carrier in [] if name == TRUNK else [parent] if name in clip.chains else [parent, core[len(core) // 2]]:
            if carrier >= 0:
                turn, shift = _carry(clip, carrier)
                own = c[1:] - np.einsum("nij,nbj->nbi", turn, c[:-1]) - shift[:, None]
                step = own if name in clip.chains else np.where(speed(own) < speed(step), own, step)
        q = (np.linalg.norm(reach[:-1, bones], axis=2) * np.linalg.norm(step, axis=2)).sum(1) * clip.fps / clip.size ** 2
        out[name] = np.maximum(smooth(q[:, None], .04 * clip.fps)[:, 0], 0) if clip.fps >= 24 else q
        if lens is not None:
            ahead = np.einsum("nij,nbj->nbi", lens[:, :3, :3], c[:-1]) + lens[:, None, :3, 3]
            w = np.einsum("nj,nbj->nb", lens[:, 3, :3], c[:-1]) + lens[:, None, 3, 3]
            seen, flat = w > 1e-9, np.array([clip.view.width, clip.view.height]) / 2
            w = np.where(seen, w, 1)[..., None]
            deep = lambda v: np.einsum("nj,nbj->nb", lens[:, 3, :3], v)[..., None]                                                # noqa: E731
            px = lambda v: np.linalg.norm((np.einsum("nij,nbj->nbi", lens[:, :2, :3], v) - ahead[..., :2] / w * deep(v)) / w * flat, axis=2)       # noqa: E731
            screen[name] = float((px(reach[:-1, bones]) * px(step) * seen).sum())
    total = sum(screen.values())
    return out, {k: _r(v / total) for k, v in screen.items()} if total > 0 else None


def _peaks(y: np.ndarray, floor: float, prominence: float = .25) -> list[tuple[float, float]]:
    """Picos (posição refinada, altura) que se destacam dos vales dos dois lados."""
    out = []
    for i in range(1, len(y) - 1):
        if not (y[i] >= y[i - 1] and y[i] > y[i + 1] and y[i] >= max(floor, EPS)):
            continue
        a = b = i
        while a > 0 and y[a - 1] <= y[i]:
            a -= 1
        while b < len(y) - 1 and y[b + 1] <= y[i]:
            b += 1
        if y[i] - max(y[a:i + 1].min(), y[i:b + 1].min()) >= prominence * y[i]:
            out.append((i + .5 * (y[i - 1] - y[i + 1]) / min(y[i - 1] - 2 * y[i] + y[i + 1], -EPS), float(y[i])))
    return out


def _active(y: np.ndarray, at: float, level: float = .2) -> tuple[float | None, float | None]:
    """Onde a curva cruza `level` do pico antes e depois dele; None se não cruza."""
    i = int(round(at))
    bar = level * y[i]
    a, b = np.flatnonzero(y[:i] <= bar), np.flatnonzero(y[i + 1:] <= bar)
    start = None if not len(a) else a[-1] + (bar - y[a[-1]]) / max(y[a[-1] + 1] - y[a[-1]], EPS)
    k = i + 1 + int(b[0]) if len(b) else 0
    return start, None if not len(b) else k - (bar - y[k]) / max(y[k - 1] - y[k], EPS)


def _layer(y: np.ndarray, at: float, fps: float) -> bool:
    """Parte que não descansa em volta do pico: respiração, cauda ondulando."""
    half, i = int(round(.5 * fps)), int(round(at))
    near = y[max(0, i - half):i + half + 1]
    return len(near) > half and bool(near.min() >= .3 * y[i])


def beats(clip: Clip, power: dict[str, np.ndarray], main: str | None = None) -> list[dict[str, Any]]:
    """Cada acento do corpo: a parte principal e o tamanho, o atraso e o papel das outras."""
    fps, total = clip.fps, sum(power.values())
    top = max(float(q.max()) for q in power.values())
    peaks, out = {name: _peaks(q, .05 * top) for name, q in power.items()}, []
    marks = [p[0] for p in _peaks(total, .15 * float(total.max()))]
    mine = lambda pos, at: abs(pos - at) / fps <= limit("batida") and all(abs(pos - at) <= abs(pos - m) for m in marks)       # noqa: E731
    for at in marks:
        if out and (at + .5) / fps - out[-1]["segundo"] <= .1:
            continue
        near = {n: max((p for p in peaks[n] if mine(p[0], at)), key=lambda p: p[1], default=None) for n in power}
        near = {n: p for n, p in near.items() if p}
        if not near:
            continue
        order = sorted(near, key=lambda n: -near[n][1])
        lead = main if main in near else order[0]
        when = _r((near[lead][0] + .5) / fps, 4)
        if out and out[-1]["principal"] == lead and out[-1]["partes"][lead]["pico"] == when:       # a soma tem dois picos; a parte principal, um
            continue
        first, parts = near[lead], {}
        for name in order:
            pos, height = near[name]
            late = (pos - first[0]) / fps
            start, end = _active(power[name], pos)
            parts[name] = {"tamanho": _r(height / first[1]), "atraso": _r(late), "comeco": None if start is None else _r((start + .5) / fps, 4),
                           "fim": None if end is None else _r((end + .5) / fps, 4), "pico": _r((pos + .5) / fps, 4),
                           "papel": "principal" if name == lead else "em camada" if _layer(power[name], pos, fps)
                           else "junto" if abs(late) <= .05 else "antes" if late < 0 else "depois"}
        spread = None
        seen = [p for p in parts.values() if p["tamanho"] >= limit("parte_minima")]
        if len(seen) >= 3 and all(p["comeco"] is not None and p["fim"] is not None for p in seen):
            spread = max(max(p[k] for p in seen) - min(p[k] for p in seen) for k in ("pico", "comeco", "fim"))
        out.append({"segundo": _r((at + .5) / fps), "principal": lead, "partes": parts,
                    "dividido": len(order) > 1 and near[order[1]][1] >= .9 * near[order[0]][1],
                    "abertura": None if spread is None else _r(spread, 4), "sincrono": None if spread is None else spread <= limit("junto")})
    return out


def _repeats(clip: Clip, found: list[dict[str, Any]]) -> bool:
    """As batidas voltam à mesma pose em intervalos iguais?"""
    if len(found) < 3:
        return False
    times = np.array([b["segundo"] for b in found])
    gaps = np.diff(times)
    x = clip.points()[np.minimum(np.round(times * clip.fps).astype(int), clip.count - 1)]
    x = x - x.mean(1, keepdims=True)
    away = np.array([[np.linalg.norm(p - q, axis=1).mean() for q in x] for p in x]) / clip.size + np.eye(len(x))
    return bool(gaps.std() <= .10 * gaps.mean() and (away.min(1) <= .03).mean() >= .5)


def _rests(power: dict[str, np.ndarray], found: list[dict[str, Any]], fps: float) -> bool:
    total = sum(power.values())
    rows = [int(round(b["segundo"] * fps - .5)) for b in found]
    return all(total[a:b + 1].min() < .10 * min(total[a], total[b]) for a, b in zip(rows, rows[1:]))


# ---------------------------------------------------------------- alertas

def _part(clip: Clip, groups: dict[str, list[int]], name: str) -> str | None:
    if name in groups:
        return name
    if name in clip.chains:
        name = clip.chains[name][0]
    return next((k for k, bones in groups.items() if name in clip.names and clip.index(name) in bones), None)


def _call(name: str) -> str:
    return NAMES.get(name, name)


def _of(name: str) -> str:
    return "d" + NAMES[name] if name in NAMES else "de " + name


def _times(seconds: Any, most: int = 6) -> str:
    seconds = list(seconds)
    return "; ".join(_num(t) for t in seconds[:most]) + " s" + (f" e mais {len(seconds) - most}" if len(seconds) > most else "")


def _hold_alerts(clip: Clip, dead: list[dict[str, Any]], unseen: list[Span], alive: bool, exact: bool) -> list[dict[str, Any]]:
    out, fps = [], clip.fps
    if dead and dead[0]["classe"] == "clipe_parado":
        if (clip.count - 1) / fps < limit("pausa_morta") - 1e-9 or _declared(clip, 0, clip.count - 1):
            return []
        return [alert(clip, "clipe_parado", 0, f"Nada se move em nenhum dos {clip.count} quadros do clipe.",
                      "Confira se a Action está ligada ao personagem, no slot certo e sem trilha muda. Se é uma pose parada de propósito, declare pose.",
                      (clip.count - 1) / fps, clip.count - 1, level="alerta" if alive else "aviso")]
    still = [d for d in dead if d["classe"] == "morta"]
    if alive and not exact and still:
        worst = max(still, key=lambda d: d["duracao"])
        times = "; ".join(f"{_num(d['duracao'])} s a partir de {_num(d['a'] / fps)} s" for d in still[:6])
        times += f"; e mais {len(still) - 6}" if len(still) > 6 else ""
        out.append(alert(clip, "pausa_morta", worst["a"], f"O corpo inteiro congela, sem nenhuma parte viva: {times}.",
                         "Deixe uma ou mais partes seguirem um pouco na direção em que chegaram, ou respirarem. "
                         "Se o congelamento é de propósito, declare a pausa.",
                         worst["duracao"], worst["b"] if worst["b"] > worst["a"] else clip.count - 1,
                         trechos=[[clip.frame(d["a"]), clip.frame(d["b"])] for d in still]))
    if alive and not exact and unseen:
        a, b = max(unseen, key=lambda s: s[1] - s[0])
        out.append(alert(clip, "pausa_invisivel", a, f"O corpo se move tão pouco que parece congelado: {_moments(clip, unseen)}.",
                         "Aumente a deriva ou a respiração até ela aparecer; a respiração comum vai de 0,6% a 1,1% do tamanho do corpo. Ou declare a pausa.",
                         (b - a) / fps, b, level="aviso", trechos=[[clip.frame(p), clip.frame(q)] for p, q in unseen]))
    return out


def _secondary_alerts(clip: Clip, groups: dict[str, list[int]], power: dict[str, np.ndarray], found: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Só com as partes declaradas: sem isso ninguém sabe qual é a ação principal."""
    out, fps = [], clip.fps
    lead = _part(clip, groups, (_list(clip.contract.get("principal")) or [""])[0])
    if lead is None:
        return []
    for name in dict.fromkeys(_part(clip, groups, s) for s in _list(clip.contract.get("secundaria"))):
        strong, close = [], []
        for beat in found:
            a, b = beat["partes"].get(lead), beat["partes"].get(name) if name != lead else None
            if not a or not b or power[lead][int(round(a["pico"] * fps - .5))] < limit("principal_agindo") * power[lead].max():
                continue
            if not (a["comeco"] or 0) <= b["pico"] <= (np.inf if a["fim"] is None else a["fim"]):
                continue
            if b["tamanho"] >= limit("domina"):
                strong.append((b["tamanho"], b["pico"]))
            elif b["tamanho"] >= limit("disputa") and abs(b["atraso"]) <= .05:
                close.append((b["tamanho"], b["pico"]))
        for hits, level in ((strong, "alerta"), ([] if strong else close, "aviso")):
            if hits:
                size, when = max(hits)
                times = _times(sorted(t for _, t in hits))
                verb = "domina" if level == "alerta" else "disputa com"
                out.append(alert(clip, "secundaria_domina", when * fps, f"O movimento {_of(name)} {verb} a ação principal, a {_of(lead)}: "
                                 f"tem {_num(size)} do tamanho dela, no mesmo momento, aos {times}.",
                                 f"Diminua o movimento {_of(name)}, ou leve o pico dele para antes ou depois do movimento {_of(lead)}.", size,
                                 part=name, level=level))
    main_peaks = [(p, *_active(power[lead], p[0], .5)) for p in _peaks(power[lead], .15 * float(power[lead].max()))]
    for name in dict.fromkeys(_part(clip, groups, s) for s in _list(clip.contract.get("acento"))):
        if name is None or name == lead:
            continue
        hidden, q = [], power[name]
        for pos, height in _peaks(q, max(.25 * float(q.max()), 1e-4)):
            start, end = _active(q, pos)
            if start is None or end is None or _layer(q, pos, fps):
                continue
            if any(a is not None and b is not None and a <= start and end <= b and height <= limit("parte_minima") * p[1] for p, a, b in main_peaks):
                hidden.append(((pos + .5) / fps, start, end))
        if hidden:
            when, start, end = hidden[0]
            out.append(alert(clip, "acento_escondido", start, f"O acento {_of(name)} acontece inteiro no meio do movimento {_of(lead)}, "
                             f"onde passa despercebido: aos {_times(h[0] for h in hidden)}.",
                             f"Leve o acento para antes do movimento {_of(lead)}, ou para depois que ele terminar.", len(hidden), end + 1, name))
    return out


def analyze(clip: Clip, poses: Poses | None = None, **options: Any) -> dict[str, Any]:
    """Pausas e ação secundária de um clipe. `poses`: as de find_poses, se já existirem."""
    missing: dict[str, str] = {}
    if clip.count < 3 or clip.size <= 2e-9:
        missing["pausas"] = missing["partes"] = "o clipe precisa de 3 quadros e de um corpo com tamanho"
        return {"medidas": {}, "alertas": [], "nao_avaliado": missing, "intencionais": []}
    fps, drawn, groups = clip.fps, drawings(clip), body_parts(clip)
    alive, (exact, fill, moves) = living(clip), mechanical(clip)
    dead = dead_spans(clip, drawn)
    still = dead[0]["classe"] in ("clipe_parado", "malha_viva") and dead[0]["b"] - dead[0]["a"] == clip.count - 1 if dead else False
    x, unseen = clip.points(), []
    if not still and not drawn.stepped:
        box = _visible(clip) * clip.size
        for a, b in still_spans(x, box, fps, limit("pausa_invisivel")):
            if _dead_share(dead, a, b) < .5 and not _slow_turn(x, a, b, box) and not _mesh_moves(clip, a, b, box):
                unseen.append((a, b))
    inside = [(a, b) for a, b in unseen if (a > 0) == (b < clip.count - 1) and not _declared(clip, a, b)]     # encostado numa ponta só: é sobra do clipe
    alerts = _hold_alerts(clip, dead, inside, alive, exact)
    again = repeated_frames(clip, drawn)
    if len(again) >= limit("repetidos"):
        alerts.append(alert(clip, "quadro_repetido", again[0],
                            f"{len(again)} quadros repetidos no meio do movimento, que engasga: aos {_times(i / fps for i in again)}.",
                            f"Asse de novo lendo as curvas no tempo exato de cada quadro a {fps:g} fps, sem repetir quadros.", len(again), again[-1],
                            quadros=[clip.frame(i) for i in again[:40]]))

    def span(d: dict[str, Any]) -> dict[str, Any]:
        return {"quadro": clip.frame(d["a"]), "ate": clip.frame(d["b"]), "segundo": clip.second(d["a"]), **{k: v for k, v in d.items() if k not in ("a", "b")}}

    lonely = [] if still or drawn.stepped else frozen_body(clip, groups)
    measures: dict[str, Any] = {
        "desenhos_por_s": _r(drawn.per_second, 2), "segurado": drawn.stepped, "vivo": alive,
        "mecanico": {"vale": exact, "preenchimento": None if fill is None else _r(fill), "movimentos": moves,
                     "declarado": clip.contract.get("mecanico") is not None},
        "pausas": [span(d) for d in dead], "pausas_vivas": [] if still or drawn.stepped else [span(d) for d in moving_holds(clip, dead, groups)],
        "pausas_invisiveis": [span({"a": a, "b": b, "duracao": _r((b - a) / fps), "excursao": _r(_reach(x[a:b + 1]).max() / clip.size, 5)}) for a, b in unseen],
        "corpo_congelado": [span(d) for d in lonely], "quadros_repetidos": len(again)}
    if lonely:
        alone: dict[tuple[str, ...], list[dict[str, Any]]] = {}
        for d in lonely:
            alone.setdefault(tuple(d["partes_vivas"]), []).append(d)
        said = [f"em {_moments(clip, [(d['a'], d['b']) for d in same])}, só {', '.join(map(_call, live))} se move{'m' if len(live) > 1 else ''} "
                f"({_num(100 * max(d['corpo_vivo'] for d in same), 0)}% do corpo)" for live, same in alone.items()]
        text = "; ".join(said) + "; o resto está congelado."
        measures["corpo_congelado_texto"] = text[0].upper() + text[1:]
    said = clip.contract.get("corrente_principal")
    if said and said not in clip.chains and said not in clip.names:
        missing["corrente_principal"] = "a corrente declarada não existe neste personagem"
    if not alive:
        missing["pausa_morta"] = missing["pausa_invisivel"] = "não é um personagem; para cobrar, declare vivo"
    elif drawn.stepped:
        missing["pausa_morta"] = missing["pausa_invisivel"] = "animação em desenhos segurados"
    elif exact:
        missing["pausa_morta"] = missing["pausa_invisivel"] = missing["tudo_junto"] = "movimento mecânico" + (
            "" if clip.contract.get("mecanico") else " provável, em velocidade constante; se não é de propósito, declare mecanico falso")

    if len(groups) < 2:
        missing["partes"] = "objeto sem partes" if clip.rigid else "o personagem não tem correntes de ossos separadas do tronco"
    elif still:
        missing["partes"] = "o clipe está parado"
    else:
        power, screen = energy(clip, groups)
        if clip.turns is None:
            missing["giro_do_tronco"] = "o clipe não tem rotações: a torção de um osso entra na conta do que ele carrega"
        lead = _part(clip, groups, (_list(clip.contract.get("principal")) or [""])[0])
        steps = drawn.stepped or held_body(clip).stepped                         # o corpo, mesmo que a raiz ande em todos os quadros
        found = [] if steps else beats(clip, power, lead)               # cada desenho novo pareceria um acento
        cycle = clip.cycle if clip.cycle is not None else (poses or find_poses(clip)).cycle or _repeats(clip, found)
        total = max(sum(float(q.sum()) for q in power.values()), EPS)
        measures |= {"energia": {k: {"media": _r(q.mean(), 4), "pico": _r(q.max(), 4), "fatia": _r(q.sum() / total)} for k, q in power.items()},
                     "energia_na_tela": screen, "batidas": found, "ciclo": bool(cycle), "partes": {k: [clip.names[i] for i in v] for k, v in groups.items()}}
        judged = [b for b in found if b["sincrono"] is not None]
        if steps:
            missing["tudo_junto"] = "animação em desenhos segurados"
        elif fps < limit("desenhos"):
            missing["tudo_junto"] = f"só {fps:.0f} desenhos por segundo; precisa de {limit('desenhos')}"
        elif len(judged) >= 3 and all(b["sincrono"] for b in judged) and not cycle and not exact and _rests(power, judged, fps):
            names = [n for n in groups if all(b["partes"].get(n, {}).get("tamanho", 0) >= limit("parte_minima") for b in judged)]
            alerts.append(alert(clip, "tudo_junto", judged[0]["segundo"] * fps,
                                f"Em {len(judged)} movimentos todas as partes começam, aceleram e param no mesmo instante"
                                f"{' (' + ', '.join(map(_call, names)) + ')' if names else ''}, aos {_times(b['segundo'] for b in judged)}.",
                                "Atrase acessórios e partes que seguem em relação à parte principal. No movimento humano medido, o atraso fica em até 0,25 s.",
                                max(b["abertura"] for b in judged), judged[-1]["segundo"] * fps, level="aviso"))
        if steps:
            missing["batidas"] = missing["secundaria_domina"] = missing["acento_escondido"] = "animação em desenhos segurados"
        else:
            alerts += _secondary_alerts(clip, groups, power, found)
        asked = [k for k in ("principal", "secundaria", "acento") for s in _list(clip.contract.get(k)) if _part(clip, groups, s) is None]
        for key in asked:
            missing[key] = "a parte declarada não existe neste personagem"
        if "principal" not in clip.contract:
            missing["secundaria_domina"] = missing["acento_escondido"] = "falta declarar a parte principal"
    papers = {"hit_stop": "golpe congelado", "declarada": "pausa declarada"}
    return {"medidas": measures, "alertas": alerts, "nao_avaliado": missing,
            "intencionais": [[d["a"], d["b"], papers[d["classe"]]] for d in dead if d["classe"] in papers]}
