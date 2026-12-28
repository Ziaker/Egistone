"""Lê da cena do Blender o clipe que as medidas de princípios usam: todos os ossos com ponta, a câmera e a malha avaliada."""
from __future__ import annotations

import re
from typing import Any

import bpy
from mathutils import Vector
import numpy as np

from ..rig_resolver import resolve_rig
from .clip import Clip, View, rigid

_NUMBERED = re.compile(r"^(.*?)[._ ]?(\d+)$")


def fps_of(scene) -> float:
    return float(scene.render.fps) / max(float(scene.render.fps_base), 1e-8)


def numbered_chains(rig, chains: dict[str, tuple[str, ...]], skip: set[str]) -> dict[str, tuple[str, ...]]:
    """Correntes pelos nomes numerados. Junta de volta uma cauda que o resolvedor repartiu entre "braço" e "cauda", e reconhece irmãos
    enfileirados (Copa00, Copa01...), que formam uma corrente mesmo sem um ser pai do outro."""
    groups: dict[str, list[tuple[int, str]]] = {}
    for bone in rig.data.bones:
        found = _NUMBERED.match(bone.name)
        if found and bone.name not in skip:
            groups.setdefault(found.group(1), []).append((int(found.group(2)), bone.name))
    out = dict(chains)
    for prefix, group in groups.items():
        names = [n for _, n in sorted(group)]
        above = [rig.data.bones[n].parent for n in names]
        linked = all(p is not None and p.name == n for p, n in zip(above[1:], names))
        rowed = len({p.name if p else "" for p in above}) == 1
        homes = {k for k, c in out.items() if set(c) & set(names)}
        if len(names) < 3 or not (linked or rowed) or (linked and len(homes) == 1 and set(names) <= set(out[next(iter(homes))])):
            continue
        spots = np.array([rig.data.bones[n].head_local for n in names])
        steps = np.linalg.norm(np.diff(spots, axis=0), axis=1)
        if steps.max() > 4 * max(np.median(steps), 1e-9) or (linked and "Spine" in homes):        # espalhados pelo corpo, ou a própria coluna
            continue
        ends = np.array([rig.data.bones[n].tail_local for n in names])
        if not linked and (np.linalg.norm(spots[1:] - ends[:-1], axis=1) > .8 * steps).any():        # irmãos lado a lado, como dedos: um não segue o outro
            continue
        out = {k: tuple(b for b in c if b not in names) for k, c in out.items()}
        out["Tail" if "Tail" in homes else f"Chain_{prefix.strip('._ ')}"] = tuple(names)
    return {k: c for k, c in out.items() if c}


def _true_roles(roles: dict[str, str], chains: dict[str, tuple[str, ...]], order: dict[str, int]) -> dict[str, str]:
    """Os papéis do resolvedor, sem os de braço ou perna dados a ossos que são da cauda ou de uma corrente numerada."""
    loose = {b for k, c in chains.items() if k == "Tail" or k.startswith("Chain_") for b in c}
    return {r: b for r, b in roles.items() if b in order and not (b in loose and r.startswith(("Left", "Right")))}


def rest_size(rig, names: list[str], parents: list[int]) -> float:
    """Tamanho do corpo na pose de repouso: o mesmo em todas as animações do rig."""
    world = np.array(rig.matrix_world)
    place = lambda key: np.array([getattr(rig.data.bones[n], key) for n in names]) @ world[:3, :3].T + world[:3, 3]      # noqa: E731
    return Clip(1.0, names, parents, place("head_local")[None], place("tail_local")[None]).size


def camera_view(scene, camera, graph, fixed: bool = True) -> tuple[np.ndarray, float, float]:
    render = scene.render
    width, height = render.resolution_x * render.resolution_percentage / 100, render.resolution_y * render.resolution_percentage / 100
    ready = camera.evaluated_get(graph)
    lens = ready.calc_matrix_camera(graph, x=int(width), y=int(height), scale_x=render.pixel_aspect_x, scale_y=render.pixel_aspect_y)
    return np.array(lens @ ready.matrix_world.normalized().inverted()), width, height


def _owners(ob, rig, order: dict[str, int]) -> np.ndarray:
    """Osso de maior peso de cada vértice da malha original."""
    names = {g.index: order[g.name] for g in ob.vertex_groups if g.name in order}
    hung = order.get(ob.parent_bone, 0) if ob.parent == rig and ob.parent_type == "BONE" else 0
    out = np.full(len(ob.data.vertices), hung, int)
    for i, v in enumerate(ob.data.vertices):
        best = max((g for g in v.groups if g.group in names), key=lambda g: g.weight, default=None)
        if best is not None:
            out[i] = names[best.group]
    return out


def meshes_of(scene, rig) -> list[Any]:
    found = [ob for ob in scene.objects if ob.type == "MESH" and ob.visible_get() and not ob.hide_render and not ob.name.startswith("ML_") and
             (any(m.type == "ARMATURE" and m.object == rig for m in ob.modifiers) or ob.parent == rig)]
    return sorted(found, key=lambda ob: ob.name)


def _solid(meshes: list[Any], graph) -> tuple[np.ndarray, np.ndarray, list[int]]:
    """Vértices e triângulos de todas as malhas, como aparecem no quadro atual, e quantos vértices cada uma tem."""
    verts, tris, counts, base = [], [], [], 0
    for ob in meshes:
        ready = ob.evaluated_get(graph)
        mesh = ready.to_mesh()
        mesh.calc_loop_triangles()
        co, tri = np.empty(len(mesh.vertices) * 3, np.float32), np.empty(len(mesh.loop_triangles) * 3, np.int32)
        mesh.vertices.foreach_get("co", co)
        mesh.loop_triangles.foreach_get("vertices", tri)
        world = np.array(ready.matrix_world)
        ready.to_mesh_clear()
        verts.append(co.reshape(-1, 3) @ world[:3, :3].T + world[:3, 3])
        tris.append(tri.reshape(-1, 3) + base)
        counts.append(len(verts[-1]))
        base += counts[-1]
    return np.concatenate(verts), np.concatenate(tris), counts


def _read_object(context, ob, first: int, last: int, contract: dict[str, Any] | None, camera: Any) -> Clip:
    """Um objeto só, ou uma Armature de um osso: o caminho do centro da malha, a rotação e o maior lado."""
    scene, camera = context.scene, camera or context.scene.camera
    if last - first < 2:
        raise RuntimeError(f"Preciso de pelo menos 3 quadros; de {first} a {last} nao da para ver movimento")
    meshes = [ob] if ob.type == "MESH" else meshes_of(scene, ob)
    path, turns, lens, size, now, sub = [], [], [], 0.0, scene.frame_current, scene.frame_subframe
    try:
        for frame in range(first, last + 1):
            scene.frame_set(frame)
            graph = context.evaluated_depsgraph_get()
            ready = ob.evaluated_get(graph)
            world = ready.matrix_world @ ready.pose.bones[0].matrix if ob.type == "ARMATURE" else ready.matrix_world
            middle = [np.mean([m.evaluated_get(graph).matrix_world @ Vector(c) for c in m.evaluated_get(graph).bound_box], axis=0) for m in meshes]
            if not path:        # lados no espaço da própria peça, na escala do primeiro quadro: a caixa do mundo mudaria com a rotação
                sides = [(np.ptp(np.array(m.bound_box), axis=0) * np.array(m.evaluated_get(graph).matrix_world.to_scale())).max() for m in meshes]
                size = float(max(sides, default=max(ob.dimensions))) or 1.0
            path.append(np.mean(middle, axis=0) if middle else np.array(world.translation))
            turns.append(np.array(world.to_quaternion().to_matrix()))
            if camera is not None:
                lens.append(camera_view(scene, camera, graph))
    finally:
        scene.frame_set(now, subframe=sub)
    contract = dict(contract or {})
    view = View(np.stack([m for m, _, _ in lens]), lens[0][1], lens[0][2], not contract.get("camera_livre", False)) if lens else None
    return rigid(np.array(path), fps_of(scene), np.array(turns), size, first=first, view=view, name=ob.name, contract=contract)


def read(context, rig, first: int, last: int, mapping: Any = None, contract: dict[str, Any] | None = None, skip: tuple[str, ...] = (), camera: Any = None,
         with_mesh: bool = True) -> Clip:
    """O clipe de uma Armature entre dois quadros. `skip`: ossos que não são do corpo, como a carta na mão. `camera`: a da cena, se não vier outra."""
    if rig.type != "ARMATURE" or len(rig.data.bones) == 1:
        return _read_object(context, rig, first, last, contract, camera)
    if last - first < 2:
        raise RuntimeError(f"Preciso de pelo menos 3 quadros; de {first} a {last} nao da para ver movimento")
    scene, contract = context.scene, dict(contract or {})
    names = [b.name for b in rig.data.bones if b.name not in skip and b.use_deform]
    names = names or [b.name for b in rig.data.bones if b.name not in skip]
    order = {n: i for i, n in enumerate(names)}

    def parent(bone) -> int:
        above = bone.parent
        while above is not None and above.name not in order:
            above = above.parent
        return order[above.name] if above is not None else -1

    resolved = resolve_rig(rig, mapping)
    chains = {k: tuple(b for b in v if b in order) for k, v in resolved.chains.items()}
    chains = numbered_chains(rig, {k: v for k, v in chains.items() if v}, {b.name for b in rig.data.bones} - set(order))
    chains |= {k: tuple(v) for k, v in contract.get("correntes", {}).items()}
    parents = [parent(rig.data.bones[n]) for n in names]
    camera = camera or scene.camera
    count = last - first + 1
    heads, tails, turns = np.empty((count, len(names), 3)), np.empty((count, len(names), 3)), np.empty((count, len(names), 3, 3))
    lens, now, sub = [], scene.frame_current, scene.frame_subframe
    try:
        for row in range(count):
            scene.frame_set(first + row)
            graph = context.evaluated_depsgraph_get()
            ready = rig.evaluated_get(graph)
            world = np.array(ready.matrix_world)
            local = np.array([m for n in names for m in (ready.pose.bones[n].head, ready.pose.bones[n].tail)]) @ world[:3, :3].T + world[:3, 3]
            heads[row], tails[row] = local[::2], local[1::2]
            basis = world[:3, :3] @ np.array([ready.pose.bones[n].matrix.to_3x3() for n in names])
            turns[row] = basis / np.maximum(np.linalg.norm(basis, axis=1, keepdims=True), 1e-12)
            if camera is not None:
                lens.append(camera_view(scene, camera, graph))
    finally:
        scene.frame_set(now, subframe=sub)
    view = View(np.stack([m for m, _, _ in lens]), lens[0][1], lens[0][2], not contract.get("camera_livre", False)) if lens else None
    clip = Clip(fps_of(scene), names, parents, heads, tails, turns, chains, _true_roles(resolved.legacy_roles_dict(), chains, order),
                first, view, None, rest_size(rig, names, parents), name=(rig.animation_data.action.name if rig.animation_data and rig.animation_data.action else rig.name), contract=contract)
    meshes = [ob for ob in meshes_of(scene, rig) if not (ob.parent_type == "BONE" and ob.parent_bone in skip)] if with_mesh else []
    if meshes:
        owners = [_owners(ob, rig, order) for ob in meshes]

        def mesh(row: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
            here, part = scene.frame_current, scene.frame_subframe
            scene.frame_set(first + row)
            try:
                verts, tris, counts = _solid(meshes, context.evaluated_depsgraph_get())
            finally:
                scene.frame_set(here, subframe=part)
            # um modificador que cria vértices desfaz a contagem: nesse caso o dono é o osso mais próximo
            owner = [o if len(o) == n else None for o, n in zip(owners, counts)]
            out, at = np.empty(len(verts), int), 0
            for known, n in zip(owner, counts):
                spot = verts[at:at + n]
                if known is None:
                    middle = (heads[row] + tails[row]) / 2
                    known = np.concatenate([np.linalg.norm(p[:, None] - middle, axis=2).argmin(1) for p in np.array_split(spot, max(1, n // 4000))])
                out[at:at + n] = known
                at += n
            return verts, tris, out

        clip.mesh = mesh
    return clip
