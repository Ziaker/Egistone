"""Simulação física secundária por cadeia de molas amortecidas (PBD + Euler semi-implícito). Só NumPy, sem Blender."""
from __future__ import annotations

import math
from typing import Any

import numpy as np

SPRING_PRESETS: dict[str, dict[str, float]] = {
    "cabelo_leve": {
        "stiffness": 28.0,
        "damping": 3.5,
        "gravity": 9.81,
        "drag": 2.4,
        "max_angle_deg": 55.0,
        "amplitude_limit": 0.65,
    },
    "capa_pesada": {
        "stiffness": 18.0,
        "damping": 5.5,
        "gravity": 9.81,
        "drag": 3.2,
        "max_angle_deg": 45.0,
        "amplitude_limit": 0.55,
    },
    "cauda_elastica": {
        "stiffness": 42.0,
        "damping": 4.8,
        "gravity": 9.81,
        "drag": 1.4,
        "max_angle_deg": 50.0,
        "amplitude_limit": 0.60,
    },
    "acessorio_rigido": {
        "stiffness": 110.0,
        "damping": 11.0,
        "gravity": 9.81,
        "drag": 1.8,
        "max_angle_deg": 20.0,
        "amplitude_limit": 0.25,
    },
}


def _unit_vectors(vecs: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    norms = np.linalg.norm(vecs, axis=-1, keepdims=True)
    safe = np.where(norms > 1e-12, vecs / np.maximum(norms, 1e-12), 0.0)
    return safe, norms[..., 0]


def direction_vectors_to_local_quats(rest_dirs: np.ndarray, sim_dirs: np.ndarray) -> np.ndarray:
    """Converte pares de direções (..., 3) em quatérnios unitários (..., 4) (w, x, y, z) de arco mínimo."""
    rest = np.asarray(rest_dirs, dtype=float)
    sim = np.asarray(sim_dirs, dtype=float)
    a, b = np.broadcast_arrays(rest, sim)
    if a.ndim < 1 or a.shape[-1] != 3:
        raise ValueError("rest_dirs e sim_dirs precisam ter ultima dimensao igual a 3")

    ua, na = _unit_vectors(a)
    ub, nb = _unit_vectors(b)
    valid = (na > 1e-12) & (nb > 1e-12)

    dots = np.clip(np.sum(ua * ub, axis=-1), -1.0, 1.0)
    cross = np.cross(ua, ub)

    out = np.zeros((*a.shape[:-1], 4), dtype=float)
    out[..., 0] = 1.0

    # Caso antiparalelo: gira 180 graus ao redor de um eixo ortogonal estável
    anti = valid & (dots < -1.0 + 1e-6)
    if np.any(anti):
        a_anti = ua[anti]
        pick = np.zeros_like(a_anti)
        use_x = np.abs(a_anti[..., 0]) < 0.9
        pick[use_x, 0] = 1.0
        pick[~use_x, 1] = 1.0
        ortho = np.cross(a_anti, pick)
        ortho_u, _ = _unit_vectors(ortho)
        q_anti = np.zeros((len(a_anti), 4), dtype=float)
        q_anti[:, 1:] = ortho_u
        out[anti] = q_anti

    regular = valid & (~anti)
    if np.any(regular):
        w = 1.0 + dots[regular]
        xyz = cross[regular]
        q_reg = np.concatenate([w[..., None], xyz], axis=-1)
        q_norm = np.linalg.norm(q_reg, axis=-1, keepdims=True)
        out[regular] = q_reg / np.maximum(q_norm, 1e-12)

    return out


def _clamp_direction_cone(sim_dir: np.ndarray, rest_dir: np.ndarray, max_rad: float) -> tuple[np.ndarray, bool]:
    """Limita a direção unitária `sim_dir` ao cone de abertura `max_rad` em torno de `rest_dir`."""
    dot = float(np.clip(np.dot(sim_dir, rest_dir), -1.0, 1.0))
    angle = math.acos(dot)
    if angle <= max_rad + 1e-12:
        return sim_dir, False
    ortho = sim_dir - dot * rest_dir
    ortho_norm = float(np.linalg.norm(ortho))
    if ortho_norm < 1e-12:
        pick = np.array([1.0, 0.0, 0.0]) if abs(rest_dir[0]) < 0.9 else np.array([0.0, 1.0, 0.0])
        ortho = np.cross(rest_dir, pick)
        ortho_norm = float(np.linalg.norm(ortho))
    ortho_u = ortho / max(ortho_norm, 1e-12)
    clamped = math.cos(max_rad) * rest_dir + math.sin(max_rad) * ortho_u
    clamped /= max(float(np.linalg.norm(clamped)), 1e-12)
    return clamped, True


def _scale_direction_towards_rest(sim_dir: np.ndarray, rest_dir: np.ndarray, scale: float) -> np.ndarray:
    """Escala o ângulo entre `rest_dir` e `sim_dir` pelo fator `scale` em [0, 1], preservando norma unitária."""
    if scale >= 1.0 - 1e-9:
        return sim_dir
    if scale <= 1e-9:
        return rest_dir.copy()
    dot = float(np.clip(np.dot(sim_dir, rest_dir), -1.0, 1.0))
    angle = math.acos(dot)
    if angle < 1e-9:
        return sim_dir
    new_angle = angle * scale
    ortho = sim_dir - dot * rest_dir
    ortho_norm = float(np.linalg.norm(ortho))
    if ortho_norm < 1e-12:
        return rest_dir.copy()
    ortho_u = ortho / ortho_norm
    res = math.cos(new_angle) * rest_dir + math.sin(new_angle) * ortho_u
    return res / max(float(np.linalg.norm(res)), 1e-12)


def _blend_directions(dir_a: np.ndarray, dir_b: np.ndarray, weight_b: float) -> np.ndarray:
    """Interpolação esférica simples (SLERP/NLERP) entre duas direções unitárias."""
    w = float(np.clip(weight_b, 0.0, 1.0))
    dot = float(np.clip(np.dot(dir_a, dir_b), -1.0, 1.0))
    if dot > 0.9995:
        out = (1.0 - w) * dir_a + w * dir_b
        return out / max(float(np.linalg.norm(out)), 1e-12)
    angle = math.acos(dot)
    sin_a = math.sin(angle)
    if sin_a < 1e-9:
        return dir_a.copy()
    s0 = math.sin((1.0 - w) * angle) / sin_a
    s1 = math.sin(w * angle) / sin_a
    out = s0 * dir_a + s1 * dir_b
    return out / max(float(np.linalg.norm(out)), 1e-12)


def _reconstruct_chain(base_p: np.ndarray, dirs: np.ndarray, link_lens: np.ndarray) -> np.ndarray:
    """Reconstrói posições (L+1, 3) a partir da raiz, direções unitárias e comprimentos exatos."""
    l_count = len(link_lens)
    pts = np.empty((l_count + 1, 3), dtype=float)
    pts[0] = base_p
    for i in range(l_count):
        pts[i + 1] = pts[i] + dirs[i] * link_lens[i]
    return pts


def solve_spring_chain(
    base_pos: np.ndarray,
    base_rot_mats: np.ndarray | None,
    rest_offsets: np.ndarray,
    fps: float,
    preset: str = "cauda_elastica",
    overrides: dict[str, Any] | None = None,
    loop: bool = False,
    warmup_cycles: int = 2,
    max_energy_ratio: float = 0.85,
    primary_speed: np.ndarray | None = None,
) -> dict[str, Any]:
    """Simula cadeia secundária de molas amortecidas com preservação exata de comprimentos e fechamento opcional de ciclo."""
    if preset not in SPRING_PRESETS:
        raise ValueError(f"Preset desconhecido '{preset}'. Opcoes: {sorted(SPRING_PRESETS)}")
    if fps <= 0:
        raise ValueError("fps precisa ser maior que zero")

    b_pos = np.asarray(base_pos, dtype=float)
    r_off = np.asarray(rest_offsets, dtype=float)
    if b_pos.ndim != 2 or b_pos.shape[1] != 3 or len(b_pos) < 1:
        raise ValueError("base_pos precisa ter formato (N, 3) com N >= 1")
    if r_off.ndim != 2 or r_off.shape[1] != 3 or len(r_off) < 1:
        raise ValueError("rest_offsets precisa ter formato (L, 3) com L >= 1")
    if not (np.isfinite(b_pos).all() and np.isfinite(r_off).all()):
        raise ValueError("base_pos ou rest_offsets contem NaN ou infinito")

    n = len(b_pos)
    l_count = len(r_off)

    if base_rot_mats is None:
        r_mats = np.broadcast_to(np.eye(3, dtype=float), (n, 3, 3)).copy()
    else:
        r_mats = np.asarray(base_rot_mats, dtype=float)
        if r_mats.shape != (n, 3, 3) or not np.isfinite(r_mats).all():
            raise ValueError("base_rot_mats precisa ter formato (N, 3, 3) sem NaN ou infinito")

    params = dict(SPRING_PRESETS[preset])
    if overrides:
        for k, v in overrides.items():
            params[k] = float(v)

    stiffness = max(0.0, float(params["stiffness"]))
    damping = max(0.0, float(params["damping"]))
    gravity = float(params["gravity"])
    drag = max(0.0, float(params["drag"]))
    max_angle_deg = float(np.clip(params["max_angle_deg"], 0.0, 180.0))
    max_angle_rad = math.radians(max_angle_deg)
    amplitude_limit = max(0.01, float(params["amplitude_limit"]))

    link_lens = np.linalg.norm(r_off, axis=-1)
    if np.any(link_lens <= 1e-9):
        raise ValueError("Todos os elos em rest_offsets precisam ter comprimento positivo")

    # Direções unitárias de repouso no mundo em cada quadro: (N, L, 3)
    rest_world_vecs = np.einsum("nij,lj->nli", r_mats, r_off)
    rest_world_dirs = rest_world_vecs / link_lens[None, :, None]
    rest_world_pos = np.empty((n, l_count + 1, 3), dtype=float)
    rest_world_pos[:, 0, :] = b_pos
    for i in range(l_count):
        rest_world_pos[:, i + 1, :] = rest_world_pos[:, i, :] + rest_world_vecs[:, i, :]

    # Sub-passos para estabilidade mesmo em alta rigidez e baixo FPS
    omega = math.sqrt(max(stiffness, 1.0))
    substeps = int(min(32, max(6, math.ceil(omega * 8.0 / float(fps)))))
    dt_frame = 1.0 / float(fps)
    dt_sub = dt_frame / substeps

    # Estado inicial em repouso no quadro 0
    pos = rest_world_pos[0].copy()
    vel = np.zeros((l_count + 1, 3), dtype=float)
    grav_vec = np.array([0.0, 0.0, -gravity], dtype=float)

    def step_to_frame(prev_idx: int, curr_idx: int) -> tuple[np.ndarray, int]:
        nonlocal pos, vel
        clamped_here = 0
        b0 = b_pos[prev_idx]
        b1 = b_pos[curr_idx]
        d0 = rest_world_dirs[prev_idx]
        d1 = rest_world_dirs[curr_idx]

        for s in range(1, substeps + 1):
            u = s / substeps
            b_sub = (1.0 - u) * b0 + u * b1
            p_prev_root = pos[0].copy()
            pos[0] = b_sub
            vel[0] = (pos[0] - p_prev_root) / dt_sub

            for i in range(l_count):
                r_dir = _blend_directions(d0[i], d1[i], u)
                target = pos[i] + r_dir * link_lens[i]
                p_prev = pos[i + 1].copy()

                acc = stiffness * (target - pos[i + 1]) - damping * (vel[i + 1] - vel[i]) - drag * vel[i + 1] + grav_vec
                vel[i + 1] = vel[i + 1] + acc * dt_sub
                pos[i + 1] = pos[i + 1] + vel[i + 1] * dt_sub

                # Restrição de comprimento exato + limite angular
                delta = pos[i + 1] - pos[i]
                d_norm = float(np.linalg.norm(delta))
                cur_dir = delta / d_norm if d_norm > 1e-12 else r_dir.copy()

                cur_dir, hit_cone = _clamp_direction_cone(cur_dir, r_dir, max_angle_rad)
                if hit_cone and s == substeps:
                    clamped_here += 1

                pos[i + 1] = pos[i] + cur_dir * link_lens[i]

                # Limite de amplitude relativa ao alvo animado para evitar elongação excessiva
                max_disp = amplitude_limit * float(np.sum(link_lens[: i + 1]))
                rest_tip = pos[0]
                for k in range(i + 1):
                    rk = _blend_directions(d0[k], d1[k], u)
                    rest_tip = rest_tip + rk * link_lens[k]
                off = pos[i + 1] - rest_tip
                off_norm = float(np.linalg.norm(off))
                if off_norm > max_disp and off_norm > 1e-12:
                    # Ajusta ângulo do elo atual em direção ao repouso mantendo comprimento exato
                    tighter = _scale_direction_towards_rest(cur_dir, r_dir, max_disp / off_norm)
                    pos[i + 1] = pos[i] + tighter * link_lens[i]
                    if s == substeps:
                        clamped_here += 1

                vel[i + 1] = (pos[i + 1] - p_prev) / dt_sub

        return pos.copy(), clamped_here

    positions = np.empty((n, l_count + 1, 3), dtype=float)
    angle_clamped_events = 0

    if loop and n >= 2:
        closed_endpoints = float(np.linalg.norm(b_pos[-1] - b_pos[0])) < 1e-4
        passes = max(0, int(warmup_cycles)) + 1
        for pass_idx in range(passes):
            is_last = pass_idx == passes - 1
            if pass_idx == 0:
                positions[0] = pos.copy()
                seq = range(1, n)
                prev = 0
            else:
                if closed_endpoints:
                    # Quadro n-1 coincide com quadro 0: salva estado aquecido e avança 1..n-1
                    if is_last:
                        positions[0] = pos.copy()
                    seq = range(1, n)
                    prev = 0
                else:
                    seq = range(0, n)
                    prev = n - 1
            for idx in seq:
                if idx == 0 and pass_idx > 0 and not closed_endpoints:
                    # Transição circular de n-1 para 0 preservando deslocamento local
                    pos_rel = pos - b_pos[prev]
                    pos = b_pos[0] + pos_rel
                p_frame, c_hits = step_to_frame(prev, idx)
                if is_last:
                    positions[idx] = p_frame
                    angle_clamped_events += c_hits
                prev = idx

        # Mistura suave nos quadros finais para garantir costura circular limpa
        if n >= 4:
            blend_len = min(max(2, n // 5), max(2, int(round(0.25 * fps))))
            start_dirs = (positions[0, 1:] - positions[0, :-1]) / link_lens[:, None]
            for k in range(blend_len):
                f_idx = n - blend_len + k
                w = (k + 1) / blend_len
                smooth_w = w * w * (3.0 - 2.0 * w)
                cur_dirs = (positions[f_idx, 1:] - positions[f_idx, :-1]) / link_lens[:, None]
                blended = np.empty_like(cur_dirs)
                for i in range(l_count):
                    blended[i] = _blend_directions(cur_dirs[i], start_dirs[i], smooth_w)
                    blended[i], _ = _clamp_direction_cone(blended[i], rest_world_dirs[f_idx, i], max_angle_rad)
                positions[f_idx] = _reconstruct_chain(b_pos[f_idx], blended, link_lens)
    else:
        positions[0] = pos.copy()
        for idx in range(1, n):
            p_frame, c_hits = step_to_frame(idx - 1, idx)
            positions[idx] = p_frame
            angle_clamped_events += c_hits

    # Limite de energia secundária em relação à velocidade primária (`secundaria_domina`)
    energy_clamped = False
    energy_scale = 1.0
    if primary_speed is not None and n >= 2:
        p_spd = np.asarray(primary_speed, dtype=float)
        if p_spd.ndim == 2:
            p_spd = np.linalg.norm(p_spd, axis=-1)
        if p_spd.shape != (n,) or not np.isfinite(p_spd).all():
            raise ValueError("primary_speed precisa ter formato (N,) ou (N, 3) sem NaN ou infinito")

        prim_peak = float(np.max(p_spd))
        cap = max(0.0, float(max_energy_ratio)) * prim_peak

        for _ in range(2):
            sec_disp = positions[:, 1:, :] - rest_world_pos[:, 1:, :]
            sec_vel = np.diff(sec_disp, axis=0) * float(fps)
            sec_speed = np.max(np.linalg.norm(sec_vel, axis=-1), axis=-1) if len(sec_vel) else np.zeros(1)
            sec_peak = float(np.max(sec_speed))
            if sec_peak <= cap + 1e-6:
                break
            energy_clamped = True
            iter_scale = cap / max(sec_peak, 1e-9)
            energy_scale *= iter_scale
            for t in range(n):
                cur_dirs = (positions[t, 1:] - positions[t, :-1]) / link_lens[:, None]
                scaled_dirs = np.empty_like(cur_dirs)
                for i in range(l_count):
                    scaled_dirs[i] = _scale_direction_towards_rest(cur_dirs[i], rest_world_dirs[t, i], iter_scale)
                positions[t] = _reconstruct_chain(b_pos[t], scaled_dirs, link_lens)

    sim_dirs = (positions[:, 1:, :] - positions[:, :-1, :]) / link_lens[None, :, None]
    dots = np.clip(np.sum(sim_dirs * rest_world_dirs, axis=-1), -1.0, 1.0)
    rotations_delta_deg = np.degrees(np.arccos(dots))

    if n >= 2:
        rel_start = positions[0, 1:] - b_pos[0]
        rel_end = positions[-1, 1:] - b_pos[-1]
        loop_seam_error = float(np.max(np.linalg.norm(rel_end - rel_start, axis=-1)))
    else:
        loop_seam_error = 0.0

    total_slots = max(1, n * l_count)
    angle_ratio = float(angle_clamped_events) / total_slots
    if energy_clamped:
        clamped_ratio = float(max(angle_ratio, 1.0 - energy_scale))
    else:
        clamped_ratio = float(min(1.0, angle_ratio))

    return {
        "preset": preset,
        "params": params,
        "positions": positions,
        "rotations_delta_deg": rotations_delta_deg,
        "loop_seam_error": round(loop_seam_error, 6),
        "clamped_ratio": round(clamped_ratio, 6),
        "max_angle_deg": round(float(np.max(rotations_delta_deg)), 4),
    }
