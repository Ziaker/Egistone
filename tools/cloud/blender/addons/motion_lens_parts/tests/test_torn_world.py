"""Smear rasgado no meio de tudo o que uma cena pode ter: animação que vem de fora do alvo, camadas de render, modificador que cria geometria,
cor do objeto, emenda de UV e um corpo inteiro que pula."""
from __future__ import annotations

import json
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
import numpy as np  # noqa: E402

from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.tests import test_torn_smear as T  # noqa: E402
from motion_lens_parts.tests.test_torn_scene import counts, in_hand, key, shards  # noqa: E402
from motion_lens_parts.torn_smear import _contours, clear_torn_smear, create_torn_smear  # noqa: E402

DASH = {1: 0.0, 2: 0.02, 3: 0.04, 4: 0.1, 5: 0.5, 6: 1.8, 7: 3.1, 8: 3.5, 9: 3.56, 10: 3.6}       # posição por quadro: o pico é o 6 ou o 7


def dash(ob, spots=DASH, shift: int = 0, axis: int = 0) -> None:
    for frame, x in spots.items():
        ob.location[axis] = x
        ob.keyframe_insert("location", index=axis, frame=frame + shift)


def still_card():
    """A carta sem animação nenhuma."""
    card = T.make_card()
    action = card.animation_data.action
    card.animation_data_clear()
    bpy.data.actions.remove(action)
    card.location, card.rotation_euler = (0, 0, 0), (0, 0, 0)
    return card


def empty(name: str = "Suporte"):
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def straight(ob, interpolation: str = 'LINEAR') -> None:
    """Faz as curvas do objeto seguirem em linha reta depois das pontas."""
    for curve in iter_action_fcurves(ob.animation_data.action, ob.animation_data.action_slot):
        curve.extrapolation = 'LINEAR'
        for point in curve.keyframe_points:
            point.interpolation = interpolation


def with_cube(ob):
    """Um Geometry Nodes que acrescenta um cubo à malha."""
    tree, line = nodes(ob, "GeometryNodeJoinGeometry")
    cube = tree.nodes.new("GeometryNodeMeshCube")
    cube.inputs["Size"].default_value = (0.4, 0.4, 0.4)
    tree.links.new(cube.outputs[0], line[1].inputs[0])
    return ob.modifiers["Nos"]


def nodes(ob, *kinds: str):
    """Um Geometry Nodes que passa a malha por estes nós, em fila, e devolve o grupo e os nós."""
    tree = bpy.data.node_groups.new("Nos", 'GeometryNodeTree')
    for way in ('INPUT', 'OUTPUT'):
        tree.interface.new_socket("Geometry", in_out=way, socket_type='NodeSocketGeometry')
    line = [tree.nodes.new(kind) for kind in ("NodeGroupInput", *kinds, "NodeGroupOutput")]
    for a, b in zip(line, line[1:]):
        tree.links.new(a.outputs[0], b.inputs[0])
    ob.modifiers.new("Nos", 'NODES').node_group = tree
    return tree, line


class TornWorld(T.TornCase):
    def setUp(self):
        super().setUp()
        scene = bpy.context.scene
        for layer in list(scene.view_layers)[1:]:
            scene.view_layers.remove(layer)
        T.add_camera()

    # ------------------------------------------------------------------------------------------------ de onde vem o movimento

    def test_what_moves_the_target_from_outside_counts(self):
        """O pai que corre, a faixa da NLA em ajuste e a curva que se repete sem fim."""
        def by_parent():
            card, carrier = still_card(), empty()
            card.parent = carrier
            card.keyframe_insert("rotation_euler", frame=1)                 # a Action da carta tem um quadro só
            dash(carrier, shift=20)
            return 26

        def by_strip():
            card = still_card()
            dash(card)
            data = card.animation_data
            track = data.nla_tracks.new()
            track.strips.new("Corrida", 41, data.action)
            data.action = None
            track.select = data.nla_tracks.active = track
            bpy.context.view_layer.update()
            return 46

        def by_cycle():
            card = still_card()
            dash(card)
            for curve in iter_action_fcurves(card.animation_data.action, card.animation_data.action_slot):
                curve.modifiers.new('CYCLES')
            return 6

        for build, more in ((by_parent, 0), (by_strip, 0), (by_cycle, 3)):
            self.tearDown()
            self.setUp()
            bpy.context.scene.frame_end = 60
            try:
                peak = build()
            except TypeError:                                               # a faixa ativa não se escolhe por script nesta versão
                peak = 46
            bpy.context.scene.frame_start, bpy.context.scene.frame_end = 1, 60
            result = create_torn_smear()
            self.assertIn(result["frames"][0], (peak, peak + 1), build.__name__)
            self.assertGreaterEqual(len(result["frames"]), 1 + more, build.__name__)

    def test_what_moves_after_its_last_key_counts(self):
        """A hélice cuja curva sai em linha reta e o driver que lê o quadro, no alvo e no pai dele."""
        def helix():
            card = still_card()
            for f in (1, 3):
                card.rotation_euler[1] = f
                card.keyframe_insert("rotation_euler", index=1, frame=f)
            straight(card)

        def clock(own: bool):
            card = still_card()
            card.keyframe_insert("rotation_euler", frame=1)                 # a Action dela acaba antes do golpe
            card.rotation_euler[1] = 0.1
            card.keyframe_insert("rotation_euler", frame=8)
            if not own:
                card.parent = empty()
            driver = (card if own else card.parent).driver_add("location", 0).driver
            driver.type, driver.expression = 'SCRIPTED', "4 * smoothstep(28, 32, frame)"

        for build, found in ((helix, None), (lambda: clock(True), [30]), (lambda: clock(False), [30])):
            self.tearDown()
            self.setUp()
            build()
            bpy.context.scene.frame_start, bpy.context.scene.frame_end = 1, 60
            frames = create_torn_smear()["frames"]
            self.assertEqual(frames, found or frames)
            self.assertEqual(self.smear(torn_frames="30")["frames"], [30])
        self.tearDown()
        self.setUp()
        dash(still_card(), {**DASH, 2: 0.0, 9: 3.6})                        # parada nas duas pontas, a reta não leva a lugar nenhum
        straight(bpy.context.view_layer.objects.active, 'BEZIER')
        bpy.context.scene.frame_end = 60
        self.assertIn(create_torn_smear()["frames"], ([6], [7]))
        with self.assertRaisesRegex(RuntimeError, "vai de 1 a 10"):
            self.smear(torn_frames="30")

    def test_what_is_born_from_a_dot_does_not_smear_being_born(self):
        for small in (0.0, 0.001):
            self.tearDown()
            self.setUp()
            card = still_card()
            dash(card, shift=20)
            key(card, "scale", {1: (small,) * 3, 10: (small,) * 3, 13: (1, 1, 1), 34: (1, 1, 1), 40: (small,) * 3})
            bpy.context.scene.frame_end = 40
            part, = create_torn_smear()["parts"]
            self.assertIn(26, part["frames"] + [f - 1 for f in part["frames"]], small)
            self.assertTrue(all(f > 11 for f in part["frames"]), (small, part["frames"]))
            self.assertLess(part["peak_sweep"], 3)
        self.tearDown()
        self.setUp()                                                        # a mão que troca pela escala do osso não derruba o golpe da outra
        arm, _body = T.make_arm()
        bpy.ops.object.mode_set(mode='EDIT')
        bone = arm.data.edit_bones.new("Mao2")
        bone.head, bone.tail = (0, 0, -2), (1, 0, -2)
        bpy.ops.object.mode_set(mode='OBJECT')
        hand = T.box("Mao2", 0, 0.6, [T.material("M", (1, 0, 0))] * 2)
        for v in hand.data.vertices:
            v.co.z -= 2
        hand.vertex_groups.new(name="Mao2").add(range(len(hand.data.vertices)), 1.0, 'REPLACE')
        hand.modifiers.new("Ossos", 'ARMATURE').object = arm
        for f, size in ((1, 0), (8, 0), (9, 1), (10, 1)):
            arm.pose.bones["Mao2"].scale = (size,) * 3
            arm.pose.bones["Mao2"].keyframe_insert("scale", frame=f)
        for curve in iter_action_fcurves(arm.animation_data.action, arm.animation_data.action_slot):
            for point in curve.keyframe_points if curve.data_path.endswith("scale") else ():
                point.interpolation = 'CONSTANT'
        bpy.context.view_layer.objects.active = arm
        self.assertEqual([p["frames"] for p in self.smear(bones="Swing, Mao2")["parts"]], [[6], []])

    def test_a_pose_nobody_sees_does_not_make_the_first_image_vanish(self):
        """A pose T no quadro 0, com a cena começando no 1."""
        _arm, body = T.make_arm({0: -170, **T.SWING})
        self.assertEqual(create_torn_smear()["frames"], [6])
        self.assertEqual(len(T.vertices(body, 1)), 24)
        bpy.context.scene.frame_end = 6                                     # e a última imagem da cena, com a animação passando dela
        self.assertEqual(create_torn_smear()["frames"], [5])
        self.assertEqual(counts(body, 5, 6), [12, 24])

    def test_a_cut_is_a_cut_even_if_the_camera_trembles(self):
        camera, dolly = bpy.context.scene.camera, empty("Trilho")
        T.make_card(travel=0.02)
        camera.parent = dolly
        dash(dolly, {1: 0.0, 10: 0.4})
        key(camera, "location", {1: (0, -12, 0), 6: (3, -12, 0)})
        with self.assertRaisesRegex(RuntimeError, "andou 0.4"):
            create_torn_smear()
        self.tearDown()
        self.setUp()                                                        # o chicote de câmera, que passa por todo o caminho, continua valendo
        T.make_card(travel=0.02)
        dash(bpy.context.scene.camera, {1: 0.0, 5: 0.0, 6: 2.0, 7: 4.0, 10: 4.0})
        self.assertTrue(create_torn_smear()["frames"])

    def test_what_flies_past_the_camera_smears_before_it(self):
        bpy.context.scene.camera.data.type = 'PERSP'
        card = still_card()
        dash(card)
        dash(card, {1: 0.0, 11: 0.0, 30: -20.0}, axis=1)                    # depois do golpe ela vem e passa pela câmera, que está em -12
        bpy.context.scene.frame_end = 30
        result = self.smear(torn_frames="6")
        self.assertEqual(result["frames"], [6])
        self.assertIn(create_torn_smear()["frames"][0], (6, 7))

    # ------------------------------------------------------------------------------------------------ o que a lasca leva da parte

    def test_shards_take_the_color_of_each_object(self):
        arm, body = T.make_arm()
        sword = in_hand(arm)
        body.color, sword.color, sword.pass_index = (1, 0, 0, 1), (0, 0, 1, 1), 7
        result = create_torn_smear()
        smears = self.swept(result)
        self.assertEqual({(tuple(ob.color), ob.pass_index) for ob in smears}, {((1, 0, 0, 1), 0), ((0, 0, 1, 1), 7)})
        for ob in smears:
            self.assertEqual({ob.data.materials[p.material_index].name for p in ob.data.polygons} == {"Espada"}, ob.pass_index == 7)
        self.assertEqual(clear_torn_smear(), len(result["objects"]))
        sword.color, sword.pass_index = body.color, 0
        self.assertEqual(len(self.swept(create_torn_smear())), 1)

    def test_a_seam_in_the_uv_does_not_show_the_rest_of_the_texture(self):
        """Metade da carta numa ponta da textura e metade na outra, com e sem degradê: nada no meio aparece."""
        for spread in (0.0, 0.1):
            self.tearDown()
            self.setUp()
            card = T.make_card()
            me = card.data
            me.clear_geometry()
            me.from_pydata([(x, 0, z) for x in (-0.5, 0, 0.5) for z in (-0.7, 0.7)], [], [(0, 2, 3, 1), (2, 4, 5, 3)])
            uv = [(0.1 + spread * a, 0.5 + spread * b) for a, b in ((0, 0), (1, 0), (1, 1), (0, 1))] + [
                (0.8 + spread * a, 0.5 + spread * b) for a, b in ((0, 0), (1, 0), (1, 1), (0, 1))]
            me.uv_layers.new(name="Arte").uv.foreach_set("vector", np.ravel(uv))
            seen = set()
            for f, x in enumerate((0, 0, 0, 0.3, 1.5, 2.7, 3, 3, 3, 3), 1):       # corre de través da emenda e na diagonal
                card.location = (x, 0, 0.6 * x)
                card.keyframe_insert("location", frame=f)
            result = create_torn_smear()
            for ob in (bpy.data.objects[name] for name in result["objects"]):
                u = np.array([v.vector for v in ob.data.uv_layers["Arte"].uv]).reshape(-1, 4, 2)[..., 0]
                self.assertFalse(((u > 0.1 + spread + 1e-3) & (u < 0.8 - 1e-3)).any(), spread)
                self.assertLess(np.ptp(u, axis=1).max(), 0.3)               # nenhum quadrado vai de um lado ao outro
                seen |= {bool(v) for v in (u > 0.5).ravel()}
            self.assertEqual(seen, {False, True})

    def test_a_smooth_uv_stays_smooth(self):
        """Numa malha densa e curva os quadrados vizinhos continuam dividindo o mesmo valor no canto."""
        card = T.make_card()
        me, n = card.data, 24
        me.clear_geometry()
        spots = [(i / n, j / n) for i in range(n + 1) for j in range(n + 1)]
        me.from_pydata([(math.sin((u - 0.5) * 2.4) / 2, -math.cos((u - 0.5) * 2.4) / 2, 1.4 * v - 0.7) for u, v in spots], [],
                       [(i * (n + 1) + j, (i + 1) * (n + 1) + j, (i + 1) * (n + 1) + j + 1, i * (n + 1) + j + 1) for i in range(n) for j in range(n)])
        layer = me.uv_layers.new(name="Arte")
        for loop in me.loops:
            layer.uv[loop.index].vector = spots[loop.vertex_index]
        for ob in self.swept(create_torn_smear()):
            values: dict[int, list] = {}
            for loop, uv in zip(ob.data.loops, ob.data.uv_layers["Arte"].uv):
                values.setdefault(loop.vertex_index, []).append(tuple(uv.vector))
            apart = [np.ptp(np.array(v), axis=0).max() for v in values.values()]
            self.assertLess(np.mean(np.array(apart) > 1e-4), 0.02)

    def test_the_outlines_have_every_color_of_a_shard(self):
        card = T.make_card()
        me = card.data
        me.clear_geometry()
        me.from_pydata([(x, 0, z) for z in (-0.7, 0.3, 0.7) for x in (-0.5, 0.5)], [], [(0, 1, 3, 2), (2, 3, 5, 4)])
        me.materials.append(T.material("Selo", (0, 1, 0)))
        me.polygons.foreach_set("material_index", (0, 1))
        result = create_torn_smear(json_path=os.path.join(self.folder, "smear.json"))
        with open(result["json"], encoding="utf-8") as handle:
            polygons = json.load(handle)["polygons"]

        def area(p):
            x, _y, z = np.array(p["points"]).T
            return abs((x * np.roll(z, -1) - np.roll(x, -1) * z).sum()) / 2

        for kind in ("tufo", "franja"):
            frame = 6 if kind == "tufo" else None
            drawn = [p for p in polygons if p["kind"] == kind and (frame is None or p["frames"] == result["frames"][:1])]
            self.assertEqual({p["material"] for p in drawn}, {"Arte", "Selo"}, kind)
            on_mesh, on_json = {}, {}
            whole = 0.0
            for p in drawn:
                on_json[p["material"]] = on_json.get(p["material"], 0) + area(p)
            for ob in self.swept(result, "borrao" if kind == "tufo" else "franja"):
                for p in ob.data.polygons:
                    name = ob.data.materials[p.material_index].name
                    on_mesh[name] = on_mesh.get(name, 0) + p.area
                    whole += p.area
            self.assertGreater(on_json["Selo"], 0.5 * on_mesh["Selo"], kind)

    def test_the_outlines_repaint_what_is_inside_a_ring(self):
        """Um olho branco de contorno preto num rosto, e um rosto branco com um anel: pintada na ordem da lista, a cor de cada quadrado é a dele."""
        rows, cols = np.mgrid[:20, :30]
        away = np.hypot(rows - 9.5, cols - 14.5)
        ring = (away < 8) & (away > 5)
        world = np.stack(np.meshgrid(np.arange(31.0), [0.0], np.arange(21.0), indexing="xy"), -1)[0].transpose(1, 0, 2)
        for color in (np.where(ring, 1, np.where(away <= 5, 2, 0)), np.where(ring, 1, 0), np.where(ring, 1, np.where(away < 2, 1, 0))):
            lines = _contours(SimpleNamespace(kind="tufo"), world, np.ones(color.shape, dtype=bool), np.ones(color.shape), color)
            seen = np.full(color.shape, -1)
            for line in lines:
                x, _y, z = np.array(line["points"]).T
                inside = np.zeros(color.shape, dtype=bool)
                for a, b, c, d in zip(x, z, np.roll(x, -1), np.roll(z, -1)):
                    if b != d:
                        inside ^= (rows + 0.5 >= min(b, d)) & (rows + 0.5 < max(b, d)) & (cols + 0.5 < a + (rows + 0.5 - b) / (d - b) * (c - a))
                seen[inside] = line["material"]
            np.testing.assert_array_equal(seen, color)

    def torso(self, gap: float):
        """Um tronco grande e um braço menor `gap` à frente dele, cada um com seu osso; os dois correm, o braço mais."""
        scene = bpy.context.scene
        arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
        scene.collection.objects.link(arm)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode='EDIT')
        for name, y in (("Tronco", 0), ("Braco", -gap)):
            bone = arm.data.edit_bones.new(name)
            bone.head, bone.tail = (0, y, 0), (0, y, 0.2)
        bpy.ops.object.mode_set(mode='OBJECT')
        for name, y, wide, tall, pace in (("Tronco", 0, 0.6, 1.1, 0.7), ("Braco", -gap, 0.45, 0.35, 1.7)):
            me = bpy.data.meshes.new(name)
            me.from_pydata([(-wide, y, -tall), (wide, y, -tall), (wide, y, tall), (-wide, y, tall)], [], [(0, 1, 2, 3)])
            me.materials.append(T.material(name, (1, 0, 0)))
            ob = bpy.data.objects.new(name, me)
            scene.collection.objects.link(ob)
            ob.vertex_groups.new(name=name).add(range(4), 1.0, 'REPLACE')
            ob.modifiers.new("Ossos", 'ARMATURE').object = arm
            for f, x in DASH.items():
                arm.pose.bones[name].location[0] = pace * x - 1.5
                arm.pose.bones[name].keyframe_insert("location", index=0, frame=f)
        scene.frame_start, scene.frame_end, scene.motion_lens_smear_shape = 1, 10, 'TORN'

    def test_the_outlines_go_from_the_farthest_part_to_the_nearest(self):
        for bones in ("Braco, Tronco", "Tronco, Braco"):
            self.tearDown()
            self.setUp()
            self.torso(0.5)
            bpy.context.scene.motion_lens_smear_bones, bpy.context.scene.motion_lens_smear_torn_frames = bones, "6"
            result = create_torn_smear(json_path=os.path.join(self.folder, "smear.json"))
            with open(result["json"], encoding="utf-8") as handle:
                polygons = json.load(handle)["polygons"]
            order = [p["part"] for p in polygons if p["kind"] != "franja" and result["frames"][0] in p["frames"]]
            self.assertEqual(list(dict.fromkeys(order)), ["Tronco", "Braco"], bones)
            self.assertEqual(order, sorted(order, reverse=True), bones)

    def test_shards_stay_behind_the_part_in_front(self):
        """Recortes quase colados, como as camadas de um boneco plano: nenhuma lasca do tronco passa à frente do braço."""
        for gap in (0.001, 0.0002, 0.5):
            self.tearDown()
            self.setUp()
            self.torso(gap)
            deep = {b["bone"]: T.vertices(bpy.data.objects[b["object"]], b["window"][0])[:, 1]
                    for b in self.smear(bones="Tronco, Braco", torn_frames="6")["bursts"] if b["kind"] == "borrao"}
            self.assertGreater(deep["Tronco"].min(), deep["Braco"].max(), gap)
            self.assertGreater(np.ptp(np.unique(deep["Tronco"])), 0)       # e entre elas cada uma continua numa altura

    # ------------------------------------------------------------------------------------------------ camadas de render

    def test_each_view_layer_treats_a_shard_as_the_object_it_came_from(self):
        """Corpo e espada em coleções diferentes: uma camada sem o corpo e outra em que a espada só recorta."""
        scene = bpy.context.scene
        arm, body = T.make_arm()
        sword = in_hand(arm)
        for ob, name in ((body, "Corpos"), (sword, "Armas")):
            home = bpy.data.collections.new(name)
            scene.collection.children.link(home)
            scene.collection.objects.unlink(ob)
            home.objects.link(ob)
        only_sword, only_body = scene.view_layers.new("SoEspada"), scene.view_layers.new("SoCorpo")
        only_sword.layer_collection.children["Corpos"].exclude = True
        only_body.layer_collection.children["Armas"].holdout = True
        bpy.context.view_layer.objects.active = arm
        for _twice in range(2):
            result = create_torn_smear()
            of_sword = 0
            for ob in (bpy.data.objects[name] for name in result["objects"]):
                names = {ob.data.materials[p.material_index].name for p in ob.data.polygons}
                self.assertTrue(names == {"Espada"} or "Espada" not in names)
                of_sword += names == {"Espada"}
                for layer in (only_sword, only_body):
                    layer.update()
                self.assertEqual(ob.name in only_sword.objects, names == {"Espada"})
                self.assertEqual(ob.holdout_get(view_layer=only_body), names == {"Espada"})
            self.assertGreater(of_sword, 0)
            self.assertEqual(len([c for c in bpy.data.collections if c.name.startswith("ML_Exag")]), 2)
            self.assertIn("ML_Exaggeration", bpy.data.collections)
        clear_torn_smear()
        self.assertEqual([c.name for c in bpy.data.collections if c.name.startswith("ML_Exag")], [])

    def test_a_shard_cuts_out_like_the_object_it_came_from(self):
        card = T.make_card()
        card.is_holdout, card.visible_glossy = True, False
        for ob in (bpy.data.objects[name] for name in create_torn_smear()["objects"]):
            self.assertTrue(ob.is_holdout)
            self.assertFalse(ob.visible_glossy)
            self.assertFalse(ob.visible_shadow)

    def test_each_view_layer_shows_the_shards_only_with_the_part(self):
        scene = bpy.context.scene
        home = bpy.data.collections.new("Personagens")
        scene.collection.children.link(home)
        card = T.make_card()
        scene.collection.objects.unlink(card)
        home.objects.link(card)
        main, back, mask = scene.view_layers[0], scene.view_layers.new("Fundo"), scene.view_layers.new("Recorte")
        back.layer_collection.children["Personagens"].exclude = True
        mask.layer_collection.children["Personagens"].holdout = True
        bpy.context.view_layer.objects.active = card
        for _twice in range(2):
            create_torn_smear()
            shelf = "ML_Exaggeration"
            self.assertEqual([(layer.layer_collection.children[shelf].exclude, layer.layer_collection.children[shelf].holdout) for layer in (main, back, mask)],
                             [(False, False), (True, False), (False, True)])
        # Quem desmarcou a coleção das lascas e cria de novo quer vê-las
        main.layer_collection.children["ML_Exaggeration"].exclude = True
        result = create_torn_smear()
        T.at(result["frames"][0])
        self.assertTrue(all(name in main.objects for name in result["objects"]))
        self.assertEqual([c.name for c in bpy.data.collections if c.name.startswith("ML_Exag")], ["ML_Exaggeration"])
        clear_torn_smear()
        self.assertEqual([c.name for c in bpy.data.collections if c.name.startswith("ML_Exag")], [])

    # ------------------------------------------------------------------------------------------------ geometria que os modificadores criam

    def test_what_a_modifier_creates_vanishes_with_the_part(self):
        def solid(ob):
            ob.modifiers.new("Grossura", 'SOLIDIFY').thickness = 0.2

        def boolean(ob):
            solid(ob)
            cutter = T.box("Cortador", -0.2, 0.2, [T.material("Corte", (0, 0, 1))] * 2, half=0.3)
            cutter.parent, cutter.hide_render = ob, True
            mod = ob.modifiers.new("Uniao", 'BOOLEAN')
            mod.object, mod.operation = cutter, 'UNION'

        def remesh(ob):
            solid(ob)
            mod = ob.modifiers.new("Remalha", 'REMESH')
            mod.mode, mod.voxel_size = 'VOXEL', 0.1

        def pinned(ob):
            with_cube(ob).use_pin_to_last = True
            solid(ob)

        for build in (boolean, remesh, with_cube, pinned):
            self.tearDown()
            self.setUp()
            card = T.make_card()
            build(card)
            bpy.context.view_layer.objects.active = card
            before, pile = len(T.vertices(card, 5)), [(m.name, m.use_pin_to_last) for m in card.modifiers]
            for _twice in range(2):
                self.assertEqual(self.smear(torn_frames="5")["frames"], [5], build.__name__)
                self.assertEqual(counts(card, 4, 5, 6), [before, 0, before], build.__name__)
            clear_torn_smear()
            self.assertEqual([(m.name, m.use_pin_to_last) for m in card.modifiers], pile, build.__name__)

    def test_a_mesh_that_is_in_the_part_twice_vanishes_twice(self):
        """A mesma malha com pesos num objeto e, em outro, presa inteira ao osso da mão."""
        arm, body = T.make_arm()
        copy = bpy.data.objects.new("Copia", body.data)
        bpy.context.scene.collection.objects.link(copy)
        copy.parent, copy.parent_type, copy.parent_bone, copy.scale = arm, 'BONE', "Hand", (0.5, 0.5, 0.5)
        bpy.context.view_layer.objects.active = arm
        groups = [g.name for g in body.vertex_groups]
        for _twice in range(2):
            self.assertEqual(create_torn_smear()["frames"], [6])
            self.assertEqual((counts(body, 5, 6, 7), counts(copy, 5, 6, 7)), ([24, 12, 24], [24, 0, 24]))
        clear_torn_smear()
        self.assertEqual([g.name for g in body.vertex_groups], groups)

    def test_instances_are_refused_with_the_way_out(self):
        card = T.make_card()
        tree, line = nodes(card, "GeometryNodeInstanceOnPoints")
        cone = tree.nodes.new("GeometryNodeMeshCone")
        tree.links.new(cone.outputs[0], line[1].inputs["Instance"])
        before = T.state()
        with self.assertRaisesRegex(RuntimeError, "Realize Instances"):
            create_torn_smear()
        self.assertEqual(T.state(), before)
        real = tree.nodes.new("GeometryNodeRealizeInstances")
        tree.links.new(line[1].outputs[0], real.inputs[0])
        tree.links.new(real.outputs[0], line[2].inputs[0])
        self.assertEqual(self.smear(torn_frames="5")["frames"], [5])
        self.assertEqual(counts(card, 5), [0])

    # ------------------------------------------------------------------------------------------------ o corpo que arranca inteiro

    def puppet(self):
        """Cabeça, tronco e pernas, um osso cada, filhos de um só; a cabeça está um pouco à frente do tronco."""
        scene, spots = bpy.context.scene, {"Cabeca": (0, 1.2, -0.1), "Tronco": (0, 0.35, 0), "PernaE": (-0.25, -0.8, 0.05), "PernaD": (0.25, -0.8, 0.06)}
        arm = bpy.data.objects.new("Boneco", bpy.data.armatures.new("Boneco"))
        scene.collection.objects.link(arm)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode='EDIT')
        root = arm.data.edit_bones.new("Raiz")
        root.head, root.tail = (0, 0, 0), (0, 0, 0.2)
        for name, (x, z, y) in spots.items():
            bone = arm.data.edit_bones.new(name)
            bone.head, bone.tail, bone.parent = (x, y, z), (x, y, z + 0.2), root
        bpy.ops.object.mode_set(mode='OBJECT')
        out = {}
        for i, (name, (x, z, y)) in enumerate(spots.items()):
            wide, tall = (0.2, 0.65) if name.startswith("Perna") else (0.4, 0.65) if name == "Tronco" else (0.35, 0.35)
            me = bpy.data.meshes.new(name)
            me.from_pydata([(x - wide, y, z - tall), (x + wide, y, z - tall), (x + wide, y, z + tall), (x - wide, y, z + tall)], [], [(0, 1, 2, 3)])
            me.materials.append(T.material(name, (i / 4, 0.5, 1 - i / 4)))
            ob = out[name] = bpy.data.objects.new(name, me)
            scene.collection.objects.link(ob)
            ob.vertex_groups.new(name=name).add(range(4), 1.0, 'REPLACE')
            ob.modifiers.new("Ossos", 'ARMATURE').object = arm
        scene.frame_start, scene.frame_end = 1, 10
        scene.motion_lens_smear_shape, scene.motion_lens_smear_bones = 'TORN', ", ".join(spots)
        return arm, out

    def test_a_body_that_leaps_tears_whole(self):
        for axis in (0, 1):                                                 # investida e pulo: no eixo local do osso, x é de lado e y é para cima
            self.tearDown()
            self.setUp()
            arm, bodies = self.puppet()
            root = arm.pose.bones["Raiz"]
            for f, x in DASH.items():
                root.location[axis] = x
                root.keyframe_insert("location", index=axis, frame=f)
            result = create_torn_smear(json_path=os.path.join(self.folder, "smear.json"))
            self.assertEqual({b["bone"] for b in result["bursts"]}, {"Cabeca+Tronco+PernaE+PernaD"})
            burst, = result["frames"]
            self.assertTrue(all(p["frames"] == [burst] and p["covered"] == [] for p in result["parts"]))
            self.assertTrue(all(counts(ob, burst - 1, burst) == [4, 0] for ob in bodies.values()))
            swept, = self.swept(result)
            self.assertEqual({swept.data.materials[p.material_index].name for p in swept.data.polygons}, set(bodies))
            with open(result["json"], encoding="utf-8") as handle:
                self.assertEqual(json.load(handle)["hide"], {name: [burst] for name in bodies})
            # A franja da cabeça não cai por cima do peito: fica atrás dele
            for flap in self.swept(result, "franja"):
                co = T.vertices(flap, flap["motion_lens_window"][0])
                body = T.vertices(bodies["Tronco"], flap["motion_lens_window"][0])
                over = (np.abs(co[:, 0] - body[:, 0].mean()) < 0.35) & (np.abs(co[:, 2] - body[:, 2].mean()) < 0.5)
                self.assertTrue((co[over, 1] > body[:, 1].min()).all())
        self.assertEqual(clear_torn_smear(), len(result["objects"]))
        self.assertEqual(shards(), [])

    # ------------------------------------------------------------------------------------------------ o que se diz a quem pediu

    def test_the_answer_talks_about_the_frames_that_were_asked(self):
        T.make_arm()
        with self.assertRaisesRegex(RuntimeError, r"Nos quadros pedidos .* 0\.0\d+ no quadro 1\. O instante mais rapido da animacao: .* no quadro 6"):
            self.smear(torn_frames="1")
        heard = []
        class Listener:
            report = staticmethod(lambda kind, text: heard.append((kind, text)))
        from motion_lens_parts.operators import ML_OT_create_smear
        bpy.context.scene.motion_lens_smear_torn_frames = "1, 6"
        self.assertEqual(ML_OT_create_smear.execute(Listener(), bpy.context), {'FINISHED'})
        (kind, text), = heard
        self.assertEqual(kind, {'WARNING'})
        self.assertIn("quadro 1:", text)

    def test_photos_show_the_scene_and_not_the_sequencer(self):
        T.make_arm()
        scene = bpy.context.scene
        scene.render.engine, scene.render.resolution_x, scene.render.resolution_y = 'BLENDER_WORKBENCH', 32, 32
        editor = scene.sequence_editor_create()
        strip = editor.strips
        color = strip.new_effect(name="Faixa", type='COLOR', channel=1, frame_start=1, **(
            {"length": 20} if "length" in strip.bl_rna.functions["new_effect"].parameters else {"frame_end": 21}))
        color.color = (1, 0, 1)
        code, out = run_cli(["torn-smear", "--target", "Rig", "--bones", "Swing", "--out", self.folder])
        self.assertEqual(code, 0, out)
        self.assertTrue(scene.render.use_sequencer)
        image = bpy.data.images.load(out["photos"][2])
        pixels = np.array(image.pixels[:]).reshape(-1, 4)
        bpy.data.images.remove(image)
        scene.sequence_editor_clear()
        self.assertFalse(((pixels[:, 0] > 0.9) & (pixels[:, 1] < 0.1) & (pixels[:, 2] > 0.9)).any())
        self.assertGreater(len(np.unique(pixels.round(2), axis=0)), 2)

    def test_a_place_that_cannot_be_written_is_said_before_the_work(self):
        T.make_arm()
        before = T.state()
        os.makedirs(os.path.join(self.folder, "pasta.blend"))
        with open(os.path.join(self.folder, "arquivo"), "w", encoding="utf-8"):
            pass
        for path in (os.path.join(self.folder, "pasta.blend"), os.path.join(self.folder, "arquivo", "novo.blend")):
            code, out = run_cli(["torn-smear", "--target", "Rig", "--bones", "Swing", "--out", os.path.join(self.folder, "fotos"), "--save-blend", path])
            self.assertEqual(code, 3)
            self.assertIn("--save-blend", json.dumps(out))
        self.assertFalse(os.path.exists(os.path.join(self.folder, "fotos")))
        self.assertEqual(T.state(), before)


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], *(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])], verbosity=2)
