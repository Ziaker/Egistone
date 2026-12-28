"""FixChainOverlap: adiciona defasagem de fase (follow-through / drag) em cadeias cinemáticas síncronas ou rígidas."""
from __future__ import annotations

import math
from typing import Any

from mathutils import Quaternion

from ..models import Issue, RigMap
from ..profiles import resolve_thresholds
from .action_utils import get_bone_fcurves, quat_side, refresh_frame, repeated_pose, resolve_issue_bone_names, without_modifiers
from ..sampler import action_span


def apply_chain_overlap(
    context,
    arm,
    action,
    rig_map: RigMap,
    issue: Issue,
    lag_per_link: int = 2,
) -> dict[str, Any]:
    scene = context.scene
    slot = getattr(arm.animation_data, "action_slot", None) if arm.animation_data else None
    a_start, a_end = (int(round(x)) for x in action_span(action, slot))
    n_frames = a_end - a_start + 1
    if n_frames < 4:
        return {"shifted_bones": [], "mode": "too_short"}

    # Determina a sequência ordenada de ossos da cadeia secundária
    chain_bones = resolve_issue_bone_names(arm, rig_map, issue)
    if len(chain_bones) <= 1 and issue.bone.startswith("Tail"):
        chain_bones = [
            rig_map.bone_for(r)
            for r in ("Hips", "Tail1", "Tail2", "Tail3", "Tail4")
            if rig_map.bone_for(r)
        ]
    elif len(chain_bones) == 1 and issue.bone == "Crest":
        head_b = rig_map.bone_for("Head")
        chain_bones = ([head_b] if head_b else []) + chain_bones

    chain_bones = [b for b in chain_bones if b and b in arm.pose.bones]
    if not chain_bones:
        return {"shifted_bones": [], "mode": "no_bones"}

    # Remove o osso base do corpo (Hips/Head/Spine) da lista de ossos a deslocar, mantendo-o apenas como referência
    root_exclusions = {
        rig_map.bone_for("Hips"),
        rig_map.bone_for("Head"),
        rig_map.bone_for("Spine"),
        rig_map.bone_for("Chest"),
    }
    links_to_lag = [b for b in chain_bones if b not in root_exclusions]
    if not links_to_lag:
        links_to_lag = chain_bones[1:] if len(chain_bones) > 1 else chain_bones

    # Verifica se os elos já possuem FCurves com movimento real
    existing_rot_curves = {
        b: [fc for fc in get_bone_fcurves(action, b, slot=slot) if "rotation" in fc.data_path]
        for b in links_to_lag
    }
    has_active_curves = any(
        any((max(kp.co.y for kp in fc.keyframe_points) - min(kp.co.y for kp in fc.keyframe_points)) > 1e-3
            for fc in fcs if len(fc.keyframe_points) >= 2)
        for fcs in existing_rot_curves.values()
    )

    shifted: list[str] = []
    cycle = bool(resolve_thresholds(scene)[1]["check_loop"])    # perfil de ciclo: o que vem antes do primeiro quadro é o fim da volta

    if has_active_curves:
        # Modo 1: Reamostra as curvas existentes com atraso progressivo (+lag_per_link * link_idx), uma chave por quadro
        for link_idx, bname in enumerate(links_to_lag, start=1):
            delay = lag_per_link * link_idx
            curves = existing_rot_curves[bname]
            with without_modifiers(curves):
                ends = repeated_pose(curves, a_start, a_end)
                closed = cycle and all(abs(fc.evaluate(a_end) - end) <= 0.01 for fc, end in zip(curves, ends))
                sampled = []
                for fc, end in zip(curves, ends):
                    # Cada volta termina em `end`, que é a pose inicial com outra volta de Euler ou outro sinal de quaternion
                    is_quat = fc.data_path.endswith("rotation_quaternion")
                    side = quat_side(curves, fc.data_path, a_start, a_end) if is_quat else 1.0
                    turn = 0.0 if is_quat else end - fc.evaluate(a_start)
                    values = []
                    for i in range(-delay, n_frames - delay):
                        lap, i = divmod(i, n_frames - 1) if closed else (0, max(0, i))
                        values.append(fc.evaluate(a_start + i) * side ** lap + turn * lap)
                    sampled.append(values)
            for fc, values in zip(curves, sampled):
                fc.keyframe_points.clear()
                for f, value in enumerate(values, a_start):
                    kp = fc.keyframe_points.insert(float(f), value)
                    kp.interpolation = 'BEZIER'
                    kp.handle_left_type = 'AUTO_CLAMPED'
                    kp.handle_right_type = 'AUTO_CLAMPED'
                fc.update()
            shifted.append(bname)
        mode = "phase_shift"
    else:
        # Modo 2: Cadeia secundária morta/estática -> sintetiza drag orgânico defasado preservando rotação base da pose
        driver_name = rig_map.bone_for("Hips") or rig_map.bone_for("Head") or arm.pose.bones[0].name
        pb_driver = arm.pose.bones[driver_name]
        orig_frame = scene.frame_current
        orig_sub = scene.frame_subframe
        driver_pts = []
        try:
            scene.frame_set(a_start)
            context.view_layer.update()
            base_quats = {b: arm.pose.bones[b].rotation_quaternion.copy() for b in links_to_lag}
            base_eulers = {b: arm.pose.bones[b].rotation_euler.copy() for b in links_to_lag}

            for f in range(a_start, a_end + 1):
                scene.frame_set(f)
                context.view_layer.update()
                driver_pts.append((arm.matrix_world @ pb_driver.head).copy())

            vx = [driver_pts[i].x - driver_pts[i - 1].x for i in range(1, n_frames)]
            vz = [driver_pts[i].z - driver_pts[i - 1].z for i in range(1, n_frames)]
            vx.insert(0, vx[-1] if cycle else 0.0)
            vz.insert(0, vz[-1] if cycle else 0.0)
            max_v = max(max(abs(x) for x in vx), max(abs(z) for z in vz), 1e-4)

            step = max(1, min(2, n_frames // 14))
            key_fs = list(range(a_start, a_end + 1, step))
            if key_fs[-1] != a_end:
                key_fs.append(a_end)

            for link_idx, bname in enumerate(links_to_lag, start=1):
                pb = arm.pose.bones[bname]
                delay = lag_per_link * link_idx
                amp = min(0.32, 0.14 + 0.04 * link_idx)
                bq = base_quats[bname]
                be = base_eulers[bname]
                for f in key_fs:
                    src_i = (f - a_start) - delay
                    src_i = src_i % (n_frames - 1) if cycle else max(0, src_i)
                    pitch = -max(-1.0, min(1.0, vz[src_i] / max_v)) * amp
                    yaw = -max(-1.0, min(1.0, vx[src_i] / max_v)) * amp * 0.85
                    if abs(pitch) < 0.01 and abs(yaw) < 0.01:
                        phase = math.tau * ((f - a_start) / max(8.0, n_frames - 1.0)) - 0.55 * link_idx
                        pitch = 0.12 * math.sin(phase)
                        yaw = 0.09 * math.cos(phase)

                    scene.frame_set(f)
                    if pb.rotation_mode == 'QUATERNION':
                        dq = Quaternion((1.0, pitch * 0.5, 0.0, yaw * 0.5)).normalized()
                        pb.rotation_quaternion = (bq @ dq).normalized()
                        pb.keyframe_insert("rotation_quaternion", frame=f)
                    else:
                        pb.rotation_euler = (be.x + pitch, be.y, be.z + yaw)
                        pb.keyframe_insert("rotation_euler", frame=f)
                shifted.append(bname)
        finally:
            scene.frame_set(orig_frame, subframe=orig_sub)
        mode = "synthesized_follow_through"

    refresh_frame(scene)
    return {"shifted_bones": shifted, "mode": mode, "lag_per_link": lag_per_link}
