"""Squash & stretch no Blender: mede a peça como ela aparece na cena e aplica a deformação sem tocar na malha nem nas chaves.

A deformação mora em uma Armature auxiliar, na coleção ML_SquashStretch, ligada às malhas por um modificador. Apagar os dois
devolve a cena como estava. São três ossos: `ML_eixo` estica nos eixos do quadro, `ML_volta` desfaz a rotação deles (um osso
só não consegue esticar na diagonal) e `ML_fixo` segura os vértices que não pertencem ao osso escolhido.
"""
from __future__ import annotations

import json
import os
from typing import Any

import bpy
import numpy as np
from mathutils import Matrix, Vector

from . import squash_stretch as ss
from .common import _context, resolve_target
from .sampler import action_span

NAME = "ML_SquashStretch"
AXIS, BACK, HOLD = "ML_eixo", "ML_volta", "ML_fixo"
OWNER = "ml_squash_alvo"
_AFTER = {'SUBSURF', 'SOLIDIFY', 'BEVEL', 'WEIGHTED_NORMAL', 'EDGE_SPLIT', 'TRIANGULATE', 'NODES', 'MULTIRES', 'WELD'}   # refinam a forma: ficam depois
_POINTS = 1500


def _fps(scene) -> float:
    return float(scene.render.fps) / max(float(scene.render.fps_base), 1e-8)


def _owner(context, name: str, bone: str):
    """O objeto pedido. Uma malha pedida pelo nome é ela mesma, ainda que uma Armature a mova."""
    if name and not bone:
        found = context.scene.objects.get(name)
        if found is None:
            raise RuntimeError(f"A cena '{context.scene.name}' nao tem o objeto '{name}'")
        return found
    return resolve_target(context, name, bone).obj


def _meshes(scene, obj) -> list:
    """Malhas que andam com o alvo: ele, as que a Armature deforma e as que estão penduradas nele."""
    below = {obj, *obj.children_recursive}
    found = [ob for ob in scene.objects if ob.type == 'MESH' and len(ob.data.vertices) and
             (ob in below or any(m.type == 'ARMATURE' and m.object == obj for m in ob.modifiers))]
    return sorted(found, key=lambda ob: ob.name)


def _span(scene, obj, first: int | None, last: int | None) -> tuple[int, int]:
    begin, end = scene.frame_start, scene.frame_end
    mover = obj
    while mover is not None:                                 # a Action pode estar em quem carrega a peça
        data = mover.animation_data
        rig = next((m.object for m in mover.modifiers if m.type == 'ARMATURE' and m.object and m.name != NAME), None) if mover.type == 'MESH' else None
        if data and data.action:
            begin, end = (int(round(x)) for x in action_span(data.action, getattr(data, "action_slot", None)))
            break
        mover = rig or mover.parent
    begin, end = begin if first is None else first, end if last is None else last
    if end - begin < 3:
        raise RuntimeError(f"Preciso de pelo menos 4 quadros; de {begin} a {end} nao da para ver movimento")
    return begin, end


def _bone_weights(ob, names: set[str]) -> np.ndarray:
    """Peso de cada vértice da malha nos ossos pedidos, de 0 a 1."""
    rig = next((m.object for m in ob.modifiers if m.type == 'ARMATURE' and m.object and m.name != NAME), None)
    if ob.parent_type == 'BONE' and ob.parent_bone in names:
        return np.ones(len(ob.data.vertices))
    known = {group.index for group in ob.vertex_groups if rig and group.name in rig.data.bones and rig.data.bones[group.name].use_deform}
    wanted = {group.index for group in ob.vertex_groups if group.name in names} & known
    out = np.zeros(len(ob.data.vertices))
    if wanted:
        for i, vertex in enumerate(ob.data.vertices):
            total = sum(g.weight for g in vertex.groups if g.group in known)
            out[i] = sum(g.weight for g in vertex.groups if g.group in wanted) / total if total > 1e-6 else 0.0
    return out


def _family(obj, bone: str) -> set[str]:
    return {bone, *(child.name for child in obj.data.bones[bone].children_recursive)}


def _loose_points(obj, bone: str, pose: bool, graph) -> np.ndarray:
    """Pontos de quem não tem malha: juntas do esqueleto, ou os eixos do osso ou do objeto."""
    if obj.type == 'ARMATURE':
        rig = obj.evaluated_get(graph)
        if pose or not bone:
            return np.array([rig.matrix_world @ p for pb in rig.pose.bones for p in (pb.head, pb.tail)])
        pb = rig.pose.bones[bone]
        matrix, reach = rig.matrix_world @ pb.matrix, pb.bone.length
        spots = [(0, 0, 0), (0, 1, 0), (.25, .5, 0), (-.25, .5, 0), (0, .5, .25), (0, .5, -.25)]
    else:
        matrix, reach = obj.evaluated_get(graph).matrix_world, 1.0
        spots = [(0, 0, 0), (1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]
    return np.array([matrix @ (reach * Vector(p)) for p in spots])


def sample(context, obj, bone: str = "", first: int = 1, last: int = 2, pose: bool = False) -> tuple[np.ndarray, str]:
    """Pontos da peça em cada quadro, no mundo, e de onde vieram ("malha" ou "esqueleto")."""
    scene, meshes, keep = context.scene, [], {}
    if not pose:
        family = _family(obj, bone) if bone else None
        for ob in _meshes(scene, obj):
            rows = np.arange(len(ob.data.vertices)) if family is None else np.flatnonzero(_bone_weights(ob, family) > 0.5)
            if len(rows):
                meshes.append(ob)
                keep[ob.name] = rows
    now, sub = scene.frame_current, scene.frame_subframe
    total, clouds = 0, []
    try:
        for frame in range(first, last + 1):
            scene.frame_set(frame)
            graph = context.evaluated_depsgraph_get()
            parts = []
            for ob in meshes:
                ready = ob.evaluated_get(graph)
                mesh = ready.to_mesh()
                flat = np.empty(len(mesh.vertices) * 3, np.float32)
                mesh.vertices.foreach_get("co", flat)
                ready.to_mesh_clear()
                if bone and len(flat) != 3 * len(ob.data.vertices):
                    parts = []                               # um modificador cria vértices: não dá para saber quais são do osso
                    break
                world = np.array(ready.matrix_world)
                parts.append((flat.reshape(-1, 3)[keep[ob.name] if bone else slice(None)]) @ world[:3, :3].T + world[:3, 3])
            mesh_based = bool(parts)
            points = np.concatenate(parts) if parts else _loose_points(obj, bone, pose, graph)
            if clouds and len(points) != total:
                raise RuntimeError(f"A quantidade de vertices muda no quadro {frame}: desligue o modificador que cria ou corta malha durante o movimento")
            total = len(points)
            clouds.append(points[:: max(1, total // _POINTS)])
    finally:
        scene.frame_set(now, subframe=sub)
    return np.array(clouds, float), "malha" if mesh_based else "esqueleto" if obj.type == 'ARMATURE' else "eixos do objeto"


def _in_frames(result: dict[str, Any], first: int) -> dict[str, Any]:
    """Troca linhas por quadros da cena."""
    keys = ("quadro", "ate", "inicio", "pico", "fim", "contato")
    out = {**result, "repouso": result["repouso"] + first}
    for name in ("eventos", "alertas", "falta"):
        out[name] = [{k: v + first if k in keys and v is not None else v for k, v in row.items()} for row in result[name]]
    return out


def audit(context=None, name: str = "", bone: str = "", first: int | None = None, last: int | None = None, rest: int | None = None,
          pose: bool = False) -> dict[str, Any]:
    """Reconhece squash & stretch na peça como ela aparece: escala, osso, shape key ou malha. `pose`: mede só o esqueleto."""
    context = _context(context)
    obj = _owner(context, name, bone)
    if pose and obj.type != 'ARMATURE':
        raise RuntimeError(f"--pose mede o esqueleto, e '{obj.name}' e {obj.type}")
    first, last = _span(context.scene, obj, first, last)
    if rest is not None and not first <= rest <= last:
        raise RuntimeError(f"Repouso {rest} fora do intervalo medido, {first} a {last}")
    cloud, source = sample(context, obj, bone, first, last, pose)
    result = ss.recognise(cloud, _fps(context.scene), None if rest is None else rest - first)
    return {"alvo": obj.name, "osso": bone, "medido_em": source, "intervalo": [first, last], **_in_frames(result, first)}


def _remove(ob) -> None:
    modifier = ob.modifiers.get(NAME)
    if modifier:
        ob.modifiers.remove(modifier)
    for group in (BACK, HOLD):
        if group in ob.vertex_groups:
            ob.vertex_groups.remove(ob.vertex_groups[group])


def clear(context=None, name: str = "") -> dict[str, Any]:
    """Tira a deformação criada aqui. Sem nome, a de todos os alvos da cena."""
    context = _context(context)
    scene = context.scene
    helpers = [ob for ob in scene.objects if ob.type == 'ARMATURE' and OWNER in ob and (not name or ob[OWNER] == name)]
    touched = []
    for helper in helpers:
        for ob in scene.objects:
            modifier = ob.modifiers.get(NAME) if ob.type == 'MESH' else None
            if modifier and modifier.object == helper:
                _remove(ob)
                touched.append(ob.name)
        action, data = helper.animation_data.action if helper.animation_data else None, helper.data
        bpy.data.objects.remove(helper)
        bpy.data.armatures.remove(data)
        if action and not action.users:
            bpy.data.actions.remove(action)
    folder = bpy.data.collections.get(NAME)
    if folder and not folder.objects and not folder.children:
        bpy.data.collections.remove(folder)
    return {"retirados": len(helpers), "malhas": sorted(touched)}


def _helper(context, obj) -> Any:
    """Armature auxiliar, na origem, com os três ossos."""
    scene, layer = context.scene, context.view_layer
    folder = bpy.data.collections.get(NAME) or bpy.data.collections.new(NAME)
    if folder.name not in scene.collection.children:
        scene.collection.children.link(folder)
    data = bpy.data.armatures.new(f"{NAME}_{obj.name}")
    helper = bpy.data.objects.new(f"{NAME}_{obj.name}", data)
    folder.objects.link(helper)
    active, picked = layer.objects.active, [ob for ob in layer.objects if ob.select_get()]
    layer.update()
    try:
        layer.objects.active = helper
        bpy.ops.object.mode_set(mode='EDIT')
        for name in (AXIS, BACK, HOLD):
            bone = data.edit_bones.new(name)
            bone.head, bone.tail = (0, 0, 0), (0, 1, 0)
        data.edit_bones[BACK].parent = data.edit_bones[AXIS]
        bpy.ops.object.mode_set(mode='OBJECT')
    finally:
        layer.objects.active = active
        for ob in picked:
            ob.select_set(True)
    for bone in helper.pose.bones:
        bone.rotation_mode = 'QUATERNION'
    helper[OWNER] = obj.name
    helper.hide_select = helper.hide_render = True
    helper.hide_set(True)
    return helper


def _keys(helper, deform: ss.Deform, first: int, label: str) -> None:
    outer, scale, inner = ss.split(deform.matriz)

    def turns(matrices: np.ndarray) -> np.ndarray:
        quats = np.array([Matrix(m.tolist()).to_quaternion() for m in matrices])
        for i in range(1, len(quats)):
            if quats[i] @ quats[i - 1] < 0:
                quats[i] *= -1
        return quats

    action = bpy.data.actions.new(label)
    helper.animation_data_create().action = action
    frames = np.arange(first, first + len(scale), dtype=float)
    for bone, channel, values in ((AXIS, "location", deform.desloca), (AXIS, "rotation_quaternion", turns(outer)), (AXIS, "scale", scale),
                                  (BACK, "rotation_quaternion", turns(inner))):
        for index in range(values.shape[1]):
            curve = action.fcurve_ensure_for_datablock(helper, f'pose.bones["{bone}"].{channel}', index=index)
            curve.keyframe_points.add(len(frames))
            curve.keyframe_points.foreach_set("co", np.stack([frames, values[:, index]], 1).ravel())
            for point in curve.keyframe_points:
                point.interpolation = 'LINEAR'
            curve.update()


def _attach(ob, helper, weights: np.ndarray | None) -> None:
    rows = range(len(ob.data.vertices))
    group = ob.vertex_groups.new(name=BACK)
    if weights is None:
        group.add(list(rows), 1.0, 'REPLACE')
    else:
        still = ob.vertex_groups.new(name=HOLD)              # sem isto o modificador trataria peso parcial como inteiro
        for i in rows:
            group.add([i], float(weights[i]), 'REPLACE')
            still.add([i], float(1 - weights[i]), 'REPLACE')
    modifier = ob.modifiers.new(NAME, 'ARMATURE')
    modifier.object, modifier.use_vertex_groups, modifier.use_bone_envelopes = helper, True, False
    place = len(ob.modifiers) - 1
    while place > 0 and ob.modifiers[place - 1].type in _AFTER:
        place -= 1
    ob.modifiers.move(len(ob.modifiers) - 1, place)


def create(context=None, name: str = "", bone: str = "", style: ss.Style | None = None, plan: dict[str, Any] | None = None,
           accents: list[int] | None = None, loop: bool = False, floor: float | bool = True, first: int | None = None, last: int | None = None,
           json_path: str = "") -> dict[str, Any]:
    """Cria a deformação a partir do movimento. Rodar de novo no mesmo alvo troca a anterior. `plan`: arquivo gravado antes, com as batidas editadas."""
    context = _context(context)
    scene = context.scene
    if context.mode != 'OBJECT':
        raise RuntimeError("Saia do modo de edicao ou de pose antes de criar o squash & stretch")
    obj = _owner(context, name, bone)
    if OWNER in obj:
        raise RuntimeError(f"'{obj.name}' e a Armature auxiliar criada aqui; escolha a peca")
    first, last = _span(scene, obj, first, last)
    family = _family(obj, bone) if bone else None
    targets = []
    for ob in _meshes(scene, obj):
        weights = None if family is None else _bone_weights(ob, family)
        if weights is None or weights.max() > 1e-4:
            targets.append((ob, weights))
    if not targets:
        raise RuntimeError(f"'{obj.name}{'/' + bone if bone else ''}' nao tem malha para deformar")
    locked = [ob.name for ob, _ in targets if ob.library or ob.data.library]
    if locked:
        raise RuntimeError(f"Malha de outro arquivo, sem permissao para mudar: {', '.join(locked)}")

    beats = None
    if plan is not None:
        beats, saved, loop = ss.beats_from_dict(plan, first)
        style = style or saved
        beyond = [beat.quadro + first for beat in beats if not 0 <= beat.quadro <= last - first]
        if beyond:
            raise RuntimeError(f"Batidas fora do intervalo {first} a {last}: {beyond}")
        beats += [ss.Beat("acento", row - first, (0, 0, 1), style.amassa_min) for row in accents or ()]
    style = style or ss.Style()

    # Mede sem a deformação anterior; ela só sai da cena quando a nova já está calculada
    olds = [m for ob in scene.objects if ob.type == 'MESH' for m in ob.modifiers if m.name == NAME and m.object and m.object.get(OWNER) == obj.name]
    shown = [m.show_viewport for m in olds]
    for modifier in olds:
        modifier.show_viewport = False
    try:
        cloud, source = sample(context, obj, bone, first, last)
        fps = _fps(scene)
        before = ss.recognise(cloud, fps)
        deform = ss.build(cloud, fps, style, beats, [row - first for row in accents or ()], loop, floor)
    finally:
        for modifier, state in zip(olds, shown):
            modifier.show_viewport = state
    after = ss.recognise(deform.apply(cloud), fps, before["repouso"])
    clear(context, obj.name)

    helper = _helper(context, obj)
    _keys(helper, deform, first, f"{NAME}_{obj.name}")
    for ob, weights in targets:
        _attach(ob, helper, weights)
    scene.frame_set(scene.frame_current)

    data = ss.to_dict(deform, fps, first, style, obj.name, loop)
    if json_path:
        with open(json_path, "w", encoding="utf-8") as handle:
            json.dump(data, handle, ensure_ascii=False, indent=1)
    notes = []
    if before["tem_squash_stretch"]:
        notes.append("A peca ja tinha squash & stretch: o novo soma com o que havia")
    if not after["tem_squash_stretch"]:
        notes.append("O movimento e lento e sem batidas: nada para deformar. Use um destaque (accents) se quiser marcar um instante")
    return {"alvo": obj.name, "osso": bone, "medido_em": source, "intervalo": [first, last], "malhas": [ob.name for ob, _ in targets],
            "batidas": data["batidas"], "estilo": data["estilo"], "ciclo": loop, "antes": _in_frames(before, first), "depois": _in_frames(after, first),
            "arquivo": os.path.abspath(json_path) if json_path else "", "notas": notes}
