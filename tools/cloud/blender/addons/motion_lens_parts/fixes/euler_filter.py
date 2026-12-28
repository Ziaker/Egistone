"""FixEulerFilter: unwrapping contínuo de FCurves Euler (±360°) e continuidade de hemisfério de Quaternions."""
from __future__ import annotations

import math
from typing import Any

from ..models import Issue, RigMap
from .action_utils import get_bone_fcurves, refresh_frame, resolve_issue_bone_names


def apply_euler_filter(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    slot = getattr(arm.animation_data, "action_slot", None) if arm.animation_data else None
    bones = resolve_issue_bone_names(arm, rig_map, issue)
    if not bones:
        bones = [pb.name for pb in arm.pose.bones]

    unwrapped_curves = 0
    flipped_quats = 0

    for bname in bones:
        # 1. Euler Unwrap (±2*pi)
        euler_fcs = get_bone_fcurves(action, bname, prop_filter="rotation_euler", slot=slot)
        for fc in euler_fcs:
            kps = fc.keyframe_points
            if len(kps) < 2:
                continue
            # Só é troca de volta o que salta de um quadro para o outro; 360 graus ao longo de vários quadros é giro que se vê
            offset, before = 0.0, kps[0]
            prev_y = float(before.co.y)
            changed = False
            for kp in kps[1:]:
                cur_y = float(kp.co.y)
                if kp.co.x - before.co.x < 1.5 or before.interpolation == 'CONSTANT':
                    offset -= round((cur_y - prev_y) / math.tau) * math.tau
                if offset:
                    kp.co.y += offset
                    kp.handle_left.y += offset
                    kp.handle_right.y += offset
                    changed = True
                before, prev_y = kp, cur_y
            if changed:
                fc.update()
                unwrapped_curves += 1

        # 2. Quaternion Sign Continuity (dot(q_{k-1}, q_k) >= 0)
        quat_fcs = get_bone_fcurves(action, bname, prop_filter="rotation_quaternion", slot=slot)
        by_idx = {int(fc.array_index): fc for fc in quat_fcs}
        if len(by_idx) == 4 and all(i in by_idx for i in range(4)):
            # Coleta todos os frames chaveados nas 4 componentes
            all_frames = sorted({int(round(kp.co.x)) for fc in by_idx.values() for kp in fc.keyframe_points})
            if len(all_frames) >= 2:
                prev_q = [float(by_idx[c].evaluate(all_frames[0])) for c in range(4)]
                q_changed = False
                for f in all_frames[1:]:
                    cur_q = [float(by_idx[c].evaluate(f)) for c in range(4)]
                    dot = sum(a * b for a, b in zip(prev_q, cur_q))
                    if dot < 0.0:
                        cur_q = [-v for v in cur_q]
                        for c in range(4):
                            fc = by_idx[c]
                            for kp in fc.keyframe_points:
                                if abs(kp.co.x - f) < 0.45:
                                    kp.co.y = -kp.co.y
                                    kp.handle_left.y = -kp.handle_left.y
                                    kp.handle_right.y = -kp.handle_right.y
                        q_changed = True
                        flipped_quats += 1
                    prev_q = cur_q
                if q_changed:
                    for fc in by_idx.values():
                        fc.update()

    refresh_frame(context.scene)
    return {
        "unwrapped_euler_curves": unwrapped_curves,
        "flipped_quaternions": flipped_quats,
        "bones": bones,
    }
