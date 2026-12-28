"""Testes obrigatórios do perfil PROP_THROW (carta lançada): defeitos reais, plantados e invariâncias."""
from __future__ import annotations

from dataclasses import replace
import math
import os
import sys
import unittest

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import bpy  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402
import numpy as np  # noqa: E402

import motion_lens  # noqa: E402
from motion_lens_parts.analysis import analyze_motion, build_report  # noqa: E402
from motion_lens_parts.models import CATEGORY_HANDOFF  # noqa: E402
from motion_lens_parts.prop_analysis import analyze_track, analyze_tracks  # noqa: E402
from motion_lens_parts.prop_selftest import STANDARD_PLANT, clean_gestures, flip_quaternion_signs, synthetic_track  # noqa: E402
from motion_lens_parts.rig_resolver import resolve_rig  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.trajectory import align_quats, decompose, load_gesture_tracks, quats_to_matrices, track_to_rows  # noqa: E402


DATA = os.path.join(_HERE, "dados", "gesto_giro.json")


def handoff_channels(track, contract=None) -> list[str]:
    result = analyze_track(track, contract)
    return sorted({i.metadata["canal"] for i in result["all_issues"] if i.category == CATEGORY_HANDOFF})


def pose_at(t: float) -> Matrix:
    """Voo contínuo usado para comparar objeto, osso e taxas de quadros."""
    u = min(max(t / 0.6, 0.0), 1.0)
    e = u * u * (3.0 - 2.0 * u)
    place = Vector((2.0 * e, 1.0 - e, 1.5 * math.sin(math.pi * e)))
    return Matrix.Translation(place) @ Euler((0.3 * math.sin(math.pi * e), 0.0, math.tau * e)).to_matrix().to_4x4()


def key_motion(owner, frames, fps: float, relative=None) -> None:
    last = None
    for frame in frames:
        world = pose_at((frame - 1) / fps)
        local = relative @ world if relative is not None else world
        owner.location = local.to_translation()
        quat = local.to_quaternion()
        if last is not None and quat.dot(last) < 0.0:
            quat.negate()
        owner.rotation_quaternion = last = quat
        owner.keyframe_insert("location", frame=frame)
        owner.keyframe_insert("rotation_quaternion", frame=frame)


class PropMotionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
            motion_lens.register()
        cls.tracks = load_gesture_tracks(DATA)
        cls.result = analyze_tracks(cls.tracks)

    def setUp(self):
        fixtures.reset_scene()

    def test_01_six_defects_in_the_recordings(self):
        first = {name: track.release + 1 for name, track in self.tracks.items()}
        moving = {n for n in self.tracks if "calmo" not in n}
        sided = {n for n in self.tracks if not n.endswith("_1")}
        expected = {1: moving, 2: set(self.tracks), 3: sided, 4: set(self.tracks), 5: sided, 6: set(self.tracks)}
        for item in self.result["defects"]:
            self.assertEqual(set(item["gravacoes"]), expected[item["defeito"]], item["nome"])
            for found in item["ocorrencias"]:
                self.assertGreaterEqual(found["quadro"], first[found["gravacao"]])
                self.assertTrue(math.isfinite(found["valor"]))
        # No slot do meio o passo passa de uma largura, mas as poses ainda se tocam: vira aviso, e a medida não some
        for name in set(self.tracks) - sided:
            item = self.result["takes"][name]
            self.assertGreater(item["screen"]["passo_maximo_larguras"], 1.0)
            self.assertEqual(item["screen"]["vao_maximo_px"], 0.0)
            self.assertIn(("passo_grande", "INFO"), {(i.kind, i.severity) for i in item["all_issues"]})
            self.assertIn("teletransporte", {row["kind"] for row in item["fora_da_nota"]})
        # Valores da tabela medida pelo criador
        table = {"Giro_rapido_0": (3338, 3056, 138, 15995), "Giro_rapido_1": (3311, 3044, 138, 11657),
                 "Giro_rapido_2": (3483, 3029, 41, 16431), "Giro_calmo_0": (0, 2907, 138, 17190), "Giro_calmo_2": (0, 2907, 41, 19628)}
        for name, (_drag, speed, heading, peak) in table.items():
            hand = self.result["takes"][name]["handoff"]
            self.assertAlmostEqual(hand["velocidade_primeiro_quadro"], speed, delta=2)
            self.assertAlmostEqual(hand["direcao_primeiro_quadro"], heading, delta=1)
            self.assertAlmostEqual(hand["pico_voo"], peak, delta=2)
        steps = {name: item["screen"]["passo_maximo_px"] for name, item in self.result["takes"].items()}
        self.assertAlmostEqual(max(steps.values()), 327, delta=1)

    def test_02_continuous_track_is_silent(self):
        for gesture in clean_gestures():
            self.assertEqual(handoff_channels(synthetic_track(**gesture)), [], gesture)

    def test_03_one_planted_defect_one_channel(self):
        for plant, amount in STANDARD_PLANT.items():
            self.assertEqual(handoff_channels(synthetic_track(plant=plant, amount=amount)), [plant])

    def test_04_release_at_rest_has_no_direction(self):
        for name in ("Giro_calmo_0", "Giro_calmo_1", "Giro_calmo_2"):
            item = self.result["takes"][name]
            self.assertIsNone(item["handoff"]["mudanca_direcao_graus"])
            self.assertIsNone(item["handoff"]["direcao_gesto"])
            self.assertIsNotNone(item["handoff"]["saida_do_repouso"])
            self.assertNotIn("direcao", {i.metadata["canal"] for i in item["all_issues"]})
        self.assertEqual(handoff_channels(synthetic_track(speed=0.0)), [])

    def test_05_frame_rate_does_not_change_the_score(self):
        for plant in (None, "direcao", "velocidade", "giro", "escala", "esticao", "curvatura"):
            scores = [analyze_track(synthetic_track(rate=fps, plant=plant, amount=STANDARD_PLANT.get(plant, 0.0)))["overall_score"]
                      for fps in (30, 60, 120)]
            self.assertLessEqual(max(scores) - min(scores), 3.0, (plant, scores))
        scores = []
        for fps in (30, 60, 120):
            fixtures.reset_scene()
            scene = bpy.context.scene
            scene.render.fps, scene.render.fps_base = fps, 1.0
            obj = bpy.data.objects.new("Peca", None)
            scene.collection.objects.link(obj)
            obj.rotation_mode = 'QUATERNION'
            key_motion(obj, range(1, int(0.8 * fps) + 2), fps)
            scores.append(analyze_motion(bpy.context, "Peca", use_cache=False).overall_score)
        self.assertLessEqual(max(scores) - min(scores), 3.0, scores)

    def test_06_quaternion_sign_is_irrelevant(self):
        track = synthetic_track(plant="giro", amount=500.0)
        plain = analyze_track(replace(track, matrix=quats_to_matrices(align_quats(flip_quaternion_signs(track)))))
        self.assertEqual(plain["overall_score"], analyze_track(track)["overall_score"])
        scene = bpy.context.scene
        scene.render.fps = 60
        scores = []
        for flip in (False, True):
            obj = bpy.data.objects.new(f"Sinal_{flip}", None)
            scene.collection.objects.link(obj)
            obj.rotation_mode = 'QUATERNION'
            key_motion(obj, range(1, 50), 60.0)
            if flip:
                for curve in motion_lens.iter_action_fcurves(obj.animation_data.action, obj.animation_data.action_slot):
                    if curve.data_path == "rotation_quaternion":
                        for key in list(curve.keyframe_points)[1::2]:
                            key.co.y *= -1.0
                        for key in curve.keyframe_points:
                            key.interpolation = 'CONSTANT'
                        curve.update()
            scores.append(analyze_track(self._whole_frames(obj))["overall_score"])
        self.assertEqual(scores[0], scores[1])

    @staticmethod
    def _whole_frames(obj):
        """Lê só os quadros inteiros: entre q e -q o Blender não tem uma pose válida para comparar."""
        scene = bpy.context.scene
        pos, mats = [], []
        for frame in range(1, 50):
            scene.frame_set(frame)
            world = np.array(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).matrix_world)
            pos.append(world[:3, 3])
            mats.append(world[:3, :3])
        base = synthetic_track()
        return replace(base, t=np.arange(49) / 60.0, pos=np.array(pos), matrix=np.array(mats).round(6), body=np.ones((49, 2)), bend=None,
                       finger=None, release=None, camera=None)

    def test_07_object_and_free_bone_score_the_same(self):
        scene = bpy.context.scene
        scene.render.fps = 60
        scene.frame_end = 49
        obj = bpy.data.objects.new("Peca", None)
        scene.collection.objects.link(obj)
        obj.rotation_mode = 'QUATERNION'
        key_motion(obj, range(1, 50), 60.0)
        data = bpy.data.armatures.new("Suporte")
        rig = bpy.data.objects.new("Suporte", data)
        scene.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode='EDIT')
        bone = data.edit_bones.new("zanzibar_7")
        bone.head, bone.tail = (0.0, 0.0, 0.0), (0.0, 1.0, 0.0)
        bpy.ops.object.mode_set(mode='OBJECT')
        pose = rig.pose.bones["zanzibar_7"]
        pose.rotation_mode = 'QUATERNION'
        key_motion(pose, range(1, 50), 60.0, data.bones["zanzibar_7"].matrix_local.inverted())
        scene.motion_lens_contract = '{"piece_size": [1.0, 1.43]}'
        one = analyze_motion(bpy.context, "Peca", use_cache=False)
        two = analyze_motion(bpy.context, "Suporte", bone="zanzibar_7", use_cache=False)
        self.assertEqual(one.overall_score, two.overall_score)
        self.assertEqual([i.kind for i in one.all_issues], [i.kind for i in two.all_issues])
        self.assertEqual(two.target["bone"], "zanzibar_7")

    def test_08_missing_data_is_never_100(self):
        still = bpy.data.objects.new("Parada", None)
        bpy.context.scene.collection.objects.link(still)
        result = analyze_motion(bpy.context, "Parada", use_cache=False)
        self.assertIsNone(result.overall_score)
        self.assertTrue(all(item.score is None for item in result.category_scores.values()))
        self.assertIn("NAO_AVALIADO", build_report(analysis=result))
        no_drag = analyze_track(replace(synthetic_track(), release=None, camera=None))
        for key in ("handoff", "screen_reading", "contract"):
            self.assertIsNone(no_drag["category_scores"][key].score, key)
            self.assertEqual(no_drag["category_scores"][key].weight, 0.0)
        fixtures.reset_scene()
        rig = fixtures.make_mixamo_rig(with_mesh=True)
        fixtures.make_clean_motion_action(rig, resolve_rig(rig), name="Limpa")
        self.assertIsNone(analyze_motion(bpy.context, rig.name, use_cache=False).category_scores["contract"].score)

    def test_09_target_is_never_swapped_silently(self):
        rig = fixtures.make_mixamo_rig(with_mesh=False)
        fixtures.make_clean_motion_action(rig, resolve_rig(rig), name="Limpa")
        card = bpy.data.objects.new("Carta", None)
        bpy.context.scene.collection.objects.link(card)
        card.rotation_mode = 'QUATERNION'
        key_motion(card, range(1, 30), 24.0)
        bpy.context.view_layer.objects.active = card
        result = analyze_motion(bpy.context, use_cache=False)
        self.assertEqual(result.target["name"], "Carta")
        self.assertIn("ALVO: Carta", build_report(analysis=result))
        with self.assertRaises(RuntimeError):
            analyze_motion(bpy.context, "NaoExiste", use_cache=False)

    def test_10_bad_data_is_refused(self):
        rows = track_to_rows(self.tracks["Giro_rapido_1"])
        rows[5]["t"] = rows[4]["t"]
        with self.assertRaises(ValueError):
            load_gesture_tracks({"x": rows})
        track = self.tracks["Giro_rapido_1"]
        broken = track.pos.copy()
        broken[3, 0] = np.nan
        with self.assertRaises(ValueError):
            analyze_track(replace(track, pos=broken))
        with self.assertRaises(ValueError):
            analyze_track(track, {"limits": {"nao_existe": 1}})

    def test_11_smear_does_not_leak_into_spin(self):
        track = synthetic_track()
        smear = np.eye(3)[None] + 0.4 * np.outer(np.array((0.6, 0.8, 0.0)), np.array((0.6, 0.8, 0.0)))[None]
        flat = np.einsum("nij,njk->nik", np.repeat(smear, len(track.t), axis=0), track.matrix)
        self.assertLess(np.abs(np.linalg.det(decompose(flat)[0]) - 1.0).max(), 1e-9)
        stretched = track.matrix @ (np.eye(3) + 0.4 * np.diag((0.0, 1.0, 0.0)))
        self.assertLess(np.abs(decompose(stretched)[0] - decompose(track.matrix)[0]).max(), 1e-9)

    def test_12_contract_and_declared_smear(self):
        track = synthetic_track(plant="esticao", amount=1.2)
        window = {"declared": [{"t": [0.0, 0.1], "canais": ["esticao"], "motivo": "smear"}]}
        self.assertEqual(handoff_channels(track, window), [])
        self.assertTrue(analyze_track(track, window)["excused"])
        late = analyze_track(track, {"duration": {"max": 0.2}})
        self.assertTrue(late["contract"]["violations"])


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(PropMotionTests)
    sys.exit(0 if unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful() else 1)
