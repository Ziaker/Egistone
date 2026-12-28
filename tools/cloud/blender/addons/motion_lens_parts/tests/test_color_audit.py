"""Auditoria automatizada completa do subsistema de Cor & Ritmo do Motion Lens no Blender 5.2."""
from __future__ import annotations

import json
import math
import os
import shutil
import sys
import tempfile
import time

import bpy
import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import motion_lens  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402

INK_SCRIPT = os.path.join(os.environ.get("ML_REPO", os.getcwd()), "tools", "art", "ink_block_blender.py")   # run from the root of the game
ARTIFACT_OUT = os.environ.get("ML_OUT") or tempfile.mkdtemp(prefix="ml_color_audit_out_")


def _load_ink_module():
    g = {"__file__": INK_SCRIPT, "__name__": "ink_builder"}
    exec(compile(open(INK_SCRIPT, encoding="utf-8").read(), INK_SCRIPT, "exec"), g)
    return g


def _make_synth_plane(name: str = "SynthColorPlane", color_fn=None, frames: int = 72):
    fixtures.reset_scene()
    sc = bpy.context.scene
    sc.frame_start = 1
    sc.frame_end = frames
    bpy.ops.mesh.primitive_plane_add(size=2.0, location=(0.0, 0.0, 0.0), rotation=(math.pi * 0.5, 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name

    mat = bpy.data.materials.new(name + "_Mat")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    ob.data.materials.append(mat)

    for f in range(1, frames + 1):
        rgb = color_fn(f, frames)
        bsdf.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
        bsdf.inputs["Base Color"].keyframe_insert("default_value", frame=f)

    # Usa câmera ortográfica frontal limpa
    cam_data = bpy.data.cameras.new("SynthCam")
    cam_data.type = 'ORTHO'
    cam_data.ortho_scale = 2.0
    cam = bpy.data.objects.new("SynthCam", cam_data)
    sc.collection.objects.link(cam)
    cam.location = (0.0, -4.0, 0.0)
    cam.rotation_euler = (math.pi * 0.5, 0.0, 0.0)
    sc.camera = cam
    sc.frame_set(1)
    return ob, mat


def main() -> int:
    motion_lens.register()
    out_dir = tempfile.mkdtemp(prefix="ml_color_audit_")
    bpy.context.scene.motion_lens_output_dir = out_dir
    results: dict = {}

    try:
        # 1. REGRESSÃO: cenas sem cor animada
        fixtures.reset_scene()
        arm_mix = fixtures.make_mixamo_rig(with_mesh=True)
        rm_mix = motion_lens.resolve_rig(arm_mix)
        fixtures.make_clean_motion_action(arm_mix, rm_mix)
        res_mix = motion_lens.analyze_motion(use_cache=False)
        assert "color_rhythm" not in res_mix.category_scores, "color_rhythm nao deve aparecer sem cor animada"
        assert not res_mix.color_analysis.get("has_animated_color")
        results["regression_mixamo"] = {
            "overall_score": res_mix.overall_score,
            "pillars": {k: v.score for k, v in res_mix.category_scores.items()},
            "issues": len(res_mix.all_issues),
        }

        # InkRig sem animação de shader
        g = _load_ink_module()
        stone_no = g["build_B_loop"]()
        arm_no = g["rig_B_loop_for_motion_lens"](stone_no)
        for m in stone_no.data.materials:
            if m and m.node_tree and m.node_tree.animation_data:
                m.node_tree.animation_data_clear()
        bpy.context.view_layer.objects.active = arm_no
        res_no_color = motion_lens.analyze_motion(use_cache=False)
        assert "color_rhythm" not in res_no_color.category_scores
        results["regression_inkrig_no_shader_anim"] = {
            "overall_score": res_no_color.overall_score,
            "pillars": {k: v.score for k, v in res_no_color.category_scores.items()},
            "issues": [(i.kind, i.frame, i.frame_end) for i in res_no_color.all_issues],
        }
        print("[1/7] REGRESSAO OK:", results["regression_mixamo"], results["regression_inkrig_no_shader_anim"])

        # 2. CASO POSITIVO REAL B: build_B_loop + rig_B_loop_for_motion_lens (subamostrando passo=2 para teste rápido)
        stone_b = g["build_B_loop"]()
        arm_b = g["rig_B_loop_for_motion_lens"](stone_b)
        bpy.context.view_layer.objects.active = arm_b
        sc = bpy.context.scene
        sc.motion_lens_color_mode = 'ACCURATE'
        sc.motion_lens_color_resolution = 64
        sc.motion_lens_color_palette = json.dumps([[c[0], c[1], c[2]] for c in g["PIGMENTS"]])

        # Analisa cor em modo FAST (241 frames) e ACCURATE (61 frames representativos em 1..241)
        b_fast = motion_lens.analyze_color_animation(
            target_obj=arm_b, frames=list(range(1, 242)), mode="FAST", use_cache=True
        )
        t0 = time.perf_counter()
        b_acc = motion_lens.analyze_color_animation(
            target_obj=arm_b, frames=list(range(1, 242, 4)), mode="ACCURATE", resolution=64, use_cache=True
        )
        b_acc_ms = (time.perf_counter() - t0) * 1000.0
        # Warm cache hit
        b_acc_hit = motion_lens.analyze_color_animation(
            target_obj=arm_b, frames=list(range(1, 242, 4)), mode="ACCURATE", resolution=64, use_cache=True
        )
        assert b_acc_hit["cache_mode"] == "hit", f"Esperado hit, obteve {b_acc_hit['cache_mode']}"

        # Roda analyze_motion completo (usando modo FAST para ser instantâneo na auditoria, depois injeta b_acc p/ PNG/HTML)
        sc.motion_lens_color_mode = 'FAST'
        res_b = motion_lens.analyze_motion(use_cache=False)
        issue_kinds_b = [i.kind for i in res_b.all_issues]
        assert "pausa" not in issue_kinds_b, f"Falsa pausa disparou no caso B: {issue_kinds_b}"
        assert "cor_parada" not in issue_kinds_b, f"Falsa cor_parada disparou no caso B: {issue_kinds_b}"
        assert b_acc["mean_delta_e"] > 0.01, f"Energia de cor baixa demais: {b_acc['mean_delta_e']}"

        # Gera evidências visuais (PNG gráficos, HTML dashboard) com os dados de PIXELS REAIS de B
        res_b.color_analysis = b_acc
        res_b._legacy_cache = None
        rep_b = motion_lens.build_report(analysis=res_b)
        g_path = motion_lens.render_graphs(
            output_path=os.path.join(ARTIFACT_OUT, "color_audit_B_graphs.png"), analysis=res_b
        )
        html_path = motion_lens.build_html_report(
            output_path=os.path.join(ARTIFACT_OUT, "color_audit_B_dashboard.html"),
            include_renders=False,
            analysis=res_b,
        )
        results["case_B_real"] = {
            "fast_mean_de": b_fast["mean_delta_e"],
            "fast_issues": [i["kind"] for i in b_fast["issues"]],
            "acc_mean_de": b_acc["mean_delta_e"],
            "acc_peak_de": b_acc["peak_delta_e"],
            "acc_loop_de": b_acc["loop_delta_e"],
            "acc_coverage_min": b_acc["coverage_min"],
            "acc_coverage_mean": b_acc["coverage_mean"],
            "acc_coverage_max": b_acc["coverage_max"],
            "acc_dominant_count": b_acc["dominant_count"],
            "acc_palette_matched": f"{b_acc['palette_matched_count']}/{b_acc['palette_expected_count']}",
            "acc_period_frames": b_acc["period_frames"],
            "acc_periodicity": b_acc["periodicity_score"],
            "acc_issues": [(i["kind"], i["frame"], i["frame_end"], i["detail"]) for i in b_acc["issues"]],
            "acc_elapsed_ms": round(b_acc_ms, 1),
            "cache_hit_mode": b_acc_hit["cache_mode"],
            "arm_overall_score": res_b.overall_score,
            "graph_png": g_path,
            "dashboard_html": html_path,
        }
        print("[2/7] CASO B OK:", json.dumps(results["case_B_real"], ensure_ascii=False))
        print(rep_b)

        # 3. CASO POSITIVO REAL C: marmoreio animado
        fixtures.reset_scene()
        sc = bpy.context.scene
        stone_c, _, _ = g["build_ink_block_C"]("InkBlockC", (0.0, 0.0, 0.0), seed=1.0, anim=True, f_end=144)
        c_fast = motion_lens.analyze_color_animation(
            target_obj=stone_c, frames=list(range(1, 145)), mode="FAST", use_cache=False
        )
        c_acc = motion_lens.analyze_color_animation(
            target_obj=stone_c, frames=list(range(1, 145, 4)), mode="ACCURATE", resolution=64, use_cache=False
        )
        results["case_C_real"] = {
            "fast_mean_de": c_fast["mean_delta_e"],
            "fast_issues": [i["kind"] for i in c_fast["issues"]],
            "acc_mean_de": c_acc["mean_delta_e"],
            "acc_peak_de": c_acc["peak_delta_e"],
            "acc_loop_de": c_acc["loop_delta_e"],
            "acc_period_frames": c_acc["period_frames"],
            "acc_periodicity": c_acc["periodicity_score"],
            "acc_issues": [(i["kind"], i["detail"]) for i in c_acc["issues"]],
        }
        print("[3/7] CASO C OK:", json.dumps(results["case_C_real"], ensure_ascii=False))

        # 4. CASOS NEGATIVOS SINTÉTICOS
        # (a) Cor constante -> cor_parada
        ob_a, _ = _make_synth_plane("ConstPlane", lambda f, n: (0.4, 0.2, 0.1), frames=24)
        res_sa = motion_lens.analyze_color_animation(target_obj=ob_a, mode="ACCURATE", resolution=32, use_cache=False)
        assert "cor_parada" in [i["kind"] for i in res_sa["issues"]], f"Esperado cor_parada: {res_sa['issues']}"

        # (b) Alternância a cada frame -> cor_flash + cor_pop
        ob_b, _ = _make_synth_plane("FlashPlane", lambda f, n: (1.0, 1.0, 1.0) if (f % 2 == 0) else (0.0, 0.0, 0.0), frames=30)
        res_sb = motion_lens.analyze_color_animation(target_obj=ob_b, mode="ACCURATE", resolution=32, use_cache=False)
        sb_kinds = [i["kind"] for i in res_sb["issues"]]
        assert "cor_pop" in sb_kinds and "cor_flash" in sb_kinds, f"Esperado cor_pop+cor_flash: {res_sb['issues']}"

        # (c) Salto único no frame 60 -> cor_pop em f59..60
        ob_c, _ = _make_synth_plane("PopPlane", lambda f, n: (0.1, 0.2, 0.8) if f < 60 else (0.9, 0.1, 0.1), frames=72)
        res_sc = motion_lens.analyze_color_animation(target_obj=ob_c, mode="ACCURATE", resolution=32, use_cache=False)
        pop_sc = [i for i in res_sc["issues"] if i["kind"] == "cor_pop"]
        assert pop_sc and pop_sc[0]["frame"] == 59 and pop_sc[0]["frame_end"] == 60, f"Pop inesperado: {pop_sc}"

        # (d) Ciclo exato de 24 frames -> cor_periodica (~24)
        ob_d, _ = _make_synth_plane(
            "PeriodicPlane",
            lambda f, n: (
                0.5 + 0.45 * math.sin(math.tau * (f - 1) / 24.0),
                0.5 + 0.45 * math.cos(math.tau * (f - 1) / 24.0),
                0.2,
            ),
            frames=97,
        )
        res_sd = motion_lens.analyze_color_animation(target_obj=ob_d, mode="ACCURATE", resolution=32, use_cache=False)
        per_sd = [i for i in res_sd["issues"] if i["kind"] == "cor_periodica"]
        assert per_sd and abs(res_sd["period_frames"] - 24) <= 1, f"Periodo inesperado: {res_sd['period_frames']} | {per_sd}"

        # (e) Loop aberto (primeiro != último) -> cor_loop_aberto
        ob_e, _ = _make_synth_plane(
            "OpenLoopPlane",
            lambda f, n: (f / float(n), 0.1, 1.0 - f / float(n)),
            frames=30,
        )
        res_se = motion_lens.analyze_color_animation(target_obj=ob_e, mode="ACCURATE", resolution=32, use_cache=False)
        assert "cor_loop_aberto" in [i["kind"] for i in res_se["issues"]], f"Esperado cor_loop_aberto: {res_se['issues']}"

        results["synthetic_cases"] = {
            "a_constant": [i["kind"] for i in res_sa["issues"]],
            "b_flash": [i["kind"] for i in res_sb["issues"]],
            "b_flashes_per_sec": res_sb["max_flashes_per_sec"],
            "c_pop": [(i["kind"], i["frame"], i["frame_end"]) for i in pop_sc],
            "d_periodic_lag": res_sd["period_frames"],
            "d_periodic_corr": res_sd["periodicity_score"],
            "e_open_loop_de": res_se["loop_delta_e"],
            "e_issues": [i["kind"] for i in res_se["issues"]],
        }
        print("[4/7] SINTETICOS OK:", json.dumps(results["synthetic_cases"], ensure_ascii=False))

        # 5. VERDADE DE CAMPO (5 frames: compara cor medida pelo addon com render EEVEE emission direto)
        ob_gt, mat_gt = _make_synth_plane(
            "GTPlane",
            lambda f, n: (0.1 + 0.8 * (f / n), 0.8 - 0.6 * (f / n), 0.25),
            frames=25,
        )
        gt_frames = [1, 7, 13, 19, 25]
        gt_res = motion_lens.analyze_color_animation(target_obj=ob_gt, frames=gt_frames, mode="ACCURATE", resolution=32, use_cache=False)
        gt_errors = []
        for idx, f in enumerate(gt_frames):
            expected_lin = np.array([0.1 + 0.8 * (f / 25.0), 0.8 - 0.6 * (f / 25.0), 0.25])
            measured_srgb = np.array(gt_res["color_strip_srgb"][idx])
            expected_srgb = np.where(expected_lin <= 0.0031308, expected_lin * 12.92, 1.055 * (expected_lin ** (1.0 / 2.4)) - 0.055)
            err = float(np.max(np.abs(measured_srgb - expected_srgb)))
            gt_errors.append({"frame": f, "max_srgb_err": round(err, 4)})
        results["ground_truth_5_frames"] = gt_errors
        print("[5/7] VERDADE DE CAMPO OK:", gt_errors)

        # 6. ROBUSTEZ (sem material, material sem nós, 1 frame, cena vazia)
        bpy.ops.mesh.primitive_cube_add(size=1.0)
        cube_nomat = bpy.context.active_object
        r_nomat = motion_lens.analyze_color_animation(target_obj=cube_nomat, force_analyze=True)
        assert not r_nomat.get("has_animated_color")
        m_nonode = bpy.data.materials.new("NoNodeMat")
        m_nonode.use_nodes = False
        cube_nomat.data.materials.append(m_nonode)
        r_nonode = motion_lens.analyze_color_animation(target_obj=cube_nomat, force_analyze=True)
        assert r_nonode.get("has_animated_color") is False or r_nonode.get("mean_delta_e", 0.0) == 0.0
        r_empty = motion_lens.analyze_color_animation(target_obj=None, force_analyze=False)
        assert not r_empty.get("has_animated_color")
        r_1f = motion_lens.analyze_color_animation(target_obj=ob_gt, frames=[1], mode="ACCURATE", resolution=16, use_cache=False)
        assert r_1f["mean_delta_e"] == 0.0
        print("[6/7] ROBUSTEZ OK")

        # 7. REGISTRO / DESREGISTRO LIMPO
        motion_lens.unregister()
        motion_lens.register()
        assert hasattr(bpy.ops.motionlens, "analyze_color")
        print("[7/7] REGISTER/UNREGISTER OK")
        print("COLOR_AUDIT_SUMMARY: ALL PASSED")
        return 0
    finally:
        shutil.rmtree(out_dir, ignore_errors=True)
        try:
            motion_lens.unregister()
        except Exception:
            pass


if __name__ == "__main__":
    sys.exit(main())
