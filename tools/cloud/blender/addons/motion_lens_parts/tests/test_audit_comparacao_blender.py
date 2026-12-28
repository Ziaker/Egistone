"""Auditoria da comparação e das imagens: cópias de tempo conhecido, e a folha, o mapa e a página que têm de mostrar a verdade.

    blender --background --factory-startup --python-exit-code 1 --python test_audit_comparacao_blender.py
"""
from __future__ import annotations

import csv
import json
import math
import os
import sys
import tempfile
import tracemalloc
from types import SimpleNamespace
import unittest
from unittest import mock

import blf
import bpy
import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import motion_lens  # noqa: E402
from motion_lens_parts import comparison, dtw, evidence, ghosts, graphs, report, sheets, viewport_overlay  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402


def pixels(path: str) -> np.ndarray:
    image = bpy.data.images.load(path, check_existing=False)
    out = np.empty(len(image.pixels), np.float32)
    image.pixels.foreach_get(out)
    out = out.reshape(image.size[1], image.size[0], 4)
    bpy.data.images.remove(image)
    return out


def key_times(action) -> list[float]:
    return [k.co.x for k in next(fc for fc in iter_action_fcurves(action) if "LeftArm" in fc.data_path).keyframe_points]


class Base(unittest.TestCase):
    def setUp(self):
        fixtures.reset_scene()
        self.folder = tempfile.TemporaryDirectory(prefix="ml_comparacao_")
        self.addCleanup(self.folder.cleanup)
        self.scene = bpy.context.scene
        self.scene.motion_lens_output_dir = self.folder.name
        for name in ("frames", "reference_action", "reference_pose_path"):
            self.scene.property_unset(f"motion_lens_{name}")

    def path(self, name: str) -> str:
        return os.path.join(self.folder.name, name)

    def rig(self, mesh: bool = False, **clean):
        self.arm = fixtures.make_mixamo_rig(with_mesh=mesh)
        self.map = motion_lens.resolve_rig(self.arm)
        return fixtures.make_clean_motion_action(self.arm, self.map, **clean)

    def poses(self, name: str, keys, handles: str = ""):
        """Os dois braços sobem até 1,4 radiano: uma lista de (quadro, valor)."""
        action = bpy.data.actions.new(name)
        self.arm.animation_data.action = action
        for role, side in (("LeftArm", 1.0), ("RightArm", -1.0)):
            pb = self.arm.pose.bones[self.map.bone_for(role)]
            for frame, value in keys:
                pb.rotation_euler = (value * side * 0.3, 0.0, value * side)
                pb.keyframe_insert("rotation_euler", frame=frame)
        if handles:
            for fc in iter_action_fcurves(action):
                for k in fc.keyframe_points:
                    k.handle_left_type = k.handle_right_type = handles
        return action


class Retiming(Base):
    def retimed(self, current, reference):
        self.arm.animation_data.action = current
        return bpy.data.actions[motion_lens.retarget_timing_from_reference(reference_action=reference)["action"]]

    def test_retimed_keys_land_on_the_reference_ones(self):
        self.rig()
        for name, now, then in (
            ("meio", ((1, 0), (17, 1.4), (33, 0)), ((1, 0), (9, 1.4), (33, 0))),
            ("espera", ((1, 0), (25, 0), (30, 1.4), (41, 1.4)), ((1, 0), (6, 0), (11, 1.4), (41, 1.4))),
        ):
            with self.subTest(name):
                found = key_times(self.retimed(self.poses("Atual", now), self.poses("Ref", then)))
                np.testing.assert_allclose(found, [frame for frame, _ in then], atol=0.4)

    def test_time_warped_copy_gets_the_known_map(self):
        clean = self.rig()
        self.arm.animation_data.action = fixtures.make_time_warped_copy(clean, "Warp")
        x = np.arange(33) / 32.0
        found = motion_lens.compare_with_dtw(reference_action=clean)
        self.assertLess(np.abs(np.array(found["timing_offset_frames"]) - (x ** (1.0 / 1.85) - x) * 32.0).max(), 0.3)
        self.assertLess(found["mean_spatial_error"], 0.0005)

    def test_free_handles_stretch_with_their_segment(self):
        self.rig()
        reference = self.poses("Ref", ((1, 0), (9, 1.4), (33, 0)), "FREE")
        done = self.retimed(self.poses("Atual", ((1, 0), (17, 1.4), (33, 0)), "FREE"), reference)
        for a, b in zip(iter_action_fcurves(reference), iter_action_fcurves(done)):
            for frame in range(1, 34, 2):
                self.assertAlmostEqual(a.evaluate(frame), b.evaluate(frame), delta=0.03, msg=(a.data_path, frame))

    def test_keys_outside_the_manual_range_stay(self):
        clean = self.rig()
        warp = fixtures.make_time_warped_copy(clean, "Warp")
        warp.use_frame_range, warp.frame_start, warp.frame_end = True, 9, 25
        before, after = key_times(warp), key_times(self.retimed(warp, clean))
        self.assertEqual(len(after), len(before))
        for a, b in zip(before, after):
            if not 9.0 < a < 25.0:
                self.assertAlmostEqual(a, b, places=3)

    def test_long_series_fit_in_memory(self):
        series = np.random.default_rng(1).random((600, 48))
        tracemalloc.start()
        self.addCleanup(tracemalloc.stop)
        dtw.compute_dtw_alignment(series, series)
        self.assertLess(tracemalloc.get_traced_memory()[1], 40e6)


class Comparing(Base):
    def test_channel_only_one_action_has_does_not_leak(self):
        first = self.rig()
        second = first.copy()
        for bag in second.layers[0].strips[0].channelbags:
            for fc in [fc for fc in bag.fcurves if self.map.bone_for("LeftArm") in fc.data_path]:
                bag.fcurves.remove(fc)
        self.arm.animation_data.action = second
        hand = []
        for a, b, posed in ((first, second, 0.9), (second, first, 0.0)):       # e a pose que estava no rig também não conta
            self.arm.pose.bones[self.map.bone_for("LeftArm")].rotation_euler = (0.0, 0.0, posed)
            hand.append(comparison.compare_actions_data(None, a, b, align_mode="LINEAR")["bones"]["LeftHand"]["position"])
        np.testing.assert_allclose(*hand, atol=1e-5)
        self.arm.animation_data.action = first
        one = motion_lens.compare_with_dtw(reference_action=second)["mean_linear_error"]
        two = motion_lens.compare_with_dtw(reference_action=first, current_action=second)["mean_linear_error"]
        self.assertAlmostEqual(one, two, places=3)

    def test_reference_with_a_camera_slot_first_uses_the_rig_slot(self):
        clean = self.rig()
        both = bpy.data.actions.new("CenaInteira")
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        self.scene.collection.objects.link(cam)
        cam.animation_data_create().action = both
        for frame in (1, 100):
            cam.keyframe_insert("location", frame=frame)
        self.arm.animation_data.action = both
        self.arm.animation_data.action_slot = both.slots.new('OBJECT', "OutroRig")
        pb = self.arm.pose.bones[self.map.bone_for("LeftArm")]
        for frame in (1, 20):
            pb.keyframe_insert("rotation_euler", frame=frame)
        self.arm.animation_data.action = clean
        self.assertEqual(motion_lens.compare_with_dtw(reference_action=both)["reference_frames"][-1], 20)


class ExternalPose(Base):
    def setUp(self):
        super().setUp()
        self.clean = self.rig()
        self.frames, self.track = dtw.sample_action_numpy(bpy.context, self.arm, self.clean, self.map.legacy_roles_dict())

    def write_csv(self, encoding: str = "utf-8", lost=()) -> str:
        with open(self.path("pose.csv"), "w", newline="", encoding=encoding) as handle:
            rows = csv.writer(handle)
            rows.writerow(["frame", "bone", "x", "y", "z"])
            for i, frame in enumerate(self.frames):
                rows.writerows([frame, role, *(("", "", "") if role == "LeftHand" and frame in lost else at[i])] for role, at in self.track.items())
        return self.path("pose.csv")

    def test_facing_of_the_video_does_not_matter(self):
        path = self.write_csv()
        for angle in (45, 180):
            self.arm.rotation_euler.z = math.radians(angle)
            self.assertLess(motion_lens.compare_with_dtw(pose_path=path)["mean_spatial_error"], 0.001)

    def test_lost_joint_is_bridged_and_bom_is_read(self):
        found = motion_lens.compare_with_dtw(pose_path=self.write_csv("utf-8-sig", lost=range(10, 16)))
        self.assertLess(max(found["bones"]["LeftHand"]["dtw_error"]), 0.06)

    def test_frame_without_anybody_is_bridged(self):
        marks = [[{"x": 0.1 * k, "y": -float(i), "z": 0.0} for k in range(33)] for i in range(5)]
        marks[0] = marks[2] = []
        with open(self.path("mp.json"), "w", encoding="utf-8") as handle:
            json.dump({"landmarks_per_frame": [{"landmarks": item} for item in marks]}, handle)
        frames, track, _ = dtw.load_external_pose_track(self.path("mp.json"))
        self.assertEqual(frames, [1, 2, 3, 4, 5])
        np.testing.assert_allclose(track["Head"][:, 2], [1.0, 1.0, 2.0, 3.0, 4.0])

    def test_what_was_asked_is_what_is_compared(self):
        """Arquivo que não existe não vira outra referência em silêncio, e a Action pedida vence o campo da cena."""
        warp = fixtures.make_time_warped_copy(self.clean, "Warp")
        with self.assertRaises(FileNotFoundError):
            motion_lens.compare_with_dtw(reference_action=warp, pose_path=self.path("sumiu.json"))
        self.scene.motion_lens_reference_pose_path = self.write_csv()
        self.assertEqual(motion_lens.compare_with_dtw(reference_action=warp)["reference"], "Warp")
        self.assertEqual(motion_lens.compare_with_dtw()["reference"], "pose.csv")


class Images(Base):
    def test_overlay_draws_the_frames_it_writes(self):
        clean = self.rig()
        self.arm.animation_data.action = warp = fixtures.make_time_warped_copy(clean, "Warp")
        a, b = (pixels(comparison.render_reference_overlay_sheet(None, clean, frames=frames, output_path=self.path(f"{frames[0]}.png")))
                for frames in ([10, 11, 12], [1, 17, 33]))
        self.assertGreater(int((np.abs(a - b)[30:256].max(-1) > 0.1).sum()), 100)
        # Mesmo movimento em outro ritmo: alinhado, o esqueleto atual (vermelho) cobre o da referência (ciano)
        cyan = [int((image[..., 2] > 0.8)[:, :].sum() - (image.min(-1) > 0.8).sum()) for image in (a, b)]
        self.assertLess(max(cyan), 200, warp.name)

    def test_heatmap_of_equal_actions_is_not_red(self):
        clean = self.rig()
        path = comparison.render_pose_diff_heatmap(None, clean, clean.copy(), output_path=self.path("mapa.png"))
        image = pixels(path)
        self.assertEqual(int(((image[..., 0] > 0.5) & (image[..., 2] < 0.5)).sum()), 0)
        with open(self.path("mapa.json"), encoding="utf-8") as handle:
            self.assertGreaterEqual(json.load(handle)["color_scale"]["red"], 0.01)

    def test_sheets_use_frames_the_action_has(self):
        self.rig(True, name="Longe", frame_start=101, frame_end=140)
        self.scene.frame_end = 250
        image = pixels(sheets.render_skeleton_sheet())
        cell = image.shape[0] // 3
        drawn = image[2 * cell + 40:, ..., :3].max(-1) > 0.1
        self.assertGreater(int((drawn[:, :cell] ^ drawn[:, 4 * cell:5 * cell]).sum()), 100)

        fixtures.reset_scene()
        self.rig(True, name="Vinte", frame_start=1, frame_end=20)
        self.scene.motion_lens_frames = ""
        with mock.patch.object(report, "render_skeleton_sheet", wraps=report.render_skeleton_sheet) as sheet:
            report.build_html_report(include_renders=False)
        self.assertEqual(sheet.call_args.kwargs["frames"][-1], 20)

    def test_ghosts_follow_the_action_far_from_the_field(self):
        self.rig(True, name="Longe", frame_start=101, frame_end=133)
        self.scene.frame_start, self.scene.frame_end = 101, 133
        self.assertGreater(ghosts.create_ghosts(), 5)

    def test_silhouette_needs_no_world(self):
        self.rig(True)
        world, self.scene.world = self.scene.world, None
        self.addCleanup(setattr, self.scene, "world", world)
        dark = float((pixels(sheets.render_contact_sheet(frames=[1, 9], silhouette=True))[..., 0] < 0.5).mean())
        self.assertTrue(0.03 < dark < 0.3, dark)

    def test_scene_render_options_do_not_reach_the_sheet(self):
        self.rig(True)
        render = self.scene.render
        plain = pixels(sheets.render_contact_sheet(frames=[1, 9]))
        editor = self.scene.sequence_editor_create()
        strip = editor.strips.new_effect("cor", "COLOR", 1, 1, length=100)
        self.addCleanup(self.scene.sequence_editor_clear)
        for name, value in (("use_sequencer", True), ("use_multiview", True), ("use_border", True), ("use_crop_to_border", True),
                            ("border_max_x", 0.5), ("pixel_aspect_x", 2.0)):
            self.addCleanup(setattr, render, name, getattr(render, name))
            setattr(render, name, value)
        np.testing.assert_allclose(pixels(sheets.render_contact_sheet(frames=[1, 9])), plain, atol=0.02)
        self.assertEqual((render.use_sequencer, render.use_multiview, render.use_border, render.pixel_aspect_x), (True, True, True, 2.0), strip.name)

    def test_color_strip_of_another_rig_stays_out(self):
        self.rig(True)
        last = motion_lens.analyze_motion(use_cache=False)
        last.color_analysis = {"has_animated_color": True, "color_strip_srgb": [(1, 0, 0), (0, 1, 0)]}
        self.assertEqual(pixels(sheets.render_contact_sheet(frames=[1])).shape[0], 768 + 34)
        last.armature = "OutroRig"
        self.assertEqual(pixels(sheets.render_contact_sheet(frames=[1])).shape[0], 768)

    def test_graph_axes_tell_marks_apart_and_name_the_energy_lines(self):
        self.rig()
        self.arm.scale = (0.05,) * 3
        texts = []
        with mock.patch.object(graphs, "np_draw_text", side_effect=lambda _c, x, y, text, *_a: texts.append((x, text))):
            graphs.render_graphs()
        marks = [text for x, text in texts if x == 92]
        for i in range(0, len(marks), 6):
            self.assertEqual(len(set(marks[i:i + 6])), 6, marks[i:i + 6])
        self.assertLessEqual({"LINEAR", "ANGULAR"}, {text for _x, text in texts})

    def test_dashboard_shows_names_as_text(self):
        """Nenhum nome entra como marcação, nem no bloco de dados nem no que o script monta."""
        action = self.rig()
        action.name, self.arm.name = "Golpe<v2>", "Mago<b>"
        with open(report.build_html_report(include_renders=False), encoding="utf-8") as handle:
            page = handle.read()
        self.assertNotIn("Golpe<v2>", page)
        self.assertNotIn("Mago<b>", page)
        self.assertIn("Golpe\\u003cv2>", page)
        for raw in ("${v}</strong>", "${it.bone}<", "${it.detail}<", "${iss.detail}\"", "${foot}<", "</span>${b}`", ".toFixed(2)}</text>"):
            self.assertNotIn(raw, page)

    def test_hud_click_goes_to_the_nearest_alert(self):
        x, y, width, _ = viewport_overlay.HUD_GRAPH_RECT
        for alerts in ((12, 10), (11, 12), (12, 13, 14, 10)):
            fake = SimpleNamespace(frames=list(range(1, 42)), issues=[SimpleNamespace(frame=f) for f in alerts])
            with mock.patch.object(viewport_overlay, "get_last_analysis", return_value=fake):
                for i, frame in enumerate(alerts):
                    self.assertEqual(viewport_overlay.hud_frame_from_mouse(x + width * (frame - 1) / 40.0, y + 4), (frame, i))
                self.assertEqual(viewport_overlay.hud_frame_from_mouse(x + width, y + 4), (41, None))


class Evidence(Base):
    def takes(self, *names) -> str:
        with open(os.path.join(_HERE, "dados", "giro_jogo.json"), encoding="utf-8") as handle:
            data = list(json.load(handle).values())
        with open(self.path("trilhas.json"), "w", encoding="utf-8") as handle:
            json.dump(dict(zip(names, data)), handle)
        return self.path("trilhas.json")

    def test_names_that_differ_only_in_case_keep_both_files(self):
        code, out = run_cli(["evidence", "--json", self.takes("Carta_1", "carta_1"), "--what", "folha", "--out", self.path("ev")])
        self.assertEqual((code, len(os.listdir(self.path("ev")))), (0, len(out["arquivos"]["folha"])))

    def test_path_legend_fits_in_one_column(self):
        seen, save = [], evidence.Canvas.save

        def look(canvas, path):
            for text, x, _y, size, _color, _align in canvas.texts:
                blf.size(0, size)
                seen.append((x + blf.dimensions(0, text)[0] <= canvas.px.shape[1], text))
            return save(canvas, path)

        with mock.patch.object(evidence.Canvas, "save", look):
            run_cli(["evidence", "--json", self.takes("Carta_1"), "--what", "caminho", "--out", self.path("ev")])
        self.assertTrue(seen)
        self.assertEqual([text for fits, text in seen if not fits], [])

    def test_curve_axis_writes_the_value_of_each_mark(self):
        texts = []
        t = np.arange(10) / 60.0
        series = {"t": t, "velocidade": t * 60.0, "direcao": t * 0.0, "giro": t, "esticao": t * 0.0 + 1.0, "curvatura": t * 0.02}
        with mock.patch.object(evidence, "curves_of", return_value=series), \
                mock.patch.object(evidence.Canvas, "text", lambda _self, value, x, y, size=18, color=None, align="left": texts.append((value, align))):
            evidence.render_curves([("t", [SimpleNamespace(source=SimpleNamespace(name="A"))])], self.path("curvas.png"))
        marks = [value for value, align in texts if align == "right"]
        self.assertEqual(marks[:5], ["0.0", "2.5", "5.0", "7.5", "10.0"])
        self.assertEqual(marks[-4:], ["0.000", "0.001", "0.002", "0.003"])


if __name__ == "__main__":
    motion_lens.register()
    outcome = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(0 if outcome.wasSuccessful() else 1)
