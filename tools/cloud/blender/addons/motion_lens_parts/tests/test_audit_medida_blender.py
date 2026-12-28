"""Um teste para cada defeito que a auditoria da medida provou: amostra, cache, contrato, nota e nomes de osso."""
from __future__ import annotations

import contextlib
import io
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
from motion_lens_parts import sampler, viewport_overlay  # noqa: E402
from motion_lens_parts.analysis import analyze_motion, build_report  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.contract import load_profile  # noqa: E402
from motion_lens_parts.fixes import apply_single_fix  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402


ARM = "mixamorig:LeftArm"


def update() -> None:
    bpy.context.view_layer.update()


def fresh(**options):
    return analyze_motion(use_cache=False, **options)


def curve(action, bone: str, prop: str, index: int = 0):
    path = f'pose.bones["{bone}"].{prop}'
    return next(fc for fc in sampler.iter_action_fcurves(action) if fc.data_path == path and fc.array_index == index)


def cli(*args) -> tuple[int, dict]:
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
        return run_cli([str(a) for a in args])


class Base(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
            motion_lens.register()

    def setUp(self):
        fixtures.reset_scene()
        motion_lens.clear_sample_cache()
        self.tmp = tempfile.mkdtemp(prefix="ml_medida_")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.scene = bpy.context.scene
        self.scene.motion_lens_target = self.scene.motion_lens_target_bone = ""
        self.scene.motion_lens_output_dir = self.tmp
        self.scene.motion_lens_analyze_color = False
        self.addCleanup(setattr, self.scene, "motion_lens_analyze_color", True)

    def rig(self, pop: bool = False, mesh: bool = False):
        arm = fixtures.make_mixamo_rig(with_mesh=mesh)
        action = fixtures.make_clean_motion_action(arm, motion_lens.resolve_rig(arm))
        if pop:
            fixtures.inject_pop(arm, ARM, 16)
        return arm, action

    def lift(self, action, height: float = 3.0) -> None:
        for key in curve(action, "mixamorig:Hips", "location", 1).keyframe_points:
            key.co_ui.y += height


class CacheTests(Base):
    def same(self, name: str, got, want) -> None:
        self.assertEqual((got.score_text, got.count_text), (want.score_text, want.count_text), name)
        for role, points in want.positions.items():
            self.assertLess(max((a - b).length for a, b in zip(got.positions[role], points)), 1e-5, (name, role))

    def test_the_button_measures_from_scratch(self):
        """cache_velho: os vértices mexidos o cache não vê; o botão mede, e o Auto-Live passa a partir da medida dele."""
        _arm, _action = self.rig(mesh=True)
        bpy.ops.motionlens.analyze()
        before = motion_lens.get_last_analysis().score_text
        body = next(o for o in bpy.data.objects if o.type == 'MESH')
        body.data.transform(__import__("mathutils").Matrix.Translation((0, 0, -0.5)))
        body.data.update()
        update()
        bpy.ops.motionlens.analyze()
        button = motion_lens.get_last_analysis()
        self.same("botao", button, fresh())
        self.assertNotEqual(button.score_text, before)
        live = analyze_motion(use_cache=True)
        self.assertEqual(live.cache_stats["mode"], "hit")
        self.same("auto-live", live, button)

    def test_the_live_cache_sees_what_is_not_in_the_keys(self):
        """cache_velho: tudo o que muda a pose e não é chave refaz a medida, e nada disso mexido é cache."""
        def noise(arm, action):
            mod = curve(action, ARM, "rotation_euler").modifiers.new('NOISE')
            mod.strength, mod.scale = 0.1, 3
            return lambda: setattr(mod, "strength", 3)

        def mute(arm, action):
            return lambda: setattr(curve(action, ARM, "rotation_euler"), "mute", True)

        def loose_bone(arm, action):
            return lambda: setattr(arm.pose.bones["mixamorig:RightUpLeg"], "rotation_euler", (1.2, 0, 0))

        def loose_channel(arm, action):
            return lambda: setattr(arm.pose.bones[ARM], "location", (0, 0.3, 0))

        def rest(arm, action):
            def stretch():
                bpy.ops.object.mode_set(mode='EDIT')
                arm.data.edit_bones["mixamorig:LeftForeArm"].tail.x += 0.4
                bpy.ops.object.mode_set(mode='OBJECT')
            return stretch

        def mesh(arm, action):
            return lambda: setattr(next(o for o in bpy.data.objects if o.type == 'MESH').location, "z", -0.5)

        def constraint(arm, action):
            rule = arm.pose.bones["mixamorig:RightArm"].constraints.new('COPY_ROTATION')
            rule.target, rule.subtarget, rule.influence = arm, ARM, 0.1
            return lambda: setattr(rule, "influence", 0.9)

        def switch(arm, action):
            arm["troca"] = 0.1
            rule = arm.pose.bones["mixamorig:RightArm"].constraints.new('COPY_ROTATION')
            rule.target, rule.subtarget = arm, ARM
            driver = rule.driver_add("influence").driver
            driver.type, driver.variables.new().targets[0].id = 'SUM', arm
            driver.variables[0].targets[0].data_path = '["troca"]'

            def turn():
                arm["troca"] = 0.9
                arm.update_tag()
            return turn

        for prepare in (noise, mute, loose_bone, loose_channel, rest, mesh, constraint, switch):
            with self.subTest(prepare.__name__):
                fixtures.reset_scene()
                arm, action = self.rig(mesh=True)
                bpy.context.view_layer.objects.active = arm
                edit = prepare(arm, action)
                update()
                old = analyze_motion(use_cache=True)
                self.scene.frame_set(9)
                self.assertEqual(analyze_motion(use_cache=True).cache_stats["mode"], "hit")
                edit()
                update()
                new = analyze_motion(use_cache=True)
                self.same(prepare.__name__, new, fresh())
                moved = max((a - b).length for role in old.positions for a, b in zip(old.positions[role], new.positions[role]))
                self.assertTrue(moved > 0.01 or old.mesh_min_z != new.mesh_min_z)

    def test_a_handle_and_a_new_key_in_the_same_edit(self):
        """cache_parcial: a alça de f13 e a chave nova em f23 são duas janelas, e nenhuma fica com a pose velha."""
        _arm, action = self.rig()
        for fc in sampler.iter_action_fcurves(action):
            for i in range(len(fc.keyframe_points) - 1, -1, -1):
                if (round(fc.keyframe_points[i].co.x) - 1) % 4:
                    fc.keyframe_points.remove(fc.keyframe_points[i])
            for key in fc.keyframe_points:
                key.handle_left_type = key.handle_right_type = 'FREE'
        analyze_motion(use_cache=True)
        fc = curve(action, ARM, "rotation_euler")
        fc.keyframe_points[3].handle_right.y += 1.5
        fc.keyframe_points[3].handle_left.y -= 1.5
        fc.keyframe_points.insert(23, 0.4)
        fc.update()
        got = analyze_motion(use_cache=True)
        self.assertEqual(got.cache_stats["mode"], "incremental")
        self.same("duas janelas", got, fresh())


class PoseTests(Base):
    def test_measuring_gives_the_pose_back(self):
        """pose_perdida: o ajuste ainda sem chave continua depois do botão; e a Action trocada aparece, sem sobrar a pose da outra."""
        arm, action = self.rig()
        bpy.context.view_layer.objects.active = arm
        bone = arm.pose.bones[ARM]
        bone["ik"] = 0.0
        bone.keyframe_insert('["ik"]', frame=1)
        arm.keyframe_insert("location", frame=1)
        self.scene.frame_set(10, subframe=0.25)
        bone.rotation_euler, bone["ik"], arm.location = (1, 0.5, 0.25), 1.0, (0.5, 0, 0)
        bpy.ops.motionlens.analyze()
        self.assertEqual((tuple(bone.rotation_euler), bone["ik"], tuple(arm.location)), ((1, 0.5, 0.25), 1.0, (0.5, 0, 0)))
        self.assertEqual((self.scene.frame_current, self.scene.frame_subframe), (10, 0.25))
        self.assertAlmostEqual(arm.evaluated_get(bpy.context.evaluated_depsgraph_get()).pose.bones[ARM].rotation_euler.x, 1.0, 5)
        other = bpy.data.actions.new("Outra")
        arm.animation_data.action = other
        bone.rotation_euler = (0.7, 0, 0)
        bone.keyframe_insert("rotation_euler", frame=1)
        arm.animation_data.action = action
        fresh()
        self.assertAlmostEqual(bone.rotation_euler.x, curve(action, ARM, "rotation_euler").evaluate(10.25), 5)

    def test_the_other_tools_give_the_pose_back(self):
        """pose_perdida: as ferramentas que percorrem os quadros, e a medida de um objeto."""
        arm, _action = self.rig(pop=True, mesh=True)
        bpy.context.view_layer.objects.active = arm
        card = bpy.data.objects.new("Carta", bpy.data.meshes.new("Carta"))
        self.scene.collection.objects.link(card)
        for f in (1, 20):
            card.location.x = f / 10
            card.keyframe_insert("location", frame=f)
        self.scene.frame_set(10)
        bone = arm.pose.bones[ARM]
        for tool in (motion_lens.analyze_strike, motion_lens.create_trails, motion_lens.create_ghosts, lambda: fresh(armature_name="Carta")):
            bone.rotation_euler, card.location = (1, 0.5, 0.25), (9, 0, 0)
            update()
            tool()
            self.assertEqual((tuple(bone.rotation_euler), tuple(card.location)), ((1, 0.5, 0.25), (9, 0, 0)), tool)

    def test_the_live_update_does_not_answer_itself(self):
        """pose_perdida: com um pai no rig o cache não vale; repor a pose não pode chamar o Auto-Live de novo."""
        arm, _action = self.rig()
        bpy.context.view_layer.objects.active = arm
        root = bpy.data.objects.new("Pai", None)
        self.scene.collection.objects.link(root)
        arm.parent = root
        self.scene.frame_set(10)
        self.scene.motion_lens_live_auto = True
        self.addCleanup(setattr, self.scene, "motion_lens_live_auto", False)
        sampler.register_live_sampler_handler()
        sampler.add_live_callback(viewport_overlay._on_live_sampler_tick)
        self.addCleanup(sampler.remove_live_callback, viewport_overlay._on_live_sampler_tick)
        timer = sampler._run_debounced_live_update
        arm.pose.bones[ARM].rotation_euler = (1, 0.5, 0.25)
        update()
        self.assertTrue(bpy.app.timers.is_registered(timer))
        bpy.app.timers.unregister(timer)
        timer()
        update()
        self.assertEqual(motion_lens.get_last_analysis().cache_stats["mode"], "cold")
        self.assertEqual(tuple(arm.pose.bones[ARM].rotation_euler), (1, 0.5, 0.25))
        self.assertFalse(bpy.app.timers.is_registered(timer))
        arm.pose.bones[ARM].rotation_euler = (1.5, 0.5, 0.25)
        update()
        self.assertTrue(bpy.app.timers.is_registered(timer), "a edicao seguinte tem de acordar o Auto-Live")
        bpy.app.timers.unregister(timer)
        sampler._LIVE_PENDING = False

    def test_edit_mode_and_rest_position_are_refused(self):
        """modo_edicao: a pose de repouso não vale 100, no painel, na linha de comando nem na peça que um osso carrega."""
        arm, _action = self.rig(pop=True)
        bpy.context.view_layer.objects.active = arm
        card = bpy.data.objects.new("Carta", None)
        self.scene.collection.objects.link(card)
        card.parent, card.parent_type, card.parent_bone = arm, 'BONE', "mixamorig:LeftHand"
        bpy.ops.object.mode_set(mode='EDIT')
        for name in (arm.name, "Carta"):
            with self.assertRaisesRegex(RuntimeError, "Edit Mode.*Tab"):
                fresh(armature_name=name)
        code, out = cli("audit", "--target", arm.name, "--min-score", 80, "--out", self.tmp)
        self.assertEqual(code, 3)
        self.assertIn("Edit Mode", out["error"])
        bpy.ops.object.mode_set(mode='OBJECT')
        arm.data.pose_position = 'REST'
        with self.assertRaisesRegex(RuntimeError, "Rest Position.*Pose Position"):
            fresh(armature_name=arm.name)


class ContractTests(Base):
    def with_contract(self, spec):
        self.scene.motion_lens_contract = spec if isinstance(spec, str) else json.dumps(spec)
        return fresh()

    def test_a_contract_that_checks_nothing_does_not_raise_the_score(self):
        """contrato_vazio"""
        self.rig(pop=True)
        bare = fresh()
        for spec, note in (({"max_slidee": 0.001}, "max_slidee"), ({"nome": "golpe"}, "nome"), ({"min_overall_score": 40}, "")):
            got = self.with_contract(spec)
            self.assertEqual((got.overall_score, got.category_scores["contract"].score), (bare.overall_score, None), spec)
            self.assertEqual([n for n in got.contract["notes"] if note in n], got.contract["notes"], spec)
            self.assertEqual(len(got.contract["notes"]), bool(note))
        self.assertGreater(self.with_contract({"frame_start": 1}).overall_score, bare.overall_score)

    def test_the_minimum_is_for_the_movement(self):
        """contrato_vazio: 46,7 não passa em 50 com a ajuda do próprio contrato, nem com o do lado cumprido."""
        arm, _action = self.rig(pop=True)
        bare = fresh().score_text
        for spec in ({"min_overall_score": 50}, {"min_overall_score": 50, "frame_start": 1}):
            violations = self.with_contract(spec).contract["violations"]
            self.assertEqual(len(violations), 1, spec)
            self.assertIn(bare, violations[0])
        self.scene.motion_lens_contract = ""
        self.assertEqual(cli("audit", "--target", arm.name, "--min-score", 50, "--contract", '{"nome": "golpe"}', "--out", self.tmp)[0], 1)
        code, out = cli("audit", "--target", arm.name, "--contract", '{"min_overall_score": 40}', "--out", self.tmp)
        self.assertEqual((code, out["results"][0]["gates"]), (0, ["contrato"]))

    def test_a_contact_that_never_happens_is_a_violation(self):
        """contato_ausente: pé que nunca toca o chão, e osso que não existe."""
        _arm, action = self.rig()
        self.lift(action)
        for bone in ("LeftFoot", "LeftFot"):
            found = self.with_contract({"windows": {"contact": {"start": 10, "end": 12, "bones": [bone]}}})
            self.assertEqual(len(found.contract["violations"]), 1, bone)
            self.assertIn(bone, found.contract["violations"][0])
            self.assertLess(found.category_scores["contract"].score, 100.0)
        loose = self.with_contract({"contact_window": [10, 12]})
        self.assertEqual((loose.contract["violations"], loose.category_scores["contract"].score), ([], None))
        self.assertTrue(any("Nenhum pe" in n for n in loose.contract["notes"]))

    def test_the_message_names_the_file(self):
        """Pista do contrato em arquivo: o que não existe, o quebrado e o salvo com BOM."""
        self.rig()
        with self.assertRaisesRegex(ValueError, "golpe.json' nao existe"):
            self.with_contract("C:/nao/ha/golpe.json")
        path = os.path.join(self.tmp, "golpe.json")
        with open(path, "w", encoding="utf-8-sig") as handle:
            handle.write('{"frame_start": 1}')
        self.assertEqual(self.with_contract(path).category_scores["contract"].score, 100.0)
        with open(path, "w", encoding="utf-8") as handle:
            handle.write('{"frame_start": }')
        with self.assertRaisesRegex(ValueError, "golpe.json nao e JSON"):
            self.with_contract(path)

    def test_a_bad_profile_file_changes_nothing(self):
        """Pista do perfil JSON com um valor de tipo errado."""
        path = os.path.join(self.tmp, "perfil.json")
        with open(path, "w", encoding="utf-8") as handle:
            json.dump({"motion_lens_contact_margin": 0.5, "motion_lens_pause_frames": "muitos"}, handle)
        before = self.scene.motion_lens_contact_margin
        with self.assertRaisesRegex(ValueError, "motion_lens_pause_frames"):
            load_profile(path=path)
        self.assertEqual(self.scene.motion_lens_contact_margin, before)


class ScoreTests(Base):
    def test_a_notice_does_not_weigh(self):
        """info_pesa: o sinal do quaternion troca e a pose não: avisos, e a mesma nota."""
        arm, action = self.rig()
        before = fresh().overall_score
        bone = arm.pose.bones["mixamorig:RightUpLeg"]
        bone.rotation_mode = 'QUATERNION'
        for f in range(1, 34):
            bone.rotation_quaternion = (-1 if f % 6 < 3 else 1, 0, 0, 0)
            bone.keyframe_insert("rotation_quaternion", frame=f)
        for key in curve(action, bone.name, "rotation_quaternion").keyframe_points:
            key.interpolation = 'CONSTANT'
        found = fresh()
        self.assertEqual({i.kind for i in found.all_issues if i.severity == "INFO"}, {"quat_sign"})
        self.assertEqual((found.counts[0], found.overall_score, found.category_scores["rig_hygiene"].score), (0, before, 100.0))

    def test_the_same_defect_weighs_the_same_at_any_rate(self):
        """Pista de fps.py: um salto de Euler em 2 s, a 24 e a 60 q/s."""
        got = []
        for rate in (24, 60):
            fixtures.reset_scene()
            self.scene.render.fps = rate
            self.addCleanup(setattr, self.scene.render, "fps", 24)
            arm = fixtures.make_mixamo_rig(with_mesh=False)
            fixtures.make_clean_motion_action(arm, motion_lens.resolve_rig(arm), frame_end=2 * rate + 1)
            fixtures.inject_euler_flip(arm, ARM, rate + 1)
            got.append(fresh().category_scores["rig_hygiene"].score)
        self.assertLess(abs(got[0] - got[1]), 1.0, got)

    def test_the_panel_and_the_command_line_use_the_same_profile(self):
        """base_perfil: gravar o baseline e auditar em seguida não acusa queda, com o perfil da cena ou com um pedido."""
        arm, _action = self.rig(pop=True)
        path = os.path.join(self.tmp, "base.json")
        self.scene.motion_lens_profile_preset = "STRIKE_COMBAT"
        panel = fresh().overall_score
        cli("save-baseline", "--target", arm.name, "--out", path)
        code, out = cli("audit", "--target", arm.name, "--baseline", path, "--out", self.tmp)
        self.assertEqual((code, out["results"][0]["overall_score"], self.scene.motion_lens_profile_preset), (0, panel, "STRIKE_COMBAT"))
        self.scene.motion_lens_profile_preset = "CUSTOM"
        self.assertEqual(cli("save-baseline", "--target", arm.name, "--profile", "STRIKE_COMBAT", "--out", path)[0], 0)
        with open(path, encoding="utf-8") as handle:
            self.assertEqual(json.load(handle)["profile"], "STRIKE_COMBAT")
        code, out = cli("audit", "--target", arm.name, "--profile", "CUSTOM", "--baseline", path, "--out", self.tmp)
        drops = [text for text in out["results"][0]["regressions"] if "Score geral" in text]
        self.assertTrue(drops and all("com STRIKE_COMBAT, agora CUSTOM" in text for text in drops), out["results"][0]["regressions"])
        self.assertIn("NAO_HA", cli("audit", "--target", arm.name, "--profile", "NAO_HA", "--out", self.tmp)[1]["error"])

    def test_copying_a_profile_keeps_the_ground(self):
        """Pista do botão ao lado do Perfil: a altura do chão é da cena, e Ctrl+Z desfaz a cópia."""
        self.scene.motion_lens_ground_z = 2.5
        self.addCleanup(setattr, self.scene, "motion_lens_ground_z", 0.0)
        self.scene.motion_lens_profile_preset = "LOCOMOTION"
        bpy.ops.motionlens.apply_preset()
        self.assertEqual(self.scene.motion_lens_ground_z, 2.5)
        self.assertAlmostEqual(self.scene.motion_lens_slide_threshold, 0.018, 5)
        self.scene.motion_lens_profile_preset = "CUSTOM"
        bpy.ops.motionlens.apply_preset()
        self.assertIn('UNDO', motion_lens.ML_OT_apply_preset.bl_options)


class SourceTests(Base):
    def test_an_nla_strip(self):
        """nla: a faixa em f101, sendo editada (Tab) ou não, no painel e na linha de comando."""
        arm, action = self.rig(pop=True)
        fixtures.inject_euler_flip(arm, "mixamorig:RightArm", 20)
        bpy.context.view_layer.objects.active = arm
        want = fresh()
        data = arm.animation_data
        track = data.nla_tracks.new()
        strip = track.strips.new("faixa", 101, action)
        data.action = None
        self.scene.frame_start, self.scene.frame_end = 101, 133
        panel = fresh()
        code, out = cli("audit", "--target", arm.name, "--out", self.tmp)
        self.assertEqual((code, out.get("results", [{}])[0].get("overall_score")), (0, panel.overall_score))
        track.select = strip.select = True
        data.nla_tracks.active, data.use_tweak_mode = track, True
        self.addCleanup(setattr, data, "use_tweak_mode", False)
        got = fresh()
        self.assertEqual((got.frames[0], got.frames[-1], got.score_text), (101, 133, want.score_text))
        self.assertEqual([(i.kind, i.bone, i.frame) for i in got.all_issues], [(i.kind, i.bone, i.frame + 100) for i in want.all_issues])
        motion_lens.create_trails(bones=["LeftArm"])
        self.assertIn("ML_tick_LeftArm_101", bpy.data.objects)
        self.assertEqual(motion_lens.analyze_strike()["frames"], got.frames)
        with self.assertRaisesRegex(RuntimeError, "NLA.*Tab"):
            apply_single_fix(issue_id=next(i.id for i in got.all_issues if i.fix_ids))
        code, out = cli("audit", "--target", arm.name, "--out", self.tmp)
        self.assertEqual((code, out["results"][0]["overall_score"]), (0, want.overall_score))
        code, out = cli("audit", "--target", arm.name, "--all-actions", "--out", self.tmp)
        self.assertEqual(code, 3)
        self.assertIn("NLA", out["error"])

    def test_the_audit_keeps_the_slot_of_the_rig(self):
        """nla, no mesmo trecho do cli.py: auditar trocava o slot do rig pelo primeiro da Action."""
        arm, action = self.rig(pop=True)
        twin = arm.copy()
        twin.name = "Gemeo"
        self.scene.collection.objects.link(twin)
        twin.animation_data.action = action
        twin.animation_data.action_slot = action.slots.new('OBJECT', "Gemeo")
        want = fresh(armature_name="Gemeo")
        _code, out = cli("audit", "--target", "Gemeo", "--out", self.tmp)
        self.assertEqual(out["results"][0]["overall_score"], want.overall_score)

    def test_an_empty_slot_is_a_still_rig(self):
        """Pista de slots: o personagem parado não recebe o salto de Euler das curvas do vizinho."""
        arm, action = self.rig()
        fixtures.inject_euler_flip(arm, ARM, 20)
        twin = arm.copy()
        twin.name = "Gemeo"
        self.scene.collection.objects.link(twin)
        twin.animation_data.action = action
        twin.animation_data.action_slot = action.slots.new('OBJECT', "Gemeo")
        self.assertNotIn("euler_flip", {i.kind for i in fresh(armature_name="Gemeo").all_issues})
        self.assertEqual(list(sampler.iter_action_fcurves(action, twin.animation_data.action_slot)), [])

    def test_a_curve_without_keys_does_not_move_the_start(self):
        """Pista de curva_vazia."""
        _arm, action = self.rig()
        for fc in sampler.iter_action_fcurves(action):
            for key in fc.keyframe_points:
                key.co_ui.x += 100
            fc.update()
        action.fcurve_ensure_for_datablock(bpy.context.object, "location", index=0)
        self.assertEqual((fresh().frames[0], fresh().frames[-1]), (101, 133))

    def test_a_mesh_that_is_off_is_not_measured(self):
        """malha_oculta: a versão velha, desligada ou em outra cena, não atravessa o chão; e com todas desligadas há um aviso."""
        arm, _action = self.rig(mesh=True)
        body = next(o for o in bpy.data.objects if o.type == 'MESH')
        want = fresh()
        old = body.copy()
        self.scene.collection.objects.link(old)
        old.location.z, old.hide_viewport = -3, True
        update()
        self.assertEqual((fresh().score_text, fresh().mesh_min_z), (want.score_text, want.mesh_min_z))
        bpy.context.view_layer.objects.active = arm
        self.assertEqual(motion_lens.create_ghosts(frames=[1, 9]), 2)
        self.scene.collection.objects.unlink(old)
        old.hide_viewport = False
        other = bpy.data.scenes.new("Outra")
        self.addCleanup(bpy.data.scenes.remove, other)
        other.collection.objects.link(old)
        self.assertEqual((fresh().score_text, fresh().target["notes"]), (want.score_text, []))
        body.hide_viewport = True
        update()
        off = fresh()
        self.assertEqual(set(off.mesh_min_z), {None})
        self.assertIn(body.name, build_report(analysis=off).split("FRAMES SUSPEITOS")[0])


class BoneTests(Base):
    def bones(self, arm) -> dict[str, str]:
        return motion_lens.resolve_rig(arm).legacy_roles_dict()

    def test_the_rigify_metarig(self):
        """metarig: o quadril é spine e a cabeça é spine.006; mas não em um rig que tem o próprio quadril."""
        names = {role: name[4:] for role, name in self.bones(fixtures.make_rigify_rig()).items() if name.startswith("DEF-")}
        specs = fixtures._humanoid_bone_geometry({**names, "Head": "spine.004"})
        crown = ("spine.006", (0, 0, 1.6), (0, 0, 1.72), "spine.004", False)
        face = [("face", (0, 0, 1.6), (0, 0, 1.7), "spine.006", False),
                *((f"forehead.{s}", (x, -0.05, 1.68), (x, -0.05, 1.76), "face", False) for s, x in (("L", 0.03), ("R", -0.03))),
                ("tongue", (0, 0, 1.6), (0, -0.05, 1.6), "face", False), ("tongue.001", (0, -0.05, 1.6), (0, -0.1, 1.6), "tongue", True)]
        found = self.bones(fixtures._create_armature_from_spec("metarig", [*specs, crown, *face]))
        self.assertEqual([found.get(r) for r in ("Hips", "Spine", "Chest", "Neck", "Head", "Tail1")],
                         ["spine", "spine.001", "spine.003", "spine.004", "spine.006", None])
        own = [("pelvis", (0, 0, 0.9), (0, 0, 0.95), None, False), *((n, h, t, "pelvis" if p is None else p, c) for n, h, t, p, c in specs)]
        self.assertEqual(self.bones(fixtures._create_armature_from_spec("proprio", own))["Hips"], "pelvis")

    def test_the_measured_bone_is_the_one_the_mesh_follows(self):
        """rigify_fk: gravar chave no controle de IK parado não troca a mão medida; escala e curvas vêm do controle que se move."""
        names = self.bones(fixtures.make_rigify_rig())
        specs = fixtures._humanoid_bone_geometry(names)
        shape = {name: (head, tail) for name, head, tail, _p, _c in specs}
        chain = (("upper_arm", None), ("forearm", "upper_arm_fk.L"), ("hand", "forearm_fk.L"))
        controls = [(f"{part}_fk.L", *shape[f"DEF-{part}.L"], parent, False) for part, parent in chain]
        controls.append(("hand_ik.L", *shape["DEF-hand.L"], None, False))
        arm = fixtures._create_armature_from_spec("Rigify", [*specs, *controls])
        for name, *_rest in controls:
            arm.data.bones[name].use_deform = False
        for part, _parent in chain:
            rule = arm.pose.bones[f"DEF-{part}.L"].constraints.new('COPY_TRANSFORMS')
            rule.target, rule.subtarget = arm, f"{part}_fk.L"
        hand = arm.pose.bones["hand_fk.L"]
        for f in range(1, 34):
            arm.pose.bones["upper_arm_fk.L"].rotation_euler.x = float(np.sin(f / 5))
            arm.pose.bones["upper_arm_fk.L"].keyframe_insert("rotation_euler", frame=f)
            hand.rotation_euler.y = 6.2831853 if f > 20 else 0.0
            hand.keyframe_insert("rotation_euler", frame=f)
        hand.scale = (1.5, 1.5, 1.5)
        before = fresh()
        self.assertIn(("euler_flip", "LeftHand"), {(i.kind, i.bone) for i in before.all_issues})
        for f in (1, 33):
            arm.pose.bones["hand_ik.L"].keyframe_insert("location", frame=f)
        after = fresh()
        self.assertEqual((after.roles["LeftHand"], after.rig_map.control_for("LeftHand")), ("DEF-hand.L", "hand_fk.L"))
        self.assertGreater(max(after.speed["LeftHand"]), 0.01)
        self.assertEqual((after.score_text, after.count_text), (before.score_text, before.count_text))
        self.assertAlmostEqual(after.scales["LeftHand"][0].x, 1.5, 4)
        self.assertEqual(motion_lens.create_exaggeration_variants(preserve_contacts=False)["source"], arm.animation_data.action.name.rsplit("_Exagero_", 1)[0])
        keyed = {fc.data_path.split('"')[1] for fc in sampler.iter_action_fcurves(arm.animation_data.action, arm.animation_data.action_slot)}
        self.assertFalse({n for n in keyed if n.startswith("DEF-") and n.endswith("hand.L")}, "o exagero tem de ir para o controle")

    def test_leg_knee_foot(self):
        """Pista de nomes: em 'leg, knee, foot' a perna de cima é leg."""
        plain = {r: r.lower() for r in ("Hips", "Spine", "Chest", "Head")}
        for style in ("{part}_{s}", "{side} {part}"):
            names = dict(plain)
            for side in ("Left", "Right"):
                for role, part in (("Arm", "arm"), ("ForeArm", "elbow"), ("Hand", "hand"), ("UpLeg", "leg"), ("Leg", "knee"), ("Foot", "foot")):
                    names[side + role] = style.format(part=part, s=side[0].lower(), side=side)
            fixtures.reset_scene()
            arm = fixtures._create_armature_from_spec("Joelho", fixtures._humanoid_bone_geometry(names))
            found = self.bones(arm)
            self.assertEqual({r: found.get(r) for r in names}, names)

    def test_a_wrong_name_in_the_map_is_said(self):
        """Pista do Mapa JSON."""
        self.rig()
        self.scene.motion_lens_bone_map = '{"Hips": "rooot"}'
        self.assertIn("rooot", build_report(analysis=fresh()))


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], *(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ())], verbosity=2)
