"""Pipeline mestre AI-first (Wave 3) do Motion Lens 2.0: executa análise, melhorias não destrutivas e pacote HTML5."""
from __future__ import annotations

import inspect
import json
import os
from typing import Any

import bpy
import numpy as np

from . import (
    calibration,
    fixes,
    nla_layers,
    principles_bridge,
    principles_cli,
    review_page,
    rhythm_editor,
    squash_blender,
    v2_blender,
    visual_svg,
)
from .analysis import analyze_motion
from .common import _context, _ensure_output_dir, _meshes_of, _require_evaluated, resolve_target
from .fixes.action_utils import (
    assign_action_with_slot,
    clone_active_action,
    pose_values,
    refresh_frame,
    restore_pose,
    unique_action_name,
)
from .fixes.optimizer import run_closed_loop_optimizer
from .models import SEVERITY_HIGH, SEVERITY_INFO
from .sampler import _restore_frame, iter_action_fcurves

JULGAMENTO_TEXT = "a ferramenta mede e prepara a candidata; quem aprova ou reprova e o criador"


def _resolve_path(raw: str) -> str:
    if not raw:
        return ""
    if raw.startswith("//"):
        return os.path.abspath(bpy.path.abspath(raw))
    return os.path.abspath(raw)


def _blend_path(raw: str) -> str:
    resolved = _resolve_path(raw)
    return resolved if resolved.lower().endswith(".blend") else resolved + ".blend"


def _is_open_blend(path: str) -> bool:
    here = getattr(bpy.data, "filepath", "") or ""
    if not here or not path:
        return False
    if os.path.exists(path) and os.path.exists(here):
        return os.path.samefile(path, here)
    return os.path.normcase(os.path.realpath(path)) == os.path.normcase(os.path.realpath(here))


def _jsonable(value: Any) -> Any:
    if value is None or isinstance(value, (bool, int, float, str)):
        return value
    if isinstance(value, np.ndarray):
        return [_jsonable(v) for v in value.tolist()]
    if isinstance(value, np.generic):
        return _jsonable(value.item())
    if isinstance(value, dict):
        return {str(k): _jsonable(v) for k, v in value.items()}
    if isinstance(value, (list, tuple, set)):
        return [_jsonable(v) for v in value]
    if hasattr(value, "to_dict"):
        return _jsonable(value.to_dict())
    if hasattr(value, "__iter__"):
        return [_jsonable(v) for v in value]
    return str(value)


def _call_with_accepted_kwargs(fn, *pos_args, **kwargs) -> Any:
    """Invoca função passando apenas os kwargs suportados pela assinatura real."""
    try:
        sig = inspect.signature(fn)
    except (TypeError, ValueError):
        return fn(*pos_args, **kwargs)
    params = sig.parameters
    if any(p.kind == inspect.Parameter.VAR_KEYWORD for p in params.values()):
        return fn(*pos_args, **kwargs)
    filtered = {k: v for k, v in kwargs.items() if k in params}
    return fn(*pos_args, **filtered)


def _filter_issues_with_calibration(
    issues: list[dict[str, Any]],
    cal_data: dict[str, Any] | None,
    profile: str,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    if not cal_data:
        return list(issues), []
    return calibration.apply_calibration_to_issues(issues, cal_data, profile=profile)


def _fallback_silhouette_mask(context, obj, frame: int, size: int = 96) -> np.ndarray | None:
    """Projeta vértices de malha ou juntas do esqueleto em grade binária 96x96 (NumPy puro)."""
    scene = context.scene
    pts_list: list[np.ndarray] = []
    with _restore_frame(scene):
        scene.frame_set(int(frame))
        depsgraph = context.evaluated_depsgraph_get()
        if obj.type == "ARMATURE":
            for ob in _meshes_of(obj, context):
                ev = ob.evaluated_get(depsgraph)
                mesh = ev.to_mesh()
                if len(mesh.vertices):
                    co = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
                    mesh.vertices.foreach_get("co", co)
                    mw = np.asarray(ev.matrix_world, dtype=np.float64)
                    pts_list.append(co.reshape(-1, 3) @ mw[:3, :3].T + mw[:3, 3])
                ev.to_mesh_clear()
            if not pts_list and obj.pose is not None:
                ev_arm = obj.evaluated_get(depsgraph)
                mw = ev_arm.matrix_world
                pts_list.append(
                    np.array([tuple(mw @ p) for pb in ev_arm.pose.bones for p in (pb.head, pb.tail)], dtype=np.float64)
                )
        elif obj.type == "MESH":
            ev = obj.evaluated_get(depsgraph)
            mesh = ev.to_mesh()
            if len(mesh.vertices):
                co = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
                mesh.vertices.foreach_get("co", co)
                mw = np.asarray(ev.matrix_world, dtype=np.float64)
                pts_list.append(co.reshape(-1, 3) @ mw[:3, :3].T + mw[:3, 3])
            ev.to_mesh_clear()

    if not pts_list:
        return None
    pts = np.vstack(pts_list)
    if pts.size == 0:
        return None

    # Projeta no plano XZ (frente) ou no plano de maior variância
    var_x, var_y, var_z = float(np.var(pts[:, 0])), float(np.var(pts[:, 1])), float(np.var(pts[:, 2]))
    horiz = 0 if var_x >= var_y else 1
    xs = pts[:, horiz]
    zs = pts[:, 2]
    min_x, max_x = float(np.min(xs)), float(np.max(xs))
    min_z, max_z = float(np.min(zs)), float(np.max(zs))
    span = max(max_x - min_x, max_z - min_z, 1e-4)

    pad = 0.08 * float(size)
    usable = max(8.0, float(size) - 2.0 * pad)
    cx = (min_x + max_x) * 0.5
    cz = (min_z + max_z) * 0.5

    gx = np.clip(np.round(((xs - cx) / span + 0.5) * usable + pad).astype(int), 0, size - 1)
    gz = np.clip(np.round((0.5 - (zs - cz) / span) * usable + pad).astype(int), 0, size - 1)

    mask = np.zeros((size, size), dtype=bool)
    mask[gz, gx] = True
    # Pequena dilatação 3x3 para fechar furos entre vértices esparsos
    padded = np.pad(mask, 1, mode="constant", constant_values=False)
    dilated = (
        padded[1:-1, 1:-1]
        | padded[:-2, 1:-1]
        | padded[2:, 1:-1]
        | padded[1:-1, :-2]
        | padded[1:-1, 2:]
    )
    return dilated


def _capture_silhouette(context, obj, frame: int, size: int = 96) -> np.ndarray | None:
    try:
        from . import visual_guides  # type: ignore

        fn = getattr(visual_guides, "capture_silhouette_mask", None)
        if fn is not None:
            res = _call_with_accepted_kwargs(
                fn,
                context,
                obj,
                frame=frame,
                size=size,
            )
            if isinstance(res, dict):
                arr = res.get("mask")
                return None if arr is None else np.asarray(arr)
            if res is not None:
                return np.asarray(res)
    except ImportError:
        pass
    except Exception:
        pass
    return _fallback_silhouette_mask(context, obj, frame, size=size)


def _extract_trajectory_points(anal_res, obj_name: str) -> tuple[str, np.ndarray | None]:
    pos_dict = getattr(anal_res, "positions", {}) or {}
    preferred = ("RightHand", "LeftHand", "Head", "Hips", obj_name)
    chosen = next((k for k in preferred if k in pos_dict and pos_dict[k]), None)
    if chosen is None and pos_dict:
        chosen = next((k for k, v in pos_dict.items() if v), None)
    if chosen is None:
        return "", None
    pts = np.array([(float(p.x), float(p.y), float(p.z)) for p in pos_dict[chosen]], dtype=np.float64)
    return chosen, pts


def _measure_principles_safe(context, obj, fps: float, cal_data: dict[str, Any] | None, profile: str) -> dict[str, Any]:
    try:
        pr_list = principles_cli.measure(context, obj.name)
        pr_raw = pr_list[0] if pr_list else {}
        pr_score = principles_bridge.compute_principles_score(pr_raw, fps=fps)
        issue_objs = principles_bridge.principles_alerts_to_issues(pr_raw, include_notices=True)
        issue_dicts = [it.to_dict() for it in issue_objs]
        active, suppressed = _filter_issues_with_calibration(issue_dicts, cal_data, profile)
        return {
            "evaluated": True,
            "raw": pr_raw,
            "score": pr_score,
            "issue_objects": issue_objs,
            "active_issues": active,
            "suppressed_issues": suppressed,
            "alerta_count": sum(1 for it in active if it.get("severity") != SEVERITY_INFO),
            "high_count": sum(1 for it in active if it.get("severity") == SEVERITY_HIGH),
        }
    except Exception as exc:
        return {
            "evaluated": False,
            "error": str(exc),
            "raw": {},
            "score": {"score": None, "alerta_count": 0, "aviso_count": 0, "by_module": {}},
            "issue_objects": [],
            "active_issues": [],
            "suppressed_issues": [],
            "alerta_count": 0,
            "high_count": 0,
        }


def _audit_multi_target_safe(context, obj, defender_name: str) -> dict[str, Any]:
    if not defender_name:
        return {"status": "nao_solicitado"}
    try:
        from . import multi_target  # type: ignore

        fn = getattr(multi_target, "audit_multi_target", None)
        if fn is None:
            return {"status": "pulado", "reason": "funcao multi_target.audit_multi_target ausente"}
        defender_obj = context.scene.objects.get(defender_name)
        if defender_obj is None:
            return {"status": "pulado", "reason": f"defensor '{defender_name}' nao encontrado na cena"}
        sig = inspect.signature(fn)
        params = list(sig.parameters.keys())
        if len(params) >= 3 and params[1] in ("attacker", "attacker_obj", "obj_a", "source"):
            return _call_with_accepted_kwargs(fn, context, obj, defender_obj)
        return _call_with_accepted_kwargs(
            fn,
            context,
            actor_name=obj.name,
            target_name=defender_name,
        )
    except ImportError:
        return {"status": "pulado", "reason": "modulo multi_target indisponivel"}
    except Exception as exc:
        return {"status": "pulado", "reason": str(exc)}


def _capture_snapshot(
    context,
    target,
    obj,
    cal_data: dict[str, Any] | None = None,
    defender_name: str = "",
) -> dict[str, Any]:
    anal_res = analyze_motion(context, obj.name, use_cache=False, bone=target.bone)
    profile = str(anal_res.profile or "CUSTOM")
    fps = float(anal_res.fps or 24.0)

    motion_issue_dicts = [it.to_dict() for it in anal_res.all_issues]
    active_motion, suppressed_motion = _filter_issues_with_calibration(motion_issue_dicts, cal_data, profile)

    principles_snap = _measure_principles_safe(context, obj, fps, cal_data, profile)

    try:
        ballistics_res = v2_blender.audit_ballistics_blender(context, target_name=obj.name)
    except Exception as exc:
        ballistics_res = {"nao_avaliado": [str(exc)], "intervals": [], "alertas": [], "squash_beats": []}

    gaze_res: dict[str, Any] = {}
    if obj.type == "ARMATURE":
        try:
            gaze_res = v2_blender.audit_gaze_lead(context, obj)
        except Exception as exc:
            gaze_res = {"status": "NAO_AVALIADO", "nao_avaliado": [str(exc)], "alertas": []}

    multi_res = _audit_multi_target_safe(context, obj, defender_name)

    frames = list(anal_res.frames)
    mid_frame = int(frames[len(frames) // 2]) if frames else int(context.scene.frame_current)
    silhouette_mask = _capture_silhouette(context, obj, mid_frame, size=96)
    traj_bone, traj_points = _extract_trajectory_points(anal_res, obj.name)

    cat_scores = {k: v.to_dict() for k, v in anal_res.category_scores.items()}
    pr_score_val = principles_snap["score"].get("score")
    cat_scores["principles"] = {
        "category": "principles",
        "label": "Princípios",
        "status": "AVALIADO" if pr_score_val is not None else "NAO_AVALIADO",
        "score": pr_score_val,
        "weight": 1.0,
        "issue_count": principles_snap["alerta_count"],
    }

    review_summary = {
        "overall_score": anal_res.overall_score,
        "profile": profile,
        "action": anal_res.action,
        "armature": anal_res.armature,
        "category_scores": cat_scores,
    }

    all_active_issues = [*active_motion, *principles_snap["active_issues"]]
    all_suppressed = [*suppressed_motion, *principles_snap["suppressed_issues"]]

    return {
        "analysis": anal_res,
        "overall_score": anal_res.overall_score,
        "profile": profile,
        "action": anal_res.action,
        "fps": fps,
        "frames": frames,
        "category_scores": cat_scores,
        "motion_active_issues": active_motion,
        "motion_suppressed_issues": suppressed_motion,
        "principles": principles_snap,
        "ballistics": ballistics_res,
        "gaze": gaze_res,
        "multi_target": multi_res,
        "silhouette_frame": mid_frame,
        "silhouette_mask": silhouette_mask,
        "trajectory_bone": traj_bone,
        "trajectory_points": traj_points,
        "all_active_issues": all_active_issues,
        "all_suppressed_issues": all_suppressed,
        "review_summary": review_summary,
    }


def _snapshot_public(snap: dict[str, Any]) -> dict[str, Any]:
    anal_res = snap["analysis"]
    return {
        "armature": anal_res.armature,
        "action": snap["action"],
        "profile": snap["profile"],
        "fps": snap["fps"],
        "frames": snap["frames"],
        "overall_score": snap["overall_score"],
        "category_scores": snap["category_scores"],
        "principles_score": snap["principles"]["score"],
        "principles_evaluated": snap["principles"]["evaluated"],
        "active_issue_count": len(snap["all_active_issues"]),
        "suppressed_issue_count": len(snap["all_suppressed_issues"]),
        "active_issues": snap["all_active_issues"],
        "ballistics": snap["ballistics"],
        "gaze": snap["gaze"],
        "multi_target": snap["multi_target"],
        "silhouette_frame": snap["silhouette_frame"],
        "trajectory_bone": snap["trajectory_bone"],
    }


def _make_step_entry(
    step: str,
    status: str,
    detail: str,
    *,
    title: str = "",
    bone: str = "-",
    frame_range: tuple[int, int] | list[int] | None = None,
    score_before: float | None = None,
    score_after: float | None = None,
    accepted: bool | None = None,
) -> dict[str, Any]:
    is_accepted = (status == "aplicado") if accepted is None else bool(accepted)
    entry: dict[str, Any] = {
        "step": step,
        "status": status,
        "detail": detail,
        "fix_id": step,
        "title": title or step,
        "bone": bone or "-",
        "reason": detail,
        "accepted": is_accepted,
    }
    if frame_range is not None:
        entry["frame_range"] = [int(frame_range[0]), int(frame_range[1])]
    if score_before is not None:
        entry["score_before"] = round(float(score_before), 2)
    if score_after is not None:
        entry["score_after"] = round(float(score_after), 2)
    return entry


def _apply_principles_fixes(
    context,
    obj,
    target,
    cal_data: dict[str, Any] | None,
    max_fixes: int,
    applied_steps: list[dict[str, Any]],
) -> None:
    if obj.type != "ARMATURE":
        applied_steps.append(
            _make_step_entry(
                "principles_fixes",
                "pulado",
                f"alvo '{obj.name}' ({obj.type}) nao e Armature para correcoes de principios",
                title="Correções de Princípios",
            )
        )
        return

    anal_cur = analyze_motion(context, obj.name, use_cache=False, bone=target.bone)
    profile = str(anal_cur.profile or "CUSTOM")
    fps = float(anal_cur.fps or 24.0)
    pr_snap = _measure_principles_safe(context, obj, fps, cal_data, profile)
    if not pr_snap["evaluated"]:
        applied_steps.append(
            _make_step_entry(
                "principles_fixes",
                "pulado",
                pr_snap.get("error") or "medicao de principios indisponivel",
                title="Correções de Princípios",
            )
        )
        return

    cur_pr_score = pr_snap["score"].get("score")
    cur_pr_high = pr_snap["high_count"]
    cur_pr_alerts = pr_snap["alerta_count"]
    cur_motion_score = anal_cur.overall_score
    cur_motion_high = sum(1 for it in anal_cur.all_issues if it.severity == SEVERITY_HIGH)

    active_kinds = {it.get("kind") for it in pr_snap["active_issues"]}
    fixable = [
        it
        for it in pr_snap["issue_objects"]
        if it.kind in active_kinds and any(fid in fixes.FIX_HANDLERS for fid in it.fix_ids)
    ]

    if not fixable:
        applied_steps.append(
            _make_step_entry(
                "principles_fixes",
                "sem_alteracao",
                "nenhum alerta de principios com corretor automatico disponivel",
                title="Correções de Princípios",
                score_before=cur_pr_score,
                score_after=cur_pr_score,
                accepted=False,
            )
        )
        return

    ad = obj.animation_data
    working_action = ad.action
    working_slot = getattr(ad, "action_slot", None)
    attempted: set[tuple[str, str, int]] = set()
    budget = max(1, int(max_fixes))
    ran = 0

    for issue in fixable:
        if ran >= budget:
            break
        chosen_fix = next((fid for fid in issue.fix_ids if fid in fixes.FIX_HANDLERS), None)
        if not chosen_fix:
            continue
        sig = (chosen_fix, issue.bone, issue.frame)
        if sig in attempted:
            continue
        attempted.add(sig)
        ran += 1

        pose_snap = pose_values(obj)
        trial_action = working_action.copy()
        trial_action.name = unique_action_name("__ml_pr_trial")
        assign_action_with_slot(obj, trial_action, working_slot)

        try:
            try:
                fixes.apply_single_fix(
                    context,
                    issue_id=issue.id,
                    fix_id=chosen_fix,
                    create_derived=False,
                    issue=issue,
                )
            except RuntimeError:
                fixes.FIX_HANDLERS[chosen_fix]["fn"](
                    context,
                    obj,
                    trial_action,
                    anal_cur.rig_map,
                    issue,
                )

            new_pr = _measure_principles_safe(context, obj, fps, cal_data, profile)
            new_motion = analyze_motion(context, obj.name, use_cache=False, bone=target.bone)
        except Exception as exc:
            assign_action_with_slot(obj, working_action, working_slot)
            if trial_action.name in bpy.data.actions:
                bpy.data.actions.remove(trial_action)
            restore_pose(obj, pose_snap)
            refresh_frame(context.scene)
            applied_steps.append(
                _make_step_entry(
                    chosen_fix,
                    "pulado",
                    f"erro ao aplicar em {issue.bone} (f{issue.frame}): {exc}",
                    title=fixes.FIX_HANDLERS[chosen_fix]["title"],
                    bone=issue.bone,
                    frame_range=(issue.frame, issue.frame_end or issue.frame),
                    score_before=cur_pr_score,
                    score_after=cur_pr_score,
                    accepted=False,
                )
            )
            continue

        new_pr_score = new_pr["score"].get("score")
        new_pr_high = new_pr["high_count"]
        new_pr_alerts = new_pr["alerta_count"]
        new_motion_score = new_motion.overall_score
        new_motion_high = sum(1 for it in new_motion.all_issues if it.severity == SEVERITY_HIGH)

        pr_dropped = (
            cur_pr_score is not None
            and new_pr_score is not None
            and new_pr_score < cur_pr_score - 0.05
        )
        motion_dropped = (
            cur_motion_score is not None
            and new_motion_score is not None
            and new_motion_score < cur_motion_score - 0.05
        )
        high_increased = (new_pr_high > cur_pr_high) or (new_motion_high > cur_motion_high)
        improved = (
            (cur_pr_score is not None and new_pr_score is not None and new_pr_score > cur_pr_score + 0.05)
            or (new_pr_alerts < cur_pr_alerts)
        )

        if not pr_dropped and not motion_dropped and not high_increased and improved:
            kept_name = working_action.name
            old_working = working_action
            working_action = trial_action
            working_action.use_fake_user = True
            if old_working != trial_action and old_working.name in bpy.data.actions:
                bpy.data.actions.remove(old_working)
            working_action.name = kept_name
            assign_action_with_slot(obj, working_action, working_slot)

            applied_steps.append(
                _make_step_entry(
                    chosen_fix,
                    "aplicado",
                    f"{issue.kind} em {issue.bone} (f{issue.frame}): principios {cur_pr_score} -> {new_pr_score}",
                    title=fixes.FIX_HANDLERS[chosen_fix]["title"],
                    bone=issue.bone,
                    frame_range=(issue.frame, issue.frame_end or issue.frame),
                    score_before=cur_pr_score,
                    score_after=new_pr_score,
                    accepted=True,
                )
            )
            cur_pr_score = new_pr_score
            cur_pr_high = new_pr_high
            cur_pr_alerts = new_pr_alerts
            cur_motion_score = new_motion_score
            cur_motion_high = new_motion_high
            anal_cur = new_motion
        else:
            assign_action_with_slot(obj, working_action, working_slot)
            if trial_action.name in bpy.data.actions:
                bpy.data.actions.remove(trial_action)
            restore_pose(obj, pose_snap)
            refresh_frame(context.scene)
            applied_steps.append(
                _make_step_entry(
                    chosen_fix,
                    "revertido",
                    f"rollback em {issue.bone} (f{issue.frame}): sem ganho liquido ou houve regressao",
                    title=fixes.FIX_HANDLERS[chosen_fix]["title"],
                    bone=issue.bone,
                    frame_range=(issue.frame, issue.frame_end or issue.frame),
                    score_before=cur_pr_score,
                    score_after=new_pr_score,
                    accepted=False,
                )
            )


def _build_svg_guides(
    context,
    obj,
    before: dict[str, Any],
    after: dict[str, Any],
) -> list[tuple[str, str]]:
    svg_blocks: list[tuple[str, str]] = []
    try:
        from . import visual_guides  # type: ignore

        fn = getattr(visual_guides, "build_scene_svg_guides", None)
        if fn is not None:
            issue_frames = [
                int(it["frame"])
                for it in after.get("all_active_issues", [])
                if it.get("frame") is not None
            ]
            raw_svgs = _call_with_accepted_kwargs(
                fn,
                context,
                obj,
                bone_name=after.get("trajectory_bone") or "",
                before_masks=before.get("silhouette_mask"),
                before_points=before.get("trajectory_points"),
                issue_frames=issue_frames,
                sil_frame=after.get("silhouette_frame"),
            )
            if isinstance(raw_svgs, dict):
                for key, val in raw_svgs.items():
                    if isinstance(val, str) and "<svg" in val:
                        svg_blocks.append((str(key), val))
            elif isinstance(raw_svgs, list):
                for item in raw_svgs:
                    if isinstance(item, (list, tuple)) and len(item) >= 2 and "<svg" in str(item[1]):
                        svg_blocks.append((str(item[0]), str(item[1])))
    except ImportError:
        pass
    except Exception:
        pass

    has_sil = any("silhuet" in t.lower() for t, _ in svg_blocks)
    has_arc = any("arco" in t.lower() for t, _ in svg_blocks)

    if not has_sil:
        svg_blocks.append((
            f"Silhueta (f{after['silhouette_frame']})",
            visual_svg.render_silhouette_svg(
                before.get("silhouette_mask"),
                after.get("silhouette_mask"),
                title=f"Silhueta (Antes f{before['silhouette_frame']} × Depois f{after['silhouette_frame']})",
            ),
        ))

    if not has_arc and after.get("trajectory_points") is not None:
        issue_indices: list[int] = []
        frames = after.get("frames") or []
        frame_to_idx = {int(f): idx for idx, f in enumerate(frames)}
        for it in after.get("all_active_issues", []):
            fr = it.get("frame")
            if fr is not None and int(fr) in frame_to_idx:
                issue_indices.append(frame_to_idx[int(fr)])
        bone_lbl = after.get("trajectory_bone") or obj.name
        svg_blocks.append((
            f"Arco & Espaçamento ({bone_lbl})",
            visual_svg.render_arc_beads_svg(
                after["trajectory_points"],
                points_before=before.get("trajectory_points"),
                issue_indices=issue_indices,
                title=f"Arco & Espaçamento — {bone_lbl}",
            ),
        ))

    return svg_blocks


def run_ai_pipeline(
    context,
    target_name: str = "",
    out_dir: str = "",
    save_blend: str = "",
    ref_video_json: str = "",
    audio_wav: str = "",
    secondary_bones: list[str] | None = None,
    spring_preset: str = "cauda_elastica",
    defender_name: str = "",
    calibration_path: str = "",
    max_iterations: int = 6,
    apply_squash: bool = False,
    apply_moving_hold: bool = False,
    apply_gaze: bool = False,
    loop: bool = False,
) -> dict[str, Any]:
    """Executa o fluxo mestre AI-first headless e gera pacote HTML5 de revisão para o criador."""
    context = _context(context)
    scene = context.scene

    # 1. Resolve alvo e recusa estados inválidos (sem Action / Edit Mode / Rest Position / Tweak Mode)
    target = resolve_target(context, target_name or None)
    obj = target.obj
    _require_evaluated(context, obj)

    ad = getattr(obj, "animation_data", None)
    if ad is not None and getattr(ad, "use_tweak_mode", False):
        raise RuntimeError(f"'{obj.name}' esta em NLA Tweak Mode: saia da edicao da faixa antes de executar")
    if ad is None or ad.action is None:
        raise RuntimeError(f"'{obj.name}' nao possui Action ativa: crie ou atribua uma Action antes de executar")

    blend_out = ""
    if save_blend:
        blend_out = _blend_path(save_blend)
        if _is_open_blend(blend_out):
            raise RuntimeError("--save-blend aponta para o arquivo aberto: informe outro nome para preservar o original")
        if os.path.isdir(blend_out):
            raise RuntimeError(f"--save-blend '{blend_out}' e uma pasta, nao um arquivo .blend")
        parent = os.path.dirname(blend_out)
        if parent:
            os.makedirs(parent, exist_ok=True)

    resolved_out = _resolve_path(out_dir) if out_dir else os.path.join(_ensure_output_dir(scene), "ai_run")
    os.makedirs(resolved_out, exist_ok=True)

    # 2. Carrega calibração se informada
    cal_data: dict[str, Any] | None = None
    cal_abs = _resolve_path(calibration_path) if calibration_path else ""
    if cal_abs:
        cal_data = calibration.load_calibration(cal_abs)

    # 3. Captura snapshot ANTES
    before = _capture_snapshot(context, target, obj, cal_data=cal_data, defender_name=defender_name)

    # 4. Clona Action ativa de forma não destrutiva (preserva original com use_fake_user=True)
    orig_action = obj.animation_data.action
    orig_slot = getattr(obj.animation_data, "action_slot", None)
    orig_action.use_fake_user = True
    _, _, candidate_action = clone_active_action(obj, suffix="AI_Candidate")
    candidate_action.use_fake_user = True
    assign_action_with_slot(obj, candidate_action, orig_slot)
    candidate_action_name = candidate_action.name

    applied_steps: list[dict[str, Any]] = []

    # 4a. Closed-Loop Optimizer (quando Armature personagem)
    if obj.type == "ARMATURE" and target.character and int(max_iterations) > 0:
        try:
            opt_res = run_closed_loop_optimizer(
                context,
                max_iterations=int(max_iterations),
                activate_result=True,
                armature_name=obj.name,
            )
            if obj.animation_data and obj.animation_data.action is not None:
                candidate_action_name = obj.animation_data.action.name
            for s in opt_res.get("steps", []):
                applied_steps.append(
                    _make_step_entry(
                        str(s.get("fix_id", "optimizer")),
                        "aplicado" if s.get("accepted") else "revertido",
                        str(s.get("reason", "")),
                        title=fixes.FIX_HANDLERS.get(s.get("fix_id", ""), {}).get("title", str(s.get("fix_id", ""))),
                        bone=str(s.get("bone", "-")),
                        frame_range=s.get("frame_range"),
                        score_before=s.get("score_before"),
                        score_after=s.get("score_after"),
                        accepted=bool(s.get("accepted")),
                    )
                )
            if not opt_res.get("steps"):
                applied_steps.append(
                    _make_step_entry(
                        "closed_loop_optimizer",
                        "sem_alteracao",
                        "nenhum alerta corrigivel com ganho de nota no otimizador",
                        title="Otimizador em Loop Fechado",
                        score_before=opt_res.get("score_before"),
                        score_after=opt_res.get("score_after"),
                        accepted=False,
                    )
                )
        except Exception as exc:
            applied_steps.append(
                _make_step_entry(
                    "closed_loop_optimizer",
                    "pulado",
                    str(exc),
                    title="Otimizador em Loop Fechado",
                )
            )
    else:
        applied_steps.append(
            _make_step_entry(
                "closed_loop_optimizer",
                "pulado",
                f"otimizador requer Armature personagem (alvo '{obj.name}' tipo {obj.type})",
                title="Otimizador em Loop Fechado",
            )
        )

    # 4b. Correções de princípios com rollback transacional
    if int(max_iterations) > 0:
        _apply_principles_fixes(context, obj, target, cal_data, int(max_iterations), applied_steps)

    # 4c. Ritmo por vídeo de referência
    if ref_video_json:
        try:
            r_res = rhythm_editor.apply_ref_video_rhythm(context, obj, ref_video_json, create_derived=False)
            applied_steps.append(
                _make_step_entry(
                    "ref_video_rhythm",
                    "aplicado" if r_res.get("modified_curves", 0) > 0 else "sem_alteracao",
                    f"{r_res.get('modified_curves', 0)} curvas remapeadas de {os.path.basename(ref_video_json)}",
                    title="Remapeamento por Vídeo de Referência",
                )
            )
        except Exception as exc:
            applied_steps.append(
                _make_step_entry(
                    "ref_video_rhythm",
                    "pulado",
                    str(exc),
                    title="Remapeamento por Vídeo de Referência",
                )
            )

    # 4d. Moving hold em pausas mortas
    if apply_moving_hold:
        try:
            mh_res = rhythm_editor.convert_dead_holds(context, obj, create_derived=False)
            spans = mh_res.get("hold_spans", [])
            mod_c = int(mh_res.get("modified_curves", 0))
            applied_steps.append(
                _make_step_entry(
                    "moving_hold",
                    "aplicado" if mod_c > 0 else "sem_alteracao",
                    f"{len(spans)} pausas convertidas ({mod_c} curvas ajustadas)" if spans else "nenhuma pausa morta detectada",
                    title="Moving Hold em Pausas Mortas",
                )
            )
        except Exception as exc:
            applied_steps.append(
                _make_step_entry(
                    "moving_hold",
                    "pulado",
                    str(exc),
                    title="Moving Hold em Pausas Mortas",
                )
            )

    # 4e. Antecipação do olhar (antes de empurrar Action para NLA)
    if apply_gaze:
        try:
            gaze_res = v2_blender.apply_gaze_lead(context, obj, create_derived=False)
            g_bones = gaze_res.get("gaze_bones") or []
            mod_c = int(gaze_res.get("modified_curves", 0))
            if not g_bones:
                applied_steps.append(
                    _make_step_entry(
                        "gaze_lead",
                        "pulado",
                        "nenhum osso de cabeca ou olho encontrado para antecipacao do olhar",
                        title="Antecipação do Olhar",
                    )
                )
            else:
                applied_steps.append(
                    _make_step_entry(
                        "gaze_lead",
                        "aplicado" if mod_c > 0 else "sem_alteracao",
                        f"{mod_c} curvas adiantadas em {gaze_res.get('lead_frames')} quadros ({', '.join(g_bones)})",
                        title="Antecipação do Olhar",
                        bone=", ".join(g_bones),
                    )
                )
        except Exception as exc:
            applied_steps.append(
                _make_step_entry(
                    "gaze_lead",
                    "pulado",
                    str(exc),
                    title="Antecipação do Olhar",
                )
            )

    # 4f. Mola secundária em camada NLA não destrutiva
    if secondary_bones:
        try:
            sp_res = v2_blender.bake_secondary_spring(
                context,
                obj,
                bone_names=list(secondary_bones),
                preset=spring_preset,
                loop=bool(loop),
                use_layer=True,
                layer_name="spring",
                create_derived=False,
            )
            applied_steps.append(
                _make_step_entry(
                    "secondary_spring",
                    "aplicado",
                    f"camada NLA criada para {', '.join(secondary_bones)} (preset {spring_preset}, ang max {sp_res.get('max_angle_deg')} deg)",
                    title="Mola Secundária (Camada NLA)",
                    bone=", ".join(secondary_bones),
                )
            )
        except Exception as exc:
            applied_steps.append(
                _make_step_entry(
                    "secondary_spring",
                    "pulado",
                    str(exc),
                    title="Mola Secundária (Camada NLA)",
                    bone=", ".join(secondary_bones),
                )
            )

    # 4g. Marcação de batidas de áudio + relatório de sync
    audio_sync_report: dict[str, Any] | None = None
    if audio_wav:
        try:
            beats_res = v2_blender.mark_audio_beats(context, audio_wav)
            cur_act = obj.animation_data.action
            cur_slot = getattr(obj.animation_data, "action_slot", None)
            if cur_act is None and obj.animation_data.nla_tracks:
                base_tr = obj.animation_data.nla_tracks.get(nla_layers.BASE_TRACK_NAME) or obj.animation_data.nla_tracks[0]
                if base_tr.strips:
                    cur_act = base_tr.strips[0].action
                    cur_slot = getattr(base_tr.strips[0], "action_slot", None)
            keyed_frames = sorted({
                int(round(kp.co.x))
                for fc in iter_action_fcurves(cur_act, cur_slot)
                for kp in fc.keyframe_points
            }) if cur_act is not None else []
            if keyed_frames:
                audio_sync_report = v2_blender.sync_frames_to_audio(context, audio_wav, keyed_frames)
            applied_steps.append(
                _make_step_entry(
                    "audio_beats",
                    "aplicado",
                    f"{beats_res.get('added_markers', 0)} batidas marcadas (BPM ~{beats_res.get('estimated_bpm')})",
                    title="Marcação & Sync de Áudio",
                )
            )
        except Exception as exc:
            applied_steps.append(
                _make_step_entry(
                    "audio_beats",
                    "pulado",
                    str(exc),
                    title="Marcação & Sync de Áudio",
                )
            )

    # 4h. Squash & stretch guiado pelas batidas balísticas
    if apply_squash:
        try:
            beats = list((before.get("ballistics") or {}).get("squash_beats") or [])
            if not beats:
                applied_steps.append(
                    _make_step_entry(
                        "squash_stretch",
                        "pulado",
                        "nenhuma batida balistica (squash_beats) detectada para gerar squash & stretch",
                        title="Squash & Stretch Balístico",
                    )
                )
            else:
                plan = {"alvo": obj.name, "batidas": beats, "ciclo": bool(loop)}
                sq_res = squash_blender.create(
                    context,
                    name=obj.name,
                    bone=target.bone or "",
                    plan=plan,
                    loop=bool(loop),
                )
                applied_steps.append(
                    _make_step_entry(
                        "squash_stretch",
                        "aplicado",
                        f"deformacao aplicada em {len(sq_res.get('malhas', []))} malha(s) com {len(beats)} batida(s)",
                        title="Squash & Stretch Balístico",
                    )
                )
        except Exception as exc:
            applied_steps.append(
                _make_step_entry(
                    "squash_stretch",
                    "pulado",
                    str(exc),
                    title="Squash & Stretch Balístico",
                )
            )

    # 5. Captura snapshot DEPOIS
    after = _capture_snapshot(context, target, obj, cal_data=cal_data, defender_name=defender_name)

    # 6. Gera guias SVG (silhueta + arco + A/B)
    svg_blocks = _build_svg_guides(context, obj, before, after)

    # 7. Grava revisao_criador.html e ai_run_summary.json
    review_html_path = os.path.join(resolved_out, "revisao_criador.html")
    review_page.build_creator_review_html(
        title=f"Motion Lens 2.0 — {obj.name}",
        before_summary=before["review_summary"],
        after_summary=after["review_summary"],
        applied_steps=applied_steps,
        issues_after=after["all_active_issues"],
        svg_blocks=svg_blocks,
        calibration_info=cal_data,
        output_path=review_html_path,
    )

    # 8. Salva .blend candidato se solicitado
    saved_blend = ""
    if blend_out:
        bpy.ops.wm.save_as_mainfile(filepath=blend_out)
        saved_blend = blend_out

    result: dict[str, Any] = {
        "schema": "motion-lens.ai-pipeline/2.0",
        "target": target.to_dict(),
        "source_action": orig_action.name,
        "candidate_action": (
            obj.animation_data.action.name
            if obj.animation_data and obj.animation_data.action
            else candidate_action_name
        ),
        "before": _snapshot_public(before),
        "after": _snapshot_public(after),
        "applied_steps": applied_steps,
        "audio_sync": audio_sync_report,
        "calibration_path": cal_abs,
        "out_dir": resolved_out,
        "review_html": review_html_path,
        "blend": saved_blend,
        "julgamento": JULGAMENTO_TEXT,
    }

    summary_json_path = os.path.join(resolved_out, "ai_run_summary.json")
    result["summary_json"] = summary_json_path
    with open(summary_json_path, "w", encoding="utf-8") as handle:
        json.dump(_jsonable(result), handle, ensure_ascii=False, indent=2)

    return _jsonable(result)


__all__ = ["JULGAMENTO_TEXT", "run_ai_pipeline"]
