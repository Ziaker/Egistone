"""Smear rasgado numa cena de verdade: corte de câmera, peça que some, arma na mão, personagem renomeado ou copiado, e o arquivo do usuário."""
from __future__ import annotations

import json
import os
import shutil
import sys
import unittest

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import bpy  # noqa: E402
from mathutils import Matrix  # noqa: E402
import numpy as np  # noqa: E402

from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.tests import test_torn_smear as T  # noqa: E402
from motion_lens_parts.torn_smear import MASK, clear_torn_smear, create_torn_smear  # noqa: E402

LONG = "左腕" * 10 + "左"               # 63 bytes, o maior nome que um osso pode ter


def counts(ob, *frames) -> list[int]:
    return [len(T.vertices(ob, f)) for f in frames]


def key(ob, prop: str, values: dict) -> None:
    """Chaves sem interpolação: {quadro: valor}."""
    for frame, value in values.items():
        setattr(ob, prop, value)
        ob.keyframe_insert(prop, frame=frame)
    for curve in iter_action_fcurves(ob.animation_data.action, ob.animation_data.action_slot):
        if curve.data_path == prop:
            for point in curve.keyframe_points:
                point.interpolation = 'CONSTANT'


def in_hand(arm, name: str = "Espada", x0: float = 2.0, x1: float = 3.0, half: float = 0.1, rgb=(0.6, 0.7, 0.8), parent: bool = True):
    """Uma caixa de uma cor só na ponta do braço."""
    ob = T.box(name, x0, x1, [T.material(name, rgb)] * 2, half=half)
    if parent:
        ob.parent, ob.parent_type, ob.parent_bone = arm, 'BONE', "Hand"
        ob.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
    bpy.context.view_layer.objects.active = arm
    return ob


def colors(ob) -> set[str]:
    return {ob.data.materials[p.material_index].name for p in ob.data.polygons}


def shards() -> list[str]:
    return sorted(o.name for o in bpy.data.objects if o.get("motion_lens_kind"))


class TornScene(T.TornCase):
    # ------------------------------------------------------------------------------------------------ câmeras

    def cut(self, frame: int, x: float) -> None:
        """No quadro `frame` um marcador troca a câmera por outra, que está mais para o lado."""
        first, second = bpy.context.scene.camera, T.add_camera()
        second.name, second.location.x = "Camera2", x
        for name, start, camera in (("A", 1, first), ("B", frame, second)):
            bpy.context.scene.timeline_markers.new(name, frame=start).camera = camera
        bpy.context.scene.frame_set(1)

    def tearDown(self):
        bpy.context.scene.timeline_markers.clear()
        super().tearDown()

    def test_a_camera_cut_is_not_motion(self):
        T.add_camera()
        T.make_card(travel=0.02)
        self.cut(6, 1.5)
        with self.assertRaisesRegex(RuntimeError, "andou 0.4, a varredura minima: o maior foi 0.0"):
            create_torn_smear()
        # A mesma câmera, que pula de lugar com chave sem interpolação
        self.tearDown()
        self.setUp()
        camera = T.add_camera()
        T.make_card(travel=0.02)
        key(camera, "location", {1: (0, -12, 0), 6: (1.5, -12, 0)})
        with self.assertRaisesRegex(RuntimeError, "andou 0.4"):
            create_torn_smear()

    def test_a_blow_across_a_cut_smears_inside_one_shot(self):
        for frame, burst in ((5, 6), (6, 7), (7, 5), (8, 6)):              # sem corte seria no 6, o mais rápido
            self.tearDown()
            self.setUp()
            T.add_camera()
            _arm, body = T.make_arm()
            self.cut(frame, 3)
            result = create_torn_smear()
            self.assertEqual((result["frames"], result["camera_cuts"]), ([burst], [frame]))
            for smear in self.swept(result):
                co = T.vertices(smear, burst)
                self.assertLess(np.hypot(co[:, 0], co[:, 2]).max(), T.LENGTH * 1.25)       # o rasgo fica onde o braço passou
            self.assertEqual(counts(body, burst), [12])
            if frame == 6:                                                  # pedido à mão, vale também na primeira imagem da tomada
                self.assertEqual(self.smear(torn_frames="6")["frames"], [6])

    def test_a_held_smear_does_not_go_past_the_cut(self):
        T.add_camera()
        T.make_arm(stretch=2)
        bpy.context.scene.render.fps = 60
        self.cut(13, 3)
        result = self.smear(torn_frames="12")
        self.assertEqual([b["window"] for b in result["bursts"] if b["kind"] == "borrao"], [[12, 12]])
        self.assertTrue(all(b["window"][0] <= 12 for b in result["bursts"]))

    def test_the_camera_the_user_left_on_comes_back(self):
        T.add_camera()
        T.make_arm()
        self.cut(9, 3)
        bpy.context.scene.camera = bpy.data.objects["Camera2"]
        create_torn_smear()
        self.assertEqual(bpy.context.scene.camera.name, "Camera2")

    # ------------------------------------------------------------------------------------------------ o que o render mostra em cada quadro

    def test_a_hand_that_changes_during_the_blow_is_torn_as_it_looks_there(self):
        drawn = []
        for props in (("hide_render",), ("hide_render", "hide_viewport")):
            for home in (1, 6):                                             # o quadro em que o arquivo está não pode mudar o resultado
                self.tearDown()
                self.setUp()
                T.add_camera()
                arm, _body = T.make_arm()
                hands = [in_hand(arm, name, 2.0, 2.6, 0.4, rgb) for name, rgb in (("Aberta", (1, 0, 0)), ("Punho", (0, 0, 1)))]
                for prop in props:
                    key(hands[0], prop, {1: False, 5: True})
                    key(hands[1], prop, {1: True, 5: False})
                bpy.context.scene.frame_set(home)
                result = create_torn_smear()
                self.assertEqual((result["frames"], bpy.context.scene.frame_current), ([6], home))
                smear, = self.swept(result)
                self.assertEqual(colors(smear), {"Cinza", "Branco", "Punho"})
                self.assertEqual([m.name for m in hands[0].modifiers], [])
                self.assertEqual(counts(hands[1], 6), [0])
                drawn.append(T.vertices(smear, 6))
        for other in drawn[1:]:
            np.testing.assert_allclose(other, drawn[0], atol=1e-5)

    def test_what_moves_while_it_is_hidden_did_not_run(self):
        T.add_camera()
        card = T.make_card()
        for frame in range(1, 11):
            card.location.x = 0.02 * frame + 3 * (frame > 5)
            card.keyframe_insert("location", frame=frame)
        key(card, "hide_render", {1: False, 5: True, 8: False})
        with self.assertRaisesRegex(RuntimeError, "andou 0.4, a varredura minima: o maior foi 0.0"):
            create_torn_smear()

    def test_a_part_does_not_vanish_as_it_appears(self):
        T.add_camera()
        card = T.make_card()                                                # anda sempre igual: sem nada escondido, borra no meio
        key(card, "hide_render", {1: True, 4: False, 9: True})
        frame, = create_torn_smear()["frames"]
        self.assertTrue(4 < frame < 8, frame)
        self.assertEqual(self.smear(torn_frames="2, 6")["ignored_frames"], [2])

    def test_what_never_appears_does_not_get_in_the_way(self):
        T.add_camera()
        arm, body = T.make_arm()
        ghost = in_hand(arm, "Reserva")
        for prop in ("hide_render", "hide_viewport"):
            key(ghost, prop, {1: True, 40: False})                          # só aparece depois do fim do golpe
        bpy.context.scene.frame_set(1)
        smear, = self.swept(create_torn_smear())
        self.assertEqual((colors(smear), counts(body, 6)), ({"Cinza", "Branco"}, [12]))
        bpy.context.scene.motion_lens_target, before = "Reserva", T.state()
        with self.assertRaisesRegex(RuntimeError, "'Reserva' nao aparece em nenhum quadro"):
            bpy.context.scene.frame_end = 10
            for curve in iter_action_fcurves(ghost.animation_data.action, ghost.animation_data.action_slot):
                curve.keyframe_points[1].co.x = 10                          # a Action vai de 1 a 10, e no 10 ela ainda não apareceu
                curve.keyframe_points[1].co.y = 1
            before = T.state()
            create_torn_smear()
        self.assertEqual(T.state(), before)

    def test_a_mesh_being_edited_is_refused(self):
        T.add_camera()
        card = T.make_card()
        before = T.state()
        bpy.ops.object.mode_set(mode='EDIT')
        with self.assertRaisesRegex(RuntimeError, "'Carta' esta em modo de edicao"):
            create_torn_smear()
        bpy.ops.object.mode_set(mode='OBJECT')
        self.assertEqual((T.state(), card.name), (before, "Carta"))

    def test_a_collection_off_in_the_render_takes_its_children_along(self):
        T.add_camera()
        arm, _body = T.make_arm()
        helper = in_hand(arm, "Colisor", 0.0, 3.0, 0.8, (1, 0, 1))
        mother, child = bpy.data.collections.new("Ajudantes"), bpy.data.collections.new("Colisores")
        bpy.context.scene.collection.children.link(mother)
        mother.children.link(child)
        child.objects.link(helper)
        bpy.context.scene.collection.objects.unlink(helper)
        mother.hide_render = True
        smear, = self.swept(create_torn_smear())
        self.assertEqual(colors(smear), {"Cinza", "Branco"})
        self.assertEqual(counts(helper, 6), [12])

    def test_what_a_script_has_just_made_is_seen(self):
        T.add_camera()
        card = T.make_card()
        figure = T.box("Figura", -0.2, 0.2, [T.material("Tinta", (0, 0, 1))] * 2, half=0.1)
        figure.parent, bpy.context.scene.motion_lens_target = card, "Carta"                  # sem view_layer.update() daqui até o comando
        smear, = self.swept(self.smear(torn_frames="5"))
        self.assertEqual(colors(smear), {"Arte", "Tinta"})
        self.assertEqual(counts(figure, 5), [0])

    # ------------------------------------------------------------------------------------------------ o que a mão segura

    def test_what_is_held_by_a_constraint_goes_with_the_hand(self):
        for kind in ('CHILD_OF', 'COPY_TRANSFORMS', 'ARMATURE'):
            self.tearDown()
            self.setUp()
            T.add_camera()
            arm, _body = T.make_arm()
            bpy.context.scene.frame_set(1)
            sword = in_hand(arm, *("Espada", 0.0, 1.2) if kind == 'COPY_TRANSFORMS' else (), parent=False)
            grip = sword.constraints.new(kind)
            if kind == 'ARMATURE':
                grip.targets.new()
                grip = grip.targets[0]
            grip.target, grip.subtarget = arm, "Hand"
            if kind == 'CHILD_OF':
                grip.inverse_matrix = (arm.matrix_world @ arm.pose.bones["Hand"].matrix).inverted()
            smear, = self.swept(create_torn_smear())
            self.assertIn("Espada", colors(smear), kind)
            self.assertEqual(counts(sword, 5, 6), [12, 0], kind)

    def test_a_sword_that_was_let_go_stays_whole(self):
        T.add_camera()
        arm, _body = T.make_arm()
        socket = bpy.data.objects.new("Encaixe", None)                      # a espada presa num encaixe, e o encaixe na mão
        bpy.context.scene.collection.objects.link(socket)
        socket.parent, socket.parent_type, socket.parent_bone = arm, 'BONE', "Hand"
        sword = in_hand(arm, parent=False)
        grip = sword.constraints.new('CHILD_OF')
        grip.target = socket
        for frame, hold in ((1, 1.0), (4, 1.0), (5, 0.0)):
            grip.influence = hold
            grip.keyframe_insert("influence", frame=frame)
        smear, = self.swept(create_torn_smear())
        self.assertNotIn("Espada", colors(smear))
        self.assertEqual(counts(sword, 5, 6, 7), [12, 12, 12])
        grip.id_data.animation_data_clear()
        grip.influence = 1
        smear, = self.swept(create_torn_smear())
        self.assertIn("Espada", colors(smear))
        self.assertEqual(counts(sword, 5, 6, 7), [12, 0, 12])

    def test_layers_with_different_names_stay_with_their_owners(self):
        T.add_camera()
        arm, body = T.make_arm()
        sword = in_hand(arm)
        for ob, name, u, paint in ((body, "UVMap", 0.25, (1, 0, 0, 1)), (sword, "map1", 0.75, (0, 1, 0, 1))):
            layer = ob.data.uv_layers.new(name=name)
            layer.uv.foreach_set("vector", [u, 0.5] * len(ob.data.loops))
            layer.active_render = True
            ob.data.color_attributes.new(f"Cor{name}", 'FLOAT_COLOR', 'CORNER').data.foreach_set("color", paint * len(ob.data.loops))
            ob.data.color_attributes.render_color_index = 0
        smear, = self.swept(create_torn_smear())
        me = smear.data
        uv = next(layer for layer in me.uv_layers if layer.active_render)
        paint = me.color_attributes[me.color_attributes.render_color_index]
        for poly in me.polygons:
            steel = me.materials[poly.material_index].name == "Espada"
            for i in poly.loop_indices:
                self.assertAlmostEqual(uv.uv[i].vector.x, 0.75 if steel else 0.25, places=4)
                np.testing.assert_allclose(tuple(paint.data[i].color), (0, 1, 0, 1) if steel else (1, 0, 0, 1), atol=1e-4)
        self.assertLessEqual({"UVMap", "map1"}, {layer.name for layer in me.uv_layers})

    # ------------------------------------------------------------------------------------------------ de quem é o smear

    def test_a_character_can_change_its_name(self):
        T.add_camera()
        arm, body = T.make_arm()
        before = T.state()
        create_torn_smear()
        arm.name = "Heroi"
        create_torn_smear()
        self.assertEqual((len(shards()), sum(m.name.startswith(MASK) for m in body.modifiers), counts(body, 5, 6)), (3, 1, [24, 12]))
        arm.name = "Vilao"
        self.assertEqual((clear_torn_smear("Vilao"), counts(body, 5, 6)), (3, [24, 24]))
        arm.name = "Rig"
        self.assertEqual(T.state(), before)

    def test_a_copy_of_a_character_does_not_touch_the_original(self):
        T.add_camera()
        arm, body = T.make_arm()
        create_torn_smear()
        first, home = shards(), bpy.context.scene.collection
        twin, skin = arm.copy(), body.copy()
        skin.data = body.data.copy()
        home.objects.link(twin)
        home.objects.link(skin)
        skin.modifiers["Ossos"].object, twin.location.z = twin, -5
        bpy.context.scene.motion_lens_target = twin.name
        create_torn_smear()
        self.assertEqual((counts(body, 5, 6), counts(skin, 5, 6), len(shards())), ([24, 12], [24, 12], 6))
        self.assertLess(set(first), set(shards()))
        self.assertEqual(clear_torn_smear(twin.name), 3)
        self.assertEqual((counts(body, 5, 6), counts(skin, 5, 6), shards()), ([24, 12], [24, 24], first))
        self.assertEqual(clear_torn_smear(arm.name), 3)
        self.assertEqual((counts(body, 5, 6), shards()), ([24, 24], []))

    def test_two_cards_with_the_same_mesh_have_a_smear_each(self):
        T.add_camera()
        one = T.make_card()
        two = bpy.data.objects.new("Carta2", one.data)
        bpy.context.scene.collection.objects.link(two)
        for frame in range(1, 11):
            two.location = (-frame, 0, 2)
            two.keyframe_insert("location", frame=frame)
        before, scene = T.state(), bpy.context.scene
        for name, frame in (("Carta", "5"), ("Carta2", "7"), ("Carta", "5")):               # o da segunda sobrevive a refazer o da primeira
            scene.motion_lens_target = name
            self.smear(torn_frames=frame)
        self.assertEqual((counts(one, 5, 7), counts(two, 5, 7)), ([0, 4], [4, 0]))
        clear_torn_smear("Carta")
        self.assertEqual((counts(one, 5, 7), counts(two, 5, 7)), ([4, 4], [4, 0]))
        clear_torn_smear()
        self.assertEqual(T.state(), before)

    def test_what_is_in_another_smear_is_refused(self):
        T.add_camera()
        arm, body = T.make_arm()
        sword = in_hand(arm)
        create_torn_smear()
        before = T.state()
        bpy.context.scene.motion_lens_target = "Espada"
        with self.assertRaisesRegex(RuntimeError, "'Espada' ja esta no smear de 'Rig'"):
            create_torn_smear()
        self.assertEqual(T.state(), before)
        self.assertEqual((counts(body, 5, 6), counts(sword, 5, 6)), ([24, 12], [12, 0]))
        clear_torn_smear("Rig")
        create_torn_smear()
        self.assertEqual((counts(body, 5, 6), counts(sword, 5, 6)), ([24, 24], [12, 0]))

    def test_a_failed_request_leaves_the_smear_that_was_there(self):
        T.add_camera()
        _arm, body = T.make_arm()
        create_torn_smear()
        before, poses = T.state(), [T.vertices(body, f) for f in range(1, 11)]
        for changes, message in (({"min_sweep": 9.0}, "andou"), ({"torn_frames": "2"}, "andou"), ({"bones": "Asa"}, "--bones. Os ossos que movem malha: Torso, Swing, Hand")):
            kept = {k: getattr(bpy.context.scene, f"motion_lens_smear_{k}") for k in changes}
            with self.assertRaisesRegex(RuntimeError, message):
                self.smear(**changes)
            for k, v in kept.items():
                setattr(bpy.context.scene, f"motion_lens_smear_{k}", v)
        with self.assertRaises(OSError):                                    # as lascas novas já estavam na cena quando o arquivo falhou
            create_torn_smear(json_path=self.folder)
        self.assertEqual(T.state(), before)
        for frame, pose in enumerate(poses, 1):
            np.testing.assert_allclose(T.vertices(body, frame), pose)

    def test_the_active_group_and_modifier_stay(self):
        T.add_camera()
        _arm, body = T.make_arm()
        body.vertex_groups.active_index, body.modifiers.active = 1, body.modifiers["Ossos"]
        create_torn_smear()
        self.assertEqual((body.vertex_groups.active.name, body.modifiers.active.name), ("Hand", "Ossos"))

    def test_long_names_in_any_alphabet(self):
        T.add_camera()
        arm, body = T.make_arm()
        arm.data.bones["Swing"].name = LONG
        self.assertEqual(arm.data.bones[1].name, LONG)
        self.assertEqual(self.smear(bones=LONG)["frames"], [6])
        self.assertEqual(counts(body, 5, 6), [24, 12])
        clear_torn_smear()
        card = T.make_card()
        card.name = LONG * 2
        self.assertEqual(self.smear(torn_frames="5")["frames"], [5])
        self.assertEqual(counts(card, 5, 6), [0, 4])

    def test_each_scene_shows_only_its_own_shards(self):
        window, first = bpy.context.window, bpy.context.scene
        T.add_camera()
        one = T.make_card()
        self.smear(torn_frames="4")
        second = bpy.data.scenes.new("Outra")
        try:
            window.scene = second
            second.render.fps, second.frame_start, second.frame_end = 30, 1, 10
            T.add_camera()
            two = bpy.data.objects.new("CartaB", one.data.copy())
            second.collection.objects.link(two)
            for frame in range(1, 11):
                two.location.x = -frame
                two.keyframe_insert("location", frame=frame)
            second.motion_lens_target, second.motion_lens_smear_shape, second.motion_lens_smear_torn_frames = "CartaB", 'TORN', "8"
            create_torn_smear()
            for scene, mine in ((first, "Carta"), (second, "CartaB")):
                self.assertEqual({o["motion_lens_target"] for o in scene.objects if o.get("motion_lens_kind")}, {mine})
            both = bpy.data.scenes.new("Junto")                             # um alvo em duas cenas mostra as lascas nas duas
            both.collection.objects.link(two)
            create_torn_smear()
            self.assertEqual({o["motion_lens_target"] for o in both.objects if o.get("motion_lens_kind")}, {"CartaB"})
            self.assertEqual({o["motion_lens_target"] for o in first.objects if o.get("motion_lens_kind")}, {"Carta"})
        finally:
            window.scene = first
            for scene in [s for s in bpy.data.scenes if s != first]:
                bpy.data.scenes.remove(scene)

    # ------------------------------------------------------------------------------------------------ linha de comando

    def test_command_line_never_writes_over_the_open_file(self):
        T.add_camera()
        T.make_arm()
        mine = os.path.join(self.folder, "original.blend")
        bpy.ops.wm.save_as_mainfile(filepath=mine)
        with open(mine, "rb") as handle:
            whole = handle.read()
        request = ["torn-smear", "--target", "Rig", "--bones", "Swing"]
        for path in (mine, mine[:-6], os.path.join(self.folder, "ORIGINAL.BLEND"), mine[0].swapcase() + mine[1:],
                     os.path.join(self.folder, "..", os.path.basename(self.folder), "original.blend")):
            code, out = run_cli([*request, "--save-blend", path])
            self.assertEqual((code, "arquivo aberto" in out["error"]), (3, True), path)
        with open(mine, "rb") as handle:
            self.assertEqual(handle.read(), whole)
        code, out = run_cli([*request, "--save-blend", os.path.join(self.folder, "novo")])
        self.assertEqual((code, os.path.basename(out["blend"])), (0, "novo.blend"))
        self.assertTrue(os.path.isfile(out["blend"]))

    def test_command_line_explains_a_wrong_request(self):
        T.add_camera()
        T.make_arm()
        note = os.path.join(self.folder, "nota.txt")
        with open(note, "w", encoding="utf-8") as handle:
            handle.write("x")
        request = ["torn-smear", "--target", "Rig"]
        for options, message in ((["--seed", "99999999999"], "--seed vai de 0"), (["--seed", "-1"], "--seed vai de 0"), (["--min-sweep", "50"], "--min-sweep vai de"),
                                 (["--out", note], "--out e uma pasta"), (["--bones", "Asa"], "Os ossos que movem malha: Torso, Swing, Hand")):
            code, out = run_cli([*request, *options])
            self.assertEqual(code, 3, options)
            self.assertIn(message, out["error"])
        code, out = run_cli([*request, "--bones", "Swing", "--frames", "2,6"])
        self.assertEqual((code, out["frames"], out["ignored_frames"]), (0, [6], [2]))
        json.dumps(out)

    def test_command_line_gives_the_picture_options_back(self):
        T.add_camera()
        T.make_arm()
        render, image = bpy.context.scene.render, bpy.context.scene.render.image_settings
        render.engine, render.resolution_x, render.resolution_y = 'BLENDER_WORKBENCH', 32, 32
        for kind, mode, depth in (('OPEN_EXR', 'RGBA', '32'), ('PNG', 'BW', '16')):
            image.file_format, image.color_mode, image.color_depth, render.filepath = kind, mode, depth, "//saida_"
            code, out = run_cli(["torn-smear", "--target", "Rig", "--bones", "Swing", "--out", self.folder])
            self.assertEqual((code, len(out["photos"])), (0, 5))
            self.assertEqual((image.file_format, image.color_mode, image.color_depth, render.filepath), (kind, mode, depth, "//saida_"))
            shutil.rmtree(self.folder)


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], *(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])], verbosity=2)
