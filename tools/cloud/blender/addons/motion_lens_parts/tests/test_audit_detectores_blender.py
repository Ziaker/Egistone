"""Auditoria dos detectores de personagem: um movimento feito por fórmula, com a verdade conhecida, e o veredito que ele tem de receber.

    blender --background --factory-startup --python-exit-code 1 --python test_audit_detectores_blender.py
"""
from __future__ import annotations

from collections import Counter
import math
import os
import sys
import unittest

import bpy
import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import motion_lens  # noqa: E402
from motion_lens_parts.analyzers.balance_collision import _segment_distance_batch_np  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402


FRONT, LEFT, UP = np.array([0.0, -1.0, 0.0]), np.array([1.0, 0.0, 0.0]), np.array([0.0, 0.0, 1.0])


def smooth(x: float) -> float:
    x = min(1.0, max(0.0, x))
    return x * x * (3.0 - 2.0 * x)


def limb(a, c, long_a: float, long_b: float, toward):
    """Joelho ou cotovelo: dois ossos de comprimento fixo entre `a` e `c`, dobrando para `toward`."""
    axis = c - a
    reach = float(np.linalg.norm(axis))
    axis = axis / reach
    reach = min(reach, (long_a + long_b) * 0.9999)
    along = (long_a ** 2 - long_b ** 2 + reach ** 2) / (2.0 * reach)
    side = toward - axis * float(np.dot(toward, axis))
    return a + axis * along + side / np.linalg.norm(side) * math.sqrt(max(long_a ** 2 - along ** 2, 0.0))


def body(hips, feet, hands) -> dict:
    pose = {"Hips": np.array(hips, float)}
    for name, z in (("Spine", 0.17), ("Chest", 0.37), ("Neck", 0.52), ("Head", 0.60)):
        pose[name] = pose["Hips"] + UP * z
    for side, sign, foot, hand in (("Left", 1, feet[0], hands[0]), ("Right", -1, feet[1], hands[1])):
        pose[side + "UpLeg"], pose[side + "Foot"] = pose["Hips"] + LEFT * 0.11 * sign, np.array(foot, float)
        pose[side + "Leg"] = limb(pose[side + "UpLeg"], pose[side + "Foot"], 0.455, 0.455, FRONT)
        pose[side + "Arm"], pose[side + "Hand"] = pose["Hips"] + LEFT * 0.18 * sign + UP * 0.5, np.array(hand, float)
        pose[side + "ForeArm"] = limb(pose[side + "Arm"], pose[side + "Hand"], 0.27, 0.26, -FRONT)
    return pose


def stand(t: float = 0.0, hips=None, left_foot=0.0, hands=None) -> dict:
    """Em pé, respirando 1 cm. `left_foot` desloca o pé esquerdo."""
    ground = UP * (0.92 + 0.01 * math.sin(2.0 * math.pi * t / 3.0)) if hips is None else hips
    hands = hands or (ground + LEFT * 0.27 + UP * 0.02 + FRONT * 0.05, ground - LEFT * 0.27 + UP * 0.02 + FRONT * 0.05)
    return body(ground, (LEFT * 0.11 + UP * 0.09 + left_foot, -LEFT * 0.11 + UP * 0.09), hands)


def walk(t: float, cycle: float = 1.0, step: float = 0.60, in_place: bool = False, slip: float = 0.0) -> dict:
    """Passo sem defeito: o pé apoiado (60% do ciclo) não se mexe no chão; no ar, acelera e freia. `slip`: metros que o esquerdo escorrega."""
    pace = 2.0 * step / cycle

    def foot(phase: float, sign: int, extra: float = 0.0):
        turn = math.floor(t / cycle + phase)
        u = t / cycle + phase - turn
        x, z = pace * cycle * (turn - phase + 0.3), 0.0
        if u >= 0.6:
            w = (u - 0.6) / 0.4
            x, z = x + pace * cycle * (10 * w ** 3 - 15 * w ** 4 + 6 * w ** 5), 0.15 * math.sin(math.pi * w)
        return FRONT * (x + extra - (pace * t if in_place else 0.0)) + LEFT * 0.11 * sign + UP * (0.09 + z)

    hips = FRONT * (0.0 if in_place else pace * t) + UP * (0.88 + 0.015 * math.cos(4.0 * math.pi * t / cycle))
    swing = 0.22 * math.cos(2.0 * math.pi * t / cycle)
    slid = slip * (smooth((t - 1.1) / 0.4) - smooth((t - 1.65) / 0.3))
    return body(hips, (foot(0.0, 1, slid), foot(0.5, -1)),
                (hips + LEFT * 0.27 + UP * 0.04 - FRONT * swing, hips - LEFT * 0.27 + UP * 0.04 + FRONT * swing))


def rig_of(move, seconds: float, fps: int = 24, scale: float = 1.0, turn: float = 0.0, lift: float = 0.0):
    """Um osso solto por junta, com a chave de `move(segundos)` em todo quadro."""
    fixtures.reset_scene()
    motion_lens.clear_sample_cache()
    scene = bpy.context.scene
    scene.render.fps, scene.render.fps_base = fps, 1.0
    count = round(seconds * fps) + 1
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    spin = np.array([[c, -s, 0.0], [s, c, 0.0], [0.0, 0.0, 1.0]])
    poses = [move(i / fps) for i in range(count)]
    paths = {role: np.array([spin @ pose[role] * scale + UP * lift for pose in poses]) for role in poses[0]}
    arm = fixtures._create_armature_from_spec(
        "Boneco", [(role, tuple(p[0]), tuple(p[0] + FRONT * 0.1 * scale), None, False) for role, p in paths.items()])
    action = arm.animation_data.action = bpy.data.actions.new("Formula")
    rest = {role: arm.data.bones[role].matrix_local.to_3x3().inverted() for role in paths}
    for role, points in paths.items():
        local = np.array([rest[role] @ fixtures.Vector(p - points[0]) for p in points])
        for axis in range(3):
            curve = action.fcurve_ensure_for_datablock(arm, f'pose.bones["{role}"].location', index=axis)
            curve.keyframe_points.add(count)
            curve.keyframe_points.foreach_set("co", np.column_stack((np.arange(count) + 1, local[:, axis])).ravel())
            curve.keyframe_points.foreach_set("interpolation", [1] * count)
            curve.update()
    return arm, action


def judge(move=None, seconds: float = 2.0, profile: str = "LOCOMOTION", **scene):
    if move is not None:
        rig_of(move, seconds, **scene)
    return motion_lens.analyze_motion(profile=profile, use_cache=False)


def kinds(result) -> dict:
    return dict(Counter(issue.kind for issue in result.all_issues))


def details(result, kind: str) -> list[str]:
    return [issue.detail for issue in result.all_issues if issue.kind == kind]


def key(pose_bone, path: str, frame: int, value) -> None:
    setattr(pose_bone, path, value)
    pose_bone.keyframe_insert(path, frame=frame)


class DetectorTestCase(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
            motion_lens.register()

    def setUp(self):
        fixtures.reset_scene()
        bpy.context.scene.render.fps = 24
        bpy.context.scene.motion_lens_ground_z = 0.0

    def rig(self, make=fixtures.make_mixamo_rig):
        arm = make()
        arm.animation_data.action = bpy.data.actions.new("Acao")
        roles = motion_lens.resolve_rig(arm)
        return arm, roles, lambda role: arm.pose.bones[roles.bone_for(role)]


class Walking(DetectorTestCase):
    def test_a_clean_walk_has_no_pops(self):
        """O pé que acelera e freia no passo é rápido, não é salto; a mão que pula 20 cm em um quadro continua sendo."""
        for profile in ("LOCOMOTION", "CUSTOM"):
            self.assertNotIn("pop", kinds(judge(walk, 3.0, profile)))
        self.assertGreater(judge(walk, 3.0).overall_score, 99.0)

        def jump(t):
            pose = stand(t)
            pose["LeftHand"] = pose["LeftHand"] + UP * (0.2 if abs(t - 1.0) < 1e-6 else 0.0)
            return pose
        self.assertEqual({i.frame for i in judge(jump).all_issues if i.kind == "pop" and i.bone == "LeftHand"}, {25, 26})

    def test_a_fast_swing_that_eases_is_not_a_pop(self):
        """Braço que gira 60 graus em 10 quadros, com ease nas duas pontas."""
        _, _, bone = self.rig()
        for frame in range(1, 28):
            swing = smooth((frame - 9) / 10.0)
            key(bone("LeftArm"), "rotation_euler", frame, (math.radians(60.0 * swing), 0.0, math.radians(60.0 * swing)))
        found = kinds(judge(profile="CUSTOM"))
        self.assertFalse({"pop", "tangente"} & set(found), found)

    def test_walking_is_not_losing_balance(self):
        """Em todo passo o centro passa à frente e atrás do pé de apoio. Parado e inclinado 30 cm continua acusado."""
        self.assertNotIn("equilibrio", kinds(judge(walk, 3.0)))
        self.assertEqual(kinds(judge(lambda t: stand(t, hips=UP * 0.88 + FRONT * 0.30))).get("equilibrio"), 1)

    def test_a_cycle_in_place_is_the_same_walk(self):
        """O ciclo que o jogo toca enquanto move o personagem recebe os mesmos alertas de quem anda pela cena."""
        for slip in (0.0, 0.15):
            moving = judge(lambda t: walk(t, slip=slip))
            in_place = judge(lambda t: walk(t, slip=slip, in_place=True))
            self.assertEqual(kinds(in_place), kinds(moving))
            self.assertEqual("deslizamento" in kinds(in_place), slip > 0.0)
            self.assertAlmostEqual(in_place.overall_score, moving.overall_score, delta=0.1)
        self.assertIn("1.20 m/s", in_place.target["notes"][0])
        self.assertAlmostEqual(in_place.positions["Hips"][-1].y, 0.0, places=4)      # a medida devolvida é a da cena

    def test_a_cycle_may_stop_before_repeating_the_first_pose(self):
        def run(t):
            return walk(t, cycle=0.6, step=0.8, in_place=True)
        self.assertNotIn("loop_quebrado", kinds(judge(run, 0.6 - 1.0 / 30.0, fps=30)))

        def broken(t):
            pose = run(t)
            pose["LeftHand"] = pose["LeftHand"] + UP * 0.5 * t
            return pose
        self.assertIn("loop_quebrado", kinds(judge(broken, 0.6 - 1.0 / 30.0, fps=30)))


class Invariance(DetectorTestCase):
    def test_the_frame_rate_does_not_change_the_verdict(self):
        def robot(t):       # vai e volta sem ease, meio segundo para cada lado
            hips = UP * 0.92
            return stand(hips=hips, hands=(hips + LEFT * 0.27, np.array([-0.3, -0.2, 0.9 + 0.35 * abs((t % 1.0) - 0.5) * 2.0])))

        wanted = ("pop", "falta_ease", "reversao", "arco", "deslizamento", "equilibrio")
        for move in (walk, lambda t: walk(t, slip=0.15), robot):
            seen = {fps: {k: v for k, v in kinds(judge(move, fps=fps)).items() if k in wanted} for fps in (24, 30, 60)}
            self.assertTrue(all(found == seen[24] for found in seen.values()), seen)
        self.assertEqual(seen[24]["falta_ease"], 3)

        def long_slide(t):
            return stand(t, left_foot=FRONT * 0.5 * smooth((t - 0.5) / 0.8))
        scores = [judge(long_slide, fps=fps).category_scores["contacts_weight"].score for fps in (24, 30, 60)]
        self.assertLess(max(scores) - min(scores), 1.0, scores)
        # A 60 q/s aparece o pé que já está saindo do chão: anda 1,5 cm em um quadro, e não é escorregão
        self.assertNotIn("deslizamento", kinds(judge(lambda t: walk(t, cycle=0.7, step=0.7), 2.1, fps=60)))

    def test_the_lag_of_a_tail_is_read_in_time(self):
        """Elos adiantados 1/30 s balançam juntos, e adiantados 1/12 s são arrasto invertido, nas duas taxas."""
        for fps, early, kind in ((24, 1.0 / 30.0, "sem_overlap"), (120, 1.0 / 30.0, "sem_overlap"),
                                 (24, 1.0 / 12.0, "drag_invertido"), (120, 1.0 / 12.0, "drag_invertido")):
            fixtures.reset_scene()
            bpy.context.scene.render.fps = fps
            arm, roles, _ = self.rig(fixtures.make_custom_alien_tail_rig)
            for i in range(2 * fps + 1):
                for link, name in enumerate(roles.chains["Tail"][1:]):
                    key(arm.pose.bones[name], "rotation_euler", i + 1, (0.0, 0.0, 0.35 * math.sin(math.tau * (i / fps + link * early))))
            self.assertEqual([i.kind for i in judge(profile="CUSTOM").all_issues if i.bone == "Tail"], [kind], (fps, early))

    def test_the_distance_between_limbs_at_any_size(self):
        """Dois ossos que se cruzam a 40 graus: em um rig de 1,7 cm eram dados como paralelos."""
        ends = [np.array([point]) for point in ((0.0, 0.0, 0.0), (0.26, 0.0, 0.0), (0.0, -0.17, 0.1), (0.4, 0.17, 0.1))]
        for scale in (1.0, 0.01, 100.0):
            self.assertAlmostEqual(float(_segment_distance_batch_np(*(p * scale for p in ends))[0]) / scale, 0.1, places=6)

    def test_the_size_of_the_rig_does_not_change_the_verdict(self):
        """O mesmo corpo com 1,7 cm, 1,7 m e 170 m (rig importado em centímetros)."""
        for move in (walk, lambda t: walk(t, slip=0.15)):
            real = judge(move)
            for scale in (0.01, 100.0):
                other = judge(move, scale=scale)
                self.assertEqual(kinds(other), kinds(real), scale)
                self.assertAlmostEqual(other.overall_score, real.overall_score, delta=0.1)

    def test_the_silhouette_follows_the_character(self):
        """Mãos juntas no peito fecham a silhueta, e mãos abertas não, para onde quer que ele olhe."""
        def hands(x, y):
            return lambda t: stand(hips=UP * 0.92, hands=tuple(
                LEFT * x * sign + FRONT * y + UP * (1.22 + 0.03 * math.sin(3.0 * t)) for sign in (1, -1)))
        for turn in (0, 45, 90, 180):
            self.assertIn("silhueta_fechada", kinds(judge(hands(0.04, 0.30), 1.0, turn=turn)), turn)
            self.assertNotIn("silhueta_fechada", kinds(judge(hands(0.35, 0.05), 1.0, turn=turn)), turn)

    def test_float_noise_does_not_break_tangents(self):
        """A raiz que anda no objeto, e não no quadril, muda as posições em 0,2 micrômetro: os alertas são os mesmos."""
        on_hips = kinds(judge(walk, 3.0, "CUSTOM"))
        arm, action = rig_of(lambda t: walk(t, in_place=True), 3.0)
        for axis in range(3):
            curve = action.fcurve_ensure_for_datablock(arm, "location", index=axis)
            for i in range(73):
                curve.keyframe_points.insert(i + 1, (FRONT * 1.2 * i / 24.0)[axis]).interpolation = 'LINEAR'
        self.assertEqual(kinds(judge(profile="CUSTOM")), on_hips)


class Feet(DetectorTestCase):
    def test_one_bad_frame_does_not_hide_a_slide(self):
        """O pé escorrega 50 cm; em um quadro, antes disso, ele afunda 6 cm."""
        def slide(t, dip):
            return stand(t, left_foot=FRONT * 0.5 * smooth((t - 0.8) / 0.8) - UP * (dip if abs(t - 0.25) < 0.01 else 0.0))
        for dip in (0.0, 0.06):
            self.assertIn("deslizamento", kinds(judge(lambda t: slide(t, dip), profile="CUSTOM")), dip)

    def test_feet_that_never_touch_the_ground_are_not_scored(self):
        """Personagem em cima de um piso a 1 m com o Chao Z em 0: antes, Contatos dava 100 sem ter medido nada."""
        def slide(t):
            return stand(t, left_foot=FRONT * 0.5 * smooth((t - 0.5) / 0.8))
        pillar = judge(slide, lift=1.0).category_scores["contacts_weight"]
        self.assertIsNone(pillar.score)
        self.assertIn("Chao Z", pillar.reason)
        bpy.context.scene.motion_lens_ground_z = 1.0
        self.assertIn("deslizamento", kinds(judge(slide, lift=1.0)))


class Bones(DetectorTestCase):
    def test_a_knee_that_bends_backwards(self):
        for degrees, wrong in ((50, False), (-50, True)):
            fixtures.reset_scene()
            _, _, bone = self.rig()
            for frame in range(1, 26):
                key(bone("LeftUpLeg"), "rotation_euler", frame, (0.0, math.radians(3.0 * frame), 0.0))      # a perna girar para fora não é defeito
                key(bone("LeftLeg"), "rotation_euler", frame, (math.radians(degrees) * smooth(frame / 25.0), 0.0, 0.0))
            found = details(judge(profile="CUSTOM"), "hiperextensao")
            self.assertEqual(any("para tras" in text for text in found), wrong, found)

    def test_a_tail_that_only_whips_its_tip_is_not_stiff(self):
        for swing, stiff in ((0.0, True), (0.35, False)):
            fixtures.reset_scene()
            arm, roles, bone = self.rig(fixtures.make_custom_alien_tail_rig)
            tip = arm.pose.bones[roles.chains["Tail"][-1]]
            for i in range(49):
                key(bone("Hips"), "location", i + 1, (0.1 * math.sin(math.tau * i / 24.0), 0.0, 0.0))
                key(tip, "rotation_euler", i + 1, (0.0, 0.0, swing * math.sin(math.tau * i / 24.0 - 1.0)))
            self.assertEqual("sem_overlap" in kinds(judge(profile="CUSTOM")), stiff)

    def test_old_euler_curves_do_not_judge_a_quaternion_bone(self):
        _, _, bone = self.rig()
        for frame, degrees in ((1, 170), (12, 170), (13, -170), (25, -170)):
            key(bone("LeftArm"), "rotation_euler", frame, (math.radians(degrees), 0.0, 0.0))
        self.assertIn("euler_flip", kinds(judge(profile="CUSTOM")))
        bone("LeftArm").rotation_mode = 'QUATERNION'
        for frame in range(1, 26):
            key(bone("LeftArm"), "rotation_quaternion", frame, (1.0, 0.05 * math.sin(frame / 8.0), 0.0, 0.0))
        self.assertNotIn("euler_flip", kinds(judge(profile="CUSTOM")))

    def test_gimbal_reads_the_pose_of_the_bone_itself(self):
        """O eixo do meio parado a 88 graus trava o osso, com ou sem chave nele. Se só o corpo gira, o osso não travou nada."""
        middle = math.radians(88.0)
        _, _, bone = self.rig()
        bone("LeftForeArm").rotation_euler = (0.0, middle, 0.0)
        for frame in range(1, 26):
            bone("LeftForeArm").rotation_euler = (0.1 * frame, middle, 0.0)
            bone("LeftForeArm").keyframe_insert("rotation_euler", index=0, frame=frame)
        self.assertEqual([i.bone for i in judge(profile="CUSTOM").all_issues if i.kind == "gimbal_lock"], ["LeftForeArm"])

        fixtures.reset_scene()
        _, _, bone = self.rig()
        for frame in range(1, 26):
            key(bone("LeftForeArm"), "rotation_euler", frame, (0.0, middle, 0.0))
            key(bone("Hips"), "rotation_euler", frame, (0.0, 0.05 * frame, 0.0))
        self.assertNotIn("gimbal_lock", kinds(judge(profile="CUSTOM")))


if __name__ == "__main__":
    outcome = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(0 if outcome.wasSuccessful() else 1)
