"""Importação no Blender, autoteste, comandos para IA e evidências do perfil PROP_THROW."""
from __future__ import annotations

import json
import os
import shutil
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
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.gesture_import import import_gesture, split_shear, to_blender_space  # noqa: E402
from motion_lens_parts.prop_analysis import analyze_track  # noqa: E402
from motion_lens_parts.prop_selftest import run_self_test  # noqa: E402
from motion_lens_parts.prop_source import sample_track  # noqa: E402
from motion_lens_parts.trajectory import decompose, load_gesture_tracks, resample, rotation_steps  # noqa: E402


DATA = os.path.join(_HERE, "dados", "gesto_giro.json")


class PropToolsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
            motion_lens.register()
        cls.tmp = tempfile.mkdtemp(prefix="ml_prop_")

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def test_01_import_round_trip(self):
        tracks = load_gesture_tracks(DATA)
        info = import_gesture(bpy.context, tracks)
        scene = bpy.data.scenes[info["scene"]]
        bpy.context.window.scene = scene
        self.assertEqual([m.name for m in scene.timeline_markers], ["SOLTOU"])
        self.assertEqual(scene.timeline_markers[0].frame, info["release_frame"])
        self.assertEqual(info["slots"], 3)
        for name in tracks:
            goal = to_blender_space(tracks[name])
            read = sample_track(bpy.context, bpy.data.objects[name])
            at = resample(read, goal.t - goal.t[goal.release] + read.t[read.release])
            self.assertLess(np.linalg.norm(at.pos - goal.pos, axis=1).max() * 1000.0, 1.0)
            turn = [np.linalg.norm(rotation_steps(np.stack((a, b)))[0]) for a, b in zip(decompose(at.matrix)[0], decompose(goal.matrix)[0])]
            self.assertLess(max(turn), 0.1)
            self.assertLess(np.abs(at.matrix - goal.matrix).max(), 1e-5)      # cisalhamento preservado
            self.assertLess(np.abs(at.body - goal.body).max(), 1e-5)
            self.assertLess(np.abs(at.bend - goal.bend).max(), 1e-5)
            self.assertLess(np.abs(read.camera.project(at.pos) - goal.camera.project(goal.pos)).max(), 0.05)
        name = "Giro_rapido_1"
        self.assertAlmostEqual(analyze_track(sample_track(bpy.context, bpy.data.objects[name]))["overall_score"],
                               analyze_track(tracks[name])["overall_score"], delta=0.1)

    def test_02_shear_split_is_exact(self):
        rng = np.random.default_rng(7)
        mats = np.array([m if np.linalg.det(m) > 0 else -m for m in np.eye(3) + 0.4 * rng.normal(size=(200, 3, 3))])
        u, s, v = split_shear(mats)
        self.assertLess(np.abs(np.einsum("nij,nj,nkj->nik", u, s, v) - mats).max(), 1e-9)
        self.assertLess(np.abs(np.linalg.det(u) - 1.0).max(), 1e-9)

    def test_03_self_test_passes(self):
        result = run_self_test()
        self.assertEqual(result["alarmes_falsos"], [])
        self.assertTrue(result["passed"], result["canais"])

    def test_04_commands(self):
        code, out = run_cli(["describe"])
        self.assertEqual((code, len(out["comandos"]), len(out["defeitos"])), (0, 6, 6))
        path, log = os.path.join(self.tmp, "a.json"), os.path.join(self.tmp, "diario.jsonl")
        args = ["prop-audit", "--json", DATA, "--take", "Giro_rapido_0", "--take", "Giro_rapido_1", "--out", path, "--journal", log]
        code, out = run_cli(args + ["--note", "primeira"])
        self.assertEqual(code, 0, out.get("error"))
        with open(path, encoding="utf-8") as handle:
            found = {name: item["defeitos"] for name, item in json.load(handle)["resumo"].items()}
        self.assertEqual(found, {"Giro_rapido_0": [1, 2, 3, 4, 5, 6], "Giro_rapido_1": [1, 2, 4, 6]})   # no slot do meio as poses se tocam
        self.assertNotIn("aprovad", out["texto"].lower())
        code, out = run_cli(args + ["--note", "igual"])
        self.assertEqual((out["diario"]["rodada"], out["diario"]["igual_a_anterior"]), (2, True))
        self.assertEqual(run_cli(["prop-audit", "--json", DATA, "--min-score", "90"])[0], 1)
        self.assertEqual(run_cli(["prop-audit", "--json", DATA, "--max-defects", "0"])[0], 1)
        self.assertEqual(run_cli(["prop-audit", "--json", DATA, "--contract", '{"duration": {"max": 0.1}}'])[0], 2)
        for bad in (["--json", "nao_existe.json"], [], ["--json", DATA, "--take", "X"], ["--object", "NaoExiste"], ["--bone", "x", "--json", DATA]):
            code, out = run_cli(["prop-audit"] + bad)
            self.assertEqual(code, 3, bad)
            self.assertTrue(out["error"])
        code, out = run_cli(["prop-compare", "--before", DATA, "--after", DATA])
        self.assertEqual(code, 0)
        self.assertTrue(all(row["antes"] == row["depois"] for row in out["takes"].values()))

    def test_05_evidence_files(self):
        code, out = run_cli(["evidence", "--json", DATA, "--group", "1", "--out", self.tmp])
        self.assertEqual(code, 0, out.get("error"))
        files = out["arquivos"]
        self.assertEqual([len(files[k]) for k in ("folha", "caminho", "curvas", "video")], [3, 1, 1, 1])
        for item in files["folha"] + files["caminho"] + files["curvas"] + [files["video"][0]["arquivo"]]:
            self.assertGreater(os.path.getsize(item), 10000, item)
        self.assertNotIn("ML_Video", bpy.data.scenes)


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(PropToolsTests)
    sys.exit(0 if unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful() else 1)
