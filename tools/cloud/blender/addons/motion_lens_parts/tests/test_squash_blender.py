"""Squash & stretch dentro do Blender: a cena mostra exatamente a deformação calculada, e apagar devolve tudo como estava."""
from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import motion_lens  # noqa: E402
from motion_lens_parts import squash_blender as sb, squash_stretch as ss  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402

LAST = 121


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
        motion_lens.register()
    scene = bpy.context.scene
    scene.render.fps, scene.render.fps_base = 60, 1.0
    scene.frame_start, scene.frame_end = 1, LAST
    return scene


def jump(frame: int, side: float = 4.0):
    t = min(max((frame - 31) / 42, 0), 1)
    return side * t, 0.0, 0.5 + 10 * t * (1 - t)


def ball(name="Bola", side=4.0, spin=False):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.5)
    ob = bpy.context.object
    ob.name = name
    for frame in range(1, LAST + 1):
        ob.location = jump(frame, side)
        ob.keyframe_insert("location", frame=frame)
        if spin:
            ob.rotation_euler = (0.3, frame * 0.05, 0.2)
            ob.keyframe_insert("rotation_euler", frame=frame)
    return ob


def rig():
    """Coluna de dois ossos, com malha pesada nos dois; a base salta."""
    bpy.ops.object.armature_add(enter_editmode=True)
    arm = bpy.context.object
    arm.name = "Rig"
    bones = arm.data.edit_bones
    bones[0].name, bones[0].head, bones[0].tail = "Base", (0, 0, 0), (0, 0, 1)
    top = bones.new("Topo")
    top.head, top.tail, top.parent = (0, 0, 1), (0, 0, 2), bones["Base"]
    bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.4, depth=2, location=(0, 0, 1))
    body = bpy.context.object
    bpy.ops.object.transform_apply(location=True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.subdivide(number_cuts=3)
    bpy.ops.object.mode_set(mode='OBJECT')
    body.name, body.parent = "Corpo", arm
    low, high = body.vertex_groups.new(name="Base"), body.vertex_groups.new(name="Topo")
    for v in body.data.vertices:
        w = min(max((v.co.z - 0.5), 0), 1)
        low.add([v.index], 1 - w, 'REPLACE')
        high.add([v.index], w, 'REPLACE')
    body.modifiers.new("Armature", 'ARMATURE').object = arm
    for frame in range(1, LAST + 1):
        x, y, z = jump(frame)
        arm.location = (x, y, z - 0.5)
        arm.keyframe_insert("location", frame=frame)
    return arm, body


def seen(ob, frame):
    bpy.context.scene.frame_set(frame)
    ready = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = ready.to_mesh()
    out = np.array([ready.matrix_world @ v.co for v in mesh.vertices])
    ready.to_mesh_clear()
    return out


def load(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def inventory():
    return {name: sorted(x.name for x in getattr(bpy.data, name)) for name in ("objects", "meshes", "armatures", "actions", "collections")}


def curves(ob):
    return [(c.data_path, c.array_index, tuple(tuple(k.co) for k in c.keyframe_points)) for c in motion_lens._action_fcurves(ob.animation_data.action)]


class SquashBlender(unittest.TestCase):
    def setUp(self):
        self.scene = reset()

    def check(self, ob, frames, before, data, tolerance=2e-4, weights=None):
        """O que o Blender mostra é a matriz do arquivo aplicada ao que ele mostrava antes."""
        rows = np.array(data["blender"]).reshape(-1, 3, 4)
        for frame in frames:
            m = rows[frame - data["primeiro_quadro"]]
            want = before[frame] @ m[:, :3].T + m[:, 3]
            if weights is not None:
                want = weights[:, None] * want + (1 - weights[:, None]) * before[frame]
            self.assertLess(np.abs(seen(ob, frame) - want).max(), tolerance, f"quadro {frame}")

    def test_scene_shows_the_computed_shape_and_clear_restores(self):
        ob = ball(spin=True)
        ob.scale = (1, 1.2, 0.9)
        frames = (1, 26, 31, 34, 50, 72, 73, 75, 77, 80, 84, LAST)
        before, stock, keys = {f: seen(ob, f) for f in frames}, inventory(), curves(ob)
        shape = [tuple(v.co) for v in ob.data.vertices]
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "plano.json")
            result = sb.create(name="Bola", json_path=path)
            data = load(path)
        self.assertEqual([b["tipo"] for b in result["batidas"]], ["saida", "contato"])
        self.assertLessEqual(abs(result["batidas"][1]["quadro"] - 73), 1)
        self.assertEqual(result["depois"]["alertas"], [])
        self.assertEqual(result["depois"]["falta"], [])
        self.assertEqual({f["tipo"] for f in result["antes"]["falta"]}, {"saida_sem_preparo", "voo_duro", "impacto_seco"})
        self.check(ob, frames, before, data)
        self.assertGreater(np.abs(seen(ob, 76) - before[77]).max(), 0.05)
        self.assertEqual(shape, [tuple(v.co) for v in ob.data.vertices])
        self.assertEqual(keys, curves(ob))
        self.assertEqual(bpy.context.view_layer.objects.active, ob)

        audited = sb.audit(name="Bola")                       # e a auditoria reconhece na cena o que foi criado
        self.assertEqual([e["papel"] for e in audited["eventos"]], [e["papel"] for e in result["depois"]["eventos"]])

        self.assertEqual(sb.clear(name="Bola")["retirados"], 1)
        self.assertEqual(inventory(), stock)
        self.assertEqual(len(ob.vertex_groups), 0)
        for f in frames:
            self.assertLess(np.abs(seen(ob, f) - before[f]).max(), 1e-6)

    def test_running_again_replaces(self):
        ob = ball()
        sb.create(name="Bola")
        first, stock = seen(ob, 76), inventory()
        sb.create(name="Bola")
        self.assertEqual(inventory(), stock)
        self.assertEqual(len(ob.modifiers), 1)
        self.assertLess(np.abs(seen(ob, 76) - first).max(), 1e-5)
        sb.create(name="Bola", style=ss.Style(forca=0.3))
        self.assertGreater(np.abs(seen(ob, 76) - first).max(), 0.02)

    def test_two_targets_live_together(self):
        a, b = ball("Bola"), ball("Outra", side=-4.0)
        sb.create(name="Bola")
        sb.create(name="Outra")
        self.assertEqual(sb.clear(name="Bola")["malhas"], ["Bola"])
        self.assertEqual((len(a.modifiers), len(b.modifiers)), (0, 1))
        self.assertGreater(len(sb.audit(name="Outra")["eventos"]), 2)
        self.assertEqual(sb.audit(name="Bola")["eventos"], [])

    def test_character_and_one_bone(self):
        arm, body = rig()
        frames = (1, 40, 73, 75, 77, 80, LAST)
        before = {f: seen(body, f) for f in frames}
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "p.json")
            whole = sb.create(name="Rig", json_path=path)
            self.assertEqual(whole["malhas"], ["Corpo"])
            self.check(body, frames, before, load(path))
            part = sb.create(name="Rig", bone="Topo", json_path=path)
            weights = np.array([min(max(v.co.z - 0.5, 0), 1) for v in body.data.vertices])
            self.check(body, frames, before, load(path), weights=weights)
        self.assertEqual(part["osso"], "Topo")
        self.assertEqual([m.name for m in body.modifiers], ["Armature", sb.NAME])
        sb.clear()
        self.assertEqual({g.name for g in body.vertex_groups}, {"Base", "Topo"})

    def test_outline_modifier_stays_after(self):
        ob = ball()
        ob.modifiers.new("Traco", 'SOLIDIFY').thickness = 0.02
        sb.create(name="Bola")
        self.assertEqual([m.name for m in ob.modifiers], [sb.NAME, "Traco"])

    def test_shape_key_and_pose_are_recognised(self):
        ob = ball()
        ob.shape_key_add(name="Basis")
        key = ob.shape_key_add(name="amassa")
        for v, k in zip(ob.data.vertices, key.data):
            k.co = (v.co.x * 1.25, v.co.y * 1.25, (v.co.z + 0.5) * 0.64 - 0.5)
        for frame, value in ((72, 0), (75, 1), (77, 1), (82, 0)):
            key.value = value
            key.keyframe_insert("value", frame=frame)
        found = sb.audit(name="Bola")
        self.assertIn("impacto", [e["papel"] for e in found["eventos"]])
        self.assertAlmostEqual(found["maior_amasso"], 0.64, delta=0.01)
        with self.assertRaisesRegex(RuntimeError, "pose"):
            sb.audit(name="Bola", pose=True)

    def test_crouch_is_seen_in_the_pose(self):
        arm = fixtures.make_mixamo_rig(with_mesh=False)
        arm = arm if hasattr(arm, "pose") else arm[0]
        legs = [b for b in arm.pose.bones if "Leg" in b.name or "Foot" in b.name]
        self.assertEqual(len(legs), 6)
        for frame, turn in ((1, 0), (30, 0), (38, 1.2), (42, 1.2), (50, 0), (60, 0)):   # agacha: coxa para a frente, canela para trás
            for bone in legs:
                bone.rotation_mode = 'XYZ'
                bone.rotation_euler.x = turn * (1 if "UpLeg" in bone.name else -2 if "Leg" in bone.name else 1)
                bone.keyframe_insert("rotation_euler", frame=frame)
        found = sb.audit(name=arm.name, pose=True, first=1, last=60, rest=1)
        self.assertEqual(found["medido_em"], "esqueleto")
        squash = [e for e in found["eventos"] if e["tipo"] == "amassa"]
        self.assertTrue(squash, found)
        self.assertTrue(38 <= squash[0]["pico"] <= 42, squash)

    def test_scale_alert_accepts_squash_and_keeps_the_leak(self):
        arm, _ = rig()
        bone = arm.pose.bones["Topo"]

        def key(frames, value):
            for frame in frames:
                bone.scale = value
                bone.keyframe_insert("scale", frame=frame)

        def flagged():
            result = motion_lens.analyze_motion(bpy.context, armature_name="Rig", use_cache=False)
            return [i for i in result.issues if i.kind == "escala"]

        key((1, 72, 84, LAST), (1, 1, 1))
        key((75, 78), (1.25, 0.64, 1.25))
        self.assertEqual(flagged(), [])
        key((75, 78), (1.3, 1.3, 1.3))
        self.assertTrue(flagged())

    def test_loop(self):
        ob = ball()
        ob.animation_data_clear()
        for frame in range(1, 62):
            t = ((frame - 1) % 60) / 60
            ob.location = (0, 0, 0.5 + 8 * t * (1 - t))
            ob.keyframe_insert("location", frame=frame)
        result = sb.create(name="Bola", loop=True)
        self.assertTrue(result["ciclo"])
        self.assertLess(np.abs(seen(ob, 1) - seen(ob, 61)).max(), 1e-4)

    def test_panel_buttons(self):
        ob = ball()
        self.assertEqual(bpy.ops.motionlens.squash_audit(), {'FINISHED'})
        self.assertIn("FALTA", self.scene.motion_lens_squash_report)
        self.scene.motion_lens_squash_strength = 0.5
        self.assertEqual(bpy.ops.motionlens.squash_create(), {'FINISHED'})
        self.assertIn("impacto", self.scene.motion_lens_squash_report)
        self.assertEqual(len(ob.modifiers), 1)
        self.assertEqual(bpy.ops.motionlens.squash_clear(), {'FINISHED'})
        self.assertEqual(len(ob.modifiers), 0)

    def test_mode_and_targets_refused_with_reason(self):
        ob = ball()
        bpy.ops.object.mode_set(mode='EDIT')
        with self.assertRaisesRegex(RuntimeError, "modo"):
            sb.create(name="Bola")
        bpy.ops.object.mode_set(mode='OBJECT')
        with self.assertRaisesRegex(RuntimeError, "nao tem o objeto"):
            sb.create(name="Nada")
        bpy.ops.object.empty_add()
        bpy.context.object.name = "Vazio"
        with self.assertRaisesRegex(RuntimeError, "malha"):
            sb.create(name="Vazio")
        stock = inventory()
        with self.assertRaises(ValueError):
            sb.create(name="Bola", accents=[5000])
        self.assertEqual(inventory(), stock)
        self.assertEqual(len(ob.modifiers), 0)


class SquashCli(unittest.TestCase):
    def setUp(self):
        reset()
        self.ob = ball()

    def test_round_trip_with_edited_beats(self):
        with tempfile.TemporaryDirectory() as folder:
            plan, out, blend = (os.path.join(folder, "sub", n) for n in ("plano.json", "novo.json", "cena.blend"))
            code, made = run_cli(["squash-create", "--target", "Bola", "--strength", "0.5", "--out", plan])
            self.assertEqual(code, 0, made)
            json.dumps(made)
            data = load(plan)
            for beat in data["batidas"]:
                beat["amassa"] = 0.9
            with open(plan, "w", encoding="utf-8") as handle:
                json.dump(data, handle)
            code, again = run_cli(["squash-create", "--target", "Bola", "--plan", plan, "--out", out, "--save-blend", blend])
            self.assertEqual(code, 0, again)
            self.assertEqual(again["estilo"]["forca"], 0.5)
            self.assertEqual(again["batidas"][1]["amassa"], 0.9)
            self.assertGreater(again["depois"]["maior_amasso"], made["depois"]["maior_amasso"])
            self.assertTrue(os.path.isfile(blend))
            bpy.ops.wm.open_mainfile(filepath=blend)
            code, found = run_cli(["squash-audit", "--target", "Bola", "--out", out])
            self.assertEqual(code, 0)
            self.assertTrue(found["tem_squash_stretch"])
            code, cleared = run_cli(["squash-clear"])
            self.assertEqual((code, cleared["retirados"]), (0, 1))

    def test_gate_and_errors(self):
        key = self.ob.keyframe_insert
        for frame, value in ((72, 1), (75, 0.6), (LAST, 0.6)):
            self.ob.scale = (1, 1, value)
            key("scale", frame=frame)
        code, found = run_cli(["squash-audit", "--target", "Bola", "--max-alerts", "0"])
        self.assertEqual((code, found["passed"]), (1, False))
        self.assertIn("nao_volta", [a["tipo"] for a in found["alertas"]])
        for wrong in (["squash-audit", "--target", "Nada"], ["squash-create", "--target", "Bola", "--style", '{"forsa": 1}'],
                      ["squash-create", "--target", "Bola", "--plan", "nao_existe.json"], ["squash-create", "--target", "Bola", "--strength", "9"],
                      ["squash-create", "--target", "Bola", "--floor", "0", "--no-floor"], ["squash-audit", "--target", "Bola", "--start", "5", "--end", "6"]):
            with self.subTest(wrong):
                code, payload = run_cli(wrong)
                self.assertEqual(code, 3)
                self.assertTrue(payload["error"])
        self.assertEqual(run_cli(["squash-describe"])[0], 0)


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]], verbosity=1)
