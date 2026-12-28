"""Pontes Blender para os módulos Motion Lens 2.0: balística, mola secundária, batidas de áudio e antecipação do olhar."""
from __future__ import annotations

import json
import math
import os
from typing import Any

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector
import numpy as np

from . import analysis, audio_beats, ballistics, rig_resolver, secondary_spring
from .common import _context
from .fixes.action_utils import (
    assign_action_with_slot,
    clone_active_action,
    get_bone_fcurves,
    refresh_frame,
    rewrite_window,
    unique_action_name,
    without_modifiers,
)
from .sampler import _restore_frame, action_span, iter_action_fcurves


def _scene_fps(scene) -> float:
    return float(scene.render.fps) / max(float(scene.render.fps_base), 1e-8)


def _resolve_abspath(path: str) -> str:
    return bpy.path.abspath(path) if path.startswith("//") else path


def _action_frame_range(context, obj) -> tuple[int, int]:
    scene = context.scene
    ad = getattr(obj, "animation_data", None)
    if ad is not None and ad.action is not None:
        a_start, a_end = (int(round(x)) for x in action_span(ad.action, getattr(ad, "action_slot", None)))
        if a_end >= a_start:
            return a_start, a_end
    return int(scene.frame_start), int(scene.frame_end)


def _orthonormal_rot_mat(mat) -> np.ndarray:
    """Extrai matriz de rotação 3x3 ortonormalizada sem escala ou cisalhamento."""
    q = mat.to_quaternion().normalized()
    return np.asarray(q.to_matrix(), dtype=np.float64)


def _ensure_bone_fcurve(action, obj, bone_name: str, prop: str, index: int, slot=None):
    existing = [fc for fc in get_bone_fcurves(action, bone_name, prop_filter=prop, slot=slot) if int(fc.array_index) == index]
    if existing:
        return existing[0]
    esc = bpy.utils.escape_identifier(bone_name)
    return action.fcurve_ensure_for_datablock(obj, f'pose.bones["{esc}"].{prop}', index=index)


def _write_dense_curve(fc, frames: list[int], values: list[float]) -> None:
    fc.keyframe_points.clear()
    for f, v in zip(frames, values):
        kp = fc.keyframe_points.insert(float(f), float(v), options={"FAST"})
        kp.interpolation = "BEZIER"
        kp.handle_left_type = "AUTO_CLAMPED"
        kp.handle_right_type = "AUTO_CLAMPED"
    fc.update()


def audit_ballistics_blender(
    context,
    target_name: str = "",
    gravity: float = 9.81,
    ground_z: float | None = None,
    plan_out: str = "",
) -> dict[str, Any]:
    """Audita parábolas balísticas (gravidade efetiva, simetria de voo, pouso) e opcionalmente exporta plano de squash."""
    context = _context(context)
    anal_res = analysis.analyze_motion(context, target_name or None, use_cache=False)

    frames = list(anal_res.frames)
    n = len(frames)
    pos_dict = anal_res.positions

    # Escolhe posição do centro de massa: Hips -> Spine -> Chest -> objeto/primeira entrada
    com_key = next(
        (k for k in ("Hips", "Spine", "Chest", anal_res.armature) if k in pos_dict and len(pos_dict[k]) == n),
        None,
    )
    if com_key is None and pos_dict:
        com_key = next((k for k, v in pos_dict.items() if len(v) == n), None)

    if com_key is not None:
        com_pos = np.array([(float(p.x), float(p.y), float(p.z)) for p in pos_dict[com_key]], dtype=float)
    elif anal_res.center_of_mass and len(anal_res.center_of_mass) == n:
        com_pos = np.array([(float(p.x), float(p.y), float(p.z)) for p in anal_res.center_of_mass], dtype=float)
    else:
        raise RuntimeError(f"Nao foi possivel obter trajeto de Hips ou objeto para '{anal_res.armature}'")

    foot_keys = [k for k in ("LeftFoot", "RightFoot") if k in pos_dict and len(pos_dict[k]) == n]
    foot_min_z: np.ndarray | None = None
    if foot_keys:
        foot_z_list = [np.array([float(p.z) for p in pos_dict[k]], dtype=float) for k in foot_keys]
        foot_min_z = np.minimum.reduce(foot_z_list)

    body_scale = 1.0
    if "Head" in pos_dict and len(pos_dict["Head"]) == n:
        ref_key = foot_keys[0] if foot_keys else com_key
        if ref_key is not None:
            head_arr = np.array([(float(p.x), float(p.y), float(p.z)) for p in pos_dict["Head"]], dtype=float)
            ref_arr = np.array([(float(p.x), float(p.y), float(p.z)) for p in pos_dict[ref_key]], dtype=float)
            span = float(np.median(np.linalg.norm(head_arr - ref_arr, axis=-1)))
            if span > 0.15:
                body_scale = span if foot_keys else span * 1.8
    else:
        # Fallback por bounding box avaliada para objetos, props ou criaturas sem osso Head
        obj = bpy.data.objects.get(anal_res.armature)
        if obj is not None:
            meshes = [c for c in obj.children_recursive if c.type == "MESH"] if obj.type == "ARMATURE" else ([obj] if obj.type == "MESH" else [])
            candidates = meshes or [obj]
            z_vals: list[float] = []
            for cand in candidates:
                bb = getattr(cand, "bound_box", None)
                if bb:
                    mw = cand.matrix_world
                    z_vals.extend(float((mw @ Vector(corner)).z) for corner in bb)
            if z_vals:
                bbox_h = max(z_vals) - min(z_vals)
                if bbox_h > 1e-3:
                    body_scale = float(max(0.05, min(20.0, bbox_h / 1.72)))

    if ground_z is not None:
        eff_ground_z = float(ground_z)
    elif foot_min_z is not None:
        eff_ground_z = float(np.min(foot_min_z))
    else:
        eff_ground_z = float(np.min(com_pos[:, 2]))

    start_frame = int(frames[0]) if frames else 1
    res = ballistics.analyze_ballistics(
        com_pos=com_pos,
        fps=float(anal_res.fps),
        ground_z=eff_ground_z,
        foot_min_z=foot_min_z,
        body_scale=body_scale,
        gravity=float(gravity),
        start_frame=start_frame,
    )
    res["alvo"] = anal_res.armature
    res["action"] = anal_res.action
    res["ground_z"] = round(eff_ground_z, 4)
    res["body_scale"] = round(body_scale, 4)
    if plan_out:
        out_abs = os.path.abspath(_resolve_abspath(plan_out))
        parent_dir = os.path.dirname(out_abs)
        if parent_dir:
            os.makedirs(parent_dir, exist_ok=True)
        plan_payload = {
            "alvo": anal_res.armature,
            "batidas": res["squash_beats"],
        }
        with open(out_abs, "w", encoding="utf-8") as handle:
            json.dump(plan_payload, handle, ensure_ascii=False, indent=2)
        res["plan_out"] = out_abs

    return res


def bake_secondary_spring(
    context,
    obj,
    bone_names: list[str],
    preset: str = "cauda_elastica",
    overrides: dict[str, Any] | None = None,
    loop: bool = False,
    max_energy_ratio: float = 0.85,
    use_layer: bool = False,
    layer_name: str = "spring",
    create_derived: bool = True,
) -> dict[str, Any]:
    """Simula mola secundária em cadeia de ossos e assa rotações locais em uma Action derivada (sem alterar a original)."""
    context = _context(context)
    scene = context.scene
    if obj is None or obj.type != "ARMATURE":
        raise RuntimeError("bake_secondary_spring requer uma Armature válida")
    if not bone_names:
        raise ValueError("bone_names nao pode ser vazio")
    for bname in bone_names:
        if bname not in obj.pose.bones or bname not in obj.data.bones:
            raise ValueError(f"Osso '{bname}' nao encontrado em '{obj.name}'")

    ad = getattr(obj, "animation_data", None)
    if ad is None or ad.action is None:
        raise RuntimeError(f"Armature '{obj.name}' precisa ter uma Action ativa")

    src_action = ad.action
    src_slot = getattr(ad, "action_slot", None)
    src_action.use_fake_user = True

    f_start, f_end = _action_frame_range(context, obj)
    frames = list(range(f_start, f_end + 1))
    n = len(frames)
    l_count = len(bone_names)
    fps = _scene_fps(scene)

    # Offsets de repouso da cadeia expressos no referencial do pai da raiz da cadeia
    root_rest_bone = obj.data.bones[bone_names[0]]
    parent_rest_mat = root_rest_bone.parent.matrix_local if root_rest_bone.parent is not None else Matrix.Identity(4)
    parent_rest_inv = parent_rest_mat.to_3x3().inverted_safe()

    rest_offsets = np.empty((l_count, 3), dtype=np.float64)
    for i, bname in enumerate(bone_names):
        db = obj.data.bones[bname]
        vec_arm = db.tail_local - db.head_local
        if vec_arm.length <= 1e-6:
            vec_arm = Vector((0.0, max(db.length, 0.05), 0.0))
        vec_parent = parent_rest_inv @ vec_arm
        rest_offsets[i] = (float(vec_parent.x), float(vec_parent.y), float(vec_parent.z))

    # Amostra trajetória mundial do pai/raiz da cadeia e matrizes locais de parentesco
    base_pos = np.empty((n, 3), dtype=np.float64)
    base_rot_mats = np.empty((n, 3, 3), dtype=np.float64)
    parent_world_mats: dict[str, list[Matrix]] = {bname: [] for bname in bone_names}

    with _restore_frame(scene):
        for t_idx, f in enumerate(frames):
            scene.frame_set(f)
            depsgraph = context.evaluated_depsgraph_get()
            ev_arm = obj.evaluated_get(depsgraph)
            mw = ev_arm.matrix_world
            pb0 = ev_arm.pose.bones[bone_names[0]]

            head_w = mw @ pb0.head
            base_pos[t_idx] = (float(head_w.x), float(head_w.y), float(head_w.z))
            if pb0.parent is not None:
                base_rot_mats[t_idx] = _orthonormal_rot_mat(mw @ pb0.parent.matrix)
            else:
                base_rot_mats[t_idx] = _orthonormal_rot_mat(mw)

            for bname in bone_names:
                pb = ev_arm.pose.bones[bname]
                p_mat = (mw @ pb.parent.matrix) if pb.parent is not None else mw
                parent_world_mats[bname].append(p_mat.copy())

    # Velocidade primária (máximo entre raiz e ponta em repouso) para evitar secundária dominar primária
    primary_speed: np.ndarray | None = None
    if n >= 2:
        root_vel = np.linalg.norm(np.diff(base_pos, axis=0, prepend=base_pos[:1]) * fps, axis=-1)
        rest_tip_world = base_pos + np.sum(np.einsum("nij,lj->nli", base_rot_mats, rest_offsets), axis=1)
        tip_vel = np.linalg.norm(np.diff(rest_tip_world, axis=0, prepend=rest_tip_world[:1]) * fps, axis=-1)
        cand_speed = np.maximum(root_vel, tip_vel)
        if float(np.max(cand_speed)) > 1e-3:
            primary_speed = cand_speed

    spring_res = secondary_spring.solve_spring_chain(
        base_pos=base_pos,
        base_rot_mats=base_rot_mats,
        rest_offsets=rest_offsets,
        fps=fps,
        preset=preset,
        overrides=overrides,
        loop=loop,
        max_energy_ratio=max_energy_ratio,
        primary_speed=primary_speed,
    )
    positions = spring_res["positions"]  # (N, L+1, 3)

    # Pré-calcula transformações estáticas pai->osso em repouso para converter direções mundiais em rotações locais
    parent_to_bone_rest: dict[str, Matrix] = {}
    for bname in bone_names:
        db = obj.data.bones[bname]
        if db.parent is not None:
            parent_to_bone_rest[bname] = db.parent.matrix_local.inverted_safe() @ db.matrix_local
        else:
            parent_to_bone_rest[bname] = db.matrix_local.copy()

    # Calcula quatérnios locais para cada elo e quadro respeitando a cinemática direta da cadeia
    bone_local_quats: dict[str, np.ndarray] = {bname: np.empty((n, 4), dtype=np.float64) for bname in bone_names}
    rest_y = np.array([0.0, 1.0, 0.0], dtype=np.float64)

    for t_idx in range(n):
        solved_world: dict[str, Matrix] = {}
        for i, bname in enumerate(bone_names):
            pb = obj.pose.bones[bname]
            if pb.parent is not None and pb.parent.name in solved_world:
                m_parent_w = solved_world[pb.parent.name]
            else:
                m_parent_w = parent_world_mats[bname][t_idx]

            # Referencial mundial do osso com rotação local identidade (mantém escala/posição de repouso)
            m_ref_w = m_parent_w @ parent_to_bone_rest[bname]
            sim_vec_w = positions[t_idx, i + 1] - positions[t_idx, i]
            sim_vec_local = m_ref_w.to_3x3().inverted_safe() @ Vector((float(sim_vec_w[0]), float(sim_vec_w[1]), float(sim_vec_w[2])))
            sim_np = np.array([float(sim_vec_local.x), float(sim_vec_local.y), float(sim_vec_local.z)], dtype=np.float64)

            q_arr = secondary_spring.direction_vectors_to_local_quats(rest_y, sim_np)
            if t_idx > 0 and float(np.dot(q_arr, bone_local_quats[bname][t_idx - 1])) < 0.0:
                q_arr = -q_arr
            bone_local_quats[bname][t_idx] = q_arr

            q_math = Quaternion((float(q_arr[0]), float(q_arr[1]), float(q_arr[2]), float(q_arr[3])))
            solved_world[bname] = m_ref_w @ q_math.to_matrix().to_4x4()

    # Cria Action derivada sem mutar a Action original
    if use_layer:
        derived = bpy.data.actions.new(unique_action_name(f"{src_action.name}_spring"))
        derived.use_fake_user = True
        target_slot = None
    elif create_derived:
        _, _, derived = clone_active_action(obj, suffix="spring")
        target_slot = assign_action_with_slot(obj, derived, src_slot)
    else:
        derived = src_action
        target_slot = src_slot

    # Assa rotações locais na Action derivada (Blender 5.x exige Action atribuída ao objeto em fcurve_ensure_for_datablock)
    prev_act = obj.animation_data.action if obj.animation_data else None
    prev_slot = getattr(obj.animation_data, "action_slot", None) if obj.animation_data else None
    try:
        if use_layer:
            target_slot = assign_action_with_slot(obj, derived)
        for bname in bone_names:
            pb = obj.pose.bones[bname]
            mode = pb.rotation_mode
            q_seq = bone_local_quats[bname]

            if mode == "QUATERNION":
                for ax in range(4):
                    fc = _ensure_bone_fcurve(derived, obj, bname, "rotation_quaternion", ax, slot=target_slot)
                    _write_dense_curve(fc, frames, [float(q_seq[t, ax]) for t in range(n)])
            elif mode == "AXIS_ANGLE":
                aa_vals = np.empty((n, 4), dtype=np.float64)
                for t in range(n):
                    q_m = Quaternion((float(q_seq[t, 0]), float(q_seq[t, 1]), float(q_seq[t, 2]), float(q_seq[t, 3])))
                    axis, angle = q_m.to_axis_angle()
                    aa_vals[t] = (float(angle), float(axis.x), float(axis.y), float(axis.z))
                for ax in range(4):
                    fc = _ensure_bone_fcurve(derived, obj, bname, "rotation_axis_angle", ax, slot=target_slot)
                    _write_dense_curve(fc, frames, [float(aa_vals[t, ax]) for t in range(n)])
            else:
                eul_vals = np.empty((n, 3), dtype=np.float64)
                prev_eul: Euler | None = None
                for t in range(n):
                    q_m = Quaternion((float(q_seq[t, 0]), float(q_seq[t, 1]), float(q_seq[t, 2]), float(q_seq[t, 3])))
                    eul = q_m.to_euler(mode, prev_eul) if prev_eul is not None else q_m.to_euler(mode)
                    prev_eul = eul
                    eul_vals[t] = (float(eul.x), float(eul.y), float(eul.z))
                for ax in range(3):
                    fc = _ensure_bone_fcurve(derived, obj, bname, "rotation_euler", ax, slot=target_slot)
                    _write_dense_curve(fc, frames, [float(eul_vals[t, ax]) for t in range(n)])
    finally:
        if use_layer:
            assign_action_with_slot(obj, prev_act, prev_slot)

    layer_result = None
    if use_layer:
        from . import nla_layers

        layer_result = nla_layers.create_layer(
            obj,
            layer_name,
            action=derived,
            blend_type="COMBINE",
            influence=1.0,
        )

    refresh_frame(scene)
    active_name = obj.animation_data.action.name if (obj.animation_data and obj.animation_data.action) else derived.name

    return {
        "active_action": active_name,
        "source_action": src_action.name,
        "derived_action": derived.name,
        "bones": list(bone_names),
        "preset": preset,
        "frames": [f_start, f_end],
        "use_layer": bool(use_layer),
        "layer": layer_result,
        "max_angle_deg": spring_res["max_angle_deg"],
        "clamped_ratio": spring_res["clamped_ratio"],
        "loop_seam_error": spring_res["loop_seam_error"],
    }


def mark_audio_beats(
    context,
    wav_path: str,
    start_frame: int | None = None,
    threshold_sigma: float = 1.6,
    prefix: str = "AUD ",
) -> dict[str, Any]:
    """Detecta batidas de um WAV e marca a linha do tempo substituindo apenas marcas com `prefix`."""
    context = _context(context)
    scene = context.scene
    fps = _scene_fps(scene)
    sf = int(scene.frame_start) if start_frame is None else int(start_frame)
    resolved_path = _resolve_abspath(wav_path)

    res = audio_beats.detect_wav_beats(
        resolved_path,
        fps=fps,
        start_frame=sf,
        threshold_sigma=float(threshold_sigma),
    )

    removed = 0
    for mark in [m for m in scene.timeline_markers if m.name.startswith(prefix)]:
        scene.timeline_markers.remove(mark)
        removed += 1

    added = 0
    for idx, beat in enumerate(res["beats"], start=1):
        scene.timeline_markers.new(f"{prefix}{idx}", frame=int(beat["frame"]))
        added += 1

    return {
        "wav_path": resolved_path,
        "fps": fps,
        "start_frame": sf,
        "prefix": prefix,
        "removed_markers": removed,
        "added_markers": added,
        **res,
    }


def sync_frames_to_audio(
    context,
    wav_path: str,
    frames: list[int],
    max_shift: int = 3,
    start_frame: int | None = None,
) -> dict[str, Any]:
    """Detecta batidas no WAV e faz snap dos quadros informados dentro da tolerância `max_shift`."""
    context = _context(context)
    scene = context.scene
    fps = _scene_fps(scene)
    sf = int(scene.frame_start) if start_frame is None else int(start_frame)
    resolved_path = _resolve_abspath(wav_path)

    res = audio_beats.detect_wav_beats(resolved_path, fps=fps, start_frame=sf)
    snapped = audio_beats.snap_frames_to_beats(
        [int(f) for f in frames],
        res["beats"],
        max_shift=int(max_shift),
    )

    return {
        "wav_path": resolved_path,
        "fps": fps,
        "start_frame": sf,
        "max_shift": int(max_shift),
        "snapped": snapped,
        "beats": res["beats"],
        "estimated_bpm": res.get("estimated_bpm"),
        "duration_s": res.get("duration_s"),
        "sample_rate": res.get("sample_rate"),
    }


def _resolve_gaze_and_action_bones(
    obj,
    head_bone: str = "",
    eye_bones: list[str] | None = None,
    action_bones: list[str] | None = None,
) -> tuple[str | None, list[str], list[str]]:
    """Auto-resolve Head, Eye/Olho e membros primários via rig_resolver quando omitidos."""
    rig_map = rig_resolver.resolve_rig(obj)
    pb_dict = obj.pose.bones

    resolved_head: str | None = None
    if head_bone:
        if head_bone in pb_dict:
            resolved_head = head_bone
        else:
            pb = rig_resolver.resolve_single_bone(obj, head_bone, rig_map=rig_map)
            resolved_head = pb.name if pb is not None else None
    else:
        cand = rig_map.control_for("Head") or rig_map.bone_for("Head")
        if cand and cand in pb_dict:
            resolved_head = cand

    if eye_bones is not None:
        resolved_eyes = [b for b in eye_bones if b in pb_dict]
    else:
        skip_prefixes = ("WGT-", "MCH-", "ORG-")
        resolved_eyes = [
            pb.name
            for pb in pb_dict
            if ("eye" in pb.name.lower() or "olho" in pb.name.lower())
            and not pb.name.startswith(skip_prefixes)
        ]

    if action_bones is not None:
        resolved_actions = [b for b in action_bones if b in pb_dict]
    else:
        seen_actions: list[str] = []
        for role in ("RightHand", "LeftHand", "RightArm", "LeftArm"):
            cand = rig_map.control_for(role) or rig_map.bone_for(role)
            if cand and cand in pb_dict and cand not in seen_actions:
                seen_actions.append(cand)
        resolved_actions = seen_actions

    return resolved_head, resolved_eyes, resolved_actions


def _find_motion_bursts(speed: np.ndarray, min_peak: float, min_gap: int = 4) -> list[tuple[int, int]]:
    """Retorna pares (onset_idx, peak_idx) dos principais surtos de velocidade."""
    n = len(speed)
    if n < 3:
        return []
    top = float(np.max(speed))
    if top < min_peak:
        return []

    floor = max(min_peak, 0.25 * top)
    peaks: list[int] = []
    for i in range(1, n - 1):
        if speed[i] >= floor and speed[i] >= speed[i - 1] and speed[i] > speed[i + 1]:
            if not peaks or (i - peaks[-1]) >= min_gap:
                peaks.append(i)
            elif speed[i] > speed[peaks[-1]]:
                peaks[-1] = i
    if not peaks:
        peaks = [int(np.argmax(speed))]

    bursts: list[tuple[int, int]] = []
    for p in peaks:
        thresh = max(0.15 * float(speed[p]), 0.35 * min_peak)
        onset = p
        while onset > 0 and speed[onset - 1] >= thresh:
            onset -= 1
        bursts.append((onset, p))
    return bursts


def audit_gaze_lead(
    context,
    obj,
    head_bone: str = "",
    eye_bones: list[str] | None = None,
    action_bones: list[str] | None = None,
    min_lead_frames: int = 2,
    max_lead_frames: int = 6,
) -> dict[str, Any]:
    """Audita se o olhar (cabeça/olhos) antecipa a ação dos membros entre `min_lead_frames` e `max_lead_frames`."""
    context = _context(context)
    scene = context.scene

    if obj is None or obj.type != "ARMATURE":
        return {
            "status": "NAO_AVALIADO",
            "armature": getattr(obj, "name", ""),
            "head_bone": None,
            "eye_bones": [],
            "action_bones": [],
            "events": [],
            "alertas": [],
            "nao_avaliado": ["Alvo precisa ser uma Armature para auditar antecipacao do olhar."],
        }

    head_name, resolved_eyes, resolved_actions = _resolve_gaze_and_action_bones(
        obj,
        head_bone=head_bone,
        eye_bones=eye_bones,
        action_bones=action_bones,
    )
    gaze_bones = ([head_name] if head_name else []) + [b for b in resolved_eyes if b != head_name]

    if not gaze_bones:
        return {
            "status": "NAO_AVALIADO",
            "armature": obj.name,
            "head_bone": None,
            "eye_bones": [],
            "action_bones": resolved_actions,
            "events": [],
            "alertas": [],
            "nao_avaliado": ["Rig nao possui osso Head nem ossos de olho (Eye/Olho) para auditar olhar."],
        }

    if not resolved_actions:
        return {
            "status": "NAO_AVALIADO",
            "armature": obj.name,
            "head_bone": head_name,
            "eye_bones": resolved_eyes,
            "action_bones": [],
            "events": [],
            "alertas": [],
            "nao_avaliado": ["Rig nao possui ossos de membros primarios (Hand/Arm) para comparar com o olhar."],
        }

    f_start, f_end = _action_frame_range(context, obj)
    frames = list(range(f_start, f_end + 1))
    n = len(frames)
    if n < 4:
        return {
            "status": "NAO_AVALIADO",
            "armature": obj.name,
            "head_bone": head_name,
            "eye_bones": resolved_eyes,
            "action_bones": resolved_actions,
            "events": [],
            "alertas": [],
            "nao_avaliado": ["Clipe com menos de 4 quadros para auditar antecipacao do olhar."],
        }

    tracked = list(dict.fromkeys(gaze_bones + resolved_actions))
    quats = {b: np.empty((n, 4), dtype=np.float64) for b in tracked}
    heads = {b: np.empty((n, 3), dtype=np.float64) for b in tracked}

    with _restore_frame(scene):
        for t_idx, f in enumerate(frames):
            scene.frame_set(f)
            depsgraph = context.evaluated_depsgraph_get()
            ev_arm = obj.evaluated_get(depsgraph)
            mw = ev_arm.matrix_world
            for b in tracked:
                pb = ev_arm.pose.bones[b]
                q = (mw @ pb.matrix).to_quaternion().normalized()
                quats[b][t_idx] = (float(q.w), float(q.x), float(q.y), float(q.z))
                hw = mw @ pb.head
                heads[b][t_idx] = (float(hw.x), float(hw.y), float(hw.z))

    ang_speed: dict[str, np.ndarray] = {}
    lin_speed: dict[str, np.ndarray] = {}
    for b in tracked:
        q_arr = quats[b]
        dots = np.clip(np.abs(np.sum(q_arr[1:] * q_arr[:-1], axis=-1)), 0.0, 1.0)
        deg = np.degrees(2.0 * np.arccos(dots))
        ang_speed[b] = np.concatenate(([0.0], deg))
        disp = np.linalg.norm(np.diff(heads[b], axis=0, prepend=heads[b][:1]), axis=-1)
        lin_speed[b] = disp

    gaze_bursts_by_bone: dict[str, list[tuple[int, int]]] = {}
    for gb in gaze_bones:
        bursts = _find_motion_bursts(ang_speed[gb], min_peak=0.25, min_gap=max(3, min_lead_frames))
        if bursts:
            gaze_bursts_by_bone[gb] = bursts

    # Detecta ações dos membros combinando velocidade angular e deslocamento linear (útil para IK Hands)
    limb_bursts: list[tuple[str, int, int]] = []
    for ab in resolved_actions:
        ang = ang_speed[ab]
        lin = lin_speed[ab]
        max_ang = float(np.max(ang))
        max_lin = float(np.max(lin))
        if max_ang < 0.5 and max_lin < 0.005:
            continue
        norm_ang = ang / max_ang if max_ang >= 0.5 else np.zeros(n, dtype=np.float64)
        norm_lin = lin / max_lin if max_lin >= 0.005 else np.zeros(n, dtype=np.float64)
        combined = np.maximum(norm_ang, norm_lin)
        for onset, peak in _find_motion_bursts(combined, min_peak=0.25, min_gap=max(4, max_lead_frames)):
            limb_bursts.append((ab, onset, peak))

    nao_avaliado: list[str] = []
    if not limb_bursts:
        nao_avaliado.append("Nenhum movimento expressivo dos membros primarios foi detectado.")
        return {
            "status": "NAO_AVALIADO",
            "armature": obj.name,
            "head_bone": head_name,
            "eye_bones": resolved_eyes,
            "action_bones": resolved_actions,
            "events": [],
            "alertas": [],
            "nao_avaliado": nao_avaliado,
        }

    # Agrega todos os onsets do olhar (olhos ou cabeça)
    all_gaze_bursts = [
        (gb, g_on, g_pk)
        for gb, blist in gaze_bursts_by_bone.items()
        for g_on, g_pk in blist
    ]

    events: list[dict[str, Any]] = []
    alertas: list[dict[str, Any]] = []
    search_back = max(2, int(max_lead_frames) * 2)
    search_fwd = max(2, int(max_lead_frames))

    for ab, l_on, l_pk in limb_bursts:
        limb_onset_frame = frames[l_on]
        limb_peak_frame = frames[l_pk]

        # Prefere o surto do olhar mais próximo antes ou logo após o início da ação do membro
        candidates = [
            (gb, g_on, g_pk, l_on - g_on)
            for gb, g_on, g_pk in all_gaze_bursts
            if (l_on - search_back) <= g_on <= (l_pk + search_fwd)
        ]

        if not candidates:
            if not all_gaze_bursts:
                events.append({
                    "limb_bone": ab,
                    "limb_onset_frame": limb_onset_frame,
                    "limb_peak_frame": limb_peak_frame,
                    "gaze_bone": gaze_bones[0],
                    "gaze_onset_frame": None,
                    "gaze_peak_frame": None,
                    "lead_frames": None,
                    "status": "sem_movimento_olhar",
                })
                alertas.append({
                    "kind": "olhar_atrasado",
                    "severity": "MEDIO",
                    "frame": limb_onset_frame,
                    "frame_end": limb_peak_frame,
                    "bone": gaze_bones[0],
                    "text": (
                        f"Olhar nao antecipa o movimento de {ab} no quadro {limb_onset_frame}: "
                        f"cabeca/olhos permanecem sem giro mensuravel."
                    ),
                    "change": f"Antecipar o giro do olhar em {min_lead_frames}..{max_lead_frames} quadros antes da acao.",
                    "metrics": {"limb_onset": limb_onset_frame, "lead_frames": None},
                })
            continue

        # Escolhe candidato que minimiza distância ao intervalo ideal [min_lead, max_lead]
        best = min(
            candidates,
            key=lambda item: (
                0 if int(min_lead_frames) <= item[3] <= int(max_lead_frames) else abs(item[3] - int(min_lead_frames)),
                0 if item[0] in resolved_eyes else 1,
            ),
        )
        gb, g_on, g_pk, lead = best
        gaze_onset_frame = frames[g_on]
        gaze_peak_frame = frames[g_pk]
        in_range = int(min_lead_frames) <= lead <= int(max_lead_frames)

        events.append({
            "limb_bone": ab,
            "limb_onset_frame": limb_onset_frame,
            "limb_peak_frame": limb_peak_frame,
            "gaze_bone": gb,
            "gaze_onset_frame": gaze_onset_frame,
            "gaze_peak_frame": gaze_peak_frame,
            "lead_frames": int(lead),
            "in_ideal_range": in_range,
        })

        if gaze_onset_frame >= limb_onset_frame:
            sev = "ALTO" if gaze_onset_frame > limb_onset_frame else "MEDIO"
            alertas.append({
                "kind": "olhar_atrasado",
                "severity": sev,
                "frame": limb_onset_frame,
                "frame_end": gaze_onset_frame,
                "bone": gb,
                "text": (
                    f"Olhar atrasado: '{gb}' comeca a mover no quadro {gaze_onset_frame}, "
                    f"em ou apos '{ab}' (quadro {limb_onset_frame}), em vez de liderar {min_lead_frames}..{max_lead_frames} quadros."
                ),
                "change": f"Adiantar o giro de '{gb}' em {min_lead_frames}..{max_lead_frames} quadros antes de '{ab}'.",
                "metrics": {
                    "gaze_onset": gaze_onset_frame,
                    "gaze_peak": gaze_peak_frame,
                    "limb_onset": limb_onset_frame,
                    "limb_peak": limb_peak_frame,
                    "lead_frames": int(lead),
                },
            })

    return {
        "status": "AVALIADO",
        "armature": obj.name,
        "fps": _scene_fps(scene),
        "frames": [f_start, f_end],
        "head_bone": head_name,
        "eye_bones": resolved_eyes,
        "action_bones": resolved_actions,
        "min_lead_frames": int(min_lead_frames),
        "max_lead_frames": int(max_lead_frames),
        "events": events,
        "alertas": alertas,
        "nao_avaliado": nao_avaliado,
    }


def _discover_blink_targets(obj, blink_bones_or_keys: list[str] | None) -> tuple[list[Any], list[str]]:
    """Encontra shape keys de piscada em malhas ligadas e/ou ossos de pálpebra na Armature."""
    tokens = ("blink", "pisc", "eyelid", "palpebra", "lid")
    meshes = [
        ob
        for ob in bpy.data.objects
        if ob.type == "MESH"
        and (ob.parent == obj or any(m.type == "ARMATURE" and m.object == obj for m in ob.modifiers))
    ]

    found_keys: list[Any] = []
    found_bones: list[str] = []

    if blink_bones_or_keys is not None:
        wanted = set(blink_bones_or_keys)
        for m in meshes:
            sk = getattr(m.data, "shape_keys", None)
            if sk is not None:
                for kb in sk.key_blocks:
                    if kb.name in wanted:
                        found_keys.append((sk, kb))
        for bname in blink_bones_or_keys:
            if bname in obj.pose.bones:
                found_bones.append(bname)
        return found_keys, found_bones

    for m in meshes:
        sk = getattr(m.data, "shape_keys", None)
        if sk is not None:
            for kb in sk.key_blocks:
                if kb.name == "Basis":
                    continue
                low = kb.name.lower()
                if any(tok in low for tok in ("blink", "pisc", "eyelid")):
                    found_keys.append((sk, kb))

    skip_prefixes = ("WGT-", "MCH-", "ORG-")
    for pb in obj.pose.bones:
        low = pb.name.lower()
        if any(tok in low for tok in tokens) and not pb.name.startswith(skip_prefixes):
            found_bones.append(pb.name)

    return found_keys, found_bones


def _shift_fcurve_earlier(fc, f_start: int, f_end: int, lead: int) -> bool:
    """Desloca FCurve de rotação `lead` quadros para trás dentro de `[f_start, f_end]` mantendo pontas seguras."""
    kps = fc.keyframe_points
    n_kp = len(kps)
    if n_kp == 0 or lead <= 0 or f_end - f_start < 2:
        return False

    span = max(1, f_end - f_start)
    # Curva densamente assada: reamostra valores interiores preservando as pontas exatas
    if n_kp >= max(6, int(0.6 * span)):
        frames = list(range(f_start, f_end + 1))
        with without_modifiers([fc]):
            orig = {f: float(fc.evaluate(f)) for f in frames}
            shifted = {
                f: orig[f] if (f == f_start or f == f_end) else orig[min(f_end, f + lead)]
                for f in frames
            }
            return rewrite_window(fc, shifted)

    # Curva esparsa: desloca chaves interiores mantendo pontas e ordem crescente dentro de (f_start, f_end)
    snap = []
    for kp in kps:
        old_x = float(kp.co.x)
        snap.append({
            "old_x": old_x,
            "co_y": float(kp.co.y),
            "hl_dx": float(kp.handle_left.x) - old_x,
            "hl_dy": float(kp.handle_left.y) - float(kp.co.y),
            "hr_dx": float(kp.handle_right.x) - old_x,
            "hr_dy": float(kp.handle_right.y) - float(kp.co.y),
            "hl_type": kp.handle_left_type,
            "hr_type": kp.handle_right_type,
        })

    new_xs: list[float] = []
    changed = False
    for i, item in enumerate(snap):
        old_x = item["old_x"]
        if old_x <= float(f_start) + 1e-3 or old_x >= float(f_end) - 1e-3:
            new_x = old_x
        else:
            cand = max(float(f_start + 1), min(float(f_end - 1), old_x - float(lead)))
            if new_xs:
                cand = max(cand, min(float(f_end - 1), new_xs[-1] + 0.5))
            new_x = cand
        if abs(new_x - old_x) > 1e-6:
            changed = True
        new_xs.append(new_x)

    if not changed:
        return False

    for i, kp in enumerate(kps):
        new_x = new_xs[i]
        cur = snap[i]
        scale_l = max(1e-6, new_x - new_xs[i - 1]) / max(1e-6, cur["old_x"] - snap[i - 1]["old_x"]) if i > 0 else 1.0
        scale_r = max(1e-6, new_xs[i + 1] - new_x) / max(1e-6, snap[i + 1]["old_x"] - cur["old_x"]) if i + 1 < n_kp else 1.0
        kp.co.x = new_x
        if cur["hl_type"] in ("FREE", "ALIGNED"):
            kp.handle_left.x = new_x + cur["hl_dx"] * scale_l
            kp.handle_left.y = cur["co_y"] + cur["hl_dy"]
        if cur["hr_type"] in ("FREE", "ALIGNED"):
            kp.handle_right.x = new_x + cur["hr_dx"] * scale_r
            kp.handle_right.y = cur["co_y"] + cur["hr_dy"]

    fc.update()
    return True


def _insert_blink_pulse(fc, peak_frame: int, f_start: int, f_end: int, base_val: float, closed_val: float) -> None:
    """Insere pulso suave de 4 quadros (fecha em 1-2, reabre em 2-3) em torno de `peak_frame`."""
    f_open_pre = max(f_start, peak_frame - 1)
    f_close = min(f_end, max(f_start, peak_frame))
    f_open_post = min(f_end, f_close + 2)

    pts = [(f_open_pre, base_val), (f_close, closed_val), (f_open_post, base_val)]
    # Remove chaves existentes apenas dentro da janela do pulso para evitar mistura suja
    kps = fc.keyframe_points
    for idx in reversed(range(len(kps))):
        if float(f_open_pre) - 1e-3 <= float(kps[idx].co.x) <= float(f_open_post) + 1e-3:
            kps.remove(kps[idx], fast=True)

    for fx, val in pts:
        kp = kps.insert(float(fx), float(val), options={"FAST"})
        kp.interpolation = "BEZIER"
        kp.handle_left_type = "AUTO_CLAMPED"
        kp.handle_right_type = "AUTO_CLAMPED"
    fc.update()


def apply_gaze_lead(
    context,
    obj,
    lead_frames: int = 3,
    head_bone: str = "",
    eye_bones: list[str] | None = None,
    add_blinks: bool = False,
    blink_bones_or_keys: list[str] | None = None,
    create_derived: bool = True,
) -> dict[str, Any]:
    """Adianta FCurves de rotação de cabeça/olhos em `lead_frames` na Action derivada e opcionalmente adiciona piscadas."""
    context = _context(context)
    if obj is None or obj.type != "ARMATURE":
        raise RuntimeError("apply_gaze_lead requer uma Armature válida")
    if getattr(obj, "animation_data", None) is None or obj.animation_data.action is None:
        raise RuntimeError(f"Armature '{obj.name}' precisa ter uma Action ativa")

    head_name, resolved_eyes, _ = _resolve_gaze_and_action_bones(
        obj,
        head_bone=head_bone,
        eye_bones=eye_bones,
        action_bones=[],
    )
    gaze_bones = ([head_name] if head_name else []) + [b for b in resolved_eyes if b != head_name]

    if create_derived:
        src_action, src_slot, target_action = clone_active_action(obj, suffix="gaze")
        target_slot = assign_action_with_slot(obj, target_action, src_slot)
    else:
        src_action = obj.animation_data.action
        src_slot = getattr(obj.animation_data, "action_slot", None)
        target_action = src_action
        target_slot = src_slot

    f_start, f_end = (int(round(x)) for x in action_span(target_action, target_slot))
    lead = max(0, int(lead_frames))

    rot_curves: list[Any] = []
    for bname in gaze_bones:
        for fc in get_bone_fcurves(target_action, bname, slot=target_slot):
            if "rotation" in fc.data_path:
                rot_curves.append(fc)

    modified_curves = 0
    for fc in rot_curves:
        if _shift_fcurve_earlier(fc, f_start, f_end, lead):
            modified_curves += 1

    # Detecta picos principais de giro do olhar após o adiantamento
    turn_peaks: list[int] = []
    if rot_curves and f_end - f_start >= 3:
        frames = list(range(f_start, f_end + 1))
        n = len(frames)
        speed = np.zeros(n, dtype=np.float64)
        with without_modifiers(rot_curves):
            for fc in rot_curves:
                arr = np.array([float(fc.evaluate(f)) for f in frames], dtype=np.float64)
                diff = np.diff(arr, prepend=arr[:1])
                speed += diff * diff
        speed = np.sqrt(speed)
        for _, p_idx in _find_motion_bursts(speed, min_peak=0.015, min_gap=6):
            turn_peaks.append(frames[p_idx])

    blinks_added = 0
    blink_targets: list[str] = []
    if add_blinks and turn_peaks:
        blink_keys, blink_bones = _discover_blink_targets(obj, blink_bones_or_keys)

        # Shape keys de piscada em Action derivada própria
        if blink_keys:
            sk_groups: dict[Any, list[Any]] = {}
            for sk, kb in blink_keys:
                sk_groups.setdefault(sk, []).append(kb)
            for sk, kbs in sk_groups.items():
                sk_ad = sk.animation_data_create()
                if sk_ad.action is not None:
                    sk_ad.action.use_fake_user = True
                    sk_act = sk_ad.action.copy()
                    sk_act.name = unique_action_name(f"{sk_ad.action.name}_gaze")
                else:
                    sk_act = bpy.data.actions.new(unique_action_name(f"{sk.name}_gaze"))
                sk_act.use_fake_user = True
                sk_ad.action = sk_act
                for kb in kbs:
                    dp = f'key_blocks["{bpy.utils.escape_identifier(kb.name)}"].value'
                    fc = sk_act.fcurve_ensure_for_datablock(sk, dp, index=0)
                    base_val = float(kb.value)
                    for peak_f in turn_peaks:
                        _insert_blink_pulse(fc, peak_f, f_start, f_end, base_val=base_val, closed_val=1.0)
                        blinks_added += 1
                    blink_targets.append(kb.name)

        # Ossos de pálpebra na Action derivada do rig
        for bname in blink_bones:
            pb = obj.pose.bones[bname]
            if pb.rotation_mode == "QUATERNION":
                prop, idx = "rotation_quaternion", 1
                base_val = float(pb.rotation_quaternion[1])
                closed_val = base_val + 0.25
            elif pb.rotation_mode == "AXIS_ANGLE":
                prop, idx = "rotation_axis_angle", 0
                base_val = float(pb.rotation_axis_angle[0])
                closed_val = base_val + 0.45
            else:
                prop, idx = "rotation_euler", 0
                base_val = float(pb.rotation_euler[0])
                closed_val = base_val + 0.45
            fc = _ensure_bone_fcurve(target_action, obj, bname, prop, idx, slot=target_slot)
            for peak_f in turn_peaks:
                _insert_blink_pulse(fc, peak_f, f_start, f_end, base_val=base_val, closed_val=closed_val)
                blinks_added += 1
            blink_targets.append(bname)

    refresh_frame(context.scene)

    return {
        "active_action": target_action.name,
        "source_action": src_action.name,
        "lead_frames": lead,
        "gaze_bones": gaze_bones,
        "modified_curves": modified_curves,
        "gaze_turn_peaks": turn_peaks,
        "blinks_added": blinks_added,
        "blink_targets": blink_targets,
    }
