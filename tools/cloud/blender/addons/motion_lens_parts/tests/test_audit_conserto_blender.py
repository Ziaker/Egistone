"""Um teste para cada defeito que a auditoria da 1.2 achou nas correções, no golpe, no exagero e no botão da IA."""
from __future__ import annotations

import math
import os
import sys
from types import SimpleNamespace
import unittest

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import bpy  # noqa: E402
from mathutils import Euler, Vector  # noqa: E402

import motion_lens  # noqa: E402
from motion_lens_parts import fixes  # noqa: E402
from motion_lens_parts.exaggeration import analyze_exaggeration, run_agent_animation_pipeline  # noqa: E402
from motion_lens_parts.fixes.action_utils import get_bone_fcurves  # noqa: E402
from motion_lens_parts.models import Issue  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.tests.test_auditoria import Base, plane, shader  # noqa: E402
from motion_lens_parts.ui import ML_PT_issues  # noqa: E402

M = "mixamorig:"


def key(ob, path: str, frame: int, value) -> None:
    setattr(ob, path, value)
    ob.keyframe_insert(path, frame=frame)


class Bench(Base):
    def setUp(self):
        super().setUp()
        for name in ("strike_target", "smear_guide"):
            setattr(self.scene, "motion_lens_" + name, "")
        for name, value in (("strike_effectors", "RightHand"), ("strike_frames", 4), ("hold_frames", 2), ("smear_shape", "RIBBON"), ("smear_width", 0.12),
                            ("smear_bones", "RightHand,LeftHand"), ("smear_frame_start", 1), ("smear_frame_end", 41), ("smear_frame_step", 1),
                            ("smear_min_speed", 0.01), ("exaggeration_strength", 0.25), ("smear_use_tail", True)):
            setattr(self.scene, "motion_lens_" + name, value)

    def new(self, name: str | None = None, rig: str = "mixamo", **options):
        """O rig e o mapa dele. Com nome, a Action começa vazia; sem nome, é a limpa dos outros testes."""
        make = {"mixamo": fixtures.make_mixamo_rig, "alien": fixtures.make_custom_alien_tail_rig, "ue": fixtures.make_ue_mannequin_rig}[rig]
        arm = make(**({"with_mesh": False, **options} if rig == "mixamo" else options))
        rig_map = motion_lens.resolve_rig(arm)
        if name:
            arm.animation_data.action = bpy.data.actions.new(name)
        else:
            fixtures.make_clean_motion_action(arm, rig_map)
        return arm, rig_map

    def world(self, arm, bone: str, frame: int, tail: bool = False) -> Vector:
        self.scene.frame_set(frame)
        bpy.context.view_layer.update()
        return arm.matrix_world @ (arm.pose.bones[bone].tail if tail else arm.pose.bones[bone].head)

    def fix(self, arm, rig_map, fix_id: str, bone: str, frame: int, end: int | None = None, kind: str = "pop", **data):
        issue = Issue(frame=frame, frame_end=end, kind=kind, bone=bone, score=1.0, detail="", metadata=data)
        return fixes.FIX_HANDLERS[fix_id]["fn"](bpy.context, arm, arm.animation_data.action, rig_map, issue)

    def curve(self, arm, bone: str, channel: str, index: int):
        return next(fc for fc in get_bone_fcurves(arm.animation_data.action, bone, channel) if fc.array_index == index)

    def place(self, arm, bone: str, frame: int, point) -> None:
        """Põe a cabeça do osso num ponto do mundo e grava."""
        self.scene.frame_set(frame)
        bpy.context.view_layer.update()
        pb = arm.pose.bones[bone]
        world = arm.matrix_world @ pb.matrix
        world.translation = point
        pb.matrix = arm.matrix_world.inverted() @ world
        pb.keyframe_insert("location", frame=frame)


class LoopTests(Bench):
    def walk(self, **options):
        """Caminhada de 2 m para a frente, com um braço diferente no último quadro."""
        arm, rig_map = self.new(**options)
        for f in range(1, 34):
            self.place(arm, M + "Hips", f, (0.0, -2.0 * (f - 1) / 32, 0.95))
        arm_bone = arm.pose.bones[M + "RightArm"]
        self.scene.frame_set(33)
        turned = arm_bone.rotation_euler.copy()
        turned.x += 0.5
        key(arm_bone, "rotation_euler", 33, turned)
        return arm, rig_map

    def test_closing_a_walk_keeps_the_ground_it_covered(self):
        """loop_desfaz_passos: no Mixamo o passo está no Z local do quadril, e o conserto o levava de volta ao começo."""
        arm, rig_map = self.walk()
        self.fix(arm, rig_map, "fix_loop_close", "RightHand", 33)
        for f in range(27, 34):
            self.assertAlmostEqual(self.world(arm, M + "Hips", f).y, -2.0 * (f - 1) / 32, places=3)
        raised = self.curve(arm, M + "RightArm", "rotation_euler", 0)
        self.assertAlmostEqual(raised.evaluate(33), raised.evaluate(1), places=4)

    def test_a_free_foot_walks_with_the_body(self):
        """loop_desfaz_passos, no controle de um pé IK: ele não é filho do quadril, mas anda com ele."""
        arm, rig_map = self.walk(free_ik_feet=True)
        for f in range(1, 34):
            self.place(arm, M + "LeftFoot", f, (0.11, -2.0 * (f - 1) / 32, 0.09))
        self.fix(arm, rig_map, "fix_loop_close", "RightHand", 33)
        self.assertAlmostEqual(self.world(arm, M + "LeftFoot", 33).y, -2.0, places=3)

    def test_the_same_pose_needs_no_closing(self):
        """loop_desfaz_passos: q e -q, ou 0 e 360 graus, são a mesma pose, e o osso rodopiava no fim do ciclo."""
        arm, rig_map = self.new("Volta")
        side, spine, other = (arm.pose.bones[M + n] for n in ("LeftArm", "Spine", "RightArm"))
        side.rotation_mode = 'QUATERNION'
        poses = {}
        for f in range(1, 34):
            pose = Euler((0.4 * math.sin(math.tau * (f - 1) / 32), 0, 0.3)).to_quaternion()
            poses[f] = pose
            key(side, "rotation_quaternion", f, -pose if f > 16 else pose)
            key(spine, "rotation_euler", f, (0, math.tau * (f - 1) / 32, 0))
            key(other, "rotation_euler", f, (0.5 * (f == 33), 0, 0))
        self.fix(arm, rig_map, "fix_loop_close", "RightHand", 33)
        for f in range(27, 34):
            self.scene.frame_set(f)
            self.assertGreater(abs(side.rotation_quaternion.normalized().dot(poses[f])), 0.99999, f)
            self.assertAlmostEqual(spine.rotation_euler.y, math.tau * (f - 1) / 32, places=4)
        self.scene.frame_set(33)
        self.assertAlmostEqual(other.rotation_euler.x, 0.0, places=4)


class ContactTests(Bench):
    def test_the_foot_stays_when_the_object_itself_moves(self):
        """pe_objeto_anda: a matriz do objeto era lida uma vez só, no quadro em que a cena estava."""
        for current in (1, 17, 33):
            fixtures.reset_scene()
            arm, rig_map = self.new("Anda", free_ik_feet=True)
            for f in range(1, 34):
                key(arm, "location", f, (0, -(f - 1) / 32, 0))
            for f in range(1, 34):
                self.place(arm, M + "LeftFoot", f, (0.11, -0.3 * min(1, max(0, (f - 4) / 8)), 0.09))
            self.scene.frame_set(current)
            self.fix(arm, rig_map, "fix_foot_pin", "LeftFoot", 4, 12, stance_start=1, stance_end=33)
            for f in (1, 4, 12, 20, 33):
                self.assertAlmostEqual(self.world(arm, M + "LeftFoot", f).y, 0.0, places=3, msg=f"cena em f{current}, pe em f{f}")

    def test_the_foot_of_a_leg_without_ik_stays_too(self):
        arm, rig_map = self.new("Anda")
        leg = arm.pose.bones[M + "LeftLeg"]
        for f in range(1, 22):
            key(arm, "location", f, (0, -0.1 * (f - 1) / 20, 0))
            key(leg, "rotation_euler", f, (0.3, 0, 0))
        self.scene.frame_set(20)
        self.fix(arm, rig_map, "fix_foot_pin", "LeftFoot", 1, 21, stance_start=1, stance_end=21)
        start = self.world(arm, M + "LeftFoot", 1)
        for f in (6, 11, 16, 21):
            self.assertLess((self.world(arm, M + "LeftFoot", f) - start).length, 0.003, f)

    def bend(self, arm, bones, frame: int) -> tuple[float, float]:
        """Ângulo da junta e quanto ela sai da reta para a frente do personagem (-Y), em metros."""
        a, b, c = (self.world(arm, M + n, frame) for n in bones)
        middle = a + (c - a) * ((b - a).dot(c - a) / (c - a).length_squared)
        return math.degrees((a - b).angle(c - b)), middle.y - b.y

    def test_the_knee_bends_to_its_own_side(self):
        """joelho_ao_contrario: o eixo estava com o sinal trocado, e o joelho passava de reto e quebrava para trás."""
        for side in ("Left", "Right"):
            for angle in (-4.75, -12.0):            # quase reto, ainda para a frente; e já passado, 176 graus para trás
                with self.subTest(side=side, angle=angle):
                    fixtures.reset_scene()
                    arm, rig_map = self.new("Estica")
                    bones = [side + n for n in ("UpLeg", "Leg", "Foot")]
                    for f in range(1, 34):
                        key(arm.pose.bones[M + bones[1]], "rotation_euler", f, (math.radians(angle) if 10 <= f <= 20 else 0.2, 0, 0))
                    self.assertGreater(self.bend(arm, bones, 15)[0], 175.0)
                    self.fix(arm, rig_map, "fix_hyperextension", side + "Knee", 10, 20)
                    degrees, forward = self.bend(arm, bones, 15)
                    self.assertAlmostEqual(degrees, 168.0, delta=0.5)
                    self.assertGreater(forward, 0.03)

    def test_a_straight_rest_pose_learns_the_side_from_the_action(self):
        """joelho_ao_contrario, num rig com o repouso reto: quem diz o lado é o quadro mais dobrado, no joelho de gente e no de ave."""
        bones = ["LeftUpLeg", "LeftLeg", "LeftFoot"]
        for side, rest in ((1, 0.03), (1, -0.03), (-1, 0.03), (-1, -0.03)):       # quase reto, ainda do lado certo ou já passado
            with self.subTest(side=side, rest=rest):
                fixtures.reset_scene()
                arm, rig_map = self.new("Estica")
                bpy.ops.object.mode_set(mode='EDIT')
                for bone, end in (("LeftUpLeg", "tail"), ("LeftLeg", "head")):
                    setattr(arm.data.edit_bones[M + bone], end, (0.11, 0.0, 0.52))
                bpy.ops.object.mode_set(mode='OBJECT')
                for f in range(1, 34):
                    key(arm.pose.bones[M + "LeftLeg"], "rotation_euler", f, (side * (rest if 10 <= f <= 20 else 0.6), 0, 0))
                self.assertGreater(side * self.bend(arm, bones, 5)[1], 0.03)
                self.fix(arm, rig_map, "fix_hyperextension", "LeftKnee", 10, 20)
                self.assertGreater(side * self.bend(arm, bones, 15)[1], 0.03)


class CurveTests(Bench):
    def test_a_pirouette_is_not_a_flip(self):
        """euler_apaga_giro: 360 graus em 19 quadros é giro; só o salto de um quadro é troca de volta."""
        arm, rig_map = self.new("Pirueta")
        for f, v in ((1, 0), (20, math.tau), (25, math.tau), (26, 0), (33, 0)):
            key(arm.pose.bones[M + "Spine"], "rotation_euler", f, (0, v, 0))
        curve = self.curve(arm, M + "Spine", "rotation_euler", 1)
        spin = [curve.evaluate(f) for f in range(1, 26)]
        self.fix(arm, rig_map, "fix_euler_filter", "Spine", 26, kind="euler_flip")
        for f, value in enumerate(spin, 1):
            self.assertAlmostEqual(curve.evaluate(f), value, places=4)
        self.assertAlmostEqual(curve.evaluate(26), math.tau, places=4)
        self.assertAlmostEqual(curve.evaluate(33), math.tau, places=4)

    def poses(self):
        """Animação por poses: o braço segura -0,4 de f21 a f39 em chave CONSTANT."""
        arm, rig_map = self.new("Poses")
        for f, v in ((1, 0), (20, 0.8), (21, -0.4), (40, 0.4), (50, 0.4)):
            key(arm.pose.bones[M + "LeftArm"], "rotation_euler", f, (0, 0, v))
        curve = self.curve(arm, M + "LeftArm", "rotation_euler", 2)
        curve.keyframe_points[2].interpolation = 'CONSTANT'
        return arm, rig_map, curve

    def test_a_held_pose_stays_held(self):
        """segurada_vira_rampa: a última chave do conserto virava BEZIER, e a segurada derivava até a próxima pose."""
        for fix_id, kind, first in (("fix_pop_smooth", "pop", 24), ("fix_spacing_ease", "tangente", 21), ("fix_arc_smooth", "arco_reto", 23)):
            with self.subTest(fix_id):
                fixtures.reset_scene()
                arm, rig_map, curve = self.poses()
                self.fix(arm, rig_map, fix_id, "LeftHand", *((18, 23) if kind == "arco_reto" else (21, None)), kind=kind)
                for f in range(first, 40):
                    self.assertAlmostEqual(curve.evaluate(f), -0.4, places=4, msg=f)

    def test_a_local_fix_leaves_the_rest_of_the_curve_alone(self):
        """segurada_vira_rampa: com poucas chaves Bezier, a curva mudava também longe da janela."""
        arm, rig_map = self.new("Poucas")
        for f, v in ((1, 0), (20, 0.8), (21, -0.8), (50, 0.4)):
            key(arm.pose.bones[M + "LeftArm"], "rotation_euler", f, (0, 0, v))
        curve = self.curve(arm, M + "LeftArm", "rotation_euler", 2)
        before = {f / 2: curve.evaluate(f / 2) for f in range(2, 101)}
        first, last = self.fix(arm, rig_map, "fix_pop_smooth", "LeftHand", 21)["window"]
        for f, value in before.items():
            if not first < f < last:
                self.assertAlmostEqual(curve.evaluate(f), value, places=3, msg=f)

    def test_a_curve_modifier_counts_once(self):
        arm, rig_map = self.new("Modificador")
        for f, v in ((1, 0), (15, 0.3), (16, 1.2), (17, 0.3), (33, 0)):
            key(arm.pose.bones[M + "LeftArm"], "rotation_euler", f, (0, 0, v))
        curve = self.curve(arm, M + "LeftArm", "rotation_euler", 2)
        extra = curve.modifiers.new('GENERATOR')
        extra.use_additive, extra.coefficients = True, (0.5, 0.0)
        ends = curve.evaluate(13), curve.evaluate(19)
        self.fix(arm, rig_map, "fix_pop_smooth", "LeftHand", 16)
        self.assertAlmostEqual(curve.evaluate(13), ends[0], places=4)
        self.assertAlmostEqual(curve.evaluate(19), ends[1], places=4)
        self.assertFalse(extra.mute)

    def test_a_pop_next_to_a_quaternion_sign_change_does_not_whirl(self):
        """O mesmo defeito do loop: a âncora do outro lado com o sinal trocado levava o miolo pelo zero."""
        arm, rig_map = self.new("Sinal")
        bone = arm.pose.bones[M + "LeftArm"]
        bone.rotation_mode = 'QUATERNION'
        for f in range(1, 34):
            pose = Euler((0.0, 0.0, 0.3 + 0.01 * f + 0.8 * (f == 16))).to_quaternion()
            key(bone, "rotation_quaternion", f, -pose if f > 16 else pose)
        self.fix(arm, rig_map, "fix_pop_smooth", "LeftHand", 16)
        for f in range(13, 20):
            self.scene.frame_set(f)
            expected = Euler((0.0, 0.0, 0.3 + 0.01 * f)).to_quaternion()
            self.assertGreater(abs(bone.rotation_quaternion.normalized().dot(expected)), 0.999, f)


class LimbTests(Bench):
    def pop(self, twist: bool):
        arm, _ = self.new("Vazia", rig="ue")
        if twist:
            bpy.ops.object.mode_set(mode='EDIT')
            for name in ("upperarm", "lowerarm"):
                parent = arm.data.edit_bones[name + "_l"]
                bone = arm.data.edit_bones.new(name + "_twist_01_l")
                bone.head, bone.tail, bone.parent = parent.head, (parent.head + parent.tail) / 2, parent
            bpy.ops.object.mode_set(mode='OBJECT')
        rig_map = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rig_map)
        self.scene.frame_set(16)
        turned = arm.pose.bones["upperarm_l"].rotation_euler.copy()
        turned.z += 0.9
        key(arm.pose.bones["upperarm_l"], "rotation_euler", 16, turned)
        return arm, rig_map

    def test_twist_bones_do_not_hide_the_arm(self):
        """torcao_ue: o osso de torção contava como segundo membro, e a busca parava antes do braço que tem as chaves."""
        for twist in (False, True):
            with self.subTest(twist=twist):
                fixtures.reset_scene()
                arm, rig_map = self.pop(twist)
                found = self.fix(arm, rig_map, "fix_pop_smooth", "LeftHand", 16)
                self.assertEqual(found["bones"], ["hand_l", "lowerarm_l", "upperarm_l"])
                steps = [(self.world(arm, "hand_l", f) - self.world(arm, "hand_l", f - 1)).length for f in range(2, 34)]
                self.assertLess(max(steps), 0.08)

    def test_a_fix_that_changes_nothing_is_refused(self):
        """torcao_ue: o botão dizia que terminou e deixava ativa uma cópia igual à original."""
        arm, _ = self.new("Parado")
        for f in range(1, 34):
            key(arm, "location", f, (0.0, 0.02 * f + (0.6 if f >= 16 else 0.0), 0.0))       # quem pula é o objeto, não um osso
        action, actions = arm.animation_data.action, set(bpy.data.actions)
        issue = next(i for i in motion_lens.analyze_motion(use_cache=False).all_issues if i.kind == "pop")
        for operator in (bpy.ops.motionlens.apply_fix, bpy.ops.motionlens.preview_fix):
            with self.assertRaisesRegex(RuntimeError, "nao achou o que mudar"):
                operator(issue_id=issue.id, fix_id="fix_pop_smooth")
            self.assertEqual((arm.animation_data.action, set(bpy.data.actions)), (action, actions))
            self.assertIsNone(fixes.get_preview_session())


class OverlapTests(Bench):
    def gap(self, arm, bone: str) -> float:
        return (self.world(arm, bone, 1, tail=True) - self.world(arm, bone, 33, tail=True)).length

    def test_a_tail_that_closes_the_cycle_still_closes(self):
        """overlap_abre_loop: atrasar a curva congelava o começo, e o fim não encontrava mais o início."""
        arm, rig_map = self.new(rig="alien")
        tail = rig_map.chains["Tail"][1:]
        fixtures.inject_stiff_synchronous_tail(arm, tail)
        self.scene.motion_lens_profile_preset = "LOCOMOTION"
        self.fix(arm, rig_map, "fix_chain_overlap", "Tail", 1, kind="sem_overlap")
        self.assertLess(self.gap(arm, tail[-1]), 1e-3)
        self.assertGreater((self.world(arm, tail[-1], 9, tail=True) - self.world(arm, tail[-1], 1, tail=True)).length, 0.05)
        # Fora do perfil de ciclo, o gesto não pode começar com o próprio fim
        fixtures.reset_scene()
        arm, rig_map = self.new(rig="alien")
        fixtures.inject_stiff_synchronous_tail(arm, tail)
        start = self.curve(arm, tail[0], "rotation_euler", 0).evaluate(1)
        self.fix(arm, rig_map, "fix_chain_overlap", "Tail", 1, kind="sem_overlap")
        for f in (1, 2, 3):
            self.assertAlmostEqual(self.curve(arm, tail[0], "rotation_euler", 0).evaluate(f), start, places=4)

    def test_a_full_turn_and_a_flipped_quaternion_also_close(self):
        arm, rig_map = self.new("Gira", rig="alien")
        tail = rig_map.chains["Tail"][1:]
        arm.pose.bones[tail[1]].rotation_mode = 'QUATERNION'
        for f in range(1, 34):
            turn = math.tau * (f - 1) / 32
            key(arm.pose.bones[tail[0]], "rotation_euler", f, (0, turn, 0))
            key(arm.pose.bones[tail[1]], "rotation_quaternion", f, Euler((0, turn, 0)).to_quaternion() if f <= 16 else -Euler((0, turn - math.tau, 0)).to_quaternion())
        self.scene.motion_lens_profile_preset = "LOCOMOTION"
        self.fix(arm, rig_map, "fix_chain_overlap", "Tail", 1, kind="sem_overlap")
        for bone, delay in ((tail[0], 2), (tail[1], 4)):
            for f in (1, 2, 5, 20, 33):
                self.scene.frame_set(f)
                bpy.context.view_layer.update()
                expected = Euler((0, math.tau * (f - 1 - delay) / 32, 0)).to_quaternion()
                self.assertGreater(abs(arm.pose.bones[bone].matrix_basis.to_quaternion().dot(expected)), 0.9999, (bone, f))

    def test_a_tail_made_from_nothing_closes_the_cycle(self):
        arm, rig_map = self.new("Trote", rig="alien")
        for f in range(1, 34):
            phase = math.tau * (f - 1) / 32
            key(arm.pose.bones["z_hub_0"], "location", f, (0.05 * math.sin(phase), 0.03 * math.sin(2 * phase), 0))
        self.scene.motion_lens_profile_preset = "LOCOMOTION"
        self.fix(arm, rig_map, "fix_chain_overlap", "Tail", 1, kind="sem_overlap")
        self.assertLess(self.gap(arm, rig_map.chains["Tail"][-1]), 1e-3)

    def test_rejecting_leaves_the_tail_as_it_was(self):
        """A cauda sem chaves ficava torta: a Action original não tem como devolver a pose dela."""
        arm, rig_map = self.new("Corpo", rig="alien")
        tail = rig_map.chains["Tail"][1:]
        for f in range(1, 34):
            key(arm.pose.bones["z_hub_0"], "location", f, (0.1 * math.sin(f / 5), 0.02, 0))
        self.scene.frame_set(12)
        issue = next(i for i in motion_lens.analyze_motion(use_cache=False).all_issues if "fix_chain_overlap" in i.fix_ids)
        fixes.preview_fix(issue_id=issue.id)
        self.assertGreater(max(abs(v) for b in tail for v in arm.pose.bones[b].rotation_euler), 0.01)
        arm.pose.bones[tail[0]].location.x = 0.25                   # posado à mão durante o preview
        fixes.reject_preview_fix()
        self.assertEqual([tuple(arm.pose.bones[b].rotation_euler) for b in tail], [(0.0, 0.0, 0.0)] * len(tail))
        self.assertAlmostEqual(arm.pose.bones[tail[0]].location.x, 0.25)


class SessionTests(Bench):
    def test_renaming_the_original_does_not_lose_it(self):
        """A sessão guardava o nome, e Rejeitar deixava o rig sem Action nenhuma."""
        arm, action = self.rig()
        fixes.preview_fix()
        action.name, arm.name = "Corrida", "Heroi"
        self.assertEqual(fixes.reject_preview_fix(), "Corrida")
        self.assertEqual(arm.animation_data.action, action)

    def test_the_subframe_survives(self):
        arm, action = self.rig()
        for name in ("preview_fix", "reject_fix", "apply_fix", "optimize_closed_loop", "create_smear", "create_exaggeration_variants"):
            with self.subTest(name):
                self.scene.frame_set(7, subframe=0.5)
                getattr(bpy.ops.motionlens, name)()
                self.assertEqual((self.scene.frame_current, self.scene.frame_subframe), (7, 0.5))
                if name != "preview_fix":
                    arm.animation_data.action = action

    def test_jumping_without_an_analysis_answers_in_words(self):
        motion_lens.clear_last_analysis()
        with self.assertRaises(RuntimeError) as caught:
            bpy.ops.motionlens.jump_to_issue()
        self.assertNotIn("Traceback", str(caught.exception))

    def test_only_a_rig_shows_the_fix_buttons(self):
        """Em malha sem rig, os botões do alerta de cor sempre recusavam."""
        class Layout:
            def __init__(self, seen):
                self.seen = seen

            def operator(self, name, **_options):
                self.seen.append(name)
                return SimpleNamespace()

            def __getattr__(self, _name):
                return lambda *_args, **_options: self

            def __setattr__(self, name, value):
                self.__dict__[name] = value

        def buttons() -> list[str]:
            seen = []
            motion_lens.analyze_motion(use_cache=False)
            self.scene.motion_lens_issue_filter = "ALL"
            context = SimpleNamespace(scene=self.scene, region=SimpleNamespace(width=300),
                                      preferences=SimpleNamespace(system=SimpleNamespace(ui_scale=1.0)))
            ML_PT_issues.draw(SimpleNamespace(layout=Layout(seen)), context)
            return seen

        self.rig()
        self.assertIn("motionlens.apply_fix", buttons())
        fixtures.reset_scene()
        card = plane()
        shader(card, (0.1, 0.1, 0.8), (0.9, 0.2, 0.1), 33)
        bpy.context.view_layer.objects.active = card
        seen = buttons()
        self.assertIn("motionlens.jump_to_issue", seen)
        self.assertNotIn("motionlens.apply_fix", seen)


class StrikeTests(Bench):
    def punch(self):
        """Soco que acelera o tempo todo, encosta em f15 e para seco."""
        arm, _ = self.new("Soco")
        for f, v in enumerate([0.0] * 10 + [0.02, 0.08, 0.24, 0.6, 1.3] + [1.3] * 15, 1):
            key(arm.pose.bones[M + "RightArm"], "rotation_euler", f, (0, 0, v))
        return arm

    def test_a_punch_that_accelerates_until_contact_is_not_accused(self):
        """golpe_veredito: a velocidade era lida no quadro seguinte ao contato, já freado."""
        self.punch()
        found = motion_lens.analyze_strike()
        self.assertEqual((found["contact"], found["hold"]), (15, 15))
        self.assertGreater(found["accel"], 1.5)
        self.assertNotIn("SEM ACELERACAO", found["text"])

    def test_the_timing_shortens_a_baked_strike(self):
        """impacto: com uma chave por quadro, o botão esticava o último quadro em vez de encurtar o bote."""
        arm, _ = self.new()
        for f in range(1, 34):
            v = f / 10 if f <= 10 else (1 - 2.2 * ((f - 10) / 10) ** 2 if f <= 20 else -1.2)
            key(arm.pose.bones[M + "RightArm"], "rotation_euler", f, (0, 0, v))
        before = motion_lens.analyze_strike()
        self.assertEqual((before["windup"], before["contact"]), (11, 20))
        source = self.curve(arm, M + "RightArm", "rotation_euler", 2)
        done = motion_lens.apply_impact()
        after = motion_lens.analyze_strike()
        self.assertEqual((done["windup"], done["contact"], done["hold_end"]), (11, 15, 17))
        self.assertLessEqual(after["strike"], 4)
        self.assertGreaterEqual(after["accel"], 1.0)
        self.assertGreaterEqual(after["hold"], 2)
        curve = self.curve(arm, M + "RightArm", "rotation_euler", 2)
        self.assertTrue(all(k.co.x == round(k.co.x) for k in curve.keyframe_points))
        for f in range(20, 34):                                     # o que vem depois do contato só mudou de lugar
            self.assertAlmostEqual(curve.evaluate(f - 3), source.evaluate(f), places=4)

    def test_the_hold_stops_every_channel(self):
        """impacto: o quadril, com chaves só nas pontas, seguia deslizando durante a segurada."""
        arm, _ = self.new("Soco")
        for f, v in ((1, 0), (10, 1), (20, -1.2), (33, 0)):
            key(arm.pose.bones[M + "RightArm"], "rotation_euler", f, (0, 0, v))
        for f, v in ((1, 0), (33, 0.6)):
            key(arm.pose.bones[M + "Hips"], "location", f, (v, 0, 0))
        slide = self.curve(arm, M + "Hips", "location", 0)
        self.scene.motion_lens_hold_frames = 6
        done = motion_lens.apply_impact()
        hands = [self.world(arm, M + "RightHand", f) for f in range(done["contact"], done["hold_end"] + 1)]
        self.assertEqual(len(hands), 7)
        self.assertLess(max((h - hands[0]).length for h in hands), 1e-4)
        new = self.curve(arm, M + "Hips", "location", 0)
        for f in range(1, 11):
            self.assertAlmostEqual(new.evaluate(f), slide.evaluate(f), places=4)
        self.assertAlmostEqual(new.evaluate(done["contact"]), slide.evaluate(20), places=4)

    def test_a_moving_target_is_read_in_every_frame(self):
        """O contato mudava com o quadro em que a cena estava."""
        arm, _ = self.new()
        target = bpy.data.objects.new("Alvo", None)
        self.scene.collection.objects.link(target)
        for f in range(1, 34):
            key(target, "location", f, (5 - 0.2 * f, 0, 1.4))
        self.scene.motion_lens_strike_target = "Alvo"
        found = set()
        for f in (1, 10, 20, 33):
            self.scene.frame_set(f)
            found.add(motion_lens.analyze_strike()["contact"])
        gaps = {f: (self.world(arm, M + "RightHand", f) - Vector((5 - 0.2 * f, 0, 1.4))).length for f in range(1, 34)}
        self.assertEqual(found, {min(gaps, key=gaps.get)})

    def test_a_wrong_target_name_is_told(self):
        self.new()
        self.scene.motion_lens_strike_target = "Alvu"
        with self.assertRaisesRegex(RuntimeError, "Alvu"):
            motion_lens.analyze_strike()
        self.scene.motion_lens_strike_target = M + "Head"           # a dica do campo diz que osso também vale
        self.assertEqual(motion_lens.analyze_strike()["contact_status"], "ALVO_GEOMETRICO")


class ExaggerationTests(Bench):
    def swing(self, last: int = 65):
        """Braços e punhos balançam lisos, uma chave por quadro."""
        arm, _ = self.new("Longa")
        self.scene.frame_end = last
        for f in range(1, last + 1):
            phase = math.tau * (f - 1) / 32
            for side, start in (("Right", 0.0), ("Left", math.pi)):
                key(arm.pose.bones[f"{M}{side}Arm"], "rotation_euler", f, (0.1 * math.sin(phase + start), 0, 0.6 * math.sin(phase + start)))
                key(arm.pose.bones[f"{M}{side}Hand"], "rotation_euler", f, (0.5 * math.sin(phase + start), 0, 0))
        return arm

    def shake(self, action, bone: str, index: int) -> float:
        """A maior mudança de velocidade de um quadro para o outro."""
        curve = next(fc for fc in get_bone_fcurves(action, bone, "rotation_euler") if fc.array_index == index)
        v = [curve.evaluate(f) for f in range(1, 66)]
        return max(abs(c - 2 * b + a) for a, b, c in zip(v, v[1:], v[2:]))

    def test_the_step_does_not_make_variants_shake(self):
        """exagero_ziguezague: com Passo maior que 1, só um quadro em cada dois era exagerado."""
        arm = self.swing()
        source = arm.animation_data.action
        self.scene.motion_lens_smear_bones, self.scene.motion_lens_smear_frame_end = "RightArm,LeftArm", 65
        limit = 2.0 * self.shake(source, M + "RightArm", 2)
        for step in (1, 2, 4):
            self.scene.motion_lens_smear_frame_step = step
            arm.animation_data.action = source
            for name in motion_lens.create_exaggeration_variants()["actions"]:
                self.assertLess(self.shake(bpy.data.actions[name], M + "RightArm", 2), limit, (step, name))
        self.scene.motion_lens_smear_frame_step = 1
        arm.animation_data.action = source
        limit = 2.0 * self.shake(source, M + "RightHand", 0)
        for name in run_agent_animation_pipeline()["variants"]["actions"]:
            self.assertLess(self.shake(bpy.data.actions[name], M + "RightHand", 0), limit, name)

    def test_speed_per_frame_does_not_depend_on_the_step(self):
        self.swing()
        self.scene.motion_lens_smear_bones, self.scene.motion_lens_smear_frame_end = "RightHand", 65
        peaks = []
        for step in (1, 2, 4):
            self.scene.motion_lens_smear_frame_step = step
            peaks.append(analyze_exaggeration()["candidates"][0]["peak_m_per_frame"])
        self.assertLess(max(peaks) / min(peaks), 1.15)

    def test_planted_feet_stay_when_the_hips_turn(self):
        """O giro do quadril era exagerado com os pés no chão, e eles andavam até 17 cm."""
        arm, _ = self.new()
        for f in range(1, 34):
            a = 0.35 * math.sin(math.tau * (f - 1) / 32)
            key(arm.pose.bones[M + "Hips"], "rotation_euler", f, (a, 0, 0))
            key(arm.pose.bones[M + "Hips"], "location", f, (0, 0, 0))
            for side in ("Left", "Right"):
                key(arm.pose.bones[f"{M}{side}UpLeg"], "rotation_euler", f, (-a, 0, 0))
        self.scene.motion_lens_smear_bones, self.scene.motion_lens_exaggeration_strength = "Hips,LeftHand", 0.5
        walked = lambda: max((self.world(arm, M + "LeftFoot", f) - self.world(arm, M + "LeftFoot", 1)).to_2d().length for f in range(1, 34))
        before = walked()
        for name in motion_lens.create_exaggeration_variants()["actions"]:
            arm.animation_data.action = bpy.data.actions[name]
            self.assertLess(walked(), before + 0.005, name)

    def test_the_foot_does_not_jump_when_it_leaves_the_ground(self):
        arm, _ = self.new(free_ik_feet=True)
        for f in range(1, 34):
            t = min(1.0, max(0.0, (f - 10) / 12))
            self.place(arm, M + "LeftFoot", f, (0.11, 0.4 - 0.8 * t * t * (3 - 2 * t), 0.09 + 0.15 * math.sin(math.pi * t)))
        fastest = lambda: max((self.world(arm, M + "LeftFoot", f) - self.world(arm, M + "LeftFoot", f - 1)).length for f in range(2, 34))
        self.scene.motion_lens_smear_bones, self.scene.motion_lens_exaggeration_strength = "LeftFoot", 0.5
        before = fastest()
        arm.animation_data.action = bpy.data.actions[motion_lens.create_exaggeration_variants()["actions"][2]]
        self.assertLess(fastest(), 1.75 * before)                   # 1,75 é o exagero da Extrema


class SmearTests(Bench):
    def run_foot(self, direction):
        arm, _ = self.new("Corre", free_ik_feet=True)
        for f in range(1, 11):
            self.place(arm, M + "LeftFoot", f, Vector((0.11, 0.0, 0.5)) + 0.1 * (f - 1) * Vector(direction))
        self.scene.motion_lens_smear_use_tail, self.scene.motion_lens_smear_bones = False, "LeftFoot"
        return arm

    def fade(self, ob) -> list[float]:
        """O valor que o degradê do material lê em cada vértice."""
        nodes = ob.data.materials[0].node_tree.nodes
        ramp = next(n for n in nodes if n.type == 'VALTORGB')
        source = ramp.inputs[0].links[0].from_node
        self.assertEqual(source.type, 'ATTRIBUTE')
        return [v.value for v in ob.data.attributes[source.attribute_name].data]

    def test_the_fade_follows_the_path_in_any_direction(self):
        """degrade_invertido: o degradê seguia o X da caixa da malha, e para -X ficava forte na cauda e sumia no pé."""
        for direction in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 1, 0)):
            for shape in ("RIBBON", "TUBE", "CONE", "DROP", "BLADE", "ARC", "ECHO", "HULL"):
                with self.subTest(direction=direction, shape=shape):
                    fixtures.reset_scene()
                    arm = self.run_foot(direction)
                    start, end = self.world(arm, M + "LeftFoot", 1), self.world(arm, M + "LeftFoot", 10)
                    self.scene.motion_lens_smear_shape, self.scene.motion_lens_smear_width = shape, 0.03
                    ob = bpy.data.objects[motion_lens.create_smear_meshes(animated=False)["objects"][0]]
                    fades = self.fade(ob)
                    self.assertEqual(len(fades), len(ob.data.vertices))
                    near = lambda p: min(range(len(fades)), key=lambda i: (ob.data.vertices[i].co - p).length)
                    self.assertLess(fades[near(start)], 0.01)
                    self.assertGreater(fades[near(end)], 0.99)

    def test_a_vertical_trail_does_not_twist(self):
        """Sem câmera, o lado de uma fita vertical saía do ruído de arredondamento: ela cruzava a si mesma a cada ponto."""
        for shape, ring in (("RIBBON", 2), ("TUBE", 8)):
            with self.subTest(shape=shape):
                fixtures.reset_scene()
                self.run_foot((0, 0, 1))
                self.scene.motion_lens_smear_shape = shape
                points = [v.co for v in bpy.data.objects[motion_lens.create_smear_meshes()["objects"][0]].data.vertices]
                sides = [(points[i] - points[i + ring // 2]).normalized() for i in range(0, len(points), ring)]
                self.assertGreater(min(side.dot(sides[0]) for side in sides), 0.99)

    def jump(self):
        """Quatro membros que só se mexem de f14 a f18."""
        arm, _ = self.new("Pula", free_ik_feet=True)
        for side, x in (("Left", 1), ("Right", -1)):
            for f, v in ((1, 0), (14, 0), (18, 1), (33, 1)):
                key(arm.pose.bones[f"{M}{side}Arm"], "rotation_euler", f, (0, 0, x * v))
                key(arm.pose.bones[f"{M}{side}Foot"], "location", f, (0.3 * x * v, 0.2 * v, 0))
        return arm

    def test_the_ai_button_keeps_the_panel_settings(self):
        """ia_deixa_rastro"""
        self.jump()
        mine = {"smear_bones": "Head", "smear_frame_start": 3, "smear_frame_end": 30, "smear_frame_step": 1, "smear_width": 0.5, "smear_min_speed": 0.02,
                "smear_shape": "CONE", "exaggeration_strength": 0.8}
        for name, value in mine.items():
            setattr(self.scene, "motion_lens_" + name, value)
        kept = {name: getattr(self.scene, "motion_lens_" + name) for name in mine}
        done = run_agent_animation_pipeline()
        self.assertEqual({name: getattr(self.scene, "motion_lens_" + name) for name in mine}, kept)
        self.assertEqual(done["decision"]["shape"], "HULL")         # o que ele escolheu está no resultado

    def test_the_hull_shows_only_while_something_moves(self):
        """ia_deixa_rastro: a casca do tamanho do rig ficava visível a animação inteira."""
        self.jump()
        self.scene.motion_lens_smear_shape, self.scene.motion_lens_smear_bones = "HULL", "RightHand,LeftHand,RightFoot,LeftFoot"
        self.scene.motion_lens_smear_min_speed = 0.03
        ob = bpy.data.objects[motion_lens.create_smear_meshes()["objects"][0]]
        shown = []
        for f in range(1, 34):
            self.scene.frame_set(f)
            shown += [f] * (not ob.hide_render)
        self.assertGreaterEqual(shown[0], 13)
        self.assertLessEqual(shown[-1], 19)

    def test_a_refusal_of_the_ai_button_changes_nothing(self):
        """ia_deixa_rastro: ao recusar, deixava o rig com a cópia polida e o painel com os ajustes dela."""
        arm, rig_map = self.new("Rabo", rig="alien")
        fixtures.inject_stiff_synchronous_tail(arm, rig_map.chains["Tail"][1:])
        action = arm.animation_data.action
        blocks = lambda: {b.name for group in (bpy.data.actions, bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.collections) for b in group}
        before = blocks()
        with self.assertRaisesRegex(RuntimeError, "movimento suficiente"):
            bpy.ops.motionlens.ai_improve_animation()
        self.assertEqual((arm.animation_data.action, blocks()), (action, before))
        self.assertEqual(self.scene.motion_lens_smear_bones, "RightHand,LeftHand")
        self.assertEqual(motion_lens.get_last_analysis().action, "Rabo")

    def test_clearing_spares_what_the_user_put_there(self):
        self.run_foot((1, 0, 0))
        made = motion_lens.create_smear_meshes()["objects"]
        mine = bpy.data.objects.new("MeuObjeto", bpy.data.meshes.new("Minha"))
        bpy.data.collections["ML_Exaggeration"].objects.link(mine)
        self.assertEqual(motion_lens.clear_exaggeration_generated(), len(made))
        self.assertEqual([o.name for o in bpy.data.collections["ML_Exaggeration"].objects], ["MeuObjeto"])

    def test_the_guide_curve_is_told_when_missing_and_shown_the_whole_time(self):
        self.run_foot((1, 0, 0))
        self.scene.motion_lens_smear_guide = "Curvva"
        with self.assertRaisesRegex(RuntimeError, "Curvva"):
            motion_lens.create_smear_meshes()
        curve = bpy.data.curves.new("Guia", 'CURVE')
        curve.splines.new('POLY').points.add(1)
        curve.splines[0].points[1].co = (1, 0, 0, 1)
        self.scene.collection.objects.link(bpy.data.objects.new("Guia", curve))
        self.scene.motion_lens_smear_guide = "Guia"
        self.assertEqual(motion_lens.create_smear_meshes()["bursts"][0]["window"], [1, 10])


if __name__ == "__main__":
    motion_lens.register()
    suite = unittest.defaultTestLoader.loadTestsFromModule(sys.modules["__main__"])
    sys.exit(0 if unittest.TextTestRunner(verbosity=1).run(suite).wasSuccessful() else 1)
