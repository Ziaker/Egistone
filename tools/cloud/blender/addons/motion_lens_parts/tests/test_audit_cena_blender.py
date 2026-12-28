"""Leitura da cena, ida e volta com a gravação e comandos do objeto lançado: os defeitos que a auditoria da 1.3 achou.

blender --background --factory-startup --python-exit-code 1 --python test_audit_cena_blender.py [-- Classe.teste ...]
"""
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
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.tests.test_color_audit import _make_synth_plane  # noqa: E402
from motion_lens_parts.tests.test_throw_blender import DATA, add, card_mesh, clean, game_camera, key, key_pose, throw_scene  # noqa: E402
from motion_lens_parts.throw import synth  # noqa: E402
from motion_lens_parts.throw.blender_io import track_from_object  # noqa: E402
from motion_lens_parts.throw.track import save_tracks  # noqa: E402


def curves(ob):
    return iter_action_fcurves(ob.animation_data.action, ob.animation_data.action_slot)


def interval(ob) -> tuple[int, int]:
    track = track_from_object(bpy.context, ob)
    first = track.meta["quadro_inicial"]
    return first, first + len(track) - 1


class SceneCase(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
            motion_lens.register()

    def setUp(self):
        clean()
        self.folder = tempfile.mkdtemp(prefix="ml_cena_")
        self.addCleanup(shutil.rmtree, self.folder, ignore_errors=True)

    def file(self, name: str) -> str:
        return os.path.join(self.folder, name)

    def cli(self, *args, code: int = 0) -> dict:
        got, out = run_cli(list(args))
        self.assertEqual(got, code, (args, out.get("error"), out.get("contract_violations"), out.get("regressions")))
        return out

    def take(self, *args) -> dict:
        """A única trilha de um prop-audit."""
        result, = self.cli("prop-audit", *args)["takes"].values()
        return result

    def thrown(self, name: str = "Placa", shift: float = 0.0, action=None):
        """Carta com uma chave por quadro no caminho do arremesso; `shift` a faz pular de lado no meio do voo."""
        track, frames, poses = throw_scene()
        poses[track.cut + 4:, 0, 3] += shift
        ob = add(name, card_mesh())
        ob.rotation_mode = 'QUATERNION'
        if action is not None:
            data = ob.animation_data_create()
            data.action = action
            data.action_slot = action.slots.new('OBJECT', name)
        key_pose(ob, "", frames, poses)
        return ob

    def recording(self, fps: float, name: str = "S_x_0", **more) -> str:
        path = self.file(f"{name}_{fps:g}.json")
        save_tracks(path, {name: synth.make_throw(name=name, fps=fps, gesture=(600.0, -3400.0), slot=0, flight_s=0.2, **more)}, y_up=True)
        return path

    def joined(self, path: str) -> tuple[dict, str]:
        """import-gesture --json, com a cena nova aberta: (resposta, nome da primeira carta)."""
        out = self.cli("import-gesture", "--json", path)
        bpy.context.window.scene = bpy.data.scenes[out["scene"]]
        return out, next(iter(out["cards"].values()))


class ReadingTests(SceneCase):
    def test_audit_measures_the_slot_of_the_object(self):
        good = self.thrown("Boa")
        self.thrown("Ruim", 1.5, good.animation_data.action)
        want = self.take("--object", "Ruim")["overall_score"]
        self.assertLess(want, 95.0)
        for extra in ((), ("--action", good.animation_data.action.name), ("--all-actions",)):
            row, = self.cli("audit", "--target", "Ruim", "--out", self.folder, *extra)["results"]
            self.assertEqual(row["overall_score"], want, extra)

    def test_interval_goes_on_while_something_moves(self):
        scene = bpy.context.scene
        scene.frame_start, scene.frame_end = 1, 60
        for how in ("reta", "ciclo", "driver"):
            ob = add(how, card_mesh())
            key(ob, "location", [1, 10], [[0, 0, 0], [0.5, 0, 0]], 'LINEAR')
            if how == "driver":
                ob.driver_add("rotation_euler", 2).driver.expression = "frame * 0.1"
            for curve in curves(ob) if how != "driver" else ():
                if how == "reta":
                    curve.extrapolation = 'LINEAR'
                else:
                    curve.modifiers.new('CYCLES').mode_after = 'REPEAT_OFFSET'
            self.assertEqual(interval(ob), (1, 60), how)
            action = ob.animation_data.action
            action.use_frame_range, action.frame_start, action.frame_end = True, 2, 9
            self.assertEqual(interval(ob), (2, 9), f"{how}: o intervalo marcado na Action manda")

    def test_interval_skips_what_does_not_play(self):
        ob = add("Placa", card_mesh())
        key(ob, "location", [1, 20], [[0, 0, 0], [1, 0, 1]])
        key(ob, "scale", [1, 400], [[1, 1, 1], [3, 3, 3]])
        for curve in curves(ob):
            curve.mute = curve.data_path == "scale"
        self.assertEqual(interval(ob), (1, 20), "curva desligada")

        ob = add("Faixa", card_mesh())
        key(ob, "location", [1, 20], [[0, 0, 0], [1, 0, 1]])
        data = ob.animation_data
        action, slot, data.action = data.action, data.action_slot, None
        track = data.nla_tracks.new()
        strip = track.strips.new("F", 101, action)
        strip.action_slot = slot
        key(ob, "location", [1, 300], [[0, 0, 0], [5, 0, 0]])
        track.is_solo = True
        self.assertEqual(interval(ob), (101, 120), "com a faixa em solo a Action de cima nao toca")
        track.is_solo, data.action = False, None
        track.select = strip.select = True
        data.nla_tracks.active = track
        data.use_tweak_mode = True
        self.assertEqual(interval(ob), (101, 120), "faixa em ajuste")
        data.use_tweak_mode = False

    def test_interval_covers_the_bend(self):
        ob = add("Placa", card_mesh())
        key(ob, "location", [1, 20], [[0, 0, 0], [1, 0, 1]])
        ob.shape_key_add(name="Basis")
        ob.shape_key_add(name="Curvatura")
        key(ob.data.shape_keys, 'key_blocks["Curvatura"].value', [1, 40], [0.0, 0.4])
        self.assertEqual(interval(ob), (1, 40))

    def test_camera_switch_does_not_depend_on_the_current_frame(self):
        self.thrown()
        scene = bpy.context.scene
        first = scene.camera
        close = add("Perto", first.data.copy())
        close.matrix_world = first.matrix_world.copy()
        close.data.lens *= 3.0
        for frame, camera in ((0, first), (15, close)):
            scene.timeline_markers.new(camera.name, frame=frame).camera = camera
        for frame in (0, 30):
            scene.frame_set(frame)
            result = self.take("--object", "Placa")
            self.assertEqual(result["screen"]["status"], "NAO_AVALIADO")
            self.assertIn("troca de camera", result["screen"]["motivo"])
            self.assertTrue(any("troca de camera" in text for text in result["coverage"]["avisos"]))
            self.assertEqual(scene.frame_current, frame)
        self.assertIn("troca de camera", self.cli("export-gesture", "--target", "Placa", "--out", self.file("x.json"), code=3)["error"])
        # Só com um marcador, vale a câmera dele, mesmo que a cena esteja aberta com outra
        scene.timeline_markers.remove(scene.timeline_markers[first.name])
        scene.camera = first
        self.assertAlmostEqual(track_from_object(bpy.context, bpy.data.objects["Placa"]).camera.half, 18.0 / close.data.lens, places=5)

    def test_what_the_reading_supposed_reaches_prop_audit(self):
        self.thrown()
        bpy.context.scene.timeline_markers.new("Soltar", frame=30)
        self.assertTrue(any("2 marcadores 'Soltar'" in text for text in self.take("--object", "Placa")["coverage"]["avisos"]))

    def test_flight_lasts_what_the_samples_say(self):
        """41 amostras a 120 por segundo: 0,3417 s, que a grade de 1/60 levava a 0,333 ou a 0,350."""
        path = self.file("reta.json")
        for rest in (0, 24):
            way = np.concatenate((np.linspace(-0.2, 1.0, 50), np.ones(rest)))
            rows = [{"t": i / 120, "fase": "arraste" if i <= 8 else "voo", "pos": [1.5 * float(x), 1.0, 0.0], "base": [1, 0, 0, 0, 1, 0, 0, 0, 1]}
                    for i, x in enumerate(way)]
            with open(path, "w", encoding="utf-8") as handle:
                json.dump({"reta": rows}, handle)
            self.cli("prop-audit", "--json", path, "--contract", '{"duration": {"min": 0.341, "max": 0.343}}')
            self.cli("prop-audit", "--json", path, "--contract", '{"duration": {"min": 0.343}}', code=2)


class RoundTripTests(SceneCase):
    def test_joined_import_keeps_the_rate_of_the_recording(self):
        for fps in (24.0, 25.0, 30.0, 144.0):
            clean()
            path = self.recording(fps)
            want = self.take("--json", path)
            out, card = self.joined(path)
            self.assertEqual(out["fps"], fps)
            self.assertAlmostEqual(self.take("--object", card)["overall_score"], want["overall_score"], delta=0.05, msg=fps)
        # Taxas misturadas não cabem inteiras em uma cena: ela diz o que fez
        path = self.file("mistura.json")
        save_tracks(path, {f"S_x_{slot}": synth.make_throw(name=f"S_x_{slot}", fps=fps, slot=slot) for slot, fps in ((0, 30.0), (1, 60.0))}, y_up=True)
        out, card = self.joined(path)
        self.assertEqual(out["fps"], 60.0)
        self.assertTrue(any("reamostradas" in note for note in out["notes"]))
        self.assertTrue(all(float(p.co[0]).is_integer() for curve in curves(bpy.data.objects[card]) for p in curve.keyframe_points))

    def test_a_solid_that_stretches_comes_back_as_a_solid(self):
        track, frames, _poses = throw_scene()
        bpy.ops.mesh.primitive_cube_add(size=0.6)
        cube = bpy.context.active_object
        cube.rotation_mode = 'QUATERNION'
        key(cube, "location", frames, track.pos, 'LINEAR')
        key(cube, "rotation_quaternion", frames, track.quats, 'LINEAR')
        tall = 1.0 + 0.5 * np.sin(np.pi * np.linspace(0.0, 1.0, len(track))) ** 2
        key(cube, "scale", frames, np.column_stack((tall ** -0.5, tall ** -0.5, tall)), 'LINEAR')
        path = self.file("cubo.json")
        self.cli("export-gesture", "--target", cube.name, "--out", path)
        want = self.take("--json", path)["overall_score"]
        item, = self.cli("import-gesture", path, "--save-blend", self.file("s.blend"))["scenes"]
        self.assertEqual(self.take("--object", item["object"])["overall_score"], want)
        _out, card = self.joined(path)
        self.assertEqual(self.take("--object", card)["overall_score"], want)
        self.assertGreater(min(bpy.data.objects[card].dimensions), 0.1)       # o casco gravado, não uma carta chata

    def test_joined_import_keeps_the_declared_slot(self):
        path = self.recording(60.0, defects={"final": 0.2})
        want = {i.kind for i in self.take("--json", path)["all_issues"]}
        self.assertIn("pose_final_errada", want)
        _out, card = self.joined(path)
        self.assertEqual({i.kind for i in self.take("--object", card)["all_issues"]}, want)

    def test_joined_import_says_when_the_camera_stays_out(self):
        ob = self.thrown()
        camera = bpy.context.scene.camera
        place = np.array(camera.location)
        key(camera, "location", [0, 40], [place, place + (1.0, 0.0, 0.0)])
        path = self.file("anda.json")
        self.cli("export-gesture", "--target", ob.name, "--out", path)
        out, _card = self.joined(path)
        self.assertFalse(out["camera"])
        self.assertTrue(any("a camera anda" in note for note in out["notes"]))

    def test_time_before_zero_still_plays(self):
        track = synth.make_throw(name="S_x_2", fps=60.0, slot=2)
        track.t = track.t - track.release_time
        path = self.file("negativo.json")
        save_tracks(path, {track.name: track})
        item, = self.cli("import-gesture", path, "--save-blend", self.file("s.blend"))["scenes"]
        scene = bpy.context.scene
        self.assertEqual([scene.frame_start, scene.frame_end], item["frames"])
        self.assertEqual(item["frames"][1] - item["frames"][0], len(track) - 1)


class CommandTests(SceneCase):
    def test_max_flashes_looks_at_the_color(self):
        _make_synth_plane("P", lambda f, n: (1, 1, 1) if f % 2 else (0, 0, 0), 12)
        bpy.context.scene.motion_lens_analyze_color = False
        row, = self.cli("audit", "--target", "P", "--max-flashes", "1", "--out", self.folder, code=1)["results"]
        self.assertGreater(row["color_metrics"]["max_flashes_per_sec"], 1.0)

    def test_audit_gives_back_an_object_without_action(self):
        ob = self.thrown()
        action = ob.animation_data.action
        action.use_fake_user, ob.animation_data.action = True, None
        self.cli("audit", "--target", ob.name, "--action", action.name, "--out", self.folder)
        self.assertIsNone(ob.animation_data.action)

    def test_saved_file_is_always_a_blend(self):
        path = self.recording(60.0)
        out = self.cli("import-gesture", "--json", path, "--save-blend", self.file("junto"))
        self.assertTrue(os.path.isfile(self.file("junto.blend")))
        self.assertEqual(os.path.basename(out["blend"]), "junto.blend")
        self.assertTrue(any("nada foi gravado" in note for note in self.cli("import-gesture", "--json", path)["notes"]))
        clean()
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        fixtures.make_clean_motion_action(arm, motion_lens.resolve_rig(arm))
        self.cli("auto-fix", "--target", arm.name, "--max-iter", "1", "--save-blend", self.file("polido"))
        self.assertTrue(os.path.isfile(self.file("polido.blend")))

    def test_describe_knows_every_command(self):
        out = self.cli("describe")
        for name in ("audit", "save-baseline", "auto-fix", "export-gesture", "recipe-to-blend", "recipe-from-blend", "torn-smear"):
            self.assertTrue(out["outros_comandos"][name], name)
        self.assertFalse(set(out["outros_comandos"]) & set(out["comandos"]))

    def test_journal_survives_a_missing_line_break(self):
        log = self.file("diario.jsonl")
        args = ("prop-audit", "--json", os.path.join(DATA, "giro_jogo.json"), "--take", "Giro_calmo_1", "--journal", log)
        self.cli(*args)
        with open(log, encoding="utf-8") as handle:
            text = handle.read().rstrip("\n")
        with open(log, "w", encoding="utf-8") as handle:
            handle.write(text)
        self.cli(*args)
        self.assertEqual(self.cli(*args)["diario"]["rodada"], 3)

    def test_what_was_not_measured_is_not_solved(self):
        with open(os.path.join(DATA, "giro_antigo.json"), encoding="utf-8") as handle:
            rows = json.load(handle)["Giro_rapido_0"]
        whole, loose, log = self.file("inteiro.json"), self.file("sem_arraste.json"), self.file("d.jsonl")
        for path, kept in ((whole, rows), (loose, [row for row in rows if row["fase"] != "arraste"])):
            with open(path, "w", encoding="utf-8") as handle:
                json.dump({"Giro_rapido_0": kept}, handle)
        row = self.cli("prop-compare", "--before", whole, "--after", loose)["takes"]["Giro_rapido_0"]
        self.assertEqual((row["defeitos_resolvidos"], row["defeitos_nao_medidos"]), ([], [1, 2, 4, 6]))
        back = self.cli("prop-compare", "--before", loose, "--after", whole)["takes"]["Giro_rapido_0"]
        self.assertEqual((back["defeitos_novos"], back["defeitos_nao_medidos"]), ([], [1, 2, 4, 6]))
        self.cli("prop-audit", "--json", whole, "--journal", log)
        changed = self.cli("prop-audit", "--json", loose, "--journal", log)["diario"]["mudou_desde_a_anterior"]["Giro_rapido_0"]
        self.assertEqual((changed["defeitos_resolvidos"], changed["defeitos_nao_medidos"]), ([], [1, 2, 4, 6]))

    def test_errors_say_what_is_wrong(self):
        self.assertIn("--rate", self.cli("self-test", "--rate", "0", code=3)["error"])
        ob = self.thrown()
        camera = bpy.context.scene.camera
        place = np.array(camera.location)
        key(camera, "location", [0, 40], [place, place + (1.0, 0.0, 0.0)])
        self.assertIn("a camera se move", self.cli("evidence", "--object", ob.name, "--what", "folha", "--out", self.folder, code=3)["error"])


if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not unittest.main(argv=[sys.argv[0], *asked], exit=False, verbosity=2).result.wasSuccessful():
        sys.exit(1)
