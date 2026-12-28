"""Detectores de orientação: salto angular, flip de sinal quaternion, Euler 360° flip, Gimbal Lock e IK Pole Flip."""
from __future__ import annotations

import math
from typing import Any

from mathutils import Euler
import numpy as np

from ..models import CATEGORY_RIG_HYGIENE, Issue
from ..sampler import SampleBuffer


_MIDDLE_AXIS_INDEX: dict[str, int] = {
    "XYZ": 1,  # Y
    "ZYX": 1,  # Y
    "XZY": 2,  # Z
    "YZX": 2,  # Z
    "YXZ": 0,  # X
    "ZXY": 0,  # X
}


def analyze_orientation(buf: SampleBuffer, cfg: dict[str, Any]) -> list[Issue]:
    frames = buf.frames
    n = len(frames)
    issues: list[Issue] = []

    rot_jump = float(cfg["rotation_jump"])
    gimbal_limit = float(cfg.get("gimbal_angle", 83.0))
    turning = 2.5 * float(cfg.get("frame_step", 1.0))

    for role, quats in buf.rotations.items():
        if n < 2:
            continue
        # 1. Saltos angulares em espaço de mundo e troca de sinal de quaternion
        dots = np.einsum("ij,ij->i", quats[:-1], quats[1:])
        clamped = np.clip(np.abs(dots), 0.0, 1.0)
        degrees = np.degrees(2.0 * np.arccos(clamped))

        for rel_i in np.where(degrees > rot_jump)[0]:
            i = int(rel_i) + 1
            deg = float(degrees[rel_i])
            issues.append(Issue(
                frame=int(frames[i]),
                kind="rotacao",
                category=CATEGORY_RIG_HYGIENE,
                bone=role,
                score=deg / max(rot_jump, 1e-6),
                detail=f"salto angular {deg:.1f} graus/frame",
                fix_ids=["fix_pop_smooth"],
                metadata={"degrees": deg},
            ))

        # Troca real de sinal de hemisfério nas FCurves brutas de rotation_quaternion
        raw_quat = buf.raw_quat_fcurves.get(role)
        if raw_quat is not None and len(raw_quat) == n and buf.rotation_modes.get(role) == "QUATERNION":
            q_norms = np.linalg.norm(raw_quat, axis=1, keepdims=True)
            q_unit = raw_quat / np.maximum(q_norms, 1e-8)
            q_dots = np.einsum("ij,ij->i", q_unit[:-1], q_unit[1:])
            valid_q = (q_norms[:-1, 0] > 1e-5) & (q_norms[1:, 0] > 1e-5)
            for rel_i in np.where(valid_q & (q_dots < -0.25))[0]:
                i = int(rel_i) + 1
                issues.append(Issue(
                    frame=int(frames[i]),
                    kind="quat_sign",
                    category=CATEGORY_RIG_HYGIENE,
                    bone=role,
                    score=0.6,
                    detail="troca de sinal do quaternion; pode quebrar interpolacao na exportacao",
                    fix_ids=["fix_euler_filter"],
                ))

        # 2. Descontinuidade 360 graus nas FCurves brutas de rotation_euler
        rot_mode = buf.rotation_modes.get(role, "QUATERNION")
        raw_eul = buf.raw_euler_fcurves.get(role)
        if raw_eul is not None and len(raw_eul) == n and rot_mode not in ("QUATERNION", "AXIS_ANGLE"):
            eul_diffs = np.degrees(np.abs(np.diff(raw_eul, axis=0)))
            max_axis_jump = np.max(eul_diffs, axis=1)
            for rel_i in np.where(max_axis_jump > 170.0)[0]:
                i = int(rel_i) + 1
                jump_deg = float(max_axis_jump[rel_i])
                axis_idx = int(np.argmax(eul_diffs[rel_i]))
                axis_name = ("X", "Y", "Z")[axis_idx]
                issues.append(Issue(
                    frame=int(frames[i]),
                    kind="euler_flip",
                    category=CATEGORY_RIG_HYGIENE,
                    bone=role,
                    score=max(1.8, jump_deg / 120.0),
                    detail=f"salto de {jump_deg:.1f} graus na FCurve Euler {axis_name} (wrap 360)",
                    fix_ids=["fix_euler_filter"],
                    metadata={"axis": axis_name, "jump_degrees": jump_deg},
                ))

        # 3. Gimbal Lock (eixo central próximo de múltiplos ímpares de ±90°: ±90°, ±270° durante rotação ativa)
        mid_axis = _MIDDLE_AXIS_INDEX.get(rot_mode)
        if mid_axis is not None:
            eul_series = buf.local_eulers.get(role)      # a pose, e não só as curvas: o eixo parado a 90 pode não ter chave
            if eul_series is not None:
                # arcsin(|sin(theta)|) mapeia 0°/180°/360° -> 0° e ±90°/±270° -> 90° sem falsos positivos em 180°
                mid_deg = np.degrees(np.arcsin(np.clip(np.abs(np.sin(eul_series[:, mid_axis])), 0.0, 1.0)))
                # Agrupa janelas contíguas em risco de gimbal lock com movimento ativo
                in_gimbal = mid_deg >= gimbal_limit
                if in_gimbal.any():
                    local = [Euler(row, rot_mode).to_quaternion() for row in eul_series]     # o giro do próprio osso, não o do corpo
                    own = [math.degrees(2.0 * math.acos(min(1.0, abs(a.dot(b))))) for a, b in zip(local, local[1:])]
                    in_gimbal &= np.concatenate(([False], np.array(own) > turning))
                run_s = None
                peak_deg = 0.0
                for i in range(n):
                    if in_gimbal[i]:
                        if run_s is None:
                            run_s = i
                            peak_deg = float(mid_deg[i])
                        else:
                            peak_deg = max(peak_deg, float(mid_deg[i]))
                    elif run_s is not None:
                        axis_letter = ("X", "Y", "Z")[mid_axis]
                        issues.append(Issue(
                            frame=int(frames[run_s]),
                            frame_end=int(frames[i - 1]),
                            kind="gimbal_lock",
                            category=CATEGORY_RIG_HYGIENE,
                            bone=role,
                            score=1.2 + max(0.0, peak_deg - gimbal_limit) / 5.0,
                            detail=f"eixo central {axis_letter} ({rot_mode}) a {peak_deg:.1f} graus (risco de gimbal)",
                        ))
                        run_s = None
                if run_s is not None:
                    axis_letter = ("X", "Y", "Z")[mid_axis]
                    issues.append(Issue(
                        frame=int(frames[run_s]),
                        frame_end=int(frames[n - 1]),
                        kind="gimbal_lock",
                        category=CATEGORY_RIG_HYGIENE,
                        bone=role,
                        score=1.2 + max(0.0, peak_deg - gimbal_limit) / 5.0,
                        detail=f"eixo central {axis_letter} ({rot_mode}) a {peak_deg:.1f} graus (risco de gimbal)",
                    ))

    # 4. IK Pole Vector Flip (inversão brusca do plano de dobra de cotovelo/joelho)
    triplets = (
        ("LeftArm", "LeftForeArm", "LeftHand", "LeftElbow"),
        ("RightArm", "RightForeArm", "RightHand", "RightElbow"),
        ("LeftUpLeg", "LeftLeg", "LeftFoot", "LeftKnee"),
        ("RightUpLeg", "RightLeg", "RightFoot", "RightKnee"),
    )
    for r_root, r_mid, r_tip, label in triplets:
        if not all(r in buf.positions for r in (r_root, r_mid, r_tip)):
            continue
        p_root = buf.positions[r_root]
        p_mid = buf.positions[r_mid]
        p_tip = buf.positions[r_tip]
        u = p_root - p_mid
        v = p_tip - p_mid
        lu = np.linalg.norm(u, axis=1)
        lv = np.linalg.norm(v, axis=1)
        normals = np.cross(u, v)
        ln = np.linalg.norm(normals, axis=1)

        for i in range(1, n):
            if lu[i] < 1e-5 or lv[i] < 1e-5 or lu[i - 1] < 1e-5 or lv[i - 1] < 1e-5:
                continue
            sin_prev = ln[i - 1] / (lu[i - 1] * lv[i - 1])
            sin_curr = ln[i] / (lu[i] * lv[i])
            # Só avalia quando o membro possui flexão real (> ~16 graus longe de 0/180)
            if sin_prev < 0.28 or sin_curr < 0.28:
                continue
            n0 = normals[i - 1] / ln[i - 1]
            n1 = normals[i] / ln[i]
            ndot = float(np.dot(n0, n1))
            if ndot < -0.5:
                angle_flip = math.degrees(math.acos(max(-1.0, min(1.0, ndot))))
                issues.append(Issue(
                    frame=int(frames[i]),
                    kind="pole_flip",
                    category=CATEGORY_RIG_HYGIENE,
                    bone=label,
                    score=max(1.8, angle_flip / 90.0),
                    detail=f"inversao brusca do plano de dobra ({angle_flip:.0f} graus)",
                    fix_ids=["fix_pop_smooth"],
                ))

    return issues
