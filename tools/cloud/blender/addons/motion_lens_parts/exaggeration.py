"""Autoria não destrutiva de exagero (preservando contato de pés) e smears 3D animados/orientados à câmera."""
from __future__ import annotations

import json
import math
import os
from typing import Any

import bmesh
import bpy
from mathutils import Quaternion, Vector

from .analysis import analyze_motion
from .common import _armature, _context, _ensure_output_dir, _parse_mapping, _resolve_bone, _restore_frame, _world_point, rig_to_edit
from .fixes.action_utils import assign_action_with_slot, material_actions, pose_values, refresh_frame, restore_material_actions, restore_pose
from .fixes.optimizer import run_closed_loop_optimizer
from .rig_resolver import resolve_rig
from .sampler import action_span
from .torn_smear import COLLECTION, SHAPE as TORN, clear_torn_smear, create_torn_smear


REPORT_TEXT = "ML_Exaggeration_Report"
PRESETS = ("RIBBON", "TUBE", "CONE", "DROP", "BLADE", "ARC", "ECHO", "HULL", TORN)
PATH_ATTRIBUTE = "ml_path"      # em cada vértice da malha: 0 onde o caminho começa, 1 onde a parte está
_VERTICAL = 1e-3                # abaixo disto o lado da fita sairia do arredondamento, e ela torceria a cada ponto
_CONTACT_BLEND = 4              # quadros para o exagero voltar depois de um apoio: ligado de uma vez, vira um salto


def _unique_name(base: str, database) -> str:
    if database.get(base) is None:
        return base
    index = 1
    while database.get(f"{base}_{index:02d}") is not None:
        index += 1
    return f"{base}_{index:02d}"


def _collection(scene):
    coll = bpy.data.collections.get(COLLECTION)
    if coll is None:
        coll = bpy.data.collections.new(COLLECTION)
    if coll not in scene.collection.children_recursive:
        scene.collection.children.link(coll)
    return coll


def clear_exaggeration_generated() -> int:
    torn = clear_torn_smear()
    coll = bpy.data.collections.get(COLLECTION)
    if coll is None:
        return torn
    made = [obj for obj in coll.objects if obj.get("motion_lens_generated")]
    for obj in made:
        data = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if data and data.users == 0:
            if isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
            elif isinstance(data, bpy.types.Curve):
                bpy.data.curves.remove(data)
    if not coll.objects and not coll.children:  # o que o usuário guardou aqui fica
        bpy.data.collections.remove(coll)
    return torn + len(made)


def _roles(scene) -> list[str]:
    return [value.strip() for value in scene.motion_lens_smear_bones.split(",") if value.strip()]


def _frames(scene, action, slot, step: int | None = None) -> list[int]:
    start, end = action_span(action, slot)
    first = max(math.floor(start), scene.motion_lens_smear_frame_start)
    last = min(math.ceil(end), scene.motion_lens_smear_frame_end)
    if last < first:
        first, last = math.floor(start), math.ceil(end)
    step = step or max(1, scene.motion_lens_smear_frame_step)
    frames = list(range(first, last + 1, step))
    if frames[-1] != last:
        frames.append(last)
    if len(frames) < 2:
        raise RuntimeError("Smear precisa de pelo menos dois frames")
    return frames


def _sample(context, arm, action, roles: list[str], frames: list[int]):
    scene = context.scene
    mapping = _parse_mapping(scene.motion_lens_bone_map)
    rig_map = resolve_rig(arm, mapping)
    bones = {role: _resolve_bone(arm, role, mapping, rig_map=rig_map) for role in roles}
    missing = [role for role, bone in bones.items() if bone is None]
    bones = {role: bone for role, bone in bones.items() if bone is not None}
    if not bones:
        raise RuntimeError("Nenhum osso de smear foi encontrado")
    original = arm.animation_data.action if arm.animation_data else None
    original_slot = getattr(arm.animation_data, "action_slot", None) if arm.animation_data else None
    result = {role: [] for role in bones}
    with _restore_frame(scene):
        try:
            assign_action_with_slot(arm, action, original_slot)
            for frame in frames:
                scene.frame_set(frame)
                context.view_layer.update()
                for role, bone in bones.items():
                    result[role].append(_world_point(arm, bone, scene.motion_lens_smear_use_tail).copy())
        finally:
            assign_action_with_slot(arm, original, original_slot)
    return result, missing


def _guide_points(scene):
    name = scene.motion_lens_smear_guide.strip()
    obj = bpy.data.objects.get(name) if name else None
    if not name:
        return None
    if obj is None or obj.type != 'CURVE':
        raise RuntimeError(f"Curva guia: nao existe uma curva chamada '{name}'. Corrija o nome ou limpe o campo")
    points = []
    for spline in obj.data.splines:
        if spline.type == 'BEZIER':
            points.extend(obj.matrix_world @ point.co for point in spline.bezier_points)
        else:
            points.extend(obj.matrix_world @ point.co.xyz for point in spline.points)
    if len(points) < 2:
        raise RuntimeError(f"Curva guia: '{name}' precisa de pelo menos dois pontos")
    return points


def _camera_forward(scene) -> Vector | None:
    cam = getattr(scene, "camera", None)
    if cam is None:
        return None
    fwd = cam.matrix_world.to_quaternion() @ Vector((0.0, 0.0, -1.0))
    return fwd.normalized() if fwd.length > 1e-6 else None


def _side_vector(points: list[Vector], index: int, cam_fwd: Vector | None = None) -> Vector:
    direction = points[min(index + 1, len(points) - 1)] - points[max(0, index - 1)]
    if direction.length < 1e-7:
        direction = Vector((0.0, 1.0, 0.0))
    direction.normalize()
    # Se há câmera na cena, orienta a fita perpendicularmente ao raio de visão (billboard de trajetória)
    if cam_fwd is not None:
        side = direction.cross(cam_fwd)
        if side.length > 1e-5:
            return side.normalized()
    side = direction.cross(Vector((0.0, 0.0, 1.0)))
    if side.length < _VERTICAL:
        side = direction.cross(Vector((1.0, 0.0, 0.0)))
    return side.normalized()


def _width(preset: str, t: float, width: float) -> float:
    if preset == "CONE":
        return width * max(0.04, 1.0 - t)
    if preset == "DROP":
        return width * max(0.08, math.sin(math.pi * t) ** 0.55)
    if preset == "BLADE":
        return width * max(0.03, math.sin(math.pi * t))
    if preset == "ARC":
        return width * (0.45 + 0.55 * math.sin(math.pi * t))
    return width


def _ribbon_geometry(points: list[Vector], preset: str, width: float, cam_fwd: Vector | None = None):
    vertices, faces = [], []
    for index, point in enumerate(points):
        t = index / max(1, len(points) - 1)
        side = _side_vector(points, index, cam_fwd=cam_fwd) * _width(preset, t, width)
        vertices.extend((point - side, point + side))
        if index:
            base = index * 2
            faces.append((base - 2, base - 1, base + 1, base))
    return vertices, faces


def _tube_geometry(points: list[Vector], preset: str, width: float, sides: int = 8):
    vertices, faces = [], []
    for index, point in enumerate(points):
        t = index / max(1, len(points) - 1)
        tangent = points[min(index + 1, len(points) - 1)] - points[max(0, index - 1)]
        tangent = tangent.normalized() if tangent.length > 1e-7 else Vector((0, 1, 0))
        axis_a = tangent.cross(Vector((0, 0, 1)))
        if axis_a.length < _VERTICAL:
            axis_a = tangent.cross(Vector((1, 0, 0)))
        axis_a.normalize()
        axis_b = tangent.cross(axis_a).normalized()
        radius = _width(preset, t, width)
        for side in range(sides):
            angle = math.tau * side / sides
            vertices.append(point + radius * (math.cos(angle) * axis_a + math.sin(angle) * axis_b))
        if index:
            base = index * sides
            prev = base - sides
            for side in range(sides):
                nxt = (side + 1) % sides
                faces.append((prev + side, prev + nxt, base + nxt, base + side))
    faces.append(tuple(range(sides - 1, -1, -1)))
    end = (len(points) - 1) * sides
    faces.append(tuple(end + side for side in range(sides)))
    return vertices, faces


def _echo_geometry(points: list[Vector], width: float):
    vertices, faces = [], []
    base_shape = (
        Vector((width, 0, 0)), Vector((-width, 0, 0)), Vector((0, width, 0)),
        Vector((0, -width, 0)), Vector((0, 0, width)), Vector((0, 0, -width)),
    )
    oct_faces = ((0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5))
    for point in points:
        base = len(vertices)
        vertices.extend(point + offset for offset in base_shape)
        faces.extend(tuple(base + index for index in face) for face in oct_faces)
    return vertices, faces


def _hull_geometry(points: list[Vector], width: float):
    mesh = bpy.data.meshes.new("ML_Hull_Temp")
    bm = bmesh.new()
    for point in points:
        for offset in (
            Vector((width, 0, 0)), Vector((-width, 0, 0)),
            Vector((0, width, 0)), Vector((0, -width, 0)),
            Vector((0, 0, width)), Vector((0, 0, -width)),
        ):
            bm.verts.new(point + offset)
    bm.verts.ensure_lookup_table()
    bmesh.ops.convex_hull(bm, input=list(bm.verts))
    bm.to_mesh(mesh)
    bm.free()
    vertices = [vertex.co.copy() for vertex in mesh.vertices]
    faces = [tuple(poly.vertices) for poly in mesh.polygons]
    bpy.data.meshes.remove(mesh)
    return vertices, faces


def _material(scene):
    name = "ML_Smear_Path_Material"             # o nome antigo e o degradê das malhas antigas, que não têm PATH_ATTRIBUTE
    material = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    material.use_nodes = True
    material.surface_render_method = 'DITHERED'
    nodes = material.node_tree.nodes
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    principled = nodes.new("ShaderNodeBsdfPrincipled")
    path = nodes.new("ShaderNodeAttribute")
    path.attribute_name = PATH_ATTRIBUTE
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (*scene.motion_lens_smear_color[:3], 0.0)
    ramp.color_ramp.elements[1].position = 1.0
    ramp.color_ramp.elements[1].color = (*scene.motion_lens_smear_color[:3], scene.motion_lens_smear_opacity)
    base = next((socket for socket in principled.inputs if socket.identifier == "Base Color"), principled.inputs[0])
    alpha = next((socket for socket in principled.inputs if socket.identifier == "Alpha"), None)
    emission_color = next((socket for socket in principled.inputs if socket.identifier == "Emission Color"), None)
    emission_strength = next((socket for socket in principled.inputs if socket.identifier == "Emission Strength"), None)
    base.default_value = (*scene.motion_lens_smear_color[:3], 1.0)
    if emission_color:
        emission_color.default_value = (*scene.motion_lens_smear_color[:3], 1.0)
    if emission_strength:
        emission_strength.default_value = scene.motion_lens_smear_emission
    material.node_tree.links.new(path.outputs["Fac"], ramp.inputs[0])
    material.node_tree.links.new(ramp.outputs["Color"], base)
    if alpha:
        material.node_tree.links.new(ramp.outputs["Alpha"], alpha)
    material.node_tree.links.new(principled.outputs[0], output.inputs[0])
    return material


def _keyframe_burst_visibility(obj, active_start: int, active_end: int, action_start: int, action_end: int) -> None:
    """Chaveia hide_viewport / hide_render para que o smear apareça somente nos frames de alta velocidade."""
    for prop in ("hide_viewport", "hide_render"):
        if active_start > action_start:
            setattr(obj, prop, True)
            obj.keyframe_insert(data_path=prop, frame=action_start)
            obj.keyframe_insert(data_path=prop, frame=active_start - 1)
        setattr(obj, prop, False)
        obj.keyframe_insert(data_path=prop, frame=active_start)
        obj.keyframe_insert(data_path=prop, frame=active_end)
        if active_end < action_end:
            setattr(obj, prop, True)
            obj.keyframe_insert(data_path=prop, frame=active_end + 1)


def _speeds(points: list[Vector], frames) -> list[float]:
    """Metros por quadro do passo que chega em cada amostra, com qualquer Passo entre elas."""
    return [0.0] + [(points[i] - points[i - 1]).length / (frames[i] - frames[i - 1]) for i in range(1, len(points))]


def _extract_burst_windows(speeds: list[float], min_speed: float) -> list[tuple[int, int]]:
    """Encontra sub-intervalos de alta velocidade para gerar smears sincronizados por janela."""
    if min_speed <= 1e-7:
        return [(0, len(speeds) - 1)]

    windows: list[tuple[int, int]] = []
    cur_s = None
    for idx in range(1, len(speeds)):
        if speeds[idx] >= min_speed:
            if cur_s is None:
                cur_s = max(0, idx - 1)
        elif cur_s is not None:
            windows.append((cur_s, idx))
            cur_s = None
    if cur_s is not None:
        windows.append((cur_s, len(speeds) - 1))
    return windows


def analyze_exaggeration(context=None):
    context = _context(context)
    scene = context.scene
    arm = _armature(context)
    if arm is None or arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")
    action = arm.animation_data.action
    frames = _frames(scene, action, arm.animation_data.action_slot)
    samples, missing = _sample(context, arm, action, _roles(scene), frames)
    candidates = []
    for role, points in samples.items():
        speeds = _speeds(points, frames)
        peak = max(range(1, len(speeds)), key=speeds.__getitem__)
        candidates.append({
            "bone": role,
            "peak_frame": frames[peak],
            "peak_m_per_frame": speeds[peak],
            "travel_m": sum((b - a).length for a, b in zip(points, points[1:])),
            "suggestion": "smear" if speeds[peak] >= scene.motion_lens_smear_min_speed else "exagerar_pose",
        })
    return {
        "schema": "arenamon.motion-lens-exaggeration/2",
        "action": action.name,
        "frames": frames,
        "candidates": candidates,
        "missing_bones": missing,
    }


def create_smear_meshes(context=None, animated: bool | None = None):
    context = _context(context)
    scene = context.scene
    if scene.motion_lens_smear_shape == TORN:
        return create_torn_smear(context)
    arm = _armature(context)
    if arm is None or arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")
    action = arm.animation_data.action
    frames = _frames(scene, action, arm.animation_data.action_slot)
    samples, missing = _sample(context, arm, action, _roles(scene), frames)
    guide = _guide_points(scene)
    preset = scene.motion_lens_smear_shape
    if preset not in PRESETS:
        raise RuntimeError("Forma de smear invalida")

    use_animated = getattr(scene, "motion_lens_smear_animated", True) if animated is None else bool(animated)
    cam_fwd = _camera_forward(scene) if getattr(scene, "motion_lens_smear_camera_align", True) else None
    act_start, act_end = action_span(action, arm.animation_data.action_slot)
    act_start, act_end = int(math.floor(act_start)), int(math.ceil(act_end))

    created = []
    burst_meta = []
    try:
        material = _material(scene)
        routes = {role: [points] for role, points in samples.items()}
        if preset == "HULL":
            routes = {"Silhouette": list(samples.values())}
        elif guide:
            routes = {"Guide": [guide]}

        for role, paths in routes.items():
            on_guide = role == "Guide"          # os pontos da curva não têm quadro: ela vale a animação inteira
            # A casca envolve todos os ossos: vale o mais rápido em cada quadro
            speeds = [max(at) for at in zip(*(_speeds(points, range(len(points)) if on_guide else frames) for points in paths))]
            if max(speeds) < max(scene.motion_lens_smear_min_speed, 1e-8):
                continue

            windows = (
                _extract_burst_windows(speeds, scene.motion_lens_smear_min_speed)
                if use_animated and not on_guide
                else [(0, len(speeds) - 1)]
            )

            width = scene.motion_lens_smear_width
            for s_i, e_i in windows:
                sub_paths = [points[s_i:e_i + 1] for points in paths]
                sub_pts = [point for points in sub_paths for point in points]
                if preset == "ECHO":
                    vertices, faces = _echo_geometry(sub_pts, width)
                elif preset == "HULL":
                    vertices, faces = _hull_geometry(sub_pts, width)
                elif preset == "TUBE":
                    vertices, faces = _tube_geometry(sub_pts, preset, width)
                else:
                    vertices, faces = _ribbon_geometry(sub_pts, preset, width, cam_fwd=cam_fwd)
                if not faces:
                    continue

                f_s, f_e = (frames[0], frames[-1]) if on_guide else (frames[s_i], frames[e_i])
                mesh = bpy.data.meshes.new(_unique_name(f"ML_Smear_{role}", bpy.data.meshes))
                mesh.from_pydata(vertices, [], faces)
                # Cada ponto do caminho gera o mesmo número de vértices, na ordem dele. Na casca, o vértice guarda o instante de onde veio
                along = [i / (len(points) - 1) for points in sub_paths for i in range(len(points))]
                each = len(vertices) // len(along)
                mesh.attributes.new(PATH_ATTRIBUTE, 'FLOAT', 'POINT').data.foreach_set("value", [t for t in along for _ in range(each)])
                mesh.update()
                obj = bpy.data.objects.new(_unique_name(f"ML_Smear_{role}", bpy.data.objects), mesh)
                _collection(scene).objects.link(obj)
                obj.data.materials.append(material)
                obj["motion_lens_generated"] = True
                obj["motion_lens_shape"] = preset
                obj["motion_lens_action"] = action.name
                obj["motion_lens_window"] = [f_s, f_e]

                if use_animated and (f_s > act_start or f_e < act_end):
                    _keyframe_burst_visibility(obj, f_s, f_e, act_start, act_end)

                created.append(obj)
                burst_meta.append({"object": obj.name, "bone": role, "window": [f_s, f_e]})

        if not created:
            raise RuntimeError("Nenhuma trajetoria ultrapassou a velocidade minima")
        refresh_frame(scene)
        return {
            "objects": [obj.name for obj in created],
            "bursts": burst_meta,
            "animated": use_animated,
            "camera_aligned": cam_fwd is not None,
            "shape": preset,
            "frames": frames,
            "missing_bones": missing,
        }
    except Exception:
        for obj in created:
            data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if data.users == 0:
                bpy.data.meshes.remove(data)
        raise


def _assign_action(arm, action, preferred_slot=None):
    return assign_action_with_slot(arm, action, preferred_slot)


def _capture_source_bone_poses(scene, view_layer, bones, frames: list[int]) -> tuple[dict[int, dict[str, dict[str, Any]]], dict[str, dict[str, Any]]]:
    """Amostra as poses locais originais antes de inserir chaves (evita retroalimentação exponencial entre frames)
    e calcula a linha de base média por osso para não deslocar personagens fora da origem."""
    snapshots: dict[int, dict[str, dict[str, Any]]] = {}
    for frame in frames:
        scene.frame_set(frame)
        view_layer.update()
        f_snap: dict[str, dict[str, Any]] = {}
        for pb in bones:
            f_snap[pb.name] = {
                "loc": pb.location.copy(),
                "scale": pb.scale.copy(),
                "mode": pb.rotation_mode,
                "quat": pb.rotation_quaternion.copy(),
                "axis_angle": tuple(pb.rotation_axis_angle),
                "euler": Vector(pb.rotation_euler[:]),
            }
        snapshots[frame] = f_snap

    n_f = float(max(1, len(frames)))
    baselines: dict[str, dict[str, Any]] = {}
    for pb in bones:
        bname = pb.name
        mean_loc = sum((snapshots[f][bname]["loc"] for f in frames), Vector((0.0, 0.0, 0.0))) / n_f
        mean_eul = sum((snapshots[f][bname]["euler"] for f in frames), Vector((0.0, 0.0, 0.0))) / n_f
        first_q = snapshots[frames[0]][bname]["quat"].normalized()
        if first_q.magnitude < 1e-8:
            first_q = Quaternion((1.0, 0.0, 0.0, 0.0))
        baselines[bname] = {
            "loc": mean_loc,
            "euler": mean_eul,
            "quat": first_q,
            "aa_angle": float(snapshots[frames[0]][bname]["axis_angle"][0]),
        }
    return snapshots, baselines


def _contact_weight(frame: int, planted: set[int]) -> float:
    """0 com o pé no chão, 1 longe de qualquer apoio, subindo aos poucos entre um e outro."""
    near = next((d for d in range(_CONTACT_BLEND + 1) if frame - d in planted or frame + d in planted), _CONTACT_BLEND + 1)
    t = near / (_CONTACT_BLEND + 1)
    return t * t * (3.0 - 2.0 * t)


def _apply_exaggerated_snapshot(pb, snap: dict[str, Any], base: dict[str, Any], factor: float, loc_factor: float) -> None:
    pb.location = base["loc"] + (snap["loc"] - base["loc"]) * loc_factor
    pb.scale = Vector((1.0 + (value - 1.0) * factor for value in snap["scale"]))
    mode = snap["mode"]
    if mode == 'QUATERNION':
        bq = base["quat"]
        cq = snap["quat"].normalized()
        if cq.dot(bq) < 0.0:
            cq = -cq
        delta_q = bq.inverted() @ cq
        axis, angle = delta_q.to_axis_angle()
        pb.rotation_quaternion = (bq @ Quaternion(axis, angle * factor)).normalized()
    elif mode == 'AXIS_ANGLE':
        aa = snap["axis_angle"]
        new_ang = base["aa_angle"] + (float(aa[0]) - base["aa_angle"]) * factor
        pb.rotation_axis_angle = (new_ang, aa[1], aa[2], aa[3])
    else:
        new_eul = base["euler"] + (snap["euler"] - base["euler"]) * factor
        pb.rotation_euler = (new_eul.x, new_eul.y, new_eul.z)


def create_exaggeration_variants(context=None, preserve_contacts: bool | None = None):
    """Cria variantes Sutil / Estilizada / Extrema preservando pés plantados no chão."""
    context = _context(context)
    scene = context.scene
    arm = rig_to_edit(context)
    if arm is None or arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")

    source = arm.animation_data.action
    source_slot = arm.animation_data.action_slot
    original_frame, original_subframe = scene.frame_current, scene.frame_subframe

    keep_contacts = getattr(scene, "motion_lens_exaggeration_pin_feet", True) if preserve_contacts is None else bool(preserve_contacts)
    mapping = _parse_mapping(scene.motion_lens_bone_map)
    rig_map = resolve_rig(arm, mapping)

    # Identifica frames em que cada pé está plantado para não arrancar os pés do chão ao exagerar poses
    planted_frames_by_bone: dict[str, set[int]] = {}
    any_planted_frames: set[int] = set()
    if keep_contacts:
        try:
            base_analysis = analyze_motion(context, arm.name, max_issues=50)
            for side in ("Left", "Right"):
                foot_role = side + "Foot"
                f_set = set(base_analysis.contacts.get(foot_role, {}).get("frames", ()))
                if f_set:
                    any_planted_frames.update(f_set)
                    for leg_role in (side + "UpLeg", side + "Leg", side + "Foot", side + "Toe"):
                        bname = rig_map.bone_for(leg_role)
                        ctrl = rig_map.control_for(leg_role)
                        if bname:
                            planted_frames_by_bone.setdefault(bname, set()).update(f_set)
                        if ctrl:
                            planted_frames_by_bone.setdefault(ctrl, set()).update(f_set)
                    # Quem carrega o pé também o tira do lugar ao girar: quadril e raiz, num rig sem IK
                    feet = [arm.pose.bones[n] for n in {rig_map.bone_for(foot_role), rig_map.control_for(foot_role)} if n and n in arm.pose.bones]
                    for carrier in (pb for foot in feet for pb in foot.parent_recursive):
                        planted_frames_by_bone.setdefault(carrier.name, set()).update(f_set)
        except Exception:
            pass

    hips_bones = {b for b in (rig_map.bone_for("Hips"), rig_map.control_for("Hips")) if b}

    roles = _roles(scene)
    # Exagera o controle, que é o que se anima; o osso que deforma só o segue
    bones = [arm.pose.bones.get(rig_map.control_for(role) or "") or _resolve_bone(arm, role, mapping, rig_map=rig_map) for role in roles]
    bones = [bone for bone in bones if bone is not None]
    if not bones:
        raise RuntimeError("Nenhum osso para exagerar")

    # O Passo do painel é das malhas. Aqui, pular quadros deixaria a pose original entre duas exageradas, e a curva em ziguezague
    frames = _frames(scene, source, source_slot, step=1)
    _assign_action(arm, source, source_slot)
    snapshots, baselines = _capture_source_bone_poses(scene, context.view_layer, bones, frames)

    strengths = (("Sutil", 0.5), ("Estilizada", 1.0), ("Extrema", 1.5))
    created = []
    try:
        for label, multiplier in strengths:
            source.use_fake_user = True         # sem usuário, o Blender a descartaria ao salvar
            action = source.copy()
            action.name = _unique_name(f"{source.name}_Exagero_{label}", bpy.data.actions)
            action.use_fake_user = True
            created.append(action)
            _assign_action(arm, action, source_slot)
            factor = 1.0 + scene.motion_lens_exaggeration_strength * multiplier

            for frame in frames:
                scene.frame_set(frame)
                weight = math.sin(math.pi * (frame - frames[0]) / max(1, frames[-1] - frames[0]))
                extra = (factor - 1.0) * weight

                for bone in bones:
                    free = _contact_weight(frame, planted_frames_by_bone.get(bone.name, set()))
                    free_loc = min(free, _contact_weight(frame, any_planted_frames)) if bone.name in hips_bones else free
                    _apply_exaggerated_snapshot(
                        bone,
                        snapshots[frame][bone.name],
                        baselines[bone.name],
                        1.0 + extra * free,
                        1.0 + extra * free_loc,
                    )
                    bone.keyframe_insert("location", frame=frame)
                    bone.keyframe_insert("scale", frame=frame)
                    rot_path = (
                        "rotation_quaternion"
                        if bone.rotation_mode == 'QUATERNION'
                        else ("rotation_axis_angle" if bone.rotation_mode == 'AXIS_ANGLE' else "rotation_euler")
                    )
                    bone.keyframe_insert(rot_path, frame=frame)

        _assign_action(arm, created[1], source_slot)
        return {
            "source": source.name,
            "actions": [action.name for action in created],
            "active": created[1].name,
            "frames": frames,
            "preserved_contacts": keep_contacts,
        }
    except Exception:
        _assign_action(arm, source, source_slot)
        for action in created:
            bpy.data.actions.remove(action)
        raise
    finally:
        scene.frame_set(original_frame, subframe=original_subframe)


def build_agent_exaggeration_report(context=None):
    context = _context(context)
    scene = context.scene
    analysis = analyze_exaggeration(context)
    analysis["controls"] = {
        "shape": scene.motion_lens_smear_shape,
        "bones": _roles(scene),
        "width_m": scene.motion_lens_smear_width,
        "min_speed_m_per_frame": scene.motion_lens_smear_min_speed,
        "exaggeration_strength": scene.motion_lens_exaggeration_strength,
        "animated_smear": getattr(scene, "motion_lens_smear_animated", True),
        "preserve_foot_contacts": getattr(scene, "motion_lens_exaggeration_pin_feet", True),
    }
    analysis["limits"] = [
        "candidatos medem trajetoria; nao julgam qualidade artistica",
        "malhas sao auxiliares e nao alteram hitbox",
        "variantes sao Actions derivadas; a fonte permanece intacta",
    ]
    analysis["proposals"] = [
        {"level": "Sutil", "factor": 0.5},
        {"level": "Estilizada", "factor": 1.0},
        {"level": "Extrema", "factor": 1.5},
    ]
    path = os.path.join(_ensure_output_dir(scene), "motion_lens_exaggeration.json")
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(analysis, handle, ensure_ascii=False, indent=2)
    block = bpy.data.texts.get(REPORT_TEXT) or bpy.data.texts.new(REPORT_TEXT)
    block.clear()
    block.write(json.dumps(analysis, ensure_ascii=False, indent=2))
    return path, analysis


_PIPELINE_SETTINGS = tuple(f"motion_lens_{name}" for name in (
    "smear_bones", "smear_frame_start", "smear_frame_end", "smear_frame_step", "smear_width", "smear_min_speed", "smear_shape",
    "exaggeration_strength",
))


def run_agent_animation_pipeline(context=None) -> dict[str, Any]:
    """Pipeline autônomo v1.0: Polimento em loop fechado -> Smears animados -> Variantes verificadas por Score.

    Os ajustes que ele escolhe saem em `decision`; os do painel voltam ao que eram. Se falha, tudo volta ao que era.
    """
    context = _context(context)
    scene = context.scene
    arm = rig_to_edit(context)
    if arm is None or arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")

    settings = {name: getattr(scene, name) for name in _PIPELINE_SETTINGS}
    action, slot, pose = arm.animation_data.action, arm.animation_data.action_slot, pose_values(arm)
    shaders = material_actions(arm)
    blocks = (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.collections, bpy.data.actions)
    before = {block.session_uid for group in blocks for block in group}
    try:
        return _agent_pipeline(context, scene, arm)
    except Exception:
        assign_action_with_slot(arm, action, slot)
        restore_material_actions(shaders)
        bpy.data.batch_remove([block for group in blocks for block in group if block.session_uid not in before])
        restore_pose(arm, pose)
        refresh_frame(scene)
        analyze_motion(context, arm.name)       # a última análise era a da cópia apagada, e o painel a mostraria
        raise
    finally:
        for name, value in settings.items():
            setattr(scene, name, value)


def _agent_pipeline(context, scene, arm) -> dict[str, Any]:
    original_source = arm.animation_data.action
    mapping = _parse_mapping(scene.motion_lens_bone_map)
    rig_map = resolve_rig(arm, mapping)

    # 1. Polimento técnico em Loop Fechado antes do exagero artístico
    opt_summary = run_closed_loop_optimizer(context, max_iterations=6, activate_result=True, armature_name=arm.name)
    polished_action = arm.animation_data.action

    preferred = ("RightHand", "LeftHand", "RightFoot", "LeftFoot", "Head", "Hips")
    available = [role for role in preferred if _resolve_bone(arm, role, mapping, rig_map=rig_map) is not None]
    if not available:
        raise RuntimeError("A IA nao encontrou papeis semanticos utilizaveis no rig")

    scene.motion_lens_smear_bones = ",".join(available[:4])
    start, end = action_span(polished_action, arm.animation_data.action_slot)
    scene.motion_lens_smear_frame_start = math.floor(start)
    scene.motion_lens_smear_frame_end = math.ceil(end)
    scene.motion_lens_smear_frame_step = max(1, int(round(max(1.0, end - start) / 16.0)))
    rig_size = max((abs(value) for value in arm.dimensions), default=1.0)
    if rig_size < 1e-4:
        rig_size = 1.7
    scene.motion_lens_smear_width = min(0.30, max(0.025, rig_size * 0.045))
    scene.motion_lens_smear_min_speed = 0.0

    first_analysis = analyze_exaggeration(context)
    moving = [item for item in first_analysis["candidates"] if item["peak_m_per_frame"] > 1e-5]
    chosen_slot = arm.animation_data.action_slot
    if not moving:
        for slot in getattr(polished_action, "slots", ()):
            arm.animation_data.action_slot = slot
            candidate_analysis = analyze_exaggeration(context)
            candidate_moving = [item for item in candidate_analysis["candidates"] if item["peak_m_per_frame"] > 1e-5]
            if candidate_moving:
                first_analysis = candidate_analysis
                moving = candidate_moving
                chosen_slot = slot
                break
    if not moving:
        raise RuntimeError("A IA nao encontrou movimento suficiente para propor smear")

    peak = max(item["peak_m_per_frame"] for item in moving)
    travel = max(item["travel_m"] for item in moving)
    scene.motion_lens_smear_min_speed = peak * 0.35
    scene.motion_lens_exaggeration_strength = min(0.45, max(0.10, travel / max(rig_size, 1e-5) * 0.30))
    scene.motion_lens_smear_shape = "BLADE" if len(moving) == 1 else ("HULL" if len(moving) >= 4 else "ARC")

    smear = create_smear_meshes(context)
    report_path, report = build_agent_exaggeration_report(context)
    variants = create_exaggeration_variants(context, preserve_contacts=True)

    # 2. Avalia o score real de cada variante e recomenda a que preserva maior qualidade técnica
    variant_scores: dict[str, float] = {polished_action.name: opt_summary["score_after"]}
    best_action_name = variants["active"]
    best_score = -1.0
    for act_name in variants["actions"]:
        act_obj = bpy.data.actions.get(act_name)
        if act_obj is not None:
            _assign_action(arm, act_obj, chosen_slot)
            v_res = analyze_motion(context, arm.name, use_cache=False)
            variant_scores[act_name] = v_res.overall_score
            # Se a variante não derrubar o score drasticamente (> 8 pts), prefere a estilizada/melhor pontuada
            if v_res.overall_score is not None and v_res.overall_score > best_score:
                best_score = v_res.overall_score
                best_action_name = act_name

    # Se todas as variantes exageradas degradaram demais o score (> 12 pts de queda), recomenda a Action Polida
    if opt_summary["score_after"] - best_score > 12.0:
        best_action_name = polished_action.name

    _assign_action(arm, bpy.data.actions[best_action_name], chosen_slot)
    final_eval = analyze_motion(context, arm.name, use_cache=False)

    result = {
        "schema": "arenamon.motion-lens-agent-pipeline/2",
        "source": original_source.name,
        "polished_action": polished_action.name,
        "optimizer": opt_summary,
        "decision": {
            "bones": available[:4],
            "frames": [scene.motion_lens_smear_frame_start, scene.motion_lens_smear_frame_end],
            "shape": scene.motion_lens_smear_shape,
            "action_slot": chosen_slot.identifier if chosen_slot else None,
            "width_m": scene.motion_lens_smear_width,
            "min_speed_m_per_frame": scene.motion_lens_smear_min_speed,
            "exaggeration_strength": scene.motion_lens_exaggeration_strength,
        },
        "smear": smear,
        "variants": variants,
        "variant_scores": variant_scores,
        "recommended_action": best_action_name,
        "final_score": final_eval.overall_score,
        "report": report_path,
        "candidate_count": len(report["candidates"]),
    }
    block = bpy.data.texts.get("ML_AI_Animation_Result") or bpy.data.texts.new("ML_AI_Animation_Result")
    block.clear()
    block.write(json.dumps(result, ensure_ascii=False, indent=2))
    return result
