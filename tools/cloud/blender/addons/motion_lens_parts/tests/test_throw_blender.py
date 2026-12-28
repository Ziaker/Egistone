"""Alvos, objetos, importação e pilares sem dados, dentro do Blender (itens 5 a 8 e 11 do pedido do criador).

blender --background --factory-startup --python-exit-code 1 --python test_throw_blender.py [-- Classe.teste ...]
"""
from __future__ import annotations

import contextlib
import io
import json
import math
import os
import runpy
import shutil
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Euler, Matrix, Vector
import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import motion_lens  # noqa: E402
from motion_lens_parts import comparison, operators, viewport_overlay  # noqa: E402
from motion_lens_parts.cli import EXIT_OK, EXIT_REGRESSION_OR_SCORE, EXIT_RUNTIME_ERROR, run_cli  # noqa: E402
from motion_lens_parts.common import resolve_target  # noqa: E402
from motion_lens_parts.models import STATUS_NOT_EVALUATED  # noqa: E402
from motion_lens_parts.scoring import compute_scores  # noqa: E402
from motion_lens_parts.tests import fixtures, notas_personagens  # noqa: E402
from motion_lens_parts.throw import blender_io, mathx, synth  # noqa: E402
from motion_lens_parts.throw.analyze import analyze_track  # noqa: E402
from motion_lens_parts.throw.camera import magispelll  # noqa: E402
from motion_lens_parts.throw.track import load_tracks, save_tracks  # noqa: E402


DATA = os.path.join(_HERE, "dados")
GAME_FILES = ("giro_antigo.json", "giro_jogo.json")


def clean() -> None:
    """Uma cena só, vazia, com os valores de fábrica que os testes mexem."""
    main = bpy.data.scenes[0]
    bpy.context.window.scene = main
    for scene in list(bpy.data.scenes)[1:]:
        bpy.data.scenes.remove(scene)
    fixtures.reset_scene()
    main.timeline_markers.clear()
    main.camera = None
    main.render.fps, main.render.fps_base = 24, 1.0
    main.render.resolution_x, main.render.resolution_y = 1080, 1920
    main.render.pixel_aspect_x = main.render.pixel_aspect_y = 1.0
    main.motion_lens_target = main.motion_lens_target_bone = ""
    bpy.data.orphans_purge()
    motion_lens.clear_sample_cache()


def add(name: str, data=None):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def activate(ob) -> None:
    bpy.context.view_layer.objects.active = ob


def card_mesh(name: str = "Placa"):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(-0.5, -0.715, 0.0), (0.5, -0.715, 0.0), (0.5, 0.715, 0.0), (-0.5, 0.715, 0.0)], [], [(0, 1, 2, 3)])
    return mesh


def key(ob, path: str, frames, values, interpolation: str = 'BEZIER') -> None:
    blender_io._key(ob, path, np.asarray(frames, dtype=np.float64), values)
    ad = ob.animation_data
    for curve in motion_lens.iter_action_fcurves(ad.action, ad.action_slot):
        if curve.data_path == path:
            for point in curve.keyframe_points:
                point.interpolation = interpolation
                point.handle_left_type = point.handle_right_type = 'AUTO_CLAMPED'
            curve.update()


def game_camera():
    """Câmera do Magispelll na cena."""
    eye = magispelll()
    data = bpy.data.cameras.new("Jogo")
    data.sensor_fit = 'HORIZONTAL'
    data.lens = 0.5 * data.sensor_width / eye.half
    cam = add("Jogo", data)
    cam.matrix_world = blender_io._matrix(eye.basis, eye.origin)
    bpy.context.scene.camera = cam
    return cam


def throw_scene(fps: int = 60):
    """Arremesso sintético sem esticão: o que uma carta e um osso conseguem repetir igual. Devolve quadros e matrizes."""
    track = synth.make_throw(fps=float(fps), gesture=(900.0, -2600.0), slot=2)
    scene = bpy.context.scene
    scene.render.fps = fps
    frames = np.arange(len(track))
    scene.frame_start, scene.frame_end = 0, len(track) - 1
    scene.timeline_markers.new("Soltar", frame=track.cut - 1)
    game_camera()
    poses = np.tile(np.eye(4), (len(track), 1, 1))
    poses[:, :3, :3] = track.rot * track.size[:, None, None]
    poses[:, :3, 3] = track.pos
    return track, frames, poses


def key_pose(ob, prefix: str, frames, poses, flip: bool = False) -> None:
    """Lugar, rotação e tamanho por quadro. `flip`: q e -q alternados nas F-Curves."""
    quats = mathx.quat_align(mathx.quat_from_matrix(poses[:, :3, :3] / np.linalg.norm(poses[:, :3, 0], axis=1)[:, None, None]))
    if flip:
        quats[1::2] *= -1.0
    key(ob, prefix + "location", frames, poses[:, :3, 3], 'LINEAR')
    key(ob, prefix + "rotation_quaternion", frames, quats, 'LINEAR')
    key(ob, prefix + "scale", frames, np.repeat(np.linalg.norm(poses[:, :3, 0], axis=1)[:, None], 3, axis=1), 'LINEAR')


def rig_card(frames, poses, bones: dict[str, tuple[Vector, Vector]], name: str, carry: str):
    """Armature com ossos de nome livre; `name` leva a placa pela malha deformada ou por parentesco."""
    arm = add("Suporte", bpy.data.armatures.new("Suporte"))
    activate(arm)
    bpy.ops.object.mode_set(mode='EDIT')
    for label, (head, tail) in bones.items():
        bone = arm.data.edit_bones.new(label)
        bone.head, bone.tail, bone.roll = head, tail, 0.7
    bpy.ops.object.mode_set(mode='OBJECT')
    rest = np.array(arm.data.bones[name].matrix_local)
    basis = np.linalg.inv(rest) @ poses @ rest
    arm.pose.bones[name].rotation_mode = 'QUATERNION'
    key_pose(arm, f'pose.bones["{name}"].', frames, basis)
    plate = add("Placa", card_mesh())
    if carry == "malha":
        plate.vertex_groups.new(name=name).add(range(4), 1.0, 'REPLACE')
        plate.modifiers.new("Armature", 'ARMATURE').object = arm
    else:
        plate.parent, plate.parent_type, plate.parent_bone = arm, 'BONE', name
        bpy.context.scene.frame_set(int(frames[0]))
        plate.matrix_world = Matrix(poses[0].tolist())
    activate(arm)
    return arm


class Base(unittest.TestCase):
    def setUp(self):
        clean()

    def assert_same(self, a, b, tol: float = 0.01):
        """Mesma nota geral e por pilar."""
        self.assertEqual({k: v.status for k, v in a.category_scores.items()}, {k: v.status for k, v in b.category_scores.items()})
        for name, x, y in [("geral", a.overall_score, b.overall_score)] + [
            (k, v.score, b.category_scores[k].score) for k, v in a.category_scores.items()
        ]:
            if x is not None:
                self.assertAlmostEqual(x, y, delta=tol, msg=name)


class TargetTests(Base):
    """Nunca outro alvo em silêncio."""

    def test_order_and_announcement(self):
        arm = fixtures.make_mixamo_rig(with_mesh=True)
        body = bpy.data.objects["MixamoArm_Body"]
        card = add("Carta", card_mesh())

        activate(arm)
        t = resolve_target()
        self.assertEqual((t.name, t.type, t.bone, t.character, t.chosen_by), ("MixamoArm", "ARMATURE", None, True, "objeto ativo"))
        activate(body)
        t = resolve_target()
        self.assertEqual(t.name, "MixamoArm")
        self.assertIn("MixamoArm_Body", t.chosen_by)
        # O caso do pedido: uma malha solta ativa e uma única Armature na cena
        activate(card)
        self.assertEqual((resolve_target().name, resolve_target().type), ("Carta", "MESH"))
        self.assertEqual(resolve_target(name="MixamoArm").chosen_by, "nome pedido")
        activate(None)
        t = resolve_target()
        self.assertEqual(t.name, "MixamoArm")
        self.assertIn("unica Armature", t.chosen_by)
        other = add("Outra", bpy.data.armatures.new("Outra"))
        with self.assertRaisesRegex(RuntimeError, "2 Armatures"):
            resolve_target()
        bpy.data.objects.remove(other)

        # Malha deformada que também se move sozinha é ela mesma
        activate(body)
        key(body, "location", [1, 20], [[0, 0, 0], [1, 0, 0]])
        self.assertEqual(resolve_target().name, "MixamoArm_Body")

    def test_bones(self):
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        activate(arm)
        t = resolve_target(bone="mixamorig:LeftHand")
        self.assertEqual((t.bone, t.character), ("mixamorig:LeftHand", False))
        with self.assertRaisesRegex(RuntimeError, "nao tem o osso 'Carta'"):
            resolve_target(bone="Carta")
        with self.assertRaisesRegex(RuntimeError, "nao tem o objeto 'Carta'"):
            resolve_target(name="Carta")
        card = add("Carta", card_mesh())
        with self.assertRaisesRegex(RuntimeError, "nao tem o osso"):
            resolve_target(name="Carta", bone="Hips")
        # Os campos do painel valem quando nada é pedido por fora; o nome pedido não herda o osso do painel
        scene = bpy.context.scene
        scene.motion_lens_target, scene.motion_lens_target_bone = "MixamoArm", "mixamorig:Head"
        activate(card)
        self.assertEqual(resolve_target().label, "MixamoArm/mixamorig:Head")
        self.assertIn("campo Alvo da cena", resolve_target().chosen_by)
        self.assertEqual(resolve_target(name="Carta").label, "Carta")

    def test_single_bone_rig_is_an_object(self):
        _track, frames, poses = throw_scene()
        rig_card(frames, poses, {"Card": (Vector((0, 0, 0)), Vector((0, 0, 1)))}, "Card", "malha")
        t = resolve_target()
        self.assertEqual((t.bone, t.character), ("Card", False))
        self.assertIn("um osso so", t.chosen_by)
        res = motion_lens.analyze_motion()
        self.assertEqual((res.profile, res.rig_map.rig_type, res.target["bone"]), ("PROP_THROW", "object", "Card"))

    def test_target_is_reported_everywhere(self):
        track, frames, poses = throw_scene()
        card = add("Carta", card_mesh())
        card.rotation_mode = 'QUATERNION'
        key_pose(card, "", frames, poses)
        activate(card)
        fixtures_rig = fixtures.make_mixamo_rig(with_mesh=True)
        activate(card)
        res = motion_lens.analyze_motion()
        self.assertEqual((res.target["name"], res.target["type"], res.target["chosen_by"]), ("Carta", "MESH", "objeto ativo"))
        self.assertEqual({k for k, v in res.coverage.items() if isinstance(v, dict) and "status" in v}, set(res.category_scores))
        self.assertEqual(set(res.coverage["avaliado"]) | set(res.coverage["nao_avaliado"]), set(res.category_scores))
        self.assertIn("Alvo: Carta (MESH) | escolhido por: objeto ativo", motion_lens.build_report(analysis=res))
        out = tempfile.mkdtemp(prefix="ml_alvo_")
        self.addCleanup(shutil.rmtree, out, True)
        code, payload = run_cli(["audit", "--out", out])
        self.assertEqual(code, EXIT_OK, payload)
        with open(payload["summary_json"], encoding="utf-8") as handle:
            entry = json.load(handle)["results"][0]
        self.assertEqual((entry["target"]["name"], entry["target"]["chosen_by"]), ("Carta", "objeto ativo"))
        self.assertEqual(entry["target"]["frames"], len(track))
        code, payload = run_cli(["audit", "--target", fixtures_rig.name, "--bone", "nao_existe", "--out", out])
        self.assertEqual(code, EXIT_RUNTIME_ERROR)
        self.assertIn("nao_existe", payload["error"])

    def test_object_profile_needs_one_object(self):
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        fixtures.make_clean_motion_action(arm, motion_lens.resolve_rig(arm))
        with self.assertRaisesRegex(RuntimeError, "informe o osso"):
            motion_lens.analyze_motion(profile="PROP_THROW")
        res = motion_lens.analyze_motion(profile="PROP_THROW", bone="mixamorig:LeftHand")
        self.assertEqual(res.target["bone"], "mixamorig:LeftHand")
        # Pé, equilíbrio e corpo ficam desligados: nenhum detector de personagem fala
        self.assertFalse(res.contacts)
        self.assertFalse({i.kind for i in res.all_issues} & {"equilibrio", "deslizamento", "penetracao", "hiperextensao", "intersecao"})


class TargetFieldTests(Base):
    """Auditoria, achado 1: o que corrige, otimiza, desenha ou exporta usa o campo Alvo, e a mensagem diz o rig."""

    def setUp(self):
        super().setUp()
        self.folder = tempfile.mkdtemp(prefix="ml_campo_")
        self.addCleanup(shutil.rmtree, self.folder, True)
        self.scene = bpy.context.scene
        self.scene.motion_lens_output_dir = self.folder
        self.scene.frame_start, self.scene.frame_end = 1, 41
        self.rigs = []
        for name in ("RigA", "RigB"):
            arm = fixtures.make_mixamo_rig(with_mesh=True)
            arm.name = name
            fixtures.make_clean_motion_action(arm, motion_lens.resolve_rig(arm)).name = f"Mov{name}"
            fixtures.inject_pop(arm, "mixamorig:LeftArm")
            self.rigs.append(arm)
        activate(self.rigs[0])
        self.scene.motion_lens_target = "RigB"

    def said(self, name: str, **options) -> str:
        """Roda o operador e devolve o que ele disse. Os avisos de `bpy.ops` não passam pelo Python."""
        heard = []
        me = SimpleNamespace(report=lambda _kind, words: heard.append(words), **{
            "issue_index": -1, "issue_id": "", "fix_id": "", "write_to_map_prop": False, "force_refresh": False, **options,
        })
        done = getattr(operators, f"ML_OT_{name}").execute(me, bpy.context)
        self.assertEqual(done, {'FINISHED'}, heard)
        return " | ".join(heard)

    def test_fixes_go_to_the_target(self):
        a, b = self.rigs
        ops, before = bpy.ops.motionlens, a.animation_data.action
        ops.analyze()
        issue = next(i for i in motion_lens.get_last_analysis().all_issues if i.fix_ids)
        self.assertIn("RigB", self.said("preview_fix", issue_id=issue.id))
        self.assertIn("RigB", self.said("reject_fix"))
        self.assertEqual(b.animation_data.action.name, "MovRigB")
        ops.preview_fix(issue_id=issue.id)
        self.assertIn("RigB", self.said("accept_fix"))
        self.assertNotEqual(b.animation_data.action.name, "MovRigB")
        b.animation_data.action = bpy.data.actions["MovRigB"]
        self.assertIn("RigB", self.said("apply_fix", issue_id=issue.id))
        b.animation_data.action = bpy.data.actions["MovRigB"]
        self.assertIn("RigB", self.said("optimize_closed_loop"))
        self.assertEqual(motion_lens.get_last_analysis().armature, "RigB")
        self.assertEqual(a.animation_data.action, before)

    def test_tools_name_the_rig(self):
        self.scene.motion_lens_reference_action = "MovRigA"
        self.scene.motion_lens_bones = "LeftHand"
        self.scene.motion_lens_frames = "1,9,17"
        for name in ("analyze", "auto_detect_rig", "ghosts", "trails", "report", "graphs", "skeleton_sheet", "reference_overlay", "pose_diff",
                     "html_report", "save_baseline", "check_baseline", "dtw_compare", "strike", "analyze_exaggeration", "create_smear",
                     "exaggeration_report", "contact_sheet", "silhouette_sheet"):
            with self.subTest(name):
                if name == "check_baseline":
                    self.scene.motion_lens_baseline_path = os.path.join(self.folder, "motion_lens_baseline.json")
                self.assertIn("RigB", self.said(name))
        kept = self.rigs[0].animation_data.action
        for name in ("apply_impact", "match_reference_timing", "create_exaggeration_variants", "ai_improve_animation"):
            with self.subTest(name):
                self.rigs[1].animation_data.action = bpy.data.actions["MovRigB"]
                self.assertIn("RigB", self.said(name))
        self.assertEqual(self.rigs[0].animation_data.action, kept)

    def test_empty_field_keeps_the_old_choice(self):
        self.scene.motion_lens_target = ""
        self.assertEqual(motion_lens.create_trails(bpy.context), len(self.scene.motion_lens_bones.split(",")))
        self.assertIn("RigA", self.said("skeleton_sheet"))
        activate(add("Carta", card_mesh()))
        with self.assertRaisesRegex(RuntimeError, "Selecione um armature"):
            bpy.ops.motionlens.skeleton_sheet()

    def test_field_with_an_object(self):
        card = add("Carta", card_mesh())
        key(card, "location", [1, 20], [[0, 0, 0], [1, 0, 1]])
        self.scene.motion_lens_target = "Carta"
        for name in ("optimize_closed_loop", "preview_fix", "ghosts", "skeleton_sheet", "apply_impact"):
            with self.subTest(name), self.assertRaisesRegex(RuntimeError, r"campo Alvo.*'Carta' \(MESH\)"):
                getattr(bpy.ops.motionlens, name)()
        self.assertEqual(self.rigs[0].animation_data.action.name, "MovRigA")
        # O HTML do objeto não precisa de rig, e o de um rig pedido pelo nome desenha esse rig
        self.assertIn("Carta", self.said("html_report"))
        with open(motion_lens.build_html_report(analysis=motion_lens.analyze_motion(armature_name="RigB"), include_renders=False), encoding="utf-8") as handle:
            self.assertIn("Esqueleto 3 Vistas", handle.read())

    def test_color_goes_to_the_target(self):
        self.scene.motion_lens_color_mode = 'FAST'
        painted = add("Pintada", card_mesh())
        mat = bpy.data.materials.new("Tinta")
        painted.data.materials.append(mat)
        socket = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs["Alpha"]
        for frame, value in ((1, 1.0), (20, 0.2), (41, 0.6)):
            socket.default_value = value
            socket.keyframe_insert("default_value", frame=frame)
        activate(add("Outra", card_mesh()))
        self.scene.motion_lens_target = "Pintada"
        for name in ("analyze_color", "analyze_opacity", "fix_opacity_loop", "apply_texture_fx"):
            with self.subTest(name):
                self.assertIn("Pintada", self.said(name))


class ObjectTests(Base):
    def test_switched_off_object_is_an_error(self):
        """Auditoria, achado 10: o Blender não avalia o que está desligado; antes ele saía como parado."""
        scene = bpy.context.scene

        def scenario(how: str):
            clean()
            game_camera()
            card = add("Carta", card_mesh())
            key(card, "location", [1, 20], [[0, 0, 0], [1, 0, 1]])
            activate(card)
            if how == "colecao":
                away = bpy.data.collections.new("Fora")
                self.addCleanup(lambda: bpy.data.collections.remove(away))
                scene.collection.children.link(away)
                scene.collection.objects.unlink(card)
                away.objects.link(card)
                bpy.context.view_layer.layer_collection.children["Fora"].exclude = True
            elif how in ("ml_dedo", "ml_slot"):
                other = add("Guia")
                card[how], other.hide_viewport = "Guia", True
            elif how == "olho":
                card.hide_set(True)
            else:
                card.hide_viewport = True
            return card

        for how, name in (("monitor", "Carta"), ("colecao", "Carta"), ("ml_dedo", "Guia"), ("ml_slot", "Guia")):
            card = scenario(how)
            with self.subTest(how):
                with self.assertRaisesRegex(RuntimeError, f"'{name}' esta desligado na cena"):
                    blender_io.track_from_object(bpy.context, card)
                out = tempfile.mkdtemp(prefix="ml_off_")
                self.addCleanup(shutil.rmtree, out, True)
                code, payload = run_cli(["audit", "--target", "Carta", "--out", out])
                self.assertEqual(code, EXIT_RUNTIME_ERROR, payload)
        # Só escondido no olho, ou puxado por quem está ligado, o Blender avalia: continua medido
        self.assertEqual(len(blender_io.track_from_object(bpy.context, scenario("olho"))), 20)
        card = scenario("monitor")
        add("Quem puxa").constraints.new('COPY_LOCATION').target = card
        self.assertGreater(np.ptp(blender_io.track_from_object(bpy.context, card).pos[:, 0]), 0.9)

        clean()
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        fixtures.make_clean_motion_action(arm, motion_lens.resolve_rig(arm))
        arm.hide_viewport = True
        with self.assertRaisesRegex(RuntimeError, "desligado na cena"):
            motion_lens.analyze_motion(armature_name=arm.name)

    def test_interval_covers_what_pulls_the_object(self):
        """Auditoria, achado 7: restrição, driver e faixa NLA também mexem no alvo e contam no intervalo."""
        scene = bpy.context.scene
        scene.frame_start, scene.frame_end = 1, 42

        def spinning(name: str = "Carta"):
            card = add(name, card_mesh())
            key(card, "rotation_euler", [1, 10], [[0, 0, 0], [0, 0, 1]])
            return card

        def interval(ob, bone=None):
            track = blender_io.track_from_object(bpy.context, ob, bone)
            first = track.meta["quadro_inicial"]
            return first, first + len(track) - 1

        guide = add("Guia")
        key(guide, "location", [1, 60], [[0, 0, 0], [3, 0, 0]])
        card = spinning()
        rule = card.constraints.new('COPY_LOCATION')
        rule.target = guide
        self.assertEqual(interval(card), (1, 60))
        rule.mute = True
        self.assertEqual(interval(card), (1, 10))
        # Alvo que não se mexe não estica o intervalo
        still = add("Parado")
        key(still, "location", [1, 90], [[0, 0, 0], [0, 0, 0]])
        rule.mute, rule.target = False, still
        self.assertEqual(interval(card), (1, 10))

        # Pai preso a quem anda
        parent = add("Pai")
        parent.constraints.new('COPY_LOCATION').target = guide
        kid = spinning("Filha")
        kid.parent = parent
        self.assertEqual(interval(kid), (1, 60))

        # Curva como trilho: quem anda é o eval_time dela
        rail = add("Trilho", bpy.data.curves.new("Trilho", 'CURVE'))
        rail.data.eval_time = 0.0
        rail.data.keyframe_insert("eval_time", frame=1)
        rail.data.eval_time = 100.0
        rail.data.keyframe_insert("eval_time", frame=70)
        rider = spinning("Passageira")
        rider.constraints.new('FOLLOW_PATH').target = rail
        self.assertEqual(interval(rider), (1, 70))

        # Drivers: por transformação e por propriedade
        for kind, name in (('TRANSFORMS', "Por lugar"), ('SINGLE_PROP', "Por valor")):
            driven = spinning(name)
            driver = driven.driver_add("location", 0).driver
            var = driver.variables.new()
            var.type, var.targets[0].id = kind, guide
            if kind == 'SINGLE_PROP':
                var.targets[0].data_path = "location.x"
            driver.type = 'AVERAGE'
            self.assertEqual(interval(driven), (1, 60), kind)

        # Osso preso por IK a um alvo de fora: o osso de cima também anda
        arm = add("Braco", bpy.data.armatures.new("Braco"))
        activate(arm)
        bpy.ops.object.mode_set(mode='EDIT')
        up = arm.data.edit_bones.new("Cima")
        up.head, up.tail = (0, 0, 0), (0, 0.2, 1)
        low = arm.data.edit_bones.new("Baixo")
        low.head, low.tail, low.parent = up.tail, (0, 0, 2), up
        bpy.ops.object.mode_set(mode='OBJECT')
        arm.pose.bones["Baixo"].constraints.new('IK').target = guide
        self.assertEqual(interval(arm, "Cima"), (1, 60))

        # Faixa NLA deslocada, em vez de Action ativa: vale onde ela está na cena
        def strip_of(name: str, start: int):
            ob = add(name, card_mesh())
            key(ob, "location", np.arange(1, 41), np.column_stack((np.linspace(0, 2, 40), np.zeros(40), np.zeros(40))), 'LINEAR')
            action, slot = ob.animation_data.action, ob.animation_data.action_slot
            ob.animation_data.action = None
            strip = ob.animation_data.nla_tracks.new().strips.new("Faixa", start, action)
            strip.action_slot = slot
            return ob, strip

        moved, strip = strip_of("Na faixa", 45)
        self.assertEqual(interval(moved), (45, 84))
        track = blender_io.track_from_object(bpy.context, moved)
        self.assertAlmostEqual(track.pos[-1][0] - track.pos[0][0], 2.0, places=4)
        self.assertNotIsInstance(track, blender_io.SceneTrack)          # chave em todo quadro: nada a ler entre eles
        strip.scale = 2.0
        self.assertEqual(interval(moved), (45, round(strip.frame_end)))
        self.assertIsInstance(blender_io.track_from_object(bpy.context, moved), blender_io.SceneTrack)
        moved.animation_data.nla_tracks[0].mute = True
        self.assertEqual(interval(moved), (1, 42))

    def test_measures_are_real(self):
        ball = add("Bola")
        ball.empty_display_size = 0.25
        key(ball, "location", [1, 21], [[0.0, 0.0, 0.0], [2.0, 0.0, 0.0]], 'LINEAR')
        key(ball, "rotation_euler", [1, 21], [[0.0, 0.0, 0.0], [0.0, 0.0, math.radians(90.0)]], 'LINEAR')
        activate(ball)
        bpy.context.scene.frame_set(7, subframe=0.25)
        before = {k: len(getattr(bpy.data, k)) for k in ("objects", "actions", "meshes", "cameras", "scenes")}
        res = motion_lens.analyze_motion()
        self.assertEqual((bpy.context.scene.frame_current, round(bpy.context.scene.frame_subframe, 3)), (7, 0.25))
        self.assertEqual(before, {k: len(getattr(bpy.data, k)) for k in before})
        self.assertEqual(res.frames, list(range(1, 22)))
        np.testing.assert_allclose(res.speed["Bola"][1:], 0.1, atol=1e-6)
        np.testing.assert_allclose(res.acceleration["Bola"], 0.0, atol=1e-6)
        track = blender_io.track_from_object(bpy.context, ball)
        total = np.degrees(np.sum(np.linalg.norm(mathx.rotation_steps(track.quats), axis=1)))
        self.assertAlmostEqual(total, 90.0, places=3)
        np.testing.assert_allclose(track.size_m, (0.5, 0.5))
        self.assertTrue(any("nao tem malha" in note for note in res.target["notes"]))
        self.assertTrue(any("Sem camera" in note for note in res.target["notes"]))

    def test_object_and_free_bone_same_score(self):
        """Item 7: objeto comum e osso de nome livre com o mesmo movimento dão a mesma nota."""
        bones = {
            "Mesa": (Vector((2, 0, 0)), Vector((2, 1, 0))),
            "Carta do jogador": (Vector((0.4, -0.3, 0.8)), Vector((0.1, 0.5, 1.3))),
            "Fita_7": (Vector((-2, 0, 0)), Vector((-2, 0, 2))),
        }

        def as_object():
            card = add("Carta", card_mesh())
            card.rotation_mode = 'QUATERNION'
            key_pose(card, "", frames, poses)
            activate(card)
            return {}

        def as_bone(carry, chosen):
            rig_card(frames, poses, chosen, "Carta do jogador", carry)
            return {"bone": "Carta do jogador"}

        results = {}
        for label, build in {
            "objeto": as_object,
            "osso que deforma a malha": lambda: as_bone("malha", bones),
            "osso que carrega a malha": lambda: as_bone("filha", bones),
            "rig de um osso so": lambda: as_bone("malha", {"Carta do jogador": bones["Carta do jogador"]}),
        }.items():
            clean()
            track, frames, poses = throw_scene()
            results[label] = motion_lens.analyze_motion(**build())
        one = results.pop("objeto")
        for label, other in results.items():
            with self.subTest(label):
                a = np.array([p[:] for p in next(iter(one.positions.values()))])
                b = np.array([p[:] for p in next(iter(other.positions.values()))])
                np.testing.assert_allclose(a, b, atol=5e-6)
                self.assert_same(one, other)
                self.assertEqual([(i.kind, i.frame) for i in one.all_issues], [(i.kind, i.frame) for i in other.all_issues])
        print(f"\n  item 7: nota {one.score_text} nos quatro casos, {len(one.all_issues)} alertas")

    def test_q_and_minus_q(self):
        """Item 6: q e -q alternados nas F-Curves dão o mesmo resultado, com todos os canais por quadro ou só a rotação."""
        for sparse in (False, True):
            got = []
            for flip in (False, True):
                clean()
                _track, frames, poses = throw_scene()
                card = add("Carta", card_mesh())
                card.rotation_mode = 'QUATERNION'
                key_pose(card, "", frames, poses, flip)
                if sparse:
                    # Lugar com poucas chaves: agora há curva autoral entre os quadros, e a rotação ali passaria por zero
                    for curve in list(motion_lens.iter_action_fcurves(card.animation_data.action)):
                        if curve.data_path == "location":
                            for k in range(len(curve.keyframe_points) - 1, -1, -1):
                                if k % 4 and k != len(curve.keyframe_points) - 1:
                                    curve.keyframe_points.remove(curve.keyframe_points[k])
                activate(card)
                got.append((blender_io.track_from_object(bpy.context, card), motion_lens.analyze_motion()))
            (a, ra), (b, rb) = got
            with self.subTest(sparse=sparse):
                self.assertLess(np.max(mathx.angle_between_quats(a.quats, b.quats)), 1e-3)
                # Entre os quadros a F-Curve liga em linha reta e o Motion Lens em curva: a ~60 graus por quadro dá até 3
                fine_a, fine_b = a.resampled(240.0), b.resampled(240.0)
                self.assertLess(np.max(mathx.angle_between_quats(fine_a.quats, fine_b.quats)), 4.0 if sparse else 1e-3)
                self.assert_same(ra, rb, tol=0.01 if not sparse else 0.5)

    def test_scene_rate_does_not_change_the_score(self):
        """Item 5, na cena: a mesma curva autoral em 24, 30, 60 e 120 quadros por segundo varia no máximo 3 pontos."""
        eye = magispelll()
        px = np.array([[620.0, 1500.0], [610.0, 1380.0], [575.0, 1080.0], [430.0, 620.0], [420.0, 520.0], [760.0, 1330.0]])
        route = eye.unproject(px, np.array([2.6, 2.6, 3.4, 5.5, 6.4, 7.9]))
        times = np.array([0.0, 0.25, 0.5, 0.65, 0.75, 1.0])
        scores = {}
        for fps in (24, 30, 60, 120):
            clean()
            scene = bpy.context.scene
            scene.render.fps = fps
            game_camera()
            card = add("Carta", card_mesh())
            key(card, "location", times * fps, route)
            key(card, "rotation_euler", times * fps, np.column_stack((np.full(6, 0.6), np.zeros(6), [0.0, 0.1, 0.3, 2.0, 3.6, 6.4])))
            scene.timeline_markers.new("Soltar", frame=fps // 2)
            activate(card)
            res = motion_lens.analyze_motion()
            self.assertEqual(res.frames[-1], fps)
            scores[fps] = res
        known = [r.overall_score for r in scores.values() if r.overall_score is not None]
        print("\n  item 5 na cena:", {f: r.score_text for f, r in scores.items()})
        self.assertIn(len(known), (0, 4))
        if known:
            self.assertLessEqual(max(known) - min(known), 3.0)

    def test_camera_matches_blender(self):
        scene = bpy.context.scene
        ball = add("Bola")
        rng = np.random.default_rng(5)
        spots = rng.uniform((-1.5, -1.0, -1.5), (1.5, 3.0, 1.5), (12, 3))
        key(ball, "location", range(1, 13), spots, 'LINEAR')
        activate(ball)
        cam = add("Olho", bpy.data.cameras.new("Olho"))
        scene.camera = cam
        cases = {
            "retrato AUTO": ((1080, 1920), 'AUTO', 'PERSP', (1, 1), False),
            "paisagem AUTO": ((1920, 1080), 'AUTO', 'PERSP', (1, 1), False),
            "paisagem VERTICAL": ((1920, 1080), 'VERTICAL', 'PERSP', (1, 1), False),
            "retrato HORIZONTAL": ((1080, 1920), 'HORIZONTAL', 'PERSP', (1, 1), False),
            "ortografica": ((1080, 1920), 'AUTO', 'ORTHO', (1, 1), False),
            "pixel esticado": ((1920, 1080), 'AUTO', 'PERSP', (1, 2), False),
            "4K": ((3840, 2160), 'AUTO', 'PERSP', (1, 1), False),
            "em movimento": ((1080, 1920), 'AUTO', 'PERSP', (1, 1), True),
        }
        for label, (size, fit, kind, aspect, moving) in cases.items():
            cam.animation_data_clear()
            cam.scale = (2.0, 2.0, 2.0)                  # escala na câmera não muda o que ela vê
            cam.data.sensor_fit, cam.data.type, cam.data.lens, cam.data.ortho_scale = fit, kind, 32.0, 7.0
            cam.location, cam.rotation_euler = (0.6, -7.0, 1.2), (math.radians(82.0), 0.05, math.radians(4.0))
            if moving:
                key(cam, "location", [1, 12], [[0.6, -7.0, 1.2], [-1.0, -6.0, 0.0]])
                key(cam, "rotation_euler", [1, 12], [[math.radians(82.0), 0.05, 0.07], [math.radians(90.0), 0.0, -0.1]])
            scene.render.resolution_x, scene.render.resolution_y = size
            scene.render.pixel_aspect_x, scene.render.pixel_aspect_y = aspect
            track = blender_io.track_from_object(bpy.context, ball)
            self.assertEqual(track.camera.moving, moving)
            self.assertEqual(min(track.camera.screen), 1080)
            want = []
            for frame in range(1, 13):
                scene.frame_set(frame)
                u, v, _depth = world_to_camera_view(scene, cam, ball.matrix_world.translation)
                want.append((u * track.camera.screen[0], (1.0 - v) * track.camera.screen[1]))
            with self.subTest(label):
                np.testing.assert_allclose(track.px, want, atol=0.02)

    def test_release_instant(self):
        scene = bpy.context.scene
        ball = add("Bola")
        key(ball, "location", [1, 40], [[0, 0, 0], [3, 0, 2]])
        activate(ball)
        self.assertEqual(blender_io.track_from_object(bpy.context, ball).cut, 0)
        scene.timeline_markers.new("Outro", frame=5)
        scene.timeline_markers.new("soltar a carta", frame=12)
        track = blender_io.track_from_object(bpy.context, ball)
        self.assertAlmostEqual(track.release_time * 24.0, 12.0)
        self.assertAlmostEqual(track.resampled(60.0).release_time * 24.0, 12.0)
        scene.timeline_markers.new("Soltar", frame=20)
        track = blender_io.track_from_object(bpy.context, ball)
        self.assertAlmostEqual(track.release_time * 24.0, 12.0)
        self.assertIn("2 marcadores", " ".join(track.meta["notas"]))
        ball["ml_soltar"] = 17                           # a propriedade do objeto manda mais que o marcador
        self.assertAlmostEqual(blender_io.track_from_object(bpy.context, ball).release_time * 24.0, 17.0)
        ball["ml_soltar"] = 400
        track = blender_io.track_from_object(bpy.context, ball)
        self.assertEqual(track.cut, 0)
        self.assertIn("fora da animacao", " ".join(track.meta["notas"]))

    def test_moved_by_others(self):
        """Pai, restrição e malha em outro plano: vale o que o objeto faz no mundo, com cisalhamento e tudo."""
        parent = add("Pai")
        key(parent, "location", [1, 30], [[0, 0, 0], [2, 1, 0]])
        parent.scale = (2.0, 0.5, 1.0)
        kid = add("Filha", card_mesh())
        kid.parent = parent
        kid.rotation_euler = Euler((0.0, 0.0, 0.6))
        activate(kid)
        res = motion_lens.analyze_motion()
        self.assertEqual(res.frames, list(range(1, 31)))
        track = blender_io.track_from_object(bpy.context, kid)
        bpy.context.scene.frame_set(1)
        np.testing.assert_allclose(track.base[0], np.array(kid.matrix_world)[:3, :3], atol=1e-6)
        self.assertGreater(abs(float(track.base[0][:, 0] @ track.base[0][:, 1])), 0.1)

        # A mesma placa modelada em pé dá o mesmo corpo: a normal é sempre o eixo fino
        up = card_mesh("Em pe")
        up.transform(Matrix.Rotation(math.radians(90.0), 4, 'X'))
        for ob in (add("Deitada", card_mesh()), add("Em pe", up)):
            key(ob, "location", [1, 10], [[0, 0, 0], [1, 0, 0]])
        for name in ("Deitada", "Em pe"):
            body = blender_io.track_from_object(bpy.context, bpy.data.objects[name])
            np.testing.assert_allclose(body.size_m, (1.0, 1.43), atol=1e-6)
            self.assertEqual(body.stretch_mode, "plano")
            self.assertLess(np.ptp(body.outline[:, 2]), 1e-6)

        follower = add("Seguidor", card_mesh())
        follower.constraints.new('COPY_LOCATION').target = parent
        scene = bpy.context.scene
        scene.frame_start, scene.frame_end = 1, 30
        activate(follower)
        moved = blender_io.track_from_object(bpy.context, follower)
        np.testing.assert_allclose(moved.pos[-1], (2.0, 1.0, 0.0), atol=1e-6)

    def test_born_with_size_zero(self):
        """Objeto que aparece crescendo do nada: a forma vem de quando ele se vê, e a rotação não salta no começo."""
        card = add("Carta", card_mesh())
        key(card, "scale", [1, 6, 20], [[0, 0, 0], [1, 1, 1], [1, 1, 1]])
        key(card, "location", [1, 20], [[0, 0, 0], [2, 0, 1]])
        key(card, "rotation_euler", [1, 20], [[0, 0, 0.4], [0, 0, 1.4]], 'LINEAR')
        tag = add("Etiqueta", card_mesh("Etiqueta"))
        tag.parent, tag.scale, tag.location = card, (0.2, 0.2, 0.2), (0.3, 0.3, 0.0)
        activate(card)
        track = blender_io.track_from_object(bpy.context, card)
        np.testing.assert_allclose(track.size_m, (1.0, 1.43), atol=1e-5)
        step = np.degrees(np.linalg.norm(mathx.rotation_steps(track.quats), axis=1))
        self.assertLess(step.max(), 3.2)
        self.assertIsNotNone(motion_lens.analyze_motion())

    def test_still_object_is_never_100(self):
        """Item 8: objeto parado fica NAO_AVALIADO em tudo, na tela, no texto, nos gráficos, no HTML e no gate."""
        rock = add("Pedra", card_mesh())
        activate(rock)
        res = motion_lens.analyze_motion()
        self.assertIsNone(res.overall_score)
        self.assertEqual(res.score_text, STATUS_NOT_EVALUATED)
        self.assertTrue(all(c.score is None and "Pedra nao se mexe" in c.reason for c in res.category_scores.values()))
        text = motion_lens.build_report(analysis=res)
        self.assertIn(f"SCORE GERAL: {STATUS_NOT_EVALUATED}", text)
        self.assertNotIn(": 100", text)
        out = tempfile.mkdtemp(prefix="ml_parado_")
        self.addCleanup(shutil.rmtree, out, True)
        bpy.context.scene.motion_lens_output_dir = out
        self.assertTrue(os.path.isfile(motion_lens.render_graphs(analysis=res)))
        with open(motion_lens.build_html_report(analysis=res), encoding="utf-8") as handle:
            page = handle.read()
        payload = json.loads(page.split('type="application/json">')[1].split("</script>")[0].replace("<\\/", "</"))
        self.assertIsNone(payload["overall_score"])
        self.assertIn("sem dados: 7", viewport_overlay._pillar_line(res))
        code, info = run_cli(["audit", "--out", out, "--dashboard"])
        self.assertEqual((code, info["results"][0]["overall_score"]), (EXIT_OK, None))
        with open(info["index_html"], encoding="utf-8") as handle:
            page = handle.read()
        self.assertIn("nada pedido", page)
        self.assertNotRegex(page, r"\b(PASS|OK)\b")                 # quem aprova é o criador
        self.assertEqual(info["results"][0]["gates"], [])
        code, info = run_cli(["audit"])                             # sem --out vale a pasta da cena, também a padrão, "//..."
        self.assertEqual(code, EXIT_OK)
        bpy.context.scene.property_unset("motion_lens_output_dir")
        code, info = run_cli(["audit"])
        self.assertEqual(code, EXIT_OK)
        self.assertTrue(os.path.isfile(info["summary_json"]))
        code, info = run_cli(["audit", "--out", out, "--min-score", "50"])
        self.assertEqual(code, EXIT_REGRESSION_OR_SCORE)
        self.assertIn(STATUS_NOT_EVALUATED, info["results"][0]["regressions"][0])

    def test_shader_only_object(self):
        """A cor continua medida como antes, e ela sozinha é a nota: o resto não se mexeu."""
        scene = bpy.context.scene
        scene.motion_lens_color_mode = 'FAST'
        ob = add("Pintada", card_mesh())
        mat = bpy.data.materials.new("Tinta")
        ob.data.materials.append(mat)
        socket = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs["Base Color"]
        for frame in range(1, 41):
            socket.default_value = (0.0, 0.0, 0.0, 1.0) if frame < 20 else (1.0, 0.2, 0.1, 1.0)
            socket.keyframe_insert("default_value", frame=frame)
        activate(ob)
        res = motion_lens.analyze_motion(use_cache=False)
        color = res.category_scores.pop("color_rhythm")
        self.assertTrue(color.evaluated)
        self.assertTrue(all(c.score is None for c in res.category_scores.values()))
        self.assertAlmostEqual(res.overall_score, color.score, places=2)
        self.assertEqual(res.frames, list(range(1, 41)))
        _all, alone = compute_scores(res.all_issues, 40, "CUSTOM", has_color_animation=True)
        self.assertEqual(color.score, alone["color_rhythm"].score)

        self.assertAlmostEqual(color.weight, 1.0)

        # Com movimento, os pilares de objeto entram e a cor volta a valer 22%
        key(ob, "location", [1, 40], [[0, 0, 0], [4, 0, 0]])
        both = motion_lens.analyze_motion(use_cache=False)
        self.assertEqual(both.category_scores["color_rhythm"].score, color.score)
        others = [c for k, c in both.category_scores.items() if k != "color_rhythm" and c.evaluated]
        self.assertAlmostEqual(both.category_scores["color_rhythm"].weight, 0.22 if others else 1.0)


class ImportTests(Base):
    def test_scene_equals_json(self):
        """Analisar a cena importada dá o mesmo que analisar o JSON direto, nas 18 gravações."""
        moved = total = 0
        worst = dict.fromkeys(("tempo_s", "posicao_m", "base", "giro_graus", "corpo", "curvatura", "tela_px", "dedo_px", "nota"), 0.0)
        for file in GAME_FILES:
            clean()
            tracks = load_tracks(os.path.join(DATA, file))
            made = blender_io.import_gesture(os.path.join(DATA, file))
            self.assertEqual([item["track"] for item in made], list(tracks))
            for item in made:
                a = tracks[item["track"]]
                bpy.context.window.scene = bpy.data.scenes[item["scene"]]
                scene_result = motion_lens.analyze_motion()
                b = blender_io.track_from_object(bpy.context, bpy.data.objects[item["object"]])
                self.assertEqual((len(a), a.cut, item["frames"][1] - item["frames"][0] + 1), (len(b), b.cut, len(b)))
                self.assertEqual((b.end_pos, b.outline), (None, None))
                direct = analyze_track(a)
                self.assert_same(direct, scene_result)
                offset = item["frames"][0]
                for x, y in zip(direct.issues, scene_result.all_issues, strict=True):
                    self.assertEqual(x.kind, y.kind)
                    # Dois quadros empatados no pior valor: o ruído da sétima casa decide qual deles leva o alerta
                    self.assertAlmostEqual(x.frame + offset, y.frame, delta=1, msg=f"{item['track']} {x.kind}")
                    moved += x.frame + offset != y.frame
                    total += 1
                for name, value in {
                    "tempo_s": np.abs(a.t - b.t), "posicao_m": np.abs(a.pos - b.pos), "base": np.abs(a.base - b.base),
                    "giro_graus": mathx.angle_between_quats(a.quats, b.quats), "corpo": np.abs(a.corpo - b.corpo),
                    "curvatura": np.abs(a.bend - b.bend), "tela_px": np.abs(a.px - b.px), "dedo_px": np.abs(a.finger - b.finger),
                    "nota": abs((direct.overall_score or 0.0) - (scene_result.overall_score or 0.0)),
                }.items():
                    worst[name] = max(worst[name], float(np.max(value)))
        print("\n  cena x JSON, maior erro nas 18:", {k: f"{v:.1e}" for k, v in worst.items()}, f"| {total} alertas, {moved} no quadro vizinho")
        self.assertLess(worst["posicao_m"], 1e-6)
        self.assertLess(worst["base"], 3e-6)
        self.assertLess(worst["giro_graus"], 1e-3)
        self.assertLess(worst["tela_px"], 2e-3)

    def test_what_the_scene_has(self):
        item, = blender_io.import_gesture(os.path.join(DATA, "giro_jogo.json"), only="rapido_0")
        scene = bpy.context.scene
        self.assertEqual((scene.name, bpy.context.active_object.name), (item["scene"], item["object"]))
        self.assertEqual([(m.name, m.frame) for m in scene.timeline_markers], [("Soltar", 7)])
        self.assertEqual((scene.render.fps, scene.render.resolution_x, scene.render.resolution_y), (60, 1080, 1920))
        self.assertEqual(scene.motion_lens_profile_preset, "PROP_THROW")
        self.assertIsNotNone(scene.camera)
        names = {o.name for o in scene.objects}
        self.assertTrue({f"Giro_rapido_0_slot_{k}" for k in range(3)} <= names)
        self.assertIn("Giro_rapido_0_dedo", names)
        # A carta vista na cena tem o cisalhamento e o esticão de dentro, juntos
        track = load_tracks(os.path.join(DATA, "giro_jogo.json"))["Giro_rapido_0"]
        for i in (6, 7, 12, 20, 31):
            scene.frame_set(item["frames"][0] + i)
            seen = np.array(bpy.context.active_object.matrix_world)[:3, :3]
            want = track.base[i] * np.array([track.corpo[i][0], track.corpo[i][1], 1.0])
            np.testing.assert_allclose(seen, want, atol=2e-6)

    def test_v2_with_everything(self):
        """Formato v2 com câmera em movimento, pose final, rastro e contorno próprio: tudo volta da cena."""
        t = synth.make_throw(name="Pedra_forte_1", fps=120.0, gesture=(600.0, -2800.0))
        n = len(t)
        eye = t.camera
        sway = np.linspace(0.0, 1.0, n)
        turn = mathx.quat_to_matrix(mathx.quat_axis([0.0, 0.0, 1.0], 4.0 * sway))
        t.camera = type(eye)(eye.origin + np.outer(sway, [0.3, -0.2, 0.1]), turn @ eye.basis, eye.half, eye.screen)
        t.px, _depth = t.camera.project(t.pos)
        t.outline = np.array([[0.4, 0.0, 0.0], [0.0, 0.6, 0.1], [-0.5, 0.0, 0.0], [0.0, -0.7, -0.1]])
        t.trails = [[[[float(i), 1.0], [2.0, 3.0]]] for i in range(n)]
        folder = tempfile.mkdtemp(prefix="ml_v2_")
        self.addCleanup(shutil.rmtree, folder, True)
        path = save_tracks(os.path.join(folder, "v2.json"), {t.name: t}, y_up=True)
        item, = blender_io.import_gesture(path)
        self.assertAlmostEqual(item["fps"], 120.0)
        source = load_tracks(path)[t.name]
        back = blender_io.track_from_object(bpy.context, bpy.context.active_object)
        self.assertTrue(back.camera.moving)
        for key_name, tol in (("pos", 2e-6), ("base", 3e-6), ("px", 2e-2), ("finger", 2e-2), ("end_pos", 1e-6), ("end_base", 1e-6), ("outline", 1e-12)):
            np.testing.assert_allclose(getattr(back, key_name), getattr(source, key_name), atol=tol, err_msg=key_name)
        self.assertEqual(back.trails, source.trails)
        self.assertEqual(back.meta["slot"], source.meta["slot"])
        self.assert_same(analyze_track(source), analyze_track(back), tol=0.05)

    def test_mirrored_and_uneven_recordings(self):
        base = np.tile(np.diag([1.0, 1.4, 0.8]), (6, 1, 1)) @ mathx.quat_to_matrix(mathx.quat_axis([0.3, 1.0, 0.2], np.arange(6) * 25.0))
        base[3:, :, 0] *= -1.0
        outer, scale, inner = blender_io.split_levels(base)
        np.testing.assert_allclose(outer @ (scale[:, :, None] * inner), base, atol=1e-6)
        self.assertTrue(np.all(np.linalg.det(outer) > 0.99) and np.all(np.linalg.det(inner) > 0.99))
        t = synth.make_throw(name="Solta_x_1")
        t.t = t.t + 0.004 * np.sin(np.arange(len(t)))
        item = blender_io.scene_from_track(t)
        self.assertIn("duracao desigual", item["notes"][0])

    def test_operator(self):
        path = os.path.join(DATA, "giro_antigo.json")
        self.assertEqual(bpy.ops.motionlens.import_gesture(filepath=path, only="calmo_1"), {'FINISHED'})
        self.assertEqual(bpy.context.active_object.name, "Giro_calmo_1")
        self.assertEqual(bpy.ops.motionlens.analyze(), {'FINISHED'})
        self.assertEqual(motion_lens.get_last_analysis().target["name"], "Giro_calmo_1")
        with self.assertRaisesRegex(RuntimeError, "Nenhuma trilha"):
            bpy.ops.motionlens.import_gesture(filepath=path, only="Pirueta")


class CommandLineTests(Base):
    """Os comandos de `cli.py` que levam o movimento e a receita de um lado para o outro."""

    def setUp(self):
        super().setUp()
        self.folder = tempfile.mkdtemp(prefix="ml_cli_")
        self.addCleanup(shutil.rmtree, self.folder, True)

    def cli(self, *args, code=0):
        got, out = run_cli(list(args))
        self.assertEqual(got, code, out)
        json.dumps(out)
        return out

    def test_gesture_there_and_back(self):
        """Gravação -> .blend -> gravação: a mesma trilha, a mesma nota e os mesmos alertas, lendo do arquivo salvo."""
        source, blend = os.path.join(DATA, "giro_antigo.json"), os.path.join(self.folder, "novo", "cenas.blend")
        made = self.cli("import-gesture", source, "--only", "_1", "--save-blend", blend)
        self.assertEqual([item["track"] for item in made["scenes"]], ["Giro_calmo_1", "Giro_medio_1", "Giro_rapido_1"])
        clean()
        bpy.ops.wm.open_mainfile(filepath=blend)
        tracks = load_tracks(source)
        for item in made["scenes"]:
            path = os.path.join(self.folder, f"{item['object']}.json")
            out = self.cli("export-gesture", "--scene", item["scene"], "--target", item["object"], "--out", path)
            self.assertEqual((out["track"], out["frames"], out["release_frame"]), (item["track"], len(tracks[item["track"]]), item["release_frame"]))
            a, b = tracks[item["track"]], load_tracks(path)[item["track"]]
            self.assertEqual(a.cut, b.cut)
            for name, tol in (("t", 1e-6), ("pos", 1e-6), ("base", 3e-6), ("px", 2e-3), ("finger", 2e-3), ("corpo", 1e-6), ("bend", 1e-6), ("goal_base", 3e-6)):
                np.testing.assert_allclose(getattr(b, name), getattr(a, name), atol=tol, err_msg=name)
            self.assert_same(analyze_track(a), analyze_track(b))
            self.assertEqual([i.kind for i in analyze_track(a).issues], [i.kind for i in analyze_track(b).issues])

    def test_export_of_what_was_made_in_blender(self):
        """Objeto e osso animados à mão: o JSON dá a nota que o Blender deu."""
        track, frames, poses = throw_scene()
        plate = add("Placa", card_mesh())
        plate.rotation_mode = 'QUATERNION'
        key_pose(plate, "", frames, poses)
        path = os.path.join(self.folder, "placa.json")
        out = self.cli("export-gesture", "--target", "Placa", "--out", path)
        self.assertEqual((out["target"]["name"], out["release_frame"], out["frames"]), ("Placa", track.cut - 1, len(track)))
        activate(plate)
        here = motion_lens.analyze_motion()
        self.assert_same(analyze_track(load_tracks(path)["Placa"]), here, tol=0.05)

        bpy.ops.mesh.primitive_cube_add(size=0.6)
        cube = bpy.context.active_object
        cube.rotation_mode = 'QUATERNION'
        key_pose(cube, "", frames[::12], poses[::12])
        self.cli("export-gesture", "--out", path)
        there, back = motion_lens.analyze_motion(), load_tracks(path)[cube.name]
        self.assertIsNone(back.end_pos)                    # sem slot declarado, o arquivo não inventa um
        self.assert_same(analyze_track(back), there, tol=0.5)

        arm = rig_card(frames, poses, {"Suporte": (Vector((0, 0, 0)), Vector((0, 1, 0))), "Carta": (Vector((0, 0, 0)), Vector((0, 0.5, 0)))}, "Carta", "osso")
        path = os.path.join(self.folder, "osso.json")
        out = self.cli("export-gesture", "--target", arm.name, "--bone", "Carta", "--out", path)
        self.assertEqual(out["target"]["bone"], "Carta")
        self.assertAlmostEqual(analyze_track(load_tracks(path)["Suporte/Carta"]).overall_score, here.overall_score, delta=0.5)

    def test_baseline_of_another_object(self):
        """Auditoria, achados 2 e 13: baseline de outro alvo, que não existe ou de outra forma nunca passa calado."""
        for name in ("Carta", "Cubo"):
            key(add(name, card_mesh()), "location", [1, 20], [[0, 0, 0], [1, 0, 1]])
        path = os.path.join(self.folder, "base.json")
        self.cli("save-baseline", "--target", "Carta", "--out", path)
        audit = ("audit", "--out", self.folder, "--baseline")
        self.assertTrue(self.cli(*audit, path, "--target", "Carta")["passed"])
        said = self.cli(*audit, path, "--target", "Cubo", code=EXIT_REGRESSION_OR_SCORE)["results"][0]["regressions"]
        self.assertIn("baseline de Carta (MESH), analisado Cubo (MESH)", said[0])
        missing = os.path.join(self.folder, "nao_existe.json")
        self.assertIn("nao_existe.json", self.cli(*audit, missing, "--target", "Carta", code=EXIT_RUNTIME_ERROR)["error"])
        with open(path, "w", encoding="utf-8") as handle:
            handle.write("[]")
        self.assertIn("nao e um baseline", self.cli(*audit, path, "--target", "Carta", code=EXIT_RUNTIME_ERROR)["error"])

    def test_all_actions_are_the_ones_of_the_object(self):
        """Auditoria, achado 3: Action em uso por outro objeto, ou com o nome dele no slot, não é auditada neste."""
        for name in ("Carta", "Dedo", "Na faixa", "Largada"):
            key(add(name, card_mesh()), "location", [1, 20], [[0, 0, 0], [1, 0, 1]])
            bpy.data.objects[name].animation_data.action.name = f"Voo {name}"
        other = bpy.data.actions["Voo Carta"].copy()
        other.name, other.use_fake_user = "Voo Carta 2", True
        ad = bpy.data.objects["Na faixa"].animation_data
        strip = ad.nla_tracks.new().strips.new("Faixa", 1, ad.action)
        strip.action.slots[0].name_display = "Sem dono"
        ad.action = None
        bpy.data.actions["Voo Largada"].use_fake_user = True
        bpy.data.objects["Largada"].animation_data.action = None
        out = self.cli("audit", "--target", "Carta", "--all-actions", "--out", self.folder)
        self.assertEqual([r["action"] for r in out["results"]], ["Voo Carta", "Voo Carta 2"])
        self.assertEqual(out["skipped_actions"], ["Voo Dedo", "Voo Largada", "Voo Na faixa"])

    def test_other_scenes_and_the_target_field(self):
        """Auditoria, achados 14 e 15: `--scene` alcança as cenas importadas, e o JSON diz que o alvo veio do campo."""
        made = blender_io.import_gesture(os.path.join(DATA, "giro_antigo.json"), only="calmo")
        main = bpy.data.scenes[0]
        for item in made[:2]:
            bpy.context.window.scene = main
            out = self.cli("audit", "--scene", item["scene"], "--target", item["object"], "--out", self.folder)
            self.assertEqual(out["target"]["name"], item["object"])
            bpy.context.window.scene = main
            path = os.path.join(self.folder, "b.json")
            self.assertEqual(self.cli("save-baseline", "--scene", item["scene"], "--target", item["object"], "--out", path)["target"]["name"], item["object"])
        self.assertIn("A cena 'Nada' nao existe", self.cli("audit", "--scene", "Nada", code=EXIT_RUNTIME_ERROR)["error"])
        scene = bpy.context.scene
        activate(add("Outro", card_mesh()))
        scene.motion_lens_target = made[1]["object"]
        self.assertEqual(self.cli("audit", "--out", self.folder)["target"]["chosen_by"], "campo Alvo da cena")

    def test_unexpected_error_still_prints_the_line(self):
        """Auditoria, achado 5: qualquer erro sai na linha JSON, com código 3; antes a CLI saía com 0."""
        script = os.path.join(os.path.dirname(_HERE), "cli.py")

        def outcome(*args):
            heard = io.StringIO()
            with mock.patch.object(sys, "argv", ["blender", "--", *args]), contextlib.redirect_stdout(heard), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as stop:
                    runpy.run_path(script, run_name="__main__")
            line = json.loads(heard.getvalue().strip().splitlines()[-1])
            self.assertEqual((stop.exception.code, line["exit_code"], line["passed"]), (3, 3, False))
            return line["error"]

        key(add("Carta", card_mesh()), "location", [1, 20], [[0, 0, 0], [1, 0, 1]])
        with mock.patch("motion_lens_parts.analysis.analyze_motion", side_effect=KeyError("surpresa")):
            self.assertIn("surpresa", outcome("audit", "--target", "Carta", "--out", self.folder))
        with mock.patch("motion_lens_parts.throw.recipe.Recipe.load", side_effect=AttributeError("surpresa")):
            self.assertIn("surpresa", outcome("recipe-to-blend", "x.json", "--save-blend", os.path.join(self.folder, "x.blend")))

    def test_recipe_with_a_fourth_slot(self):
        """Auditoria, achado 4: sem arraste para o slot, nada é criado pela metade."""
        with open(os.path.join(_HERE, "..", "docs", "giro_do_jogo.json"), encoding="utf-8") as handle:
            data = json.load(handle)
        for rows in (data["slots"], data["lado"]["por_slot"], data["borda"]["folga"], data["cena"]["slots"]):
            rows.append(rows[0])
        path, blend = os.path.join(self.folder, "quatro.json"), os.path.join(self.folder, "quatro.blend")
        with open(path, "w", encoding="utf-8") as handle:
            json.dump(data, handle)
        before = (len(bpy.data.scenes), len(bpy.data.objects), len(bpy.data.actions))
        self.assertIn("slot 3", self.cli("recipe-to-blend", path, "--save-blend", blend, code=EXIT_RUNTIME_ERROR)["error"])
        self.assertEqual(before, (len(bpy.data.scenes), len(bpy.data.objects), len(bpy.data.actions)))
        self.assertFalse(os.path.exists(blend))
        bpy.ops.motionlens.recipe_to_actions(filepath=path)
        first = bpy.context.active_object
        activate(None)
        before = (len(bpy.data.scenes), len(bpy.data.objects))
        with self.assertRaisesRegex(RuntimeError, "slot 3"):
            bpy.ops.motionlens.bake_recipe()
        self.assertEqual(before, (len(bpy.data.scenes), len(bpy.data.objects)))
        activate(first)                                    # os slots com arraste continuam podendo ser assados
        self.assertEqual(bpy.ops.motionlens.bake_recipe(), {'FINISHED'})

    def test_clear_errors(self):
        blend, out = os.path.join(self.folder, "x.blend"), os.path.join(self.folder, "x.json")
        broken = os.path.join(self.folder, "quebrado.json")
        with open(broken, "w", encoding="utf-8") as handle:
            handle.write("{")
        recipe = os.path.join(_HERE, "..", "docs", "giro_do_jogo.json")
        add("Bloco", card_mesh())
        for args, text in (
            (("import-gesture", os.path.join(self.folder, "nada.json"), "--save-blend", blend), "nada.json"),
            (("import-gesture", broken, "--save-blend", blend), "nao e um JSON valido"),
            (("import-gesture", recipe, "--save-blend", blend), "Nao e uma gravacao"),
            (("import-gesture", os.path.join(DATA, "giro_jogo.json"), "--only", "Pirueta", "--save-blend", blend), "Nenhuma trilha com 'Pirueta'"),
            (("export-gesture", "--target", "Fantasma", "--out", out), "nao tem o objeto 'Fantasma'"),
            (("export-gesture", "--target", "Bloco", "--scene", "Outra", "--out", out), "A cena 'Outra' nao existe"),
            (("export-gesture", "--target", "Bloco", "--out", out), "camera ativa"),
            (("recipe-to-blend", broken, "--save-blend", blend), "nao e um JSON valido"),
            (("recipe-to-blend", os.path.join(DATA, "giro_jogo.json"), "--save-blend", blend), "Nao e uma receita"),
            (("recipe-from-blend", "--out", out), "Nenhum objeto deste arquivo usa uma Action de receita"),
            (("recipe-from-blend", "--actions", "Nada", "--out", out), "nao existem no arquivo: Nada"),
        ):
            with self.subTest(args=args[:2], text=text):
                self.assertIn(text, self.cli(*args, code=EXIT_RUNTIME_ERROR)["error"])
        self.assertFalse(os.path.exists(blend) or os.path.exists(out))

    def test_recipe_there_and_back(self):
        """Receita -> .blend -> receita, lendo do arquivo salvo: igual sem mexer; e a curva mexida volta mexida."""
        source, blend = os.path.join(_HERE, "..", "docs", "giro_do_jogo.json"), os.path.join(self.folder, "receita.blend")
        made = self.cli("recipe-to-blend", source, "--save-blend", blend, "--gesture", "medio")
        self.assertEqual((made["actions"], len(made["previews"])), (["Giro_slot_0", "Giro_slot_1", "Giro_slot_2"], 3))
        self.assertEqual([item["object"] for item in made["previews"]], ["Giro_medio_0", "Giro_medio_1", "Giro_medio_2"])
        clean()
        bpy.ops.wm.open_mainfile(filepath=blend)
        back = os.path.join(self.folder, "volta.json")
        self.assertEqual(self.cli("recipe-from-blend", "--out", back)["notes"], [])
        with open(source, encoding="utf-8") as a, open(back, encoding="utf-8") as b:
            self.assertEqual(json.load(a), json.load(b))
        curve = next(fc for fc in motion_lens.iter_action_fcurves(bpy.data.actions["Giro_slot_1"]) if fc.data_path == '["calmo.tamanho"]')
        curve.keyframe_points[1].co[1] += 0.1
        curve.update()
        self.assertEqual(self.cli("recipe-from-blend", "--actions", "Giro_slot_1", "--out", back)["notes"][0][:27], "slot 1 calmo.tamanho: mudou")
        self.assertAlmostEqual(motion_lens.Recipe.load(back).data["slots"][1]["calmo"]["tamanho"][1][1], 0.38, places=5)


class CharacterTests(Base):
    def test_old_files_keep_the_alert_filter(self):
        """Auditoria, achado 6: o .blend guarda o número do item; os da 1.0.0 ficam nos números de sempre."""
        items = bpy.types.Scene.bl_rna.properties["motion_lens_issue_filter"].enum_items
        old = ("ALL", "ALTO", "timing", "arcs_overlap", "contacts_weight", "rig_hygiene", "contract")
        self.assertEqual([(i.identifier, i.value) for i in items][:7], [(name, k) for k, name in enumerate(old)])
        items = bpy.types.Scene.bl_rna.properties["motion_lens_profile_preset"].enum_items
        old = ("CUSTOM", "LOCOMOTION", "STRIKE_COMBAT", "JUMP_AERIAL", "IDLE_BREATHING", "STYLIZED_CARTOON")
        self.assertEqual([i.identifier for i in items][:6], list(old))

    def test_hud_keeps_the_four_pillars(self):
        """Auditoria, achado 8: em personagem os quatro pilares ficam no HUD; contrato e cor entram depois deles."""
        arm = fixtures.make_mixamo_rig(with_mesh=True)
        fixtures.make_clean_motion_action(arm, motion_lens.resolve_rig(arm))
        activate(arm)
        scene = bpy.context.scene
        self.addCleanup(setattr, scene, "motion_lens_contract", "")
        scene.motion_lens_contract = json.dumps({"frame_start": 3, "frame_end": 90})
        res = motion_lens.analyze_motion()
        self.assertTrue(res.category_scores["contract"].evaluated)
        line = viewport_overlay._pillar_line(res)
        order = [line.find(word) for word in ("Timing", "Arcos", "Contato", "Rig", "Contrato", "Alertas")]
        self.assertEqual((order, min(order)), (sorted(order), 0), line)

    def test_full_rigs_keep_their_scores(self):
        """Item 11: 5 rigs x defeitos x 6 perfis, nota geral, pilares e alertas iguais aos da 1.0.0."""
        with open(os.path.join(DATA, "notas_1.0.0.json"), encoding="utf-8") as handle:
            old = json.load(handle)
        new = notas_personagens.measure(motion_lens, fixtures)
        self.assertEqual(list(old), list(new))
        for name, a in old.items():
            b = new[name]
            self.assertEqual((a["geral"], a["alertas"]), (b["geral"], b["alertas"]), name)
            # Única mudança: sem contrato carregado, o pilar Contrato valia 100 com peso 0; agora diz que não foi avaliado
            if b["pilares"]["contract"] is None:
                self.assertEqual(a["pilares"].pop("contract"), 100.0)
                del b["pilares"]["contract"]
            self.assertEqual(a["pilares"], b["pilares"], name)
        print(f"\n  item 11: {len(new)} combinacoes com a mesma nota da 1.0.0")

    def partial_rig(self, bones: list, mesh_z: float | None = None):
        arm = fixtures._create_armature_from_spec("Parcial", bones)
        if mesh_z is not None:
            body = add("Corpo", card_mesh("Corpo"))
            body.location.z = mesh_z
            body.vertex_groups.new(name=bones[0][0]).add(range(4), 1.0, 'REPLACE')
            body.modifiers.new("Armature", 'ARMATURE').object = arm
        activate(arm)
        return arm

    def test_pillars_without_data(self):
        """Item 8 em personagens: sem pés, contatos; sem papéis, arcos; parado, ritmo e arcos."""
        upper = [("Hips", (0, 0, 1), (0, 0, 1.2), None, False), ("Spine", (0, 0, 1.2), (0, 0, 1.4), "Hips", True),
                 ("Head", (0, 0, 1.4), (0, 0, 1.7), "Spine", True)]
        arm = self.partial_rig(upper)
        key(arm, 'pose.bones["Hips"].location', [1, 12, 30], [[0, 0, 0], [0.3, 0.1, 0], [0, 0, 0]])
        res = motion_lens.analyze_motion()
        status = {k: v.score is None for k, v in res.category_scores.items()}
        self.assertEqual(status, {"timing": False, "arcs_overlap": False, "contacts_weight": True, "rig_hygiene": False, "contract": True})
        self.assertIn("pes", res.category_scores["contacts_weight"].reason)
        self.assertIn(f"Contatos & Peso: {STATUS_NOT_EVALUATED}", motion_lens.build_report(analysis=res))
        self.assertAlmostEqual(sum(c.weight for c in res.category_scores.values()), 1.0)

        # A malha atravessa o chão: o alerta prova que havia o que medir
        clean()
        arm = self.partial_rig(upper, mesh_z=-0.4)
        key(arm, 'pose.bones["Hips"].location', [1, 30], [[0, 0, 0], [0.3, 0, 0]])
        res = motion_lens.analyze_motion()
        self.assertIn("penetracao", [i.kind for i in res.all_issues])
        self.assertLess(res.category_scores["contacts_weight"].score, 100.0)

        # Dois ossos soltos: nada de cabeça, mãos, pés nem cadeia
        clean()
        arm = self.partial_rig([("a", (0, 0, 0), (0, 0, 1), None, False), ("b", (0, 1, 0), (0, 1, 1), None, False)])
        key(arm, 'pose.bones["a"].location', [1, 30], [[0, 0, 0], [0, 1, 0]])
        res = motion_lens.analyze_motion()
        self.assertIsNone(res.category_scores["arcs_overlap"].score)

        clean()
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        res = motion_lens.analyze_motion()
        self.assertEqual([k for k, v in res.category_scores.items() if v.score is None], ["timing", "arcs_overlap", "contract"])
        self.assertIn("Nada se move", res.category_scores["timing"].reason)

    def test_fixes_stay_on_their_target(self):
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm)
        fixtures.inject_pop(arm, rm.bone_for("LeftArm"), frame=16)
        card = add("Carta", card_mesh())
        key(card, "location", [1, 20], [[0, 0, 0], [1, 0, 0]])
        # Com a carta ativa, a correção não troca de alvo por conta própria; pedida pelo nome, é da Armature e diz isso
        activate(card)
        with self.assertRaisesRegex(RuntimeError, "Carta"):
            motion_lens.run_closed_loop_optimizer(max_iterations=2)
        summary = motion_lens.run_closed_loop_optimizer(max_iterations=2, armature_name=arm.name)
        self.assertEqual(summary["armature"], arm.name)
        self.assertGreater(summary["score_after"], summary["score_before"])
        # Um alerta de fora dela é recusado
        activate(arm)
        with self.assertRaisesRegex(RuntimeError, "analise de novo"):
            motion_lens.apply_single_fix(issue_id="nao-existe", issue_index=0)

    def test_optimizer_without_score(self):
        rig_card(np.array([0, 1]), np.tile(np.eye(4), (2, 1, 1)), {"Card": (Vector((0, 0, 0)), Vector((0, 1, 0)))}, "Card", "malha")
        with self.assertRaisesRegex(RuntimeError, "nada avaliado"):
            motion_lens.run_closed_loop_optimizer()


class BaselineTests(Base):
    def setUp(self):
        super().setUp()
        self.folder = tempfile.mkdtemp(prefix="ml_base_")
        self.addCleanup(shutil.rmtree, self.folder, True)
        self.path = os.path.join(self.folder, "base.json")

    def write(self, data) -> None:
        with open(self.path, "w", encoding="utf-8") as handle:
            json.dump(data, handle)

    def test_old_file_of_a_character(self):
        arm = fixtures.make_mixamo_rig(with_mesh=True)
        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm)
        metrics = comparison._metrics_from_analysis(motion_lens.analyze_motion(max_issues=100000))
        old = {k: v for k, v in metrics.items() if k not in ("target", "target_info", "category_weights", "not_evaluated")}
        old.update(schema=3, category_scores={**metrics["category_scores"], "contract": 100.0})      # como a 1.0 gravava
        self.write(old)
        self.assertTrue(motion_lens.compare_baseline(path=self.path)["passed"])
        fixtures.inject_pop(arm, rm.bone_for("LeftArm"), frame=16)
        self.assertIn("Score geral caiu", " ".join(motion_lens.compare_baseline(path=self.path)["regressions"]))

    def test_old_file_of_an_object(self):
        """A 1.0 dava 100 a cinco pilares sem dados de um objeto só pintado: isso não pode virar queda de nota."""
        self.write({"schema": 3, "overall_score": 98.2, "category_scores": dict.fromkeys(
            ("timing", "arcs_overlap", "contacts_weight", "rig_hygiene", "contract"), 100.0) | {"color_rhythm": 92.0}})
        now = {"category_scores": {"timing": None, "color_rhythm": 91.0}, "category_weights": {"timing": 0.0, "color_rhythm": 0.22}, "overall_score": 91.0}
        with open(self.path, encoding="utf-8") as handle:
            np.testing.assert_allclose(comparison._comparable_scores(json.load(handle), now), (92.0, 91.0))

    def test_pillar_that_lost_its_data(self):
        ball = add("Bola", card_mesh())
        key(ball, "location", [1, 20], [[0, 0, 0], [1, 0, 0]])
        activate(ball)
        motion_lens.save_baseline(path=self.path)
        with open(self.path, encoding="utf-8") as handle:
            saved = json.load(handle)
        self.assertEqual((saved["schema"], saved["target"], saved["target_info"]["name"]), (4, "Bola", "Bola"))
        saved["category_scores"]["timing"], saved["category_weights"]["timing"] = 90.0, 0.1
        self.write(saved)
        ball.animation_data_clear()
        self.assertIn(STATUS_NOT_EVALUATED, " ".join(motion_lens.compare_baseline(path=self.path)["regressions"]))


if __name__ == "__main__":
    motion_lens.register()
    chosen = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    loader = unittest.defaultTestLoader
    module = sys.modules[__name__]
    suite = loader.loadTestsFromNames(chosen, module) if chosen else loader.loadTestsFromModule(module)
    outcome = unittest.TextTestRunner(verbosity=2).run(suite)
    motion_lens.unregister()
    if not outcome.wasSuccessful():
        sys.exit(1)
