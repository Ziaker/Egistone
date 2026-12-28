"""Um teste para cada defeito que a revisão dos consertos achou.

    blender --background --factory-startup --python-exit-code 1 --python test_audit_revisao_blender.py
"""
from __future__ import annotations

import math
import os
import sys
import unittest
from unittest import mock

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import bpy  # noqa: E402
from mathutils import Matrix  # noqa: E402

import motion_lens  # noqa: E402
from motion_lens_parts import dtw, sampler, viewport_overlay  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.fixes import action_utils  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.tests.test_audit_cor_blender import BLUE, RED, Bench, animate  # noqa: E402
from motion_lens_parts.throw.blender_io import _double, _points, track_from_object  # noqa: E402


class ColorTests(Bench):
    def test_a_card_seen_edge_on_is_measured_from_another_side(self):
        """Carta deitada ou de perfil, sem câmera na cena ou com uma que a vê de quina, sumia da medida."""
        self.stage(3)
        eye = bpy.data.objects.new("Olho", bpy.data.cameras.new("Olho"))
        eye.location, eye.rotation_euler = (0, -8, 0), (math.pi / 2, 0, 0)
        self.scene.collection.objects.link(eye)
        turns = {"frente": Matrix(), "deitada": Matrix.Rotation(math.pi / 2, 4, 'X'), "perfil": Matrix.Rotation(math.pi / 2, 4, 'Z')}
        for camera in (None, eye):
            for pose, turn in turns.items():
                with self.subTest(pose, camera=bool(camera)):
                    self.scene.camera = camera
                    ob, _nt, bsdf, _out = self.card()
                    ob.data.transform(turn)
                    animate(bsdf.inputs["Base Color"], [(1, RED), (3, BLUE)])
                    self.ends(ob, "#ff0000", "#0000ff")
                    bpy.data.objects.remove(ob)
        self.assertEqual([o.name for o in self.scene.objects], ["Olho"])         # a câmera temporária não ficou

    def test_a_lying_card_that_travels_stays_in_view(self):
        self.stage(5)
        ob, _nt, bsdf, _out = self.card()
        ob.data.transform(Matrix.Rotation(math.pi / 2, 4, 'X'))
        animate(bsdf.inputs["Base Color"], [(1, RED), (5, BLUE)])
        for frame, x in ((1, -30.0), (5, 30.0)):
            ob.location.x = x
            ob.keyframe_insert("location", frame=frame)
        result = self.read(ob)
        self.assertGreater(min(result["coverage"]), 0.05)
        self.ends(ob, "#ff0000", "#0000ff")

    def test_fast_hue_that_went_all_the_way_round_is_closed(self):
        for last, open_ in ((1.0, False), (0.5, True)):
            ob, nt, bsdf, _out = self.card()
            hue = nt.nodes.new("ShaderNodeHueSaturation")
            hue.inputs["Color"].default_value = RED
            nt.links.new(hue.outputs[0], bsdf.inputs["Base Color"])
            animate(hue.inputs["Hue"], [(1, 0.0), (24, last)])
            result = self.read(ob, mode="FAST")
            self.assertEqual(result["loop_delta_e"] > 0.14, open_, (last, result["loop_delta_e"]))
            self.assertEqual("cor_loop_aberto" in self.kinds(result), open_)
            bpy.data.objects.remove(ob)

    def test_a_repainted_image_is_read_again(self):
        """Pintar a imagem, sem salvar ou salvando por cima, deixava valendo a cor guardada."""
        self.stage(3)
        ob, nt, bsdf, _out = self.card()
        picture = bpy.data.images.new("Pintura", 4, 4)
        tex, mix = nt.nodes.new("ShaderNodeTexImage"), nt.nodes.new("ShaderNodeHueSaturation")
        tex.image = picture
        nt.links.new(tex.outputs[0], mix.inputs["Color"])
        nt.links.new(mix.outputs[0], bsdf.inputs["Base Color"])
        animate(mix.inputs["Value"], [(1, 1.0), (3, 0.5)])

        def paint(color, stamp=None):
            picture.pixels = list(color) * 16
            if stamp:
                picture.filepath_raw, picture.file_format = os.path.join(self.tmp, "p.png"), 'PNG'
                picture.save()
                os.utime(picture.filepath_raw, (stamp, stamp))
                self.assertFalse(picture.is_dirty)

        for how, stamps in (("sem salvar", (None, None)), ("salva", (1e9, 1.1e9))):
            with self.subTest(how):
                paint(RED, stamps[0])
                self.ends(ob, "#ff0000", "#bc0000", use_cache=True)
                paint(BLUE, stamps[1])
                self.ends(ob, "#0000ff", "#0000bc", use_cache=True)
        cached = self.read(ob, use_cache=True)
        self.assertEqual(cached["color_strip_hex"], self.read(ob, use_cache=True)["color_strip_hex"])


class CurveTests(Bench):
    def test_cutting_an_eased_stretch_keeps_its_drawing(self):
        """Metade de uma EXPO ou BACK não é outra EXPO: cortar no meio mudava o movimento dos dois lados."""
        for kind in ('BEZIER', 'LINEAR', 'CONSTANT', 'EXPO', 'BACK', 'ELASTIC', 'BOUNCE', 'SINE', 'QUART'):
            for easing in ('EASE_IN', 'EASE_OUT', 'EASE_IN_OUT'):
                for cut in (12.0, 13.5):
                    with self.subTest(kind, easing=easing, cut=cut):
                        ob = bpy.data.objects.new("Peca", None)
                        for frame, x in ((1, 0.0), (5, 0.6), (8, 1.0), (20, 4.0), (25, 3.8), (30, 2.0)):
                            ob.location.x = x
                            ob.keyframe_insert("location", index=0, frame=frame)
                        fc, = iter_action_fcurves(ob.animation_data.action)
                        fc.keyframe_points[2].interpolation, fc.keyframe_points[2].easing = kind, easing
                        fc.update()
                        before = [fc.evaluate(f) for f in range(1, 31)]
                        there = fc.evaluate(cut)
                        action_utils.split_curve(fc, cut)
                        self.assertIsNotNone(action_utils.key_at(fc, cut))
                        self.assertAlmostEqual(fc.evaluate(cut), there, places=4)
                        for f, was in enumerate(before, 1):
                            self.assertAlmostEqual(fc.evaluate(f), was, places=4, msg=f"f{f}")
                        bpy.data.objects.remove(ob)


class RigTests(Bench):
    def test_a_custom_property_only_one_action_moves_goes_back_to_its_default(self):
        """A chave IK/FK que só uma das Actions anima ficava com o valor da outra."""
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        rig_map = motion_lens.resolve_rig(arm)
        first = fixtures.make_clean_motion_action(arm, rig_map)
        second = first.copy()
        bone = arm.pose.bones[rig_map.bone_for("LeftArm")]
        bone["ik"], bone["modo"] = 0.25, 3
        bone.id_properties_ui("ik").update(default=0.25)
        arm.animation_data.action = second
        bone["ik"] = 1.0
        bone.keyframe_insert('["ik"]', frame=1)
        dtw.play_action(arm, first, None, (first, second), arm.matrix_basis.copy())
        self.scene.frame_set(1)
        self.assertEqual((bone["ik"], bone["modo"]), (0.25, 3))
        dtw.play_action(arm, second, None, (first, second), arm.matrix_basis.copy())
        self.scene.frame_set(1)
        self.assertEqual(bone["ik"], 1.0)

    def test_the_order_of_the_actions_does_not_change_the_score(self):
        """audit --all-actions: o osso que uma Action mexe e a seguinte não ficava na pose da anterior."""
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        rig_map = motion_lens.resolve_rig(arm)
        first = fixtures.make_clean_motion_action(arm, rig_map)
        first.name = "B_Inteira"
        legs = [rig_map.bone_for(role) for role in ("Hips", "LeftUpLeg", "RightUpLeg")]
        second = first.copy()
        for bag in second.layers[0].strips[0].channelbags:
            for fc in [fc for fc in bag.fcurves if any(f'"{bone}"' in fc.data_path for bone in legs)]:
                bag.fcurves.remove(fc)
        arm.animation_data.action = first
        bone = arm.pose.bones[legs[1]]
        for f in (1, 41):
            bone.rotation_euler = (1.2, 0.0, 0.6)
            bone.keyframe_insert("rotation_euler", frame=f)
        arm.animation_data.action = second
        idle = arm.pose.bones[rig_map.bone_for("Head")]
        idle.location = (0.0, 0.01, 0.0)                         # ajuste à mão, sem chave: continua lá no fim
        scores = {}
        for name in ("A_SemPernas", "C_SemPernas"):            # antes e depois da inteira na ordem do Blender
            second.name = name
            for leg in legs:
                arm.pose.bones[leg].location = arm.pose.bones[leg].rotation_euler = (0.0, 0.0, 0.0)
            bpy.context.view_layer.update()
            code, out = run_cli(["audit", "--target", arm.name, "--all-actions", "--out", self.tmp])
            self.assertEqual(code, 0, out)
            scores[name] = {("sem" if r["action"] == name else "inteira"): (r["overall_score"], r["issue_count"], r["category_scores"]) for r in out["results"]}
            self.assertEqual(arm.animation_data.action, second)
            self.assertAlmostEqual(idle.location.y, 0.01, places=6)
        self.assertEqual(scores["A_SemPernas"], scores["C_SemPernas"])

    def test_auto_live_answers_before_any_analysis(self):
        fixtures.make_clean_motion_action(arm := fixtures.make_mixamo_rig(with_mesh=False), motion_lens.resolve_rig(arm))
        bpy.context.view_layer.objects.active = arm
        motion_lens.unregister()
        motion_lens.register()
        self.scene.motion_lens_live_auto = True
        self.addCleanup(setattr, self.scene, "motion_lens_live_auto", False)
        with mock.patch.object(viewport_overlay, "analyze_motion") as analyzed:
            sampler._run_debounced_live_update()
        analyzed.assert_called_once()


class SceneTests(Bench):
    def test_a_driver_chain_gives_the_whole_interval(self):
        """Lugar <- propriedade <- objeto com chaves: o intervalo parava na propriedade, que não tem curva."""
        ob, _nt, _bsdf, _out = self.card()
        guide = bpy.data.objects.new("Guia", None)
        self.scene.collection.objects.link(guide)
        for frame, x in ((7, 0.0), (19, 3.0)):
            guide.location.x = x
            guide.keyframe_insert("location", index=0, frame=frame)
        ob["anda"] = 0.0
        for owner, path, index, source, read in ((ob, '["anda"]', -1, guide, "location.x"), (ob, "location", 0, ob, '["anda"]')):
            driver = owner.driver_add(path, index).driver
            var = driver.variables.new()
            var.targets[0].id, var.targets[0].data_path = source, read
            driver.expression = var.name
        track = track_from_object(bpy.context, ob)
        first = track.meta["quadro_inicial"]
        self.assertEqual((first, first + len(track) - 1), (7, 19))

    def test_a_switched_off_child_does_not_count(self):
        """A peça filha desligada na cena não é calculada: ficava onde estava e esticava a carta."""
        size = {}
        for off in (False, True):
            ob, _nt, _bsdf, _out = self.card()
            kid = self.card("Filha", 1.0)[0]
            kid.parent, kid.hide_viewport = ob, off
            kid.location = (40.0, 0.0, 0.0)
            bpy.context.view_layer.update()
            size[off] = len(_points(ob, None, _double(ob.matrix_world), bpy.context.evaluated_depsgraph_get()))
            for each in (kid, ob):
                bpy.data.objects.remove(each)
        self.assertEqual(size, {False: 8, True: 4})

    def test_squash_saves_a_blend_even_without_the_extension(self):
        ob, _nt, _bsdf, _out = self.card("Bola")
        for frame, z in ((1, 5.0), (10, 1.0), (20, 5.0)):
            ob.location.z = z
            ob.keyframe_insert("location", index=2, frame=frame)
        path = os.path.join(self.tmp, "cena")
        code, out = run_cli(["squash-create", "--target", "Bola", "--save-blend", path])
        self.assertEqual(code, 0, out)
        self.assertEqual(os.path.normcase(out["blend"]), os.path.normcase(path + ".blend"))
        self.assertTrue(os.path.isfile(path + ".blend"))


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]], verbosity=1)
