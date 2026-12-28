"""Testes de integracao do Motion Lens 2.0 dentro do Blender 5.2 (modo headless, 100% IA-first).

    blender --background --factory-startup --python-exit-code 1 --python motion_lens_parts/tests/test_v2_blender.py
"""
from __future__ import annotations

import json
import math
import os
import struct
import sys
import tempfile
import unittest
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(os.path.dirname(HERE)), HERE]

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import motion_lens  # noqa: E402
from motion_lens_parts import (  # noqa: E402
    ai_pipeline,
    calibration,
    cli,
    fixes,
    models,
    multi_target,
    nla_layers,
    poses_tween,
    rhythm_editor,
    rig_resolver,
    v2_blender,
    visual_guides,
)


def _reset_scene(fps: int = 24) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if hasattr(bpy.types.Scene, "motion_lens_target"):
        motion_lens.unregister()
    motion_lens.register()
    scene = bpy.context.scene
    scene.render.fps = fps
    scene.render.fps_base = 1.0
    scene.frame_start = 1
    scene.frame_end = 25


def _make_rig(name: str = "Hero") -> bpy.types.Object:
    data = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    spec = {
        "Hips": ((0, 0, 1.0), (0, 0, 1.15), None),
        "Spine": ((0, 0, 1.15), (0, 0, 1.35), "Hips"),
        "Chest": ((0, 0, 1.35), (0, 0, 1.55), "Spine"),
        "Head": ((0, 0, 1.55), (0, 0, 1.75), "Chest"),
        "Eye_L": ((-0.03, -0.09, 1.65), (-0.03, -0.14, 1.65), "Head"),
        "LeftArm": ((-0.2, 0, 1.5), (-0.45, 0, 1.5), "Chest"),
        "LeftForeArm": ((-0.45, 0, 1.5), (-0.7, 0, 1.5), "LeftArm"),
        "LeftHand": ((-0.7, 0, 1.5), (-0.82, 0, 1.5), "LeftForeArm"),
        "RightArm": ((0.2, 0, 1.5), (0.45, 0, 1.5), "Chest"),
        "RightForeArm": ((0.45, 0, 1.5), (0.7, 0, 1.5), "RightArm"),
        "RightHand": ((0.7, 0, 1.5), (0.82, 0, 1.5), "RightForeArm"),
        "LeftUpLeg": ((-0.1, 0, 1.0), (-0.1, 0, 0.52), "Hips"),
        "LeftLeg": ((-0.1, 0, 0.52), (-0.1, 0, 0.06), "LeftUpLeg"),
        "LeftFoot": ((-0.1, 0, 0.06), (-0.1, -0.14, 0.0), "LeftLeg"),
        "RightUpLeg": ((0.1, 0, 1.0), (0.1, 0, 0.52), "Hips"),
        "RightLeg": ((0.1, 0, 0.52), (0.1, 0, 0.06), "RightUpLeg"),
        "RightFoot": ((0.1, 0, 0.06), (0.1, -0.14, 0.0), "RightLeg"),
        "Tail1": ((0, 0.08, 1.0), (0, 0.30, 0.92), "Hips"),
        "Tail2": ((0, 0.30, 0.92), (0, 0.52, 0.84), "Tail1"),
        "Tail3": ((0, 0.52, 0.84), (0, 0.74, 0.76), "Tail2"),
    }
    for bname, (head, tail, parent) in spec.items():
        eb = data.edit_bones.new(bname)
        eb.head = head
        eb.tail = tail
        if parent:
            eb.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')

    ob.animation_data_create()
    act = bpy.data.actions.new(f"{name}_Action")
    ob.animation_data.action = act

    for pb in ob.pose.bones:
        pb.rotation_mode = 'QUATERNION'

    # Movimento basico com salto/arco, pausa morta (18..25) e movimento simetrico dos bracos
    for f in range(1, 26):
        t = (f - 1) / 24.0
        jump_z = 0.0
        if 6 <= f <= 16:
            u = (f - 6) / 10.0
            jump_z = 0.35 * 4.0 * u * (1.0 - u)
        hips = ob.pose.bones["Hips"]
        hips.location = (0.0, 0.0, jump_z)
        hips.keyframe_insert("location", frame=f)

        ang = 0.0 if f < 5 else (0.7 * math.sin(min(1.0, (f - 5) / 8.0) * math.pi) if f <= 13 else 0.0)
        for side in ("LeftArm", "RightArm"):
            pb = ob.pose.bones[side]
            pb.rotation_quaternion = (math.cos(ang / 2), 0.0, math.sin(ang / 2), 0.0)
            pb.keyframe_insert("rotation_quaternion", frame=f)
        for side in ("LeftHand", "RightHand"):
            pb = ob.pose.bones[side]
            pb.location = (0.0, -0.15 * math.sin(t * math.pi) if f <= 17 else 0.0, 0.0)
            pb.keyframe_insert("location", frame=f)

        head = ob.pose.bones["Head"]
        h_ang = 0.0 if f < 8 else (0.4 * min(1.0, (f - 8) / 5.0) if f <= 13 else 0.4)
        head.rotation_quaternion = (math.cos(h_ang / 2), 0.0, 0.0, math.sin(h_ang / 2))
        head.keyframe_insert("rotation_quaternion", frame=f)

    # Camera olhando para o personagem
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    cam.location = (0.0, -4.5, 1.2)
    cam.rotation_euler = (math.radians(90), 0.0, 0.0)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    bpy.context.scene.motion_lens_target = ob.name
    return ob


def _make_wav(path: str, sr: int = 16000, duration_s: float = 1.5, beats: tuple[float, ...] = (0.25, 0.75, 1.25)) -> None:
    n = int(sr * duration_s)
    buf = np.zeros(n, dtype=np.float64)
    for bt in beats:
        idx = int(bt * sr)
        length = min(int(0.05 * sr), n - idx)
        if length > 0:
            env = np.exp(-np.linspace(0, 8, length))
            buf[idx:idx + length] += 0.9 * env * np.sin(2 * math.pi * 180 * np.arange(length) / sr)
    pcm = np.clip(buf * 32767.0, -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


class TestMotionLensV2Blender(unittest.TestCase):
    def setUp(self):
        _reset_scene(24)
        self.arm = _make_rig()
        self.ctx = bpy.context

    def test_fix_handlers_registered_and_non_destructive(self):
        expected = {
            "fix_add_anticipation",
            "fix_break_dead_stop",
            "fix_stagger_timing",
            "fix_remove_duplicate_hold",
            "fix_arc_kink",
            "fix_moving_hold",
        }
        self.assertTrue(expected.issubset(fixes.FIX_HANDLERS.keys()))
        rig_map = rig_resolver.resolve_rig(self.arm)
        src = self.arm.animation_data.action
        cases = [
            ("fix_add_anticipation", "sem_antecipacao", "RightArm", 5, 10),
            ("fix_break_dead_stop", "parada_morta", "RightArm", 13, 13),
            ("fix_stagger_timing", "membros_espelhados", "RightArm", 5, 13),
            ("fix_stagger_timing", "tudo_junto", "Body", 5, 13),
            ("fix_remove_duplicate_hold", "quadro_repetido", "RightHand", 10, 10),
            ("fix_arc_kink", "quina_no_arco", "RightHand", 9, 11),
            ("fix_moving_hold", "pausa_morta", "RightArm", 18, 25),
        ]
        for fid, kind, bone, f0, f1 in cases:
            clone = src.copy()
            issue = models.Issue(
                id=f"id_{fid}_{kind}", kind=kind, category="principles",
                severity="MEDIO", bone=bone, frame=f0, frame_end=f1,
                score=2.0, detail="teste", fix_ids=(fid,),
            )
            res = fixes.FIX_HANDLERS[fid]["fn"](self.ctx, self.arm, clone, rig_map, issue)
            self.assertIn("modified_curves", res)
            self.assertIsNot(clone, src)
            bpy.data.actions.remove(clone)

    def test_nla_layers_lifecycle(self):
        orig_name = self.arm.animation_data.action.name
        extra = bpy.data.actions.new("ExtraWave")
        extra.use_fake_user = True
        created = nla_layers.create_layer(self.arm, "onda", action=extra, blend_type="COMBINE", influence=0.6)
        self.assertTrue(created["name"].startswith(nla_layers.LAYER_PREFIX))
        layers = nla_layers.list_layers(self.arm)
        self.assertTrue(any(l["name"] == created["name"] for l in layers))
        updated = nla_layers.set_layer(self.arm, "onda", influence=0.35, mute=True)
        self.assertTrue(updated["mute"])
        self.assertAlmostEqual(updated["influence"], 0.35, places=3)
        baked = nla_layers.bake_layers(self.ctx, self.arm, out_action_name="Hero_Baked", clear_ml_layers=False)
        self.assertEqual(baked["active_action"], "Hero_Baked")
        self.assertIn(orig_name, bpy.data.actions)
        nla_layers.clear_layers(self.arm)

    def test_poses_extract_breakdown_and_apply(self):
        with tempfile.TemporaryDirectory() as tmp:
            pfile = os.path.join(tmp, "poses.json")
            orig = self.arm.animation_data.action
            extracted = poses_tween.extract_poses(self.ctx, self.arm, frames=[1, 9, 17], out_path=pfile)
            self.assertTrue(os.path.isfile(pfile))
            self.assertEqual(len(extracted["poses"]), 3)
            brk = poses_tween.create_breakdown(
                self.ctx, self.arm, 1, 9, target_frame=5, bias=0.5, overshoot=0.0, arc_height=0.12, mirror=True, create_derived=True,
            )
            self.assertNotEqual(brk["active_action"], orig.name)
            applied = poses_tween.apply_pose(self.ctx, self.arm, extracted, pose_frame=9, target_frame=20, blend=0.5, create_derived=True)
            self.assertIn("active_action", applied)

    def test_rhythm_editor(self):
        with tempfile.TemporaryDirectory() as tmp:
            stepped = rhythm_editor.quantize_action_drawings(self.ctx, self.arm, step=2, protected=[5, 13], create_derived=True)
            self.assertEqual(stepped["step"], 2)
            self.assertIn(5, stepped["protected"])

            ref_json = os.path.join(tmp, "video.json")
            with open(ref_json, "w", encoding="utf-8") as fh:
                json.dump({"shots": [{"drawings": [{"hold": 3}, {"hold": 1}, {"hold": 2}, {"hold": 4}]}]}, fh)
            remapped = rhythm_editor.apply_ref_video_rhythm(self.ctx, self.arm, ref_json, create_derived=True)
            self.assertTrue(remapped["new_keys"])

            alive = rhythm_editor.convert_dead_holds(self.ctx, self.arm, amplitude=0.03, min_hold_frames=4, create_derived=True)
            self.assertIn("active_action", alive)

    def test_v2_blender_physics_audio_gaze(self):
        with tempfile.TemporaryDirectory() as tmp:
            plan_path = os.path.join(tmp, "squash_plan.json")
            bal = v2_blender.audit_ballistics_blender(self.ctx, target_name=self.arm.name, plan_out=plan_path)
            self.assertIn("alertas", bal)
            self.assertTrue(os.path.isfile(plan_path))

            gaze = v2_blender.audit_gaze_lead(self.ctx, self.arm)
            self.assertIn("alertas", gaze)
            gfix = v2_blender.apply_gaze_lead(self.ctx, self.arm, lead_frames=2, create_derived=True)
            self.assertIn("active_action", gfix)

            spr = v2_blender.bake_secondary_spring(
                self.ctx, self.arm, ["Tail1", "Tail2", "Tail3"], preset="cauda_elastica", loop=True, use_layer=True,
            )
            self.assertIn("preset", spr)

            wav = os.path.join(tmp, "beats.wav")
            _make_wav(wav)
            marked = v2_blender.mark_audio_beats(self.ctx, wav, start_frame=1)
            self.assertGreaterEqual(len(marked["beats"]), 2)
            synced = v2_blender.sync_frames_to_audio(self.ctx, wav, [7, 19], max_shift=3, start_frame=1)
            self.assertEqual(len(synced["snapped"]), 2)

    def test_multi_target_and_visual_guides(self):
        cube = bpy.data.objects.new("Defender", None)
        self.ctx.scene.collection.objects.link(cube)
        cube.animation_data_create()
        for f in range(1, 26):
            cube.location = (0.75, 0.0 if f < 11 else 0.3 * (f - 10), 1.5)
            cube.keyframe_insert("location", frame=f)

        audit = multi_target.audit_multi_target(self.ctx, self.arm.name, cube.name, actor_bone="RightHand")
        self.assertIn("alertas", audit)
        hs = multi_target.apply_sync_hitstop(self.ctx, self.arm.name, cube.name, contact_frame=10, hold_frames=2, create_derived=True)
        self.assertIn("hold_frames", hs)

        sw = multi_target.space_switch_bake(self.ctx, self.arm, "RightHand", 5, 12, new_parent_obj=cube, create_derived=True)
        self.assertIn("max_world_error", sw)

        mask = visual_guides.capture_silhouette_mask(self.ctx, self.arm, frame=10, size=64)
        self.assertEqual(mask.shape, (64, 64))
        svgs = visual_guides.build_scene_svg_guides(self.ctx, self.arm, bone_name="RightHand", before_masks=mask)
        self.assertTrue(svgs and all("<svg" in svg for _title, svg in svgs))

        edited = visual_guides.edit_arc_frame(self.ctx, self.arm, "RightHand", frame=10, world_offset=(0.0, 0.0, 0.15), create_derived=True)
        self.assertIn("active_action", edited)

    def test_ai_pipeline_and_cli_commands(self):
        with tempfile.TemporaryDirectory() as tmp:
            cal_path = os.path.join(tmp, "cal.json")
            out_dir = os.path.join(tmp, "ai_out")
            blend_out = os.path.join(tmp, "candidata.blend")
            cal = calibration.load_calibration(cal_path)
            calibration.record_verdict(cal, "pausa_morta", "bom_ignorar")
            calibration.save_calibration(cal_path, cal)

            res = ai_pipeline.run_ai_pipeline(
                self.ctx,
                target_name=self.arm.name,
                out_dir=out_dir,
                save_blend=blend_out,
                secondary_bones=["Tail1", "Tail2", "Tail3"],
                apply_moving_hold=True,
                apply_gaze=True,
                calibration_path=cal_path,
                max_iterations=2,
            )
            self.assertTrue(os.path.isfile(res["review_html"]))
            self.assertTrue(os.path.isfile(res["summary_json"]))
            self.assertTrue(os.path.isfile(res["blend"]))
            with open(res["review_html"], encoding="utf-8") as fh:
                html_text = fh.read()
            self.assertIn("veredito.json", html_text)
            self.assertIn("criador", html_text.lower())

            code, out = cli.run_cli(["layer-list", "--target", self.arm.name])
            self.assertEqual(code, 0)
            self.assertEqual(out["command"], "layer-list")

            code, out = cli.run_cli(["calibrate-show", "--cal", cal_path])
            self.assertEqual(code, 0)
            self.assertEqual(out["command"], "calibrate-show")

    def test_cli_arc_edit_multi_audit_and_space_switch(self):
        cube = bpy.data.objects.new("DefenderCLI", None)
        self.ctx.scene.collection.objects.link(cube)
        cube.animation_data_create()
        for f in range(1, 26):
            cube.location = (0.75, 0.0 if f < 11 else 0.3 * (f - 10), 1.5)
            cube.keyframe_insert("location", frame=f)

        code, out = cli.run_cli(["arc-edit", "--target", self.arm.name, "--bone", "RightHand", "--frame", "10", "--delta", "0,0,0.1"])
        self.assertEqual(code, 0, out)
        self.assertEqual(out["command"], "arc-edit")
        self.assertGreater(out["modified_curves"], 0)

        code, out = cli.run_cli(["multi-audit", "--target", self.arm.name, "--defender", cube.name])
        self.assertEqual(code, 0, out)
        self.assertEqual(out["command"], "multi-audit")

        code, out = cli.run_cli(["space-switch", "--target", self.arm.name, "--bone", "RightHand", "--parent", cube.name])
        self.assertEqual(code, 0, out)
        self.assertEqual(out["new_parent"], cube.name)
        self.assertEqual(out["window"], [1, 25])

        code, out = cli.run_cli(["multi-hitstop", "--target", self.arm.name, "--defender", cube.name, "--frame", "10", "--duration", "2"])
        self.assertEqual(code, 0, out)

        with tempfile.TemporaryDirectory() as tmp:
            code, out = cli.run_cli(["visual-guides", "--target", self.arm.name, "--out", tmp])
            self.assertEqual(code, 0, out)
            self.assertGreaterEqual(out["count"], 2)

    def test_cli_documented_short_flags_work(self):
        code, out = cli.run_cli(["breakdown", "--target", self.arm.name, "--a", "1", "--b", "9", "--frame", "5"])
        self.assertEqual(code, 0, out)
        code, out = cli.run_cli(["rhythm-step", "--target", self.arm.name, "--step", "2", "--protect", "5,13"])
        self.assertEqual(code, 0, out)
        self.assertIn(5, out["protected"])
        code, out = cli.run_cli(["layer-create", "--target", self.arm.name, "--name", "onda", "--blend", "COMBINE"])
        self.assertEqual(code, 0, out)
        code, out = cli.run_cli(["layer-set", "--target", self.arm.name, "--name", "onda", "--unmute"])
        self.assertEqual(code, 0, out)
        self.assertFalse(out["layer"]["mute"])
        code, out = cli.run_cli(["layer-bake", "--target", self.arm.name, "--out-name", "BakedAlias", "--clear-layers"])
        self.assertEqual(code, 0, out)
        self.assertEqual(out["active_action"], "BakedAlias")

    def test_apply_single_fix_accepts_principles_issue_and_id(self):
        from motion_lens_parts import principles_bridge, principles_cli

        issue = models.Issue(
            kind="sem_antecipacao", category=principles_bridge.CATEGORY_PRINCIPLES, severity="MEDIO",
            bone="RightArm", frame=5, frame_end=10, score=2.5, detail="teste",
            fix_ids=["fix_add_anticipation"],
        )
        src_name = self.arm.animation_data.action.name
        res = fixes.apply_single_fix(self.ctx, issue=issue, fix_id="fix_add_anticipation", create_derived=True)
        self.assertNotEqual(res["active_action"], src_name)
        self.assertIn(src_name, bpy.data.actions)
        self.assertGreater(res["details"]["modified_curves"], 0)

        alert = {
            "tipo": "sem_antecipacao", "nivel": "alerta", "quadro": 5, "ate": 10,
            "parte": "RightArm", "texto": "x", "corrigir": "y", "principio": "antecipacao",
        }
        pr_result = {"quadros": [1, 25], "fps": 25.0, "alertas": [alert], "medidas": {}, "nao_avaliado": {}}
        expected_id = principles_bridge.principles_alerts_to_issues(pr_result)[0].id
        original_measure = principles_cli.measure
        principles_cli.measure = lambda *a, **k: [pr_result]
        try:
            before_name = self.arm.animation_data.action.name
            res2 = fixes.apply_single_fix(self.ctx, issue_id=expected_id, fix_id="fix_add_anticipation", create_derived=True)
        finally:
            principles_cli.measure = original_measure
        self.assertNotEqual(res2["active_action"], before_name)
        self.assertEqual(res2["issue_id"], expected_id)

    def test_quaternion_sign_continuity_in_hermite_and_shift(self):
        from motion_lens_parts.fixes import principles_fixes
        from motion_lens_parts.fixes.action_utils import assign_action_with_slot, get_bone_fcurves

        act = bpy.data.actions.new("QuatSignTest")
        act.use_fake_user = True
        assign_action_with_slot(self.arm, act)
        pb = self.arm.pose.bones["RightArm"]
        pb.rotation_mode = 'QUATERNION'
        for f in range(1, 6):
            pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0) if f <= 2 else (-1.0, 0.0, 0.0, 0.0)
            pb.keyframe_insert("rotation_quaternion", frame=f)
        slot = self.arm.animation_data.action_slot
        curves = sorted(
            get_bone_fcurves(act, "RightArm", prop_filter="rotation_quaternion", slot=slot),
            key=lambda fc: int(fc.array_index),
        )
        w_fc = curves[0]
        vals = principles_fixes._hermite_window_values(curves, w_fc, 1, 3, 1, 5)
        self.assertGreater(vals[1] * vals[3], 0.0)
        shifted = principles_fixes._shift_window_forward(curves, 1, 5, offset_frames=2)
        w_planned = next(p for fc, p in zip(curves, shifted) if int(fc.array_index) == 0)
        self.assertGreater(w_planned[1] * w_planned[5], 0.0)

    def test_visual_guides_receives_before_masks_points_and_sil_frame(self):
        mask_before = np.zeros((96, 96), dtype=bool)
        mask_before[30:60, 40:56] = True
        pts = np.array([[0.0, 0.0, 1.0 + i * 0.01] for i in range(25)])
        guides = visual_guides.build_scene_svg_guides(
            self.ctx, self.arm, bone_name="RightHand",
            before_masks=mask_before, before_points=pts,
            issue_frames=[10], sil_frame=10,
        )
        self.assertEqual(len(guides), 2)
        self.assertIn("q10", guides[0][0])
        self.assertIn("Antes", guides[0][1])
        self.assertIn("Depois", guides[0][1])
        self.assertIn('stroke="#f7524f"', guides[1][1])

        before = {
            "silhouette_mask": mask_before, "silhouette_frame": 10,
            "trajectory_points": pts, "all_active_issues": [],
        }
        after = {
            "silhouette_mask": mask_before, "silhouette_frame": 10,
            "trajectory_points": pts, "trajectory_bone": "RightHand",
            "frames": list(range(1, 26)), "all_active_issues": [{"frame": 10}],
        }
        built = ai_pipeline._build_svg_guides(self.ctx, self.arm, before, after)
        self.assertTrue(any("Antes" in svg for _title, svg in built))

    def test_wave2_synth_export_check_game_pack_and_describe(self):
        with tempfile.TemporaryDirectory() as tmp:
            code, desc = cli.run_cli(["v2-describe"])
            self.assertEqual(code, 0)
            self.assertIn("motion-synth", desc["comandos"])
            self.assertIn("game-pack", desc["comandos"])
            self.assertIn("export-check", desc["comandos"])

            blend_synth = os.path.join(tmp, "hero_jump.blend")
            code, syn = cli.run_cli(["motion-synth", "--target", self.arm.name, "--preset", "jump", "--save-blend", blend_synth])
            self.assertEqual(code, 0)
            self.assertTrue(os.path.isfile(blend_synth))
            self.assertIn("created_action", syn)

            code, chk = cli.run_cli(["export-check", "--target", self.arm.name])
            self.assertEqual(code, 0)
            self.assertIn("alertas", chk)

            pack_path = os.path.join(tmp, "hero.mlpack.json")
            code, pack = cli.run_cli(["game-pack", "--target", self.arm.name, "--out", pack_path])
            self.assertEqual(code, 0)
            self.assertTrue(os.path.isfile(pack_path))
            self.assertTrue(pack["parity"]["ok"])

    def test_recommendations_implemented(self):
        # 1. EBU R95 safe-frame property registered and default False
        self.assertTrue(hasattr(bpy.types.Scene, "motion_lens_overlay_safe_frame"))
        self.assertFalse(self.ctx.scene.motion_lens_overlay_safe_frame)

        # 2. Optimizer with include_principles=True (via CLI auto-fix --include-principles)
        code, opt = cli.run_cli([
            "auto-fix", "--target", self.arm.name, "--max-iter", "4", "--include-principles",
        ])
        self.assertEqual(code, 0)
        self.assertIn("principles_before", opt)
        self.assertIn("principles_after", opt)

        # 3. motion_lens public v2 reexports
        for name in (
            "run_ai_pipeline",
            "analyze_ballistics",
            "solve_spring_chain",
            "detect_wav_beats",
            "load_calibration",
            "build_game_pack",
            "synthesize_action",
            "audit_export_hygiene",
            "build_creator_review_html",
        ):
            self.assertTrue(hasattr(motion_lens, name), f"Reexport ausente: {name}")

        # 4. space-switch --create-constraint creates persistent CHILD_OF
        prop = bpy.data.objects.new("SwordProp", None)
        self.ctx.scene.collection.objects.link(prop)
        prop.location = (0.8, 0.0, 1.5)
        code, sw = cli.run_cli([
            "space-switch", "--target", self.arm.name, "--bone", "RightHand",
            "--new-parent", prop.name, "--start", "4", "--end", "10", "--create-constraint",
        ])
        self.assertEqual(code, 0)
        self.assertEqual(sw.get("created_constraint"), f"ML_ChildOf_{prop.name}")
        self.assertLess(sw.get("max_world_error", 1.0), 1e-2)

        # 5. Bounding-box body_scale fallback for non-humanoid mesh without Head bone
        mesh = bpy.data.meshes.new("GiantBoxMesh")
        h = 3.44  # 2x reference height 1.72m
        verts = [(-0.5, -0.5, 0.0), (0.5, -0.5, 0.0), (0.5, 0.5, 0.0), (-0.5, 0.5, 0.0),
                 (-0.5, -0.5, h), (0.5, -0.5, h), (0.5, 0.5, h), (-0.5, 0.5, h)]
        faces = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        mesh.from_pydata(verts, [], faces)
        box = bpy.data.objects.new("GiantBox", mesh)
        self.ctx.scene.collection.objects.link(box)
        box.animation_data_create()
        for f in range(1, 15):
            t = (f - 1) / 24.0
            box.location = (0.0, 0.0, max(0.0, 2.5 * t - 0.5 * 9.81 * t * t))
            box.keyframe_insert("location", frame=f)
        bal = v2_blender.audit_ballistics_blender(self.ctx, target_name=box.name)
        self.assertAlmostEqual(bal["body_scale"], 2.0, delta=0.1)


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(TestMotionLensV2Blender)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    sys.exit(0 if result.wasSuccessful() else 1)
