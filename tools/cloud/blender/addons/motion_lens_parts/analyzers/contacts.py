"""Detectores de contato com histerese (Schmitt Trigger), drift acumulado de pé e penetração no solo."""
from __future__ import annotations

from typing import Any

import numpy as np

from ..models import CATEGORY_CONTACTS_WEIGHT, Issue
from ..sampler import SampleBuffer


def _held_min(z: np.ndarray, frames: int) -> float:
    """A menor altura em que o pé fica por `frames` quadros seguidos: um mergulho mais curto que isso é defeito, não chão."""
    if len(z) <= frames:
        return float(np.min(z))
    return float(np.min(np.max(np.lib.stride_tricks.sliding_window_view(z, frames), axis=1)))


def treadmill(buf: SampleBuffer, contacts: dict[str, Any], cfg: dict[str, Any]) -> np.ndarray | None:
    """Velocidade (por quadro) do chão que passa sob um ciclo no lugar, ou None.

    Só em perfil de ciclo: o quadril não sai do lugar e os dois pés, quando apoiados, recuam com a mesma velocidade.
    """
    hips = buf.positions.get("Hips")
    if not cfg.get("check_loop") or hips is None or not {"LeftFoot", "RightFoot"} <= set(contacts):
        return None
    limit = float(cfg["slide_threshold"]) * float(cfg.get("frame_step", 1.0))
    if float(np.linalg.norm(hips[-1, :2] - hips[0, :2])) > limit * (len(hips) - 1):
        return None
    speeds = []
    for foot in ("LeftFoot", "RightFoot"):
        on = np.isin(buf.frames, contacts[foot]["frames"])
        planted = on[1:] & on[:-1]
        if not planted.any():
            return None
        speeds.append(np.median(np.diff(buf.positions[foot][:, :2], axis=0)[planted], axis=0))
    belt = 0.5 * (speeds[0] + speeds[1])
    if float(np.linalg.norm(belt)) <= limit or float(np.linalg.norm(speeds[0] - speeds[1])) > limit:
        return None
    return np.array([belt[0], belt[1], 0.0])


def _estimate_rig_height(buf: SampleBuffer, size: float) -> float:
    all_z = [pts[:, 2] for pts in buf.positions.values() if len(pts)]
    if not all_z:
        return 1.7 * size
    cat = np.concatenate(all_z)
    return max(float(np.max(cat) - np.min(cat)), 0.25 * size)


def analyze_contacts(
    buf: SampleBuffer,
    speed: dict[str, np.ndarray],
    cfg: dict[str, Any],
) -> tuple[dict[str, Any], list[Issue]]:
    frames = buf.frames
    n = len(frames)
    issues: list[Issue] = []
    contacts: dict[str, Any] = {}

    margin = float(cfg["contact_margin"])
    locked_speed = float(cfg["locked_speed"])
    size, step = float(cfg.get("body_scale", 1.0)), float(cfg.get("frame_step", 1.0))
    slide_length = float(cfg["slide_threshold"])
    drift_limit = slide_length * 2.2
    slide_threshold = slide_length * step       # por quadro
    ground_z = float(cfg["ground_z"])
    pen_tol = float(cfg["penetration_tolerance"])
    rig_h = _estimate_rig_height(buf, size)
    hold = max(1, round(3 / step))

    foot_roles = [f for f in ("LeftFoot", "RightFoot") if f in buf.positions]
    foot_mins = {f: _held_min(buf.positions[f][:, 2], hold) for f in foot_roles}
    global_foot_min = min(foot_mins.values()) if foot_mins else ground_z

    for foot in ("LeftFoot", "RightFoot"):
        pts = buf.positions.get(foot)
        if pts is None or len(pts) == 0:
            continue
        spd = speed[foot]
        z = pts[:, 2]
        vz = np.zeros(n, dtype=np.float64)
        vz[1:] = z[1:] - z[:-1]

        foot_min = foot_mins[foot]
        # Proteção para ações totalmente aéreas ou onde um dos pés fica permanentemente erguido
        is_permanently_raised = (
            foot_min > global_foot_min + 0.22 * rig_h
            or foot_min > ground_z + 0.45 * rig_h
        )

        enter_th = foot_min + margin
        exit_th = foot_min + margin * 1.45
        enter_vz = max(margin * 1.5, 0.045 * size) * step
        exit_vz = max(margin * 2.0, 0.065 * size) * step

        flags = [False] * n
        if not is_permanently_raised:
            planted = False
            for i in range(n):
                if not planted:
                    if z[i] <= enter_th and abs(vz[i]) <= enter_vz:
                        planted = True
                else:
                    if z[i] > exit_th or vz[i] > exit_vz:
                        planted = False
                flags[i] = planted

        locked = [bool(flags[i] and float(spd[i]) <= locked_speed) for i in range(n)]

        # Identifica fases contínuas de apoio (stances) e avalia deslizamento por passo e drift acumulado
        stances: list[tuple[int, int]] = []
        st_start = None
        for i, fl in enumerate(flags):
            if fl and st_start is None:
                st_start = i
            elif not fl and st_start is not None:
                stances.append((st_start, i - 1))
                st_start = None
        if st_start is not None:
            stances.append((st_start, n - 1))

        max_step_slide = 0.0
        max_total_drift = 0.0

        for s_idx, e_idx in stances:
            if e_idx <= s_idx:
                continue
            anchor_xy = pts[s_idx, :2]
            slide_run_s = None
            peak_step = 0.0
            slid = 0.0
            stance_drift = 0.0

            for i in range(s_idx + 1, e_idx + 1):
                dxy = float(np.linalg.norm(pts[i, :2] - pts[i - 1, :2]))
                drift = float(np.linalg.norm(pts[i, :2] - anchor_xy))
                max_step_slide = max(max_step_slide, dxy)
                stance_drift = max(stance_drift, drift)
                max_total_drift = max(max_total_drift, drift)

                if dxy > slide_threshold:
                    if slide_run_s is None:
                        slide_run_s = i
                        peak_step = slid = dxy
                    else:
                        peak_step = max(peak_step, dxy)
                        slid += dxy
                elif slide_run_s is not None and slid <= slide_length:
                    slide_run_s = None          # acima de 24 q/s aparece o pé que já está saindo do chão: rápido, mas não andou nada
                elif slide_run_s is not None:
                    issues.append(Issue(
                        frame=int(frames[slide_run_s]),
                        frame_end=int(frames[i - 1]),
                        kind="deslizamento",
                        category=CATEGORY_CONTACTS_WEIGHT,
                        bone=foot,
                        score=peak_step / max(slide_threshold, 1e-6),
                        detail=f"ate {peak_step:.3f} m/frame (drift total {stance_drift:.3f} m no apoio f{frames[s_idx]}..{frames[e_idx]})",
                        fix_ids=["fix_foot_pin"],
                        metadata={
                            "stance_start": int(frames[s_idx]),
                            "stance_end": int(frames[e_idx]),
                            "max_step_slide": peak_step,
                            "cumulative_drift": stance_drift,
                        },
                    ))
                    slide_run_s = None
                    peak_step = 0.0

            if slide_run_s is not None and slid > slide_length:
                issues.append(Issue(
                    frame=int(frames[slide_run_s]),
                    frame_end=int(frames[e_idx]),
                    kind="deslizamento",
                    category=CATEGORY_CONTACTS_WEIGHT,
                    bone=foot,
                    score=peak_step / max(slide_threshold, 1e-6),
                    detail=f"ate {peak_step:.3f} m/frame (drift total {stance_drift:.3f} m no apoio f{frames[s_idx]}..{frames[e_idx]})",
                    fix_ids=["fix_foot_pin"],
                    metadata={
                        "stance_start": int(frames[s_idx]),
                        "stance_end": int(frames[e_idx]),
                        "max_step_slide": peak_step,
                        "cumulative_drift": stance_drift,
                    },
                ))
            elif stance_drift > drift_limit and (e_idx - s_idx) >= hold:
                # Micro-deslizamento lento que acumula drift perceptível ao longo do apoio
                issues.append(Issue(
                    frame=int(frames[s_idx]),
                    frame_end=int(frames[e_idx]),
                    kind="deslizamento",
                    category=CATEGORY_CONTACTS_WEIGHT,
                    bone=foot,
                    score=stance_drift / drift_limit,
                    detail=f"micro-drift acumulado de {stance_drift:.3f} m durante apoio f{frames[s_idx]}..{frames[e_idx]}",
                    fix_ids=["fix_foot_pin"],
                    metadata={
                        "stance_start": int(frames[s_idx]),
                        "stance_end": int(frames[e_idx]),
                        "max_step_slide": max_step_slide,
                        "cumulative_drift": stance_drift,
                    },
                ))

        contacts[foot] = {
            "height_threshold": round(float(enter_th), 5),
            "frames": [int(frames[i]) for i, fl in enumerate(flags) if fl],
            "locked_frames": [int(frames[i]) for i, lk in enumerate(locked) if lk],
            "stances": [[int(frames[s]), int(frames[e])] for s, e in stances],
            "max_step_slide": round(float(max_step_slide), 5),
            "max_drift": round(float(max_total_drift), 5),
        }

    # Penetração da malha abaixo do plano de solo (agrupada por intervalo contíguo)
    pen_limit = ground_z - pen_tol
    pen_s = None
    max_depth = 0.0
    for i in range(n):
        z_val = buf.mesh_min_z[i]
        if not np.isnan(z_val) and float(z_val) < pen_limit:
            depth = ground_z - float(z_val)
            if pen_s is None:
                pen_s = i
                max_depth = depth
            else:
                max_depth = max(max_depth, depth)
        elif pen_s is not None:
            issues.append(Issue(
                frame=int(frames[pen_s]),
                frame_end=int(frames[i - 1]),
                kind="penetracao",
                category=CATEGORY_CONTACTS_WEIGHT,
                bone="Mesh",
                score=max_depth / max(pen_tol, 1e-6),
                detail=f"malha ate {max_depth:.3f} m abaixo do plano de chao",
            ))
            pen_s = None
            max_depth = 0.0
    if pen_s is not None:
        issues.append(Issue(
            frame=int(frames[pen_s]),
            frame_end=int(frames[n - 1]),
            kind="penetracao",
            category=CATEGORY_CONTACTS_WEIGHT,
            bone="Mesh",
            score=max_depth / max(pen_tol, 1e-6),
            detail=f"malha ate {max_depth:.3f} m abaixo do plano de chao",
        ))

    return contacts, issues
