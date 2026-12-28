"""FixPopSmooth: suavização local cúbica / Hermite para pops, reversões bruscas e quebras de arco."""
from __future__ import annotations

import math
from typing import Any

from ..models import Issue, RigMap
from .action_utils import get_bone_fcurves, quat_side, refresh_frame, resolve_issue_bone_names, rewrite_window, without_modifiers
from ..sampler import action_span


def _hermite_interp(t: float, y0: float, y1: float, m0: float, m1: float) -> float:
    t2 = t * t
    t3 = t2 * t
    h00 = 2.0 * t3 - 3.0 * t2 + 1.0
    h10 = t3 - 2.0 * t2 + t
    h01 = -2.0 * t3 + 3.0 * t2
    h11 = t3 - t2
    return h00 * y0 + h10 * m0 + h01 * y1 + h11 * m1


def apply_pop_smooth(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    scene = context.scene
    slot = getattr(arm.animation_data, "action_slot", None) if arm.animation_data else None
    bones = resolve_issue_bone_names(arm, rig_map, issue)
    if not bones:
        return {"modified_curves": 0, "bones": []}

    a_start, a_end = (int(round(x)) for x in action_span(action, slot))

    # Janela ao redor da descontinuidade: âncoras em [f0 - 2] e [f1 + 2]
    center_s = max(a_start, int(issue.frame) - 1)
    center_e = min(a_end, int(issue.frame_end or issue.frame) + 1)
    anchor_left = max(a_start, center_s - 2)
    anchor_right = min(a_end, center_e + 2)
    if anchor_right <= anchor_left + 1:
        return {"modified_curves": 0, "bones": bones}

    modified = 0
    span = float(anchor_right - anchor_left)

    # Derivadas externas, fora da zona contaminada pelo pop
    left_probe = max(a_start, anchor_left - 1)
    right_probe = min(a_end, anchor_right + 1)

    for bname in bones:
        curves = [fc for fc in get_bone_fcurves(action, bname, slot=slot) if not fc.data_path.endswith(".scale")]
        with without_modifiers(curves):
            smooth: list[dict[int, float]] = []
            for fc in curves:
                # Quaternion de sinal trocado na outra âncora é a mesma pose: sem isto o miolo passaria pelo zero e o osso rodopiaria
                turned = fc.data_path.endswith("rotation_quaternion")
                read = lambda f: fc.evaluate(f) * (quat_side(curves, fc.data_path, anchor_left, f) if turned else 1.0)
                y0, y1 = read(anchor_left), read(anchor_right)
                m0 = (y0 - read(left_probe)) * span if anchor_left > left_probe else (y1 - y0)
                m1 = (read(right_probe) - y1) * span if right_probe > anchor_right else (y1 - y0)
                values = {f: _hermite_interp((f - anchor_left) / span, y0, y1, m0, m1) for f in range(anchor_left, anchor_right)}
                smooth.append({**values, anchor_right: fc.evaluate(anchor_right)})

            # Renormaliza os quaternions do miolo; as âncoras ficam como estavam
            quat = [values for fc, values in zip(curves, smooth) if fc.data_path.endswith("rotation_quaternion")]
            if len(quat) == 4:
                for f in range(anchor_left + 1, anchor_right):
                    size = math.sqrt(sum(values[f] ** 2 for values in quat))
                    if size > 1e-8:
                        for values in quat:
                            values[f] /= size
            modified += sum(rewrite_window(fc, values) for fc, values in zip(curves, smooth))

    refresh_frame(scene)
    return {
        "modified_curves": modified,
        "bones": bones,
        "window": [anchor_left, anchor_right],
    }
