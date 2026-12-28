"""Matemática pura em NumPy para ritmo, quantização de desenhos, breakdowns em arco e moving holds."""
from __future__ import annotations

import math
from typing import Any

import numpy as np


def quantize_drawings_map(
    frames: list[int],
    step: int = 2,
    protected: set[int] | None = None,
) -> dict[int, int]:
    """Mapeia cada quadro para o quadro de pose segurada (em 1s/2s/3s).

    Quadros em `protected` (contatos, impactos, acentos) sempre apontam para si mesmos
    e reiniciam o bloco de exposição a partir dali.
    """
    if not frames:
        return {}
    cadence = max(1, int(step))
    keep = {int(f) for f in protected} if protected else set()
    ordered = sorted({int(f) for f in frames})

    mapping: dict[int, int] = {}
    current_src: int | None = None

    for frame in ordered:
        if current_src is None or frame in keep or (frame - current_src) >= cadence:
            current_src = frame
        mapping[frame] = current_src
    return mapping


def extract_ref_durations(video_json: dict[str, Any]) -> list[int]:
    """Lê com segurança as durações dos desenhos (`hold`) da saída de `video/rhythm.py`."""
    if not isinstance(video_json, dict):
        return []

    drawings: list[Any] | None = None
    shots = video_json.get("shots")
    if isinstance(shots, list) and shots:
        valid_shots = [s for s in shots if isinstance(s, dict)]
        if valid_shots:
            main_shot = max(valid_shots, key=lambda s: len(s.get("drawings") or []))
            raw_drawings = main_shot.get("drawings")
            if isinstance(raw_drawings, list):
                drawings = raw_drawings

    if not drawings and isinstance(video_json.get("drawings"), list):
        drawings = video_json["drawings"]

    if drawings is not None:
        holds: list[int] = []
        frames_fallback: list[int] = []
        for item in drawings:
            if isinstance(item, dict):
                if "hold" in item and item["hold"] is not None:
                    try:
                        holds.append(max(1, int(round(float(item["hold"])))))
                    except (TypeError, ValueError):
                        continue
                elif "frame" in item and item["frame"] is not None:
                    try:
                        frames_fallback.append(int(item["frame"]))
                    except (TypeError, ValueError):
                        continue
            elif isinstance(item, (int, float)) and item > 0:
                holds.append(max(1, int(round(float(item)))))
        if holds:
            return holds
        if len(frames_fallback) >= 2:
            diffs = [max(1, b - a) for a, b in zip(frames_fallback, frames_fallback[1:])]
            diffs.append(diffs[-1])
            return diffs
        if len(frames_fallback) == 1:
            return [1]

    for key in ("durations", "holds"):
        seq = video_json.get(key)
        if isinstance(seq, list):
            out = []
            for val in seq:
                if isinstance(val, (int, float)) and val > 0:
                    out.append(max(1, int(round(float(val)))))
            if out:
                return out

    return []


def remap_keys_to_ref_durations(
    key_frames: list[int],
    ref_drawing_durations: list[int],
    target_start: int | None = None,
    total_target_frames: int | None = None,
) -> list[int]:
    """Redistribui `key_frames` proporcionalmente pelas fronteiras de `ref_drawing_durations`.

    Preserva âncoras de início e fim (ajustadas a `total_target_frames`, se fornecido) e garante
    ordem estritamente crescente.
    """
    if not key_frames:
        return []

    keys = sorted(int(k) for k in key_frames)
    n = len(keys)
    orig_start, orig_end = keys[0], keys[-1]
    out_start = int(target_start) if target_start is not None else orig_start

    if n == 1:
        return [out_start]

    if total_target_frames is not None:
        target_span = max(n - 1, int(total_target_frames) - 1)
    else:
        target_span = max(n - 1, orig_end - orig_start)
    out_end = out_start + target_span

    orig_span = max(1, orig_end - orig_start)
    u = np.array([(k - orig_start) / orig_span for k in keys], dtype=np.float64)

    durations = [max(1.0, float(d)) for d in ref_drawing_durations if d is not None and float(d) > 0.0]
    if durations:
        cum = np.concatenate(([0.0], np.cumsum(durations, dtype=np.float64)))
        cum_norm = cum / cum[-1]
        ref_u = np.linspace(0.0, 1.0, len(cum_norm), dtype=np.float64)
        warped = np.interp(u, ref_u, cum_norm)
    else:
        warped = u

    raw_out = [int(round(out_start + w * target_span)) for w in warped]
    raw_out[0] = out_start
    raw_out[-1] = out_end

    # Garante monotonicidade estrita preservando exatamente as âncoras inicial e final
    for i in range(1, n - 1):
        min_allowed = raw_out[i - 1] + 1
        max_allowed = out_end - (n - 1 - i)
        raw_out[i] = max(min_allowed, min(max_allowed, raw_out[i]))

    return raw_out


def compute_moving_hold_offsets(
    length: int,
    direction: np.ndarray,
    amplitude: float = 0.03,
    breath_cycles: float = 1.0,
) -> np.ndarray:
    """Gera deslocamentos `(length, D)` suaves ao longo de `direction` com pontas em zero.

    Evita `pausa_morta` com deriva orgânica modulada por respiração senoidal sem salto nos extremos.
    """
    dir_arr = np.asarray(direction, dtype=np.float64).reshape(-1)
    dim = dir_arr.size
    if length <= 0:
        return np.zeros((0, dim), dtype=np.float64)
    if length == 1:
        return np.zeros((1, dim), dtype=np.float64)

    norm = float(np.linalg.norm(dir_arr))
    if norm <= 1e-12 or amplitude == 0.0:
        return np.zeros((length, dim), dtype=np.float64)
    unit_dir = dir_arr / norm

    t = np.linspace(0.0, 1.0, int(length), dtype=np.float64)
    envelope = np.sin(np.pi * t) ** 2
    modulation = 0.75 + 0.25 * np.sin(2.0 * np.pi * float(breath_cycles) * t)
    scale = float(amplitude) * envelope * modulation
    scale[0] = 0.0
    scale[-1] = 0.0
    return scale[:, None] * unit_dir[None, :]


def _auto_orthogonal_normal(chord_dir: np.ndarray) -> np.ndarray:
    dim = chord_dir.size
    # Em 3D prefere o eixo Z (para cima no Blender) antes dos demais
    order = (2, 1, 0) if dim == 3 else tuple(range(dim))
    best_vec: np.ndarray | None = None
    best_abs_dot = float("inf")
    for idx in order:
        cand = np.zeros(dim, dtype=np.float64)
        cand[idx] = 1.0
        dot = abs(float(np.dot(cand, chord_dir)))
        if dot < 1.0 - 1e-6:
            ortho = cand - float(np.dot(cand, chord_dir)) * chord_dir
            nrm = float(np.linalg.norm(ortho))
            if nrm > 1e-12:
                return ortho / nrm
        if dot < best_abs_dot:
            best_abs_dot = dot
            best_vec = cand
    assert best_vec is not None
    ortho = best_vec - float(np.dot(best_vec, chord_dir)) * chord_dir
    nrm = float(np.linalg.norm(ortho))
    return ortho / nrm if nrm > 1e-12 else best_vec


def arc_breakdown_vector(
    a: np.ndarray,
    b: np.ndarray,
    bias: float = 0.5,
    arc_height: float = 0.15,
    overshoot: float = 0.0,
    pivot: np.ndarray | None = None,
    arc_normal: np.ndarray | None = None,
) -> np.ndarray:
    """Calcula a posição de breakdown entre `a` e `b` no parâmetro `t = bias + overshoot`.

    Com `pivot`, interpola esfericamente preservando a razão de comprimento radial (arco real de osso).
    Sem `pivot`, eleva perpendicularmente em `4 * arc_height * u * (1 - u)` ao longo de `arc_normal`.
    """
    a_arr = np.asarray(a, dtype=np.float64)
    b_arr = np.asarray(b, dtype=np.float64)
    t = float(bias) + float(overshoot)

    if pivot is not None:
        p_arr = np.asarray(pivot, dtype=np.float64)
        va = a_arr - p_arr
        vb = b_arr - p_arr
        ra = float(np.linalg.norm(va))
        rb = float(np.linalg.norm(vb))
        if ra > 1e-12 and rb > 1e-12:
            ua = va / ra
            ub = vb / rb
            dot = float(np.clip(np.dot(ua, ub), -1.0, 1.0))
            theta = math.acos(dot)
            r = (1.0 - t) * ra + t * rb

            if theta < 1e-6:
                dir_t = (1.0 - t) * ua + t * ub
                d_norm = float(np.linalg.norm(dir_t))
                dir_t = dir_t / d_norm if d_norm > 1e-12 else ua
            elif math.pi - theta < 1e-6:
                ortho: np.ndarray | None = None
                if arc_normal is not None:
                    n_arr = np.asarray(arc_normal, dtype=np.float64)
                    n_arr = n_arr - float(np.dot(n_arr, ua)) * ua
                    n_norm = float(np.linalg.norm(n_arr))
                    if n_norm > 1e-12:
                        ortho = n_arr / n_norm
                if ortho is None:
                    ortho = _auto_orthogonal_normal(ua)
                angle = t * math.pi
                dir_t = math.cos(angle) * ua + math.sin(angle) * ortho
            else:
                sin_theta = math.sin(theta)
                w0 = math.sin((1.0 - t) * theta) / sin_theta
                w1 = math.sin(t * theta) / sin_theta
                dir_t = w0 * ua + w1 * ub
                d_norm = float(np.linalg.norm(dir_t))
                if d_norm > 1e-12:
                    dir_t = dir_t / d_norm
            return p_arr + r * dir_t

    linear = (1.0 - t) * a_arr + t * b_arr
    chord = b_arr - a_arr
    chord_len = float(np.linalg.norm(chord))
    if chord_len <= 1e-12 or arc_height == 0.0:
        return linear

    chord_dir = chord / chord_len
    normal: np.ndarray | None = None
    if arc_normal is not None:
        n_arr = np.asarray(arc_normal, dtype=np.float64)
        n_arr = n_arr - float(np.dot(n_arr, chord_dir)) * chord_dir
        n_norm = float(np.linalg.norm(n_arr))
        if n_norm > 1e-12:
            normal = n_arr / n_norm
    if normal is None:
        normal = _auto_orthogonal_normal(chord_dir)

    u = min(max(t, 0.0), 1.0)
    lift = 4.0 * float(arc_height) * u * (1.0 - u)
    return linear + lift * normal


def slerp_quat(q0: np.ndarray, q1: np.ndarray, t: float) -> np.ndarray:
    """SLERP de quatérnio unitário `(w, x, y, z)` pelo caminho mais curto, com suporte a `t > 1.0`."""
    a = np.asarray(q0, dtype=np.float64).copy()
    b = np.asarray(q1, dtype=np.float64).copy()

    na = float(np.linalg.norm(a))
    nb = float(np.linalg.norm(b))
    a = a / na if na > 1e-12 else np.array([1.0, 0.0, 0.0, 0.0], dtype=np.float64)
    b = b / nb if nb > 1e-12 else np.array([1.0, 0.0, 0.0, 0.0], dtype=np.float64)

    dot = float(np.dot(a, b))
    if dot < 0.0:
        b = -b
        dot = -dot

    dot = min(dot, 1.0)
    t_f = float(t)

    if dot > 1.0 - 1e-6:
        res = (1.0 - t_f) * a + t_f * b
    else:
        theta = math.acos(dot)
        sin_theta = math.sin(theta)
        w0 = math.sin((1.0 - t_f) * theta) / sin_theta
        w1 = math.sin(t_f * theta) / sin_theta
        res = w0 * a + w1 * b

    n_res = float(np.linalg.norm(res))
    if n_res <= 1e-12:
        return np.array([1.0, 0.0, 0.0, 0.0], dtype=np.float64)
    return res / n_res
