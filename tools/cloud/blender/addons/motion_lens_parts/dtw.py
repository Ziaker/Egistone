"""Dynamic Time Warping (DTW) vetorizado em NumPy, importador universal de poses de vídeo e retimer."""
from __future__ import annotations

import csv
import json
import math
import os
import re
from typing import Any

import bpy
import numpy as np

from .common import _armature, _context, _ensure_output_dir, _parse_mapping, _restore_frame, _world_point, rig_to_edit
from .fixes.action_utils import assign_action_with_slot, clone_active_action, refresh_frame
from .rig_resolver import CORE_ROLES, resolve_rig
from .sampler import action_span, iter_action_fcurves


DTW_TEXT = "ML_DTW_Report"

# Índices padrão MediaPipe Pose (33 landmarks) -> papéis Motion Lens
_MEDIAPIPE_ROLE_INDICES: dict[str, tuple[int, ...]] = {
    "Head": (0,),
    "LeftArm": (11,),
    "RightArm": (12,),
    "LeftForeArm": (13,),
    "RightForeArm": (14,),
    "LeftHand": (15,),
    "RightHand": (16,),
    "Hips": (23, 24),
    "LeftUpLeg": (23,),
    "RightUpLeg": (24,),
    "LeftLeg": (25,),
    "RightLeg": (26,),
    "LeftFoot": (27,),
    "RightFoot": (28,),
}


_HOLD = 0.01        # passo menor que 1% do maior passo da série é pose segurada
_KEY_GAP = 0.05     # quadros: duas chaves nunca caem no mesmo lugar


def _matched_indices(feat_a: np.ndarray, feat_b: np.ndarray, path: list[tuple[int, int]]) -> np.ndarray:
    """O ponto da série B, com fração, que corresponde a cada pose de A.

    Em movimento, é o ponto da vizinhança do caminho mais parecido com a pose. Em pose segurada qualquer ponto serve, e a média deles
    empurrava as chaves da ponta para o meio da espera: ali o tempo corre por igual de uma ponta à outra.
    """
    nb = len(feat_b)
    lo, hi = np.full(len(feat_a), nb), np.zeros(len(feat_a), dtype=int)
    for i, j in path:
        lo[i], hi[i] = min(lo[i], j), max(hi[i], j)
    move = np.diff(feat_b, axis=0)
    length2 = np.maximum(np.einsum("ij,ij->i", move, move), 1e-18)
    out = np.zeros(len(feat_a), dtype=np.float64)
    for i, pose in enumerate(feat_a):
        first, last = max(0, lo[i] - 1), min(nb - 1, hi[i] + 1)
        t = np.clip(np.einsum("ij,ij->i", pose - feat_b[first:last], move[first:last]) / length2[first:last], 0.0, 1.0)
        gap = np.linalg.norm(feat_b[first:last] + t[:, None] * move[first:last] - pose, axis=1)
        k = int(np.argmin(gap)) if len(gap) else 0
        out[i] = first + k + t[k] if len(gap) else 0.0

    steps = [np.linalg.norm(np.diff(feat, axis=0), axis=1) for feat in (feat_a, feat_b)]
    still = [step <= _HOLD * step.max(initial=0.0) for step in steps]
    held = [all(now == then or hold[then] for now, then, hold in zip(b, a, still)) for a, b in zip(path, path[1:])] + [False]
    start = None
    for n, hold in enumerate(held):
        if hold and start is None:
            start = n
        elif not hold and start is not None:
            (i0, j0), (i1, j1) = path[start], path[n]
            out[i0:i1 + 1] = np.linspace(j0, j1, i1 - i0 + 1) if i1 > i0 else (j0 + j1) * 0.5
            start = None
    out[0], out[-1] = 0.0, nb - 1.0
    return np.maximum.accumulate(out)


def compute_dtw_alignment(
    feat_a: np.ndarray,
    feat_b: np.ndarray,
    band_ratio: float = 1.0,
) -> dict[str, Any]:
    """Alinha duas séries de features (Na, D) e (Nb, D). `band_ratio` menor que 1 limita o desvio de tempo a essa parte da duração:
    uma espera longa de um lado só precisa dele inteiro."""
    na, nb = len(feat_a), len(feat_b)
    if na == 0 or nb == 0:
        raise ValueError("Series vazias para DTW")

    # Distância de cada pose de A a todas as de B: (Na, Nb), uma linha por vez para a memória não crescer com o número de ossos
    cost_matrix = np.stack([np.linalg.norm(feat_b - pose, axis=1) for pose in feat_a])

    band = max(4, abs(na - nb) + 2, int(math.ceil(max(na, nb) * band_ratio)))
    center = np.round(np.arange(na) * (nb - 1) / max(1, na - 1))
    allowed = np.where(np.abs(np.arange(nb) - center[:, None]) <= band, cost_matrix, np.inf)
    acc = np.full((na + 1, nb + 1), np.inf, dtype=np.float64)       # uma borda a mais, para a primeira célula não ser caso à parte
    acc[0, 0] = 0.0
    for d in range(na + nb - 1):            # uma diagonal por vez: as células dela não dependem umas das outras
        i = np.arange(max(0, d - nb + 1), min(na, d + 1))
        j = d - i
        acc[i + 1, j + 1] = allowed[i, j] + np.minimum(np.minimum(acc[i, j + 1], acc[i + 1, j]), acc[i, j])
    acc = acc[1:, 1:]

    # Backtrack do caminho ótimo
    path: list[tuple[int, int]] = []
    i, j = na - 1, nb - 1
    while True:
        path.append((i, j))
        if i == 0 and j == 0:
            break
        candidates = []
        if i > 0 and j > 0:
            candidates.append((acc[i - 1, j - 1], i - 1, j - 1))
        if i > 0:
            candidates.append((acc[i - 1, j], i - 1, j))
        if j > 0:
            candidates.append((acc[i, j - 1], i, j - 1))
        _, i, j = min(candidates, key=lambda item: item[0])
    path.reverse()

    warped_b_for_a = _matched_indices(feat_a, feat_b, path)
    linear_b_for_a = np.linspace(0.0, float(nb - 1), na, dtype=np.float64)
    timing_shift = warped_b_for_a - linear_b_for_a

    path_costs = [float(cost_matrix[pi, pj]) for pi, pj in path]
    linear_costs = [
        float(cost_matrix[idx, int(round(linear_b_for_a[idx]))])
        for idx in range(na)
    ]

    return {
        "path": path,
        "warped_ref_indices": warped_b_for_a,
        "linear_ref_indices": linear_b_for_a,
        "timing_shift_ref_frames": timing_shift,
        "dtw_mean_feature_error": float(np.mean(path_costs)),
        "linear_mean_feature_error": float(np.mean(linear_costs)),
    }


def _normalize_pose_track(
    positions: dict[str, np.ndarray],
    roles_order: list[str],
) -> tuple[np.ndarray, float]:
    """Constrói matriz (N, 3*R) invariante à posição global e escalada pela altura do tronco."""
    first_arr = next(iter(positions.values()))
    n = len(first_arr)
    hips = positions.get("Hips", np.zeros((n, 3), dtype=np.float64))

    if "Head" in positions and "Hips" in positions:
        torso_spans = np.linalg.norm(positions["Head"] - positions["Hips"], axis=1)
        scale = max(float(np.median(torso_spans)), 1e-3)
    else:
        all_pts = np.concatenate([positions[r] for r in roles_order if r in positions], axis=0)
        scale = max(float(np.max(all_pts[:, 2]) - np.min(all_pts[:, 2])), 1e-3)

    cols = []
    for r in roles_order:
        rel = (positions[r] - hips) / scale
        cols.append(rel)
    return np.hstack(cols), scale


_REST = {"location": (0.0, 0.0, 0.0), "rotation_quaternion": (1.0, 0.0, 0.0, 0.0), "rotation_euler": (0.0, 0.0, 0.0),
         "rotation_axis_angle": (0.0, 0.0, 1.0, 0.0), "scale": (1.0, 1.0, 1.0)}


def play_action(arm, action, preferred_slot, compared, home) -> None:
    """Liga a Action para medir o rig, ou o objeto. O que só outra das comparadas anima volta ao repouso: o Blender deixaria ali a pose dela."""
    assign_action_with_slot(arm, action, preferred_slot)
    arm.matrix_basis = home
    for other in compared:
        for fc in iter_action_fcurves(other):
            if not arm.pose:
                continue
            custom = re.fullmatch(r'pose\.bones\["(.+?)"\]\["(.+)"\]', fc.data_path)
            if custom and custom[2] in getattr(arm.pose.bones.get(custom[1]), "keys", tuple)():
                pb = arm.pose.bones[custom[1]]
                pb[custom[2]] = pb.id_properties_ui(custom[2]).as_dict().get("default", pb[custom[2]])
            bone, _, channel = fc.data_path.rpartition(".")
            name = bone.removeprefix('pose.bones["').removesuffix('"]')
            if channel in _REST and name in arm.pose.bones:
                setattr(arm.pose.bones[name], channel, _REST[channel])


def sample_action_numpy(context, arm, action, roles: dict[str, str], compared=()) -> tuple[list[int], dict[str, np.ndarray]]:
    scene = context.scene
    orig_act = arm.animation_data.action if arm.animation_data else None
    orig_slot = getattr(arm.animation_data, "action_slot", None) if arm.animation_data else None

    with _restore_frame(scene):
        try:
            play_action(arm, action, orig_slot, compared, arm.matrix_basis.copy())
            start, end = (int(round(x)) for x in action_span(action, arm.animation_data.action_slot))
            frames = list(range(start, end + 1))
            out = {r: np.zeros((len(frames), 3), dtype=np.float64) for r in roles}
            for idx, f in enumerate(frames):
                scene.frame_set(f)
                context.view_layer.update()
                for role, bname in roles.items():
                    pb = arm.pose.bones[bname]
                    pt = _world_point(arm, pb)
                    out[role][idx] = (pt.x, pt.y, pt.z)
        finally:
            assign_action_with_slot(arm, orig_act, orig_slot)
    return frames, out


def _whole_track(frames, poses: dict[str, Any]) -> tuple[list[int], dict[str, np.ndarray]]:
    """Um valor por quadro, sem buracos: quadro ou osso que o vídeo perdeu é ligado em linha reta entre os vizinhos achados."""
    frames = np.asarray(frames, dtype=np.float64)
    order = np.argsort(frames, kind="stable")
    frames = frames[order]
    whole = np.arange(int(frames[0]), int(frames[-1]) + 1)
    out = {}
    for role, values in poses.items():
        values = np.array([(np.nan,) * 3 if v is None else v for v in values], dtype=np.float64)[order]
        seen = np.isfinite(values).all(axis=1)
        if seen.any():
            out[role] = np.column_stack([np.interp(whole, frames[seen], values[seen, axis]) for axis in range(3)])
    if not out:
        raise ValueError("Pose externa sem nenhum osso localizado")
    return [int(f) for f in whole], out


def load_external_pose_track(path: str) -> tuple[list[int], dict[str, np.ndarray], float]:
    """Lê trilha externa de pose (JSON motion-lens.pose-track/1, MediaPipe 33 landmarks ou CSV)."""
    abspath = bpy.path.abspath(path)
    if not os.path.isfile(abspath):
        raise FileNotFoundError(f"Arquivo de pose externa nao encontrado: {abspath}")

    ext = os.path.splitext(abspath)[1].lower()
    if ext == ".csv":
        by_frame: dict[int, dict[str, tuple[float, float, float]]] = {}

        def point(row, keys):
            return tuple(float(row[key] or "nan") for key in keys)

        with open(abspath, "r", encoding="utf-8-sig") as handle:
            reader = csv.DictReader(handle)
            for row in reader:
                f = int(float(row["frame"]))
                if "bone" in row:
                    by_frame.setdefault(f, {})[row["bone"].strip()] = point(row, "xyz")
                else:
                    entry = by_frame.setdefault(f, {})
                    for key in row:
                        if key.endswith("_x"):
                            role = key[:-2]
                            entry[role] = point(row, (f"{role}_x", f"{role}_y", f"{role}_z"))
        frames = sorted(by_frame.keys())
        if not frames:
            raise ValueError("CSV de pose externa vazio")
        roles = sorted({r for d in by_frame.values() for r in d})
        return *_whole_track(frames, {r: [by_frame[f].get(r) for f in frames] for r in roles}), 30.0

    with open(abspath, "r", encoding="utf-8-sig") as handle:
        payload = json.load(handle)

    # Formato 1: Lista direta de frames MediaPipe [{"landmarks": [{"x":..,"y":..,"z":..}, ...]}]
    if isinstance(payload, list) or (isinstance(payload, dict) and "landmarks_per_frame" in payload):
        seq = payload if isinstance(payload, list) else payload["landmarks_per_frame"]
        fps = float(payload.get("fps", 30.0)) if isinstance(payload, dict) else 30.0
        if not seq:
            raise ValueError("Pose externa sem quadros")
        pos = {}
        for role, mp_idxs in _MEDIAPIPE_ROLE_INDICES.items():
            pos[role] = []
            for item in seq:
                lms = (item.get("landmarks") if isinstance(item, dict) else item) or ()        # vazio: o vídeo não mostrou ninguém
                # Converte MediaPipe (x direita, y baixo, z profundidade) -> Blender (x, z, -y)
                pts = [(float(lms[mi]["x"]), float(lms[mi].get("z", 0.0)), -float(lms[mi]["y"])) for mi in mp_idxs if mi < len(lms)]
                pos[role].append(tuple(np.mean(pts, axis=0)) if pts else None)
        return *_whole_track(range(1, len(seq) + 1), pos), fps

    # Formato 2: Schema nativo motion-lens.pose-track/1
    if not isinstance(payload, dict):
        raise ValueError("JSON de pose externa invalido")
    fps = float(payload.get("fps", 30.0))
    if "bones" in payload and isinstance(payload["bones"], dict):
        pos = {str(r): arr for r, arr in payload["bones"].items()}
        n = len(next(iter(pos.values()))) if pos else 0
        if not n:
            raise ValueError("Pose externa sem quadros")
        return *_whole_track(payload.get("frames", range(1, n + 1)), pos), fps
    if payload.get("frames") and isinstance(payload["frames"], list):
        seq = payload["frames"]
        frames = [int(item.get("frame", idx + 1)) for idx, item in enumerate(seq)]
        all_roles = sorted({k for item in seq for k in item.get("poses", item).keys() if k != "frame"})
        return *_whole_track(frames, {r: [item.get("poses", item).get(r) for item in seq] for r in all_roles}), fps

    raise ValueError("Estrutura JSON de pose externa nao reconhecida")


def _turn_to_match(ref: np.ndarray, cur: np.ndarray) -> np.ndarray:
    """O giro em Z que deixa a referência virada para onde o personagem está: a câmera do vídeo não sabe o lado do Blender.

    `ref` e `cur`: (quadros, papéis, 3), em relação ao quadril e com o mesmo número de quadros.
    """
    dot = float(np.sum(ref[..., :2] * cur[..., :2]))
    cross = float(np.sum(ref[..., 0] * cur[..., 1] - ref[..., 1] * cur[..., 0]))
    angle = math.atan2(cross, dot)
    c, s = math.cos(angle), math.sin(angle)
    return np.array(((c, s, 0.0), (-s, c, 0.0), (0.0, 0.0, 1.0)))


def _at(track: np.ndarray, index: np.ndarray) -> np.ndarray:
    """A trilha em índices com fração."""
    return np.column_stack([np.interp(index, np.arange(len(track)), track[:, axis]) for axis in range(3)])


def compare_with_dtw(
    context=None,
    reference_action: Any = None,
    pose_path: str | None = None,
    current_action: Any = None,
) -> dict[str, Any]:
    """Compara a Action ativa contra uma Action de referência ou trilha de pose de vídeo via DTW."""
    context = _context(context)
    scene = context.scene
    arm = _armature(context)
    if arm is None or arm.animation_data is None:
        raise RuntimeError("Selecione um armature animado")

    cur_act = (
        bpy.data.actions.get(current_action) if isinstance(current_action, str)
        else (current_action or arm.animation_data.action)
    )
    if cur_act is None:
        raise RuntimeError("Armature sem Action ativa")

    rig_map = resolve_rig(arm, _parse_mapping(scene.motion_lens_bone_map))
    rig_roles = rig_map.legacy_roles_dict()

    # Quem pede uma Action recebe essa Action; o campo da cena só vale quando nada foi pedido
    ext_path = pose_path if pose_path is not None else "" if reference_action is not None else scene.motion_lens_reference_pose_path.strip()
    if ext_path:
        ref_frames, ref_pos, _ = load_external_pose_track(ext_path)
        ref_label = os.path.basename(bpy.path.abspath(ext_path))
        shared_roles = [r for r in CORE_ROLES if r in rig_roles and r in ref_pos]
        cur_frames, cur_pos = sample_action_numpy(context, arm, cur_act, {r: rig_roles[r] for r in shared_roles})
        is_external = True
    else:
        ref_spec = reference_action if reference_action is not None else getattr(scene, "motion_lens_reference_action", "")
        ref_act = bpy.data.actions.get(ref_spec) if isinstance(ref_spec, str) else ref_spec
        if ref_act is None:
            raise RuntimeError("Informe uma Action de referencia ou arquivo de Pose Externa valido")
        ref_label = ref_act.name
        shared_roles = [r for r in CORE_ROLES if r in rig_roles]
        role_subset = {r: rig_roles[r] for r in shared_roles}
        pair = (cur_act, ref_act)
        cur_frames, cur_pos = sample_action_numpy(context, arm, cur_act, role_subset, pair)
        ref_frames, ref_pos = sample_action_numpy(context, arm, ref_act, role_subset, pair)
        is_external = False

    if len(shared_roles) < 2:
        raise RuntimeError("Menos de 2 papeis de ossos em comum com a referencia")

    feat_cur, scale_cur = _normalize_pose_track(cur_pos, shared_roles)
    feat_ref, scale_ref = _normalize_pose_track(ref_pos, shared_roles)
    if is_external:
        there = np.linspace(0, len(feat_ref) - 1, len(feat_cur)).round().astype(int)
        turn = _turn_to_match(feat_ref[there].reshape(len(there), -1, 3), feat_cur.reshape(len(feat_cur), -1, 3))
        ref_pos = {role: track @ turn for role, track in ref_pos.items()}
        feat_ref, scale_ref = _normalize_pose_track(ref_pos, shared_roles)
    dtw_res = compute_dtw_alignment(feat_cur, feat_ref)

    warped_idx = dtw_res["warped_ref_indices"]
    linear_idx = dtw_res["linear_ref_indices"]
    na, nb = len(cur_frames), len(ref_frames)

    # Calcula erro espacial por osso (em metros equivalentes do rig atual) no alinhamento DTW vs Linear
    hips_cur = cur_pos["Hips"] if "Hips" in cur_pos else np.zeros((na, 3))
    hips_ref = ref_pos["Hips"] if "Hips" in ref_pos else np.zeros((nb, 3))
    scale_ratio = scale_cur / max(scale_ref, 1e-6)

    per_bone: dict[str, dict[str, Any]] = {}
    all_dtw_errs = []
    all_lin_errs = []

    for r in shared_roles:
        cur, ref = cur_pos[r], ref_pos[r]
        if is_external:
            cur, ref = cur - hips_cur, (ref - hips_ref) * scale_ratio
        dtw_series, lin_series = (np.linalg.norm(cur - _at(ref, index), axis=1).tolist() for index in (warped_idx, linear_idx))
        all_dtw_errs.extend(dtw_series)
        all_lin_errs.extend(lin_series)
        per_bone[r] = {
            "dtw_error": dtw_series,
            "linear_error": lin_series,
            "dtw_mean": round(sum(dtw_series) / len(dtw_series), 4),
            "linear_mean": round(sum(lin_series) / len(lin_series), 4),
        }

    # Converte o desvio de timing em frames equivalentes da Action atual
    cur_scale_factor = max(1, na - 1) / float(max(1, nb - 1))
    timing_offset_cur_frames = [float(s * cur_scale_factor) for s in dtw_res["timing_shift_ref_frames"]]
    mean_abs_shift = sum(abs(x) for x in timing_offset_cur_frames) / max(1, len(timing_offset_cur_frames))

    mean_dtw = sum(all_dtw_errs) / max(1, len(all_dtw_errs))
    mean_lin = sum(all_lin_errs) / max(1, len(all_lin_errs))
    reduction_pct = ((mean_lin - mean_dtw) / max(mean_lin, 1e-6)) * 100.0 if mean_lin > 1e-6 else 0.0

    return {
        "schema": "arenamon.motion-lens-dtw/1.0",
        "current_action": cur_act.name,
        "reference": ref_label,
        "is_external_pose": is_external,
        "current_frames": cur_frames,
        "reference_frames": ref_frames,
        "warped_reference_frames": [ref_frames[max(0, min(nb - 1, int(round(float(j)))))] for j in warped_idx],
        "timing_offset_frames": [round(x, 3) for x in timing_offset_cur_frames],
        "mean_timing_shift_frames": round(mean_abs_shift, 3),
        "mean_spatial_error": round(mean_dtw, 4),
        "mean_linear_error": round(mean_lin, 4),
        "false_error_reduction_pct": round(reduction_pct, 2),
        "bones": per_bone,
    }


def run_dtw_report(context=None, reference_action: Any = None, pose_path: str | None = None) -> dict[str, Any]:
    context = _context(context)
    scene = context.scene
    summary = compare_with_dtw(context, reference_action=reference_action, pose_path=pose_path)
    out_path = os.path.join(_ensure_output_dir(scene), "motion_lens_dtw.json")
    with open(out_path, "w", encoding="utf-8") as handle:
        json.dump(summary, handle, ensure_ascii=False, indent=2)

    lines = [
        f"MOTION LENS DTW - {summary['current_action']} vs {summary['reference']}",
        f"Erro espacial medio (DTW alinhado): {summary['mean_spatial_error']:.4f} m",
        f"Erro espacial medio (Linear bruto): {summary['mean_linear_error']:.4f} m  (reducao de falso erro: {summary['false_error_reduction_pct']:.1f}%)",
        f"Desvio temporal medio: {summary['mean_timing_shift_frames']:.2f} frames",
        "",
        "POR OSSO (DTW vs Linear):",
    ]
    for role, binfo in summary["bones"].items():
        lines.append(f"  {role:<12} DTW {binfo['dtw_mean']:.4f} m | Linear {binfo['linear_mean']:.4f} m")

    text = "\n".join(lines)
    block = bpy.data.texts.get(DTW_TEXT) or bpy.data.texts.new(DTW_TEXT)
    block.clear()
    block.write(text)
    summary["report_path"] = out_path
    return summary


def retarget_timing_from_reference(
    context=None,
    reference_action: Any = None,
    pose_path: str | None = None,
) -> dict[str, Any]:
    """Cria uma Action derivada remapeando os keyframes de acordo com a curva DTW monotônica."""
    context = _context(context)
    arm = rig_to_edit(context)
    if arm is None or arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")

    dtw_info = compare_with_dtw(context, reference_action=reference_action, pose_path=pose_path)
    frames, offsets = dtw_info["current_frames"], dtw_info["timing_offset_frames"]

    def retimed(times: list[float]) -> dict[float, float]:
        """O tempo novo de cada chave, sem trocar a ordem. Fora do intervalo medido (o marcado à mão na Action) nada anda."""
        old = np.array(times)
        new = old + np.interp(old, frames, offsets, left=0.0, right=0.0)
        end, gap = new[-1], np.minimum(_KEY_GAP, np.diff(old))
        for i in range(1, len(new)):
            new[i] = max(new[i], new[i - 1] + gap[i - 1])
        new[-1] = end
        for i in reversed(range(len(new) - 1)):
            new[i] = min(new[i], new[i + 1] - gap[i])
        return dict(zip(times, new.tolist()))

    src_action, src_slot, dst_action = clone_active_action(arm, suffix="DTW_Timing")

    try:
        new_x = retimed(sorted({kp.co.x for fc in iter_action_fcurves(dst_action, src_slot) for kp in fc.keyframe_points}))
        for fc in iter_action_fcurves(dst_action, src_slot):
            keys = fc.keyframe_points
            old = [kp.co.x for kp in keys]
            new = [new_x[x] for x in old]
            for i, kp in enumerate(keys):
                # A alça estica ou encolhe com o trecho dela: só deslocada, deformaria o movimento de um trecho que mudou de tamanho
                for handle, a, b in ((kp.handle_left, i - 1, i), (kp.handle_right, i, i + 1)):
                    ratio = (new[b] - new[a]) / (old[b] - old[a]) if a >= 0 and b < len(old) and old[b] > old[a] else 1.0
                    handle.x = new[i] + (handle.x - old[i]) * ratio
                kp.co.x = new[i]
            fc.update()

        assign_action_with_slot(arm, dst_action, src_slot)
        refresh_frame(context.scene)
        return {
            "action": dst_action.name,
            "source_action": src_action.name,
            "reference": dtw_info["reference"],
            "mean_shift_frames": dtw_info["mean_timing_shift_frames"],
        }
    except Exception:
        assign_action_with_slot(arm, src_action, src_slot)
        if dst_action.name in bpy.data.actions:
            bpy.data.actions.remove(dst_action)
        raise
