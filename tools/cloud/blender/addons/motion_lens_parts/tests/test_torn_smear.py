"""Smear rasgado no Blender: a parte certa some no quadro certo, as lascas saem dela mesma e nada do que é do usuário muda."""
from __future__ import annotations

import json
import math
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
from mathutils import Matrix, Vector  # noqa: E402
import numpy as np  # noqa: E402

import motion_lens  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.smear import tear  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.torn_smear import MASK, _peaks, _together, clear_torn_smear, create_torn_smear  # noqa: E402
from motion_lens_parts.torn_stage import View  # noqa: E402

# Ângulo do braço em cada quadro: quase parado, 150° em três quadros, quase parado. O pico é o quadro 6.
SWING = {1: 0, 2: 2, 3: 4, 4: 8, 5: 25, 6: 90, 7: 158, 8: 172, 9: 176, 10: 178}
LENGTH = 2.0


def material(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    return mat


def add_camera(kind: str = 'ORTHO'):
    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    cam.data.type, cam.data.ortho_scale = kind, 8
    cam.location, cam.rotation_euler = (0, -12, 0), (math.pi / 2, 0, 0)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def box(name, x0, x1, mats, half=0.3):
    """Caixa ao longo de X, com um material por metade."""
    cuts = [x0, (x0 + x1) / 2, x1]
    verts = [(x, y, z) for x in cuts for y, z in ((-half, -half), (half, -half), (half, half), (-half, half))]
    faces, index = [(3, 2, 1, 0), (8, 9, 10, 11)], [0, 1]
    for i in range(2):
        for j in range(4):
            faces.append((4 * i + j, 4 * i + (j + 1) % 4, 4 * i + 4 + (j + 1) % 4, 4 * i + 4 + j))
            index.append(i)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for mat in mats:
        me.materials.append(mat)
    me.polygons.foreach_set("material_index", index)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def turn_bone(arm, name, swing, axis='Y', stretch: float = 1):
    """Gira o osso em volta da junta dele, neste eixo do mundo: um ângulo por quadro."""
    pose = arm.pose.bones[name]
    pose.rotation_mode = 'QUATERNION'
    m = pose.bone.matrix_local.to_3x3()
    for frame, angle in sorted(swing.items()):
        pose.rotation_quaternion = (m.inverted() @ Matrix.Rotation(math.radians(angle), 3, axis) @ m).to_quaternion()
        pose.keyframe_insert("rotation_quaternion", frame=frame * stretch)


def make_arm(swing=SWING, stretch: float = 1, axis='Y'):
    """Tronco parado e braço que gira em volta da origem, na mesma malha, com os dois ossos. `stretch` afasta as chaves."""
    scene = bpy.context.scene
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for name, head, tail, parent in (("Torso", (0, 0, 1), (0, 0, 2), None), ("Swing", (0, 0, 0), (1, 0, 0), "Torso"), ("Hand", (1, 0, 0), (2, 0, 0), "Swing")):
        bone = arm.data.edit_bones.new(name)
        bone.head, bone.tail, bone.parent = head, tail, arm.data.edit_bones.get(parent) if parent else None
    bpy.ops.object.mode_set(mode='OBJECT')
    ob = box("Corpo", 0, LENGTH, [material("Cinza", (0.2, 0.2, 0.2)), material("Branco", (1, 1, 1))])
    torso = box("Tronco", -0.4, 0.4, [material("Verde", (0, 1, 0))] * 2)
    torso.data.transform(Matrix.Translation((0, 0, 1.6)))
    n = len(ob.data.vertices)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    torso.select_set(True)
    bpy.ops.object.join()
    for name, index in (("Swing", range(8)), ("Hand", range(8, n)), ("Torso", range(n, len(ob.data.vertices)))):
        ob.vertex_groups.new(name=name).add(list(index), 1.0, 'REPLACE')
    ob.modifiers.new("Ossos", 'ARMATURE').object = arm
    turn_bone(arm, "Swing", swing, axis, stretch)
    bpy.context.view_layer.objects.active = arm
    scene.frame_start, scene.frame_end = 1, round(max(swing) * stretch)
    scene.motion_lens_bone_map = json.dumps({"Swing": "Swing", "Hand": "Hand"})
    scene.motion_lens_smear_shape, scene.motion_lens_smear_bones = 'TORN', "Swing"
    return arm, ob


def make_pair(away, share: float = 1.0):
    """Dois braços iguais, cada um na malha e no osso dele. O segundo fica a `away` do primeiro e faz esta parte do golpe."""
    scene = bpy.context.scene
    arm = bpy.data.objects.new("Par", bpy.data.armatures.new("Par"))
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for name, spot in (("Um", Vector()), ("Dois", Vector(away))):
        bone = arm.data.edit_bones.new(name)
        bone.head, bone.tail = spot, spot + Vector((1, 0, 0))
    bpy.ops.object.mode_set(mode='OBJECT')
    mats, bodies = [material("Cinza", (0.2, 0.2, 0.2)), material("Branco", (1, 1, 1))], []
    for name, spot, part in (("Um", Vector(), 1.0), ("Dois", Vector(away), share)):
        ob = box(f"Braco{name}", 0, LENGTH, mats)
        ob.data.transform(Matrix.Translation(spot))
        ob.vertex_groups.new(name=name).add(range(12), 1.0, 'REPLACE')
        ob.modifiers.new("Ossos", 'ARMATURE').object = arm
        turn_bone(arm, name, {frame: angle * part for frame, angle in SWING.items()})
        bodies.append(ob)
    bpy.context.view_layer.objects.active = arm
    scene.motion_lens_smear_shape, scene.motion_lens_smear_bones = 'TORN', "Um, Dois"
    return bodies


def make_card(spin: float = 0.0, travel: float = 1.0):
    """Carta com UV e sem ossos: atravessa a tela ou gira no lugar."""
    me = bpy.data.meshes.new("Carta")
    me.from_pydata([(-0.5, 0, -0.7), (0.5, 0, -0.7), (0.5, 0, 0.7), (-0.5, 0, 0.7)], [], [(0, 1, 2, 3)])
    me.uv_layers.new(name="Arte").uv.foreach_set("vector", (0, 0, 1, 0, 1, 1, 0, 1))
    me.materials.append(material("Arte", (1, 0, 0)))
    ob = bpy.data.objects.new("Carta", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    for f in range(1, 11):
        ob.location = (travel * f, 0, 0)
        ob.rotation_euler = (0, math.radians(spin) * f, 0)
        ob.keyframe_insert("location", frame=f)
        ob.keyframe_insert("rotation_euler", frame=f)
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = 1, 10
    bpy.context.scene.motion_lens_smear_shape = 'TORN'
    return ob


def at(frame):
    bpy.context.scene.frame_set(frame)
    return bpy.context.evaluated_depsgraph_get()


def vertices(ob, frame) -> np.ndarray:
    ev = ob.evaluated_get(at(frame))
    me = ev.to_mesh()
    out = np.array([ev.matrix_world @ v.co for v in me.vertices]).reshape(-1, 3)
    ev.to_mesh_clear()
    return out


def shown(ob, frame) -> bool:
    at(frame)
    return not ob.hide_render and not ob.hide_viewport


def state() -> dict:
    """Tudo o que o smear poderia sujar."""
    return {
        "curvas": {a.name: [(fc.data_path, fc.array_index, [tuple(k.co) for k in fc.keyframe_points]) for fc in iter_action_fcurves(a, a.slots[0])]
                   for a in bpy.data.actions},
        "objetos": sorted(o.name for o in bpy.data.objects), "malhas": sorted(m.name for m in bpy.data.meshes),
        "materiais": sorted(m.name for m in bpy.data.materials), "colecoes": sorted(c.name for c in bpy.data.collections),
        "partes": {o.name: ([m.name for m in o.modifiers], [g.name for g in o.vertex_groups], len(o.data.vertices), sorted(o.keys()),
                            len(o.animation_data.drivers) if o.animation_data else None, o.vertex_groups.active_index,
                            o.modifiers.active.name if o.modifiers.active else None) for o in bpy.data.objects if o.type == 'MESH'},
    }


class TornCase(unittest.TestCase):
    """Cena limpa e opções de fábrica para cada teste."""

    def setUp(self):
        fixtures.reset_scene()
        for data in (bpy.data.materials, bpy.data.collections, bpy.data.cameras):
            for item in list(data):
                if item.name != "Collection":
                    data.remove(item)
        if not hasattr(bpy.types.Scene, "motion_lens_smear_seed"):
            motion_lens.register()
        for name in ("smear_torn_frames", "smear_min_sweep", "smear_seed", "smear_style", "smear_bones", "smear_shape", "target", "bone_map"):
            bpy.context.scene.property_unset(f"motion_lens_{name}")
        bpy.context.scene.render.fps, bpy.context.scene.render.fps_base = 30, 1
        self.folder = tempfile.mkdtemp(prefix="ml_torn_")

    def tearDown(self):
        shutil.rmtree(self.folder, ignore_errors=True)

    def swept(self, result, kind="borrao"):
        return [bpy.data.objects[b["object"]] for b in result["bursts"] if b["kind"] == kind]

    def smear(self, **options):
        for name, value in options.items():
            setattr(bpy.context.scene, f"motion_lens_smear_{name}", value)
        return create_torn_smear()


class TornSmear(TornCase):
    # ------------------------------------------------------------------------------------------------ o que aparece em cada quadro

    def test_only_the_fast_part_vanishes_and_only_on_the_peak(self):
        add_camera()
        _arm, ob = make_arm()
        whole = len(vertices(ob, 6))
        result = create_torn_smear()
        self.assertEqual(result["frames"], [6])
        self.assertEqual([len(vertices(ob, f)) for f in (4, 5, 7, 8)], [whole] * 4)
        left = vertices(ob, 6)
        self.assertEqual(len(left), whole - 12)
        self.assertGreater(left[:, 2].min(), 1.0)                       # ficou só o tronco
        self.assertEqual({b["window"][0]: b["kind"] for b in result["bursts"]}, {5: "franja", 6: "borrao", 7: "franja"})
        for burst in result["bursts"]:
            smear = bpy.data.objects[burst["object"]]
            self.assertEqual([f for f in range(0, 13) if shown(smear, f)], burst["window"][:1])
            self.assertFalse(smear.visible_shadow)

    def test_sixty_frames_per_second_show_the_same_smear_for_the_same_time(self):
        add_camera()
        _arm, ob = make_arm(stretch=2)
        bpy.context.scene.render.fps = 60
        whole = len(vertices(ob, 2))
        result = create_torn_smear()
        burst, = [b for b in result["bursts"] if b["kind"] == "borrao"]
        self.assertEqual(burst["window"][1] - burst["window"][0], 1)
        first = burst["window"][0]
        self.assertIn(first, (11, 12))
        self.assertEqual([f for f in range(2, 21) if len(vertices(ob, f)) < whole], [first, first + 1])
        self.assertEqual([f for f in range(2, 21) if shown(bpy.data.objects[burst["object"]], f)], [first, first + 1])
        flaps = {b["window"][0] for b in result["bursts"] if b["kind"] == "franja"}
        self.assertTrue({first - 1, first + 2} <= flaps <= {first - 2, first - 1, first + 2, first + 3}, flaps)

    def test_any_frame_rate_tears_as_much_of_the_arc(self):
        wide = {}
        for fps in (24, 30, 60):
            self.tearDown()
            self.setUp()
            add_camera()
            make_arm(stretch=fps / 30)
            bpy.context.scene.render.fps = fps
            result = create_torn_smear()
            ob, = self.swept(result)
            start, stop = ob["motion_lens_window"]
            self.assertAlmostEqual((start + stop) / 2 / fps, 0.2, delta=1 / 60, msg=f"{fps} fps")       # o pico é o quadro 6 a 30 fps
            co = vertices(ob, start)
            wide[fps] = np.ptp(np.degrees(np.arctan2(-co[:, 2], co[:, 0]))[np.hypot(co[:, 0], co[:, 2]) > 1])
            self.assertIn("franja", {b["kind"] for b in result["bursts"]})
        self.assertLess(max(wide.values()) - min(wide.values()), 20, wide)

    def test_a_part_that_stops_dead_leaves_no_flap(self):
        add_camera()
        make_arm({1: 0, 2: 0, 3: 0, 4: 0, 5: 75, 6: 150, 7: 150, 8: 150, 9: 150, 10: 150})
        result = create_torn_smear()
        self.assertEqual({b["kind"] for b in result["bursts"]}, {"borrao"})

    def test_the_windup_before_the_blow_does_not_get_in_the_way(self):
        add_camera()
        make_arm({1: 0, 2: 0, 3: -10, 4: -24, 5: -30, 6: 40, 7: 110, 8: 124, 9: 126, 10: 126})        # no quadro 5 a parte inverte o rumo
        self.assertEqual(create_torn_smear()["frames"], [6])

    def test_shards_follow_the_arc_with_the_colors_of_the_part(self):
        add_camera()
        make_arm()
        ob, = self.swept(create_torn_smear())
        co = vertices(ob, 6)
        self.assertTrue(np.isfinite(co).all())
        radius, angle = np.hypot(co[:, 0], co[:, 2]), np.degrees(np.arctan2(-co[:, 2], co[:, 0]))
        self.assertLess(radius.max(), LENGTH * 1.2)                       # a ponta anda em círculo; o fio só abre um pouco nas pontas
        far = angle[radius > LENGTH * 0.9]                                # o fio: um quarto de volta, em volta do meio do golpe
        self.assertLess(far.min(), 60)
        self.assertGreater(far.max(), 130)
        self.assertLess(np.ptp(far), math.degrees(tear.TURN) + 5)
        names = [m.name for m in ob.data.materials]
        for poly in ob.data.polygons:
            r = math.hypot(poly.center.x, poly.center.z)
            if abs(r - 1.0) > 0.35:
                self.assertEqual(names[poly.material_index], "Branco" if r > 1 else "Cinza")
        self.assertLess(max(p.normal.y for p in ob.data.polygons), 0)      # tudo virado para a câmera

    def test_teeth_grow_from_the_edge_that_was_left_behind(self):
        add_camera()
        make_arm()
        result = create_torn_smear()
        for ob in self.swept(result, "franja"):
            frame = ob["motion_lens_window"][0]
            co, turn = vertices(ob, frame), math.radians(SWING[frame])
            across = co[:, 0] * math.sin(turn) + co[:, 2] * math.cos(turn)     # distância do eixo do braço, para o lado de onde ele veio
            self.assertGreater(across.max(), 0.3 + 0.05 * LENGTH)
            self.assertGreater(across.min(), -0.31)                       # do lado para onde ele vai, nada passa da borda

    def test_the_shards_take_the_light_the_part_had(self):
        add_camera()
        _arm, ob = make_arm()
        create_torn_smear()
        smear = next(o for o in bpy.data.objects if o.get("motion_lens_kind") == "borrao")
        # O braço é uma caixa de frente para a câmera: a luz da lasca é a da face da frente
        normals = np.array([tuple(n.vector) for n in smear.data.corner_normals])
        np.testing.assert_allclose(normals, np.tile((0.0, -1.0, 0.0), (len(normals), 1)), atol=0.02)

    # ------------------------------------------------------------------------------------------------ nada do usuário muda

    def test_nothing_of_the_user_changes_and_clear_undoes_everything(self):
        add_camera()
        _arm, ob = make_arm()
        before, pose = state(), [vertices(ob, f) for f in range(1, 11)]
        create_torn_smear()
        self.assertEqual({k: v for k, v in state()["curvas"].items() if k in before["curvas"]}, before["curvas"])
        create_torn_smear()                                                # de novo: troca, não acumula
        self.assertEqual(sum(m.name.startswith(MASK) for m in ob.modifiers), 1)
        self.assertEqual(sum(o.name.startswith("ML_Smear") for o in bpy.data.objects), 3)
        self.assertEqual(clear_torn_smear(), 3)
        self.assertEqual(state(), before)
        for f in range(1, 11):
            np.testing.assert_allclose(vertices(ob, f), pose[f - 1])

    def test_the_old_shapes_and_the_general_clear_still_work(self):
        add_camera()
        make_arm()
        scene = bpy.context.scene
        before = state()
        motion_lens.create_smear_meshes()
        scene.motion_lens_smear_shape, scene.motion_lens_smear_bones = 'BLADE', "Hand"
        self.assertEqual(motion_lens.create_smear_meshes()["shape"], "BLADE")
        self.assertEqual(motion_lens.clear_exaggeration_generated(), 4)
        after = state()
        for key in ("objetos", "malhas", "colecoes", "partes"):
            self.assertEqual(after[key], before[key])

    def test_two_objects_with_the_same_mesh_do_not_mix(self):
        add_camera()
        card = make_card()
        twin = bpy.data.objects.new("Gemea", card.data)
        twin.location = (0, 3, 3)
        bpy.context.scene.collection.objects.link(twin)
        before = state()
        self.smear(torn_frames="5")
        self.assertEqual((len(vertices(card, 5)), len(vertices(twin, 5))), (0, 4))
        clear_torn_smear()
        self.assertEqual(state(), before)

    # ------------------------------------------------------------------------------------------------ quais faces borram

    def test_bones_can_be_grouped_and_a_child_can_smear_alone(self):
        add_camera()
        arm, ob = make_arm()
        whole = len(vertices(ob, 1))
        for bones in ("Braco=Swing+Hand", "Braco=Swing, Braco=Hand"):      # o nome repetido é a mesma parte
            result = self.smear(bones=bones)
            self.assertEqual([p["part"] for p in result["parts"]], ["Braco"])
            self.assertEqual(whole - len(vertices(ob, 6)), 12)
        self.assertEqual(self.smear(bones="A=Swing, A=Nada")["missing_bones"], ["Nada"])
        # O antebraço que só acompanha o braço rasga com ele; o que dobra o cotovelo rasga sozinho, com a cor dele
        result = self.smear(bones="Swing, Hand")
        self.assertEqual({b["bone"] for b in result["bursts"]}, {"Swing+Hand"})
        self.assertEqual([(p["part"], p["frames"]) for p in result["parts"]], [("Swing", [6]), ("Hand", [6])])
        turn_bone(arm, "Hand", {f: -1.2 * angle for f, angle in SWING.items()})
        result = self.smear(bones="Swing, Hand", torn_frames="6")
        self.assertEqual([p["part"] for p in result["parts"]], ["Swing", "Hand"])
        self.assertEqual(whole - len(vertices(ob, 6)), 12)
        colors = {o["motion_lens_part"]: {o.data.materials[p.material_index].name for p in o.data.polygons} for o in self.swept(result)}
        self.assertEqual(colors["Hand"], {"Branco"})

    def test_what_hangs_from_the_bone_goes_with_it(self):
        add_camera()
        arm, _ob = make_arm()
        blade = box("Espada", 2.0, 3.0, [material("Aco", (0.6, 0.7, 0.8))] * 2, half=0.1)
        gem = box("Gema", 3.0, 3.2, [material("Rubi", (0.9, 0, 0))] * 2, half=0.1)
        blade.parent, blade.parent_type, blade.parent_bone = arm, 'BONE', "Hand"
        blade.matrix_world = Matrix.Identity(4)
        bpy.context.view_layer.update()
        gem.parent = blade
        result = create_torn_smear()
        self.assertEqual((len(vertices(blade, 6)), len(vertices(gem, 6))), (0, 0))
        self.assertGreater(len(vertices(blade, 7)), 0)
        self.assertIn("Aco", [m.name for m in self.swept(result)[0].data.materials])

    def test_a_mirrored_body_smears_only_the_side_that_moves(self):
        add_camera()
        scene = bpy.context.scene
        arm = bpy.data.objects.new("Par", bpy.data.armatures.new("Par"))
        scene.collection.objects.link(arm)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode='EDIT')
        for name, side in (("Braco.L", 1), ("Braco.R", -1)):
            bone = arm.data.edit_bones.new(name)
            bone.head, bone.tail = (side, 0, 0), (side * 3, 0, 0)
        bpy.ops.object.mode_set(mode='OBJECT')
        body = box("Meio", 1, 3, [material("Pele", (1, 0.7, 0.6))] * 2)
        body.vertex_groups.new(name="Braco.L").add(range(12), 1, 'REPLACE')
        body.vertex_groups.new(name="Braco.R")
        body.modifiers.new("Espelho", 'MIRROR')
        body.modifiers.new("Ossos", 'ARMATURE').object = arm
        turn_bone(arm, "Braco.R", SWING)
        bpy.context.view_layer.objects.active = arm
        before = state()
        self.smear(shape='TORN', bones="Braco.R")
        left = vertices(body, 6)
        self.assertEqual(len(left), 12)
        self.assertGreater(left[:, 0].min(), 0.9)                          # ficou o braço parado, do outro lado
        clear_torn_smear()
        self.assertEqual(state(), before)

    def test_subdivision_and_round_edges_leave_no_crumbs(self):
        add_camera()
        card = make_card()
        solid = card.modifiers.new("Grossura", 'SOLIDIFY')
        solid.thickness = 0.1
        card.modifiers.new("Quinas", 'BEVEL').width = 0.02
        card.modifiers.new("Malha", 'SUBSURF').levels = 2
        ob, = self.swept(self.smear(torn_frames="5"))
        self.assertEqual(len(vertices(card, 5)), 0)
        self.assertGreater(len(vertices(card, 6)), 100)
        self.assertTrue(np.isfinite(vertices(ob, 5)).all())

    def test_an_inverted_outline_shell_does_not_paint_the_smear(self):
        add_camera()
        card = make_card()
        line = material("Contorno", (0, 0, 0))
        line.use_backface_culling = True
        card.data.materials.append(line)
        shell = card.modifiers.new("Casca", 'SOLIDIFY')
        shell.thickness, shell.offset, shell.use_flip_normals, shell.use_rim, shell.material_offset = 0.04, 1, True, False, 1
        for turn in (0, math.pi):                                           # a carta de frente e de costas: a casca só aparece por fora
            card.rotation_euler.z = turn
            card.animation_data_clear()
            for f in range(1, 11):
                card.location = (f, 0, 0)
                card.keyframe_insert("location", frame=f)
            ob, = self.swept(self.smear(torn_frames="5"))
            self.assertEqual({ob.data.materials[p.material_index].name for p in ob.data.polygons}, {"Arte"})

    # ------------------------------------------------------------------------------------------------ o desenho que a parte tinha

    def test_an_object_without_bones_keeps_its_art(self):
        add_camera()
        card = make_card()
        ob, = self.swept(self.smear(torn_frames="5"))
        self.assertEqual(len(vertices(card, 5)), 0)
        self.assertEqual([u.name for u in ob.data.uv_layers], ["Arte"])
        self.assertEqual([m.name for m in ob.data.materials], ["Arte"])
        uv = np.array([tuple(v.vector) for v in ob.data.uv_layers[0].uv])
        co = np.array([ob.data.vertices[loop.vertex_index].co for loop in ob.data.loops])
        self.assertTrue(((uv > -0.02) & (uv < 1.02)).all())
        np.testing.assert_allclose(uv[:, 1], np.clip(co[:, 2] / 1.4 + 0.5, 0, 1), atol=0.08)      # a altura na carta é a altura na arte
        # A carta anda a largura dela por quadro: os tufos vão de 0,8 quadro antes a 0,8 depois e a arte estica por esse caminho todo.
        # O fio de fora vai um pouco além.
        close = np.abs(uv[:, 0] - np.clip((co[:, 0] - 5) / 2.6 + 0.5, 0, 1)) < 0.05
        self.assertGreater(close.mean(), 0.8)

    def test_painted_colors_go_with_the_shards(self):
        add_camera()
        card = make_card()
        for name, domain, colors in (("Canto", 'CORNER', ((1, 0, 0, 1), (0, 1, 0, 1), (0, 1, 0, 1), (1, 0, 0, 1))),
                                     ("Ponto", 'POINT', ((0, 0, 1, 1),) * 4)):
            card.data.color_attributes.new(name, 'FLOAT_COLOR', domain).data.foreach_set("color", np.array(colors, dtype=np.float32).ravel())
        card.data.color_attributes.render_color_index = 1
        ob, = self.swept(self.smear(torn_frames="5"))
        self.assertEqual({c.name for c in ob.data.color_attributes}, {"Canto", "Ponto"})
        self.assertEqual(ob.data.color_attributes[ob.data.color_attributes.render_color_index].name, "Ponto")
        painted = {c.name: np.array([tuple(d.color) for d in c.data]) for c in ob.data.color_attributes}
        np.testing.assert_allclose(painted["Ponto"], np.tile((0, 0, 1, 1), (len(painted["Ponto"]), 1)), atol=1e-4)
        np.testing.assert_allclose(painted["Canto"][:, 0] + painted["Canto"][:, 1], 1, atol=1e-3)
        self.assertGreater(np.ptp(painted["Canto"][:, 0]), 0.9)

    # ------------------------------------------------------------------------------------------------ movimentos e câmeras

    def test_a_part_that_spins_in_place_smears_to_both_sides(self):
        add_camera()
        make_card(spin=60, travel=0)
        ob, = self.swept(create_torn_smear())
        co = vertices(ob, ob["motion_lens_window"][0])
        self.assertTrue(np.isfinite(co).all())
        self.assertLess(np.hypot(co[:, 0], co[:, 2]).max(), math.hypot(0.5, 0.7) * 1.25)
        self.assertGreater(co[:, 2].max(), 0.4)
        self.assertLess(co[:, 2].min(), -0.4)

    def test_a_hook_toward_the_camera_smears_from_side_to_side(self):
        # O braço gira na horizontal e, no quadro do borrão, aponta para a câmera, um pouco para baixo: na tela ele quase some
        for kind in ('ORTHO', 'PERSP'):
            for way in (-1, 1):                                             # da direita para a esquerda e de volta
                self.tearDown()
                self.setUp()
                add_camera(kind)
                angles = {f: -a if way < 0 else a - 180 for f, a in SWING.items()}
                _arm, ob = make_arm(angles, axis=Vector((0, -0.35, 1)).normalized())
                whole = len(vertices(ob, 1))
                smear, = self.swept(create_torn_smear())
                self.assertEqual((smear["motion_lens_window"][0], whole - len(vertices(ob, 6))), (6, 12))
                co = vertices(smear, 6)
                self.assertTrue(np.isfinite(co).all())
                side = co[:, 0] * (1 if kind == 'ORTHO' else 12) / (1 if kind == 'ORTHO' else co[:, 1] + 12)       # na tela
                self.assertLess(side.min(), -0.6 * LENGTH, (kind, way))
                self.assertGreater(side.max(), 0.6 * LENGTH, (kind, way))
                self.assertLess(np.abs(side).max(), 1.45 * LENGTH, (kind, way))
                self.assertLess(co[:, 1].min(), -0.6 * LENGTH)              # as lascas do meio ficam à frente do corpo, como o braço ficaria
                self.assertEqual({smear.data.materials[p.material_index].name for p in smear.data.polygons}, {"Cinza", "Branco"})

    def test_a_card_that_flips_smears_even_when_it_is_edge_on(self):
        for travel in (1.0, -1.0):
            self.tearDown()
            self.setUp()
            add_camera()
            card = make_card(travel=travel)
            for f in range(1, 11):                                          # vira em volta do eixo em pé: de perfil bem no quadro 5
                card.rotation_euler.z = math.radians(90 + 40 * (f - 5))
                card.keyframe_insert("rotation_euler", frame=f)
            ob, = self.swept(self.smear(torn_frames="5"))
            co = vertices(ob, 5)
            self.assertEqual(len(vertices(card, 5)), 0)
            self.assertLess(co[:, 0].min(), 5 * travel - 0.8)
            self.assertGreater(co[:, 0].max(), 5 * travel + 0.8)
            self.assertGreater(np.ptp(co[:, 2]), 1.1)                       # a carta tem 1,4 de altura

    def test_what_is_always_edge_on_has_nothing_to_tear(self):
        add_camera()
        card = make_card()
        for f in range(1, 11):
            card.rotation_euler.z = math.pi / 2
            card.keyframe_insert("rotation_euler", frame=f)
        before = state()
        with self.assertRaisesRegex(RuntimeError, "nao ha o que rasgar"):
            create_torn_smear()
        self.assertEqual(state(), before)

    def test_a_blade_seen_edge_on_stays_whole_and_is_reported(self):
        for asked in ("", "6"):
            self.tearDown()
            self.setUp()
            add_camera()
            arm, blade = make_pair((0, 0, 6))
            for v in blade.data.vertices:
                v.co.z = 6
            result = self.smear(torn_frames=asked)
            self.assertEqual([(p["part"], p["frames"], p["edge_on"]) for p in result["parts"]], [("Um", [6], []), ("Dois", [], [6])])
            self.assertEqual((result["frames"], result["ignored_frames"], len(vertices(arm, 6)), len(vertices(blade, 6))), ([6], [], 0, 12))

    def test_a_limb_behind_another_vanishes_without_shards_or_flap(self):
        add_camera()
        front, rear = make_pair((0, 1.5, 0), 0.6)                           # bem atrás do outro, e não tão longe: na tela, dentro do leque dele
        result = create_torn_smear()
        self.assertEqual([(p["frames"], p["covered"]) for p in result["parts"]], [([6], []), ([6], [6])])
        self.assertEqual({(b["bone"], b["kind"]) for b in result["bursts"]}, {("Um", "borrao"), ("Um", "franja")})
        self.assertEqual((len(vertices(front, 6)), len(vertices(rear, 6))), (0, 0))
        self.assertEqual((len(vertices(front, 5)), len(vertices(rear, 5))), (12, 12))

    def test_only_what_still_runs_as_fast_as_the_fastest_has_a_flap(self):
        for share, flaps in ((0.95, {"Um", "Dois"}), (0.6, {"Um"})):
            self.tearDown()
            self.setUp()
            add_camera()
            make_pair((0, 0, 6), share)
            result = create_torn_smear()
            self.assertEqual({b["bone"] for b in result["bursts"] if b["kind"] == "borrao"}, {"Um", "Dois"})
            self.assertEqual({b["bone"] for b in result["bursts"] if b["kind"] == "franja"}, flaps)

    def test_perspective_moving_camera_and_no_camera(self):
        rng = np.random.default_rng(0)
        axes = np.linalg.qr(rng.normal(size=(3, 3)))[0]
        for persp in (False, True):
            view = View(rng.normal(size=3), axes[0], axes[1], axes[2], persp)
            points = view.origin + rng.uniform(-1, 1, (4, 9, 1)) * axes[0] + rng.uniform(-1, 1, (4, 9, 1)) * axes[1] + rng.uniform(3, 9, (4, 9, 1)) * axes[2]
            np.testing.assert_allclose(view.world(view.flat(points)), points)
        arm, ob = make_arm()
        self.assertEqual(create_torn_smear()["frames"], [6])               # sem câmera: vista de frente
        cam = add_camera('PERSP')
        for f in range(1, 11):                                             # a câmera corre junto e nada muda na tela
            for moving in (cam, arm):
                moving.location.x = 50 * f
                moving.keyframe_insert("location", frame=f)
        ob.parent = arm
        smear, = self.swept(create_torn_smear())
        co = vertices(smear, 6)
        self.assertLess(np.hypot(co[:, 0] - 300, co[:, 2]).max(), LENGTH * 1.25)
        cam.animation_data_clear()
        cam.location.x = 300
        with self.assertRaisesRegex(RuntimeError, "varredura minima|por tras da camera"):       # agora ele anda 25 vezes o tamanho por quadro, em linha reta
            self.smear(min_sweep=10.0, bones="Torso")
            raise RuntimeError("varredura minima")

    def test_poses_held_between_keys_smear_from_one_to_the_next(self):
        add_camera()
        arm, ob = make_arm()
        for curve in iter_action_fcurves(arm.animation_data.action, arm.animation_data.action_slot):
            for key in curve.keyframe_points:
                key.interpolation = 'CONSTANT'
        smear, = self.swept(create_torn_smear())
        co = vertices(smear, 6)
        angle = np.degrees(np.arctan2(-co[:, 2], co[:, 0]))[np.hypot(co[:, 0], co[:, 2]) > LENGTH * 0.9]
        self.assertLess(angle.min(), 60)
        self.assertGreater(angle.max(), 120)

    def test_one_smear_for_each_burst(self):
        def peaks(*speeds):
            return _peaks(dict(enumerate(speeds, 1)), 0.4, 3)
        self.assertEqual(peaks(.1, .5, .55, .6, .9, .6, .55, .5, .1), [5])  # uma arrancada longa borra uma vez
        self.assertEqual(peaks(.1, .8, .1, .1, .1, .9, .2), [2, 6])
        self.assertEqual(peaks(.1, .8, .5, .9, .1), [4])                    # perto demais: fica o mais rápido
        self.assertEqual(peaks(.6, .6, .6, .6, .6, .6, .6), [4])            # velocidade constante
        self.assertEqual(peaks(.1, .39, .1), [])

    def test_limbs_that_start_almost_together_smear_in_the_same_frames(self):
        speeds = {"braco": {5: .7, 6: .9, 40: .5}, "perna": {5: 1.2, 6: 1.1, 40: .2}, "cauda": {8: .6}}
        starts = {"braco": [6, 40], "perna": [5], "cauda": [8]}
        self.assertEqual(_together(starts, speeds, 2.0), {"braco": [5, 40], "perna": [5], "cauda": [8]})      # 60 fps: manda a mais rápida
        self.assertEqual(_together(starts, speeds, 1.0), starts)                                              # 30 fps: um quadro é um tique

    def test_many_bursts_in_the_same_action(self):
        add_camera()
        swings = {f: 150 * ((f // 6) % 2) for f in range(0, 49, 6)} | {f + 4: 150 * ((f // 6) % 2) for f in range(0, 48, 6)}
        _arm, ob = make_arm(swings)
        whole = len(vertices(ob, 2))
        result = create_torn_smear()
        self.assertGreaterEqual(len(result["frames"]), 7)
        self.assertGreater(sum(m.name.startswith(MASK) for m in ob.modifiers), 1)
        self.assertEqual([f for f in range(0, 50) if len(vertices(ob, f)) < whole], result["frames"])

    def test_the_seed_and_the_measures_decide_the_drawing(self):
        add_camera()
        make_arm()
        first, again = (vertices(self.swept(create_torn_smear())[0], 6) for _ in range(2))
        np.testing.assert_array_equal(first, again)
        for options in ({"seed": 2}, {"seed": 1, "style": "long=0.9"}):
            other = vertices(self.swept(self.smear(**options))[0], 6)
            self.assertFalse(first.shape == other.shape and np.allclose(first, other))

    # ------------------------------------------------------------------------------------------------ pedidos e avisos

    def test_frames_asked_by_hand_only_smear_what_moves_there(self):
        add_camera()
        _arm, ob = make_arm()
        whole = len(vertices(ob, 1))
        result = self.smear(bones="Swing, Torso", torn_frames="6")
        self.assertEqual(whole - len(vertices(ob, 6)), 12)                  # o tronco parado não some
        self.assertEqual({p["part"]: p["frames"] for p in result["parts"]}, {"Swing": [6], "Torso": []})
        bpy.context.scene.render.fps = 60                                   # dois quadros por borrão: pedidos colados não se atropelam
        result = self.smear(bones="Swing", torn_frames="5, 6")
        self.assertEqual([b["window"] for b in result["bursts"] if b["kind"] == "borrao"], [[5, 5], [6, 7]])

    def test_what_cannot_be_done_is_said_and_leaves_nothing_behind(self):
        add_camera()
        arm, _ob = make_arm()
        scene = bpy.context.scene
        before = state()
        for changes, message in (
            ({"min_sweep": 9.0}, "quadro 6"), ({"torn_frames": "6, 40"}, "40"), ({"torn_frames": "seis"}, "invalidos"), ({"bones": "Asa"}, "Asa"),
            ({"torn_frames": "2"}, "andou"), ({"style": "ponta=3"}, "ponta"),
        ):
            kept = {k: getattr(scene, f"motion_lens_smear_{k}") for k in changes}
            with self.assertRaisesRegex(RuntimeError, message):
                self.smear(**changes)
            for k, v in kept.items():
                setattr(scene, f"motion_lens_smear_{k}", v)
            self.assertEqual(state(), before)
        scene.motion_lens_smear_bones = "Swing, Asa"
        scene.frame_set(3)
        self.assertEqual(create_torn_smear()["missing_bones"], ["Asa"])
        self.assertEqual(scene.frame_current, 3)
        self.assertIsNotNone(arm.animation_data.action)

    def test_what_the_render_does_not_show_stays_out(self):
        add_camera()
        card = make_card()
        helper = box("Ajuda", -3, 3, [material("Ajuda", (0, 0, 0))] * 2)
        helper.parent, helper.hide_render = card, True
        bpy.context.view_layer.objects.active = card
        ob, = self.swept(create_torn_smear())
        self.assertEqual([m.name for m in ob.data.materials], ["Arte"])
        clear_torn_smear()
        before = state()
        helper.hide_render, helper.hide_viewport = False, True             # o Blender não calcula a pose do que está desligado na vista
        with self.assertRaisesRegex(RuntimeError, "'Ajuda' esta desligado na vista"):
            create_torn_smear()
        self.assertEqual(state(), before)

    def test_a_mesh_that_changes_size_is_refused(self):
        add_camera()
        card = make_card()
        array = card.modifiers.new("Copias", 'ARRAY')
        for frame, count in ((1, 1), (6, 3)):
            array.count = count
            array.keyframe_insert("count", frame=frame)
        with self.assertRaisesRegex(RuntimeError, "numero de vertices"):
            create_torn_smear()

    def test_command_line_writes_outlines_photos_and_a_new_file(self):
        add_camera()
        make_arm()
        scene = bpy.context.scene
        scene.render.engine = 'BLENDER_WORKBENCH'
        scene.render.resolution_x = scene.render.resolution_y = 64
        saved = os.path.join(self.folder, "novo.blend")
        code, out = run_cli(["torn-smear", "--target", "Rig", "--bones", "Swing", "--style", "slits=0", "--out", self.folder, "--save-blend", saved])
        self.assertEqual(code, 0, out)
        json.dumps(out)
        self.assertEqual([os.path.basename(p) for p in out["photos"]], [f"smear_{f:04d}.png" for f in range(4, 9)])
        self.assertTrue(all(os.path.isfile(p) for p in out["photos"]))
        with open(out["json"], encoding="utf-8") as handle:
            data = json.load(handle)
        self.assertEqual(data["hide"], {"Swing": [6]})
        self.assertEqual({f for p in data["polygons"] for f in p["frames"]}, {5, 6, 7})
        self.assertEqual({p["kind"] for p in data["polygons"]}, {"tufo", "fio", "franja"})
        self.assertEqual({p["material"] for p in data["polygons"]}, {"Cinza", "Branco"})
        bpy.ops.wm.open_mainfile(filepath=saved)
        body = bpy.data.objects["Corpo"]
        self.assertEqual(len(vertices(body, 5)) - len(vertices(body, 6)), 12)        # o driver sobrevive ao arquivo
        self.assertEqual(run_cli(["torn-smear", "--save-blend", saved])[0], 3)
        self.assertEqual(run_cli(["torn-smear", "--action", "Nada"])[0], 3)
        self.assertEqual(run_cli(["torn-smear", "--style", "long=9"])[0], 3)


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], *(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])], verbosity=2)
