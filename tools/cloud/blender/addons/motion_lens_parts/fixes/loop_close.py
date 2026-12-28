"""FixLoopClose: fecha loop aberto de ciclo de locomoção ajustando as FCurves da Action clonada."""
from __future__ import annotations

from typing import Any

from mathutils import Vector

from ..models import Issue, RigMap
from ..sampler import action_span, iter_action_fcurves
from .action_utils import quat_side, refresh_frame, repeated_pose, rewrite_window, without_modifiers


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _ground_travel(context, arm, rig_map, first: int, last: int) -> dict[str, Vector]:
    """Por osso, quanto o canal de posição dele pode terminar longe do começo: o que o corpo andou no chão.

    O chão é o do mundo, não os eixos do osso: num rig Mixamo o passo está no Z local. Vale para o quadril, para os pais dele e
    para os controles soltos, como o de um pé IK, que andam com o corpo sem ser filhos dele.
    """
    scene = context.scene
    frame, subframe = scene.frame_current, scene.frame_subframe
    heads, locations = [], []
    try:
        for f in (first, last):
            scene.frame_set(f)
            context.view_layer.update()
            heads.append({pb.name: pb.head.copy() for pb in arm.pose.bones})
            locations.append({pb.name: pb.location.copy() for pb in arm.pose.bones})
        world = arm.matrix_world.to_3x3()
        axes = {pb.name: world @ (pb.matrix @ pb.matrix_basis.inverted_safe()).to_3x3() for pb in arm.pose.bones}
    finally:
        scene.frame_set(frame, subframe=subframe)

    flat = lambda v: Vector((v.x, v.y, 0.0))
    walked = lambda pb: flat(world @ (heads[1][pb.name] - heads[0][pb.name]))
    hips = [arm.pose.bones[n] for n in {rig_map.bone_for("Hips"), rig_map.control_for("Hips")} if n and n in arm.pose.bones]
    trunk = {pb.name for h in hips for pb in (h, *h.parent_recursive)}
    out = {}
    for pb in arm.pose.bones:
        own = flat(axes[pb.name] @ (locations[1][pb.name] - locations[0][pb.name]))
        if pb.name not in trunk:
            if not hips or trunk & {p.name for p in pb.parent_recursive if p in hips}:
                continue
            body = walked(hips[0]) - (walked(pb.parent) if pb.parent else Vector((0.0, 0.0, 0.0)))
            if (own - body).length >= own.length:       # o controle ficou no lugar: não anda com o corpo
                continue
            own = body
        out[pb.name] = axes[pb.name].inverted_safe() @ own
    return out


def apply_loop_close(
    context,
    arm,
    action,
    rig_map: RigMap,
    issue: Issue,
    blend_frames: int = 6,
) -> dict[str, Any]:
    blend = int(blend_frames)
    if action is None or blend <= 0:
        return {"modified_curves": 0, "blend_frames": max(0, blend)}

    slot = getattr(arm.animation_data, "action_slot", None) if arm is not None and arm.animation_data else None
    f_start, f_end = (int(round(x)) for x in action_span(action, slot))
    if f_end <= f_start:
        return {"modified_curves": 0, "blend_frames": blend}

    eff_blend = min(blend, f_end - f_start)
    window_start = f_end - eff_blend

    curves = [fc for fc in iter_action_fcurves(action, slot) if fc.data_path.startswith('pose.bones[') and len(fc.keyframe_points) >= 2]
    travel = _ground_travel(context, arm, rig_map, f_start, f_end)
    with without_modifiers(curves):
        # Todas as contas antes da primeira troca: o sinal de um quaternion sai das quatro curvas juntas
        plan = []
        for fc, target in zip(curves, repeated_pose(curves, f_start, f_end)):
            bone, _, channel = fc.data_path.removeprefix('pose.bones["').rpartition('"].')
            if channel == "location" and bone in travel:
                target += travel[bone][fc.array_index]
            diff = fc.evaluate(f_end) - target
            if abs(diff) <= 1e-4:
                continue
            side = lambda f: quat_side(curves, fc.data_path, f_end, f) if channel == "rotation_quaternion" else 1.0
            plan.append((fc, {f: fc.evaluate(f) - side(f) * diff * _smoothstep((f - window_start) / eff_blend) for f in range(window_start, f_end + 1)}))
        modified = sum(rewrite_window(fc, values) for fc, values in plan)

    refresh_frame(context.scene)

    return {
        "modified_curves": modified,
        "blend_frames": blend,
    }
