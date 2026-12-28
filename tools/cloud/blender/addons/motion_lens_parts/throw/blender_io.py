"""Ponte com o Blender: amostra um objeto ou osso como `MotionTrack` e monta a cena de uma gravação do jogo.

O alvo pode declarar, em propriedades personalizadas dele (todas opcionais):
  ml_soltar    quadro em que o jogador soltou; sem ela, vale o marcador "Soltar" da linha do tempo
  ml_slot      nome do objeto que está na pose final exata
  ml_dedo      nome do objeto que faz o dedo
  ml_medidas   [largura, altura]: é uma carta com a origem no centro; sem ela, a forma vem da malha
  ml_corpo     1 = a escala local X e Y da carta é o esticão que o jogo aplica por dentro
  ml_modo      "volume": a peça de `ml_medidas` não é uma carta, e estica nos três eixos
  ml_contorno, ml_rastro, ml_meta    o que a gravação trazia e a cena não mostra
A shape key "Curvatura" diz quanto a carta está envergada.
"""
from __future__ import annotations

from dataclasses import dataclass, replace
import itertools
import json
import math
import re
from typing import Any

import bmesh
import bpy
from mathutils import Matrix
import numpy as np

from ..common import Target, _context, _material, _meshes_of, _require_evaluated, _restore_frame
from ..sampler import iter_action_fcurves
from .camera import Camera
from .mathx import quat_align, quat_from_matrix
from .result import FINE_FPS
from .track import SHORT_SIDE, MotionTrack, at_rest, load_tracks, tracks_to_data


MARKER = "Soltar"
BEND_KEY = "Curvatura"
FAR = 1.0e6               # m: a câmera ortográfica vira uma perspectiva vista daqui; o erro fica abaixo de 0,01 px


@dataclass
class SceneTrack(MotionTrack):
    """Trilha de uma cena: os quadros que se veem e, por baixo, as curvas lidas entre eles.

    As outras taxas saem de `dense`, não dos quadros: assim a nota não depende da taxa da cena.
    """

    dense: MotionTrack | None = None

    def resampled(self, fps: float, glide: bool = False) -> MotionTrack:
        return self.dense.resampled(fps, glide)


# ---------------------------------------------------------------------- quando amostrar

@dataclass(frozen=True)
class _Timed:
    """Uma F-Curve e onde ela vale na cena. `shift`: quadro da cena menos quadro da curva; None se a faixa NLA muda o ritmo.
    `loose`: nada a segura no fim, como faz a faixa NLA ou o intervalo marcado na Action: ela pode seguir depois da última chave."""

    curve: Any
    span: tuple[float, float]
    shift: float | None = 0.0
    loose: bool = False

    @property
    def varies(self) -> bool:
        keys = [k.co[1] for k in self.curve.keyframe_points]
        return len(self.curve.modifiers) > 0 or (len(keys) > 0 and np.ptp(keys) > 1e-7)


def _clips(strips):
    """As faixas NLA ligadas, com as de dentro das agrupadas."""
    for strip in strips:
        if not strip.mute:
            yield strip
            yield from _clips(strip.strips)


def _curves_of(owner, wanted) -> list[_Timed]:
    """F-Curves ligadas de um ID cujo caminho passa em `wanted`: as da Action ativa e as das faixas NLA."""
    ad = getattr(owner, "animation_data", None)
    if ad is None:
        return []
    out = []

    def on(curve) -> bool:
        return not (curve.mute or curve.is_empty or curve.group and curve.group.mute) and wanted(curve.data_path)

    tracks = [t for t in ad.nla_tracks if not t.mute] if ad.use_nla else []
    solo = [t for t in tracks if t.is_solo]
    if ad.action and not ad.use_tweak_mode and not solo:    # em ajuste (Tab na NLA), a Action toca no tempo da faixa dela; com solo, só a faixa toca
        marked = ad.action.use_frame_range
        for fc in iter_action_fcurves(ad.action, ad.action_slot):
            if on(fc):
                out.append(_Timed(fc, tuple(ad.action.frame_range if marked else fc.range()), loose=not marked))
    for strip in _clips([s for t in (solo or tracks) for s in t.strips]):
        if strip.action is not None:
            plain = strip.scale == 1.0 and strip.repeat == 1.0 and not strip.use_reverse and not strip.use_animated_time
            shift = strip.frame_start - strip.action_frame_start if plain else None
            for fc in iter_action_fcurves(strip.action, strip.action_slot):
                if on(fc):
                    out.append(_Timed(fc, (strip.frame_start, strip.frame_end), shift))
    return out


def _reads_clock(driver) -> bool:
    """Se o driver lê o quadro da cena: mexe no alvo sem chave nenhuma, enquanto a cena durar."""
    return driver.is_valid and (driver.type == 'SCRIPTED' and re.search(r"\bframe\b", driver.expression) is not None or any(
        target.data_path.startswith("frame_") for var in driver.variables for target in var.targets))


def _drivers_behind(owner, heads: tuple[str, ...]) -> list[Any]:
    """Os drivers ligados nestes canais e, em cadeia, os que movem as propriedades que eles leem."""
    out, seen, queue = [], set(), [(owner, lambda path: path.startswith(heads))]
    while queue:
        block, wanted = queue.pop()
        ad = getattr(block, "animation_data", None)
        for link in ad.drivers if ad else ():
            key = (block, link.data_path, link.array_index)
            if link.mute or key in seen or not wanted(link.data_path):
                continue
            seen.add(key)
            out.append(link)
            queue += [(t.id, lambda path, read=t.data_path: read.startswith(path)) for var in link.driver.variables for t in var.targets if t.id and t.data_path]
    return out


def _motion_curves(obj, bone: str | None, clocks: list[Any] | None = None) -> list[_Timed]:
    """F-Curves que mexem com o alvo: as dele, as de quem o carrega (pais, Armature, ossos acima) e as de quem o puxa
    (alvos de restrição e de driver). Quem só puxa conta quando se mexe: um alvo parado não estica o intervalo.
    Em `clocks` entram os drivers que mexem nele pelo quadro da cena."""
    out: list[_Timed] = []
    seen: set[tuple[Any, str | None]] = set()
    queue = [(obj, bone, False)]
    while queue:
        ob, bone, pulls = queue.pop()
        if ob is None or (ob, bone) in seen:
            continue
        seen.add((ob, bone))
        heads, holders = ("location", "rotation_", "scale", "delta_", "constraints["), [ob]
        if bone and ob.type == 'ARMATURE' and bone in ob.pose.bones:
            chain = {bone, *(b.name for b in ob.pose.bones[bone].parent_recursive)}
            heads += tuple(f'pose.bones["{name}"].' for name in chain)
            # O IK de um osso de baixo também gira os de cima
            holders += [p for p in ob.pose.bones if p.name in chain or (
                chain & {b.name for b in p.parent_recursive} and any(c.type in ('IK', 'SPLINE_IK') for c in p.constraints)
            )]
        found = _curves_of(ob, lambda path: path.startswith(heads))
        for rule in (c for holder in holders for c in holder.constraints if not c.mute):
            goals = list(rule.targets) if rule.type == 'ARMATURE' else [rule]
            queue += [(getattr(g, "target", None), getattr(g, "subtarget", "") or None, True) for g in goals]
            queue.append((getattr(rule, "pole_target", None), getattr(rule, "pole_subtarget", "") or None, True))
            if rule.type == 'FOLLOW_PATH' and rule.target:
                found += _curves_of(rule.target.data, lambda path: path == "eval_time")
        for link in _drivers_behind(ob, heads):
            if clocks is not None and _reads_clock(link.driver):
                clocks.append(link)
            for source in (t for var in link.driver.variables for t in var.targets):
                if source.data_path:
                    found += [c for c in _curves_of(source.id, lambda path: source.data_path.startswith(path)) if c.varies]
                elif isinstance(source.id, bpy.types.Object):
                    queue.append((source.id, source.bone_target or None, True))
        out += [c for c in found if c.varies] if pulls else found
        queue.append((ob.parent, ob.parent_bone if ob.parent_type == 'BONE' else None, pulls))
    return out


def _span(scene, obj, curves, clocks) -> tuple[int, int]:
    """Quadros da animação do alvo, ou o intervalo marcado na Action dele. Sem a marca, vai até onde a cena vai se não há chaves, ou se algo
    segue mexendo depois delas: um ciclo, uma curva que sai em linha reta, um driver que lê o quadro."""
    from ..torn_stage import _endless               # ela importa este módulo

    ad = obj.animation_data
    marked = ad is not None and ad.action is not None and ad.action.use_frame_range
    xs = [x for c in curves for x in c.span]
    if not xs or not marked and (clocks or any(c.loose and _endless(c) for c in curves)):
        xs += [scene.frame_start, scene.frame_end]
    first, last = round(min(xs)), round(max(xs))
    return first, max(last, first + 1)


def _between(curves, first: int, last: int) -> np.ndarray:
    """Em que intervalos entre quadros há movimento a ler: um valor por intervalo.

    Quadro a quadro com chave em todas as curvas é gravação ou bake: entre eles não há nada autoral. E onde um
    quaternion troca de sinal de um quadro para o outro, a F-Curve passa por zero e a rotação do meio é lixo.
    """
    frames = np.arange(first, last + 1)
    keyed = []
    for c in curves:
        keys = np.array([k.co[:] for k in c.curve.keyframe_points]).reshape(-1, 2)
        if c.curve.modifiers or len(keys) == 0 or c.shift is None:
            keyed.append(np.zeros(len(frames), dtype=bool))
        elif np.ptp(keys[:, 1]) > 1e-7:
            keyed.append(np.isin(frames, np.round(keys[:, 0] + c.shift, 3)))
    out = np.ones(len(frames) - 1, dtype=bool)
    if keyed:
        out = ~np.all([k[:-1] & k[1:] for k in keyed], axis=0)
    quats: dict[Any, dict[int, Any]] = {}
    for c in curves:
        if c.curve.data_path.endswith("rotation_quaternion") and c.shift is not None:
            quats.setdefault((c.curve.id_data, c.curve.data_path, c.shift), {})[c.curve.array_index] = c.curve
    for (_action, _path, shift), parts in quats.items():
        if len(parts) == 4:
            q = np.array([[parts[k].evaluate(float(f) - shift) for k in range(4)] for f in frames])
            out &= np.einsum("ij,ij->i", q[1:], q[:-1]) >= 0.0
    return out


def _release(scene, declared, first: int, last: int, notes: list[str]) -> int | None:
    """Último quadro na mão, ou None quando a cena não diz."""
    frame = declared("ml_soltar")
    if frame is None:
        marks = sorted(m.frame for m in scene.timeline_markers if re.search(r"solt|release", m.name, re.IGNORECASE))
        inside = [f for f in marks if first <= f < last]
        if len(inside) > 1:
            notes.append(f"Ha {len(inside)} marcadores '{MARKER}' no intervalo; usei o primeiro, f{inside[0]}")
        return inside[0] if inside else None
    if not first <= int(frame) < last:
        notes.append(f"ml_soltar = {int(frame)} esta fora da animacao (f{first}..f{last}) e foi ignorado")
        return None
    return int(frame)


def _double(matrix) -> np.ndarray:
    """Matriz do Blender em precisão dupla: a conversão direta vem em simples, e as contas seguintes herdariam isso."""
    return np.array(matrix, dtype=np.float64)


# ---------------------------------------------------------------------- corpo do alvo

@dataclass(frozen=True)
class _Body:
    """Forma do alvo no espaço local dele: centro, eixos (largura, altura, normal) e contorno."""

    center: np.ndarray
    axes: np.ndarray
    size_m: tuple[float, float]
    outline: np.ndarray | None
    mode: str


def _vertices(obj, depsgraph) -> np.ndarray:
    """Vértices avaliados no espaço do objeto; o que não é malha dá os cantos da caixa. Vazio: não tem forma."""
    ev = obj.evaluated_get(depsgraph)
    if obj.type != 'MESH':
        box = np.array([tuple(c) for c in ev.bound_box])
        return box if np.ptp(box, axis=0).max() > 1e-9 else np.empty((0, 3))
    mesh = ev.to_mesh()
    co = np.empty(3 * len(mesh.vertices), dtype=np.float32)
    mesh.vertices.foreach_get("co", co)
    ev.to_mesh_clear()
    return co.reshape(-1, 3).astype(np.float64)


def _points(obj, bone: str | None, world: np.ndarray, depsgraph) -> np.ndarray:
    """O que se move junto com o alvo, no espaço dele: a própria malha, as filhas ou o que o osso carrega."""
    if bone:
        carried = [o for o in obj.children if o.parent_type == 'BONE' and o.parent_bone == bone]
    else:
        carried = [obj]
    carried += [kid for o in list(carried) for kid in o.children_recursive]
    # O que o Blender não calcula (desligado na cena) ficou parado onde estava
    carried = [o for o in carried if o == obj or o.evaluated_get(depsgraph).is_evaluated]
    inverse = np.linalg.pinv(world)
    out = []
    for o in carried:
        to_local = inverse @ _double(o.evaluated_get(depsgraph).matrix_world)
        out.append(_vertices(o, depsgraph) @ to_local[:3, :3].T + to_local[:3, 3])
    for o in _meshes_of(obj, bpy.context) if bone else ():
        group = o.vertex_groups.get(bone)
        if group is not None:
            # Em repouso a malha já está no espaço da Armature: vale a parte que segue este osso
            to_rig = _double(obj.matrix_world.inverted() @ o.matrix_world)
            held = [v.co[:] for v in o.data.vertices if any(g.group == group.index and g.weight >= 0.5 for g in v.groups)]
            out.append(np.array(held).reshape(-1, 3) @ to_rig[:3, :3].T + to_rig[:3, 3])
    return np.concatenate(out) if out else np.empty((0, 3))


def _extremes(points: np.ndarray) -> np.ndarray:
    """No máximo 128 pontos do contorno: os que ficam mais longe em cada direção de uma esfera de Fibonacci."""
    k = np.arange(128) + 0.5
    z, turn = 1.0 - 2.0 * k / 128.0, k * math.pi * (3.0 - math.sqrt(5.0))
    ring = np.sqrt(1.0 - z * z)
    dirs = np.stack((ring * np.cos(turn), ring * np.sin(turn), z))
    return points[np.unique(np.argmax(points @ dirs, axis=0))]


def _body(obj, bone: str | None, declared, world: np.ndarray, depsgraph, notes: list[str]) -> _Body:
    size = declared("ml_medidas")
    if size is not None:
        flat = declared("ml_contorno")
        outline = None if flat is None else np.array(flat, dtype=np.float64).reshape(-1, 3)
        return _Body(np.zeros(3), np.eye(3), (float(size[0]), float(size[1])), outline, declared("ml_modo") or "plano")
    points = _points(obj, bone, world, depsgraph)
    if len(points) == 0 or np.ptp(points, axis=0).max() <= 1e-9:
        half = obj.empty_display_size if obj.type == 'EMPTY' else 0.5 * obj.data.bones[bone].length if bone else 0.5
        notes.append(f"'{bone or obj.name}' nao tem malha: medi como um cubo de {2.0 * half:.2f} m, o tamanho do desenho dele")
        points = half * np.array(list(itertools.product((-1.0, 1.0), repeat=3)))
        if bone:
            points += np.array(obj.data.bones[bone].head_local)
    lo, hi = points.min(axis=0), points.max(axis=0)
    dims = hi - lo
    thin, across, along = np.sort(dims)
    axes, mode = np.eye(3), "volume"
    if thin < 0.1 * across:
        # Objeto chato: a normal passa a ser o eixo Z, como em uma carta, qualquer que seja o plano em que foi modelado
        mode = "plano"
        axes = (np.array([[0.0, 0.0, 1.0], [1.0, 0.0, 0.0], [0.0, 1.0, 0.0]]),
                np.array([[1.0, 0.0, 0.0], [0.0, 0.0, -1.0], [0.0, 1.0, 0.0]]),
                np.eye(3))[int(np.argmin(dims))]
    center = 0.5 * (lo + hi)
    return _Body(center, axes, (float(max(across, 0.01 * along)), float(along)), (_extremes(points) - center) @ axes, mode)


# ---------------------------------------------------------------------- câmera

def _cameras(scene, first: int, last: int) -> list[Any]:
    """As câmeras por onde a cena é vista neste trecho. Um marcador ligado a uma câmera troca a da cena, qualquer que seja o quadro atual."""
    marks = sorted((m for m in scene.timeline_markers if m.camera and not m.camera.hide_render), key=lambda m: m.frame)
    if not marks:
        return [scene.camera]
    opening = [m for m in marks if m.frame <= first][-1:] or marks[:1]
    return list(dict.fromkeys(m.camera for m in opening + [m for m in marks if first < m.frame <= last]))


def _lens(scene, cam, depsgraph) -> tuple[float, float]:
    """Tangente da meia largura e quanto recuar a câmera (só na ortográfica)."""
    r = scene.render
    p = cam.calc_matrix_camera(depsgraph, x=r.resolution_x, y=r.resolution_y, scale_x=r.pixel_aspect_x, scale_y=r.pixel_aspect_y)
    return (1.0 / p[0][0] / FAR, FAR) if cam.data.type == 'ORTHO' else (1.0 / p[0][0], 0.0)


def _camera(scene, cam, mats: np.ndarray, lenses: list[tuple[float, float]], notes: list[str]) -> Camera:
    # O Blender calcula a matriz em precisão simples: sem endireitar os eixos, o recuo da ortográfica viraria um desvio
    u, _s, vt = np.linalg.svd(mats[:, :3, :3] / np.linalg.norm(mats[:, :3, :3], axis=1, keepdims=True))
    basis = u @ vt
    origin = mats[:, :3, 3] + basis[:, :, 2] * lenses[0][1]
    if np.ptp(mats, axis=0).max() < 1e-7:
        origin, basis = origin[0], basis[0]
    if np.ptp([half for half, _back in lenses]) > 1e-7:
        notes.append("A lente da camera muda durante a animacao: medi a tela com a lente do primeiro quadro")
    if cam.data.shift_x or cam.data.shift_y:
        notes.append("Camera com deslocamento de lente (shift): a tela inteira fica deslocada, mas passos e direcoes nao mudam")
    r = scene.render
    wide, tall = r.resolution_x * r.pixel_aspect_x, r.resolution_y * r.pixel_aspect_y
    k = SHORT_SIDE / min(wide, tall)
    if abs(k - 1.0) > 1e-6:
        notes.append(f"Pixels medidos em uma tela de {round(wide * k)} x {round(tall * k)}, a escala dos limites")
    return Camera(origin, basis, lenses[0][0], (round(wide * k), round(tall * k)))


# ---------------------------------------------------------------------- cena -> trilha

def _named(scene, declared, key: str):
    name = declared(key)
    if name is None:
        return None
    if name not in scene.objects:
        raise RuntimeError(f"{key} aponta para '{name}', que nao existe na cena '{scene.name}'")
    return scene.objects[name]


def track_from_object(
    context, obj, bone: str | None = None, target: Target | None = None, given: dict[str, Any] | None = None,
) -> MotionTrack:
    """Amostra o alvo pela câmera ativa da cena e devolve a trilha, sem mudar nada na cena.

    Lê os quadros de verdade e, entre eles, as F-Curves a pelo menos 240 por segundo, para a nota não depender da
    taxa da cena. Avisos sobre o que foi suposto ficam em `meta["notas"]`. `given` vale no lugar das propriedades `ml_*`
    do objeto: é por onde um contrato declara o tamanho da peça e o quadro de soltar.
    """
    context = _context(context)
    scene = context.scene
    fps = scene.render.fps / scene.render.fps_base
    notes: list[str] = []
    holder = obj.pose.bones[bone] if bone else obj

    def declared(key: str):
        if given and key in given:
            return given[key]
        value = holder.get(key)
        return obj.get(key) if value is None else value

    keys = obj.data.shape_keys if obj.type == 'MESH' else None
    has_bend = keys is not None and BEND_KEY in keys.key_blocks
    clocks: list[Any] = []
    curves = _motion_curves(obj, bone, clocks)
    if has_bend:
        curves += _curves_of(keys, lambda path: path == f'key_blocks["{BEND_KEY}"].value')
    first, last = _span(scene, obj, curves, clocks)
    release = _release(scene, declared, first, last, notes)
    finger, slot = _named(scene, declared, "ml_dedo"), _named(scene, declared, "ml_slot")
    cams, blind = _cameras(scene, first, last), ""
    cam = cams[0] if cams[0] is not obj else None
    if len(cams) > 1:
        blind = f"A cena troca de camera durante a animacao ({', '.join(c.name for c in cams)}): nada foi medido na tela"
    elif cam is None:
        blind = "Sem camera ativa: nada pode ser medido na tela"
    elif cam.data.type == 'PANO':
        blind = "Camera panoramica nao e suportada: nada foi medido na tela"
    if blind:
        cam = None
        notes.append(blind)
    _require_evaluated(context, obj, finger, slot, cam)
    inner = bool(declared("ml_corpo")) and declared("ml_medidas") is not None

    parts = math.ceil(FINE_FPS / fps - 1e-9)
    inside = np.append(_between(curves, first, last), False)
    when = [(f, j / parts) for f in range(first, last + 1) for j in range(parts if inside[f - first] else 1)]
    rest = np.linalg.inv(_double(obj.data.bones[bone].matrix_local)) if bone else np.eye(4)
    world, eyes, lenses, hand, corpo, bend = [], [], [], [], [], []
    with _restore_frame(scene):
        for frame, part in when:
            scene.frame_set(frame, subframe=part)
            depsgraph = context.evaluated_depsgraph_get()
            ev = obj.evaluated_get(depsgraph)
            world.append(_double(ev.matrix_world) @ (_double(ev.pose.bones[bone].matrix) @ rest if bone else rest))
            if cam is not None:
                eyes.append(_double(cam.evaluated_get(depsgraph).matrix_world))
                lenses.append(_lens(scene, cam, depsgraph))
            if finger is not None:
                hand.append(finger.evaluated_get(depsgraph).matrix_world.translation[:])
            if inner:
                corpo.append(ev.scale[:2])
            if has_bend:
                bend.append(ev.data.shape_keys.key_blocks[BEND_KEY].value)
        goal = None if slot is None else _double(slot.evaluated_get(depsgraph).matrix_world)
        # A forma sai do quadro em que o alvo é maior: ele pode nascer com tamanho zero
        m = np.array(world)
        volume = np.abs(np.linalg.det(m[:, :3, :3]))
        biggest = int(np.argmax(volume))
        scene.frame_set(when[biggest][0], subframe=when[biggest][1])
        body = _body(obj, bone, declared, m[biggest], context.evaluated_depsgraph_get(), notes)

    shown = np.nonzero(volume > 1e-12)[0]
    if 0 < len(shown) < len(m):
        # Tamanho zero não tem rotação: vale a do quadro visível mais próximo
        for i in np.nonzero(volume <= 1e-12)[0]:
            m[i, :3, :3] = 1e-6 * m[shown[np.argmin(np.abs(shown - i))], :3, :3]
    base = m[:, :3, :3] @ body.axes
    if inner:
        base[:, :, :2] /= np.array(corpo)[:, None, :]
    camera = None if cam is None else _camera(scene, cam, np.array(eyes), lenses, notes)
    frames = np.array([frame + part for frame, part in when])
    trails = declared("ml_rastro")
    full = MotionTrack(
        name=(target.label if target else f"{obj.name}/{bone}" if bone else obj.name),
        t=frames / fps,
        pos=m[:, :3, :3] @ body.center + m[:, :3, 3],
        base=base,
        cut=0 if release is None else int(np.sum(frames <= release)),
        corpo=np.array(corpo) if inner else None,
        bend=np.array(bend) if has_bend else None,
        finger=camera.project(np.array(hand))[0] if hand and camera is not None else None,
        camera=camera,
        size_m=body.size_m,
        outline=body.outline,
        end_pos=None if goal is None else goal[:3, :3] @ body.center + goal[:3, 3],
        end_base=None if goal is None else goal[:3, :3] @ body.axes,
        stretch_mode=body.mode,
        meta={
            **json.loads(declared("ml_meta") or "{}"),
            "origem": "blender",
            "cena": scene.name,
            "quadro_inicial": first,
            "notas": notes,
            **({"sem_camera": blind} if blind else {}),
            "alvo": target.to_dict() if target else {"name": obj.name, "type": obj.type, "bone": bone, "chosen_by": "objeto pedido"},
        },
    )
    full = at_rest(full)
    whole = np.array([part == 0.0 for _frame, part in when])
    if trails is not None:
        lines = json.loads(trails)
        if len(lines) == int(np.sum(whole)):
            full.trails = [lines[int(f)] for f in np.cumsum(whole) - 1]
        else:
            notes.append("O rastro gravado nao tem o mesmo numero de quadros da animacao e foi ignorado")
    if np.all(whole):
        return full
    return _visible(full, whole)


def _visible(full: MotionTrack, whole: np.ndarray) -> SceneTrack:
    """A trilha só com os quadros inteiros da cena, guardando a completa por baixo."""

    def pick(values):
        return None if values is None else values[whole]

    camera = full.camera
    if camera is not None and camera.moving:
        camera = replace(camera, origin=camera.origin[whole], basis=camera.basis[whole])
    kept = {
        "t": full.t[whole], "pos": full.pos[whole], "base": full.base[whole], "cut": int(np.sum(whole[: full.cut])),
        "corpo": pick(full.corpo), "bend": pick(full.bend), "finger": pick(full.finger), "px": pick(full.px), "camera": camera,
        "trails": None if full.trails is None else [line for line, keep in zip(full.trails, whole) if keep],
    }
    same = {k: getattr(full, k) for k in ("name", "size_m", "outline", "end_pos", "end_base", "stretch_mode", "meta")}
    return SceneTrack(**kept, **same, dense=full)


def save_gesture(context, target: Target, path: str) -> dict[str, Any]:
    """Mede o alvo na cena e grava os quadros dela no formato das gravações do jogo. Devolve o que foi gravado."""
    track = track_from_object(context, target.obj, target.bone, target)
    if track.camera is None:
        raise RuntimeError(f"A cena '{context.scene.name}' precisa de uma camera ativa, uma so: e por ela que o movimento e medido na tela. "
                           + track.meta["sem_camera"])
    if track.outline is not None:
        track.meta["objeto_nome"] = target.label
    data = tracks_to_data({track.name: track})
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, ensure_ascii=False)
    release = track.meta["quadro_inicial"] + track.cut - 1 if track.has_gesture else None
    return {"json": path, "track": track.name, "frames": len(track), "fps": track.fps, "release_frame": release, "notes": track.meta["notas"]}


# ---------------------------------------------------------------------- gravação -> cena

def split_levels(base) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Cada matriz como rotação x escala x rotação, com os eixos da escala acompanhando os do quadro vizinho.

    Um objeto do Blender só guarda escala nos próprios eixos. A carta esticada no sentido do voo tem cisalhamento e
    precisa de dois objetos, pai e filho. Sem esticão qualquer eixo serve: ficam os do vizinho, senão piscariam.
    Devolve a rotação de fora (N, 3, 3), a escala (N, 3) e a rotação de dentro (N, 3, 3).
    """
    a = np.asarray(base, dtype=np.float64)
    outer, scale, inner = np.empty_like(a), np.empty(a.shape[:2]), np.empty_like(a)

    def solve(i: int, near: np.ndarray, size: np.ndarray | None) -> None:
        m = a[i] @ a[i].T
        # O empurrãozinho só decide onde os eixos são livres; nos outros quadros muda a sétima casa
        m = m / max(float(np.trace(m)), 1e-30) + 3e-7 * near @ np.diag([1.0, 0.0, -1.0]) @ near.T
        vectors = np.linalg.eigh(m)[1]
        best = None
        for order in itertools.permutations(range(3)):
            axes = vectors[:, order]
            length = np.maximum(np.linalg.norm(axes.T @ a[i], axis=1), 1e-12)
            dots = np.sum(axes * near, axis=0)
            cost = -float(np.sum(dots * dots))
            if size is not None:
                cost += 4.0 * float(np.sum(np.abs(np.log(length / size))))
            if best is None or cost < best[0]:
                best = (cost, axes * np.where(dots < 0.0, -1.0, 1.0), length, dots)
        _cost, axes, length, dots = best
        if np.linalg.det(axes) < 0.0:
            axes[:, int(np.argmin(np.abs(dots)))] *= -1.0
        u, _s, vt = np.linalg.svd(axes.T @ a[i] / length[:, None])
        turn, signed = u @ vt, length.copy()
        if np.linalg.det(turn) < 0.0:
            turn[2], signed[2] = -turn[2], -signed[2]      # matriz espelhada: a escala negativa guarda o espelho
        outer[i], scale[i], inner[i] = axes, signed, turn

    spread = np.linalg.svd(a, compute_uv=False)
    start = int(np.argmax(spread[:, 0] / np.maximum(spread[:, 2], 1e-12)))
    solve(start, np.eye(3), None)
    for i in range(start + 1, len(a)):
        solve(i, outer[i - 1], np.abs(scale[i - 1]))
    for i in range(start - 1, -1, -1):
        solve(i, outer[i + 1], np.abs(scale[i + 1]))
    return outer, scale, inner


def _key(owner, path: str, frames, values) -> None:
    """Uma chave por quadro, em linha reta entre elas: é gravação, não curva autoral."""
    ad = owner.animation_data or owner.animation_data_create()
    if ad.action is None:
        ad.action = bpy.data.actions.new(owner.name)
    values = np.asarray(values, dtype=np.float32).reshape(len(frames), -1)
    for k in range(values.shape[1]):
        curve = ad.action.fcurve_ensure_for_datablock(owner, path, index=k)
        curve.keyframe_points.add(len(frames))
        curve.keyframe_points.foreach_set("co", np.stack((frames, values[:, k]), axis=1).astype(np.float32).ravel())
        for point in curve.keyframe_points:
            point.interpolation = 'LINEAR'
        curve.update()


def _put(scene, name: str, data=None, parent=None, locked: bool = True):
    """Objeto novo na cena. `locked`: não se seleciona clicando, para o alvo da análise ser sempre a carta."""
    ob = bpy.data.objects.new(name, data)
    scene.collection.objects.link(ob)
    ob.rotation_mode = 'QUATERNION'
    ob.parent = parent
    ob.hide_select = locked
    return ob


def _matrix(basis, origin) -> Matrix:
    m = np.eye(4)
    m[:3, :3], m[:3, 3] = basis, origin
    return Matrix(m.tolist())


def _card_mesh(name: str, track: MotionTrack):
    """Carta fina com frente, verso e um canto marcado, para o giro ser legível; ou o casco do contorno gravado."""
    mesh = bpy.data.meshes.new(name)
    if track.outline is not None:
        bm = bmesh.new()
        for p in track.outline:
            bm.verts.new(p)
        bmesh.ops.convex_hull(bm, input=list(bm.verts))
        bm.to_mesh(mesh)
        bm.free()
        return mesh
    w, h = 0.5 * track.size_m[0], 0.5 * track.size_m[1]
    verts: list[tuple[float, float, float]] = []
    faces: list[tuple[int, int, int, int]] = []
    slots: list[int] = []

    def strip(x0: float, x1: float, y0: float, y1: float, z: float, rows: int, material: int, front: bool) -> None:
        for j in range(rows + 1):
            y = y0 + (y1 - y0) * j / rows
            verts.extend(((x0, y, z), (x1, y, z)))
        for k in range(len(verts) - 2 * (rows + 1), len(verts) - 2, 2):
            faces.append((k, k + 1, k + 3, k + 2) if front else (k + 2, k + 3, k + 1, k))
            slots.append(material)

    strip(-w, w, -h, h, 0.002, 12, 0, True)
    strip(-w, w, -h, h, -0.002, 12, 1, False)
    strip(-0.92 * w, -0.52 * w, 0.64 * h, 0.94 * h, 0.006, 2, 2, True)
    mesh.from_pydata(verts, [], faces)
    mesh.polygons.foreach_set("material_index", slots)
    for label, rgb in (("frente", (0.86, 0.86, 0.80)), ("verso", (0.16, 0.24, 0.46)), ("canto", (0.85, 0.30, 0.12))):
        mesh.materials.append(_material(f"ML_carta_{label}", rgb))
    return mesh


def _add_card(scene, track: MotionTrack, frames: np.ndarray):
    outer, scale, inner = split_levels(track.base)
    axis = _put(scene, f"{track.name}_eixo")
    axis.empty_display_size = 0.2
    _key(axis, "location", frames, track.pos)
    _key(axis, "rotation_quaternion", frames, quat_align(quat_from_matrix(outer)))
    _key(axis, "scale", frames, scale)
    card = _put(scene, track.name, _card_mesh(track.name, track), axis, locked=False)
    _key(card, "rotation_quaternion", frames, quat_align(quat_from_matrix(inner)))
    card["ml_medidas"] = [float(v) for v in track.size_m]
    if track.corpo is not None:
        card["ml_corpo"] = 1
        _key(card, "scale", frames, np.column_stack((track.corpo, np.ones(len(track)))))
    if track.stretch_mode != "plano":
        card["ml_modo"] = track.stretch_mode
    if track.outline is not None:
        card["ml_contorno"] = np.asarray(track.outline, dtype=np.float64).ravel().tolist()
    if track.bend is not None:
        card.shape_key_add(name="Basis")
        bent = card.shape_key_add(name=BEND_KEY)
        reach = float(max(1.0, np.ceil(np.max(np.abs(track.bend)))))
        bent.slider_min, bent.slider_max = -reach, reach
        for point in bent.data:
            point.co.z += (2.0 * point.co.y / track.size_m[1]) ** 2 - 0.33
        _key(card.data.shape_keys, f'key_blocks["{BEND_KEY}"].value', frames, track.bend)
    if track.trails is not None:
        card["ml_rastro"] = json.dumps(track.trails)
    card["ml_meta"] = json.dumps({k: v for k, v in track.meta.items() if k != "notas"}, ensure_ascii=False)
    return card


def _add_camera(scene, track: MotionTrack, frames: np.ndarray) -> None:
    eye = track.camera
    data = bpy.data.cameras.new(f"{track.name}_camera")
    data.sensor_fit = 'HORIZONTAL'
    data.lens = 0.5 * data.sensor_width / eye.half
    data.clip_end = 1000.0
    cam = _put(scene, data.name, data, locked=False)
    if eye.moving:
        _key(cam, "location", frames, eye.origin)
        _key(cam, "rotation_quaternion", frames, quat_align(quat_from_matrix(eye.basis)))
    else:
        cam.matrix_world = _matrix(eye.basis, eye.origin)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = eye.screen
    lamp = _put(scene, f"{track.name}_luz", bpy.data.lights.new(f"{track.name}_luz", 'SUN'))
    lamp.data.energy = 3.0
    lamp.matrix_world = _matrix(eye.at_sample(0).basis, eye.at_sample(0).origin)


def _add_finger(scene, track: MotionTrack, frames: np.ndarray, card) -> None:
    """O dedo anda logo na frente da carta, para ela não o esconder; depois de soltar ele fica onde levantou."""
    depth = np.array(track.depth)
    if track.has_gesture:
        depth[track.cut:] = depth[track.cut - 1]
    path = track.camera.unproject(track.finger, 0.9 * depth)
    tip = _put(scene, f"{track.name}_dedo", locked=False)
    tip.empty_display_type, tip.empty_display_size = 'SPHERE', 0.06
    _key(tip, "location", frames, path)
    card["ml_dedo"] = tip.name
    line = bpy.data.curves.new(f"{track.name}_dedo_caminho", 'CURVE')
    line.dimensions, line.bevel_depth = '3D', 0.008
    held = path[: max(track.cut, 2)]
    spline = line.splines.new('POLY')
    spline.points.add(len(held) - 1)
    spline.points.foreach_set("co", np.column_stack((held, np.ones(len(held)))).ravel())
    line.materials.append(_material("ML_dedo", (0.95, 0.62, 0.10)))
    _put(scene, line.name, line)


def _add_slots(scene, track: MotionTrack, goals: dict[Any, tuple[np.ndarray, np.ndarray]], card) -> None:
    """Uma moldura fina por slot da gravação; o deste lançamento fica anotado na carta quando a pose final foi declarada."""
    w, h, edge = 0.5 * track.size_m[0], 0.5 * track.size_m[1], 0.02
    corners = np.array([(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)])
    rings = np.concatenate((corners * (w, h), corners * (w - edge, h - edge)))
    sides = [(k, (k + 1) % 4, 4 + (k + 1) % 4, 4 + k) for k in range(4)]
    mine = track.meta.get("slot")
    for key, (pos, base) in {**goals, mine: (track.goal_pos, track.goal_base)}.items():
        mesh = bpy.data.meshes.new(f"{track.name}_slot" if key is None else f"{track.name}_slot_{key}")
        mesh.from_pydata(np.column_stack((rings, np.zeros(8))).tolist(), [], sides)
        mesh.materials.append(_material("ML_slot", (0.45, 0.75, 0.55)))
        slot = _put(scene, mesh.name, mesh)
        slot.matrix_world = _matrix(base, pos)
        if key == mine and track.end_pos is not None:
            card["ml_slot"] = slot.name


def scene_from_track(track: MotionTrack, goals: dict[Any, tuple[np.ndarray, np.ndarray]] | None = None) -> dict[str, Any]:
    """Cena nova com a carta, o caminho do dedo, a câmera do jogo, os slots e o marcador do instante de soltar."""
    notes = []
    if np.ptp(np.diff(track.t)) * track.fps > 0.01:
        rate = float(round(track.fps))
        notes.append(f"{track.name}: a gravacao tem quadros de duracao desigual; na cena ela foi reamostrada a {rate:.0f} por segundo")
        track = track.resampled(rate)
    fps = track.fps
    scene = bpy.data.scenes.new(track.name)
    scene.render.fps = max(1, round(fps))
    scene.render.fps_base = scene.render.fps / fps
    first = max(0, round(float(track.t[0]) * fps))      # a cena do Blender não toca quadro negativo
    frames = first + np.arange(len(track))
    scene.frame_start, scene.frame_end = first, int(frames[-1])
    card = _add_card(scene, track, frames)
    if track.camera is not None:
        _add_camera(scene, track, frames)
        if track.finger is not None:
            _add_finger(scene, track, frames, card)
    else:
        notes.append(f"{track.name}: a gravacao nao diz qual e a camera; a cena ficou sem ela e sem o dedo")
    _add_slots(scene, track, goals or {}, card)
    release = None
    if track.has_gesture:
        release = int(frames[track.cut - 1])
        scene.timeline_markers.new(MARKER, frame=release)
    if hasattr(scene, "motion_lens_profile_preset"):
        scene.motion_lens_profile_preset = "PROP_THROW"
    layer = scene.view_layers[0]
    layer.objects.active = card
    card.select_set(True, view_layer=layer)
    scene.frame_set(first)
    return {
        "track": track.name, "scene": scene.name, "object": card.name, "fps": fps,
        "frames": [first, int(frames[-1])], "release_frame": release, "notes": notes,
    }


def import_gesture(path: str, context=None, only: str = "") -> list[dict[str, Any]]:
    """Lê uma gravação (formato antigo ou v2) e cria uma cena por lançamento; `only` filtra pelo nome da trilha.

    A primeira cena criada fica aberta, com a carta ativa: é só analisar.
    """
    tracks = load_tracks(path)
    goals = {tr.meta["slot"]: (tr.goal_pos, tr.goal_base) for tr in reversed(tracks.values()) if "slot" in tr.meta}
    chosen = [tr for name, tr in tracks.items() if only in name]
    if not chosen:
        raise ValueError(f"Nenhuma trilha com '{only}' no nome. Existem: {', '.join(list(tracks)[:12])}")
    out = [scene_from_track(tr, goals) for tr in chosen]
    window = _context(context).window
    if window is not None:
        window.scene = bpy.data.scenes[out[0]["scene"]]
    return out
