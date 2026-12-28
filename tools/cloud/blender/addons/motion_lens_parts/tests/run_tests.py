"""Suíte completa de testes unitários e de integração do Motion Lens v1.0 (executada no Blender 5.2)."""
from __future__ import annotations

import json
import os
import shutil
import sys
import tempfile
import unittest

import bpy
import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import motion_lens  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402


class MotionLensV1TestSuite(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        motion_lens.register()
        cls.temp_dir = tempfile.mkdtemp(prefix="ml_v1_tests_")

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.temp_dir, ignore_errors=True)
        motion_lens.unregister()

    def setUp(self):
        fixtures.reset_scene()
        motion_lens.clear_sample_cache()
        bpy.context.scene.motion_lens_output_dir = self.temp_dir

    def test_01_registration_and_legacy_api_exports(self):
        self.assertTrue(hasattr(bpy.types.Scene, "motion_lens_profile_preset"))
        self.assertTrue(hasattr(bpy.ops.motionlens, "analyze"))
        self.assertTrue(hasattr(bpy.ops.motionlens, "optimize_closed_loop"))
        self.assertTrue(hasattr(bpy.ops.motionlens, "contact_sheet"))
        self.assertEqual(motion_lens.VERSION, (2, 0, 0))

    def test_02_auto_rig_resolver_presets_and_pure_topology(self):
        # Mixamo
        arm_mix = fixtures.make_mixamo_rig(with_mesh=False)
        rm_mix = motion_lens.resolve_rig(arm_mix)
        self.assertEqual(rm_mix.rig_type, "mixamo")
        self.assertEqual(rm_mix.missing_roles, [])

        # Rigify
        fixtures.reset_scene()
        arm_rig = fixtures.make_rigify_rig()
        rm_rig = motion_lens.resolve_rig(arm_rig)
        self.assertEqual(rm_rig.rig_type, "rigify")
        self.assertEqual(rm_rig.missing_roles, [])

        # Unreal Engine Mannequin
        fixtures.reset_scene()
        arm_ue = fixtures.make_ue_mannequin_rig()
        rm_ue = motion_lens.resolve_rig(arm_ue)
        self.assertEqual(rm_ue.rig_type, "ue_mannequin")
        self.assertEqual(rm_ue.missing_roles, [])

        # Rig alienígena sem nomes humanos + cauda de 4 ossos (inferência topológica pura)
        fixtures.reset_scene()
        arm_alien = fixtures.make_custom_alien_tail_rig()
        rm_alien = motion_lens.resolve_rig(arm_alien)
        self.assertEqual(rm_alien.missing_roles, [], f"Faltaram papeis topologicos: {rm_alien.missing_roles}")
        self.assertIn("Tail", rm_alien.chains)
        self.assertGreaterEqual(len(rm_alien.chains["Tail"]), 4)

    def test_03_incremental_numpy_cache_accuracy_and_hit(self):
        bpy.context.scene.frame_end = 49
        arm = fixtures.make_mixamo_rig(with_mesh=True)
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm, frame_start=1, frame_end=49)

        r_cold = motion_lens.analyze_motion(use_cache=True)
        self.assertEqual(r_cold.cache_stats["mode"], "cold")
        self.assertEqual(r_cold.cache_stats["sampled_frames"], 49)

        r_hit = motion_lens.analyze_motion(use_cache=True)
        self.assertEqual(r_hit.cache_stats["mode"], "hit")
        self.assertEqual(r_hit.cache_stats["sampled_frames"], 0)

        # Modifica apenas 1 keyframe no meio (f25) -> deve reavaliar somente janela parcial e bater com cold scan
        fixtures.inject_pop(arm, rm.bone_for("LeftArm"), frame=25)
        r_inc = motion_lens.analyze_motion(use_cache=True)
        self.assertEqual(r_inc.cache_stats["mode"], "incremental")
        self.assertLess(r_inc.cache_stats["sampled_frames"], 22)

        r_verify = motion_lens.analyze_motion(use_cache=False)
        for role in ("Hips", "LeftHand", "RightHand", "LeftFoot"):
            np.testing.assert_allclose(r_inc.speed[role], r_verify.speed[role], atol=1e-5)

    def test_04_clean_animation_high_score_and_profiles(self):
        arm = fixtures.make_custom_alien_tail_rig()
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm)

        res = motion_lens.analyze_motion()
        self.assertGreaterEqual(res.overall_score, 88.0, f"Score baixo inesperado: {res.overall_score} | {res.issues}")
        self.assertEqual(res.chain_lags["Tail"]["status"], "follow_through")
        self.assertGreaterEqual(res.chain_lags["Tail"]["avg_lag_frames"], 1.0)

        # Testa troca de perfil e compatibilidade dict
        self.assertEqual(res["armature"], arm.name)
        res_combat = motion_lens.analyze_motion(profile="STRIKE_COMBAT")
        self.assertEqual(res_combat.profile, "STRIKE_COMBAT")

    def test_05_detectors_and_reversible_fixes(self):
        # 5A. Pop + Preview / Reject / Apply FixPopSmooth
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        rm = motion_lens.resolve_rig(arm)
        src_act = fixtures.make_clean_motion_action(arm, rm)
        fixtures.inject_pop(arm, rm.bone_for("LeftArm"), frame=16)

        res_pop = motion_lens.analyze_motion(use_cache=False)
        pop_issues = [it for it in res_pop.all_issues if it.kind == "pop"]
        self.assertTrue(pop_issues, "Detector de pop nao disparou")

        prv = motion_lens.preview_fix(issue_id=pop_issues[0].id)
        self.assertGreater(prv["score_after"], prv["score_before"])
        restored_name = motion_lens.reject_preview_fix()
        self.assertEqual(restored_name, src_act.name)
        self.assertEqual(arm.animation_data.action, src_act)

        applied = motion_lens.apply_single_fix(issue_id=pop_issues[0].id, fix_id="fix_pop_smooth")
        self.assertGreater(applied["score_after"], applied["score_before"])
        self.assertNotEqual(applied["active_action"], src_act.name)

        # 5B. Euler 360 Flip + FixEulerFilter
        fixtures.reset_scene()
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm)
        fixtures.inject_euler_flip(arm, rm.bone_for("LeftArm"), frame_from=18)

        res_eul = motion_lens.analyze_motion(use_cache=False)
        eul_issues = [it for it in res_eul.all_issues if it.kind == "euler_flip"]
        self.assertTrue(eul_issues, "Detector de euler_flip nao disparou")
        fix_eul = motion_lens.apply_single_fix(issue_id=eul_issues[0].id, fix_id="fix_euler_filter")
        self.assertGreater(fix_eul["score_after"], fix_eul["score_before"])
        res_after_eul = motion_lens.analyze_motion(use_cache=False)
        self.assertFalse([it for it in res_after_eul.all_issues if it.kind == "euler_flip"])

        # 5C. Foot Slide (IK control) + FixFootPin
        fixtures.reset_scene()
        arm = fixtures.make_mixamo_rig(with_mesh=False, free_ik_feet=True)
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm)
        fixtures.inject_foot_slide(arm, rm.bone_for("LeftFoot"), f_start=4, f_end=16, drift_y=0.45)

        res_slide = motion_lens.analyze_motion(use_cache=False)
        slide_issues = [it for it in res_slide.all_issues if it.kind == "deslizamento" and it.bone == "LeftFoot"]
        self.assertTrue(slide_issues, "Detector de deslizamento nao disparou")
        fix_pin = motion_lens.apply_single_fix(issue_id=slide_issues[0].id, fix_id="fix_foot_pin")
        self.assertGreater(fix_pin["score_after"], fix_pin["score_before"])
        res_pinned = motion_lens.analyze_motion(use_cache=False)
        self.assertLess(res_pinned.contacts["LeftFoot"]["max_step_slide"], 0.01)

        # 5D. Contract Scale Leak + FixScaleCleaner
        fixtures.reset_scene()
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm)
        fixtures.inject_scale_leak(arm, rm.bone_for("LeftArm"), window=(10, 13), leak_frame=24)
        bpy.context.scene.motion_lens_contract = json.dumps({
            "frame_start": 1,
            "frame_end": 33,
            "windows": {
                "smear": {"start": 10, "end": 13, "bones": ["LeftArm"], "min_deviation": 0.05, "scale_tolerance": 0.02}
            },
        })
        res_con = motion_lens.analyze_motion(use_cache=False)
        self.assertTrue(res_con.contract["violations"], "Violacao de escala fora da janela nao detectada")
        scale_issue = next(it for it in res_con.all_issues if "fix_scale_cleaner" in it.fix_ids)
        motion_lens.apply_single_fix(issue_id=scale_issue.id, fix_id="fix_scale_cleaner")
        res_con_fixed = motion_lens.analyze_motion(use_cache=False)
        self.assertEqual(res_con_fixed.contract["violations"], [])

        # 5E. Stiff Synchronous Tail + FixChainOverlap
        fixtures.reset_scene()
        arm = fixtures.make_custom_alien_tail_rig()
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm)
        tail_links = rm.chains["Tail"][1:]
        fixtures.inject_stiff_synchronous_tail(arm, tail_links)

        res_tail = motion_lens.analyze_motion(use_cache=False)
        ov_issues = [it for it in res_tail.all_issues if it.kind == "sem_overlap"]
        self.assertTrue(ov_issues, "Detector de sem_overlap nao disparou na cauda sincrona")
        motion_lens.apply_single_fix(issue_id=ov_issues[0].id, fix_id="fix_chain_overlap")
        res_tail_fixed = motion_lens.analyze_motion(use_cache=False)
        self.assertGreaterEqual(res_tail_fixed.chain_lags["Tail"]["avg_lag_frames"], 1.0)

    def test_06_closed_loop_optimizer_and_smear_v2(self):
        arm = fixtures.make_mixamo_rig(with_mesh=True)
        rm = motion_lens.resolve_rig(arm)
        src = fixtures.make_clean_motion_action(arm, rm)
        fixtures.inject_pop(arm, rm.bone_for("LeftArm"), frame=15)
        fixtures.inject_euler_flip(arm, rm.bone_for("RightArm"), frame_from=20)
        fixtures.inject_scale_leak(arm, rm.bone_for("RightArm"), window=(10, 12), leak_frame=26)

        opt = motion_lens.run_closed_loop_optimizer(max_iterations=6, activate_result=True)
        self.assertGreater(opt["score_after"], opt["score_before"] + 3.0)
        self.assertGreaterEqual(opt["accepted_fixes"], 2)
        self.assertNotEqual(opt["result_action"], src.name)

        # Smear animado e variantes preservando contato
        bpy.context.scene.motion_lens_smear_bones = "LeftHand,RightHand"
        bpy.context.scene.motion_lens_smear_min_speed = 0.015
        sm = motion_lens.create_smear_meshes(animated=True)
        self.assertTrue(sm["objects"])
        variants = motion_lens.create_exaggeration_variants(preserve_contacts=True)
        self.assertEqual(len(variants["actions"]), 3)
        self.assertTrue(variants["preserved_contacts"])

    def test_07_dtw_alignment_retimer_and_external_video_pose(self):
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        rm = motion_lens.resolve_rig(arm)
        clean = fixtures.make_clean_motion_action(arm, rm, name="RefClean")
        warped = fixtures.make_time_warped_copy(clean, name="CurWarped")
        arm.animation_data.action = warped
        bpy.context.scene.motion_lens_reference_action = clean.name

        dtw_res = motion_lens.compare_with_dtw(reference_action=clean)
        self.assertLess(dtw_res["mean_spatial_error"], dtw_res["mean_linear_error"] * 0.45)
        self.assertGreater(dtw_res["false_error_reduction_pct"], 55.0)
        self.assertGreater(dtw_res["mean_timing_shift_frames"], 1.5)

        retimed = motion_lens.retarget_timing_from_reference(reference_action=clean)
        self.assertIn("DTW_Timing", retimed["action"])

        # Teste de importação de pose externa estilo MediaPipe 33 landmarks
        mp_frames = []
        for i in range(25):
            lms = [{"x": 0.0, "y": -0.5, "z": 0.0} for _ in range(33)]
            lms[0] = {"x": 0.0, "y": -1.6, "z": 0.0}   # Head
            lms[23] = {"x": 0.1, "y": -0.9, "z": 0.0}  # LeftHip
            lms[24] = {"x": -0.1, "y": -0.9, "z": 0.0} # RightHip
            lms[15] = {"x": 0.5, "y": -1.3 + 0.1 * np.sin(i * 0.25), "z": 0.0}
            lms[16] = {"x": -0.5, "y": -1.3 - 0.1 * np.sin(i * 0.25), "z": 0.0}
            mp_frames.append({"landmarks": lms})
        mp_json = os.path.join(self.temp_dir, "video_mp_pose.json")
        with open(mp_json, "w", encoding="utf-8") as handle:
            json.dump({"fps": 30.0, "landmarks_per_frame": mp_frames}, handle)

        ext_dtw = motion_lens.compare_with_dtw(pose_path=mp_json)
        self.assertTrue(ext_dtw["is_external_pose"])
        self.assertIn("LeftHand", ext_dtw["bones"])

    def test_08_numpy_graphs_sheets_and_interactive_dashboard(self):
        arm = fixtures.make_mixamo_rig(with_mesh=True)
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm)
        bpy.context.scene.motion_lens_frames = "1,9,17,25,33"

        g_path = motion_lens.render_graphs()
        self.assertTrue(os.path.isfile(g_path))

        sk_path = motion_lens.render_skeleton_sheet()
        self.assertTrue(os.path.isfile(sk_path))

        html_path = motion_lens.build_html_report(include_renders=False)
        self.assertTrue(os.path.isfile(html_path))
        with open(html_path, "r", encoding="utf-8") as handle:
            content = handle.read()
        self.assertIn('id="ml-payload"', content)
        self.assertIn("Studio Dashboard", content)
        self.assertIn("flip-canvas", content)


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(MotionLensV1TestSuite)
    runner = unittest.TextTestRunner(verbosity=2)
    result = runner.run(suite)
    if not result.wasSuccessful():
        sys.exit(1)
