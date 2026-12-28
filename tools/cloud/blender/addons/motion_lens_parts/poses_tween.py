"""Extração de poses JSON, criação de breakdowns em arco e aplicação/blend de poses (Blender 5.x)."""
from __future__ import annotations

import json
import os
import re
from typing import Any

import bpy
from mathutils import Quaternion, Vector
import numpy as np

from .common import _restore_frame
from .fixes.action_utils import (
    assign_action_with_slot,
    clone_active_action,
    get_bone_fcurves,
    quat_side,
    refresh_frame,
    rewrite_window,
    unique_action_name,
    without_modifiers,
)
from .rhythm_math import arc_breakdown_vector, slerp_quat
from .sampler import action_span, iter_action_fcurves


POSES_SCHEMA = "motion-lens.poses/1"
_TRANSFORM_PATHS = ("location", "rotation_quaternion", "rotation_euler", "rotation_axis_angle", "scale")

_MIRROR_SUFFIX_RE = re.compile(r"^(.*?)([._])([LlRr])$")
_MIRROR_SIDE_RE = re.compile(r"(^|[:._-])(Left|Right|left|right)(?=[A-Z0-9_.:-]|$)")


def _require_obj(obj) -> Any:
    if obj is None:
        raise RuntimeError("Nenhum objeto valido informado")
    ad = getattr(obj, "animation_data", None)
    if ad is not None and getattr(ad, "use_tweak_mode", False):
        raise RuntimeError(
            f"'{obj.name}' esta em NLA Tweak Mode: saia da edicao da faixa antes de editar poses"
        )
    return obj


def _mirror_bone_name(name: str) -> str:
    """Troca identificadores esquerda/direita (.L/.R, _L/_R, Left/Right) mantendo o restante do nome."""
    if name == "__object__":
        return name
    m = _MIRROR_SUFFIX_RE.match(name)
    if m:
        prefix, sep, side = m.groups()
        flipped = {"L": "R", "R": "L", "l": "r", "r": "l"}[side]
        return f"{prefix}{sep}{flipped}"

    def _swap(match: re.Match[str]) -> str:
        lead, token = match.group(1), match.group(2)
        swapped = {"Left": "Right", "Right": "Left", "left": "right", "right": "left"}[token]
        return f"{lead}{swapped}"

    return _MIRROR_SIDE_RE.sub(_swap, name, count=1)


def _mirror_pose_values(
    loc: np.ndarray,
    quat: np.ndarray,
    scale: np.ndarray,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Espelha localização e quatérnio (w, x, y, z) no plano sagital X=0."""
    m_loc = np.array([-float(loc[0]), float(loc[1]), float(loc[2])], dtype=np.float64)
    m_quat = np.array([float(quat[0]), float(quat[1]), -float(quat[2]), -float(quat[3])], dtype=np.float64)
    norm = float(np.linalg.norm(m_quat))
    if norm > 1e-12:
        m_quat /= norm
    else:
        m_quat = np.array([1.0, 0.0, 0.0, 0.0], dtype=np.float64)
    m_scale = np.array([float(scale[0]), float(scale[1]), float(scale[2])], dtype=np.float64)
    return m_loc, m_quat, m_scale


def _holder_to_quat(holder) -> Quaternion:
    mode = getattr(holder, "rotation_mode", "XYZ")
    if mode == "QUATERNION":
        q = holder.rotation_quaternion.copy()
    elif mode == "AXIS_ANGLE":
        aa = holder.rotation_axis_angle
        axis = Vector((float(aa[1]), float(aa[2]), float(aa[3])))
        q = Quaternion(axis, float(aa[0])) if axis.length > 1e-8 else Quaternion((1.0, 0.0, 0.0, 0.0))
    else:
        q = holder.rotation_euler.to_quaternion()
    q.normalize()
    return q


def _holder_to_quat_np(holder) -> np.ndarray:
    q = _holder_to_quat(holder)
    return np.array([float(q.w), float(q.x), float(q.y), float(q.z)], dtype=np.float64)


def _rotation_prop_name(holder) -> str:
    mode = getattr(holder, "rotation_mode", "XYZ")
    if mode == "QUATERNION":
        return "rotation_quaternion"
    if mode == "AXIS_ANGLE":
        return "rotation_axis_angle"
    return "rotation_euler"


def _quat_np_to_holder_values(holder, quat_np: np.ndarray) -> tuple[str, tuple[float, ...]]:
    q = Quaternion((float(quat_np[0]), float(quat_np[1]), float(quat_np[2]), float(quat_np[3])))
    q.normalize()
    mode = getattr(holder, "rotation_mode", "XYZ")
    if mode == "QUATERNION":
        return "rotation_quaternion", (float(q.w), float(q.x), float(q.y), float(q.z))
    if mode == "AXIS_ANGLE":
        axis, angle = q.to_axis_angle()
        return "rotation_axis_angle", (float(angle), float(axis.x), float(axis.y), float(axis.z))
    eul = q.to_euler(mode, holder.rotation_euler)
    return "rotation_euler", (float(eul.x), float(eul.y), float(eul.z))


def _read_holder_snapshot(holder, world_pos: Vector) -> dict[str, Any]:
    q = _holder_to_quat(holder)
    return {
        "location": [float(v) for v in holder.location],
        "rotation_quaternion": [float(q.w), float(q.x), float(q.y), float(q.z)],
        "rotation_mode": str(holder.rotation_mode),
        "scale": [float(v) for v in holder.scale],
        "world_pos": [float(world_pos.x), float(world_pos.y), float(world_pos.z)],
    }


def _collect_object_fcurves(action, prop_filter: str | None = None, slot=None) -> list[Any]:
    out = []
    for fc in iter_action_fcurves(action, slot):
        dp = getattr(fc, "data_path", "")
        if dp not in _TRANSFORM_PATHS:
            continue
        if prop_filter is None or dp == prop_filter:
            out.append(fc)
    return out


def _channel_fcurves(action, obj, bname: str, prop_name: str, slot=None) -> list[Any]:
    if obj.type == "ARMATURE" and bname != "__object__":
        curves = get_bone_fcurves(action, bname, prop_filter=prop_name, slot=slot)
    else:
        curves = _collect_object_fcurves(action, prop_filter=prop_name, slot=slot)
    return sorted(curves, key=lambda fc: int(getattr(fc, "array_index", 0)))


def _write_channel_keys(
    action,
    obj,
    holder,
    bname: str,
    slot,
    target_frame: int,
    new_loc: np.ndarray,
    new_quat: np.ndarray,
    new_scale: np.ndarray,
    write_loc: bool,
    write_scale: bool,
    ref_frame: int | None = None,
) -> None:
    """Grava chaves em `target_frame` usando `rewrite_window` em curvas existentes ou `keyframe_insert` nas novas."""
    loc_tuple = (float(new_loc[0]), float(new_loc[1]), float(new_loc[2]))
    scale_tuple = (float(new_scale[0]), float(new_scale[1]), float(new_scale[2]))

    if write_loc:
        holder.location = loc_tuple
        loc_curves = _channel_fcurves(action, obj, bname, "location", slot=slot)
        if len(loc_curves) == 3:
            for fc in loc_curves:
                rewrite_window(fc, {target_frame: loc_tuple[int(fc.array_index)]})
        else:
            holder.keyframe_insert("location", frame=target_frame)

    rot_prop, rot_vals = _quat_np_to_holder_values(holder, new_quat)
    if rot_prop == "rotation_quaternion":
        q_curves = _channel_fcurves(action, obj, bname, "rotation_quaternion", slot=slot)
        if len(q_curves) == 4:
            q_path = q_curves[0].data_path
            if ref_frame is not None:
                # Mantém sinal contínuo com o hemisfério da curva de referência
                side = quat_side(q_curves, q_path, ref_frame, target_frame)
                q_ref = np.array([fc.evaluate(ref_frame) for fc in q_curves], dtype=np.float64) * side
                if float(np.dot(np.asarray(rot_vals, dtype=np.float64), q_ref)) < 0.0:
                    rot_vals = tuple(-v for v in rot_vals)
            holder.rotation_quaternion = rot_vals
            for fc in q_curves:
                rewrite_window(fc, {target_frame: rot_vals[int(fc.array_index)]})
        else:
            holder.rotation_quaternion = rot_vals
            holder.keyframe_insert("rotation_quaternion", frame=target_frame)
    elif rot_prop == "rotation_axis_angle":
        holder.rotation_axis_angle = rot_vals
        aa_curves = _channel_fcurves(action, obj, bname, "rotation_axis_angle", slot=slot)
        if len(aa_curves) == 4:
            for fc in aa_curves:
                rewrite_window(fc, {target_frame: rot_vals[int(fc.array_index)]})
        else:
            holder.keyframe_insert("rotation_axis_angle", frame=target_frame)
    else:
        holder.rotation_euler = rot_vals
        eul_curves = _channel_fcurves(action, obj, bname, "rotation_euler", slot=slot)
        if len(eul_curves) == 3:
            for fc in eul_curves:
                rewrite_window(fc, {target_frame: rot_vals[int(fc.array_index)]})
        else:
            holder.keyframe_insert("rotation_euler", frame=target_frame)

    if write_scale:
        holder.scale = scale_tuple
        scale_curves = _channel_fcurves(action, obj, bname, "scale", slot=slot)
        if len(scale_curves) == 3:
            for fc in scale_curves:
                rewrite_window(fc, {target_frame: scale_tuple[int(fc.array_index)]})
        else:
            holder.keyframe_insert("scale", frame=target_frame)


def extract_poses(
    context,
    obj,
    frames: list[int] | None = None,
    action=None,
    out_path: str = "",
) -> dict[str, Any]:
    """Extrai poses normalizadas (`motion-lens.poses/1`) para Armature ou Objeto sem alterar a Action."""
    context = context or bpy.context
    scene = context.scene
    _require_obj(obj)

    ad = getattr(obj, "animation_data", None)
    orig_action = ad.action if ad is not None else None
    orig_slot = getattr(ad, "action_slot", None) if ad is not None else None

    if isinstance(action, str):
        found = bpy.data.actions.get(action)
        if found is None:
            raise RuntimeError(f"Action '{action}' nao encontrada")
        action = found
    if action is None:
        action = orig_action

    slot = orig_slot if (action is not None and action == orig_action) else None
    swapped_action = action is not None and action != orig_action
    if swapped_action:
        slot = assign_action_with_slot(obj, action)

    try:
        if frames is not None:
            target_frames = sorted({int(f) for f in frames})
        else:
            keyed = sorted({
                int(round(kp.co.x))
                for fc in iter_action_fcurves(action, slot)
                for kp in fc.keyframe_points
            })
            if keyed:
                target_frames = keyed
            else:
                if action is not None:
                    s0, s1 = action_span(action, slot)
                    f0, f1 = int(round(s0)), int(round(s1))
                    if f1 <= f0:
                        f0, f1 = int(scene.frame_start), int(scene.frame_end)
                else:
                    f0, f1 = int(scene.frame_start), int(scene.frame_end)
                if f1 < f0:
                    f1 = f0
                count = min(12, max(1, f1 - f0 + 1))
                if count == 1:
                    target_frames = [f0]
                else:
                    target_frames = sorted({
                        int(round(f0 + i * (f1 - f0) / (count - 1)))
                        for i in range(count)
                    })

        poses_entries: list[dict[str, Any]] = []
        with _restore_frame(scene):
            for f in target_frames:
                scene.frame_set(int(f))
                depsgraph = context.evaluated_depsgraph_get()
                ev_obj = obj.evaluated_get(depsgraph)
                mw = ev_obj.matrix_world

                bones_map: dict[str, dict[str, Any]] = {}
                if obj.type == "ARMATURE" and ev_obj.pose is not None:
                    for pb in ev_obj.pose.bones:
                        bones_map[pb.name] = _read_holder_snapshot(pb, mw @ pb.head)
                else:
                    bones_map["__object__"] = _read_holder_snapshot(ev_obj, mw.translation)

                poses_entries.append({
                    "frame": int(f),
                    "bones": bones_map,
                })
    finally:
        if swapped_action:
            assign_action_with_slot(obj, orig_action, preferred_slot=orig_slot)

    fps = float(scene.render.fps) / max(float(scene.render.fps_base), 1e-8)
    payload: dict[str, Any] = {
        "schema": POSES_SCHEMA,
        "object": obj.name,
        "object_type": obj.type,
        "action": action.name if action is not None else None,
        "fps": round(fps, 6),
        "frames": target_frames,
        "poses": poses_entries,
    }

    if out_path:
        abs_path = bpy.path.abspath(out_path) if out_path.startswith("//") else os.path.abspath(out_path)
        parent_dir = os.path.dirname(abs_path)
        if parent_dir:
            os.makedirs(parent_dir, exist_ok=True)
        with open(abs_path, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, indent=2)
        return {**payload, "out_path": abs_path}

    return payload


def create_breakdown(
    context,
    obj,
    frame_a: int,
    frame_b: int,
    target_frame: int | None = None,
    bias: float = 0.5,
    overshoot: float = 0.0,
    arc_height: float = 0.12,
    mirror: bool = False,
    bones: list[str] | None = None,
    create_derived: bool = True,
) -> dict[str, Any]:
    """Gera pose de breakdown com arco e overshoot entre `frame_a` e `frame_b` em Action derivada."""
    context = context or bpy.context
    scene = context.scene
    _require_obj(obj)

    f_a = int(frame_a)
    f_b = int(frame_b)
    t_frame = (f_a + f_b) // 2 if target_frame is None else int(target_frame)
    t_param = float(bias) + float(overshoot)

    if obj.animation_data is None:
        obj.animation_data_create()
    ad = obj.animation_data
    src_action_name = ad.action.name if ad.action is not None else None

    if ad.action is None:
        suffix = "breakdown" if create_derived else "anim"
        new_act = bpy.data.actions.new(name=unique_action_name(f"{obj.name}_{suffix}"))
        new_act.use_fake_user = True
        assign_action_with_slot(obj, new_act)
    elif create_derived:
        _, src_slot, cloned = clone_active_action(obj, suffix="breakdown")
        assign_action_with_slot(obj, cloned, src_slot)

    active_action = obj.animation_data.action
    active_slot = getattr(obj.animation_data, "action_slot", None)

    if obj.type == "ARMATURE" and obj.pose is not None:
        if bones is not None:
            target_bones = [b for b in bones if b in obj.pose.bones]
            if not target_bones:
                raise RuntimeError("Nenhum dos ossos informados existe na Armature")
        else:
            animated = [
                pb.name
                for pb in obj.pose.bones
                if get_bone_fcurves(active_action, pb.name, slot=active_slot)
            ]
            target_bones = animated or [pb.name for pb in obj.pose.bones]
    else:
        target_bones = ["__object__"]

    sample_bones = list(dict.fromkeys(
        target_bones + ([_mirror_bone_name(b) for b in target_bones] if mirror else [])
    ))
    all_curves = list(iter_action_fcurves(active_action, active_slot))

    modified_bones: list[str] = []
    with _restore_frame(scene), without_modifiers(all_curves):
        poses_by_frame: dict[int, dict[str, tuple[np.ndarray, np.ndarray, np.ndarray]]] = {}
        for f in (f_a, f_b):
            scene.frame_set(f)
            context.view_layer.update()
            snap: dict[str, tuple[np.ndarray, np.ndarray, np.ndarray]] = {}
            for bname in sample_bones:
                if obj.type == "ARMATURE" and bname != "__object__":
                    if bname not in obj.pose.bones:
                        continue
                    holder = obj.pose.bones[bname]
                else:
                    holder = obj
                snap[bname] = (
                    np.asarray(holder.location, dtype=np.float64).copy(),
                    _holder_to_quat_np(holder),
                    np.asarray(holder.scale, dtype=np.float64).copy(),
                )
            poses_by_frame[f] = snap

        # Calcula todas as poses antes de gravar chaves para evitar interferência entre ossos
        computed: list[tuple[str, np.ndarray, np.ndarray, np.ndarray, bool, bool]] = []
        for bname in target_bones:
            src_name = _mirror_bone_name(bname) if mirror else bname
            if src_name not in poses_by_frame[f_a] or src_name not in poses_by_frame[f_b]:
                if bname in poses_by_frame[f_a] and bname in poses_by_frame[f_b]:
                    src_name = bname
                else:
                    continue

            loc_a, quat_a, scale_a = poses_by_frame[f_a][src_name]
            loc_b, quat_b, scale_b = poses_by_frame[f_b][src_name]

            pivot_local: np.ndarray | None = None
            if obj.type == "ARMATURE" and src_name != "__object__":
                pb_src = obj.pose.bones.get(src_name)
                if pb_src is not None and pb_src.parent is not None:
                    p_local = pb_src.bone.matrix_local.inverted_safe() @ pb_src.parent.bone.head_local
                    if p_local.length > 1e-6:
                        pivot_local = np.array([p_local.x, p_local.y, p_local.z], dtype=np.float64)

            new_loc = arc_breakdown_vector(
                loc_a,
                loc_b,
                bias=bias,
                arc_height=arc_height,
                overshoot=overshoot,
                pivot=pivot_local,
            )
            new_quat = slerp_quat(quat_a, quat_b, t_param)
            if float(np.dot(new_quat, quat_a)) < 0.0 and abs(t_param) <= 1.25:
                new_quat = -new_quat
            new_scale = (1.0 - t_param) * scale_a + t_param * scale_b

            if mirror:
                new_loc, new_quat, new_scale = _mirror_pose_values(new_loc, new_quat, new_scale)

            has_loc_fc = bool(_channel_fcurves(active_action, obj, bname, "location", slot=active_slot))
            has_scale_fc = bool(_channel_fcurves(active_action, obj, bname, "scale", slot=active_slot))
            is_root_or_obj = (obj.type != "ARMATURE") or (obj.pose.bones[bname].parent is None)
            write_loc = has_loc_fc or is_root_or_obj or float(np.linalg.norm(new_loc)) > 1e-6
            write_scale = has_scale_fc or float(np.max(np.abs(new_scale - 1.0))) > 1e-6

            computed.append((bname, new_loc, new_quat, new_scale, write_loc, write_scale))

        scene.frame_set(t_frame)
        context.view_layer.update()
        for bname, new_loc, new_quat, new_scale, write_loc, write_scale in computed:
            holder = obj.pose.bones[bname] if (obj.type == "ARMATURE" and bname != "__object__") else obj
            _write_channel_keys(
                active_action,
                obj,
                holder,
                bname,
                active_slot,
                t_frame,
                new_loc,
                new_quat,
                new_scale,
                write_loc=write_loc,
                write_scale=write_scale,
                ref_frame=f_a,
            )
            modified_bones.append(bname)

    refresh_frame(scene)
    return {
        "object": obj.name,
        "active_action": active_action.name,
        "source_action": src_action_name,
        "frame_a": f_a,
        "frame_b": f_b,
        "target_frame": t_frame,
        "bias": float(bias),
        "overshoot": float(overshoot),
        "arc_height": float(arc_height),
        "mirror": bool(mirror),
        "modified_bones": modified_bones,
    }


def _resolve_pose_entry(pose_data: dict[str, Any], pose_frame: int | None) -> tuple[int | None, dict[str, Any]]:
    if not isinstance(pose_data, dict):
        raise RuntimeError("pose_data precisa ser um dicionario no schema motion-lens.poses/1")

    poses = pose_data.get("poses")
    if isinstance(poses, list):
        valid = [p for p in poses if isinstance(p, dict)]
        if not valid:
            raise RuntimeError("pose_data['poses'] esta vazio")
        if pose_frame is None:
            chosen = valid[0]
        else:
            pf = int(pose_frame)
            chosen = next((p for p in valid if p.get("frame") is not None and int(p["frame"]) == pf), None)
            if chosen is None:
                chosen = min(valid, key=lambda p: abs(int(p.get("frame", 0)) - pf))
        matched_f = int(chosen["frame"]) if chosen.get("frame") is not None else None
        return matched_f, chosen.get("bones", chosen)

    if isinstance(poses, dict) and poses:
        keys = list(poses.keys())
        if pose_frame is None:
            chosen_key = sorted(keys, key=lambda k: int(k) if str(k).lstrip("-").isdigit() else 0)[0]
        elif str(pose_frame) in poses:
            chosen_key = str(pose_frame)
        elif pose_frame in poses:
            chosen_key = pose_frame
        else:
            pf = int(pose_frame)
            numeric_keys = [k for k in keys if str(k).lstrip("-").isdigit()]
            chosen_key = min(numeric_keys, key=lambda k: abs(int(k) - pf)) if numeric_keys else keys[0]
        entry = poses[chosen_key]
        matched_f = int(chosen_key) if str(chosen_key).lstrip("-").isdigit() else None
        bones_dict = entry.get("bones", entry) if isinstance(entry, dict) else {}
        return matched_f, bones_dict

    if isinstance(pose_data.get("bones"), dict):
        return (int(pose_frame) if pose_frame is not None else None), pose_data["bones"]

    raise RuntimeError("Formato de pose_data invalido: esperado schema motion-lens.poses/1")


def apply_pose(
    context,
    obj,
    pose_data: dict[str, Any],
    pose_frame: int | None = None,
    target_frame: int | None = None,
    blend: float = 1.0,
    mirror: bool = False,
    bones: list[str] | None = None,
    create_derived: bool = True,
) -> dict[str, Any]:
    """Aplica ou mistura uma pose salva (`motion-lens.poses/1`) em `target_frame` usando SLERP e lerp."""
    context = context or bpy.context
    scene = context.scene
    _require_obj(obj)

    if isinstance(pose_data, str):
        abs_path = bpy.path.abspath(pose_data) if pose_data.startswith("//") else os.path.abspath(pose_data)
        with open(abs_path, "r", encoding="utf-8") as handle:
            pose_data = json.load(handle)

    matched_frame, pose_bones = _resolve_pose_entry(pose_data, pose_frame)
    t_frame = int(scene.frame_current) if target_frame is None else int(target_frame)
    t_blend = float(blend)

    if obj.animation_data is None:
        obj.animation_data_create()
    ad = obj.animation_data
    src_action_name = ad.action.name if ad.action is not None else None

    if ad.action is None:
        suffix = "pose" if create_derived else "anim"
        new_act = bpy.data.actions.new(name=unique_action_name(f"{obj.name}_{suffix}"))
        new_act.use_fake_user = True
        assign_action_with_slot(obj, new_act)
    elif create_derived:
        _, src_slot, cloned = clone_active_action(obj, suffix="pose")
        assign_action_with_slot(obj, cloned, src_slot)

    active_action = obj.animation_data.action
    active_slot = getattr(obj.animation_data, "action_slot", None)

    if obj.type == "ARMATURE" and obj.pose is not None:
        if bones is not None:
            target_bones = [b for b in bones if b in obj.pose.bones]
            if not target_bones:
                raise RuntimeError("Nenhum dos ossos informados existe na Armature")
        else:
            target_bones = [
                pb.name
                for pb in obj.pose.bones
                if (_mirror_bone_name(pb.name) if mirror else pb.name) in pose_bones or pb.name in pose_bones
            ]
    else:
        target_bones = ["__object__"] if "__object__" in pose_bones else []

    all_curves = list(iter_action_fcurves(active_action, active_slot))
    modified_bones: list[str] = []

    with _restore_frame(scene), without_modifiers(all_curves):
        scene.frame_set(t_frame)
        context.view_layer.update()

        planned: list[tuple[str, np.ndarray, np.ndarray, np.ndarray, bool, bool]] = []
        for bname in target_bones:
            src_name = _mirror_bone_name(bname) if mirror else bname
            saved_entry = pose_bones.get(src_name)
            if saved_entry is None:
                continue

            saved_loc = np.asarray(saved_entry.get("location", (0.0, 0.0, 0.0)), dtype=np.float64)
            saved_quat = np.asarray(saved_entry.get("rotation_quaternion", (1.0, 0.0, 0.0, 0.0)), dtype=np.float64)
            saved_scale = np.asarray(saved_entry.get("scale", (1.0, 1.0, 1.0)), dtype=np.float64)
            if mirror:
                saved_loc, saved_quat, saved_scale = _mirror_pose_values(saved_loc, saved_quat, saved_scale)

            holder = obj.pose.bones[bname] if (obj.type == "ARMATURE" and bname != "__object__") else obj
            cur_loc = np.asarray(holder.location, dtype=np.float64)
            cur_quat = _holder_to_quat_np(holder)
            cur_scale = np.asarray(holder.scale, dtype=np.float64)

            new_loc = (1.0 - t_blend) * cur_loc + t_blend * saved_loc
            new_quat = slerp_quat(cur_quat, saved_quat, t_blend)
            new_scale = (1.0 - t_blend) * cur_scale + t_blend * saved_scale

            has_loc_fc = bool(_channel_fcurves(active_action, obj, bname, "location", slot=active_slot))
            has_scale_fc = bool(_channel_fcurves(active_action, obj, bname, "scale", slot=active_slot))
            is_root_or_obj = (obj.type != "ARMATURE") or (obj.pose.bones[bname].parent is None)
            write_loc = has_loc_fc or is_root_or_obj or float(np.linalg.norm(new_loc)) > 1e-6
            write_scale = has_scale_fc or float(np.max(np.abs(new_scale - 1.0))) > 1e-6

            planned.append((bname, new_loc, new_quat, new_scale, write_loc, write_scale))

        for bname, new_loc, new_quat, new_scale, write_loc, write_scale in planned:
            holder = obj.pose.bones[bname] if (obj.type == "ARMATURE" and bname != "__object__") else obj
            _write_channel_keys(
                active_action,
                obj,
                holder,
                bname,
                active_slot,
                t_frame,
                new_loc,
                new_quat,
                new_scale,
                write_loc=write_loc,
                write_scale=write_scale,
                ref_frame=t_frame if t_blend <= 1.0 else None,
            )
            modified_bones.append(bname)

    refresh_frame(scene)
    return {
        "object": obj.name,
        "active_action": active_action.name,
        "source_action": src_action_name,
        "pose_frame": matched_frame,
        "target_frame": t_frame,
        "blend": t_blend,
        "mirror": bool(mirror),
        "modified_bones": modified_bones,
    }


__all__ = [
    "POSES_SCHEMA",
    "apply_pose",
    "create_breakdown",
    "extract_poses",
]
