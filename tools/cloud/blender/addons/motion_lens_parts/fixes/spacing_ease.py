"""FixSpacingEase: restaura desaceleração/aceleração suave (Ease-In/Out) em extremos robóticos e quebras de tangente."""
from __future__ import annotations

from typing import Any

from ..models import Issue, RigMap
from ..sampler import iter_action_fcurves
from .action_utils import get_bone_fcurves, refresh_frame, resolve_issue_bone_names


def apply_spacing_ease(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    slot = getattr(arm.animation_data, "action_slot", None) if arm.animation_data else None
    bones = resolve_issue_bone_names(arm, rig_map, issue)

    f_lo = int(issue.frame) - 4
    f_hi = int(issue.frame_end or issue.frame) + 4

    if bones:
        curves = [fc for b in bones for fc in get_bone_fcurves(action, b, slot=slot)]
    else:
        curves = list(iter_action_fcurves(action, slot))

    adjusted = 0
    for fc in curves:
        kps = fc.keyframe_points
        if len(kps) < 2:
            continue
        changed = False
        for idx, kp in enumerate(kps):
            fx = float(kp.co.x)
            if not (f_lo <= fx <= f_hi):
                continue
            if kp.interpolation != 'CONSTANT':  # pose segurada de propósito: em Bezier ela viraria rampa até a próxima chave
                kp.interpolation = 'BEZIER'
            # Primeiro ajusta para AUTO_CLAMPED para eliminar tangentes quebradas/lineares
            kp.handle_left_type = 'AUTO_CLAMPED'
            kp.handle_right_type = 'AUTO_CLAMPED'
            changed = True

        if changed:
            fc.update()
            # Alarga horizontalmente handles APENAS em extremos locais/bordas (preserva inclinação suave em chaves de passagem)
            for idx, kp in enumerate(kps):
                fx = float(kp.co.x)
                if not (f_lo <= fx <= f_hi):
                    continue
                cur_y = float(kp.co.y)
                is_extremum = (idx == 0) or (idx == len(kps) - 1)
                if not is_extremum:
                    dy_in = cur_y - float(kps[idx - 1].co.y)
                    dy_out = float(kps[idx + 1].co.y) - cur_y
                    is_extremum = (dy_in * dy_out) <= 0.0
                if not is_extremum:
                    continue
                kp.handle_left_type = 'FREE'
                kp.handle_right_type = 'FREE'
                if idx > 0:
                    prev_x = float(kps[idx - 1].co.x)
                    span_l = max(1.0, fx - prev_x)
                    kp.handle_left.x = fx - 0.52 * span_l
                    kp.handle_left.y = cur_y
                if idx + 1 < len(kps):
                    next_x = float(kps[idx + 1].co.x)
                    span_r = max(1.0, next_x - fx)
                    kp.handle_right.x = fx + 0.52 * span_r
                    kp.handle_right.y = cur_y
            fc.update()
            adjusted += 1

    refresh_frame(context.scene)
    return {"adjusted_curves": adjusted, "window": [f_lo, f_hi]}
