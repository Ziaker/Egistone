"""Um veredito só: prop-audit, painel e `throw/` dão a mesma nota ao mesmo lançamento, venha ele de onde vier."""
from __future__ import annotations

import contextlib
import io
import json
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

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import motion_lens  # noqa: E402
from motion_lens_parts.analysis import analyze_motion  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.prop_analysis import analyze_track, analyze_tracks, build_prop_report  # noqa: E402
from motion_lens_parts.prop_selftest import synthetic_track  # noqa: E402
from motion_lens_parts.prop_source import sample_track  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.throw import analyze as throw_analyze  # noqa: E402
from motion_lens_parts.throw.track import load_tracks, tracks_to_data  # noqa: E402
from motion_lens_parts.trajectory import load_gesture_tracks, track_to_rows  # noqa: E402


OLD = os.path.join(_HERE, "dados", "gesto_giro.json")               # {nome: [quadros]}: o voo com os seis defeitos
LOOSE = os.path.join(_HERE, "dados", "giro_solto_da_mao.json")      # formato do gravador: o voo que sai da mão
KEYS = ("canal", "valor", "limite", "unidade", "t", "desde_soltar_s", "causa", "receita", "defeito")


def loud(result) -> list[str]:
    return [i.kind for i in result["all_issues"] if i.severity != "INFO"]


class VerdictTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
            motion_lens.register()
        cls.tmp = tempfile.mkdtemp(prefix="ml_verdict_")

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        fixtures.reset_scene()

    def test_01_same_score_as_the_throw_engine(self):
        for path in (OLD, LOOSE):
            mine, theirs = load_gesture_tracks(path), load_tracks(path)
            self.assertEqual(list(mine), list(theirs))
            for name in ("Giro_calmo_0", "Giro_rapido_1"):
                got, want = analyze_track(mine[name]), throw_analyze.analyze_track(theirs[name])
                self.assertAlmostEqual(got["overall_score"], want.overall_score, delta=0.02, msg=(path, name))
                known = {i.kind for i in want.issues}
                self.assertEqual({i.kind for i in got["all_issues"] if i.score > 0.5} - known, set())
                for issue in got["all_issues"]:
                    self.assertEqual([key for key in KEYS if key not in issue.metadata], [], issue.kind)

    def test_02_recorder_format_reads_the_same(self):
        plain = load_gesture_tracks(OLD)
        data = tracks_to_data(load_tracks(OLD))
        self.assertIn("trilhas", data)
        packed = load_gesture_tracks(json.loads(json.dumps(data)))
        for name in ("Giro_calmo_2", "Giro_medio_0"):
            a, b = plain[name], packed[name]
            self.assertEqual((a.release, len(a.t)), (b.release, len(b.t)))
            self.assertLess(np.abs(a.pos - b.pos).max(), 1e-4)
            self.assertLess(np.abs(a.matrix - b.matrix).max(), 1e-4)
            self.assertAlmostEqual(analyze_track(a)["overall_score"], analyze_track(b)["overall_score"], delta=0.1)
        with self.assertRaises(ValueError):
            load_gesture_tracks({"formato": "motion-lens.lancamento", "slots": []})

    def test_03_what_the_score_does_not_blame_is_still_told(self):
        """Freada suave da mão, carta quase parada e carta que quase não girava: nada disso é defeito, e nada disso some."""
        result = analyze_track(load_gesture_tracks(LOOSE)["Giro_rapido_0"])
        self.assertEqual(loud(result), [])
        self.assertIn("velocidade_quebrada", {row["kind"] for row in result["fora_da_nota"]})
        for plant, other, kind in (("giro", {"spin": 12.0, "amount": 500.0}, "giro_solto"), ("direcao", {"speed": 180.0, "amount": 90.0}, "mudanca_direcao")):
            result = analyze_track(synthetic_track(plant=plant, **other))
            self.assertEqual((result["overall_score"], loud(result)), (100.0, []))
            told = [i for i in result["all_issues"] if i.kind == kind]
            self.assertEqual([(i.severity, i.metadata["defeito"]) for i in told], [("INFO", None)])
            text = build_prop_report(result)
            self.assertIn("Nenhum alerta", text)
            self.assertLess(text.index("AVISOS"), text.index("Aviso sem peso"))
        # Rápida ou girando de verdade, a mesma quebra é defeito
        self.assertIn("quebra_de_direcao", loud(analyze_track(synthetic_track(plant="direcao", amount=90.0))))
        self.assertIn("giro_solto", loud(analyze_track(synthetic_track(plant="giro", amount=500.0))))

    def test_04_the_set_agrees_with_itself(self):
        old, loose = analyze_tracks(load_gesture_tracks(OLD)), analyze_tracks(load_gesture_tracks(LOOSE))
        self.assertTrue(old["set_issues"])
        self.assertEqual((loose["set_issues"], [d["ocorrencias"] for d in loose["defects"]]), ([], [[]] * 6))
        self.assertTrue(all(group["forca_influencia"] for group in loose["influence"]["grupos"]))
        blamed = {name for issue in old["set_issues"] if issue.metadata["defeito"] == 2 for name in issue.metadata["tracks"]}
        for group in old["influence"]["grupos"]:
            self.assertEqual(not group["forca_influencia"], bool(blamed & set(group["gravacoes"])), group["gravacoes"])

    def test_05_scene_panel_and_json_agree(self):
        """As duas importações, medidas de volta pelo prop-audit e pelo painel, dão a nota da gravação."""
        want = analyze_track(load_gesture_tracks(OLD)["Giro_medio_2"])
        for style in (["--json", OLD, "--take", "Giro_medio_2"], [OLD, "--only", "medio_2"]):
            fixtures.reset_scene()
            blend = os.path.join(self.tmp, "cena.blend")
            code, out = run_cli(["import-gesture", *style, "--save-blend", blend])
            self.assertEqual(code, 0, out)
            self.assertTrue(os.path.isfile(blend))
            scene, card = (out["scene"], out["cards"]["Giro_medio_2"]) if "scene" in out else (out["scenes"][0]["scene"], out["scenes"][0]["object"])
            bpy.context.window.scene = bpy.data.scenes[scene]
            read = analyze_track(sample_track(bpy.context, bpy.data.objects[card]))
            panel = analyze_motion(bpy.context, armature_name=card, use_cache=False)
            self.assertAlmostEqual(read["overall_score"], panel.overall_score, delta=0.01)
            self.assertAlmostEqual(read["overall_score"], want["overall_score"], delta=0.6, msg=style)
            self.assertEqual({i.metadata["defeito"] for i in read["all_issues"]}, {i.metadata["defeito"] for i in want["all_issues"]}, style)
            code, out = run_cli(["prop-audit", "--object", card])
            self.assertEqual((code, out["resumo"][card]["nota"]), (0, read["overall_score"]))

    def test_06_import_refuses_a_mixed_call(self):
        for args in ([], [OLD], [OLD, "--json", OLD], ["--json", OLD, "--only", "medio"], ["--save-blend", os.path.join(self.tmp, "x.blend")]):
            with contextlib.redirect_stderr(io.StringIO()):
                code, out = run_cli(["import-gesture", *args])
            self.assertEqual(code, 3, args)
            self.assertTrue(out["error"], args)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "x.blend")))

    def test_07_contract_in_either_vocabulary(self):
        track = load_gesture_tracks(OLD)["Giro_rapido_0"]
        for spec in ({"limits": {"screen_step": 9.0, "handoff_shape": 0.9}}, {"limites": {"step_widths": 9.0, "handoff_shape_per_frame": 0.9}}):
            found = {i.metadata["limit_name"]: i.metadata["limite"] for i in analyze_track(track, spec)["all_issues"] if "limit_name" in i.metadata}
            self.assertNotIn("handoff_shape_per_frame", found, spec)
        with self.assertRaises(ValueError):
            analyze_track(track, {"limits": {"nao_existe": 1.0}})
        self.assertTrue(any("nao_existe" in note for note in analyze_track(track, {"nao_existe": 1})["contract"]["notes"]))

    def test_08_flight_in_the_plane_of_the_slot_lands_where_it_stops(self):
        """Sem altura nenhuma, a carta não "encostou" logo ao soltar."""
        for rate in (30.0, 60.0, 144.0):
            result = analyze_track(synthetic_track(rate=rate))
            self.assertEqual((result["overall_score"], loud(result)), (100.0, []), rate)
            self.assertAlmostEqual(result["medidas_da_nota"]["contacts_weight"]["contact_s"], 0.35, delta=0.04)

    def test_09_rows_round_trip(self):
        track = load_gesture_tracks(LOOSE)["Giro_medio_0"]
        again = load_gesture_tracks({"Giro_medio_0": track_to_rows(track)})["Giro_medio_0"]
        self.assertAlmostEqual(analyze_track(again)["overall_score"], analyze_track(track)["overall_score"], delta=0.1)

    def test_10_trajectory_works_alone(self):
        """Scripts de fora fazem `import trajectory` com a pasta do Motion Lens no caminho, sem o pacote."""
        code = ("import sys; sys.path.insert(0, sys.argv[1]); import trajectory; "
                "print(len(trajectory.load_gesture_tracks(sys.argv[2])), 'bpy' in sys.modules)")
        python = os.path.join(sys.prefix, "bin", "python.exe") if os.name == "nt" else os.path.join(sys.prefix, "bin", "python3")
        if not os.path.isfile(python):
            self.skipTest(f"sem o Python do Blender em {python}")
        for path in (OLD, LOOSE):
            done = subprocess.run([python, "-c", code, os.path.dirname(_HERE), path], capture_output=True, text=True, timeout=60)
            self.assertEqual(done.stdout.split(), ["9", "False"], done.stderr)


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(VerdictTests)
    sys.exit(0 if unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful() else 1)
