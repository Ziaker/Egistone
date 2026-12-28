"""Comparação entre Actions (com suporte a alinhamento DTW e Linear), heatmaps NumPy e Gate de Baseline."""
from __future__ import annotations

import json
import math
import os
import statistics
from typing import Any

import bpy
import numpy as np

from .analysis import analyze_motion
from .common import (
    DEFAULT_ROLES,
    EXTRA_ROLES,
    _armature,
    _context,
    _ensure_output_dir,
    _parse_mapping,
    _resolve_bone,
    _restore_frame,
    _target_text,
    _world_point,
)
from .dtw import compute_dtw_alignment, play_action
from .fixes.action_utils import assign_action_with_slot
from .graphs import _draw_line, _draw_text, _set_pixel, tick_text
from .models import CATEGORY_COLOR, CATEGORY_CONTRACT, CATEGORY_LABELS, STATUS_NOT_EVALUATED
from .rig_resolver import resolve_rig
from .sampler import action_span
from .scoring import compute_scores
from .sheets import sheet_frames


def compare_actions(
    context=None,
    action_a=None,
    action_b=None,
    sample_count: int = 41,
    armature_name=None,
    align_mode: str | None = None,
):
    """Compara duas actions (DTW ou tempo normalizado) e restaura a action original."""
    context = _context(context)
    data = compare_actions_data(
        context=context,
        action_a=action_a,
        action_b=action_b,
        sample_count=sample_count,
        armature_name=armature_name,
        align_mode=align_mode,
    )
    mode_lbl = data.get("align_mode", "LINEAR")
    lines = [f"COMPARACAO ({mode_lbl}): {data['action_a']} x {data['action_b']} ({sample_count} amostras)"]
    for role in ("Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"):
        if role not in data["bones"]:
            continue
        distances = data["bones"][role]["position"]
        peak = max(range(len(distances)), key=distances.__getitem__)
        pct = peak * 100.0 / max(1, len(distances) - 1)
        lines.append(
            f"  {role:<10} diff media {sum(distances) / len(distances):.3f} m | pico {distances[peak]:.3f} em {pct:.0f}%"
        )
    if "mean_timing_shift_pct" in data:
        lines.append(f"  Desvio medio de timing (DTW): {data['mean_timing_shift_pct']:.1f}%")
    lines.append("Isto mede diferenca espacial; nao determina qual action e artisticamente melhor.")
    return "\n".join(lines)


def _sample_action(context, arm, action, shares, roles=None, segments=False, preferred_slot=None, compared=(), home=None):
    """`shares`: os instantes a medir, de 0 (começo da Action) a 1 (fim)."""
    output = {role: {"positions": [], "rotations": []} for role in (roles or {})}
    segment_samples = []
    play_action(arm, action, preferred_slot, compared, home or arm.matrix_basis.copy())
    start, end = action_span(action, arm.animation_data.action_slot)
    for t in shares:
        value = start + (end - start) * float(t)
        whole = math.floor(value)
        context.scene.frame_set(whole, subframe=value - whole)
        context.view_layer.update()
        world_q = arm.matrix_world.to_quaternion()
        for role, bone_name in (roles or {}).items():
            pb = arm.pose.bones[bone_name]
            output[role]["positions"].append(_world_point(arm, pb).copy())
            output[role]["rotations"].append((world_q @ pb.matrix.to_quaternion()).normalized())
        if segments:
            segment_samples.append([
                (_world_point(arm, pb, False).copy(), _world_point(arm, pb, True).copy())
                for pb in arm.pose.bones
            ])
    return output, segment_samples


def compare_actions_data(
    context=None,
    action_a=None,
    action_b=None,
    sample_count: int = 41,
    armature_name=None,
    align_mode: str | None = None,
):
    """Retorna diferenças posicionais e angulares por osso com alinhamento LINEAR ou DTW."""
    context = _context(context)
    scene = context.scene
    arm = _armature(context, armature_name)
    if arm is None:
        raise RuntimeError("Selecione um armature")
    first = bpy.data.actions.get(action_a) if isinstance(action_a, str) else action_a
    second = bpy.data.actions.get(action_b) if isinstance(action_b, str) else action_b
    if not first or not second:
        raise RuntimeError("Informe duas actions existentes")
    if arm.animation_data is None:
        arm.animation_data_create()

    mode = (align_mode or getattr(scene, "motion_lens_compare_align_mode", "DTW") or "DTW").upper()

    original = arm.animation_data.action
    original_slot = arm.animation_data.action_slot
    mapping = _parse_mapping(scene.motion_lens_bone_map)
    rig_map = resolve_rig(arm, mapping)
    roles = {}
    for role in DEFAULT_ROLES + EXTRA_ROLES:
        pb = _resolve_bone(arm, role, mapping, rig_map=rig_map)
        if pb:
            roles[role] = pb.name

    same = {"preferred_slot": original_slot, "compared": (first, second), "home": arm.matrix_basis.copy()}
    shares = np.linspace(0.0, 1.0, sample_count)
    with _restore_frame(scene):
        try:
            a, _ = _sample_action(context, arm, first, shares, roles, **same)
            b, _ = _sample_action(context, arm, second, shares, roles, **same)
        finally:
            assign_action_with_slot(arm, original, original_slot)

    # Determina mapeamento de índices B para cada amostra de A
    if mode == "DTW" and len(roles) >= 2 and sample_count >= 4:
        role_keys = list(roles.keys())
        hips_a = np.array([(v.x, v.y, v.z) for v in a.get("Hips", a[role_keys[0]])["positions"]])
        hips_b = np.array([(v.x, v.y, v.z) for v in b.get("Hips", b[role_keys[0]])["positions"]])
        feat_a = np.hstack([
            np.array([(v.x, v.y, v.z) for v in a[r]["positions"]]) - hips_a
            for r in role_keys
        ])
        feat_b = np.hstack([
            np.array([(v.x, v.y, v.z) for v in b[r]["positions"]]) - hips_b
            for r in role_keys
        ])
        dtw_info = compute_dtw_alignment(feat_a, feat_b)
        b_indices = [max(0, min(sample_count - 1, int(round(float(j))))) for j in dtw_info["warped_ref_indices"]]
        timing_shift_pct = [
            round(float(s) * 100.0 / max(1, sample_count - 1), 2)
            for s in dtw_info["timing_shift_ref_frames"]
        ]
    else:
        mode = "LINEAR"
        b_indices = list(range(sample_count))
        timing_shift_pct = [0.0] * sample_count

    result: dict[str, Any] = {
        "action_a": first.name,
        "action_b": second.name,
        "samples": sample_count,
        "align_mode": mode,
        "matched_b_indices": b_indices,
        "timing_shift_pct": timing_shift_pct,
        "mean_timing_shift_pct": round(sum(abs(x) for x in timing_shift_pct) / max(1, len(timing_shift_pct)), 2),
        "bones": {},
    }
    for role in roles:
        positional, angular = [], []
        for idx_a, idx_b in enumerate(b_indices):
            pa = a[role]["positions"][idx_a]
            pb = b[role]["positions"][idx_b]
            qa = a[role]["rotations"][idx_a]
            qb = b[role]["rotations"][idx_b]
            positional.append((pa - pb).length)
            angular.append(math.degrees(2.0 * math.acos(min(1.0, abs(qa.dot(qb))))))
        result["bones"][role] = {"position": positional, "angle": angular}
    return result


def render_pose_diff_heatmap(
    context=None,
    action_a=None,
    action_b=None,
    output_path=None,
    sample_count: int = 41,
    align_mode: str | None = None,
):
    data = compare_actions_data(context, action_a, action_b, sample_count, align_mode=align_mode)
    scene = _context(context).scene
    roles = list(data["bones"])
    cell_w, cell_h, label_w = 18, 18, 80
    width = label_w + sample_count * cell_w
    height = (max(1, len(roles)) + 1) * cell_h       # a linha de baixo é a escala

    canvas = np.zeros((height, width, 4), dtype=np.float32)
    canvas[..., 0] = 0.04
    canvas[..., 1] = 0.04
    canvas[..., 2] = 0.05
    canvas[..., 3] = 1.0

    combined = []
    for role in roles:
        pos = data["bones"][role]["position"]
        ang = data["bones"][role]["angle"]
        values = [p + a / 180.0 for p, a in zip(pos, ang)]
        combined.extend(values)
        data["bones"][role]["combined"] = values

    cap = max(
        statistics.quantiles(combined, n=20)[-1] if len(combined) >= 20 else max(combined, default=1.0),
        0.01,       # 1 cm ou 1,8 grau: sem este piso, duas Actions iguais pintavam de vermelho o arredondamento
    )

    for row, role in enumerate(roles):
        y0 = height - (row + 1) * cell_h
        for col, value in enumerate(data["bones"][role]["combined"]):
            t = min(1.0, float(value) / cap)
            x0 = label_w + col * cell_w
            canvas[y0:y0 + cell_h - 1, x0:x0 + cell_w - 1, 0] = t
            canvas[y0:y0 + cell_h - 1, x0:x0 + cell_w - 1, 1] = 0.15 * (1.0 - t)
            canvas[y0:y0 + cell_h - 1, x0:x0 + cell_w - 1, 2] = 1.0 - t

    pixels = canvas.ravel().tolist()
    for row in range(len(roles)):
        y0 = height - (row + 1) * cell_h
        _draw_text(pixels, width, height, 4, y0 + 4, f"{row + 1} {roles[row]}", (1, 1, 1), 1)
    worst = max(combined, default=0.0)
    _draw_text(pixels, width, height, 4, 5, f"AZUL 0 - VERMELHO {tick_text(cap, cap)} OU MAIS: METROS + GRAUS/180 - MAIOR DIFERENCA {tick_text(worst, cap)}", (1, 1, 1), 1)

    image = bpy.data.images.get("ML_PoseDiff") or bpy.data.images.new("ML_PoseDiff", width, height)
    if image.size[0] != width or image.size[1] != height:
        bpy.data.images.remove(image)
        image = bpy.data.images.new("ML_PoseDiff", width, height)
    image.pixels.foreach_set(pixels)
    image.update()
    output_path = output_path or os.path.join(_ensure_output_dir(scene), "motion_lens_pose_diff.png")
    image.filepath_raw, image.file_format = output_path, 'PNG'
    image.save()

    legend_path = os.path.splitext(output_path)[0] + ".json"
    with open(legend_path, "w", encoding="utf-8") as handle:
        json.dump({
            "sampling": f"modo {data['align_mode']} ({sample_count} amostras)",
            "rows": {str(i + 1): role for i, role in enumerate(roles)},
            "color_scale": {"blue": 0.0, "red": cap, "unit": "metros + graus/180", "max": worst},
            "comparison": data,
        }, handle, ensure_ascii=False, indent=2)
    return output_path


def render_reference_overlay_sheet(
    context=None,
    reference_action=None,
    current_action=None,
    frames=None,
    output_path=None,
    cell_size: int = 256,
    align_mode: str | None = None,
):
    """Sobrepõe esqueletos nos quadros pedidos da action atual: ela em vermelho, e a referência no instante correspondente em ciano."""
    context = _context(context)
    scene = context.scene
    arm = _armature(context)
    if arm is None:
        raise RuntimeError("Selecione um armature")
    if arm.animation_data is None:
        arm.animation_data_create()
    current = bpy.data.actions.get(current_action) if isinstance(current_action, str) else current_action
    current = current or arm.animation_data.action
    reference = bpy.data.actions.get(reference_action) if isinstance(reference_action, str) else reference_action
    if current is None or reference is None:
        raise RuntimeError("Defina a action atual e a action de referencia")
    original = arm.animation_data.action
    original_slot = arm.animation_data.action_slot
    home = arm.matrix_basis.copy()
    with _restore_frame(scene):
        try:
            start, end = action_span(current, assign_action_with_slot(arm, current, original_slot))
        finally:
            assign_action_with_slot(arm, original, original_slot)
    frames = sheet_frames(scene, start, end) if frames is None else list(frames)
    sample_count = len(frames)
    if not 1 <= sample_count <= 16:
        raise RuntimeError("Use entre 1 e 16 amostras")

    # O alinhamento é medido na animação inteira: com só os quadros pedidos, ele não teria com o que casar
    dense = max(41, int(round(end - start)) + 1)
    shift = compare_actions_data(context, current, reference, sample_count=dense, align_mode=align_mode)["timing_shift_pct"]
    shares = np.clip((np.asarray(frames, dtype=np.float64) - start) / max(end - start, 1e-9), 0.0, 1.0)
    matched = np.clip(shares + np.interp(shares, np.linspace(0.0, 1.0, dense), shift) / 100.0, 0.0, 1.0)

    same = {"segments": True, "preferred_slot": original_slot, "compared": (current, reference), "home": home}
    with _restore_frame(scene):
        try:
            _, current_segments = _sample_action(context, arm, current, shares, **same)
            _, reference_segments = _sample_action(context, arm, reference, matched, **same)
        finally:
            assign_action_with_slot(arm, original, original_slot)

    views = ("FRONT", "SIDE", "TOP")
    width, height = cell_size * sample_count, cell_size * len(views)
    pixels = [0.035, 0.035, 0.045, 1.0] * (width * height)
    all_points = [
        p for group in (current_segments, reference_segments)
        for sample in group for seg in sample for p in seg
    ]

    def project(point, view):
        return (point.x, point.z) if view == "FRONT" else ((point.y, point.z) if view == "SIDE" else (point.x, point.y))

    for row, view in enumerate(views):
        projected = [project(p, view) for p in all_points]
        lo_x, hi_x = min(p[0] for p in projected), max(p[0] for p in projected)
        lo_y, hi_y = min(p[1] for p in projected), max(p[1] for p in projected)
        span = max(hi_x - lo_x, hi_y - lo_y, 1e-5) * 1.15
        cx, cy = (lo_x + hi_x) * 0.5, (lo_y + hi_y) * 0.5
        for col in range(sample_count):
            ox, oy = col * cell_size, (len(views) - 1 - row) * cell_size
            for segments, color in ((reference_segments[col], (0.0, 0.9, 1.0)), (current_segments[col], (1.0, 0.2, 0.15))):
                for a_pt, b_pt in segments:
                    ax, ay = project(a_pt, view)
                    bx, by = project(b_pt, view)
                    _draw_line(
                        pixels, width, height,
                        ox + cell_size * (0.5 + (ax - cx) / span), oy + cell_size * (0.5 + (ay - cy) / span),
                        ox + cell_size * (0.5 + (bx - cx) / span), oy + cell_size * (0.5 + (by - cy) / span),
                        color, 1,
                    )
            _draw_text(pixels, width, height, ox + 8, oy + 8, f"{view[0]} {frames[col]}", (1, 1, 1), 2)

    image = bpy.data.images.get("ML_ReferenceOverlay") or bpy.data.images.new("ML_ReferenceOverlay", width, height)
    if image.size[0] != width or image.size[1] != height:
        bpy.data.images.remove(image)
        image = bpy.data.images.new("ML_ReferenceOverlay", width, height)
    image.pixels.foreach_set(pixels)
    image.update()
    output_path = output_path or os.path.join(_ensure_output_dir(scene), "motion_lens_reference_overlay.png")
    image.filepath_raw, image.file_format = output_path, 'PNG'
    image.save()
    return output_path


def _target_key(target) -> str:
    """"Objeto" ou "Objeto:osso". Aceita o alvo da análise e o texto já gravado em um baseline."""
    if not isinstance(target, dict):
        return target or ""
    return f"{target.get('name') or ''}{':' + target['bone'] if target.get('bone') else ''}"


def _metrics_from_analysis(data):
    """Resumo gravado no baseline. Esquema 4: pilar sem dados entra como None, com o motivo; até o 3 ele valia 100."""
    kinds: dict[str, int] = {}
    full_issues = data.get("all_issues") or data["issues"]
    for issue in full_issues:
        kinds[issue["kind"]] = kinds.get(issue["kind"], 0) + 1
    peaks = {role: max(values, default=0.0) for role, values in data["speed"].items()}
    slides = {foot: info["max_step_slide"] for foot, info in data["contacts"].items()}
    valid_z = [z for z in data["mesh_min_z"] if z is not None]
    pillars = data.get("category_scores", {})
    overall = data.get("overall_score")
    target = data.get("target") or {}
    cdata = data.get("color_analysis", {})
    color_metrics = None
    if cdata and cdata.get("has_animated_color"):
        color_metrics = {
            "mean_delta_e": cdata.get("mean_delta_e", 0.0),
            "peak_delta_e": cdata.get("peak_delta_e", 0.0),
            "loop_delta_e": cdata.get("loop_delta_e", 0.0),
            "coverage_mean": cdata.get("coverage_mean", 0.0),
            "dominant_count": cdata.get("dominant_count", 0),
            "max_flashes_per_sec": cdata.get("max_flashes_per_sec", 0.0),
        }
    return {
        "schema": 4,
        "target": _target_key(target) or data.get("armature", ""),
        "target_info": {key: target.get(key) for key in ("name", "type", "bone")},
        "action": data.get("action", ""),
        "profile": data.get("profile", "CUSTOM"),
        "frames": [data["frames"][0], data["frames"][-1]],
        "overall_score": None if overall is None else round(float(overall), 2),
        "category_scores": {k: v["score"] for k, v in pillars.items()},
        "category_weights": {k: v["weight"] for k, v in pillars.items()},
        "not_evaluated": {k: v["reason"] for k, v in pillars.items() if v["score"] is None},
        "issue_counts": kinds,
        "peak_speed": peaks,
        "max_slide": slides,
        "min_mesh_z": min(valid_z) if valid_z else None,
        "color_metrics": color_metrics,
    }


def _score_like_1_0(result) -> float | None:
    """Nota com a conta da 1.0, em que pilar sem dados valia 100: só serve para baseline antiga que não traz os pilares."""
    return compute_scores(result.all_issues, len(result.frames), result.profile,
                          has_active_contract=result.category_scores[CATEGORY_CONTRACT].score is not None,
                          has_color_animation=CATEGORY_COLOR in result.category_scores)[0]


def save_baseline(context=None, path=None, armature_name=None, bone=None):
    context = _context(context)
    data = analyze_motion(context, armature_name, max_issues=100000, bone=bone)
    path = bpy.path.abspath(
        path
        or context.scene.motion_lens_baseline_path
        or os.path.join(_ensure_output_dir(context.scene), "motion_lens_baseline.json")
    )
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(_metrics_from_analysis(data), handle, ensure_ascii=False, indent=2)
    return path


def _comparable_scores(baseline, current):
    """Nota geral dos dois lados contando só os pilares que ambos avaliaram, com os pesos de hoje.

    Um baseline da 1.0 dava 100 a pilar sem dados: comparar as notas cheias acusaria uma queda que não existe.
    """
    old, new = baseline.get("category_scores"), current["category_scores"]
    if not old:
        return baseline.get("overall_score"), current["overall_score"]
    weights = {k: w for k, w in current["category_weights"].items() if w > 0.0 and old.get(k) is not None}
    total = sum(weights.values())
    if not total:
        return None, None
    return tuple(sum(float(side[k]) * w for k, w in weights.items()) / total for side in (old, new))


def compare_baseline(
    context=None, path=None, tolerance: float = 0.10, score_drop_tolerance: float = 3.0, armature_name=None, bone=None, analysis=None,
):
    """Compara com o baseline em disco. `analysis` reaproveita uma análise já feita do mesmo alvo."""
    context = _context(context)
    path = bpy.path.abspath(
        path
        or context.scene.motion_lens_baseline_path
        or os.path.join(_ensure_output_dir(context.scene), "motion_lens_baseline.json")
    )
    if not os.path.isfile(path):
        raise RuntimeError(f"Nao ha baseline em {path}: salve um antes de comparar")
    with open(path, "r", encoding="utf-8") as handle:
        baseline = json.load(handle)
    if not isinstance(baseline, dict):
        raise ValueError(f"{path} nao e um baseline do Motion Lens")
    result = analysis or analyze_motion(context, armature_name, max_issues=100000, bone=bone)
    current = _metrics_from_analysis(result)
    regressions = []

    schema = int(baseline.get("schema", 0))
    known = _target_key(baseline.get("target"))
    if known and known != current["target"]:
        saved = _target_text(baseline["target_info"]) if baseline.get("target_info") else known
        regressions.append(f"Alvo diferente: baseline de {saved}, analisado {_target_text(current['target_info'])}")
    for key, reason in current["not_evaluated"].items():
        # Até o esquema 3, um pilar sem dados valia 100, e parte dos de esquema 4 não diz quais ficaram sem: não dá para saber
        if schema >= 4 and "not_evaluated" in baseline and (baseline.get("category_scores") or {}).get(key) is not None:
            regressions.append(f"{CATEGORY_LABELS[key]}: avaliado no baseline, agora {STATUS_NOT_EVALUATED} ({reason})")

    if result.get("throw") and "category_weights" not in baseline:
        # Nem a 1.0 nem a primeira 1.1 mediam um objeto com a régua de hoje: as duas notas não se comparam
        regressions.append(f"A nota de '{current['target']}' neste baseline veio de outra regua, e nao foi comparada: salve o baseline de novo")
        old_score = new_score = None
    else:
        old_score, new_score = _comparable_scores(baseline, current)
        if not baseline.get("category_scores") and schema < 4:
            new_score = _score_like_1_0(result)
    if schema >= 4 and baseline.get("overall_score") is not None and current["overall_score"] is None:
        regressions.append(f"Score geral virou {STATUS_NOT_EVALUATED}: a animacao perdeu os dados que o baseline tinha")
    if old_score is not None and new_score is not None and new_score < (float(old_score) - score_drop_tolerance):
        profiles = (baseline.get("profile"), current["profile"])
        why = f"; perfis diferentes: baseline com {profiles[0]}, agora {profiles[1]}" if profiles[0] and profiles[0] != profiles[1] else ""
        regressions.append(f"Score geral caiu: {new_score:.1f} < baseline {float(old_score):.1f} (tol -{score_drop_tolerance:.1f}){why}")

    for role, value in current["peak_speed"].items():
        old = baseline.get("peak_speed", {}).get(role)
        if old is not None and value > old * (1.0 + tolerance) + 1e-6:
            regressions.append(f"{role}: pico {value:.3f} > baseline {old:.3f}")
    for foot, value in current["max_slide"].items():
        old = baseline.get("max_slide", {}).get(foot)
        if old is not None and value > old * (1.0 + tolerance) + 1e-6:
            regressions.append(f"{foot}: slide {value:.3f} > baseline {old:.3f}")
    old_z, new_z = baseline.get("min_mesh_z"), current.get("min_mesh_z")
    if old_z is not None and new_z is not None and new_z < old_z - max(0.005, abs(old_z) * tolerance):
        regressions.append(f"Malha desceu: z minimo {new_z:.4f} < baseline {old_z:.4f}")

    old_cm = baseline.get("color_metrics")
    new_cm = current.get("color_metrics")
    if old_cm and new_cm:
        if new_cm["peak_delta_e"] > old_cm["peak_delta_e"] * (1.0 + tolerance) + 0.01:
            regressions.append(f"Cor pico ΔE {new_cm['peak_delta_e']:.4f} > baseline {old_cm['peak_delta_e']:.4f}")
        if new_cm["max_flashes_per_sec"] > old_cm["max_flashes_per_sec"] + 0.5:
            regressions.append(f"Flashes/s {new_cm['max_flashes_per_sec']:.1f} > baseline {old_cm['max_flashes_per_sec']:.1f}")
        if old_cm["mean_delta_e"] > 0.005 and new_cm["mean_delta_e"] < old_cm["mean_delta_e"] * (1.0 - tolerance * 2.0):
            regressions.append(f"Energia media de cor caiu: {new_cm['mean_delta_e']:.4f} < baseline {old_cm['mean_delta_e']:.4f}")

    return {"passed": not regressions, "regressions": regressions, "baseline": baseline, "current": current}
