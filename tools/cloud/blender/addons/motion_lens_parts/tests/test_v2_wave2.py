"""Testes puros Python/NumPy da segunda leva do Motion Lens 2.0 (motion_synth, game_pack, export_hygiene)."""
from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(os.path.dirname(HERE)), HERE]

from motion_lens_parts import ballistics, export_hygiene, game_pack, motion_synth  # noqa: E402


class MotionSynthTests(unittest.TestCase):
    def test_all_presets_generate_finite_unit_quats(self):
        for preset in ("idle", "walk", "run", "jump", "strike"):
            res = motion_synth.synthesize_motion_curves(preset=preset, fps=24.0, start_frame=1)
            self.assertEqual(res["preset"], preset)
            self.assertGreaterEqual(len(res["frames"]), 4)
            for role, chans in res["bones"].items():
                quats = chans["rotation_quaternion"]
                self.assertTrue(np.isfinite(quats).all(), f"NaN/Inf em {preset}.{role}")
                norms = np.linalg.norm(quats, axis=1)
                self.assertTrue(np.allclose(norms, 1.0, atol=1e-5), f"Quat nao unitario em {preset}.{role}")

    def test_jump_matches_ballistics_gravity(self):
        res = motion_synth.synthesize_motion_curves(preset="jump", fps=60.0, gravity=9.81, duration_s=1.25)
        hips = res["bones"]["Hips"]["location"]
        # Simula pe subindo quando quadril passa do nivel 0
        foot_z = np.maximum(0.0, hips[:, 2])
        bal = ballistics.analyze_ballistics(
            com_pos=hips + np.array([0.0, 0.0, 1.0]),
            fps=60.0,
            ground_z=0.0,
            foot_min_z=foot_z,
            gravity=9.81,
            start_frame=1,
        )
        kinds = {a["kind"] for a in bal["alertas"]}
        self.assertNotIn("flutuacao_acidental", kinds)
        self.assertNotIn("queda_sem_peso", kinds)
        self.assertNotIn("assimetria_subida_descida", kinds)

    def test_idle_loop_closes(self):
        res = motion_synth.synthesize_motion_curves(preset="idle", fps=24.0, duration_s=2.0)
        for role, chans in res["bones"].items():
            q0 = chans["rotation_quaternion"][0]
            q1 = chans["rotation_quaternion"][-1]
            self.assertGreater(abs(float(np.dot(q0, q1))), 0.9999, f"Loop aberto em {role}")

    def test_unknown_preset_raises(self):
        with self.assertRaises(ValueError):
            motion_synth.synthesize_motion_curves(preset="voo_inexistente")


class GamePackTests(unittest.TestCase):
    def test_build_save_and_verify_parity_ok(self):
        pack = game_pack.build_game_pack(
            target_name="Hero",
            action_name="Hero_jump",
            fps=24.0,
            frame_start=1,
            frame_end=30,
            loop=False,
            foot_contacts={"LeftFoot": [1, 2, 3, 25, 26]},
            hit_frames=[7, 22],
            hitstop_windows=[[22, 24]],
            squash_plan={"batidas": [{"tipo": "contato", "quadro": 22, "amassa": 0.72}]},
            audio_beats={"fps": 24.0, "beats": [{"time_s": 0.5, "frame": 13, "strength": 1.0}]},
        )
        self.assertTrue(pack["parity"]["ok"])
        self.assertEqual(pack["events"]["foot_contacts"]["LeftFoot"]["spans"], [[1, 3], [25, 26]])
        with tempfile.TemporaryDirectory() as tmp:
            out = os.path.join(tmp, "hero.mlpack.json")
            saved = game_pack.save_game_pack(pack, out)
            self.assertTrue(os.path.isfile(saved))
            with open(saved, encoding="utf-8") as fh:
                loaded = json.load(fh)
            self.assertEqual(loaded["schema"], game_pack.PACK_SCHEMA)

    def test_parity_flags_fps_mismatch_and_oob_frames(self):
        pack = game_pack.build_game_pack(
            target_name="Hero",
            action_name="Bad",
            fps=24.0,
            frame_start=1,
            frame_end=10,
            hit_frames=[25],
            audio_beats={"fps": 60.0, "beats": [{"time_s": 0.1, "frame": 6}]},
        )
        self.assertFalse(pack["parity"]["ok"])
        self.assertTrue(any("fps do audio" in e for e in pack["parity"]["errors"]))
        self.assertTrue(any("hit_frame" in w for w in pack["parity"]["warnings"]))


class ExportHygieneTests(unittest.TestCase):
    def test_clean_record_is_ok(self):
        res = export_hygiene.check_export_hygiene_records({
            "target": "Hero",
            "nla_tracks": [],
            "nla_track_count": 0,
            "use_nla": False,
            "use_tweak_mode": False,
            "active_constraints": [],
            "non_uniform_scale_bones": [],
            "object_scale": (1.0, 1.0, 1.0),
            "rotation_modes": ["QUATERNION"],
            "actions_without_fake_user": [],
            "keys_outside_scene": [],
            "scene_range": [1, 30],
        })
        self.assertEqual(res["status"], "ok")
        self.assertTrue(res["ready_for_review"])

    def test_flags_layers_constraints_and_scale(self):
        res = export_hygiene.check_export_hygiene_records({
            "target": "Hero",
            "nla_tracks": [{"name": "ML_Layer_spring", "mute": False, "is_ml_layer": True}],
            "nla_track_count": 1,
            "use_nla": True,
            "use_tweak_mode": True,
            "active_constraints": [{"owner": "RightHand", "type": "CHILD_OF", "name": "Child"}],
            "non_uniform_scale_bones": ["Spine"],
            "object_scale": (1.0, 2.0, 1.0),
            "rotation_modes": ["QUATERNION", "XYZ"],
            "actions_without_fake_user": ["Tmp"],
            "keys_outside_scene": ['pose.bones["Hips"].location'],
            "scene_range": [1, 20],
        })
        self.assertFalse(res["ready_for_review"])
        kinds = {a["kind"] for a in res["alertas"]}
        self.assertTrue({
            "nla_camadas_pendentes",
            "nla_tweak_mode_ativo",
            "constraints_sem_bake",
            "escala_nao_uniforme",
            "escala_objeto_nao_aplicada",
            "rotation_modes_mistos",
            "actions_sem_fake_user",
            "chaves_fora_da_cena",
        }.issubset(kinds))
        layer_alert = next(a for a in res["alertas"] if a["kind"] == "nla_camadas_pendentes")
        self.assertIn("--clear-ml-layers", layer_alert["fix_command"])


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__])
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    sys.exit(0 if result.wasSuccessful() else 1)
