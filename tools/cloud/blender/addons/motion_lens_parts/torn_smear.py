"""Smear rasgado (forma TORN) no Blender: a silhueta é que borra, não uma faixa por cima dela.

No instante mais rápido a parte some e vira lascas rasgadas no arco que ela percorreu. Logo antes e logo depois, a borda de trás dela
sai numa aba de dentes. O resto do personagem fica intacto.

Tudo sai do próprio desenho, visto pela câmera, com o material, o UV e a luz que ele tinha. Vale para desenho plano, malha 3D e objeto
sem ossos. O desenho do rasgo está em `smear/`, que não depende do Blender, e a leitura da cena, em `torn_stage.py`; aqui se escolhe quando
borrar e se criam os objetos.

Não muda a animação nem a malha: as lascas são objetos da coleção ML_Exaggeration, e a parte some por um modificador Mask ligado só
naqueles quadros. `clear_torn_smear` desfaz tudo. Se a criação falha, o smear que já havia fica como estava.
"""
from __future__ import annotations

from contextlib import contextmanager
from dataclasses import dataclass
import itertools
import json
import math
import os
from typing import Any

import bpy
import numpy as np

from .common import _context, _remove_object_and_data, _restore_frame, resolve_target
from .smear import tear
from .smear.style import Style, parse_style
from .smear.sweep import Silhouette, as_one, barycentric, best_poses, outlines, sizes
from .torn_stage import Part, Stage, View, bones_with_mesh, family, find_parts, interval, read_meshes, shown_layers

COLLECTION = "ML_Exaggeration"
SHAPE = "TORN"
MASK = "ML_Smear_"                  # começo do nome do grupo de vértices e do modificador que escondem a parte; depois vêm um número e o nome dela
OF = "motion_lens_smear_of"         # de quem é o smear: na lasca, o próprio alvo; na malha que some, o nome que ele tinha
SCHEMA = "arenamon.motion-lens-smear/1"

APART = 3                           # distância mínima, em tiques, entre dois borrões da mesma parte
STILL = 0.15                        # num quadro pedido à mão, a parte que anda menos que isto não borra
LEAD = 0.8                          # num quadro vizinho, só tem franja quem ainda anda ao menos isto da parte que mais anda: no vídeo, a perna da frente
BEHIND = 0.001                      # a franja fica este tanto atrás da superfície, em tamanhos da parte: a raiz não aparece
LAYER = 2e-4                        # distância entre duas lascas da mesma parte, em tamanhos dela
TINY = 0.02                         # a parte que na tela está menor que isto do seu maior tamanho ainda não apareceu: nasceu agora, ou já sumiu
SHOWN = ("is_holdout", "is_shadow_catcher", "visible_diffuse", "visible_glossy", "visible_transmission", "visible_volume_scatter")
WINDOWS = 5                         # borrões por modificador Mask: a expressão de um driver tem limite de tamanho


def _asked_parts(text: str) -> list[tuple[str, list[str]]]:
    """'Braco, Cauda=Cauda1+Cauda2' vira [(nome, ossos)]: a vírgula separa as partes e o + junta ossos numa só. Nome repetido é a mesma parte."""
    out: dict[str, list[str]] = {}
    for item in text.replace(";", ",").split(","):
        name, equal, bones = (v.strip() for v in item.partition("="))
        names = [b.strip() for b in (bones if equal else name).split("+") if b.strip()]
        if names:
            bones = out.setdefault(name or "+".join(names), [])
            bones += [b for b in dict.fromkeys(names) if b not in bones]
    return list(out.items())


# ---------------------------------------------------------------------------------------------------- quando borrar

def _travels(stage: Stage, first: int, last: int, hold: int) -> tuple[dict[str, dict[int, float]], dict[str, set[int]]]:
    """Por parte: quanto ela anda num tique em volta de cada borrão possível, em tamanhos dela, e em quais deles ela borra sem ninguém pedir.

    A chave é o primeiro quadro do borrão. Sem pedido, ela não some na primeira imagem da animação, da cena ou de uma tomada, nem na última, nem
    quando acaba de aparecer ou vai desaparecer.
    """
    speeds, free = {}, {}
    for name, xy in stage.watch(first, last).items():
        here = np.isfinite(xy[..., 0])
        middle = np.where(here[..., None], xy, 0).sum(1, keepdims=True) / np.maximum(here.sum(1), 1)[:, None, None]
        size = np.where(here.any(1), sizes(np.where(here[..., None], xy, middle)), np.nan)
        here = here & (size > TINY * np.nanmax(size, initial=0.0))[:, None]
        steps = np.linalg.norm(np.diff(xy, axis=0), axis=-1)
        steps[[cut - first - 1 for cut in stage.cuts]] = np.nan
        speeds[name], free[name] = {}, set()
        for start in range(max(1, len(xy) - hold + 1)):
            centre = start + (hold - 1) / 2
            seen, wide = here[int(centre)], _between(size, centre)
            if seen.any():
                far = _around(steps, centre, stage.tick / 2)[seen]
                speeds[name][first + start] = float(np.percentile(far, 90) / (wide if np.isfinite(wide) else size[int(centre)]))
                a, b = start - 1, start + hold
                if a >= 0 and b < len(xy) and here[a:b + 1].any(1).all() and stage.together(first + a, first + b):
                    free[name].add(first + start)
    return speeds, free


def _around(steps: np.ndarray, at: float, reach: float) -> np.ndarray:
    """Quanto cada ponto anda de `at - reach` a `at + reach`, em quadros. Num corte de câmera, ou no quadro em que ele aparece, não há passo a
    medir: ele segue como andava do outro lado."""
    step = lambda k: steps[k] if 0 <= k < len(steps) else np.zeros(steps.shape[1])       # fora da animação ele está parado
    total, here = np.zeros(steps.shape[1]), int(at)
    for way, k, known in ((1, here, step(here - 1)), (-1, here - 1, step(here))):
        while min(k + 1, at + reach) > max(k, at - reach):
            known = np.where(np.isnan(step(k)), known, step(k))
            total = total + (min(k + 1, at + reach) - max(k, at - reach)) * known
            k += way
    return np.nan_to_num(total)


def _between(values: np.ndarray, at: float):
    at = min(max(at, 0.0), len(values) - 1.0)
    i = min(int(at), len(values) - 2)
    return values[i] * (1 - at + i) + values[i + 1] * (at - i)


def _peaks(sweeps: dict[int, float], least: float, apart: int) -> list[int]:
    """O instante mais rápido de cada arrancada. Um movimento que segue na mesma velocidade conta uma vez só, no meio dele."""
    tops: list[list[int]] = []
    for f in sorted(sweeps):
        if sweeps[f] >= least and sweeps[f] >= 0.98 * max(sweeps.get(f - 1, 0.0), sweeps.get(f + 1, 0.0)):
            if tops and tops[-1][-1] == f - 1:
                tops[-1].append(f)
            else:
                tops.append([f])
    chosen: list[int] = []
    for f in sorted((top[len(top) // 2] for top in tops), key=sweeps.get, reverse=True):
        if all(abs(f - g) >= apart for g in chosen):
            chosen.append(f)
    return sorted(chosen)


def _together(chosen: dict[str, list[int]], travels: dict[str, dict[int, float]], tick: float) -> dict[str, list[int]]:
    """Partes que arrancam com menos de um tique de diferença borram nos mesmos quadros, os da que corre mais: o corpo não fica pela metade."""
    left = sorted(((travels[name][f], f, name) for name, starts in chosen.items() for f in starts), reverse=True)
    out: dict[str, set[int]] = {name: set() for name in chosen}
    while left:
        lead = left[0][1]
        for _speed, f, name in left:
            if abs(f - lead) < tick:
                out[name].add(lead if lead in travels[name] else f)          # a que ainda não apareceu no quadro da outra fica com o seu
        left = [item for item in left if abs(item[1] - lead) >= tick]
    return {name: sorted(starts) for name, starts in out.items()}


# ---------------------------------------------------------------------------------------------------- o que desenhar em cada quadro

@dataclass
class Drawing:
    """O rasgo de uma parte num trecho de quadros: o borrão ou a franja de um vizinho dele."""

    part: Part
    frames: list[int]
    centre: float
    kind: str
    cut: Silhouette | None
    shards: list[Any]
    seed: list[int]


def _cut(stage: Stage, part: Part, centre: float, start: float, stop: float, back: float, ahead: float, span: float = 0.0) -> Silhouette | None:
    """A silhueta da parte no quadro `centre`. Num borrão, que vai de -`span` a `span`, a da pose em que ela aparece melhor. Nada, se ela não está ali."""
    path = stage.path(part, centre, start, stop)
    if path is None:
        return None
    n, here = np.arange(path.xy.shape[1]), stage.there(part, centre)
    whole = np.where(here[part.tris].all(1)[:, None], part.tris, np.flatnonzero(here)[0])       # a face de quem não aparece encolhe até sumir
    for pose, limb in best_poses(path, whole, span, stage.read(centre).view.persp) if span else [(0.0, False)]:
        spot, tris = path.at(np.full(len(n), pose), n), whole
        if part.side.any():                                                 # material de um lado só: o avesso não aparece
            a, b, c = np.moveaxis(spot[tris][..., :2], 1, 0)
            turn = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
            tris = np.where((turn * part.side < 0)[:, None], tris[:, :1], tris)
        try:
            cut = Silhouette(path, spot[:, 2], tris, part.tri_mat, back, ahead, pose, limb)
        except ValueError as error:
            raise RuntimeError(f"Quadro {centre:g}, parte '{part.name}': {error}") from None
        if not limb or cut.fan is not None:
            break
    return cut


def _burst(stage: Stage, style: Style, part: Part, frames: list[int], seed: list[int]) -> Drawing:
    centre, wide = (frames[0] + frames[-1]) / 2, max(style.span, style.reach)
    cut = _cut(stage, part, centre, -wide, wide, 0.5, 0.5, style.span)
    return Drawing(part, frames, centre, "borrao", cut, tear.burst(np.random.default_rng([*seed, 0]), style, cut) if cut else [], seed)


def _bodies(stage: Stage, style: Style, parts: list[Part], frames: list[int]) -> list[Part]:
    """As partes que borram nestes quadros, com as que andam como um corpo só já juntas: quem pula inteiro rasga inteiro, e não membro a membro."""
    centre, moves = (frames[0] + frames[-1]) / 2, []
    for part in parts if len(parts) > 1 else ():
        path, seen = stage.path(part, centre, -style.span, style.span), np.flatnonzero(stage.there(part, centre))
        if path is not None:
            pick = seen[np.linspace(0, len(seen) - 1, min(len(seen), 60)).astype(int)]
            moves.append((part, np.stack([path.at(np.full(len(pick), t), pick) for t in (-style.span, 0.0, style.span)])))
    groups = [[moves[i][0] for i in group] for group in as_one([move for _part, move in moves])]
    alone = [[part] for part in parts if not any(part in group for group in groups)]
    return [stage.union(group) for group in sorted(groups + alone, key=lambda group: parts.index(group[0]))]


def _fringes(stage: Stage, style: Style, bursts: list[Drawing], first: int, last: int) -> list[Drawing]:
    """A franja dos quadros vizinhos de cada borrão. O mesmo sorteio nos quadros de um lado: os dentes andam com a borda, sem piscar.

    A parte que some no borrão sem deixar lasca, atrás de outra, fica limpa também aqui: no vídeo, só a perna da frente tem franja. De um corpo
    que borrou inteiro, entra aqui quem não está ocupado com outro borrão ou outra franja.
    """
    parts, out = {part.name: part for part in stage.parts}, []
    busy = {(name, f) for burst in bursts for name in burst.part.names for f in burst.frames}
    for before in (False, True):                                            # entre dois borrões, vale a franja do que passou
        for burst in (b for b in bursts if b.shards):
            for k in range(1, len(burst.frames) + 1):
                f = burst.frames[0] - k if before else burst.frames[-1] + k
                free = [parts[name] for name in burst.part.names if (name, f) not in busy]
                if not free or not first <= f <= last or not stage.together(burst.centre, f):
                    continue
                part = stage.union(free)
                cut = _cut(stage, part, f, -1, 1, 0.5, 0.5)
                shards = tear.fringe(np.random.default_rng([*burst.seed, 1 + before]), style, cut) if cut else []
                if shards:
                    busy |= {(name, f) for name in part.names}
                    out.append(Drawing(part, [f], f, "franja", cut, shards, burst.seed))
    return out


def _settle(drawings: list[Drawing]) -> None:
    """Partes que borram no mesmo quadro abrem espaço umas para as outras: quem está mais perto da câmera fica inteiro."""
    left = sorted(drawings, key=lambda d: d.frames[0])
    while left:
        crowd, frames = [left.pop(0)], set()
        frames.update(crowd[0].frames)
        while left and left[0].frames[0] in frames:
            crowd.append(left.pop(0))
            frames.update(crowd[-1].frames)
        crowd.sort(key=lambda d: float(np.median(d.cut.depth)))
        for drawing, shards in zip(crowd, tear.settle([d.shards for d in crowd])):
            drawing.shards = shards


def _draw(stage: Stage, style: Style, scene, asked: list[int], first: int, last: int) -> tuple[list[Drawing], list[dict[str, Any]], dict[str, dict[int, float]]]:
    """Escolhe os quadros de cada parte e desenha os borrões e as franjas. Devolve também o relato de cada parte e quanto ela anda em cada quadro."""
    hold = max(1, round(style.hold * stage.tick))
    travels, free = _travels(stage, first, last, hold)
    if asked:
        chosen = {name: [f for f in asked if speeds.get(f, 0.0) >= STILL] for name, speeds in travels.items()}
    else:
        least, apart = scene.motion_lens_smear_min_sweep, math.ceil(APART * stage.tick)
        chosen = _together({name: _peaks({f: v for f, v in speeds.items() if f in free[name]}, least, apart) for name, speeds in travels.items()}, travels, stage.tick)
    swept, report, crowds = [], {}, {}
    for part in stage.parts:
        speeds, starts = travels[part.name], chosen[part.name]
        peak = max(speeds, key=speeds.get, default=first)
        report[part.name] = {"part": part.name, "frames": [], "edge_on": [], "covered": [], "peak_frame": peak, "peak_sweep": round(speeds.get(peak, 0.0), 3)}
        for start in starts:                                                # o borrão acaba no próximo, no fim da animação ou num corte
            stop = min(start + hold, last + 1, *(f for f in (*starts, *stage.takes) if f > start))
            crowds.setdefault((start, stop), []).append(part)
    numbers = {part.name: number for number, part in enumerate(stage.parts)}
    for (start, stop), crowd in sorted(crowds.items(), key=lambda item: item[0]):
        for body in _bodies(stage, style, crowd, list(range(start, stop))):
            seed = [scene.motion_lens_smear_seed, round((start - first) / stage.tick), numbers[body.names[0]]]      # o tempo, e não o quadro
            drawing = _burst(stage, style, body, list(range(start, stop)), seed)
            for name in body.names:
                report[name]["frames" if drawing.shards else "edge_on"].append(start)
            if drawing.shards:
                swept.append(drawing)
    _settle(swept)
    for drawing in (d for d in swept if not d.shards):                      # outra parte já ocupa o lugar, e esta só some
        for name in drawing.part.names:
            report[name]["covered"].append(drawing.frames[0])
    fringes = _fringes(stage, style, swept, first, last)
    if len(stage.parts) > 1:
        paces = [(d.centre, tear.pace(d.cut)) for d in fringes]
        fringes = [d for d, (frame, pace) in zip(fringes, paces) if pace >= LEAD * max(p for f, p in paces if f == frame)]
    return sorted(swept + fringes, key=lambda d: d.frames[0]), list(report.values()), travels


# ---------------------------------------------------------------------------------------------------- objetos na cena

def _light(view: View, drawing: Drawing) -> dict[int, np.ndarray]:
    """Por material, para onde olha a superfície visível da parte, em média: a lasca é plana e pega a mesma luz que ela pegava."""
    cut, part = drawing.cut, drawing.part
    n = cut.path.xy.shape[1]
    corner = view.world(cut.path.at(np.full(n, cut.pose), np.arange(n)))[cut.tris]
    normal = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-20)
    middle = corner.mean(1)
    toward = view.origin - middle if view.persp else np.broadcast_to(-view.forward, middle.shape)
    normal = np.where((normal * toward).sum(1, keepdims=True) < 0, -normal, normal)
    seen = np.bincount(cut.ids[cut.ids >= 0], minlength=len(part.tris))
    out = {}
    for material in np.unique(part.tri_mat):
        total = (normal * (seen * (part.tri_mat == material))[:, None]).sum(0)
        long = float(np.linalg.norm(total))
        out[int(material)] = total / long if long > 1e-9 else -view.forward
    return out


def _corners(grid) -> np.ndarray:
    """Por quadrado de uma grade, o que há nos quatro cantos dele, em volta."""
    return np.stack((grid[:-1, :-1], grid[:-1, 1:], grid[1:, 1:], grid[1:, :-1]), 2)


def _slopes(cut: Silhouette, values) -> np.ndarray:
    """Por triângulo, quanto uma camada muda a cada pixel de lado e a cada pixel de altura. Infinito num triângulo sem área."""
    spot, change = cut.px[cut.tris], values[:, 1:] - values[:, :1]
    (a, b), (c, d) = np.moveaxis(spot[:, 1:] - spot[:, :1], 0, -1)
    area = a * d - b * c
    flat = np.abs(area) < 1e-6
    inverse = np.array(((d, -b), (-c, a))) / np.where(flat, 1.0, area)
    return np.where(flat[:, None, None], np.inf, np.einsum("ijt,tjk->tik", inverse, change))


def _skin(part: Part, cut: Silhouette, y, x, slopes) -> tuple[np.ndarray, dict[tuple[str, str], np.ndarray]]:
    """Por quadrado de uma lasca, o triângulo do desenho no meio dele e, por camada, o valor nos quatro cantos.

    Cada canto lê o desenho embaixo dele. Se entre ele e o meio há uma emenda do UV, ou outro material, vale o lado do meio: senão o quadrado
    passaria por tudo o que há na textura entre um lado e o outro da emenda.
    """
    tri, w = cut.weights(y, x)
    w = w.clip(0, 1)
    mine, own = _corners(w / w.sum(-1, keepdims=True)), _corners(tri)
    middle = cut.hit((y[:-1, :-1] + y[1:, 1:]) / 2, (x[:-1, :-1] + x[1:, 1:]) / 2)
    spot = _corners(np.stack((x, np.floor(y) + 0.5), -1))
    theirs = barycentric(cut.px[cut.tris[middle]][:, :, None], spot)
    inside = theirs.clip(0, 1)
    inside /= inside.sum(-1, keepdims=True)
    far, other = np.linalg.norm(spot - spot.mean(2, keepdims=True), axis=-1) + 1, part.tri_mat[own] != part.tri_mat[middle][..., None]
    out = {}
    for key, values in part.layers.items():
        here, there = (values[own] * mine[..., None]).sum(-2), values[middle][:, :, None]
        with np.errstate(invalid="ignore"):                                 # infinito menos infinito: não há como saber, e vale o canto
            a, b = slopes[key][own], slopes[key][middle][:, :, None]
            slack = 2 * np.linalg.norm(a - b, axis=(-2, -1)) + 0.25 * np.maximum(np.linalg.norm(a, axis=(-2, -1)), np.linalg.norm(b, axis=(-2, -1)))
            seam = np.linalg.norm(here - (there * theirs[..., None]).sum(-2), axis=-1) > slack * far + 1e-4
        out[key] = np.where((other | seam)[..., None], (there * inside[..., None]).sum(-2), here)
    return middle, out


def _contours(shard, world, solid, area, color) -> list[dict[str, Any]]:
    """Os contornos de uma lasca, para desenhar nesta ordem: ela inteira no material que cobre mais área e, por cima, onde há outro, do contorno
    maior para o menor. O que está dentro de um anel vem depois dele: um contorno não tem buraco."""
    if not solid.any():
        return []
    cover = np.bincount(color[solid], weights=np.abs(area[solid]))
    base, rings = int(cover.argmax()), []
    for material in (int(m) for m in np.flatnonzero(cover)):
        for line in outlines(solid & (color == material)):
            inside = _filled(line.astype(int), solid.shape)
            rings.append((int(inside.sum()), material, line.astype(int), inside))
    out, painted = [{"kind": shard.kind, "points": tear.ring(world), "material": base}], np.full(solid.shape, base)
    for _size, material, line, inside in sorted(rings, key=lambda ring: -ring[0]):
        if (painted[inside & solid & (color == material)] != material).any():
            painted[inside] = material
            out.append({"kind": shard.kind, "points": world[line[:, 1], line[:, 0]], "material": material})
    return out


def _filled(line, shape) -> np.ndarray:
    """Os quadrados de uma grade que ficam dentro deste contorno, que anda pelas quinas deles."""
    walls = np.zeros((shape[0], shape[1] + 1), dtype=int)
    for (x0, y0), (x1, y1) in zip(line, np.roll(line, -1, 0)):
        if x0 == x1:
            walls[min(y0, y1):max(y0, y1), x0] += 1
    return np.cumsum(walls, axis=1)[:, :-1] % 2 == 1


def _rooms(stage: Stage, drawings: list[Drawing]) -> list[float]:
    """Por desenho, quanto as lascas dele podem avançar para a câmera sem passar da parte que está logo à frente num mesmo quadro."""
    deep = [float(np.median(d.cut.depth)) for d in drawings]
    return [min((far - near for other, near in zip(drawings, deep) if near < far and not set(other.frames).isdisjoint(d.frames)), default=math.inf) / 2
            for d, far in zip(drawings, deep)]


def _make_objects(stage: Stage, drawing: Drawing, room: float, target, action, shelves) -> tuple[list[Any], list[dict[str, Any]]]:
    """As lascas de um desenho, e os contornos delas. É um objeto só, a não ser que a parte junte objetos que o render trata de modo diferente: na cor
    (Object Info), no que recortam ou refletem, ou na coleção, que uma camada de render pode mostrar sem a outra. `room`: ver `_rooms`."""
    part, cut, look = drawing.part, drawing.cut, stage.read(drawing.centre)
    real = cut.size * (float(np.median(cut.depth)) if look.view.persp else 1.0)            # o tamanho da parte no mundo
    slopes = {key: _slopes(cut, values) for key, values in part.layers.items()}
    step = min(LAYER * real, max(room / len(drawing.shards), LAYER * real / 20))
    tints = [(*look.tints.get(piece.ob.name, ((1.0, 1.0, 1.0, 1.0), 0)), tuple(getattr(piece.ob, flag) for flag in SHOWN), shelves[piece.ob])
             for piece in part.pieces]
    kinds = list(dict.fromkeys(tints))
    tint_of = np.repeat([kinds.index(tint) for tint in tints], [len(piece.tris) for piece in part.pieces])
    verts, faces, under, lines, base = [], [], [], [], 0
    layers: dict[tuple[str, str], list[np.ndarray]] = {key: [] for key in part.layers}
    for number, shard in enumerate(drawing.shards):
        flat, (y, x) = shard.points(), shard.source()
        flat[..., 2] += BEHIND * real if drawing.kind == "franja" else -step * number
        world, size = look.view.world(flat), flat.shape[0] * flat.shape[1]
        a, b, c, d = np.moveaxis(_corners(flat[..., :2]), 2, 0)
        p, q = c - a, d - b
        area = p[..., 0] * q[..., 1] - p[..., 1] * q[..., 0]
        solid, turned = np.abs(area) > 1e-9 * cut.size ** 2, (area < 0)[..., None]
        quads = _corners(np.arange(size).reshape(flat.shape[:2]))
        tri, skin = _skin(part, cut, y, x, slopes)
        verts.append(world.reshape(-1, 3))
        faces.append(np.where(turned, quads[..., ::-1], quads)[solid] + base)               # a face olha sempre para a câmera
        for key, values in skin.items():
            layers[key].append(np.where(turned[..., None], values[:, :, ::-1], values)[solid])
        under.append(tri[solid])
        lines += _contours(shard, world, solid, area, part.tri_mat[tri])
        base += size
    verts, faces, under = (np.concatenate(v) for v in (verts, faces, under))
    layers = {key: np.concatenate(values) for key, values in layers.items()}
    light, made = _light(look.view, drawing), []
    for kind, tint in enumerate(kinds):
        use = tint_of[under] == kind
        if use.any():
            used, corner = np.unique(faces[use], return_inverse=True)
            made.append(_make_object(drawing, verts[used], corner.reshape(-1, 4), part.tri_mat[under[use]], {key: v[use] for key, v in layers.items()},
                                     light, tint, target, action))
    return made, lines


def _make_object(drawing: Drawing, verts, faces, mats, layers, light, tint, target, action):
    part = drawing.part
    me = bpy.data.meshes.new("ML_Smear")
    me.from_pydata(verts.tolist(), [], faces.tolist())
    used = list(dict.fromkeys(part.materials[m] for m in np.unique(mats)))
    for material in used:
        me.materials.append(material)
    slot = {int(m): used.index(part.materials[m]) for m in np.unique(mats)}
    me.polygons.foreach_set("material_index", np.array([slot[int(m)] for m in mats], dtype=np.int32))
    for (kind, name), values in layers.items():
        corners = values.astype(np.float32).ravel()
        if kind == "cor":
            me.color_attributes.new(name, 'FLOAT_COLOR', 'CORNER').data.foreach_set("color", corners)
        elif len(me.uv_layers) < 8:
            layer = me.uv_layers.new(name=name)
            layer.uv.foreach_set("vector", corners)
            layer.active_render = name == part.shown["uv"]
    if part.shown["cor"]:
        me.color_attributes.render_color_index = me.color_attributes.active_color_index = me.color_attributes.find(part.shown["cor"])
    me.update()
    me.normals_split_custom_set(np.repeat(np.stack([light[int(m)] for m in mats]), 4, 0).tolist())
    ob = bpy.data.objects.new(me.name, me)
    ob.visible_shadow = False
    ob.color, ob.pass_index, shown, shelf = tint
    for flag, value in zip(SHOWN, shown):
        setattr(ob, flag, value)
    shelf.objects.link(ob)
    window = [drawing.frames[0], drawing.frames[-1]]
    for key, value in ((OF, target.obj), ("motion_lens_generated", True), ("motion_lens_shape", SHAPE), ("motion_lens_target", target.name),
                       ("motion_lens_action", action.name if action else ""), ("motion_lens_window", window), ("motion_lens_kind", drawing.kind),
                       ("motion_lens_part", part.name)):
        ob[key] = value
    for prop in ("hide_viewport", "hide_render"):
        for f, hidden in ((window[0] - 1, True), (window[0], False), (window[1] + 1, True)):
            setattr(ob, prop, hidden)
            ob.keyframe_insert(prop, frame=f)
    return ob


def _ours(coll) -> bool:
    return coll.library is None and coll.name.partition(".")[0] == COLLECTION


def _seen_as(view_layer, ob) -> tuple[bool, bool, bool]:
    """Como esta camada de render trata este objeto: (não mostra, só recorta, só entra no que é indireto)."""
    inside = set(ob.users_collection)
    homes = [layer for layer in shown_layers(view_layer) if layer.collection in inside]
    return not homes, any(layer.holdout for layer in homes), any(layer.indirect_only for layer in homes)


def _shelf(target, ob):
    """A coleção das lascas deste objeto: nas cenas em que o alvo está e em nenhuma outra, e em cada camada de render tratada como ele. Objetos que
    as camadas tratam igual dividem a mesma."""
    scenes = set(target.users_scene)
    views = [(scene, view, _seen_as(view, ob)) for scene in scenes for view in scene.view_layers]
    for coll in (c for c in bpy.data.collections if _ours(c) and not c.hide_render):
        homes = {scene for scene in bpy.data.scenes if coll in scene.collection.children_recursive}
        if homes == scenes and all(scene.collection.children.get(coll.name) == coll for scene in scenes):
            layers = [(view.layer_collection.children[coll.name], seen) for _scene, view, seen in views]
            if all((layer.exclude, layer.holdout, layer.indirect_only) == seen or layer.exclude and seen[0] for layer, seen in layers):
                return coll
    coll = bpy.data.collections.new(COLLECTION)
    for scene in scenes:
        scene.collection.children.link(coll)
    for _scene, view, seen in views:
        layer = view.layer_collection.children[coll.name]
        layer.exclude, layer.holdout, layer.indirect_only = seen
    return coll


def _mark(parts: list[Part]) -> None:
    """Dá a cada parte um grupo de vértices em cada malha dela. Com o modificador Mirror, um par .L/.R, que ele troca de lado. O objeto que entra
    inteiro usa outro, sempre vazio: o Mask tira tudo o que não está nele, e assim some também o que os modificadores criam. São dois porque a mesma
    malha pode estar na parte dos dois jeitos."""
    pieces = [piece for part in parts for piece in part.pieces]
    taken = {_number(g.name) for piece in pieces for g in piece.ob.vertex_groups if g.name.startswith(MASK)}
    free = (n for n in itertools.count() if str(n) not in taken)
    active = {piece.ob: piece.ob.vertex_groups.active_index for piece in pieces if len(piece.ob.vertex_groups)}
    for part, number in zip(parts, free):
        base = f"{MASK}{number}_{part.name.encode()[:40].decode(errors='ignore')}"          # o nome de um grupo tem no máximo 63 bytes
        part.group = base + (".L" if any(piece.other is not None for piece in part.pieces) else "")
        for piece in part.pieces:
            piece.group = base + ".inteiro" if piece.whole else part.group
            for key, chosen in ((piece.group, piece.chosen or []), (base + ".R", piece.other)):
                if chosen is not None:
                    layer = piece.ob.vertex_groups.get(key) or piece.ob.vertex_groups.new(name=key)
                    layer.add(chosen, 1.0, 'REPLACE')
    for ob, index in active.items():
        ob.vertex_groups.active_index = index


def _hide(stage: Stage, part: Part, windows: list[list[int]]) -> None:
    """A parte some só nesses quadros, e nela só os objetos que ali apareceriam. É driver, e não chave, para não escrever na Action de ninguém."""
    for number, piece in enumerate(part.pieces):
        seen = stage.on.get((part.name, number), set())
        spans, active = [(frames[0], frames[-1]) for frames in windows if seen.intersection(frames)], piece.ob.modifiers.active
        for i in range(0, len(spans), WINDOWS):
            mods = piece.ob.modifiers
            mod = mods.new(part.group, 'MASK')
            mod.vertex_group, mod.invert_vertex_group, mod.threshold = piece.group, not piece.whole, 0.5
            if any(m.use_pin_to_last for m in mods):                        # o que está preso no fim da pilha roda depois de todos, e o Mask depois dele
                mod.use_pin_to_last = True
                mods.move(mods.find(mod.name), len(mods) - 1)
            for prop in ("show_viewport", "show_render"):
                driver = mod.driver_add(prop).driver
                driver.type = 'SCRIPTED'
                driver.expression = " or ".join(f"({a} <= frame and frame < {b + 1})" for a, b in spans[i:i + WINDOWS])
        if spans and active is not None:
            piece.ob.modifiers.active = active


# ---------------------------------------------------------------------------------------------------- o smear que já existe

def _shards() -> list[Any]:
    return [ob for ob in bpy.data.objects if ob.get("motion_lens_shape") == SHAPE]


def _masks(ob) -> list[Any]:
    return [m for m in ob.modifiers if m.type == 'MASK' and m.name.startswith(MASK)]


def _number(name: str) -> str:
    return name[len(MASK):].partition("_")[0]


def _smear_of(name: str) -> tuple[list[Any], list[Any], dict[Any, Any]]:
    """(as lascas deste alvo, os objetos que elas escondem, o dono de cada objeto que está no smear de outro).

    A lasca aponta para o alvo, e acompanha se ele muda de nome. A malha que some guarda o nome que ele tinha: vale se ela ainda anda com ele, e
    por isso a cópia de um personagem não passa pelo original.
    """
    target, shards, owners = bpy.data.objects.get(name), {}, {}
    for ob in _shards():
        who = ob.get(OF)
        shards[ob] = who if who is not None and who.users_scene else None   # o apagado só continua no arquivo por causa da lasca
        if shards[ob] is not None:
            owners.setdefault(who, set()).add(ob["motion_lens_target"])
    names = {name, *owners.get(target, ())}
    mine = [ob for ob, who in shards.items() if (who == target if who is not None else ob["motion_lens_target"] in names)]
    families = {who: family(who) for who in {*owners, *([target] if target is not None else [])}}
    hidden, others = [], {}
    for ob in (o for o in bpy.data.objects if o.type == 'MESH' and _masks(o)):
        owner = next((who for who, known in owners.items() if ob.get(OF) in known and ob in families[who]), None)
        if owner is not None and owner != target:
            others[ob] = owner
        elif owner is not None or ob in families.get(target, ()) or ob.get(OF) in names:
            hidden.append(ob)
    return mine, hidden, others


def _park(hidden, off: bool) -> None:
    """Desliga por um instante o que esconde estes objetos, para ler as malhas inteiras. `off` falso liga de novo."""
    for ob in hidden:
        for curve in ob.animation_data.drivers if ob.animation_data else ():
            if curve.data_path.startswith(f'modifiers["{MASK}'):
                curve.mute = off
        for mod in _masks(ob) if off else ():
            mod.show_viewport = mod.show_render = False


def _remove(shards, masks: dict[Any, list[str]]) -> None:
    """Apaga estas lascas e, em cada objeto, estes modificadores, com o que só servia a eles."""
    homes = {coll for ob in shards for coll in ob.users_collection if _ours(coll)}
    for ob in shards:
        action = ob.animation_data.action if ob.animation_data else None
        _remove_object_and_data(ob)
        if action is not None and action.users == 0:
            bpy.data.actions.remove(action)
    for coll in homes:
        if not coll.objects and not coll.children:
            bpy.data.collections.remove(coll)
    for ob, names in masks.items():
        for mod in [ob.modifiers[name] for name in names]:
            for prop in ("show_viewport", "show_render"):
                mod.driver_remove(prop)
            ob.modifiers.remove(mod)
    for ob in masks:                                                        # quem divide a malha divide os grupos: fica o que outro ainda usa
        used = {_number(m.vertex_group) for o in bpy.data.objects if o.data == ob.data for m in _masks(o)}
        groups = ob.vertex_groups
        active = groups.active.name if groups.active else ""
        for group in [g for g in groups if g.name.startswith(MASK) and _number(g.name) not in used]:
            groups.remove(group)
        if active in groups:
            groups.active_index = groups[active].index
        if not _masks(ob):
            ob.pop(OF, None)
            ad = ob.animation_data
            if ad is not None and ad.action is None and not ad.drivers and not ad.nla_tracks:
                ob.animation_data_clear()


def clear_torn_smear(target_name: str | None = None) -> int:
    """Tira o smear rasgado, de um alvo ou de todos, e devolve a parte que ele escondia. Diz quantos objetos apagou."""
    if target_name is None:
        shards = _shards()
        hidden = [ob for ob in bpy.data.objects if ob.type == 'MESH' and (_masks(ob) or any(g.name.startswith(MASK) for g in ob.vertex_groups))]
    else:
        shards, hidden, _others = _smear_of(target_name)
    _remove(shards, {ob: [m.name for m in _masks(ob)] for ob in hidden})
    return len(shards)


# ---------------------------------------------------------------------------------------------------- entrada

def _asked_frames(text: str, first: int, last: int) -> list[int]:
    try:
        frames = sorted({int(v) for v in text.replace(";", ",").split(",") if v.strip()})
    except ValueError:
        raise RuntimeError(f"Quadros do smear invalidos: '{text}'. Use numeros separados por virgula, como 12, 19") from None
    outside = [f for f in frames if not first <= f <= last]
    if outside:
        raise RuntimeError(f"Quadros fora da animacao, que vai de {first} a {last}: {', '.join(map(str, outside))}")
    return frames


@contextmanager
def _as_it_was(scene):
    """Devolve o quadro e a câmera: onde marcadores trocam a câmera, mudar de quadro troca a da cena."""
    camera = scene.camera
    try:
        with _restore_frame(scene):
            yield
    finally:
        if scene.camera != camera:
            scene.camera = camera


def _no_bones(target, missing: list[str]) -> str:
    names = bones_with_mesh(target.obj)
    return (f"Nenhum osso do smear tem malha em '{target.name}': {', '.join(missing) or 'a lista de ossos esta vazia'}. Diga as partes no campo Ossos do smear, "
            f"ou com --bones. Os ossos que movem malha: {', '.join(names[:20]) or 'nenhum'}{f' e mais {len(names) - 20}' if len(names) > 20 else ''}")


def _nothing(report: list[dict[str, Any]], asked: list[int], least: float, travels: dict[str, dict[int, float]]) -> str:
    """Por que nada borrou."""
    if any(r["edge_on"] for r in report):
        return "As partes correm, mas nao ha o que rasgar nelas: ficam de perfil para a camera ou pequenas demais na tela"
    best = max(report, key=lambda r: r["peak_sweep"])
    fastest = f"{best['peak_sweep']:g}, de '{best['part']}' no quadro {best['peak_frame']}"
    if asked:
        far, name, frame = max(((speeds[f], name, f) for name, speeds in travels.items() for f in asked if f in speeds), default=(0.0, "", 0))
        there = f"a que mais andou foi '{name}', {far:.3g} no quadro {frame}" if name else "nenhuma aparece neles"
        return f"Nos quadros pedidos nenhuma parte andou {STILL:g}, o minimo para borrar: {there}. O instante mais rapido da animacao: {fastest}"
    if best["peak_sweep"] >= least:
        return (f"O instante mais rapido, {fastest}, fica na ponta da animacao, da cena ou de uma tomada, onde a parte nao some sozinha: "
                "peca o quadro (--frames, ou o campo Quadros do borrao) para borrar ali mesmo assim")
    return f"Nenhuma parte andou {least:g}, a varredura minima: o maior foi {fastest}"


def create_torn_smear(context=None, json_path: str = "") -> dict[str, Any]:
    """Cria o smear rasgado do alvo com o que está nas opções da cena, no lugar do que ele já tivesse.

    `motion_lens_smear_bones` diz as partes: cada osso leva os filhos, e `Cauda=Cauda1+Cauda2` junta ossos numa parte só. Num objeto sem
    ossos, a parte é ele inteiro. `motion_lens_smear_torn_frames` vazio: os instantes em que cada parte anda, em 1/30 s, ao menos
    `motion_lens_smear_min_sweep` do tamanho dela. `motion_lens_smear_style` troca medidas do rasgo, como 'long=0.5, slits=3'.
    """
    context = _context(context)
    scene = context.scene
    context.view_layer.update()                                             # objeto que um script acabou de criar só entra na camada depois disto
    target = resolve_target(context)
    data = target.obj.animation_data
    action = data.action if data else None
    try:
        style = parse_style(scene.motion_lens_smear_style)
    except ValueError as error:
        raise RuntimeError(str(error)) from None
    parts, missing = find_parts(context, target, _asked_parts(scene.motion_lens_smear_bones))
    if not parts:
        raise RuntimeError(_no_bones(target, missing))
    first, last = interval(scene, target.obj, parts)
    asked = _asked_frames(scene.motion_lens_smear_torn_frames, first, last)
    shards, hidden, others = _smear_of(target.name)
    objects = list(dict.fromkeys(piece.ob for part in parts for piece in part.pieces))
    for ob in (o for o in objects if o in others):
        raise RuntimeError(f"'{ob.name}' ja esta no smear de '{others[ob].name}': limpe aquele antes, com clear_torn_smear('{others[ob].name}'), "
                           "ou peca tudo num alvo so")
    old, made, shelves = {ob: [m.name for m in _masks(ob)] for ob in hidden}, [], set(bpy.data.collections)
    with _as_it_was(scene):
        try:
            _park(hidden, True)
            _mark(parts)
            read_meshes(context, parts, first, last)
            stage = Stage(context, parts)
            drawings, report, travels = _draw(stage, style, scene, asked, first, last)
            drawn = [d for d in drawings if d.shards]
            if not drawn:
                raise RuntimeError(_nothing(report, asked, scene.motion_lens_smear_min_sweep, travels))
            hide = {part.name: [d.frames for d in drawings if part.name in d.part.names and d.kind == "borrao"] for part in parts}
            shelf_of, shapes, whose = {ob: _shelf(target.obj, ob) for ob in objects}, {}, []
            for number, (drawing, room) in enumerate(zip(drawn, _rooms(stage, drawn))):
                obs, lines = _make_objects(stage, drawing, room, target, action, shelf_of)
                made += obs
                whose += [drawing] * len(obs)
                shapes[-float(np.median(drawing.cut.depth)), number] = [
                    {"frames": drawing.frames, "part": drawing.part.name, "kind": line["kind"], "points": np.round(line["points"], 5).tolist(),
                     "material": getattr(drawing.part.materials[line["material"]], "name", None)} for line in lines]
            if json_path:
                os.makedirs(os.path.dirname(os.path.abspath(json_path)), exist_ok=True)
                with open(json_path, "w", encoding="utf-8") as handle:
                    json.dump({"schema": SCHEMA, "target": target.name, "action": action.name if action else None, "fps": scene.render.fps / scene.render.fps_base,
                               "hide": {name: [f for frames in windows for f in frames] for name, windows in hide.items()},
                               "polygons": [line for key in sorted(shapes) for line in shapes[key]]},           # de longe para perto da câmera
                              handle, ensure_ascii=False)
            for part in parts:
                _hide(stage, part, hide[part.name])
        except Exception:
            _remove(made, {ob: [m.name for m in _masks(ob) if m.name not in old.get(ob, ())] for ob in objects})
            for coll in [c for c in bpy.data.collections if c not in shelves]:                 # a que ainda não tinha lasca nenhuma
                bpy.data.collections.remove(coll)
            _park(hidden, False)
            raise
        _remove(shards, {**{ob: [] for ob in objects}, **old})
        for coll in [c for c in set(shelf_of.values()) if not c.objects]:   # a parte não deixou lasca com o que é deste jeito
            bpy.data.collections.remove(coll)
        if COLLECTION not in bpy.data.collections:                          # só agora os nomes de antes estão livres
            made[0].users_collection[0].name = COLLECTION
        for ob, drawing in zip(made, whose):
            ob.name = ob.data.name = ob.animation_data.action.name = f"ML_Smear_{drawing.part.name[:40]}_{drawing.frames[0]}"
        for ob in (o for o in objects if _masks(o)):
            ob[OF] = target.name
    context.view_layer.update()
    return {"objects": [ob.name for ob in made],
            "bursts": [{"object": ob.name, "bone": d.part.name, "window": [d.frames[0], d.frames[-1]], "kind": d.kind,
                        "sweep": round(max(travels[name].get(d.frames[0], 0.0) for name in d.part.names), 3)} for ob, d in zip(made, whose)],
            "animated": True, "camera_aligned": scene.camera is not None, "shape": SHAPE, "frames": sorted({f for w in hide.values() for frames in w for f in frames}),
            "ignored_frames": [f for f in asked if not any(f in r["frames"] + r["edge_on"] for r in report)], "camera_cuts": stage.cuts,
            "missing_bones": missing, "parts": report, "target": target.to_dict(), "action": action.name if action else None, "json": json_path or None}
