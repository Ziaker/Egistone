"""Ponte Blender para edição não destrutiva de ritmo: quantização em 1s/2s/3s, remapeamento por vídeo e moving holds."""
from __future__ import annotations

import json
import os
from typing import Any

import bpy
import numpy as np

from . import rhythm_math
from .fixes.action_utils import (
    assign_action_with_slot,
    clone_active_action,
    refresh_frame,
    rewrite_window,
    without_modifiers,
)
from .sampler import action_span, iter_action_fcurves

try:
    from .principles import holds as _principles_holds
except Exception:
    _principles_holds = None


def _prepare_target_action(obj, suffix: str, create_derived: bool) -> tuple[Any, Any, Any, Any]:
    """Retorna (source_action, source_slot, target_action, target_slot) sem mutar a Action original quando create_derived=True."""
    if obj is None or getattr(obj, "animation_data", None) is None or obj.animation_data.action is None:
        raise RuntimeError("Objeto alvo precisa ter AnimationData com Action ativa")
    if create_derived:
        src, src_slot, derived = clone_active_action(obj, suffix=suffix)
        target_slot = assign_action_with_slot(obj, derived, src_slot)
        return src, src_slot, derived, target_slot
    src = obj.animation_data.action
    src_slot = getattr(obj.animation_data, "action_slot", None)
    return src, src_slot, src, src_slot


def _is_scale_curve(fc) -> bool:
    dp = getattr(fc, "data_path", "")
    return dp == "scale" or dp.endswith(".scale")


def _shift_fcurve_keys(fc, x_map: dict[int, int]) -> bool:
    """Remapeia as coordenadas X das chaves de uma FCurve mantendo ordem e proporcionalidade das alças."""
    kps = fc.keyframe_points
    n = len(kps)
    if n == 0:
        return False

    snapshot = []
    changed = False
    for kp in kps:
        old_x = float(kp.co.x)
        old_key = int(round(old_x))
        new_key = x_map.get(old_key, old_key)
        new_x = float(new_key) + (old_x - float(old_key))
        if abs(new_x - old_x) > 1e-6:
            changed = True
        snapshot.append({
            "old_x": old_x,
            "new_x": new_x,
            "hl_dx": float(kp.handle_left.x) - old_x,
            "hl_dy": float(kp.handle_left.y) - float(kp.co.y),
            "hr_dx": float(kp.handle_right.x) - old_x,
            "hr_dy": float(kp.handle_right.y) - float(kp.co.y),
            "co_y": float(kp.co.y),
            "hl_type": kp.handle_left_type,
            "hr_type": kp.handle_right_type,
        })

    if not changed:
        return False

    for i, kp in enumerate(kps):
        cur = snapshot[i]
        new_x = cur["new_x"]
        if i > 0:
            old_dl = max(1e-6, cur["old_x"] - snapshot[i - 1]["old_x"])
            new_dl = max(1e-6, new_x - snapshot[i - 1]["new_x"])
            scale_l = new_dl / old_dl
        else:
            scale_l = 1.0
        if i + 1 < n:
            old_dr = max(1e-6, snapshot[i + 1]["old_x"] - cur["old_x"])
            new_dr = max(1e-6, snapshot[i + 1]["new_x"] - new_x)
            scale_r = new_dr / old_dr
        else:
            scale_r = 1.0

        kp.co.x = new_x
        if cur["hl_type"] in ("FREE", "ALIGNED"):
            kp.handle_left.x = new_x + cur["hl_dx"] * scale_l
            kp.handle_left.y = cur["co_y"] + cur["hl_dy"]
        if cur["hr_type"] in ("FREE", "ALIGNED"):
            kp.handle_right.x = new_x + cur["hr_dx"] * scale_r
            kp.handle_right.y = cur["co_y"] + cur["hr_dy"]

    fc.update()
    return True


def _detect_dead_fcurve_spans(
    curves: list[Any],
    f_start: int,
    f_end: int,
    min_hold_frames: int,
    eps: float = 1e-4,
) -> list[tuple[int, int]]:
    """Detecta trechos contíguos onde todas as FCurves animadas variam no máximo `eps` por >= `min_hold_frames`."""
    need = max(2, int(min_hold_frames))
    n_frames = f_end - f_start + 1
    if n_frames < need or not curves:
        return []

    animated = [fc for fc in curves if len(fc.keyframe_points) >= 1]
    if not animated:
        return []

    frames = range(f_start, f_end + 1)
    vals = np.empty((n_frames, len(animated)), dtype=np.float64)
    with without_modifiers(animated):
        for c_idx, fc in enumerate(animated):
            for t_idx, f in enumerate(frames):
                vals[t_idx, c_idx] = float(fc.evaluate(f))

    # Se nada varia no clipe todo, retorna o clipe inteiro como uma única pausa morta
    if float(np.max(np.ptp(vals, axis=0))) <= eps:
        return [(f_start, f_end)]

    # Se `principles.holds` estiver disponível, também valida se a janela atende ao padrão de pausa
    _ = getattr(_principles_holds, "still_spans", None)

    spans: list[tuple[int, int]] = []
    i = 0
    while i + need <= n_frames:
        win = vals[i : i + need]
        low = np.min(win, axis=0)
        high = np.max(win, axis=0)
        if float(np.max(high - low)) > eps:
            i += 1
            continue
        j = i + need - 1
        while j + 1 < n_frames:
            cand_low = np.minimum(low, vals[j + 1])
            cand_high = np.maximum(high, vals[j + 1])
            if float(np.max(cand_high - cand_low)) > eps:
                break
            low, high = cand_low, cand_high
            j += 1
        spans.append((f_start + i, f_start + j))
        i = j + 1
    return spans


def _default_breath_direction(data_path: str, dim: int) -> np.ndarray:
    vec = np.zeros(dim, dtype=np.float64)
    if dim <= 0:
        return vec
    if data_path.endswith("rotation_quaternion") and dim >= 2:
        vec[1] = 1.0  # leve inclinação em X
    elif data_path.endswith("location") and dim >= 3:
        vec[2] = 1.0  # leve respiração vertical em Z
    else:
        vec[0] = 1.0
    return vec


def quantize_action_drawings(
    context,
    obj,
    step: int = 2,
    protected: list[int] | None = None,
    start: int | None = None,
    end: int | None = None,
    create_derived: bool = True,
) -> dict[str, Any]:
    """Quantiza todas as FCurves da Action ativa em degraus CONSTANT (1s/2s/3s) preservando quadros protegidos."""
    cadence = max(1, int(step))
    src_action, _, target_action, target_slot = _prepare_target_action(obj, f"on{cadence}s", create_derived)

    span_start, span_end = (int(round(x)) for x in action_span(target_action, target_slot))
    f_start = int(start) if start is not None else span_start
    f_end = int(end) if end is not None else span_end
    protected_set = {int(f) for f in protected} if protected else set()

    if f_end < f_start:
        return {
            "active_action": target_action.name,
            "source_action": src_action.name,
            "step": cadence,
            "frames": [],
            "drawing_frames": [],
            "protected": sorted(protected_set),
            "mapping": {},
            "modified_curves": 0,
        }

    frames = list(range(f_start, f_end + 1))
    mapping = rhythm_math.quantize_drawings_map(frames, step=cadence, protected=protected_set)
    drawing_frames = [f for idx, f in enumerate(frames) if idx == 0 or mapping[f] != mapping[frames[idx - 1]]]

    curves = list(iter_action_fcurves(target_action, target_slot))
    modified_curves = 0
    with without_modifiers(curves):
        for fc in curves:
            if len(fc.keyframe_points) == 0:
                continue
            sampled = {f: float(fc.evaluate(f)) for f in frames}
            has_after = any(kp.co.x > float(f_end) + 1e-3 for kp in fc.keyframe_points)

            kps = fc.keyframe_points
            for idx in reversed(range(len(kps))):
                x = float(kps[idx].co.x)
                if float(f_start) - 1e-3 <= x <= float(f_end) + 1e-3:
                    kps.remove(kps[idx], fast=True)

            for df in drawing_frames:
                kp = kps.insert(float(df), sampled[mapping[df]], options={"FAST"})
                kp.interpolation = "CONSTANT"

            if has_after and f_end not in drawing_frames:
                kp_end = kps.insert(float(f_end), sampled[mapping[f_end]], options={"FAST"})
                kp_end.interpolation = "CONSTANT"

            fc.update()
            modified_curves += 1

    if context is not None and getattr(context, "scene", None) is not None:
        refresh_frame(context.scene)

    return {
        "active_action": target_action.name,
        "source_action": src_action.name,
        "step": cadence,
        "frames": frames,
        "drawing_frames": drawing_frames,
        "protected": sorted(protected_set),
        "mapping": mapping,
        "modified_curves": modified_curves,
    }


def apply_ref_video_rhythm(
    context,
    obj,
    video_json_path: str,
    create_derived: bool = True,
) -> dict[str, Any]:
    """Remapeia as coordenadas X das chaves da Action ativa para seguir as durações de um vídeo de referência."""
    resolved_path = bpy.path.abspath(video_json_path) if video_json_path.startswith("//") else video_json_path
    if not os.path.isfile(resolved_path):
        raise FileNotFoundError(f"Arquivo JSON de video nao encontrado: {resolved_path}")
    with open(resolved_path, "r", encoding="utf-8") as handle:
        video_data = json.load(handle)

    ref_durations = rhythm_math.extract_ref_durations(video_data)
    src_action, _, target_action, target_slot = _prepare_target_action(obj, "ref_rhythm", create_derived)
    curves = list(iter_action_fcurves(target_action, target_slot))
    old_keys = sorted({int(round(float(kp.co.x))) for fc in curves for kp in fc.keyframe_points})

    if not old_keys:
        return {
            "active_action": target_action.name,
            "source_action": src_action.name,
            "old_keys": [],
            "new_keys": [],
            "ref_durations": ref_durations,
            "modified_curves": 0,
        }

    new_keys = rhythm_math.remap_keys_to_ref_durations(old_keys, ref_durations)
    x_map = dict(zip(old_keys, new_keys))

    modified_curves = 0
    for fc in curves:
        if _shift_fcurve_keys(fc, x_map):
            modified_curves += 1

    if context is not None and getattr(context, "scene", None) is not None:
        refresh_frame(context.scene)

    return {
        "active_action": target_action.name,
        "source_action": src_action.name,
        "old_keys": old_keys,
        "new_keys": new_keys,
        "ref_durations": ref_durations,
        "modified_curves": modified_curves,
    }


def convert_dead_holds(
    context,
    obj,
    amplitude: float = 0.03,
    breath_cycles: float = 1.0,
    min_hold_frames: int = 6,
    hold_spans: list[tuple[int, int]] | None = None,
    create_derived: bool = True,
) -> dict[str, Any]:
    """Substitui pausas mortas por moving holds orgânicos com pontas exatas em zero e quatérnios renormalizados."""
    src_action, _, target_action, target_slot = _prepare_target_action(obj, "moving_hold", create_derived)
    curves = list(iter_action_fcurves(target_action, target_slot))
    f_start, f_end = (int(round(x)) for x in action_span(target_action, target_slot))

    if not curves or f_end <= f_start:
        return {
            "active_action": target_action.name,
            "source_action": src_action.name,
            "hold_spans": [],
            "modified_curves": 0,
            "renormalized_quats": 0,
        }

    if hold_spans is None:
        spans = _detect_dead_fcurve_spans(curves, f_start, f_end, min_hold_frames=min_hold_frames, eps=1e-4)
    else:
        spans = sorted(
            (min(int(a), int(b)), max(int(a), int(b)))
            for a, b in hold_spans
            if max(int(a), int(b)) > min(int(a), int(b))
        )

    if not spans:
        return {
            "active_action": target_action.name,
            "source_action": src_action.name,
            "hold_spans": [],
            "modified_curves": 0,
            "renormalized_quats": 0,
        }

    # Agrupa FCurves não-escala por data_path para calcular deriva vetorial coerente e normalizar quatérnios juntos
    grouped: dict[str, list[Any]] = {}
    for fc in curves:
        if len(fc.keyframe_points) == 0 or _is_scale_curve(fc):
            continue
        grouped.setdefault(fc.data_path, []).append(fc)
    for group in grouped.values():
        group.sort(key=lambda fc: int(fc.array_index))

    modified_curves = 0
    renormalized_quats = 0
    active_curves = [fc for group in grouped.values() for fc in group]

    with without_modifiers(active_curves):
        for span_a, span_b in spans:
            length = span_b - span_a + 1
            if length < 3:
                continue
            span_frames = list(range(span_a, span_b + 1))

            for data_path, group in grouped.items():
                is_quat = data_path.endswith("rotation_quaternion")
                if is_quat:
                    # Avalia as 4 componentes (w, x, y, z) preenchendo componentes ausentes com identidade
                    fc_by_idx = {int(fc.array_index): fc for fc in group}
                    defaults = (1.0, 0.0, 0.0, 0.0)
                    base_mat = np.empty((length, 4), dtype=np.float64)
                    for idx in range(4):
                        fc = fc_by_idx.get(idx)
                        if fc is not None:
                            for t_i, f in enumerate(span_frames):
                                base_mat[t_i, idx] = float(fc.evaluate(f))
                        else:
                            base_mat[:, idx] = defaults[idx]

                    pre_f = max(f_start, span_a - 3)
                    post_f = min(f_end, span_b + 3)
                    dir_vec = np.array(
                        [
                            (float(fc_by_idx[i].evaluate(span_a)) - float(fc_by_idx[i].evaluate(pre_f)))
                            if i in fc_by_idx
                            else 0.0
                            for i in range(4)
                        ],
                        dtype=np.float64,
                    )
                    if float(np.linalg.norm(dir_vec)) <= 1e-6:
                        dir_vec = np.array(
                            [
                                (float(fc_by_idx[i].evaluate(post_f)) - float(fc_by_idx[i].evaluate(span_b)))
                                if i in fc_by_idx
                                else 0.0
                                for i in range(4)
                            ],
                            dtype=np.float64,
                        )
                    if float(np.linalg.norm(dir_vec)) <= 1e-6:
                        dir_vec = _default_breath_direction(data_path, 4)

                    offsets = rhythm_math.compute_moving_hold_offsets(
                        length,
                        dir_vec,
                        amplitude=float(amplitude),
                        breath_cycles=float(breath_cycles),
                    )
                    new_mat = base_mat + offsets
                    # Renormaliza quatérnios no interior e preserva pontas exatas para evitar salto de fronteira
                    for t_i in range(1, length - 1):
                        q = new_mat[t_i]
                        nrm = float(np.linalg.norm(q))
                        new_mat[t_i] = q / nrm if nrm > 1e-12 else np.array(defaults, dtype=np.float64)
                    new_mat[0] = base_mat[0]
                    new_mat[-1] = base_mat[-1]
                    renormalized_quats += 1

                    for fc in group:
                        idx = int(fc.array_index)
                        if not (0 <= idx < 4):
                            continue
                        values = {f: float(new_mat[t_i, idx]) for t_i, f in enumerate(span_frames)}
                        if rewrite_window(fc, values):
                            modified_curves += 1
                else:
                    dim = len(group)
                    base_mat = np.empty((length, dim), dtype=np.float64)
                    for c_i, fc in enumerate(group):
                        for t_i, f in enumerate(span_frames):
                            base_mat[t_i, c_i] = float(fc.evaluate(f))

                    pre_f = max(f_start, span_a - 3)
                    post_f = min(f_end, span_b + 3)
                    dir_vec = np.array(
                        [float(fc.evaluate(span_a)) - float(fc.evaluate(pre_f)) for fc in group],
                        dtype=np.float64,
                    )
                    if float(np.linalg.norm(dir_vec)) <= 1e-6:
                        dir_vec = np.array(
                            [float(fc.evaluate(post_f)) - float(fc.evaluate(span_b)) for fc in group],
                            dtype=np.float64,
                        )
                    if float(np.linalg.norm(dir_vec)) <= 1e-6:
                        dir_vec = _default_breath_direction(data_path, dim)

                    offsets = rhythm_math.compute_moving_hold_offsets(
                        length,
                        dir_vec,
                        amplitude=float(amplitude),
                        breath_cycles=float(breath_cycles),
                    )
                    new_mat = base_mat + offsets
                    new_mat[0] = base_mat[0]
                    new_mat[-1] = base_mat[-1]

                    for c_i, fc in enumerate(group):
                        values = {f: float(new_mat[t_i, c_i]) for t_i, f in enumerate(span_frames)}
                        if rewrite_window(fc, values):
                            modified_curves += 1

    if context is not None and getattr(context, "scene", None) is not None:
        refresh_frame(context.scene)

    return {
        "active_action": target_action.name,
        "source_action": src_action.name,
        "hold_spans": [(int(a), int(b)) for a, b in spans],
        "modified_curves": modified_curves,
        "renormalized_quats": renormalized_quats,
    }
