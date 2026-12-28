"""Correções reversíveis para os princípios de animação do Motion Lens 2.0."""
from __future__ import annotations

import math
from typing import Any, Iterable

import numpy as np

from ..models import Issue, RigMap
from ..rhythm_math import compute_moving_hold_offsets
from ..sampler import action_span, iter_action_fcurves
from .action_utils import (
    get_bone_fcurves,
    quat_side,
    refresh_frame,
    resolve_issue_bone_names,
    rewrite_window,
    without_modifiers,
)

_FALLBACK_BODY_ROLES: tuple[str, ...] = (
    "Head",
    "Chest",
    "Spine",
    "Hips",
    "LeftArm",
    "RightArm",
    "LeftForeArm",
    "RightForeArm",
    "LeftHand",
    "RightHand",
    "LeftUpLeg",
    "RightUpLeg",
    "LeftLeg",
    "RightLeg",
    "LeftFoot",
    "RightFoot",
)

_LR_ROLE_PAIRS: tuple[tuple[str, str], ...] = (
    ("LeftArm", "RightArm"),
    ("LeftForeArm", "RightForeArm"),
    ("LeftHand", "RightHand"),
    ("LeftShoulder", "RightShoulder"),
    ("LeftUpLeg", "RightUpLeg"),
    ("LeftLeg", "RightLeg"),
    ("LeftFoot", "RightFoot"),
)

_STAGGER_GROUPS: tuple[tuple[int, tuple[str, ...]], ...] = (
    (0, ("LeftArm", "RightArm")),
    (1, ("LeftForeArm", "RightForeArm", "Head")),
    (2, ("LeftHand", "RightHand", "Crest", "Tail1")),
    (3, ("Tail2", "Tail3", "Tail4")),
)


def _slot_of(arm) -> Any:
    return getattr(arm.animation_data, "action_slot", None) if arm is not None and arm.animation_data else None


def _refresh_scene(context) -> None:
    if context is not None and getattr(context, "scene", None) is not None:
        refresh_frame(context.scene)


def _action_bounds(action, slot) -> tuple[int, int]:
    return tuple(int(round(x)) for x in action_span(action, slot))  # type: ignore[return-value]


def _non_scale_curves(action, bone_name: str, slot) -> list[Any]:
    return [fc for fc in get_bone_fcurves(action, bone_name, slot=slot) if not fc.data_path.endswith(".scale")]


def _hermite_interp(t: float, y0: float, y1: float, m0: float, m1: float) -> float:
    t2 = t * t
    t3 = t2 * t
    h00 = 2.0 * t3 - 3.0 * t2 + 1.0
    h10 = t3 - 2.0 * t2 + t
    h01 = -2.0 * t3 + 3.0 * t2
    h11 = t3 - t2
    return h00 * y0 + h10 * m0 + h01 * y1 + h11 * m1


def _resolve_target_bones(arm, action, rig_map: RigMap, issue: Issue, *, allow_body_fallback: bool = False) -> list[str]:
    if arm is None or action is None or not getattr(arm, "pose", None):
        return []
    slot = _slot_of(arm)
    bones = [b for b in resolve_issue_bone_names(arm, rig_map, issue) if b in arm.pose.bones]
    if bones:
        return bones

    raw_meta = issue.metadata.get("raw") if isinstance(issue.metadata, dict) else None
    if isinstance(raw_meta, dict):
        osso = str(raw_meta.get("osso") or "").strip()
        if osso:
            cand = rig_map.control_for(osso) or rig_map.bone_for(osso) or osso
            if cand in arm.pose.bones and _non_scale_curves(action, cand, slot):
                return [cand]

    if not allow_body_fallback or issue.bone not in ("Body", "corpo", ""):
        return []

    seen: set[str] = set()
    fallback: list[str] = []
    for role in _FALLBACK_BODY_ROLES:
        cand = rig_map.control_for(role) or rig_map.bone_for(role)
        if cand and cand in arm.pose.bones and cand not in seen and _non_scale_curves(action, cand, slot):
            seen.add(cand)
            fallback.append(cand)

    for fc in iter_action_fcurves(action, slot):
        dp = getattr(fc, "data_path", "")
        if not dp.startswith('pose.bones["') or dp.endswith(".scale"):
            continue
        end = dp.find('"]', 12)
        if end <= 12:
            continue
        bname = dp[12:end]
        if bname in arm.pose.bones and bname not in seen:
            seen.add(bname)
            fallback.append(bname)
    return fallback


def _eval_continuous(curves: list[Any], fc, frame: float, ref_frame: float) -> float:
    val = float(fc.evaluate(frame))
    if fc.data_path.endswith("rotation_quaternion"):
        val *= quat_side(curves, fc.data_path, ref_frame, frame)
    return val


def _renormalize_quaternions(curves: list[Any], planned: list[dict[int, float]], interior_frames: Iterable[int]) -> None:
    by_path: dict[str, list[dict[int, float]]] = {}
    for fc, vals in zip(curves, planned):
        if fc.data_path.endswith("rotation_quaternion"):
            by_path.setdefault(fc.data_path, []).append(vals)
    frames = list(interior_frames)
    for group in by_path.values():
        if len(group) != 4:
            continue
        for f in frames:
            if not all(f in vals for vals in group):
                continue
            size = math.sqrt(sum(vals[f] ** 2 for vals in group))
            if size > 1e-8:
                for vals in group:
                    vals[f] /= size


def _apply_planned_curves(curves: list[Any], planned: list[dict[int, float]]) -> int:
    return sum(rewrite_window(fc, vals) for fc, vals in zip(curves, planned) if len(vals) >= 2)


def _hermite_window_values(curves: list[Any], fc, anchor_left: int, anchor_right: int, a_start: int, a_end: int) -> dict[int, float]:
    span = float(anchor_right - anchor_left)
    left_probe = max(a_start, anchor_left - 1)
    right_probe = min(a_end, anchor_right + 1)

    read = lambda f: _eval_continuous(curves, fc, f, anchor_left)
    y0 = read(anchor_left)
    y1 = read(anchor_right)
    m0 = (y0 - read(left_probe)) * span if anchor_left > left_probe else (y1 - y0)
    m1 = (read(right_probe) - y1) * span if right_probe > anchor_right else (y1 - y0)

    values = {
        f: _hermite_interp((f - anchor_left) / span, y0, y1, m0, m1)
        for f in range(anchor_left, anchor_right)
    }
    values[anchor_left] = y0
    values[anchor_right] = y1
    return values


def _shift_window_forward(
    curves: list[Any],
    w_start: int,
    w_end: int,
    offset_frames: int,
) -> list[dict[int, float]]:
    """Desloca curvas para frente em `offset_frames` dentro de `[w_start, w_end]` mantendo extremos intactos."""
    eff_offset = min(int(offset_frames), max(0, w_end - w_start - 1))
    if eff_offset <= 0 or w_end <= w_start + 1:
        return []

    sample_times: dict[int, float] = {}
    for f in range(w_start + 1, w_end):
        # Na penúltima moldura suaviza a volta ao extremo final para evitar degrau brusco
        local_shift = 0.5 * eff_offset if f == w_end - 1 and (w_end - w_start) >= 4 else float(eff_offset)
        sample_times[f] = max(float(w_start), min(float(w_end), float(f) - local_shift))

    # Rastreia o sinal do quaternion ao longo dos instantes amostrados para evitar saltos por troca de sinal
    quat_groups: dict[str, list[Any]] = {}
    for fc in curves:
        if fc.data_path.endswith("rotation_quaternion"):
            quat_groups.setdefault(fc.data_path, []).append(fc)

    quat_signs: dict[tuple[str, int], float] = {}
    quat_end_signs: dict[str, float] = {}
    for path, qcurves in quat_groups.items():
        if len(qcurves) != 4:
            continue
        prev_q = [float(c.evaluate(w_start)) for c in qcurves]
        for f in range(w_start + 1, w_end):
            src_f = sample_times[f]
            cur_q = [float(c.evaluate(src_f)) for c in qcurves]
            dot = sum(a * b for a, b in zip(prev_q, cur_q))
            sign = -1.0 if dot < 0.0 else 1.0
            quat_signs[(path, f)] = sign
            prev_q = [v * sign for v in cur_q]
        end_q = [float(c.evaluate(w_end)) for c in qcurves]
        dot_end = sum(a * b for a, b in zip(prev_q, end_q))
        quat_end_signs[path] = -1.0 if dot_end < 0.0 else 1.0

    planned: list[dict[int, float]] = []
    for fc in curves:
        is_quat = fc.data_path.endswith("rotation_quaternion")
        vals: dict[int, float] = {
            w_start: float(fc.evaluate(w_start)),
            w_end: float(fc.evaluate(w_end)),
        }
        for f in range(w_start + 1, w_end):
            src_f = sample_times[f]
            sign = quat_signs.get((fc.data_path, f), 1.0) if is_quat else 1.0
            vals[f] = float(fc.evaluate(src_f)) * sign
        if is_quat:
            vals[w_end] = float(fc.evaluate(w_end)) * quat_end_signs.get(fc.data_path, 1.0)
        planned.append(vals)

    _renormalize_quaternions(curves, planned, range(w_start + 1, w_end))
    return planned


def apply_add_anticipation(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    """Injeta recuo suave de antecipação antes de `issue.frame` oposto ao movimento principal (`sem_antecipacao`)."""
    slot = _slot_of(arm)
    bones = _resolve_target_bones(arm, action, rig_map, issue, allow_body_fallback=False)
    if not bones or action is None:
        return {"modified_curves": 0, "bones": []}

    a_start, a_end = _action_bounds(action, slot)
    if a_end - a_start < 2:
        return {"modified_curves": 0, "bones": bones}

    f0 = max(a_start, min(a_end, int(issue.frame)))
    w_start = max(a_start, f0 - 4)
    probe = min(a_end, f0 + 4)
    w_end = min(a_end, f0 + 1)
    if w_start >= f0 or probe <= f0 or w_end <= w_start + 1:
        return {"modified_curves": 0, "bones": bones}

    span = float(w_end - w_start)
    modified = 0
    for bname in bones:
        curves = _non_scale_curves(action, bname, slot)
        if not curves:
            continue
        planned: list[dict[int, float]] = []
        with without_modifiers(curves):
            for fc in curves:
                base = {f: _eval_continuous(curves, fc, f, w_start) for f in range(w_start, w_end + 1)}
                y_probe = _eval_continuous(curves, fc, probe, w_start)
                delta = y_probe - base[f0]
                v_pre = abs(base[f0] - base[w_start]) / max(1, f0 - w_start)
                v_post = abs(delta) / max(1, probe - f0)
                if abs(delta) < 1e-4 or (v_post <= v_pre and (base[f0] - base[w_start]) * delta > 0.0):
                    planned.append({f: float(fc.evaluate(f)) for f in range(w_start, w_end + 1)})
                    continue
                recoil = -0.18 * delta
                vals = {
                    f: base[f] + recoil * (math.sin(math.pi * ((f - w_start) / span)) ** 2)
                    for f in range(w_start + 1, w_end)
                }
                vals[w_start] = base[w_start]
                vals[w_end] = base[w_end]
                planned.append(vals)
            _renormalize_quaternions(curves, planned, range(w_start + 1, w_end))
        modified += _apply_planned_curves(curves, planned)

    _refresh_scene(context)
    return {"modified_curves": modified, "bones": bones, "window": [w_start, w_end]}


def apply_break_dead_stop(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    """Adiciona overshoot amortecido + acomodação após parada seca (`parada_morta`)."""
    slot = _slot_of(arm)
    bones = _resolve_target_bones(arm, action, rig_map, issue, allow_body_fallback=True)
    if not bones or action is None:
        return {"modified_curves": 0, "bones": []}

    a_start, a_end = _action_bounds(action, slot)
    if a_end - a_start < 2:
        return {"modified_curves": 0, "bones": bones}

    f0 = max(a_start, min(a_end, int(issue.frame)))
    in_start = max(a_start, f0 - 3)
    w_end = min(a_end, f0 + 6)
    if f0 <= in_start or w_end <= f0 + 1:
        return {"modified_curves": 0, "bones": bones}

    damping = 2.0
    # Pico analítico de exp(-d * t) * sin(pi * t) em [0, 1] para normalizar o overshoot em ~14%
    t_peak = math.atan(math.pi / damping) / math.pi
    wave_peak = math.exp(-damping * t_peak) * math.sin(math.pi * t_peak)
    span = float(w_end - f0)

    modified = 0
    for bname in bones:
        curves = _non_scale_curves(action, bname, slot)
        if not curves:
            continue
        planned: list[dict[int, float]] = []
        with without_modifiers(curves):
            for fc in curves:
                y_in = _eval_continuous(curves, fc, in_start, f0)
                y_0 = float(fc.evaluate(f0))
                incoming_delta = y_0 - y_in
                if abs(incoming_delta) < 1e-4:
                    planned.append({f: float(fc.evaluate(f)) for f in range(f0, w_end + 1)})
                    continue
                amp = 0.14 * incoming_delta / max(1e-6, wave_peak)
                vals: dict[int, float] = {
                    f0: y_0,
                    w_end: _eval_continuous(curves, fc, w_end, f0),
                }
                for f in range(f0 + 1, w_end):
                    t = (f - f0) / span
                    base_f = _eval_continuous(curves, fc, f, f0)
                    vals[f] = base_f + amp * math.exp(-damping * t) * math.sin(math.pi * t)
                planned.append(vals)
            _renormalize_quaternions(curves, planned, range(f0 + 1, w_end))
        modified += _apply_planned_curves(curves, planned)

    _refresh_scene(context)
    return {"modified_curves": modified, "bones": bones, "window": [f0, w_end]}


def _mirror_counterpart_bone(arm, action, rig_map: RigMap, slot, label: str) -> str | None:
    """Resolve o osso do lado oposto (preferencialmente Direito/segundo) para `membros_espelhados`."""
    candidates: list[str] = []
    if label.startswith("Left"):
        right_role = "Right" + label[4:]
        candidates.extend(b for b in (rig_map.control_for(right_role), rig_map.bone_for(right_role), right_role) if b)
        candidates.append("Right" + label[4:])
    elif label.startswith("Right"):
        candidates.extend(b for b in (rig_map.control_for(label), rig_map.bone_for(label), label) if b)
    elif ".L" in label or "_L" in label:
        candidates.append(label.replace(".L", ".R").replace("_L", "_R"))
    elif ".R" in label or "_R" in label:
        candidates.append(label)

    for b in candidates:
        if b in arm.pose.bones and _non_scale_curves(action, b, slot):
            return b
    return None


def _resolve_mirrored_bones(arm, action, rig_map: RigMap, issue: Issue, slot) -> list[str]:
    targets: list[str] = []
    seen: set[str] = set()

    def _add(bname: str | None) -> None:
        if bname and bname in arm.pose.bones and bname not in seen and _non_scale_curves(action, bname, slot):
            seen.add(bname)
            targets.append(bname)

    raw_meta = issue.metadata.get("raw") if isinstance(issue.metadata, dict) else None
    parte = str(raw_meta.get("parte") or "") if isinstance(raw_meta, dict) else ""
    if " / " in parte:
        parts = [p.strip() for p in parte.split(" / ") if p.strip()]
        second = next((p for p in parts if p.startswith("Right")), parts[-1] if len(parts) >= 2 else "")
        if second:
            _add(rig_map.control_for(second) or rig_map.bone_for(second) or second)

    if not targets and issue.bone:
        _add(_mirror_counterpart_bone(arm, action, rig_map, slot, issue.bone))

    if not targets:
        for left_r, right_r in _LR_ROLE_PAIRS:
            lb = rig_map.control_for(left_r) or rig_map.bone_for(left_r)
            rb = rig_map.control_for(right_r) or rig_map.bone_for(right_r)
            if lb and rb and lb in arm.pose.bones and rb in arm.pose.bones:
                if _non_scale_curves(action, lb, slot) and _non_scale_curves(action, rb, slot):
                    _add(rb)

    # Caso o braço seja IK e o osso resolvido (ex.: RightArm) não tenha chaves, tenta o controle distal
    if not targets and issue.bone.startswith(("Left", "Right")):
        suffix = issue.bone[4:] if issue.bone.startswith("Left") else issue.bone[5:]
        if "Arm" in suffix or "Hand" in suffix:
            for fallback_r in ("RightHand", "RightForeArm", "RightArm"):
                _add(rig_map.control_for(fallback_r) or rig_map.bone_for(fallback_r))
                if targets:
                    break

    return targets


def _resolve_stagger_plan(arm, action, rig_map: RigMap, slot) -> list[tuple[str, int]]:
    plan: list[tuple[str, int]] = []
    seen: set[str] = set()
    for shift, roles in _STAGGER_GROUPS:
        for role in roles:
            bname = rig_map.control_for(role) or rig_map.bone_for(role)
            if bname and bname in arm.pose.bones and bname not in seen and _non_scale_curves(action, bname, slot):
                seen.add(bname)
                plan.append((bname, shift))

    # Inclui cadeias secundárias (ex.: Tail, Chain_*) com defasagem progressiva 1..3
    for chain_name, chain_bones in rig_map.chains.items():
        if any(tag in chain_name for tag in ("Arm", "Leg")):
            continue
        for idx, bname in enumerate(chain_bones, start=1):
            if bname in arm.pose.bones and bname not in seen and _non_scale_curves(action, bname, slot):
                seen.add(bname)
                plan.append((bname, min(3, idx)))
    return plan


def apply_stagger_timing(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    """Desfaz sincronia rígida (`tudo_junto`) ou espelhamento simultâneo (`membros_espelhados`)."""
    if arm is None or action is None or not getattr(arm, "pose", None):
        return {"modified_curves": 0, "bones": []}

    slot = _slot_of(arm)
    a_start, a_end = _action_bounds(action, slot)
    if a_end - a_start < 3:
        return {"modified_curves": 0, "bones": []}

    f0 = max(a_start, min(a_end, int(issue.frame)))
    f1 = max(f0, min(a_end, int(issue.frame_end or issue.frame)))
    modified = 0
    touched_bones: list[str] = []

    if issue.kind == "membros_espelhados":
        targets = _resolve_mirrored_bones(arm, action, rig_map, issue, slot)
        if not targets:
            return {"modified_curves": 0, "bones": []}
        w_start = a_start
        w_end = a_end
        for bname in targets:
            curves = _non_scale_curves(action, bname, slot)
            if not curves:
                continue
            with without_modifiers(curves):
                planned = _shift_window_forward(curves, w_start, w_end, offset_frames=2)
            if planned:
                changed = _apply_planned_curves(curves, planned)
                if changed:
                    modified += changed
                    touched_bones.append(bname)
        _refresh_scene(context)
        return {"modified_curves": modified, "bones": touched_bones, "window": [w_start, w_end], "mode": "mirror_stagger"}

    # tudo_junto
    stagger_plan = _resolve_stagger_plan(arm, action, rig_map, slot)
    if not stagger_plan:
        return {"modified_curves": 0, "bones": []}

    w_start = max(a_start, f0 - 1)
    w_end = min(a_end, f1 + 4)
    if w_end <= w_start + 1:
        w_start, w_end = a_start, a_end

    shifts_applied: dict[str, int] = {}
    for bname, shift in stagger_plan:
        if shift <= 0:
            continue
        curves = _non_scale_curves(action, bname, slot)
        if not curves:
            continue
        with without_modifiers(curves):
            planned = _shift_window_forward(curves, w_start, w_end, offset_frames=shift)
        if planned:
            changed = _apply_planned_curves(curves, planned)
            if changed:
                modified += changed
                touched_bones.append(bname)
                shifts_applied[bname] = shift

    _refresh_scene(context)
    return {
        "modified_curves": modified,
        "bones": touched_bones,
        "window": [w_start, w_end],
        "shifts": shifts_applied,
        "mode": "group_stagger",
    }


def _duplicate_windows(issue: Issue, a_start: int, a_end: int) -> list[tuple[int, int]]:
    f0 = max(a_start, min(a_end, int(issue.frame)))
    f1 = max(f0, min(a_end, int(issue.frame_end or issue.frame)))
    raw_meta = issue.metadata.get("raw") if isinstance(issue.metadata, dict) else None
    quadros = raw_meta.get("quadros") if isinstance(raw_meta, dict) else None

    if isinstance(quadros, (list, tuple)) and quadros:
        sorted_q = sorted({max(a_start, min(a_end, int(q))) for q in quadros})
        runs: list[tuple[int, int]] = []
        run_s = run_e = sorted_q[0]
        for q in sorted_q[1:]:
            if q <= run_e + 1:
                run_e = q
            else:
                runs.append((max(a_start, run_s - 1), min(a_end, run_e + 1)))
                run_s = run_e = q
        runs.append((max(a_start, run_s - 1), min(a_end, run_e + 1)))
        return [(s, e) for s, e in runs if e > s + 1]

    anchor_left = max(a_start, f0 - 1)
    anchor_right = min(a_end, (f1 + 1) if f1 > f0 else (f0 + 1))
    return [(anchor_left, anchor_right)] if anchor_right > anchor_left + 1 else []


def apply_remove_duplicate_hold(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    """Substitui quadro(s) repetido(s) (`quadro_repetido`) pela interpolação Hermite dos vizinhos."""
    slot = _slot_of(arm)
    bones = _resolve_target_bones(arm, action, rig_map, issue, allow_body_fallback=True)
    if not bones or action is None:
        return {"modified_curves": 0, "bones": []}

    a_start, a_end = _action_bounds(action, slot)
    if a_end - a_start < 2:
        return {"modified_curves": 0, "bones": bones}

    windows = _duplicate_windows(issue, a_start, a_end)
    if not windows:
        return {"modified_curves": 0, "bones": bones}

    modified = 0
    for bname in bones:
        curves = _non_scale_curves(action, bname, slot)
        if not curves:
            continue
        for anchor_left, anchor_right in windows:
            with without_modifiers(curves):
                planned = [
                    _hermite_window_values(curves, fc, anchor_left, anchor_right, a_start, a_end)
                    for fc in curves
                ]
                _renormalize_quaternions(curves, planned, range(anchor_left + 1, anchor_right))
            modified += _apply_planned_curves(curves, planned)

    _refresh_scene(context)
    return {"modified_curves": modified, "bones": bones, "windows": [list(w) for w in windows]}


def apply_arc_kink(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    """Suaviza quinas bruscas (`quina_no_arco`) ou quadros fora do arco (`quadro_fora_do_arco`)."""
    slot = _slot_of(arm)
    bones = _resolve_target_bones(arm, action, rig_map, issue, allow_body_fallback=True)
    if not bones or action is None:
        return {"modified_curves": 0, "bones": []}

    a_start, a_end = _action_bounds(action, slot)
    if a_end - a_start < 2:
        return {"modified_curves": 0, "bones": bones}

    f0 = max(a_start, min(a_end, int(issue.frame)))
    f1 = max(f0, min(a_end, int(issue.frame_end or issue.frame)))
    anchor_left = max(a_start, f0 - 2)
    anchor_right = min(a_end, f1 + 2)
    if anchor_right <= anchor_left + 1:
        return {"modified_curves": 0, "bones": bones}

    is_outlier = issue.kind == "quadro_fora_do_arco"
    modified = 0

    for bname in bones:
        curves = _non_scale_curves(action, bname, slot)
        if not curves:
            continue
        planned: list[dict[int, float]] = []
        with without_modifiers(curves):
            for fc in curves:
                hermite = _hermite_window_values(curves, fc, anchor_left, anchor_right, a_start, a_end)
                if is_outlier:
                    planned.append(hermite)
                    continue
                # Quina no arco: 65% do arco suave dos vizinhos + 35% do valor atual no miolo
                cur_vals = {f: _eval_continuous(curves, fc, f, anchor_left) for f in range(anchor_left, anchor_right + 1)}
                blended = {
                    anchor_left: cur_vals[anchor_left],
                    anchor_right: cur_vals[anchor_right],
                }
                for f in range(anchor_left + 1, anchor_right):
                    neighbor_smooth = 0.5 * hermite[f] + 0.25 * cur_vals[f - 1] + 0.25 * cur_vals[f + 1]
                    blended[f] = 0.65 * neighbor_smooth + 0.35 * cur_vals[f]
                planned.append(blended)
            _renormalize_quaternions(curves, planned, range(anchor_left + 1, anchor_right))
        modified += _apply_planned_curves(curves, planned)

    _refresh_scene(context)
    return {"modified_curves": modified, "bones": bones, "window": [anchor_left, anchor_right]}


def apply_moving_hold(context, arm, action, rig_map: RigMap, issue: Issue) -> dict[str, Any]:
    """Adiciona deriva orgânica suave em pausas congeladas (`pausa_morta`) usando `compute_moving_hold_offsets`."""
    slot = _slot_of(arm)
    bones = _resolve_target_bones(arm, action, rig_map, issue, allow_body_fallback=True)
    if not bones or action is None:
        return {"modified_curves": 0, "bones": []}

    a_start, a_end = _action_bounds(action, slot)
    if a_end - a_start < 2:
        return {"modified_curves": 0, "bones": bones}

    f0 = max(a_start, min(a_end, int(issue.frame)))
    f1 = max(f0, min(a_end, int(issue.frame_end or issue.frame)))
    if f1 <= f0:
        f1 = min(a_end, f0 + 6)
    elif f1 - f0 < 6:
        f1 = min(a_end, f0 + 6)

    length = f1 - f0 + 1
    if length < 3:
        return {"modified_curves": 0, "bones": bones}

    in_probe = max(a_start, f0 - 3)
    modified = 0

    for bone_idx, bname in enumerate(bones):
        curves = _non_scale_curves(action, bname, slot)
        if not curves:
            continue
        planned: list[dict[int, float]] = []
        with without_modifiers(curves):
            for fc in curves:
                base = {f: _eval_continuous(curves, fc, f, f0) for f in range(f0, f1 + 1)}
                y_in = _eval_continuous(curves, fc, in_probe, f0)
                incoming = base[f0] - y_in

                # Mede viagem total da curva para calibrar ~3% de deriva
                sample_step = max(1, (a_end - a_start) // 32)
                samples = [
                    _eval_continuous(curves, fc, f, a_start)
                    for f in range(a_start, a_end + 1, sample_step)
                ]
                travel = (max(samples) - min(samples)) if samples else 0.0

                is_loc = fc.data_path.endswith(".location")
                is_quat = fc.data_path.endswith("rotation_quaternion")
                default_amp = 0.015 if is_loc else 0.02
                amp = min(0.15, max(default_amp, 0.03 * travel)) if travel > 1e-3 else default_amp

                # Para quaternion sem movimento de entrada, evita derivar só em `w` (seria anulado na normalização)
                if abs(incoming) <= 1e-5:
                    if is_quat and fc.array_index == 0:
                        planned.append({f: float(fc.evaluate(f)) for f in range(f0, f1 + 1)})
                        continue
                    direction = 1.0 if (bone_idx + fc.array_index) % 2 == 0 else -1.0
                else:
                    direction = incoming

                offsets = compute_moving_hold_offsets(
                    length=length,
                    direction=np.array([direction], dtype=np.float64),
                    amplitude=amp,
                    breath_cycles=1.0,
                )[:, 0]

                vals = {
                    f: base[f] + float(offsets[idx])
                    for idx, f in enumerate(range(f0, f1 + 1))
                }
                vals[f0] = base[f0]
                vals[f1] = base[f1]
                planned.append(vals)
            _renormalize_quaternions(curves, planned, range(f0 + 1, f1))
        modified += _apply_planned_curves(curves, planned)

    _refresh_scene(context)
    return {"modified_curves": modified, "bones": bones, "window": [f0, f1]}
