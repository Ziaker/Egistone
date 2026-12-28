"""FixScaleCleaner: remove desvios e overshoots de escala fora das janelas permitidas pelo contrato."""
from __future__ import annotations

from typing import Any

from ..contract import get_allowed_scale_frames_by_bone, load_contract
from ..models import Issue, RigMap
from .action_utils import get_bone_fcurves, refresh_frame, resolve_issue_bone_names
from ..sampler import action_span


def apply_scale_cleaner(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    scene = context.scene
    slot = getattr(arm.animation_data, "action_slot", None) if arm.animation_data else None
    contract = load_contract(scene)
    allowed_by_role = get_allowed_scale_frames_by_bone(contract)

    bones = resolve_issue_bone_names(arm, rig_map, issue)
    if not bones:
        return {"cleaned_curves": 0, "bones": []}

    role_for_bone = {m.bone_name: r for r, m in rig_map.roles.items()}
    for r, m in rig_map.roles.items():
        if m.control_bone:
            role_for_bone[m.control_bone] = r

    a_start, a_end = (int(round(x)) for x in action_span(action, slot))
    cleaned = 0

    for bname in bones:
        role = role_for_bone.get(bname, issue.bone)
        allowed = allowed_by_role.get(role, set())
        scale_fcs = get_bone_fcurves(action, bname, prop_filter="scale", slot=slot)

        for fc in scale_fcs:
            changed = False
            # 1. Corrige chaves existentes fora da janela permitida
            for kp in fc.keyframe_points:
                f = int(round(kp.co.x))
                if f not in allowed and abs(kp.co.y - 1.0) > 1e-4:
                    kp.co.y = 1.0
                    kp.handle_left_type = 'AUTO_CLAMPED'
                    kp.handle_right_type = 'AUTO_CLAMPED'
                    changed = True

            # 2. Crava bordas imediatamente fora das janelas permitidas com AUTO_CLAMPED para impedir overshoot Bezier
            if allowed:
                sorted_allowed = sorted(allowed)
                border_candidates = {sorted_allowed[0] - 1, sorted_allowed[-1] + 1}
                for f_a in sorted_allowed:
                    if (f_a - 1) not in allowed:
                        border_candidates.add(f_a - 1)
                    if (f_a + 1) not in allowed:
                        border_candidates.add(f_a + 1)
                for fb in sorted(border_candidates):
                    if a_start <= fb <= a_end and fb not in allowed:
                        kp = fc.keyframe_points.insert(float(fb), 1.0)
                        kp.interpolation = 'BEZIER'
                        kp.handle_left_type = 'AUTO_CLAMPED'
                        kp.handle_right_type = 'AUTO_CLAMPED'
                        changed = True

            # 3. Varre qualquer frame residual fora da janela cujo overshoot ainda passe da tolerância
            for f in range(a_start, a_end + 1):
                if f not in allowed and abs(float(fc.evaluate(f)) - 1.0) > 0.005:
                    kp = fc.keyframe_points.insert(float(f), 1.0)
                    kp.interpolation = 'BEZIER'
                    kp.handle_left_type = 'AUTO_CLAMPED'
                    kp.handle_right_type = 'AUTO_CLAMPED'
                    changed = True

            if changed:
                for kp in fc.keyframe_points:
                    kp.handle_left_type = 'AUTO_CLAMPED'
                    kp.handle_right_type = 'AUTO_CLAMPED'
                fc.update()
                cleaned += 1

    refresh_frame(scene)
    return {"cleaned_curves": cleaned, "bones": bones}
