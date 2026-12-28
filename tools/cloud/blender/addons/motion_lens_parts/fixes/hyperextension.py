"""FixHyperextension: dobra levemente o membro (coxa/canela ou braço/antebraço) para eliminar hiperextensão."""
from __future__ import annotations

import math
from typing import Any

from mathutils import Matrix, Quaternion, Vector

from ..models import Issue, RigMap
from ..sampler import action_span


_JOINT_CHAIN: dict[str, tuple[str, str, str]] = {
    "LeftElbow": ("LeftArm", "LeftForeArm", "LeftHand"),
    "RightElbow": ("RightArm", "RightForeArm", "RightHand"),
    "LeftKnee": ("LeftUpLeg", "LeftLeg", "LeftFoot"),
    "RightKnee": ("RightUpLeg", "RightLeg", "RightFoot"),
}


_REST_BEND = math.radians(5.0)     # abaixo disto o repouso está reto, como numa pose em T, e não diz para que lado a junta dobra


def _hinge(root: Matrix, a: Vector, b: Vector, c: Vector) -> tuple[float, Vector]:
    """Quanto a junta está dobrada e o eixo dela, preso ao osso de cima. Girar o de baixo contra o eixo fecha a junta."""
    va, vb = a - b, c - b
    return math.pi - va.angle(vb, math.pi), root.to_3x3().inverted() @ va.cross(vb)


def _fold_axis(scene, view_layer, frames, pb_root, pb_mid, pb_tip) -> Vector:
    """O eixo do lado certo da junta: o da pose de repouso ou, com ela reta, o do quadro mais dobrado."""
    rest = _hinge(pb_root.bone.matrix_local, *(pb.bone.head_local for pb in (pb_root, pb_mid, pb_tip)))
    if rest[0] >= _REST_BEND:
        return rest[1]
    folds = [rest]
    for f in frames:
        scene.frame_set(f)
        view_layer.update()
        folds.append(_hinge(pb_root.matrix, pb_root.head, pb_mid.head, pb_tip.head))
    return max(folds, key=lambda fold: fold[0])[1]


def _insert_rot_key(pb, frame: int) -> None:
    if pb.rotation_mode == 'QUATERNION':
        pb.keyframe_insert("rotation_quaternion", frame=frame)
    elif pb.rotation_mode == 'AXIS_ANGLE':
        pb.keyframe_insert("rotation_axis_angle", frame=frame)
    else:
        pb.keyframe_insert("rotation_euler", frame=frame)


def apply_hyperextension_fix(
    context,
    arm,
    action,
    rig_map: RigMap,
    issue: Issue,
    target_max_deg: float = 171.0,
) -> dict[str, Any]:
    """Suaviza frames onde o ângulo articular excede `target_max_deg` inserindo leve flexão natural."""
    scene = context.scene
    view_layer = context.view_layer
    joint = issue.bone
    spec = _JOINT_CHAIN.get(joint)
    if spec is None or action is None:
        return {"adjusted_frames": 0, "bone": joint}

    r_root, r_mid, r_tip = spec
    b_root = rig_map.control_for(r_root) or rig_map.bone_for(r_root)
    b_mid = rig_map.control_for(r_mid) or rig_map.bone_for(r_mid)
    b_tip = rig_map.control_for(r_tip) or rig_map.bone_for(r_tip)
    if not (b_root in arm.pose.bones and b_mid in arm.pose.bones and b_tip in arm.pose.bones):
        return {"adjusted_frames": 0, "bone": joint}

    pb_root = arm.pose.bones[b_root]
    pb_mid = arm.pose.bones[b_mid]
    pb_tip = arm.pose.bones[b_tip]

    f_start = int(issue.frame)
    f_end = int(issue.frame_end or issue.frame)
    orig_frame = scene.frame_current
    orig_sub = scene.frame_subframe
    a_start, a_end = (int(round(x)) for x in action_span(action, getattr(arm.animation_data, "action_slot", None)))
    adjusted = 0

    try:
        fold_axis = _fold_axis(scene, view_layer, range(a_start, a_end + 1), pb_root, pb_mid, pb_tip)
        for f in range(f_start, f_end + 1):
            scene.frame_set(f)
            view_layer.update()
            va = pb_root.head - pb_mid.head
            vb = pb_tip.head - pb_mid.head
            if va.length < 1e-6 or vb.length < 1e-6:
                continue
            cur_deg = math.degrees(va.angle(vb))
            if cur_deg < target_max_deg:
                continue

            bend_axis = pb_root.matrix.to_3x3() @ fold_axis
            bend_axis -= va * (bend_axis.dot(va) / va.length_squared)
            if bend_axis.length < 1e-5 * va.length * vb.length:
                # Fallback natural: joelho dobra em torno de X local, cotovelo em torno de Z/X
                ref_world = Vector((1.0, 0.0, 0.0))
                bend_axis = ref_world - vb.normalized() * ref_world.dot(vb.normalized())
                if bend_axis.length < 1e-5:
                    bend_axis = Vector((0.0, 1.0, 0.0))
            bend_axis.normalize()

            # O ângulo é contado em volta do eixo: quem já passou de 180 graus dobrou para o lado errado e volta para o certo
            opening = math.atan2(bend_axis.dot(va.cross(vb)), va.dot(vb)) % math.tau
            q_bend = Quaternion(bend_axis, math.radians(target_max_deg - 3.0) - opening)
            old = pb_mid.matrix.copy()
            new = q_bend.to_matrix().to_4x4() @ old.to_3x3().to_4x4()
            new.translation = old.translation
            pb_mid.matrix = new
            _insert_rot_key(pb_mid, f)
            adjusted += 1
    finally:
        scene.frame_set(orig_frame, subframe=orig_sub)

    return {"adjusted_frames": adjusted, "bone": b_mid, "window": [f_start, f_end]}
