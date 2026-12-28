"""FixArcSmooth: adiciona leve curvatura orgânica em trechos quase retilíneos (arco_reto)."""
from __future__ import annotations

import math
from typing import Any

from ..models import Issue, RigMap
from .action_utils import get_bone_fcurves, refresh_frame, resolve_issue_bone_names, rewrite_window, without_modifiers


def apply_arc_smooth(
    context,
    arm,
    action,
    rig_map: RigMap,
    issue: Issue,
    arc_amplitude_ratio: float = 0.08,
) -> dict[str, Any]:
    """Introduz suave curvatura (ease perpendicular) no miolo de um trecho linear (`arco_reto`)."""
    slot = getattr(arm.animation_data, "action_slot", None) if arm is not None and arm.animation_data else None
    bones = resolve_issue_bone_names(arm, rig_map, issue)
    if not bones or action is None:
        return {"modified_curves": 0, "bones": []}

    f_start = int(issue.frame)
    f_end = int(issue.frame_end or issue.frame)
    span = f_end - f_start
    if span < 3:
        return {"modified_curves": 0, "bones": bones}

    modified = 0
    for bname in bones:
        curves = [fc for fc in get_bone_fcurves(action, bname, slot=slot) if not fc.data_path.endswith(".scale")]
        with without_modifiers(curves):
            for fc in curves:
                amp = abs(fc.evaluate(f_end) - fc.evaluate(f_start))
                if amp < 1e-4:
                    continue
                # Aplica apenas pequeno bias senoidal suave (preserva extremos f_start e f_end)
                bias = lambda f: amp * arc_amplitude_ratio * math.sin(math.pi * (f - f_start) / span)
                modified += rewrite_window(fc, {f: fc.evaluate(f) + bias(f) * (f_start < f < f_end) for f in range(f_start, f_end + 1)})

    if context is not None and getattr(context, "scene", None) is not None:
        refresh_frame(context.scene)
    return {"modified_curves": modified, "bones": bones, "window": [f_start, f_end]}
