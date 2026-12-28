"""Um teste para cada erro achado na revisão da 1.1: medição, alvo certo, baseline, comandos e importação."""
from __future__ import annotations

from dataclasses import replace
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import blf  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402

import motion_lens  # noqa: E402
from motion_lens_parts.analysis import analyze_motion  # noqa: E402
from motion_lens_parts.analyzers.prop_motion import _valleys  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.comparison import compare_baseline, save_baseline  # noqa: E402
from motion_lens_parts.evidence import _mp4_is_complete, file_part, short_list  # noqa: E402
from motion_lens_parts.fixes import apply_single_fix  # noqa: E402
from motion_lens_parts.fixes.optimizer import run_closed_loop_optimizer  # noqa: E402
from motion_lens_parts.gesture_import import import_gesture  # noqa: E402
from motion_lens_parts.models import NOT_EVALUATED  # noqa: E402
from motion_lens_parts.prop_analysis import analyze_track, analyze_tracks  # noqa: E402
from motion_lens_parts.prop_selftest import synthetic_track  # noqa: E402
from motion_lens_parts.prop_source import sample_track  # noqa: E402
from motion_lens_parts.report import build_html_report  # noqa: E402
from motion_lens_parts.rig_resolver import resolve_rig  # noqa: E402
from motion_lens_parts.scoring import compute_scores  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.trajectory import decompose, load_gesture_tracks, rotation_steps, track_to_rows  # noqa: E402
from motion_lens_parts.viewport_overlay import pillar_lines  # noqa: E402


DATA = os.path.join(_HERE, "dados", "gesto_giro.json")


def kinds(result) -> list[str]:
    return [item.kind for item in result["all_issues"]]


def slide_keys(obj, last: int = 31, length: float = 3.0) -> None:
    for frame in range(1, last + 1):
        u = (frame - 1) / (last - 1)
        obj.location = (length * u * u * (3.0 - 2.0 * u), 0.0, math.sin(math.pi * u))
        obj.keyframe_insert("location", frame=frame)


def box(name: str, dims, collection=None):
    mesh = bpy.data.meshes.new(name)
    x, y, z = (0.5 * d for d in dims)
    mesh.from_pydata([(a * x, b * y, c * z) for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)], [], [])
    obj = bpy.data.objects.new(name, mesh)
    (collection or bpy.context.scene.collection).objects.link(obj)
    return obj


class MeasurementTests(unittest.TestCase):
    def test_a1_final_pose_is_checked_even_without_landing(self):
        track = synthetic_track()
        cut = replace(track, t=track.t[:40], pos=track.pos[:40], matrix=track.matrix[:40], body=track.body[:40],
                      bend=track.bend[:40], finger=track.finger[:40])
        far = {"final_pose": {"pos": (cut.pos[-1] + 5.0).tolist()}}
        for item in (track, cut):
            result = analyze_track(item, far)
            self.assertIn("fora_do_slot", kinds(result))
            self.assertTrue(result["contract"]["violations"])
        good = {"final_pose": {"pos": track.pos[-1].tolist(), "base": track.matrix[-1].T.ravel().tolist()}}
        self.assertEqual(analyze_track(track, good)["contract"]["violations"], [])

    def test_a2_mirrored_matrix_does_not_fake_spin(self):
        track = synthetic_track()
        plain = analyze_track(track)["spin"]
        mirrored = replace(track, matrix=track.matrix * np.array((-1.0, 1.0, 1.0)))
        steps = np.linalg.norm(rotation_steps(decompose(mirrored.matrix)[0]), axis=1)
        self.assertLess(steps.max(), np.linalg.norm(rotation_steps(decompose(track.matrix)[0]), axis=1).max() + 0.01)
        result = analyze_track(mirrored)
        self.assertIn("matriz_espelhada", kinds(result))
        self.assertEqual(result["spin"]["status"], plain["status"])

    def test_a3_slow_recordings_carry_a_warning(self):
        for rate, expected in ((24.0, True), (30.0, True), (60.0, False), (120.0, False)):
            self.assertEqual(bool(analyze_track(synthetic_track(rate=rate))["coverage"]["avisos"]), expected, rate)

    def test_a4_reason_for_not_evaluating(self):
        track = synthetic_track()
        n = len(track.t)
        toward = replace(track, pos=np.column_stack((np.zeros(n), np.zeros(n), np.linspace(0.0, 6.0, n))),
                         matrix=np.repeat(np.eye(3)[None], n, axis=0), body=np.ones((n, 2)), bend=None, finger=None, release=None)
        # Direto para a câmera nada anda na tela: não há voo a julgar, e só a higiene não faz uma nota. Mas ela não está parada
        blind = analyze_track(toward)
        self.assertIsNone(blind["overall_score"])
        self.assertIn("na tela", blind["coverage"]["nao_avaliado"]["screen_reading"])
        self.assertIn("rig_hygiene", blind["coverage"]["avaliado"])
        self.assertIsNotNone(analyze_track(replace(toward, camera=None))["overall_score"])      # em metros, o mesmo voo tem nota
        few = replace(track, t=track.t[:3], pos=track.pos[:3], matrix=track.matrix[:3], body=track.body[:3], bend=None, finger=None, release=None)
        self.assertIn("curta", " ".join(analyze_track(few)["coverage"]["nao_avaliado"].values()))

    def test_a5_constant_proportion_is_not_a_cut_settle(self):
        track = synthetic_track()
        wide = replace(track, body=np.ones_like(track.body), matrix=track.matrix * np.array((1.5, 1.0, 1.0)))
        self.assertNotIn("assentamento_cortado", kinds(analyze_track(wide)))
        body = track.body.copy()
        body[-12:, 1] = 1.12
        self.assertIn("assentamento_cortado", kinds(analyze_track(replace(track, body=body))))

    def test_a6_last_sample_of_the_source_counts(self):
        track = synthetic_track(rate=144.0)
        pos = track.pos.copy()
        pos[-1] += 0.5
        result = analyze_track(replace(track, pos=pos), {"final_pose": {"pos": track.pos[-1].tolist()}})
        self.assertGreater(result["landing"]["erro_posicao_mm"], 500.0)

    def test_a7_groups_follow_the_size_of_the_piece(self):
        tracks = {}
        for slot, x in enumerate((335.0, 540.0, 745.0)):
            for force, speed in enumerate((600.0, 2600.0)):
                name = f"t_{force}_{slot}"
                tracks[name] = replace(synthetic_track(slot=(x, 900.0), speed=speed), camera=None, name=name)
        self.assertEqual(len(analyze_tracks(tracks)["influence"]["grupos"]), 3)

    def test_a8_one_pause_is_reported_once(self):
        values = np.array([10.0, 10.0, 8.0, 1.0, 1.0, 1.0, 1.2, 1.0, 8.0, 10.0, 10.0])
        self.assertEqual(len(_valleys(values, 0.4, np.full(len(values), 0.5))), 1)

    def test_a9_nan_in_any_channel_is_refused(self):
        track = synthetic_track()
        for field in ("bend", "finger"):
            bad = getattr(track, field).copy()
            bad[4] = np.nan
            with self.assertRaises(ValueError):
                analyze_track(replace(track, **{field: bad}))

    def test_a10_height_without_camera(self):
        rows = track_to_rows(load_gesture_tracks(DATA)["Giro_calmo_1"])
        for row in rows:
            row.pop("px", None)
        with_camera = analyze_track(load_gesture_tracks(DATA)["Giro_calmo_1"])["phases"]
        without = analyze_track(load_gesture_tracks({"x": rows})["x"])["phases"]
        self.assertEqual(set(with_camera), set(without))


class CharacterTests(unittest.TestCase):
    def setUp(self):
        fixtures.reset_scene()
        self.tmp = tempfile.mkdtemp(prefix="ml_rev_")
        self.rig = fixtures.make_mixamo_rig(with_mesh=True)
        fixtures.make_clean_motion_action(self.rig, resolve_rig(self.rig), name="Limpa")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _card(self):
        card = box("Carta", (1.0, 1.4, 0.0))
        slide_keys(card)
        bpy.context.view_layer.objects.active = card
        return card

    def test_b1_b2_baseline_uses_the_named_armature(self):
        self._card()
        path = os.path.join(self.tmp, "base.json")
        self.assertEqual(run_cli(["save-baseline", "--armature", self.rig.name, "--out", path])[0], 0)
        with open(path, encoding="utf-8") as handle:
            saved = json.load(handle)
        self.assertEqual(saved["target"], self.rig.name)
        self.assertTrue(saved["peak_speed"])
        code, out = run_cli(["audit", "--armature", self.rig.name, "--baseline", path, "--out", self.tmp])
        self.assertEqual(code, 0, out)

    def test_b3_other_target_is_reported(self):
        path = os.path.join(self.tmp, "base.json")
        save_baseline(bpy.context, path, self.rig.name)
        self._card()
        self.assertTrue(any("Alvo diferente" in text for text in compare_baseline(bpy.context, path)["regressions"]))

    def test_b4_contract_alone_is_not_a_score(self):
        missing = ("timing", "arcs_overlap", "contacts_weight", "rig_hygiene")
        overall, scores = compute_scores([], 24, "CUSTOM", has_active_contract=True, unavailable=missing)
        self.assertIsNone(overall)
        self.assertEqual(scores["contract"].score, 100.0)

    def test_b5_baseline_of_1_0_still_compares(self):
        path = os.path.join(self.tmp, "base.json")
        save_baseline(bpy.context, path, self.rig.name)
        with open(path, encoding="utf-8") as handle:
            old = json.load(handle)
        result = analyze_motion(bpy.context, self.rig.name)
        old["schema"], old["overall_score"] = 3, compute_scores(result.all_issues, len(result.frames), result.profile)[0]
        old.pop("target")
        with open(path, "w", encoding="utf-8") as handle:
            json.dump(old, handle)
        self.assertEqual(compare_baseline(bpy.context, path, armature_name=self.rig.name)["regressions"], [])

    def test_b6_b7_corrections_never_switch_to_another_rig(self):
        self._card()
        action = self.rig.animation_data.action
        for call in (run_closed_loop_optimizer, apply_single_fix):
            with self.assertRaises(RuntimeError) as caught:
                call(bpy.context)
            self.assertIn("Carta", str(caught.exception))
        self.assertIs(self.rig.animation_data.action, action)
        self.assertEqual(run_cli(["auto-fix", "--armature", self.rig.name, "--max-iter", "1"])[0], 0)

    def test_b8_pillar_line_fits(self):
        track_scores = analyze_track(synthetic_track())["category_scores"].values()
        blf.size(0, 11)
        lines = pillar_lines(track_scores, "Alertas: 12  ·  ΔE 0.123", 402.0, lambda value: blf.dimensions(0, value)[0])
        self.assertLessEqual(len(lines), 2)
        self.assertLessEqual(max(blf.dimensions(0, line)[0] for line in lines), 402.0)
        self.assertIn("Alertas: 12", lines[-1])

    def test_b9_report_with_two_rigs(self):
        other = fixtures.make_ue_mannequin_rig()
        self.assertIsNot(other, self.rig)
        mesh = next(o for o in bpy.context.scene.objects if o.type == 'MESH' and any(m.type == 'ARMATURE' for m in o.modifiers))
        bpy.context.view_layer.objects.active = mesh
        bpy.context.scene.motion_lens_output_dir = self.tmp
        self.assertTrue(os.path.isfile(build_html_report(bpy.context, include_renders=False)))


class ToolTests(unittest.TestCase):
    def setUp(self):
        fixtures.reset_scene()
        self.tmp = tempfile.mkdtemp(prefix="ml_rev_")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_c1_c7_any_failure_leaves_code_3(self):
        broken = os.path.join(self.tmp, "ruim.json")
        with open(broken, "w", encoding="utf-8") as handle:
            json.dump({"x": [1, 2, 3, 4]}, handle)
        for args in (["prop-audit", "--json", broken], ["prop-audit", "--json", DATA, "--contract", '{"phases": [1]}'],
                     ["prop-audit", "--nao-existe"], ["comando-inventado"]):
            code, out = run_cli(args)
            self.assertEqual(code, 3, args)
            self.assertTrue(out["error"])
        cli = os.path.join(os.path.dirname(_HERE), "cli.py")
        done = subprocess.run([bpy.app.binary_path, "--background", "--factory-startup", "--python", cli, "--", "prop-audit", "--json", broken],
                              capture_output=True, check=False)
        self.assertEqual(done.returncode, 3)

    def test_c2_hidden_or_foreign_objects_are_refused(self):
        obj = box("Carta", (1.0, 1.4, 0.0))
        slide_keys(obj)
        obj.hide_viewport = True
        self.assertEqual(run_cli(["prop-audit", "--object", "Carta"])[0], 3)
        obj.hide_viewport = False
        self.assertEqual(run_cli(["prop-audit", "--object", "Carta"])[0], 0)
        away = box("Longe", (1.0, 1.4, 0.0), bpy.data.scenes.new("Outra").collection)
        slide_keys(away)
        self.assertEqual(run_cli(["prop-audit", "--object", "Longe"])[0], 3)

    def test_c3_range_covers_parents_nla_and_constraints(self):
        def last_time(obj):
            return float(sample_track(bpy.context, obj).t[-1]) * bpy.context.scene.render.fps
        card, parent = box("Carta", (1.0, 1.4, 0.0)), bpy.data.objects.new("Pai", None)
        bpy.context.scene.collection.objects.link(parent)
        slide_keys(card, 11)
        slide_keys(parent, 41)
        card.parent = parent
        self.assertAlmostEqual(last_time(card), 40.0, delta=0.2)
        strip_owner = box("Faixa", (1.0, 1.4, 0.0))
        slide_keys(strip_owner, 21)
        action = strip_owner.animation_data.action
        strip_owner.animation_data.action = None
        strip_owner.animation_data.nla_tracks.new().strips.new("a", 1, action)
        self.assertAlmostEqual(last_time(strip_owner), 20.0, delta=0.2)
        follower = box("Segue", (1.0, 1.4, 0.0))
        follower.constraints.new('COPY_LOCATION').target = parent
        self.assertAlmostEqual(last_time(follower), 40.0, delta=0.2)

    def test_c4_moving_camera_is_declared(self):
        card = box("Carta", (1.0, 1.4, 0.0))
        slide_keys(card)
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        bpy.context.scene.collection.objects.link(cam)
        bpy.context.scene.camera = cam
        cam.location = (0.0, 0.0, 12.0)
        self.assertIsNotNone(sample_track(bpy.context, card).camera)
        for frame, x in ((1, 0.0), (31, 4.0)):
            cam.location.x = x
            cam.keyframe_insert("location", frame=frame)
        result = analyze_track(sample_track(bpy.context, card))
        self.assertEqual(result["screen"]["status"], NOT_EVALUATED)
        self.assertIn("camera se move", result["screen"]["motivo"])

    def test_c5_size_uses_scale_and_upright_axes(self):
        card = box("Carta", (1.0, 1.4, 0.0))
        card.scale = (2.0, 3.0, 1.0)
        slide_keys(card)
        self.assertTrue(np.allclose(sample_track(bpy.context, card).size, (2.0, 4.2), atol=1e-4))
        for name, dims in (("XZ", (1.0, 0.0, 1.4)), ("YZ", (0.0, 1.0, 1.4))):
            up = box(name, dims)
            slide_keys(up)
            track = sample_track(bpy.context, up)
            self.assertTrue(np.allclose(track.size, (1.0, 1.4), atol=1e-4), name)
            self.assertGreater(float(np.linalg.det(track.matrix[0])), 0.0)

    def test_c6_release_and_size_work_with_json(self):
        track = load_gesture_tracks(DATA)["Giro_rapido_1"]
        moved = analyze_track(track, {"release": track.release + 5})
        self.assertNotEqual(moved["release_frame"], analyze_track(track)["release_frame"])
        self.assertIsNone(moved["category_scores"]["contract"].score)
        twice = analyze_track(track, {"piece_size": [2.0 * v for v in track.size]})
        self.assertLess(twice["screen"]["passo_maximo_larguras"], 0.6 * analyze_track(track)["screen"]["passo_maximo_larguras"])
        with self.assertRaises(ValueError):
            analyze_track(track, {"release": 9999})

    def test_c8_release_at_time_zero(self):
        track = load_gesture_tracks(DATA)["Giro_rapido_1"]
        shifted = replace(track, t=track.t - track.t[track.release])
        one = import_gesture(bpy.context, {"a": track})["release_frame"]
        two = import_gesture(bpy.context, {"b": shifted})["release_frame"]
        self.assertEqual(one, two)
        self.assertEqual(analyze_track(track)["overall_score"], analyze_track(shifted)["overall_score"])

    def test_c9_refused_import_leaves_nothing(self):
        good = load_gesture_tracks(DATA)["Giro_rapido_1"]
        bad = replace(good, matrix=good.matrix * np.array((-1.0, 1.0, 1.0)))
        before = [len(getattr(bpy.data, kind)) for kind in ("scenes", "objects", "meshes", "actions", "collections", "cameras")]
        with self.assertRaises(ValueError):
            import_gesture(bpy.context, {"boa": good, "ruim": bad})
        self.assertEqual(before, [len(getattr(bpy.data, kind)) for kind in ("scenes", "objects", "meshes", "actions", "collections", "cameras")])

    def test_c11_cut_video_is_noticed(self):
        path = os.path.join(self.tmp, "corte.mp4")
        with open(path, "wb") as handle:
            handle.write((24).to_bytes(4, "big") + b"ftyp" + bytes(16) + (0).to_bytes(4, "big") + b"mdat" + bytes(5000))
        self.assertFalse(_mp4_is_complete(path))
        self.assertFalse(_mp4_is_complete(os.path.join(self.tmp, "nao_existe.mp4")))
        self.assertEqual(short_list(["giro", "passo_na_tela", "giro", "velocidade"], 26), "giro, passo na tela +1")

    def test_c10_names_become_safe_files(self):
        self.assertEqual(file_part("Giro_rapido_1"), "Giro_rapido_1")
        names = [file_part(name) for name in ("a/b", "a:b", "a?b")]
        self.assertEqual(len(set(names)), 3)
        self.assertFalse(set("".join(names)) & set('\\/:*?"<>|'))


if __name__ == "__main__":
    if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
        motion_lens.register()
    suite = unittest.defaultTestLoader.loadTestsFromModule(sys.modules["__main__"])
    sys.exit(0 if unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful() else 1)
