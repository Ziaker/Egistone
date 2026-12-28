"""Detectores cinemáticos: velocidade, aceleração, jerk, pops, reversões, spacing/ease, pausas e uniformidade."""
from __future__ import annotations

import statistics
from typing import Any

import numpy as np

from ..models import CATEGORY_RIG_HYGIENE, CATEGORY_TIMING, Issue
from ..sampler import SampleBuffer
from ..squash_stretch import is_squash_run


ENERGY_WEIGHTS: dict[str, float] = {
    "Hips": 0.42,
    "Head": 0.14,
    "LeftHand": 0.07,
    "RightHand": 0.07,
    "LeftFoot": 0.15,
    "RightFoot": 0.15,
}


def _median_mad_np(arr: np.ndarray) -> tuple[float, float]:
    if arr.size == 0:
        return 0.0, 0.0
    med = float(np.median(arr))
    mad = float(np.median(np.abs(arr - med)))
    return med, mad


def velocity_breaks(velocity: np.ndarray, ratio: float) -> tuple[np.ndarray, np.ndarray]:
    """Quanto a velocidade muda em cada quadro, e se ela muda de uma vez só: o quadro vizinho não acelera nem freia para o mesmo lado."""
    change = np.diff(velocity, axis=0, prepend=np.zeros((1, 3)))
    size = np.linalg.norm(change, axis=1)
    pair = np.einsum("ij,ij->i", change[:-1], change[1:])
    beside = np.maximum(np.append(pair, 0.0), np.insert(pair, 0, 0.0))
    return size, beside < (1.0 - ratio) * size ** 2


def analyze_kinematics(
    buf: SampleBuffer,
    cfg: dict[str, Any],
    allowed_scale_frames: dict[str, set[int]] | None = None,
    suppress_translation_pause: bool = False,
) -> tuple[
    dict[str, np.ndarray],
    dict[str, np.ndarray],
    dict[str, np.ndarray],
    dict[str, np.ndarray],
    np.ndarray,
    list[Issue],
]:
    frames = buf.frames
    n = len(frames)
    allowed_scale_frames = allowed_scale_frames or {}

    speed: dict[str, np.ndarray] = {}
    acceleration: dict[str, np.ndarray] = {}
    jerk: dict[str, np.ndarray] = {}
    height: dict[str, np.ndarray] = {}
    issues: list[Issue] = []

    pop_min = float(cfg["pop_min"])
    pop_mad = float(cfg["pop_mad"])
    dir_min = float(cfg["direction_min"])
    dir_dot = float(cfg["direction_dot"])
    scale_tol = float(cfg["scale_tolerance"])
    ease_ratio_limit = float(cfg.get("ease_ratio", 0.92))
    jump_ratio = float(cfg["tangent_break_ratio"])
    size, step = float(cfg.get("body_scale", 1.0)), float(cfg.get("frame_step", 1.0))

    ease_candidate_roles = {"Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"}

    for role, pts in buf.positions.items():
        height[role] = pts[:, 2].copy()
        vel_vec = np.zeros_like(pts)
        vel_vec[1:] = pts[1:] - pts[:-1]
        spd = np.linalg.norm(vel_vec, axis=1)
        speed[role] = spd

        acc_vec = np.zeros_like(pts)
        if n >= 3:
            acc_vec[2:] = vel_vec[2:] - vel_vec[1:-1]
        acc = np.linalg.norm(acc_vec, axis=1)
        acceleration[role] = acc

        jrk_vec = np.zeros_like(pts)
        if n >= 4:
            jrk_vec[3:] = acc_vec[3:] - acc_vec[2:-1]
        jrk = np.linalg.norm(jrk_vec, axis=1)
        jerk[role] = jrk

        # 1. Pop: trecho rápido demais em que a velocidade entra, muda ou sai de um quadro para o outro. O pé que
        # acelera e freia no passo é rápido, mas contínuo. Antes do primeiro quadro, vale o repouso
        nonzero = spd[1:]
        med, mad = _median_mad_np(nonzero)
        pop_threshold = max(pop_min, med + pop_mad * max(mad, 1e-6))
        change, alone = velocity_breaks(vel_vec, jump_ratio)
        abrupt = alone & (change > np.maximum(pop_min, jump_ratio * np.maximum(spd, np.concatenate(([0.0], spd[:-1])))))
        pop_indices = np.where(spd > pop_threshold)[0]
        runs = np.split(pop_indices, np.where(np.diff(pop_indices) > 1)[0] + 1) if pop_indices.size else []
        for i in (i for run in runs if abrupt[run[0]:run[-1] + 2].any() for i in run):
            val = float(spd[i])
            score = val / max(pop_threshold, 1e-6)
            issues.append(Issue(
                frame=int(frames[i]),
                kind="pop",
                category=CATEGORY_TIMING,
                bone=role,
                score=score,
                detail=f"velocidade {val:.3f} m/frame (limiar adaptativo {pop_threshold:.3f})",
                fix_ids=["fix_pop_smooth"],
                metadata={"speed": val, "threshold": pop_threshold, "jerk": float(jrk[i])},
            ))

        # 2. Reversão brusca de direção
        if n >= 3:
            v0 = vel_vec[1:-1]
            v1 = vel_vec[2:]
            l0 = spd[1:-1]
            l1 = spd[2:]
            active = (l0 > dir_min) & (l1 > dir_min)
            for rel_i in np.where(active)[0]:
                i = int(rel_i) + 2
                dot = float(np.dot(v0[rel_i], v1[rel_i]) / (l0[rel_i] * l1[rel_i]))
                if dot < dir_dot:
                    score = (-dot) * float(l0[rel_i] + l1[rel_i]) / max(dir_min * 2.0, 1e-6)
                    issues.append(Issue(
                        frame=int(frames[i]),
                        kind="reversao",
                        category=CATEGORY_TIMING,
                        bone=role,
                        score=score,
                        detail=f"inversao brusca de direcao (dot {dot:.2f})",
                        fix_ids=["fix_pop_smooth"],
                        metadata={"dot": dot},
                    ))

        # 3. Falta de Ease-In / Ease-Out em extremos de inversão de trajetória (Spacing robótico)
        if role in ease_candidate_roles and n >= 7:
            bone_name = buf.roles.get(role, "")
            role_keys = buf.keyed_frames_by_bone.get(bone_name, buf.keyed_frames)
            for i in range(3, n - 3):
                f_cur = int(frames[i])
                if role_keys and f_cur not in role_keys:
                    continue
                vin = pts[i] - pts[i - 2]
                vout = pts[i + 2] - pts[i]
                lin_in = float(np.linalg.norm(vin))
                lin_out = float(np.linalg.norm(vout))
                if lin_in < dir_min * 2.0 or lin_out < dir_min * 2.0:
                    continue
                turn_dot = float(np.dot(vin, vout) / (lin_in * lin_out))
                # Só avalia extremos reais de mudança de direção (turnarounds)
                if turn_dot > -0.25:
                    continue
                d_in_near = float(spd[i])
                d_in_mid = float(max(spd[i - 1], spd[i - 2], 1e-8))
                d_out_near = float(spd[i + 1])
                d_out_mid = float(max(spd[i + 2], spd[i + 3], 1e-8))
                ratio_in = d_in_near / d_in_mid
                ratio_out = d_out_near / d_out_mid
                if ratio_in > ease_ratio_limit and ratio_out > ease_ratio_limit:
                    avg_ratio = 0.5 * (ratio_in + ratio_out)
                    issues.append(Issue(
                        frame=f_cur,
                        kind="falta_ease",
                        category=CATEGORY_TIMING,
                        bone=role,
                        score=max(0.9, avg_ratio / max(ease_ratio_limit, 1e-6)),
                        detail=f"extremo sem desaceleracao/ease (razao spacing {avg_ratio:.2f})",
                        fix_ids=["fix_spacing_ease"],
                        metadata={"ratio_in": ratio_in, "ratio_out": ratio_out},
                    ))

        # 4. Desvio não autorizado de escala (agrupado por intervalo contíguo)
        sc = buf.scales[role]
        devs = np.max(np.abs(sc - 1.0), axis=1)
        permitted = allowed_scale_frames.get(role, set())
        run_s = None
        run_peak = 0.0
        for i in range(n):
            f_cur = int(frames[i])
            dev = float(devs[i])
            if f_cur not in permitted and dev > scale_tol:
                if run_s is None:
                    run_s = i
                    run_peak = dev
                else:
                    run_peak = max(run_peak, dev)
            elif run_s is not None and not permitted and is_squash_run(sc[run_s:i], run_s > 0, True, buf.fps):
                run_s = None            # squash & stretch: guarda o volume e volta ao repouso. Com janela no contrato, só ela vale
                run_peak = 0.0
            elif run_s is not None:
                issues.append(Issue(
                    frame=int(frames[run_s]),
                    frame_end=int(frames[i - 1]),
                    kind="escala",
                    category=CATEGORY_RIG_HYGIENE,
                    bone=role,
                    score=run_peak / max(scale_tol, 1e-6),
                    detail=f"escala desvia ate {run_peak:.3f} de 1.0",
                    fix_ids=["fix_scale_cleaner"],
                    metadata={"max_deviation": run_peak},
                ))
                run_s = None
                run_peak = 0.0
        if run_s is not None:
            issues.append(Issue(
                frame=int(frames[run_s]),
                frame_end=int(frames[n - 1]),
                kind="escala",
                category=CATEGORY_RIG_HYGIENE,
                bone=role,
                score=run_peak / max(scale_tol, 1e-6),
                detail=f"escala desvia ate {run_peak:.3f} de 1.0",
                fix_ids=["fix_scale_cleaner"],
                metadata={"max_deviation": run_peak},
            ))

    # 5. Energia corporal global
    present_weights = [(role, w) for role, w in ENERGY_WEIGHTS.items() if role in speed]
    if present_weights:
        w_sum = sum(w for _, w in present_weights)
        energy = sum(speed[role] * w for role, w in present_weights) / max(w_sum, 1e-8)
    else:
        energy = np.zeros(n, dtype=np.float64)

    # 6. Pausas involuntárias (ignora índice 0; não dispara falso positivo se há rotação forte >2.5°/f ou cor animada ativa)
    pause_spd = float(cfg["pause_speed"])
    pause_len = int(cfg["pause_frames"])
    # Calcula velocidade angular máxima por frame entre papéis rastreados (graus/frame)
    ang_deg_max = np.zeros(n, dtype=np.float64)
    for quats in buf.rotations.values():
        if len(quats) >= 2:
            dots = np.clip(np.abs(np.einsum("ij,ij->i", quats[:-1], quats[1:])), 0.0, 1.0)
            degs = np.degrees(2.0 * np.arccos(dots))
            ang_deg_max[1:] = np.maximum(ang_deg_max[1:], degs)

    run_start = None
    if not suppress_translation_pause:
        for i in range(1, n):
            val = energy[i]
            if float(val) <= pause_spd and float(ang_deg_max[i]) <= 2.5 * step:
                if run_start is None:
                    run_start = i
            else:
                if run_start is not None and (i - run_start) >= pause_len:
                    issues.append(Issue(
                        frame=int(frames[run_start]),
                        frame_end=int(frames[i - 1]),
                        kind="pausa",
                        category=CATEGORY_TIMING,
                        bone="Body",
                        score=1.2,
                        detail=f"energia quase zero por {i - run_start} frames",
                    ))
                run_start = None
        if run_start is not None and (n - run_start) >= pause_len:
            issues.append(Issue(
                frame=int(frames[run_start]),
                frame_end=int(frames[n - 1]),
                kind="pausa",
                category=CATEGORY_TIMING,
                bone="Body",
                score=1.2,
                detail=f"energia quase zero por {n - run_start} frames",
            ))

    # 7. Movimento mecanicamente uniforme
    window = max(3, int(cfg["uniform_frames"]))
    uniform_cv = float(cfg["uniform_cv"])
    for start in range(1, max(1, n - window + 1)):
        seg = energy[start:start + window]
        mean = float(np.mean(seg))
        if mean > pause_spd * 2.0:
            spread = float(statistics.pstdev(seg.tolist())) / max(mean, 1e-8)
            if spread < uniform_cv:
                issues.append(Issue(
                    frame=int(frames[start]),
                    frame_end=int(frames[min(n - 1, start + window - 1)]),
                    kind="uniforme",
                    category=CATEGORY_TIMING,
                    bone="Body",
                    score=1.0,
                    detail=f"{window} frames com energia quase constante (CV {spread:.3f})",
                    fix_ids=["fix_spacing_ease"],
                ))
                break

    # 8. Continuidade de ciclo (Loop Check em perfis cíclicos como LOCOMOTION; invariante a root-motion XY)
    if bool(cfg.get("check_loop", False)) and n >= 6 and buf.positions:
        hips_pts = buf.positions.get("Hips")
        loop_tol = max(0.08 * size, dir_min / step * 4.5)
        worst_gap = 0.0
        worst_role = "Hips"
        if hips_pts is not None:
            hz_gap = abs(float(hips_pts[-1, 2] - hips_pts[0, 2]))
            if hz_gap > worst_gap:
                worst_gap = hz_gap
                worst_role = "Hips"
            for r in ("Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"):
                r_pts = buf.positions.get(r)
                if r_pts is None:
                    continue
                rel_0 = r_pts[0] - hips_pts[0]
                rel_end = r_pts[-1] - hips_pts[-1]
                gap = float(np.linalg.norm(rel_end - rel_0))
                # O ciclo pode terminar um quadro antes de repetir a pose inicial: aí a diferença é o passo que falta
                missing_step = 0.5 * ((r_pts[1] - hips_pts[1]) - rel_0 + rel_end - (r_pts[-2] - hips_pts[-2]))
                if gap > loop_tol and float(np.linalg.norm(rel_end + missing_step - rel_0)) <= loop_tol:
                    continue
                if gap > worst_gap:
                    worst_gap = gap
                    worst_role = r
        if worst_gap > loop_tol:
            issues.append(Issue(
                frame=int(frames[-1]),
                kind="loop_quebrado",
                category=CATEGORY_TIMING,
                bone=worst_role,
                score=max(0.95, worst_gap / max(loop_tol, 1e-6)),
                detail=f"pose final diverge da inicial em {worst_gap:.3f} m ({worst_role})",
                fix_ids=["fix_loop_close"],
                metadata={"loop_gap_m": worst_gap, "tolerance_m": loop_tol},
            ))

    return speed, acceleration, jerk, height, energy, issues
