"""As medidas de princípios dentro do Blender: leitura da cena, comandos e painel.

    blender --background --factory-startup --python-exit-code 1 --python motion_lens_parts/tests/test_principles_blender.py
"""
from __future__ import annotations

import json
import math
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(os.path.dirname(HERE)), HERE]

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import boneco  # noqa: E402
import motion_lens  # noqa: E402
from motion_lens_parts import cli, principles_cli  # noqa: E402
from motion_lens_parts.principles import blender_io, clip as clips, report, store  # noqa: E402


def empty(fps: int = 60) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if hasattr(bpy.types.Scene, "motion_lens_target"):
        motion_lens.unregister()
    motion_lens.register()
    bpy.context.scene.render.fps = fps


def armature(name: str, bones: dict[str, tuple]) -> bpy.types.Object:
    """bones: nome -> (cabeça, ponta, pai)"""
    data = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    for bone, (head, tail, parent) in bones.items():
        new = data.edit_bones.new(bone)
        new.head, new.tail = head, tail
        if parent:
            new.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    return ob


def puppet(data: dict, name: str) -> bpy.types.Object:
    """O boneco de testes como Armature de verdade, com uma chave por quadro."""
    names, heads, tails, turns = data["names"], data["heads"], data["tails"], data["turns"]
    bones = {n: (heads[0, i], tails[0, i], names[p] if p >= 0 else None) for i, (n, p) in enumerate(zip(names, data["parents"]))}
    ob = armature(name, bones)
    rest = [b.matrix_local.copy() for b in ob.data.bones]
    ob.animation_data_create()
    ob.animation_data.action = bpy.data.actions.new(name)
    for pb in ob.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    for row in range(len(heads)):
        world = [Matrix.Translation(Vector(heads[row, i])) @ Matrix(turns[row, i] @ turns[0, i].T).to_4x4() @ Matrix.Translation(-Vector(heads[0, i])) @ rest[i]
                 for i in range(len(names))]
        for i, n in enumerate(names):
            p, pb = data["parents"][i], ob.pose.bones[n]
            local = rest[i].inverted() @ world[i] if p < 0 else (rest[p].inverted() @ rest[i]).inverted() @ world[p].inverted() @ world[i]
            pb.location, pb.rotation_quaternion = local.to_translation(), local.to_quaternion()
            pb.keyframe_insert("location", frame=row + 1)
            pb.keyframe_insert("rotation_quaternion", frame=row + 1)
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = 1, len(heads)
    return ob


def add_camera(location=(4, 0, .6), rotation=(math.pi / 2, 0, math.pi / 2)) -> bpy.types.Object:
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    bpy.context.scene.collection.objects.link(cam)
    cam.location, cam.rotation_euler = location, rotation
    bpy.context.scene.camera = cam
    return cam


class Reading(unittest.TestCase):
    def test_reads_what_the_scene_shows(self):
        empty()
        data = boneco.punch(60)
        ob = puppet(data, "Boneco")
        cam = add_camera()
        got = blender_io.read(bpy.context, ob, 1, len(data["heads"]))
        order = [got.names.index(n) for n in data["names"]]
        self.assertLess(np.abs(got.heads[:, order] - data["heads"]).max(), 2e-5)
        self.assertLess(np.abs(got.tails[:, order] - data["tails"]).max(), 2e-5)
        self.assertEqual([got.names[got.parents[got.names.index(n)]] if got.parents[got.names.index(n)] >= 0 else None for n in data["names"]],
                         [data["names"][p] if p >= 0 else None for p in data["parents"]])
        self.assertEqual((got.first, got.fps, got.view.width), (1, 60.0, bpy.context.scene.render.resolution_x))
        for name in ("Spine", "LeftArm", "RightLeg"):
            self.assertIn(name, got.chains)
        from bpy_extras.object_utils import world_to_camera_view
        spot = Vector(data["tails"][30][data["names"].index("RightHand")])
        bpy.context.scene.frame_set(31)
        seen = world_to_camera_view(bpy.context.scene, cam, spot)
        mine = got.view.project(np.array(spot), 30)[0]
        self.assertAlmostEqual(mine[0], seen.x * got.view.width, delta=.05)
        self.assertAlmostEqual(mine[1], (1 - seen.y) * got.view.height, delta=.05)

    def test_same_report_as_without_blender(self):
        empty()
        data = boneco.punch(60, windup=False, follow=False)
        got = blender_io.read(bpy.context, puppet(data, "Boneco"), 1, len(data["heads"]))
        pure = clips.from_joints(data, chains=got.chains, size=got.size, first=1)
        a, b = report.analyze(got), report.analyze(pure)
        self.assertEqual([(x["tipo"], x["quadro"], x["parte"]) for x in a["alertas"]], [(x["tipo"], x["quadro"], x["parte"]) for x in b["alertas"]])

    def test_numbered_bones_form_one_chain(self):
        empty()
        body = {"Body": ((0, 0, 0), (0, 0, .3), None)}
        rowed = armature("Fila", {**body, **{f"Copa{i:02d}": ((0, 0, .3 + .1 * i), (0, 0, .42 + .1 * i), "Body") for i in range(8)}})
        clip = blender_io.read(bpy.context, rowed, 1, 5)
        self.assertEqual(clip.chains["Chain_Copa"], tuple(f"Copa{i:02d}" for i in range(8)))
        linked = armature("Cauda", {**body, **{f"Tail{i}": ((.2 * i, 0, .3), (.2 * i + .2, 0, .3 + .02 * i), f"Tail{i - 1}" if i > 1 else "Body") for i in range(1, 7)}})
        clip = blender_io.read(bpy.context, linked, 1, 5)
        self.assertIn(tuple(f"Tail{i}" for i in range(1, 7)), clip.chains.values())
        self.assertFalse([r for r, b in clip.roles.items() if b.startswith("Tail") and r.startswith(("Left", "Right"))])
        fingers = armature("Dedos", {**body, **{f"Dedo.{i:03d}": ((.1 * i, 0, .3), (.1 * i, 0, .5), "Body") for i in range(1, 6)}})
        far = armature("Soltos", {**body, **{f"Ponta{i}": ((x, 0, 0), (x + .09, 0, 0), "Body") for i, x in enumerate((0, .1, .2, 5, 5.1))}})
        for apart in (fingers, far):
            self.assertFalse([k for k in blender_io.read(bpy.context, apart, 1, 5).chains if k.startswith("Chain_")], apart.name)

    def test_size_is_the_same_in_every_action_and_scales(self):
        empty()
        ob = puppet(boneco.punch(24), "Boneco")
        still = blender_io.read(bpy.context, ob, 1, 5).size
        self.assertAlmostEqual(still, blender_io.read(bpy.context, ob, 10, 40).size, 6)
        ob.scale = (3, 3, 3)
        bpy.context.view_layer.update()
        self.assertAlmostEqual(blender_io.read(bpy.context, ob, 1, 5).size, 3 * still, 4)

    def test_mesh_knows_its_bones(self):
        empty()
        ob = armature("Braco", {"A": ((0, 0, 0), (0, 0, 1), None), "B": ((0, 0, 1), (0, 0, 2), "A")})
        mesh = bpy.data.meshes.new("Pele")
        mesh.from_pydata([(x, y, z) for z in (0, .9, 1.1, 2) for x, y in ((-.1, -.1), (.1, -.1), (.1, .1), (-.1, .1))], [],
                         [(4 * k + i, 4 * k + (i + 1) % 4, 4 * k + 4 + (i + 1) % 4, 4 * k + 4 + i) for k in range(3) for i in range(4)])
        skin = bpy.data.objects.new("Pele", mesh)
        bpy.context.scene.collection.objects.link(skin)
        for name, rows in (("A", range(8)), ("B", range(8, 16))):
            skin.vertex_groups.new(name=name).add(list(rows), 1.0, 'REPLACE')
        skin.modifiers.new("Osso", 'ARMATURE').object = ob
        verts, tris, owner = blender_io.read(bpy.context, ob, 1, 5).mesh(2)
        self.assertEqual((verts.shape, tris.shape, owner.tolist()), ((16, 3), (24, 3), [0] * 8 + [1] * 8))
        skin.modifiers.new("Liso", 'SUBSURF').levels = 1
        verts, tris, owner = blender_io.read(bpy.context, ob, 1, 5).mesh(2)
        self.assertEqual(len(owner), len(verts))
        self.assertTrue((owner[verts[:, 2] > 1.4] == 1).all() and (owner[verts[:, 2] < .4] == 0).all())

    def test_object_alone(self):
        empty(24)
        bpy.ops.mesh.primitive_cube_add(size=1)
        cube = bpy.context.active_object
        cube.scale = (.5, .05, .7)
        for f, x in ((1, 0), (12, 3)):
            cube.location, cube.rotation_euler = (x, 0, 0), (0, 0, x)
            cube.keyframe_insert("location", frame=f)
            cube.keyframe_insert("rotation_euler", frame=f)
        got = blender_io.read(bpy.context, cube, 1, 12)
        self.assertTrue(got.rigid)
        self.assertAlmostEqual(got.size, .7, 5)
        self.assertAlmostEqual(float(np.linalg.norm(got.heads[-1, 0] - got.heads[0, 0])), 3, 4)
        json.dumps(report.analyze(got))

    def test_saved_clip_reads_back(self):
        empty()
        add_camera()
        got = blender_io.read(bpy.context, puppet(boneco.punch(30), "Boneco"), 1, 40)
        with tempfile.TemporaryDirectory() as folder:
            back = store.load(store.save(os.path.join(folder, "a.npz"), got))
        self.assertEqual((back.names, back.chains, back.first, back.fps), (got.names, got.chains, got.first, got.fps))
        self.assertLess(np.abs(back.heads - got.heads).max(), 1e-5)


class Commands(unittest.TestCase):
    def run_cli(self, *args):
        code, payload = cli.run_cli(list(args))
        json.dumps(payload)
        return code, payload

    def test_audit_every_action_and_puts_the_first_back(self):
        empty()
        ob = puppet(boneco.walk(24), "Anda")
        first = ob.animation_data.action
        other = first.copy()
        other.name = "Copia"
        with tempfile.TemporaryDirectory() as folder:
            out = os.path.join(folder, "r", "p.json")
            code, got = self.run_cli("principles-audit", "--target", "Anda", "--all-actions", "--out", out, "--save-clips", os.path.join(folder, "clipes"))
            self.assertEqual((code, len(got["clipes"])), (0, 2), got)
            with open(out, encoding="utf-8") as handle:
                self.assertEqual({r["clipe"] for r in json.load(handle)}, {"Anda", "Copia"})
            self.assertEqual(len(os.listdir(os.path.join(folder, "clipes"))), 2)
        self.assertEqual(ob.animation_data.action, first)

    def test_each_action_is_read_by_itself(self):
        """Cada Action dá a mesma leitura sozinha e em sequência, seja qual for a que estava no alvo, e a pose volta como estava."""
        empty()
        ob = armature("Rig", {"A": ((0, 0, 0), (0, 0, 1), None), "B": ((0, 0, 1), (0, 0, 2), "A")})
        ob.animation_data_create()
        for pb in ob.pose.bones:
            pb.rotation_mode = 'XYZ'
        made = []
        for name, bone, far in (("a_dobra", "B", 1.2), ("b_gira", "A", -.7), ("c_inclina", "A", .5)):       # só a primeira mexe em B
            ob.animation_data.action = bpy.data.actions.new(name)
            made.append(ob.animation_data.action)
            for frame, turn in ((1, 0), (20, far)):
                ob.pose.bones[bone].rotation_euler = (turn, 0, 0)
                ob.pose.bones[bone].keyframe_insert("rotation_euler", frame=frame)
            ob.animation_data.action = None
            for pb in ob.pose.bones:
                pb.rotation_euler = (0, 0, 0)
        want = {"a_dobra": (1.2, 0), "b_gira": (0, -.7), "c_inclina": (0, .5)}
        for held in made:
            for pb in ob.pose.bones:
                pb.rotation_euler = (0, 0, 0)
            ob.animation_data.action = held
            bpy.context.scene.frame_set(20)                          # parado no quadro em que a Action do alvo mais dobra
            before = [tuple(pb.rotation_euler) for pb in ob.pose.bones]
            with tempfile.TemporaryDirectory() as folder:
                code, got = self.run_cli("principles-audit", "--target", "Rig", "--all-actions", "--save-clips", folder)
                self.assertEqual((code, len(got["clipes"])), (0, 3), got)
                self.run_cli("principles-audit", "--target", "Rig", "--action", "b_gira", "--save-clips", os.path.join(folder, "so"))
                alone, together = (store.load(os.path.join(folder, *where, "b_gira.npz")).tails for where in (("so",), ()))
                self.assertLess(np.abs(alone - together).max(), 1e-6, held.name)
                for name, (bend, lean) in want.items():
                    clip = store.load(os.path.join(folder, name + ".npz"))
                    tip = clip.tails[-1, clip.names.index("B")]
                    self.assertLess(np.abs(tip - (0, -math.sin(lean) - math.sin(lean + bend), math.cos(lean) + math.cos(lean + bend))).max(), 1e-4, (held.name, name, tip))
            self.assertEqual(ob.animation_data.action, held)
            self.assertLess(np.abs(np.array(before) - [tuple(pb.rotation_euler) for pb in ob.pose.bones]).max(), 1e-6, held.name)

    def test_target_without_action_ends_without_one(self):
        empty()
        ob = puppet(boneco.walk(24), "Anda")
        ob.animation_data.action.use_fake_user = True
        ob.animation_data.action = None
        self.assertEqual(self.run_cli("principles-audit", "--target", "Anda", "--action", "Anda")[0], 0)
        self.assertIsNone(ob.animation_data.action)

    def test_gate_declaration_and_errors(self):
        empty()
        puppet(boneco.punch(60, windup=False, follow=False), "Boneco")
        code, got = self.run_cli("principles-audit", "--target", "Boneco", "--max-alerts", "0")
        self.assertEqual(code, 1, got)
        self.assertIn("sem_antecipacao", {a["tipo"] for a in got["clipes"][0]["alertas"]})
        self.assertEqual(self.run_cli("principles-audit", "--target", "Boneco", "--only", "antecipacao")[1]["clipes"][0]["medidas"].keys(), {"antecipacao"})
        for wrong in (("--target", "Nada"), ("--action", "Nada"), ("--camera", "Nada"), ("--only", "nada"), ("--declare", "{x")):
            self.assertEqual(self.run_cli("principles-audit", *wrong)[0], 3, wrong)
        code, told = self.run_cli("principles-describe")
        self.assertEqual((code, set(told["limites"])), (0, set(report.MODULES)))

    def test_panel_button(self):
        empty()
        puppet(boneco.punch(60, windup=False, follow=False), "Boneco")
        scene = bpy.context.scene
        scene.motion_lens_target = "Boneco"
        self.assertEqual(bpy.ops.motionlens.principles_audit(), {'FINISHED'})
        self.assertIn("ALERTA", scene.motion_lens_principles_report)
        bpy.ops.motionlens.principles_go(frame=12)
        self.assertEqual(scene.frame_current, 12)
        scene.motion_lens_target = "Nada"
        with self.assertRaises(RuntimeError):
            bpy.ops.motionlens.principles_audit()


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    if not result.wasSuccessful():
        sys.exit(1)
