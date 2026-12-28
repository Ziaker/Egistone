"""Detectores vetorizados em NumPy de equilíbrio (COM / suporte), colisões de cápsulas, hiperextensão e silhueta."""
from __future__ import annotations

from typing import Any, Mapping

from mathutils import Vector
import numpy as np

from ..models import CATEGORY_ARCS_OVERLAP, CATEGORY_CONTACTS_WEIGHT, CATEGORY_RIG_HYGIENE, Issue, RigMap
from ..sampler import SampleBuffer


COM_WEIGHTS: dict[str, float] = {
    "Hips": 0.48,
    "Head": 0.16,
    "LeftHand": 0.05,
    "RightHand": 0.05,
    "LeftFoot": 0.13,
    "RightFoot": 0.13,
}


def _segment_distance_batch_np(a0: np.ndarray, a1: np.ndarray, b0: np.ndarray, b1: np.ndarray) -> np.ndarray:
    """Distância mínima 3D entre pares de segmentos ao longo de N frames simultaneamente: retorna (N,)."""
    # Em comprimentos relativos: num rig de 1,7 cm, os produtos cairiam abaixo do limite fixo de segmento paralelo
    unit = max(float(np.max(np.linalg.norm(a1 - a0, axis=1))), float(np.max(np.linalg.norm(b1 - b0, axis=1)))) or 1.0
    a0, a1, b0, b1 = a0 / unit, a1 / unit, b0 / unit, b1 / unit
    u = a1 - a0
    v = b1 - b0
    w = a0 - b0
    aa = np.einsum("ij,ij->i", u, u)
    bb = np.einsum("ij,ij->i", u, v)
    cc = np.einsum("ij,ij->i", v, v)
    dd = np.einsum("ij,ij->i", u, w)
    ee = np.einsum("ij,ij->i", v, w)
    den = aa * cc - bb * bb
    small = 1e-10

    s_num = np.where(den < small, 0.0, bb * ee - cc * dd)
    s_den = np.where(den < small, 1.0, den)
    t_num = np.where(den < small, ee, aa * ee - bb * dd)
    t_den = np.where(den < small, cc, den)

    mask_s_low = (den >= small) & (s_num < 0.0)
    s_num = np.where(mask_s_low, 0.0, s_num)
    t_num = np.where(mask_s_low, ee, t_num)
    t_den = np.where(mask_s_low, cc, t_den)

    mask_s_hi = (den >= small) & (~mask_s_low) & (s_num > s_den)
    s_num = np.where(mask_s_hi, s_den, s_num)
    t_num = np.where(mask_s_hi, ee + bb, t_num)
    t_den = np.where(mask_s_hi, cc, t_den)

    mask_t_low = t_num < 0.0
    if np.any(mask_t_low):
        t_num = np.where(mask_t_low, 0.0, t_num)
        s_num = np.where(mask_t_low & (-dd < 0.0), 0.0, s_num)
        s_num = np.where(mask_t_low & (-dd > aa), s_den, s_num)
        mid = mask_t_low & (-dd >= 0.0) & (-dd <= aa)
        s_num = np.where(mid, -dd, s_num)
        s_den = np.where(mid, aa, s_den)

    mask_t_hi = (~mask_t_low) & (t_num > t_den)
    if np.any(mask_t_hi):
        t_num = np.where(mask_t_hi, t_den, t_num)
        val = -dd + bb
        s_num = np.where(mask_t_hi & (val < 0.0), 0.0, s_num)
        s_num = np.where(mask_t_hi & (val > aa), s_den, s_num)
        mid = mask_t_hi & (val >= 0.0) & (val <= aa)
        s_num = np.where(mid, val, s_num)
        s_den = np.where(mid, aa, s_den)

    sc = np.where(np.abs(s_num) < small, 0.0, s_num / np.maximum(s_den, small))
    tc = np.where(np.abs(t_num) < small, 0.0, t_num / np.maximum(t_den, small))

    # Proteção exata para segmentos degenerados (comprimento zero em A e/ou B)
    both_deg = (aa < small) & (cc < small)
    only_a_deg = (aa < small) & (~both_deg)
    only_c_deg = (cc < small) & (~both_deg)
    if np.any(aa < small) or np.any(cc < small):
        sc = np.where(both_deg | only_a_deg, 0.0, np.where(only_c_deg, np.clip(-dd / np.maximum(aa, small), 0.0, 1.0), sc))
        tc = np.where(both_deg | only_c_deg, 0.0, np.where(only_a_deg, np.clip(ee / np.maximum(cc, small), 0.0, 1.0), tc))

    diff = w + sc[:, None] * u - tc[:, None] * v
    return np.linalg.norm(diff, axis=1) * unit


def _bend_text(peak: float) -> str:
    return f"angulo ate {peak:.1f} graus" if peak <= 180.0 else f"joelho dobrado para tras, a {360.0 - peak:.1f} graus"


def knee_axes(rest: Mapping[str, np.ndarray], rig_map: RigMap) -> dict[str, float]:
    """Para que lado cada joelho dobra: +1 quando o eixo da dobra aponta do quadril direito para o esquerdo, -1 ao contrário.

    Quem diz é a pose de repouso, que vale também para bicho de joelho invertido. Com a perna reta nela, valem os nomes esquerda e
    direita; se foram adivinhados pela posição dos ossos, o joelho fica sem veredito.
    """
    out: dict[str, float] = {}
    if not {"LeftUpLeg", "RightUpLeg"} <= set(rest):
        return out
    side = rest["LeftUpLeg"] - rest["RightUpLeg"]
    named = all(rig_map.roles[r].source != "topology" for r in ("LeftUpLeg", "RightUpLeg"))
    for leg in ("Left", "Right"):
        if not {leg + "Leg", leg + "Foot"} <= set(rest):
            continue
        thigh, shin = rest[leg + "Leg"] - rest[leg + "UpLeg"], rest[leg + "Foot"] - rest[leg + "Leg"]
        flex = np.cross(thigh, shin)
        sine = float(np.linalg.norm(flex)) / max(float(np.linalg.norm(thigh) * np.linalg.norm(shin)), 1e-12)
        if sine > 0.087:                                                         # 5 graus, a folga da hiperextensão
            out[leg + "Knee"] = 1.0 if float(np.dot(flex, side)) > 0.0 else -1.0
        elif named:
            out[leg + "Knee"] = 1.0
    return out


def analyze_balance_and_collisions(
    buf: SampleBuffer,
    contacts: dict[str, Any],
    cfg: dict[str, Any],
    knee_axis: Mapping[str, float] | None = None,
) -> tuple[
    list[Vector],
    list[float | None],
    list[float | None],
    dict[str, list[float | None]],
    list[Issue],
]:
    frames = buf.frames
    n = len(frames)
    issues: list[Issue] = []

    support_margin = float(cfg["support_margin"])
    capsule_radius = float(cfg["capsule_radius"])
    hyper_limit = float(cfg["hyperextension"])
    allow_flight = bool(cfg.get("allow_aerial_flight", False))
    travel = float(cfg["locked_speed"])
    size = float(cfg.get("body_scale", 1.0))

    # 1. Centro de massa aproximado e distância ao apoio ativo
    present_com = [(r, w) for r, w in COM_WEIGHTS.items() if r in buf.positions]
    w_total = max(sum(w for _, w in present_com), 1e-8)
    com_arr = np.zeros((n, 3), dtype=np.float64)
    for r, w in present_com:
        com_arr += buf.positions[r] * (w / w_total)

    com_list = [Vector((float(row[0]), float(row[1]), float(row[2]))) for row in com_arr]
    has_lf = "LeftFoot" in contacts and "LeftFoot" in buf.positions
    has_rf = "RightFoot" in contacts and "RightFoot" in buf.positions
    lf_set = set(contacts["LeftFoot"]["frames"]) if has_lf else set()
    rf_set = set(contacts["RightFoot"]["frames"]) if has_rf else set()
    lf_xy = buf.positions["LeftFoot"][:, :2] if has_lf else None
    rf_xy = buf.positions["RightFoot"][:, :2] if has_rf else None
    com_xy = com_arr[:, :2]
    # Quem anda cai para a frente e se apoia no passo seguinte: com o corpo passando pelo pé de apoio não há equilíbrio parado para cobrar
    def passing(foot_xy) -> np.ndarray:
        if foot_xy is None:
            return np.zeros(n, dtype=bool)
        pace = np.linalg.norm(np.diff(com_xy - foot_xy, axis=0), axis=1) > travel
        return np.append(pace, pace[-1:])

    over_lf, over_rf = passing(lf_xy), passing(rf_xy)

    support_distance: list[float | None] = [None] * n
    imb_run_s = None
    imb_peak = 0.0

    for i in range(n):
        f_cur = int(frames[i])
        l_on = f_cur in lf_set
        r_on = f_cur in rf_set
        if l_on and r_on:
            v0 = lf_xy[i]
            edge = rf_xy[i] - v0
            elen2 = float(edge[0] * edge[0] + edge[1] * edge[1])
            if elen2 < 1e-12:
                d_vec = com_xy[i] - v0
            else:
                t = max(0.0, min(1.0, float(((com_xy[i, 0] - v0[0]) * edge[0] + (com_xy[i, 1] - v0[1]) * edge[1]) / elen2)))
                d_vec = com_xy[i] - (v0 + edge * t)
            dist = float((d_vec[0] * d_vec[0] + d_vec[1] * d_vec[1]) ** 0.5)
        elif l_on:
            d_vec = com_xy[i] - lf_xy[i]
            dist = float((d_vec[0] * d_vec[0] + d_vec[1] * d_vec[1]) ** 0.5)
        elif r_on:
            d_vec = com_xy[i] - rf_xy[i]
            dist = float((d_vec[0] * d_vec[0] + d_vec[1] * d_vec[1]) ** 0.5)
        else:
            dist = None
        support_distance[i] = dist
        moving = (l_on and over_lf[i]) or (r_on and over_rf[i])

        if dist is not None and dist > support_margin and not allow_flight and not moving:
            if imb_run_s is None:
                imb_run_s = i
                imb_peak = dist
            else:
                imb_peak = max(imb_peak, dist)
        elif imb_run_s is not None:
            issues.append(Issue(
                frame=int(frames[imb_run_s]),
                frame_end=int(frames[i - 1]),
                kind="equilibrio",
                category=CATEGORY_CONTACTS_WEIGHT,
                bone="COM",
                score=imb_peak / max(support_margin, 1e-6),
                detail=f"centro aproximado ate {imb_peak:.3f} m fora do apoio simplificado",
            ))
            imb_run_s = None
            imb_peak = 0.0
    if imb_run_s is not None:
        issues.append(Issue(
            frame=int(frames[imb_run_s]),
            frame_end=int(frames[n - 1]),
            kind="equilibrio",
            category=CATEGORY_CONTACTS_WEIGHT,
            bone="COM",
            score=imb_peak / max(support_margin, 1e-6),
            detail=f"centro aproximado ate {imb_peak:.3f} m fora do apoio simplificado",
        ))

    # 2. Colisão aproximada por cápsulas vetorizada em NumPy
    collision_pairs = (
        (("LeftForeArm", "LeftHand"), ("Hips", "Head"), "braco L/torso"),
        (("RightForeArm", "RightHand"), ("Hips", "Head"), "braco R/torso"),
        (("LeftLeg", "LeftFoot"), ("RightLeg", "RightFoot"), "pernas"),
    )
    cap_threshold = capsule_radius * 2.0
    closest_arr = np.full(n, np.inf, dtype=np.float64)
    any_pair = False

    for (a0, a1), (b0, b1), label in collision_pairs:
        if not all(r in buf.positions for r in (a0, a1, b0, b1)):
            continue
        any_pair = True
        dists = _segment_distance_batch_np(buf.positions[a0], buf.positions[a1], buf.positions[b0], buf.positions[b1])
        closest_arr = np.minimum(closest_arr, dists)

        if np.any(dists < cap_threshold):
            run_s = None
            min_d = cap_threshold
            for i in range(n):
                d = float(dists[i])
                if d < cap_threshold:
                    if run_s is None:
                        run_s = i
                        min_d = d
                    else:
                        min_d = min(min_d, d)
                elif run_s is not None:
                    issues.append(Issue(
                        frame=int(frames[run_s]),
                        frame_end=int(frames[i - 1]),
                        kind="intersecao",
                        category=CATEGORY_RIG_HYGIENE,
                        bone=label,
                        score=(cap_threshold - min_d) / max(cap_threshold, 1e-8) + 1.0,
                        detail=f"capsulas a {min_d:.3f} m; confirmar na malha",
                    ))
                    run_s = None
            if run_s is not None:
                issues.append(Issue(
                    frame=int(frames[run_s]),
                    frame_end=int(frames[n - 1]),
                    kind="intersecao",
                    category=CATEGORY_RIG_HYGIENE,
                    bone=label,
                    score=(cap_threshold - min_d) / max(cap_threshold, 1e-8) + 1.0,
                    detail=f"capsulas a {min_d:.3f} m; confirmar na malha",
                ))

    collision_distance: list[float | None] = (
        [float(v) for v in closest_arr] if any_pair else [None] * n
    )

    # 3. Ângulos articulares e hiperextensão vetorizados em NumPy
    angles: dict[str, list[float | None]] = {}
    joint_specs = (
        ("LeftElbow", "LeftArm", "LeftForeArm", "LeftHand"),
        ("RightElbow", "RightArm", "RightForeArm", "RightHand"),
        ("LeftKnee", "LeftUpLeg", "LeftLeg", "LeftFoot"),
        ("RightKnee", "RightUpLeg", "RightLeg", "RightFoot"),
    )
    for joint, r_a, r_b, r_c in joint_specs:
        if not all(r in buf.positions for r in (r_a, r_b, r_c)):
            angles[joint] = [None] * n
            continue
        va = buf.positions[r_a] - buf.positions[r_b]
        vb = buf.positions[r_c] - buf.positions[r_b]
        na = np.linalg.norm(va, axis=1)
        nb = np.linalg.norm(vb, axis=1)
        valid = (na >= 1e-8) & (nb >= 1e-8)
        cos_v = np.clip(np.einsum("ij,ij->i", va, vb) / np.maximum(na * nb, 1e-12), -1.0, 1.0)
        deg_v = np.degrees(np.arccos(cos_v))
        angles[joint] = [float(deg_v[i]) if valid[i] else None for i in range(n)]
        # O ângulo sozinho não diz para que lado o joelho dobrou: para trás, conta além da reta, de 180 em diante
        if knee_axis and joint in knee_axis:
            flex = np.cross(vb, va)
            side = buf.positions["LeftUpLeg"] - buf.positions["RightUpLeg"]
            along = np.einsum("ij,ij->i", flex, side) / np.maximum(np.linalg.norm(flex, axis=1) * np.linalg.norm(side, axis=1), 1e-12)
            deg_v = np.where((along * knee_axis[joint] < -0.5) & (deg_v < hyper_limit), 360.0 - deg_v, deg_v)

        if np.any(valid & (deg_v >= hyper_limit)):
            hyp_s = None
            hyp_peak = 0.0
            for i in range(n):
                if valid[i] and float(deg_v[i]) >= hyper_limit:
                    val = float(deg_v[i])
                    if hyp_s is None:
                        hyp_s = i
                        hyp_peak = val
                    else:
                        hyp_peak = max(hyp_peak, val)
                elif hyp_s is not None:
                    issues.append(Issue(
                        frame=int(frames[hyp_s]),
                        frame_end=int(frames[i - 1]),
                        kind="hiperextensao",
                        category=CATEGORY_RIG_HYGIENE,
                        bone=joint,
                        score=1.0 + (hyp_peak - hyper_limit) / 10.0,
                        detail=_bend_text(hyp_peak),
                        fix_ids=["fix_hyperextension"] if hyp_peak <= 180.0 else [],
                    ))
                    hyp_s = None
            if hyp_s is not None:
                issues.append(Issue(
                    frame=int(frames[hyp_s]),
                    frame_end=int(frames[n - 1]),
                    kind="hiperextensao",
                    category=CATEGORY_RIG_HYGIENE,
                    bone=joint,
                    score=1.0 + (hyp_peak - hyper_limit) / 10.0,
                    detail=_bend_text(hyp_peak),
                    fix_ids=["fix_hyperextension"] if hyp_peak <= 180.0 else [],
                ))

    # 4. Clareza de silhueta de frente para o personagem, para onde quer que ele esteja virado
    if n >= 8 and all(r in buf.positions for r in ("Hips", "Head", "LeftHand", "RightHand")):
        across = np.tile((1.0, 0.0), (n, 1))
        pair = next((p for p in (("LeftUpLeg", "RightUpLeg"), ("LeftArm", "RightArm")) if set(p) <= set(buf.positions)), None)
        if pair:
            width = (buf.positions[pair[0]] - buf.positions[pair[1]])[:, :2]
            span = np.linalg.norm(width, axis=1, keepdims=True)
            across = np.where(span > 1e-3 * size, width / np.maximum(span, 1e-12), across)
        hips_xz, head_xz, lh_xz, rh_xz = (
            np.column_stack((np.einsum("ij,ij->i", buf.positions[r][:, :2], across), buf.positions[r][:, 2]))
            for r in ("Hips", "Head", "LeftHand", "RightHand")
        )
        torso_len = np.maximum(np.linalg.norm(head_xz - hips_xz, axis=1), 0.15 * size)
        mid = 0.5 * (hips_xz + head_xz)
        r_tol = 0.14 * torso_len
        occ = (np.linalg.norm(lh_xz - mid, axis=1) < r_tol) & (np.linalg.norm(rh_xz - mid, axis=1) < r_tol)
        occluded_count = int(np.sum(occ))
        if occluded_count >= int(0.65 * n):
            issues.append(Issue(
                frame=int(frames[0]),
                frame_end=int(frames[-1]),
                kind="silhueta_fechada",
                category=CATEGORY_ARCS_OVERLAP,
                bone="Silhouette",
                score=0.78,
                detail=f"ambas as maos sobrepostas ao tronco frontal em {occluded_count}/{n} frames",
            ))

    return com_list, support_distance, collision_distance, angles, issues
