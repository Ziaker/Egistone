"""FixFootPin: trava o pé plantado em espaço de mundo durante a fase de apoio (suporta controles IK e cadeias FK 2-ossos)."""
from __future__ import annotations

import math
from typing import Any

from mathutils import Matrix, Vector

from ..models import Issue, RigMap
from ..sampler import action_span


def _solve_two_bone_ik_pose(
    arm,
    pb_upper,
    pb_lower,
    target_world: Vector,
    view_layer,
    pb_tip=None,
) -> None:
    """Ajusta as rotações de coxa (UpLeg) e canela (Leg) em espaço de mundo para posicionar o tornozelo em target_world."""
    mw = arm.matrix_world
    mw_inv = mw.inverted()

    p_root = mw @ pb_upper.head
    p_mid = mw @ pb_lower.head
    p_tip = mw @ (pb_tip.head if pb_tip is not None else pb_lower.tail)

    l1 = (p_mid - p_root).length
    l2 = (p_tip - p_mid).length
    if l1 < 1e-5 or l2 < 1e-5:
        return

    to_target = target_world - p_root
    dist = to_target.length
    if dist < 1e-6:
        return

    # Clampa alcance máximo para evitar hiperextensão singular
    max_reach = (l1 + l2) * 0.998
    min_reach = abs(l1 - l2) + 1e-4
    clamped_d = max(min_reach, min(max_reach, dist))
    dir_target = to_target / dist

    # Plano de dobra atual do joelho (pole normal) para preservar orientação natural da perna
    cur_axis = p_tip - p_root
    bend_hint = p_mid - p_root
    pole_normal = cur_axis.cross(bend_hint)
    if pole_normal.length < 1e-5:
        # Fallback: joelho aponta para frente (-Y/+Y dependendo do rig)
        pole_normal = dir_target.cross(Vector((0.0, -1.0, 0.0)))
        if pole_normal.length < 1e-5:
            pole_normal = Vector((1.0, 0.0, 0.0))
    pole_normal.normalize()

    # Garante ortogonalidade da normal ao novo vetor raiz->alvo
    ortho_normal = pole_normal - dir_target * pole_normal.dot(dir_target)
    if ortho_normal.length < 1e-5:
        ortho_normal = dir_target.cross(Vector((1.0, 0.0, 0.0)))
        if ortho_normal.length < 1e-5:
            ortho_normal = dir_target.cross(Vector((0.0, 1.0, 0.0)))
    ortho_normal.normalize()

    # Lei dos cossenos para posição exata do novo joelho p_mid_new
    cos_alpha = max(-1.0, min(1.0, (l1 * l1 + clamped_d * clamped_d - l2 * l2) / (2.0 * l1 * clamped_d)))
    alpha = math.acos(cos_alpha)
    perp_in_plane = ortho_normal.cross(dir_target).normalized()
    # Escolhe o sentido de perp_in_plane que aponta para o mesmo lado da dobra original
    if perp_in_plane.dot(bend_hint) < 0.0:
        perp_in_plane = -perp_in_plane

    new_upper_dir = (dir_target * math.cos(alpha) + perp_in_plane * math.sin(alpha)).normalized()
    p_mid_new = p_root + new_upper_dir * l1

    # 1. Gira pb_upper da direção antiga para new_upper_dir
    old_upper_dir = (p_mid - p_root).normalized()
    q_upper = old_upper_dir.rotation_difference(new_upper_dir)
    mat_upper_w = mw @ pb_upper.matrix
    rot_upper_w = q_upper.to_matrix().to_4x4() @ mat_upper_w.to_3x3().to_4x4()
    rot_upper_w.translation = mat_upper_w.translation
    pb_upper.matrix = mw_inv @ rot_upper_w
    view_layer.update()

    # 2. Gira pb_lower atualizado para apontar até target_world
    p_mid_curr = mw @ pb_lower.head
    p_tip_curr = mw @ (pb_tip.head if pb_tip is not None else pb_lower.tail)
    old_lower_vec = p_tip_curr - p_mid_curr
    if old_lower_vec.length < 1e-6:
        return
    old_lower_dir = old_lower_vec.normalized()
    desired_tip = p_root + dir_target * clamped_d
    new_lower_dir = (desired_tip - p_mid_curr)
    if new_lower_dir.length > 1e-6:
        new_lower_dir.normalize()
        q_lower = old_lower_dir.rotation_difference(new_lower_dir)
        mat_lower_w = mw @ pb_lower.matrix
        rot_lower_w = q_lower.to_matrix().to_4x4() @ mat_lower_w.to_3x3().to_4x4()
        rot_lower_w.translation = mat_lower_w.translation
        pb_lower.matrix = mw_inv @ rot_lower_w
        view_layer.update()


def _insert_rot_key(pb, frame: int) -> None:
    if pb.rotation_mode == 'QUATERNION':
        pb.keyframe_insert("rotation_quaternion", frame=frame)
    elif pb.rotation_mode == 'AXIS_ANGLE':
        pb.keyframe_insert("rotation_axis_angle", frame=frame)
    else:
        pb.keyframe_insert("rotation_euler", frame=frame)


def apply_foot_pin(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    scene = context.scene
    view_layer = context.view_layer
    foot_role = issue.bone if issue.bone in ("LeftFoot", "RightFoot") else "LeftFoot"
    side = "Left" if foot_role.startswith("Left") else "Right"

    ctrl_name = rig_map.control_for(foot_role) or rig_map.bone_for(foot_role)
    if not ctrl_name or ctrl_name not in arm.pose.bones:
        return {"pinned_frames": 0, "strategy": "none"}

    pb_foot = arm.pose.bones[ctrl_name]
    a_start, a_end = (int(round(x)) for x in action_span(action, getattr(arm.animation_data, "action_slot", None)))

    stance_start = int(issue.metadata.get("stance_start", issue.frame))
    stance_end = int(issue.metadata.get("stance_end", issue.frame_end or issue.frame))
    stance_start = max(a_start, stance_start)
    stance_end = min(a_end, stance_end)
    if stance_end < stance_start:
        return {"pinned_frames": 0, "strategy": "none"}

    blend_out = min(2, max(0, a_end - stance_end))
    orig_frame = scene.frame_current
    orig_sub = scene.frame_subframe

    try:
        # Captura a posição âncora no instante inicial de pouso (touchdown)
        scene.frame_set(stance_start)
        view_layer.update()
        anchor_world = arm.matrix_world @ pb_foot.head

        # Captura trajetórias originais para blend suave na saída do apoio
        total_range = list(range(stance_start, stance_end + blend_out + 1))
        orig_foot_positions: dict[int, Vector] = {}
        for f in total_range:
            scene.frame_set(f)
            view_layer.update()
            orig_foot_positions[f] = arm.matrix_world @ pb_foot.head

        up_name = rig_map.control_for(side + "UpLeg") or rig_map.bone_for(side + "UpLeg")
        leg_name = rig_map.control_for(side + "Leg") or rig_map.bone_for(side + "Leg")
        hips_name = rig_map.control_for("Hips") or rig_map.bone_for("Hips")
        ancestors = {p.name for p in getattr(pb_foot, "parent_recursive", ())}
        is_fk_descendant = bool((up_name and up_name in ancestors) or (leg_name and leg_name in ancestors))
        is_free_control = (not pb_foot.bone.use_connect) and (not is_fk_descendant)

        if is_free_control:
            strategy = "direct_ik_control"
            for f in total_range:
                scene.frame_set(f)
                view_layer.update()
                mw = arm.matrix_world.copy()    # a deste quadro: o próprio objeto pode andar
                w = 1.0 if f <= stance_end else 1.0 - (f - stance_end) / float(blend_out + 1)
                desired = orig_foot_positions[f].lerp(anchor_world, w)
                cur_mw = mw @ pb_foot.matrix
                new_mw = cur_mw.copy()
                new_mw.translation = desired
                pb_foot.matrix = mw.inverted() @ new_mw
                pb_foot.keyframe_insert("location", frame=f)
        elif up_name in arm.pose.bones and leg_name in arm.pose.bones:
            strategy = "fk_two_bone_ik_solve"
            pb_up = arm.pose.bones[up_name]
            pb_leg = arm.pose.bones[leg_name]
            pb_hips = arm.pose.bones.get(hips_name) if hips_name else None

            for f in total_range:
                scene.frame_set(f)
                view_layer.update()
                mw = arm.matrix_world.copy()
                mw_inv = mw.inverted()
                w = 1.0 if f <= stance_end else 1.0 - (f - stance_end) / float(blend_out + 1)
                desired = orig_foot_positions[f].lerp(anchor_world, w)

                # Calcula comprimentos reais usando pb_foot.head como pivô exato do tornozelo (conectado ou FBX desconectado)
                p_hip_joint = mw @ pb_up.head
                l1 = ((mw @ pb_leg.head) - p_hip_joint).length
                l2 = ((mw @ pb_foot.head) - (mw @ pb_leg.head)).length
                max_len = (l1 + l2) * 0.99
                diff_vec = desired - p_hip_joint
                if pb_hips is not None and not pb_hips.bone.use_connect and diff_vec.length > max_len and max_len > 1e-4:
                    excess = diff_vec - diff_vec.normalized() * max_len
                    hips_mw = mw @ pb_hips.matrix
                    hips_mw.translation.x += excess.x
                    hips_mw.translation.y += excess.y
                    pb_hips.matrix = mw_inv @ hips_mw
                    pb_hips.keyframe_insert("location", frame=f)
                    view_layer.update()

                # Preserva orientação mundo original do pé enquanto resolve perna
                foot_rot_w = (mw @ pb_foot.matrix).to_3x3()
                _solve_two_bone_ik_pose(arm, pb_up, pb_leg, desired, view_layer, pb_tip=pb_foot)
                _insert_rot_key(pb_up, f)
                _insert_rot_key(pb_leg, f)

                foot_mw_now = mw @ pb_foot.matrix
                restored_foot_mw = Matrix.Translation(foot_mw_now.translation) @ foot_rot_w.to_4x4()
                pb_foot.matrix = mw_inv @ restored_foot_mw
                _insert_rot_key(pb_foot, f)
        else:
            return {"pinned_frames": 0, "strategy": "unsupported_rig"}

    finally:
        scene.frame_set(orig_frame, subframe=orig_sub)

    return {
        "pinned_frames": stance_end - stance_start + 1,
        "strategy": strategy,
        "stance": [stance_start, stance_end],
        "bone": ctrl_name,
    }
