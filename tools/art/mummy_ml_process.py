"""Motion Lens pass over one mummy-block option (run inside the live Blender through MCP).

Does: build + save the base blend -> Motion Lens analyze (base score/issues/report) ->
optimize_closed_loop (polished Action *_ML_Polida) -> analyze again + evidence (report, graphs,
contact sheet, silhouette sheet, HTML dashboard) -> clear generated helpers -> save final blend
and ml_option<N>/summary.json.

The final action rendered for the review is the Motion Lens polished action.
"""
import bpy
import json
import os
import time


def _snap(arm, get_last_analysis):
    res = get_last_analysis()
    if res is None:
        return None
    cats = {}
    for k, v in res.category_scores.items():
        cats[k] = {"score": round(v.score, 2), "weight": round(v.weight, 3), "issues": v.issue_count}
    issues = []
    for i in res.all_issues:
        issues.append({
            "kind": i.kind, "bone": i.bone, "frame": i.frame, "frame_end": i.frame_end,
            "score": round(i.score, 3), "fix_ids": list(i.fix_ids), "detail": i.detail,
        })
    kinds = {}
    for i in res.all_issues:
        kinds[i.kind] = kinds.get(i.kind, 0) + 1
    return {
        "action": arm.animation_data.action.name if arm.animation_data and arm.animation_data.action else "",
        "score": round(res.overall_score, 2),
        "issue_count": res.issue_count_total,
        "rig_type": res.rig_map.rig_type,
        "categories": cats,
        "kinds": kinds,
        "issues_top": issues[:18],
        "all_issues_count": len(issues),
        "chain_lags": {k: {"avg_lag_frames": round(v.get("avg_lag_frames", 0.0), 2), "status": v.get("status", "")}
                       for k, v in res.chain_lags.items()},
    }


def ml_process(opt, ns):
    from motion_lens_parts.analysis import get_last_analysis

    OUT = ns["OUT_DIR"]
    stats = ns["build_option"](opt)
    ns["save_option"](opt, "_base")
    arm = bpy.data.objects["MummyRig"]
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    sc = bpy.context.scene
    sc.frame_start = 1
    sc.frame_end = 120
    sc.render.fps = 30
    sc.frame_set(1)
    out_dir = os.path.join(OUT, "ml_option%d" % opt)
    os.makedirs(out_dir, exist_ok=True)
    sc.motion_lens_output_dir = out_dir
    sc.motion_lens_profile_preset = 'STYLIZED_CARTOON'
    sc.motion_lens_ground_z = -ns["HZ"] - 0.022
    summary = {"option": opt, "stats": stats, "profile": "STYLIZED_CARTOON", "ground_z": sc.motion_lens_ground_z}

    # 1. base analysis
    t0 = time.time()
    bpy.ops.motionlens.analyze()
    base = _snap(arm, get_last_analysis)
    summary["base"] = base
    try:
        bpy.ops.motionlens.report()
        txt = bpy.data.texts.get("ML_Report")
        if txt:
            with open(os.path.join(out_dir, "report_base.txt"), "w", encoding="utf-8") as fh:
                fh.write(txt.as_string())
    except Exception as exc:
        summary["report_base_err"] = repr(exc)

    # 2. closed-loop optimizer: creates the polished derivative action
    try:
        r = bpy.ops.motionlens.optimize_closed_loop()
        summary["optimize_op"] = list(r)
    except Exception as exc:
        summary["optimize_err"] = repr(exc)
    polished = _snap(arm, get_last_analysis)
    summary["polished"] = polished
    txt = bpy.data.texts.get("ML_Optimizer_Log")
    if txt:
        raw = txt.as_string()
        with open(os.path.join(out_dir, "optimizer_log.json"), "w", encoding="utf-8") as fh:
            fh.write(raw)
        try:
            summary["optimizer_log"] = json.loads(raw)
        except Exception:
            summary["optimizer_log_raw"] = raw

    # 3. evidence on the polished action
    ops = ["report", "graphs", "contact_sheet", "silhouette_sheet", "html_report", "analyze_exaggeration"]
    summary["evidence_ops"] = {}
    for op in ops:
        try:
            rr = getattr(bpy.ops.motionlens, op)()
            summary["evidence_ops"][op] = list(rr)
        except Exception as exc:
            summary["evidence_ops"][op] = "ERR " + repr(exc)[:200]
    txt = bpy.data.texts.get("ML_Report")
    if txt:
        with open(os.path.join(out_dir, "report_final.txt"), "w", encoding="utf-8") as fh:
            fh.write(txt.as_string())
    txt = bpy.data.texts.get("ML_Exaggeration_Report")
    if txt:
        with open(os.path.join(out_dir, "exaggeration_report.json"), "w", encoding="utf-8") as fh:
            fh.write(txt.as_string())
    summary["final_action"] = arm.animation_data.action.name if arm.animation_data and arm.animation_data.action else ""
    summary["polish_seconds"] = round(time.time() - t0, 1)

    # 4. remove generated trail/ghost helpers, keep ML texts and final action, save the final blend
    try:
        bpy.ops.motionlens.clear()
    except Exception as exc:
        summary["clear_err"] = repr(exc)
    sc.frame_start = 1
    sc.frame_end = 120
    sc.frame_set(1)
    sc.motion_lens_output_dir = out_dir
    summary["files_in_ml_dir"] = sorted(os.listdir(out_dir))
    with open(os.path.join(out_dir, "summary.json"), "w", encoding="utf-8") as fh:
        json.dump(summary, fh, ensure_ascii=False, indent=2)
    ns["save_option"](opt, "")
    return summary
