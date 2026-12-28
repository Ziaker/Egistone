"""Detectores de arcos 3D, quebras de tangente e Overlap / Follow-Through em cadeias cinemáticas."""
from __future__ import annotations

import math
from typing import Any

import numpy as np

from ..models import CATEGORY_ARCS_OVERLAP, Issue, RigMap
from ..rig_resolver import EXTRA_ROLES
from ..sampler import SampleBuffer
from .kinematics import velocity_breaks


_SECONDARY = ("Tail", "Secondary_", "Chain_")


def _best_lag_correlation_vec(vel_parent: np.ndarray, vel_child: np.ndarray, max_lag: int = 5) -> tuple[int, float]:
    """Encontra o lag tau em [-max_lag..+max_lag] que maximiza <vel_parent[t - tau], vel_child[t]> em 3D.
    Preserva direção e fase em oscilações planares e elípticas 3D. tau > 0 = follow-through saudável.
    """
    n = len(vel_parent)
    if n < max_lag * 2 + 3:
        max_lag = max(1, (n - 3) // 2)
    p = vel_parent - np.mean(vel_parent, axis=0, keepdims=True)
    c = vel_child - np.mean(vel_child, axis=0, keepdims=True)
    if float(np.linalg.norm(p)) < 1e-7 or float(np.linalg.norm(c)) < 1e-7:
        return 0, 0.0

    best_lag = 0
    best_corr = -2.0
    for tau in range(-max_lag, max_lag + 1):
        if tau >= 0:
            a = p[: n - tau]
            b = c[tau:]
        else:
            a = p[-tau:]
            b = c[: n + tau]
        denom = float(np.linalg.norm(a) * np.linalg.norm(b))
        if denom < 1e-8:
            continue
        corr = float(np.sum(a * b) / denom)
        if corr > best_corr:
            best_corr = corr
            best_lag = tau
    return best_lag, best_corr


def analyze_arcs_and_overlap(
    buf: SampleBuffer,
    rig_map: RigMap,
    speed: dict[str, np.ndarray],
    cfg: dict[str, Any],
) -> tuple[dict[str, list[float]], dict[str, dict[str, Any]], dict[str, str], list[Issue]]:
    frames = buf.frames
    n = len(frames)
    issues: list[Issue] = []

    arc_break = float(cfg["arc_break_angle"])
    arc_straight = float(cfg["arc_straight_angle"])
    arc_straight_frames = int(cfg["arc_straight_frames"])
    tan_ratio_limit = float(cfg["tangent_break_ratio"])
    dir_min = float(cfg.get("direction_min", 0.015))
    extra_min = float(cfg["extra_motion_min"])
    still = float(cfg["pause_speed"])
    size, step = float(cfg.get("body_scale", 1.0)), float(cfg.get("frame_step", 1.0))
    overlap_corr_limit = float(cfg.get("overlap_corr", 0.94))

    keyed_frames = buf.keyed_frames
    arc_curvature: dict[str, list[float]] = {}

    # 1. Curvatura dos arcos 3D e quebras de velocidade junto às chaves
    for role in ("Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"):
        pts = buf.positions.get(role)
        if pts is None:
            continue
        values = [0.0] * n
        straight_run = 0
        _, alone = velocity_breaks(np.diff(pts, axis=0, prepend=pts[:1]), tan_ratio_limit)
        for i in range(2, n):
            v0 = pts[i - 1] - pts[i - 2]
            v1 = pts[i] - pts[i - 1]
            l0 = float(np.linalg.norm(v0))
            l1 = float(np.linalg.norm(v1))
            if l0 < 1e-7 or l1 < 1e-7:
                continue
            cos_val = max(-1.0, min(1.0, float(np.dot(v0, v1) / (l0 * l1))))
            angle = math.degrees(math.acos(cos_val))
            values[i] = angle

            # Só sinaliza quebra de arco quando há deslocamento real acima do ruído/repouso (dir_min)
            if l0 >= dir_min and l1 >= dir_min and angle > arc_break:
                issues.append(Issue(
                    frame=int(frames[i]),
                    kind="arco",
                    category=CATEGORY_ARCS_OVERLAP,
                    bone=role,
                    score=angle / max(arc_break, 1e-6),
                    detail=f"quebra de curvatura {angle:.1f} graus",
                    fix_ids=["fix_pop_smooth"],
                ))

            if l0 >= dir_min * 0.5 and l1 >= dir_min * 0.5:
                straight_run = straight_run + 1 if angle < arc_straight else 0
            else:
                straight_run = 0
            if straight_run == arc_straight_frames:
                issues.append(Issue(
                    frame=int(frames[i - straight_run + 1]),
                    frame_end=int(frames[i]),
                    kind="arco_reto",
                    category=CATEGORY_ARCS_OVERLAP,
                    bone=role,
                    score=0.8,
                    detail=f"{straight_run} frames quase retilineos",
                    fix_ids=["fix_arc_smooth"],
                ))

            # Acelerar em vários quadros seguidos não é quebra, nem sair do repouso: ali o ruído do float decidia o alerta
            if int(frames[i - 1]) in keyed_frames and alone[i] and max(l0, l1) >= dir_min and min(l0, l1) >= still:
                ratio = abs(l1 - l0) / max(l0, l1, 1e-8)
                if ratio > tan_ratio_limit:
                    issues.append(Issue(
                        frame=int(frames[i - 1]),
                        kind="tangente",
                        category=CATEGORY_ARCS_OVERLAP,
                        bone=role,
                        score=ratio / max(tan_ratio_limit, 1e-6),
                        detail=f"mudanca de velocidade {ratio * 100.0:.0f}% junto a chave",
                        fix_ids=["fix_spacing_ease"],
                    ))
        arc_curvature[role] = values

    # 2. Ossos extras / secundários (compatibilidade legada + detecção de rigidez)
    extra_status: dict[str, str] = {}
    hips_motion = float(np.sum(speed["Hips"])) if "Hips" in speed else 0.0
    for role in EXTRA_ROLES:
        if role not in speed:
            extra_status[role] = "ausente"
            continue
        travel = float(np.sum(speed[role]))
        extra_status[role] = f"movimento_total={travel:.4f}"
        if hips_motion > extra_min and travel < extra_min:
            issues.append(Issue(
                frame=int(frames[0]),
                frame_end=int(frames[-1]),
                kind="osso_extra_estatico",
                category=CATEGORY_ARCS_OVERLAP,
                bone=role,
                score=1.1,
                detail="corpo se move, mas o osso quase nao responde",
                fix_ids=["fix_chain_overlap"],
            ))

    # 3. Overlap & Follow-Through por cadeia cinemática descoberta no RigMap
    chain_lags: dict[str, dict[str, Any]] = {}
    if n >= 6:
        for chain_name, bone_seq in rig_map.chains.items():
            valid_bones = [b for b in bone_seq if b in buf.bone_positions]
            if len(valid_bones) < 3:
                continue

            # Calcula a derivada direcional 3D d(unit_dir)/dt de cada segmento (preserva fase e sinal em 3D)
            seg_dir_vels: list[tuple[str, np.ndarray, float]] = []
            joints = [(b, buf.bone_positions[b]) for b in valid_bones]
            # O último osso só gira a própria ponta: sem ela, um chicote na ponta passaria por cauda dura
            tip = next((buf.tails[role] for role, bone in buf.roles.items() if bone == valid_bones[-1] and role in buf.tails), None)
            if tip is not None and chain_name.startswith(_SECONDARY):
                joints.append((valid_bones[-1], tip))
            for (_, p_a), (b_b, p_b) in zip(joints, joints[1:]):
                vec = p_b - p_a
                norms = np.linalg.norm(vec, axis=1, keepdims=True)
                if float(np.min(norms)) < 1e-6 * size:
                    continue
                unit_dir = vec / np.maximum(norms, 1e-8)
                d_unit = np.zeros_like(unit_dir)
                d_unit[1:] = unit_dir[1:] - unit_dir[:-1]
                travel_rad = float(np.sum(np.linalg.norm(d_unit, axis=1)))
                seg_dir_vels.append((b_b, d_unit, travel_rad))

            if len(seg_dir_vels) < 2:
                continue

            is_secondary_chain = chain_name.startswith(_SECONDARY)
            pair_lags: list[int] = []
            pair_corrs: list[float] = []
            child_motions = [tr for _, _, tr in seg_dir_vels]

            # Se é uma cadeia secundária presa ao quadril que translada, mas sem girar nada em relação ao pai
            if is_secondary_chain and hips_motion > extra_min * 2.5 and max(child_motions[1:], default=0.0) < 0.025:
                target_label = valid_bones[1]
                chain_lags[chain_name] = {"avg_lag_frames": 0.0, "avg_corr": 1.0, "status": "rigida"}
                issues.append(Issue(
                    frame=int(frames[0]),
                    frame_end=int(frames[-1]),
                    kind="sem_overlap",
                    category=CATEGORY_ARCS_OVERLAP,
                    bone=chain_name,
                    score=1.35,
                    detail=f"cadeia {chain_name} move em bloco rigido sem follow-through",
                    fix_ids=["fix_chain_overlap"],
                    metadata={"chain": valid_bones, "target_bone": target_label},
                ))
                continue

            for idx_s in range(len(seg_dir_vels) - 1):
                _, v_parent, tr_p = seg_dir_vels[idx_s]
                _, v_child, tr_c = seg_dir_vels[idx_s + 1]
                if tr_p < 0.04 or tr_c < 0.04:
                    continue
                lag, corr = _best_lag_correlation_vec(v_parent, v_child, max_lag=max(1, round(5 / step)))
                pair_lags.append(lag)
                pair_corrs.append(corr)

            if pair_lags:
                avg_lag = sum(pair_lags) / len(pair_lags)
                avg_corr = sum(pair_corrs) / len(pair_corrs)
                pair_24 = [round(lag * step) for lag in pair_lags]       # os limites do atraso são em quadros de 24 q/s
                lag_24 = sum(pair_24) / len(pair_24)
                status = "follow_through" if lag_24 >= 0.5 else ("sincrono" if abs(lag_24) < 0.5 else "invertido")
                chain_lags[chain_name] = {
                    "avg_lag_frames": round(avg_lag, 2),
                    "avg_corr": round(avg_corr, 3),
                    "status": status,
                }
                if is_secondary_chain and not any(pair_24) and avg_corr >= overlap_corr_limit:
                    issues.append(Issue(
                        frame=int(frames[0]),
                        frame_end=int(frames[-1]),
                        kind="sem_overlap",
                        category=CATEGORY_ARCS_OVERLAP,
                        bone=chain_name,
                        score=1.25,
                        detail=f"cadeia {chain_name} oscila com 0 frames de defasagem (corr {avg_corr:.2f})",
                        fix_ids=["fix_chain_overlap"],
                        metadata={"chain": valid_bones},
                    ))
                elif is_secondary_chain and lag_24 <= -1.0 and avg_corr >= 0.75:
                    issues.append(Issue(
                        frame=int(frames[0]),
                        frame_end=int(frames[-1]),
                        kind="drag_invertido",
                        category=CATEGORY_ARCS_OVERLAP,
                        bone=chain_name,
                        score=1.15,
                        detail=f"ponta da cadeia {chain_name} lidera a base ({avg_lag:.1f} frames)",
                        fix_ids=["fix_chain_overlap"],
                        metadata={"chain": valid_bones},
                    ))

    return arc_curvature, chain_lags, extra_status, issues
