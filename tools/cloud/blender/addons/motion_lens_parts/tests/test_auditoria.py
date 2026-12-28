"""Um teste para cada defeito que a auditoria das duas 1.1 juntas encontrou."""
from __future__ import annotations

import contextlib
from dataclasses import replace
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
from motion_lens_parts import fixes, viewport_overlay  # noqa: E402
from motion_lens_parts.analysis import analyze_motion  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.common import TRAIL_COLL, resolve_target  # noqa: E402
from motion_lens_parts.comparison import compare_baseline, save_baseline  # noqa: E402
from motion_lens_parts.contract import load_profile, save_profile  # noqa: E402
from motion_lens_parts.prop_analysis import analyze_tracks  # noqa: E402
from motion_lens_parts.scoring import compute_scores  # noqa: E402
from motion_lens_parts.sheets import render_contact_sheet  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.throw.analyze import analyze_track as throw_analyze  # noqa: E402
from motion_lens_parts.throw.synth import make_throw  # noqa: E402
from motion_lens_parts.throw.track import load_tracks, tracks_to_data  # noqa: E402
from motion_lens_parts.trajectory import load_gesture_tracks  # noqa: E402


OLD = os.path.join(_HERE, "dados", "gesto_giro.json")
LOOSE = os.path.join(_HERE, "dados", "giro_solto_da_mao.json")


def alerts(result) -> list[str]:
    return sorted(i.kind for i in result["all_issues"] if i.severity != "INFO")


def plane(name: str = "Carta", size: float = 1.0):
    mesh = bpy.data.meshes.new(name)
    s = size / 2
    mesh.from_pydata([(-s, 0, -s), (s, 0, -s), (s, 0, s), (-s, 0, s)], [], [(0, 1, 2, 3)])
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def fly(ob, last: int = 20, length: float = 3.0) -> None:
    for f in range(1, last + 1):
        u = (f - 1) / (last - 1)
        ob.location = (length * u * u * (3 - 2 * u), 0.0, 0.0)
        ob.keyframe_insert("location", frame=f)


def shader(ob, first, last, frames: int = 20):
    mat = bpy.data.materials.new("Brilho")
    mat.use_nodes = True
    color = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs["Base Color"]
    for f, value in ((1, first), (frames, last)):
        color.default_value = (*value, 1.0)
        color.keyframe_insert("default_value", frame=f)
    ob.data.materials.append(mat)
    return mat


class Base(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
            motion_lens.register()

    def setUp(self):
        fixtures.reset_scene()
        fixes.clear_preview_session()
        self.tmp = tempfile.mkdtemp(prefix="ml_auditoria_")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.scene = bpy.context.scene
        self.scene.motion_lens_target = self.scene.motion_lens_target_bone = ""
        self.scene.motion_lens_contract = ""

    def rig(self, pop: bool = True, mesh: bool = False):
        arm = fixtures.make_mixamo_rig(with_mesh=mesh)
        rig_map = motion_lens.resolve_rig(arm)
        action = fixtures.make_clean_motion_action(arm, rig_map)
        if pop:
            fixtures.inject_pop(arm, rig_map.bone_for("LeftArm"), frame=15)
        return arm, action


class TargetTests(Base):
    def test_a_carried_card_is_not_swapped_for_its_rig(self):
        """compat-1: a carta levada por um pai, ou por NLA, tem movimento próprio."""
        bone = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
        self.scene.collection.objects.link(bone)
        bpy.context.view_layer.objects.active = bone
        bpy.ops.object.mode_set(mode='EDIT')
        bone.data.edit_bones.new("b0").tail = (0, 0, 1)
        bpy.ops.object.mode_set(mode='OBJECT')
        card = plane()
        card.modifiers.new("Rig", 'ARMATURE').object = bone
        self.assertEqual(resolve_target(name="Carta").name, "Rig")
        hand = bpy.data.objects.new("Mao", None)
        self.scene.collection.objects.link(hand)
        fly(hand)
        card.parent = hand
        self.assertEqual(resolve_target(name="Carta").name, "Carta")
        self.assertIsNotNone(analyze_motion(armature_name="Carta").overall_score)
        card.parent = None
        fly(card)
        strip = card.animation_data.nla_tracks.new().strips.new("voo", 1, card.animation_data.action)
        card.animation_data.action = None
        self.assertEqual((strip.mute, resolve_target(name="Carta").name), (False, "Carta"))

    def test_a_body_mesh_still_leads_to_the_rig(self):
        arm, _action = self.rig(mesh=True)
        body = next(o for o in self.scene.objects if o.type == 'MESH')
        root = bpy.data.objects.new("Raiz", None)
        self.scene.collection.objects.link(root)
        fly(root)
        arm.parent = root
        if body.parent is None:
            body.parent = root
        self.assertEqual(resolve_target(name=body.name).name, arm.name)

    def test_editing_tools_refuse_another_target(self):
        """blender-8: com a carta ativa, ou com o campo Osso preenchido, nada muda no personagem."""
        arm, action = self.rig()
        bpy.context.view_layer.objects.active = plane()
        for tool in (motion_lens.apply_impact, motion_lens.create_exaggeration_variants):
            with self.assertRaisesRegex(RuntimeError, "Armature|armature"):
                tool()
        bpy.context.view_layer.objects.active = arm
        self.scene.motion_lens_target_bone = "mixamorig:RightHand"
        with self.assertRaisesRegex(RuntimeError, "campo Osso"):
            motion_lens.run_closed_loop_optimizer()
        self.assertEqual(arm.animation_data.action, action)

    def test_root_motion_is_audited(self):
        """compat-3: a Action que só move a Armature inteira entra em --all-actions."""
        arm, action = self.rig(pop=False)
        root = bpy.data.actions.new("Raiz")
        arm.animation_data.action = root
        fly(arm, last=30)
        arm.animation_data.action = action
        with contextlib.redirect_stdout(io.StringIO()):
            run_cli(["audit", "--all-actions", "--out", self.tmp])
        text = "".join(open(os.path.join(d, f), encoding="utf-8").read() for d, _s, fs in os.walk(self.tmp) for f in fs if f.endswith(".json"))
        found = json.loads(text) if text.count('"skipped_actions"') == 1 and text.lstrip().startswith("{") else {}
        self.assertNotIn("Raiz", str(found.get("skipped_actions")))
        self.assertIn('"Raiz"', text)


class KeepTheSourceTests(Base):
    def test_the_original_action_survives_saving(self):
        """blender-1: sem usuário e sem marca, o Blender a descartaria ao salvar."""
        arm, action = self.rig()
        path = os.path.join(self.tmp, "a.blend")
        name = action.name
        for tool in (motion_lens.preview_fix, motion_lens.apply_impact, motion_lens.create_exaggeration_variants):
            arm.animation_data.action, action.use_fake_user = action, False
            tool()
            self.assertTrue(action.use_fake_user, tool.__name__)
        bpy.data.libraries.write(path, set(bpy.data.actions), fake_user=False)
        with bpy.data.libraries.load(path) as (inside, _out):
            self.assertIn(name, inside.actions)

    def test_an_optimizer_that_finds_nothing_leaves_nothing(self):
        arm, action = self.rig(pop=False)
        before = {a.name for a in bpy.data.actions}
        done = motion_lens.run_closed_loop_optimizer(max_iterations=1)
        if not done["accepted_fixes"]:
            self.assertEqual((arm.animation_data.action, done["result_action"]), (action, action.name))
            self.assertEqual({a.name for a in bpy.data.actions}, before)

    def test_rejecting_a_color_fix_restores_the_shader(self):
        """blender-5"""
        arm, _action = self.rig(mesh=True)
        body = next(o for o in self.scene.objects if o.type == 'MESH')
        mat = shader(body, (0.1, 0.1, 0.8), (0.9, 0.2, 0.1), 33)
        source = mat.node_tree.animation_data.action
        found = next(i for i in analyze_motion(use_cache=False).all_issues if "fix_color_loop" in i.fix_ids)
        fixes.preview_fix(issue_id=found.id, fix_id="fix_color_loop")
        self.assertNotEqual(mat.node_tree.animation_data.action, source)
        clone = mat.node_tree.animation_data.action.name
        fixes.reject_preview_fix()
        self.assertEqual(mat.node_tree.animation_data.action, source)
        self.assertNotIn(clone, bpy.data.actions)

    def test_a_dead_preview_cannot_be_accepted(self):
        """blender-6"""
        arm, action = self.rig()
        fixes.preview_fix()
        arm.animation_data.action = action
        self.assertIsNone(fixes.get_preview_session())
        with self.assertRaisesRegex(RuntimeError, "nao esta mais ativo"):
            fixes.accept_preview_fix()
        fixes.preview_fix()
        self.assertIsNotNone(fixes.get_preview_session())
        self.assertEqual(fixes.accept_preview_fix()["active_action"], arm.animation_data.action.name)

    def test_tools_that_change_the_file_can_be_undone(self):
        """blender-7"""
        for name in ("ghosts", "trails", "clear", "apply_impact", "create_smear", "create_exaggeration_variants", "ai_improve_animation"):
            self.assertIn('UNDO', getattr(motion_lens, f"ML_OT_{name}").bl_options, name)


class MeasureTests(Base):
    def test_the_cache_sees_a_parent_and_the_frame_rate(self):
        """blender-2"""
        arm, _action = self.rig(pop=False)
        parent = bpy.data.objects.new("Pai", None)
        self.scene.collection.objects.link(parent)
        arm.parent = parent
        analyze_motion()
        parent.keyframe_insert("location", frame=1)
        parent.location.x = 9.0
        parent.keyframe_insert("location", frame=17)
        self.scene.frame_set(1)
        self.assertEqual(analyze_motion().overall_score, analyze_motion(use_cache=False).overall_score)
        arm.parent = None
        analyze_motion()
        self.scene.render.fps = 60
        self.assertEqual(analyze_motion().fps, 60.0)
        self.assertEqual(analyze_motion().cache_stats["mode"], "hit")

    def test_only_the_keys_of_its_own_slot(self):
        """blender-9"""
        arm, action = self.rig()
        before, strike = analyze_motion(use_cache=False), motion_lens.analyze_strike()
        door = bpy.data.objects.new("Porta", None)
        self.scene.collection.objects.link(door)
        door.animation_data_create().action = action
        door.animation_data.action_slot = action.slots.new('OBJECT', "Porta")
        for f in (1, 200):
            door.keyframe_insert("location", frame=f)
        after = analyze_motion(armature_name=arm.name, use_cache=False)
        self.assertEqual((after.frames, after.overall_score), (before.frames, before.overall_score))
        bpy.context.view_layer.objects.active = arm
        self.assertEqual(str(motion_lens.analyze_strike()), str(strike))
        motion_lens.create_trails()
        self.assertEqual(max(len(s.points) for o in bpy.data.collections[TRAIL_COLL].objects if o.type == 'CURVE' for s in o.data.splines), 33)

    def test_a_flying_card_does_not_flash(self):
        """blender-4: fora da vista não é preto."""
        card, still = plane(), plane("Parada")
        for ob in (card, still):
            shader(ob, (0.5, 0.3, 0.1), (0.55, 0.3, 0.1))
        fly(card, length=6.0)

        def color(name):
            result = analyze_motion(armature_name=name, use_cache=False)
            self.assertTrue(result.color_analysis["has_animated_color"])
            return [k for k in alerts(result) if k.startswith("cor_")]

        want = color("Parada")
        for frame in (1, 20):
            self.scene.frame_set(frame)
            self.assertEqual(color("Carta"), want, frame)

    def test_a_scene_that_records_video(self):
        """blender-3"""
        arm, _action = self.rig(mesh=True)
        body = next(o for o in self.scene.objects if o.type == 'MESH')
        shader(body, (0.1, 0.1, 0.8), (0.9, 0.2, 0.1), 33)
        out = self.scene.render.image_settings
        out.media_type, out.file_format = 'VIDEO', 'FFMPEG'
        self.scene.motion_lens_output_dir = self.tmp
        analyze_motion(use_cache=False)
        render_contact_sheet(bpy.context)
        self.assertEqual((out.media_type, out.file_format), ('VIDEO', 'FFMPEG'))

    def test_a_foreign_contract_key_is_a_note(self):
        """compat-2"""
        fly(plane())
        self.scene.motion_lens_contract = '{"frame_start": 1, "frame_end": 30}'
        result = analyze_motion(armature_name="Carta")
        self.assertIsNotNone(result.overall_score)
        self.assertEqual(len(result.contract["notes"]), 2)

    def test_release(self):
        """compat-4 e compat-9"""
        fly(plane(), last=30)
        for name in ("Carta solta", "jogador_soltou", "F_release"):
            self.scene.timeline_markers.clear()
            self.scene.timeline_markers.new(name, frame=10)
            result = analyze_motion(armature_name="Carta")
            self.assertIsNotNone(result.category_scores["handoff"].score, name)
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(run_cli(["prop-audit", "--object", "Carta", "--contract", '{"release": 10.5}'])[0], 3)

    def test_notices_are_not_alerts(self):
        """blender-12"""
        made = motion_lens.import_gesture(LOOSE, bpy.context, "Giro_calmo_0")
        self.assertTrue(made)
        result = analyze_motion(bpy.context)
        self.assertEqual(result.counts[0], len(alerts(result)))
        self.assertTrue(result.count_text.startswith("0 alertas"), result.count_text)


class OldNamesTests(Base):
    def test_calls_and_keys_that_worked(self):
        """compat-6 e compat-8"""
        fly(plane())
        self.assertEqual(motion_lens.resolve_target(bpy.context, "Carta")[0].name, "Carta")
        result = analyze_motion(armature_name="Carta")
        self.assertIs(result.category_scores["landing"], result.category_scores["contacts_weight"])
        self.assertIn("landing", result.to_dict()["category_scores"])
        self.assertNotIn("landing", list(result.category_scores))
        self.assertIn("Carta", result.positions)
        for key in ("tem", "avisos", "amostras_da_fonte", "avaliado"):
            self.assertIn(key, result.coverage)
        compute_scores([], 24, "CUSTOM", False, False, {"contacts_weight"})
        name, track = next(iter(load_gesture_tracks(LOOSE).items()))
        self.assertTrue(motion_lens.import_gesture(context=bpy.context, tracks={name: track}))

    def test_default_paths(self):
        """blender-11 e compat-7"""
        self.rig()
        self.scene.motion_lens_output_dir = self.tmp
        with self.assertRaisesRegex(RuntimeError, "salve um antes"):
            compare_baseline()
        path = save_baseline()
        self.assertTrue(compare_baseline()["passed"])
        save_profile()
        load_profile()
        data = json.load(open(path, encoding="utf-8"))
        data["category_scores"] = {k: 100.0 for k in data["category_scores"]}
        del data["not_evaluated"]
        json.dump(data, open(path, "w", encoding="utf-8"))
        self.assertFalse([r for r in compare_baseline(score_drop_tolerance=200.0)["regressions"] if "avaliado no baseline" in r])

    def test_trails_in_a_second_scene(self):
        """blender-10"""
        arm, _action = self.rig()
        motion_lens.create_trails()
        other = bpy.data.scenes.new("Cena2")
        self.addCleanup(bpy.data.scenes.remove, other)
        other.collection.objects.link(arm)
        with bpy.context.temp_override(scene=other, view_layer=other.view_layers[0], active_object=arm):
            motion_lens.create_trails(bpy.context)
        self.assertIn(bpy.data.collections[TRAIL_COLL], other.collection.children_recursive)


class EngineTests(Base):
    """Os dois comandos leem o mesmo arquivo e dão a mesma nota, ou o recusam do mesmo jeito."""

    def saved(self, tracks, change=None) -> str:
        data = tracks_to_data({track.name: track for track in tracks})
        for take in data["trilhas"].values():
            if change is not None:
                change(data, take)
        path = os.path.join(self.tmp, "g.json")
        with open(path, "w", encoding="utf-8") as handle:
            json.dump(data, handle)
        return path

    def both(self, path):
        mine = analyze_tracks(load_gesture_tracks(path))["takes"]
        theirs = {name: throw_analyze(track) for name, track in load_tracks(path).items()}
        self.assertEqual({k: v["overall_score"] for k, v in mine.items()}, {k: v.overall_score for k, v in theirs.items()})
        return next(iter(mine.values()))

    def test_another_screen_size(self):
        """veredito-1: a mesma gravação em uma tela de metade do tamanho."""
        track = make_throw(gesture=(0.0, -800.0), defects={"speed": 2.0})

        def half(data, take):
            data["tela"] = [v / 2 for v in data["tela"]]
            for row in take["quadros"]:
                row.update({key: [v / 2 for v in row[key]] for key in ("px", "dedo") if row.get(key) is not None})
        whole, small = self.both(self.saved([track])), self.both(self.saved([track], half))
        self.assertIn("velocidade_solta_do_gesto", alerts(small))
        self.assertAlmostEqual(small["overall_score"], whole["overall_score"], delta=0.3)

    def test_without_a_camera(self):
        """veredito-9"""
        self.both(self.saved(list(load_tracks(OLD).values())[:2], lambda data, _take: data.pop("camera", None)))

    def test_a_frame_with_no_size(self):
        """veredito-10"""
        def crush(_data, take):
            rows = [r for r in take["quadros"] if r["fase"] != "arraste"]
            rows[5]["base"] = [0.0] * 9
        self.assertIn("tamanho_zero", alerts(self.both(self.saved([next(iter(load_tracks(LOOSE).values()))], crush))))

    def test_irregular_files(self):
        """veredito-12"""
        track = next(iter(load_tracks(LOOSE).values()))

        def one_null(_data, take):
            take["quadros"][-3]["corpo"] = None

        def only_drag(_data, take):
            for row in take["quadros"]:
                row["fase"] = "arraste"
        self.both(self.saved([track], one_null))
        path = self.saved([track], only_drag)
        for reader in (load_tracks, load_gesture_tracks):
            with self.assertRaises(ValueError):
                reader(path)

    def test_a_long_wobble_does_not_crash(self):
        """veredito-3: gravações cortadas no começo do voo."""
        for track in load_tracks(OLD).values():
            for flown in range(2, 8):
                keep = slice(0, track.cut + flown)
                cut = replace(track, **{key: getattr(track, key)[keep] for key in ("t", "pos", "base", "corpo", "bend", "finger", "px", "trails")
                                        if getattr(track, key) is not None})
                throw_analyze(cut)

    def test_a_declared_shape_excuses_only_shape(self):
        """veredito-7"""
        def grown(_data, take):
            for row in take["quadros"][-8:]:
                row["base"] = [v * 1.05 for v in row["base"]]
        tracks = load_gesture_tracks(self.saved([load_tracks(LOOSE)["Giro_medio_1"]], grown))
        found = analyze_tracks(tracks, {"declared": [{"t": [0, 0.7]}]})["takes"]["Giro_medio_1"]
        self.assertIn("pose_final_errada", alerts(found))

    def test_the_contract_pose_uses_the_axis_of_the_file(self):
        """veredito-8"""
        path = self.saved([load_tracks(LOOSE)["Giro_medio_1"]])
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
        self.assertEqual(data["eixo_vertical"], "Z")
        last = data["trilhas"]["Giro_medio_1"]["quadros"][-1]
        found = analyze_tracks(load_gesture_tracks(path), {"final_pose": {"pos": last["pos"], "base": last["base"]}})["takes"]["Giro_medio_1"]
        self.assertEqual(found["contract"]["violations"], [])

    def test_a_bigger_corner_never_weighs_less(self):
        """veredito-6"""
        def weight(degrees):
            turn = np.radians(degrees)
            track = make_throw(name="Quina", flight_s=24 / 60.0)
            camera, n = track.camera, track.cut
            place = np.array([(300.0, 1500.0)])
            for i in range(len(track) - n - 1):
                way = (0.0, -1.0) if i < 12 else (np.sin(turn), -np.cos(turn))
                place = np.vstack((place, place[-1] + 25.0 * np.array(way)))
            depth = float(np.median(camera.project(track.pos)[1]))
            pos = camera.unproject(place, np.full(len(place), depth))
            bent = replace(track, pos=np.vstack((track.pos[:n] - track.pos[n - 1] + pos[0], pos)), px=None)
            return max((i.score for i in throw_analyze(bent).issues if i.kind == "quina"), default=0.0)
        sizes = [weight(d) for d in (40, 59, 61, 80, 120)]
        self.assertGreater(sizes[1], 0.0)
        self.assertEqual(sizes, sorted(sizes))

    def test_a_journal_from_another_ruler(self):
        """compat-5"""
        path = os.path.join(self.tmp, "j.jsonl")
        call = ["prop-audit", "--json", OLD, "--take", "Giro_medio_1", "--journal", path]
        with contextlib.redirect_stdout(io.StringIO()):
            run_cli(call)
            with open(path, encoding="utf-8") as handle:
                first = json.loads(handle.readline())
            del first["regua"]
            with open(path, "w", encoding="utf-8") as handle:
                handle.write(json.dumps(first) + "\n")
            run_cli(call)
            run_cli(call)
        with open(path, encoding="utf-8") as handle:
            _old, second, third = map(json.loads, handle)
        self.assertNotIn("mudou_desde_a_anterior", second)
        self.assertIn("aviso", second)
        self.assertIn("mudou_desde_a_anterior", third)

    def test_constant_scale_is_the_size_of_the_piece(self):
        """veredito-2: sem Apply Scale, a mesma carta com o mesmo pulo tem a mesma nota."""
        self.scene.render.fps = 60
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        self.scene.collection.objects.link(cam)
        cam.location = (0.0, 0.0, 9.0)
        self.scene.timeline_markers.new("Soltar", frame=11)
        self.scene.camera = cam
        seen = {}
        for name, scale in (("Lisa", (1.0, 1.0, 1.0)), ("Grande", (5.0, 7.15, 1.0)), ("Pequena", (0.5, 0.715, 1.0))):
            card = plane(name)
            for v in card.data.vertices:
                v.co = (v.co.x / scale[0], v.co.z * 1.43 / scale[1], 0.0)
            card.scale = scale
            for f in range(1, 31):
                u = (f - 1) / 29
                card.location = (3.0 * u * u * (3 - 2 * u), 0.25 if f >= 12 else 0.0, 0.0)
                card.keyframe_insert("location", frame=f)
            result = analyze_motion(armature_name=name)
            seen[name] = (round(result.overall_score, 1), alerts(result))
        self.assertIn("pulo_de_posicao", seen["Lisa"][1])
        self.assertEqual(seen["Grande"], seen["Lisa"])
        self.assertEqual(seen["Pequena"], seen["Lisa"])

    def test_hud_title_never_reaches_the_score(self):
        """janela-1: o título do HUD passava por baixo da nota; agora perde a etiqueta e depois encolhe até caber."""
        import blf

        def width(text, size):
            blf.size(0, size)
            return blf.dimensions(0, text)[0]

        for rig in ("MIXAMO", "OBJECT", "RIGIFY", "CUSTOM_TOPOLOGY"):
            for profile in ("CUSTOM", "PROP_THROW", "STYLIZED_CARTOON"):
                for score, size in (("SCORE 100.0", 15), ("SCORE 46.7", 15), ("NAO_AVALIADO", 12)):
                    room = viewport_overlay.HUD_RECT[2] - 40 - width(score, size)
                    text, letters = viewport_overlay.title_text(["MOTION LENS 1.1.0", rig, profile], "[INCREMENTAL]", room, width)
                    self.assertLessEqual(width(text, letters), room, text)
                    self.assertIn(profile, text)
        self.assertEqual(viewport_overlay.title_text(["A", "B"], "[HIT]", 999.0, width), ("A  |  B  [HIT]", 13))

    def test_hud_names_the_pillars_like_the_panel(self):
        """janela-2: para a carta, o HUD dizia Timing e Arcos onde o painel diz Ritmo e Trajetória."""
        ob = plane()
        fly(ob)
        result = analyze_motion(armature_name=ob.name)
        line = viewport_overlay._pillar_line(result)
        self.assertNotIn("Timing", line)
        shown = [c.label for c in result.category_scores.values() if c.evaluated and c.label in line]
        self.assertTrue(shown, line)

    def test_path_fields_accept_blend_relative(self):
        """janela-3: sem a opção, o Blender pinta de vermelho o "//" que o add-on aceita e usa como padrão."""
        fields = [p for p in bpy.types.Scene.bl_rna.properties
                  if p.identifier.startswith("motion_lens_") and p.type == "STRING" and p.subtype in ("FILE_PATH", "DIR_PATH")]
        self.assertEqual(len(fields), 5)
        for field in fields:
            self.assertTrue(field.is_path_supports_blend_relative, field.identifier)


if __name__ == "__main__":
    motion_lens.register()
    suite = unittest.defaultTestLoader.loadTestsFromModule(sys.modules["__main__"])
    sys.exit(0 if unittest.TextTestRunner(verbosity=1).run(suite).wasSuccessful() else 1)
