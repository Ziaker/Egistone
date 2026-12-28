"""Um teste para cada defeito que a auditoria da 1.2 achou na leitura de cor e nos efeitos de textura."""
from __future__ import annotations

import json
import math
import os
import sys
import unittest

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import motion_lens  # noqa: E402
from motion_lens_parts import fixes, texture_fx as fx  # noqa: E402
from motion_lens_parts.cli import run_cli  # noqa: E402
from motion_lens_parts.color_analysis import analyze_color_animation, clear_color_cache, linear_to_srgb, rgb_to_hex  # noqa: E402
from motion_lens_parts.fixes.color_loop import apply_color_loop  # noqa: E402
from motion_lens_parts.models import Issue  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.tests.test_auditoria import Base, plane, shader  # noqa: E402

RED, GREEN, BLUE, WHITE, BLACK = (1, 0, 0, 1), (0, 1, 0, 1), (0, 0, 1, 1), (1, 1, 1, 1), (0, 0, 0, 1)


def animate(sock, keys, interpolation: str = 'LINEAR') -> None:
    for frame, value in keys:
        sock.default_value = value
        sock.keyframe_insert("default_value", frame=frame)
    for fc in iter_action_fcurves(sock.id_data.animation_data.action):
        for k in fc.keyframe_points:
            k.interpolation = interpolation


def near(a: str, b: str, tolerance: int = 3) -> bool:
    return all(abs(int(a[i:i + 2], 16) - int(b[i:i + 2], 16)) <= tolerance for i in (1, 3, 5))


class Bench(Base):
    def setUp(self):
        super().setUp()
        clear_color_cache()
        self.stage(24)
        for name, value in (("mode", "ACCURATE"), ("palette", ""), ("delta_e_threshold", 0.14)):
            setattr(self.scene, "motion_lens_color_" + name, value)

    def stage(self, last: int, fps: int = 24) -> None:
        self.scene.frame_start, self.scene.frame_end = 1, last
        self.scene.render.fps, self.scene.render.fps_base = fps, 1.0
        self.scene.frame_set(1)

    def card(self, name: str = "Alvo", size: float = 2.0):
        """Uma placa com material novo: objeto, árvore, Principled e saída."""
        ob = plane(name, size)
        ob.data.uv_layers.new()
        mat = bpy.data.materials.new(name + "_Mat")
        ob.data.materials.append(mat)
        nt = mat.node_tree
        find = lambda kind: next(n for n in nt.nodes if n.type == kind)  # noqa: E731
        return ob, nt, find('BSDF_PRINCIPLED'), find('OUTPUT_MATERIAL')

    def read(self, ob, **options) -> dict:
        return analyze_color_animation(target_obj=ob, **{"resolution": 16, "mode": "ACCURATE", "use_cache": False, **options})

    def kinds(self, result) -> list[str]:
        return [i["kind"] for i in result["issues"]]

    def ends(self, ob, first: str, last: str, **options) -> None:
        strip = self.read(ob, **options)["color_strip_hex"]
        self.assertTrue(near(strip[0], first) and near(strip[-1], last), (strip[0], strip[-1]))

    def tree(self, ob):
        return ob.material_slots[0].material.node_tree

    def curve(self, nt, sock, index: int = 0):
        return next(fc for fc in iter_action_fcurves(nt.animation_data.action)
                    if fc.data_path == sock.path_from_id("default_value") and fc.array_index == index)

    def alpha(self, frame: int, size: int = 48) -> np.ndarray:
        """O alfa do render neste quadro, por uma câmera de frente."""
        scene, render = self.scene, self.scene.render
        if scene.camera is None:
            cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
            cam.data.type, cam.data.ortho_scale = 'ORTHO', 2.0
            cam.location, cam.rotation_euler = (0, -4, 0), (math.pi / 2, 0, 0)
            scene.collection.objects.link(cam)
            scene.camera = cam
        render.resolution_x = render.resolution_y = size
        render.resolution_percentage, render.film_transparent = 100, True
        render.image_settings.file_format, render.image_settings.color_mode = 'PNG', 'RGBA'
        render.filepath = os.path.join(self.tmp, "a.png")
        scene.frame_set(frame)
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(render.filepath, check_existing=False)
        out = np.array(img.pixels[:]).reshape(size, size, 4)[..., 3]
        bpy.data.images.remove(img)
        return out


class ReadingTests(Bench):
    def test_flashes_are_counted_at_any_rate(self):
        """O pisca de vários quadros não contava nenhum clarão, e a seno contava o dobro ou nada conforme a taxa."""
        for fps in (24, 60):
            for hertz, alert in ((2, False), (4, True)):
                self.stage(2 * fps, fps)
                ob, nt, bsdf, _out = self.card(f"P{fps}{hertz}")
                for f in range(1, 2 * fps + 1):
                    v = 1.0 if ((f - 1) * hertz / fps) % 1 < 0.5 - 1e-6 else 0.0
                    bsdf.inputs["Base Color"].default_value = (v, v, v, 1)
                    bsdf.inputs["Base Color"].keyframe_insert("default_value", frame=f)
                for mode in ("ACCURATE", "FAST") if fps == 24 else ("FAST",):
                    result = self.read(ob, mode=mode)
                    self.assertEqual((result["max_flashes_per_sec"], "cor_flash" in self.kinds(result)), (hertz, alert), (fps, hertz, mode))
                bpy.data.objects.remove(ob)

    def test_the_shader_that_shows_is_the_one_measured(self):
        """Só a Base Color do primeiro Principled da lista era lida: Emission saía branco parado, e mistura, a cor de um lado."""
        self.stage(3)
        ob, nt, bsdf, out = self.card("Emissao")
        emit = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(emit.outputs[0], out.inputs[0])            # o Principled fica solto na árvore
        animate(emit.inputs["Color"], [(1, RED), (3, BLUE)])
        self.ends(ob, "#ff0000", "#0000ff")
        bpy.data.objects.remove(ob)

        ob, nt, bsdf, out = self.card("Mistura")
        other, mix = nt.nodes.new("ShaderNodeBsdfPrincipled"), nt.nodes.new("ShaderNodeMixShader")
        bsdf.inputs["Base Color"].default_value, other.inputs["Base Color"].default_value = RED, BLUE
        for a, b in ((bsdf.outputs[0], mix.inputs[1]), (other.outputs[0], mix.inputs[2]), (mix.outputs[0], out.inputs[0])):
            nt.links.new(a, b)
        animate(mix.inputs[0], [(1, 0.0), (3, 1.0)])
        before = sorted((lk.from_socket.path_from_id(), lk.to_socket.path_from_id()) for lk in nt.links)
        self.ends(ob, "#ff0000", "#0000ff")
        self.assertEqual(sorted((lk.from_socket.path_from_id(), lk.to_socket.path_from_id()) for lk in nt.links), before)
        self.assertEqual(len(nt.nodes), 4)
        bpy.data.objects.remove(ob)

        ob, nt, bsdf, _out = self.card("Brilho")
        bsdf.inputs["Base Color"].default_value, bsdf.inputs["Emission Color"].default_value = BLACK, GREEN
        animate(bsdf.inputs["Emission Strength"], [(1, 0.0), (3, 1.0)])
        self.ends(ob, "#000000", "#00ff00")

    def test_color_inside_a_group_is_found_and_closed(self):
        self.stage(12)
        ob, nt, bsdf, _out = self.card()
        group = bpy.data.node_groups.new("Tinta", "ShaderNodeTree")
        group.interface.new_socket("Cor", in_out='OUTPUT', socket_type='NodeSocketColor')
        rgb, end = group.nodes.new("ShaderNodeRGB"), group.nodes.new("NodeGroupOutput")
        group.links.new(rgb.outputs[0], end.inputs[0])
        node = nt.nodes.new("ShaderNodeGroup")
        node.node_tree = group
        nt.links.new(node.outputs[0], bsdf.inputs["Base Color"])
        animate(rgb.outputs[0], [(1, RED), (12, BLUE)])
        source = group.animation_data.action
        self.ends(ob, "#ff0000", "#0000ff")
        saved = fixes.action_utils.material_actions(ob)
        apply_color_loop(bpy.context, ob, None, None, Issue(frame=1, frame_end=12, kind="cor_loop_aberto", bone="", score=1.0, detail=""))
        self.ends(ob, "#ff0000", "#ff0000")
        fixes.action_utils.restore_material_actions(saved)
        self.assertEqual(group.animation_data.action, source)

    def test_a_sequence_and_a_frame_driver_are_animated_color(self):
        self.stage(4)
        ob, nt, bsdf, _out = self.card("Driver")
        bsdf.inputs["Base Color"].default_value = BLACK
        bsdf.inputs["Base Color"].driver_add("default_value", 0).driver.expression = "(frame - 1) / 3"
        self.ends(ob, "#000000", "#ff0000")
        ob, nt, bsdf, _out = self.card("Sequencia")
        for f in range(1, 5):
            img = bpy.data.images.new("q", 4, 4)
            img.generated_color = RED if f < 3 else BLUE
            img.filepath_raw, img.file_format = os.path.join(self.tmp, f"q_{f:04d}.png"), 'PNG'
            img.save()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(os.path.join(self.tmp, "q_0001.png"))
        tex.image.source = 'SEQUENCE'
        tex.image_user.frame_duration, tex.image_user.use_auto_refresh = 4, True
        nt.links.new(tex.outputs[0], bsdf.inputs["Base Color"])
        self.ends(ob, "#ff0000", "#0000ff")

    def test_a_fade_is_not_stopped_color(self):
        """O fade do próprio Motion Lens baixava a nota por 'cor parada'."""
        ob, _nt, _bsdf, _out = self.card()
        for preset in ("FADE_OUT", "DISSOLVE"):
            fx.apply_texture_fx_preset(target_obj=ob, preset=preset)
            self.assertFalse(self.read(ob)["has_animated_color"], preset)

    def test_a_piece_out_of_the_camera_still_has_its_color(self):
        self.stage(3)
        ob, _nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Base Color"], [(1, RED), (3, BLUE)])
        cam = bpy.data.objects.new("Longe", bpy.data.cameras.new("Longe"))
        cam.location = (500, 0, 0)
        self.scene.collection.objects.link(cam)
        self.scene.camera = cam
        self.ends(ob, "#ff0000", "#0000ff")
        self.assertEqual(self.scene.camera, cam)
        ob.hide_render = True
        hidden = self.read(ob)
        self.assertFalse(hidden["has_animated_color"])
        self.assertIn("render", hidden["reason"])

    def test_the_sequencer_does_not_replace_the_material(self):
        self.stage(3)
        ob, _nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Base Color"], [(1, RED), (3, BLUE)])
        self.scene.sequence_editor_create().strips.new_effect(name="Verde", type='COLOR', channel=1, frame_start=1, length=9).color = (0, 1, 0)
        self.addCleanup(self.scene.sequence_editor_clear)
        self.ends(ob, "#ff0000", "#0000ff")
        self.assertTrue(self.scene.render.use_sequencer)

    def test_shaded_pass_sees_the_lights(self):
        """O passe Sombreado escondia as luzes da cena e aplicava a curva de cor duas vezes."""
        self.stage(2)
        ob, _nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Base Color"], [(1, (0.2, 0.2, 0.2, 1)), (2, (0.3, 0.2, 0.2, 1))])
        dark = self.read(ob, pass_mode="SHADED")["luminance"][0]
        sun = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", 'SUN'))
        sun.data.energy, sun.rotation_euler = 3.0, (math.pi / 2, 0, 0)
        self.scene.collection.objects.link(sun)
        lit = self.read(ob, pass_mode="SHADED")["luminance"][0]
        self.assertGreater(lit, dark + 0.1)
        self.scene.view_settings.exposure = 4.0
        self.addCleanup(setattr, self.scene.view_settings, "exposure", 0.0)
        self.assertAlmostEqual(self.read(ob, pass_mode="SHADED")["luminance"][0], lit, delta=0.01)

    def test_uv_bake_reads_only_the_texture_and_gives_everything_back(self):
        """O bake contava o preto fora dos UVs, media só a primeira malha e largava Cycles e seleção mudados."""
        self.stage(2)
        rig = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
        self.scene.collection.objects.link(rig)
        for name, color in (("A", (0.2, 0.5, 0.8, 1)), ("B", (0.8, 0.2, 0.2, 1))):
            ob, _nt, bsdf, _out = self.card(name)
            ob.parent = rig
            animate(bsdf.inputs["Base Color"], [(1, color), (2, color)])
            for loop, uv in zip(ob.data.uv_layers[0].data, ((0, 0), (0.5, 0), (0.5, 0.5), (0, 0.5))):
                loop.uv = uv
        bpy.ops.object.select_all(action='DESELECT')
        rig.select_set(True)
        bpy.context.view_layer.objects.active = rig
        self.scene.cycles.samples = 333
        got = self.read(rig, view_mode="UV_BAKE")["color_strip_hex"][0]
        self.assertTrue(near(got, rgb_to_hex(linear_to_srgb(np.array([0.5, 0.35, 0.5]))), 6), got)
        self.assertEqual((self.scene.cycles.samples, bpy.context.selected_objects, bpy.context.active_object), (333, [rig], rig))

    def test_the_cache_notices_what_changes_the_answer(self):
        """Mudar o limiar, a interpolação ou a emissão devolvia a medida velha."""
        self.stage(6)
        ob, nt, bsdf, _out = self.card()
        nt.links.new(nt.nodes.new("ShaderNodeValue").outputs[0], bsdf.inputs["Roughness"])
        animate(bsdf.inputs["Base Color"], [(1, (0.2, 0.2, 0.2, 1)), (6, (0.5, 0.5, 0.5, 1))])
        self.scene.frame_set(1)

        def mode(**options):
            return self.read(ob, use_cache=True, **options)["cache_mode"]
        self.assertEqual((mode(), mode()), ("cold", "hit"))
        self.scene.frame_set(4)
        self.assertEqual(mode(), "hit", "o quadro em que a cena esta nao muda a medida")
        self.assertEqual(mode(delta_e_threshold=0.02), "cold")
        for fc in iter_action_fcurves(nt.animation_data.action):
            fc.keyframe_points[0].interpolation = 'CONSTANT'
        self.assertEqual(mode(delta_e_threshold=0.02), "cold")
        bsdf.inputs["Emission Strength"].default_value = 1.0
        self.assertEqual(mode(delta_e_threshold=0.02), "cold")
        curves = nt.nodes.new("ShaderNodeRGBCurve")
        self.assertEqual((mode(), mode()), ("cold", "hit"))
        curves.mapping.curves[0].points[0].location.y = 0.5
        self.assertEqual(mode(), "cold")

    def test_dark_colors_are_not_rounded(self):
        """O PNG de 8 bits em luz linear dava um degrau só para todo o escuro."""
        self.stage(4)
        ob, _nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Base Color"], [(1, (0.001, 0.001, 0.001, 1)), (4, (0.0025, 0.0025, 0.0025, 1))])
        got = self.read(ob)["delta_e"][1:]
        want = [np.cbrt(0.001 + 0.0005 * i) - np.cbrt(0.0005 + 0.0005 * i) for i in (1, 2, 3)]
        np.testing.assert_allclose(got, want, atol=1e-3)

    def test_stopped_color_does_not_depend_on_the_rate(self):
        seen = {}
        for fps in (24, 60):
            self.stage(2 * fps, fps)
            ob, _nt, bsdf, _out = self.card(f"Lento{fps}")
            for f in range(1, 2 * fps + 1):                     # a passo igual aos olhos: L do OKLab anda por igual
                v = (0.4 + 0.35 * (f - 1) / (2 * fps - 1)) ** 3
                bsdf.inputs["Base Color"].default_value = (v, v, v, 1)
                bsdf.inputs["Base Color"].keyframe_insert("default_value", frame=f)
            seen[fps] = self.kinds(self.read(ob))
        self.assertEqual(seen, {24: ["cor_loop_aberto"], 60: ["cor_loop_aberto"]})

    def test_slow_color_excuses_a_still_character_at_any_rate(self):
        """A 60 q/s a cor que anda devagar deixava de contar como movimento, e o personagem parado levava 'pausa'."""
        seen = {}
        for fps in (24, 60):
            arm, action = self.rig(pop=False, mesh=True)
            last = 2 * fps
            self.stage(last, fps)
            arm.animation_data.action = bpy.data.actions.new("Parado")
            for f in (1, last):
                arm.pose.bones[0].keyframe_insert("location", frame=f)
            body = next(o for o in self.scene.objects if o.type == 'MESH')
            body.data.materials.clear()
            shader(body, (0.1, 0.1, 0.1), (0.6, 0.6, 0.6), last)
            self.scene.motion_lens_color_resolution = 16
            bpy.context.view_layer.objects.active = arm
            result = motion_lens.analyze_motion(use_cache=False)
            self.assertTrue(result.color_analysis["has_animated_color"])
            seen[fps] = sum(i.kind == "pausa" for i in result.all_issues)
            fixtures.reset_scene()
        self.assertEqual(seen, {24: 0, 60: 0})

    def test_fast_mode_reads_the_real_color(self):
        """O modo Rápido esticava qualquer mudança até parecer total: de 0,500 a 0,501 virava salto brusco."""
        self.stage(8)
        ob, _nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Base Color"], [(1, (0.5, 0.2, 0.1, 1)), (4, (0.501, 0.2, 0.1, 1)), (8, (0.5, 0.2, 0.1, 1))])
        fast, slow = self.read(ob, mode="FAST"), self.read(ob)
        self.assertNotIn("cor_pop", self.kinds(fast))
        self.assertAlmostEqual(fast["peak_delta_e"], slow["peak_delta_e"], places=3)
        self.assertTrue(near(fast["color_strip_hex"][0], slow["color_strip_hex"][0]), fast["color_strip_hex"][0])

    def test_a_bad_palette_is_said_out_loud(self):
        self.stage(2)
        ob, _nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Base Color"], [(1, RED), (2, BLACK)])
        for bad in (os.path.join(self.tmp, "nao_existe.json"), '["vermelho"]', '["#fff"]'):
            with self.assertRaisesRegex(ValueError, "Paleta"):
                self.read(ob, palette_value=bad)
        # Numa paleta de 0 a 255, [1, 1, 1] é quase preto, e não branco
        self.assertEqual(self.read(ob, palette_value="[[255, 0, 0], [1, 1, 1]]")["palette_matched_count"], 2)

    def test_the_command_line_keeps_the_choices_of_the_scene(self):
        """`--color` sozinho apagava a paleta e o modo da cena, e `--color-palette` sozinho não fazia nada."""
        self.stage(3)
        ob, _nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Base Color"], [(1, RED), (3, BLUE)])
        self.scene.motion_lens_color_palette = json.dumps(["#00ff00"])

        def audit(*args):
            code, out = run_cli(["audit", "--target", ob.name, "--out", self.tmp, *args])
            return code, out["results"][0]
        _code, row = audit("--color")
        self.assertEqual((row["issue_count"], row["color_metrics"]["mode"]), (2, "ACCURATE"))         # o salto e a cor que faltou
        self.scene.motion_lens_color_mode = "FAST"
        self.assertEqual(audit("--color")[1]["color_metrics"]["mode"], "FAST")
        self.scene.motion_lens_color_palette = ""
        self.assertIn("color_metrics", audit("--color-palette", '["#00ff00"]')[1])


class EffectTests(Bench):
    def test_the_original_material_survives_saving(self):
        ob, _nt, _bsdf, _out = self.card()
        source = ob.material_slots[0].material
        fx.apply_texture_fx_preset(target_obj=ob, preset="FADE_OUT")
        copy = ob.material_slots[0].material
        fx.apply_texture_fx_preset(target_obj=ob, preset="FADE_IN")
        self.assertTrue(source.use_fake_user)
        self.assertEqual((copy.users, ob.material_slots[0].material.use_fake_user), (0, False), "copia substituida nao fica no arquivo")

    def test_effects_keep_the_fraction_of_the_frame(self):
        ob, _nt, _bsdf, _out = self.card()
        self.scene.frame_set(7, subframe=0.5)
        fx.apply_texture_fx_preset(target_obj=ob, preset="FADE_OUT")
        fx.fix_opacity_loop(target_obj=ob)
        self.assertEqual((self.scene.frame_current, self.scene.frame_subframe), (7, 0.5))

    def test_a_short_pulse_closes(self):
        for last in (2, 3, 48):
            ob, _nt, _bsdf, _out = self.card(f"Pulso{last}")
            fx.apply_texture_fx_preset(target_obj=ob, preset="PULSE_LOOP", frame_start=1, frame_end=last)
            got = np.array(fx.analyze_opacity_animation(target_obj=ob)["opacity"])
            np.testing.assert_allclose(got, 0.5 + 0.5 * np.cos(np.linspace(0, math.tau, last)), atol=0.012)

    def test_an_effect_on_a_shared_mesh_stays_on_its_object(self):
        ob = plane("Sem_material")
        twin = ob.copy()
        self.scene.collection.objects.link(twin)
        fx.apply_texture_fx_preset(target_obj=ob, preset="FADE_OUT")
        self.assertIsNotNone(ob.material_slots[0].material)
        self.assertFalse(any(slot.material for slot in twin.material_slots))

    def test_dissolve_does_not_depend_on_the_unit_of_the_mesh(self):
        """A malha em centímetros, com o objeto em 0,01, virava chuvisco; a miúda, uma mancha só."""
        shots = []
        for unit in (1.0, 100.0, 0.01):
            ob, _nt, _bsdf, _out = self.card("Placa", 2.0 * unit)
            ob.scale = (1.0 / unit,) * 3
            fx.apply_texture_fx_preset(target_obj=ob, preset="DISSOLVE", easing="LINEAR")
            shots.append(self.alpha(12))
            bpy.data.objects.remove(ob)
        for shot in shots[1:]:
            self.assertLess(float(np.abs(shot - shots[0]).mean()), 0.02)

    def test_dissolve_holes_stay_on_the_skin(self):
        """Os furos andavam pela pele quando o personagem se mexia."""
        ob, _nt, _bsdf, _out = self.card()
        rig = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
        self.scene.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode='EDIT')
        bone = rig.data.edit_bones.new("Osso")
        bone.tail = (0, 0, 1)
        bpy.ops.object.mode_set(mode='OBJECT')
        ob.vertex_groups.new(name="Osso").add(range(4), 1.0, 'REPLACE')
        ob.modifiers.new("Rig", 'ARMATURE').object = rig
        fx.apply_texture_fx_preset(target_obj=ob, preset="DISSOLVE", easing="LINEAR")
        still = self.alpha(12)
        rig.pose.bones["Osso"].location.x = 1.3
        self.scene.camera.location.x = 1.3
        self.assertLess(float(np.abs(self.alpha(12) - still).mean()), 0.02)

    def test_a_driven_alpha_still_fades(self):
        """Com driver no Alpha, o fade não aparecia: o driver mandava no canal."""
        ob, _nt, bsdf, _out = self.card()
        bsdf.inputs["Alpha"].driver_add("default_value").driver.expression = "1.0"
        self.scene.frame_set(2)
        fx.apply_texture_fx_preset(target_obj=ob, preset="FADE_OUT")
        self.assertLess(self.alpha(24).mean(), 0.01)
        self.assertEqual(len(self.tree(ob).animation_data.drivers), 1)

    def test_a_linked_object_is_refused_before_anything_changes(self):
        ob, _nt, _bsdf, _out = self.card("Ligado")
        path = os.path.join(self.tmp, "lib.blend")
        bpy.data.libraries.write(path, {ob})
        bpy.data.objects.remove(ob)
        with bpy.data.libraries.load(path, link=True) as (_there, here):
            here.objects = ["Ligado"]
        self.scene.collection.objects.link(here.objects[0])
        before = set(bpy.data.materials)
        with self.assertRaisesRegex(fx.TextureFxNotApplicable, "Library Override"):
            fx.apply_texture_fx_preset(target_obj=here.objects[0], preset="FADE_OUT")
        self.assertEqual(set(bpy.data.materials), before)

    def test_scroll_needs_a_texture_that_shows(self):
        ob, nt, bsdf, _out = self.card()
        tex = nt.nodes.new("ShaderNodeTexNoise")
        with self.assertRaises(fx.TextureFxNotApplicable):
            fx.apply_texture_fx_preset(target_obj=ob, preset="SCROLL_LOOP")
        nt.links.new(tex.outputs[0], bsdf.inputs["Roughness"])
        self.assertEqual(len(fx.apply_texture_fx_preset(target_obj=ob, preset="SCROLL_LOOP")["materials"]), 1)

    def test_opacity_is_read_through_value_and_transparent(self):
        ob, nt, bsdf, _out = self.card("Valor")
        value = nt.nodes.new("ShaderNodeValue")
        nt.links.new(value.outputs[0], bsdf.inputs["Alpha"])
        animate(value.outputs[0], [(1, 1.0), (24, 0.0)])
        self.assertEqual([fx.analyze_opacity_animation(target_obj=ob)[k] for k in ("opacity_min", "opacity_max")], [0.0, 1.0])
        ob, nt, bsdf, out = self.card("Mistura")
        clear, mix = nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader")
        for a, b in ((bsdf.outputs[0], mix.inputs[1]), (clear.outputs[0], mix.inputs[2]), (mix.outputs[0], out.inputs[0])):
            nt.links.new(a, b)
        animate(mix.inputs[0], [(1, 0.0), (24, 1.0)])
        got = fx.analyze_opacity_animation(target_obj=ob)
        self.assertEqual((got["opacity"][0], got["opacity"][-1]), (1.0, 0.0))


class LoopTests(Bench):
    def close(self, ob, last: int = 24) -> dict:
        return apply_color_loop(bpy.context, ob, None, None, Issue(frame=1, frame_end=last, kind="cor_loop_aberto", bone="", score=1.0, detail=""))

    def test_closing_the_color_leaves_scroll_and_fade_alone(self):
        ob, nt, bsdf, _out = self.card()
        tex = nt.nodes.new("ShaderNodeTexNoise")
        nt.links.new(tex.outputs[0], bsdf.inputs["Roughness"])
        animate(bsdf.inputs["Base Color"], [(1, RED), (24, BLUE)])
        fx.apply_texture_fx_preset(target_obj=ob, preset="SCROLL_LOOP")
        fx.apply_texture_fx_preset(target_obj=ob, preset="FADE_OUT")
        self.assertEqual(self.close(ob)["modified_curves"], 2)
        nt = self.tree(ob)
        mapping = next(n for n in nt.nodes if n.type == 'MAPPING')
        bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
        ends = [round(self.curve(nt, sock).evaluate(24), 4) for sock in (mapping.inputs["Location"], bsdf.inputs["Alpha"], bsdf.inputs["Base Color"])]
        self.assertEqual(ends, [1.0, 0.0, 1.0])

    def test_nothing_open_makes_no_copy(self):
        ob, _nt, _bsdf, _out = self.card()
        fx.apply_texture_fx_preset(target_obj=ob, preset="PULSE_LOOP")
        before = self.tree(ob).animation_data.action
        self.assertEqual(fx.fix_opacity_loop(target_obj=ob)["cloned_actions"], [])
        self.assertEqual(self.tree(ob).animation_data.action, before)

    def test_the_loop_closes_at_its_end_and_keeps_the_rest(self):
        """O fade de 5 a 12 num ciclo de 48 era desfeito no 12; e a curva antes da janela mudava de desenho."""
        self.stage(48)
        ob, nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Alpha"], [(5, 1.0), (12, 0.0)], 'BEZIER')
        animate(bsdf.inputs["Roughness"], [(1, 0.0), (48, 0.0)])
        want = [self.curve(nt, bsdf.inputs["Alpha"]).evaluate(f) for f in range(1, 40)]
        fx.fix_opacity_loop(target_obj=ob)
        fc = self.curve(nt, bsdf.inputs["Alpha"])
        np.testing.assert_allclose([fc.evaluate(f) for f in range(1, 40)], want, atol=1e-4)
        self.assertAlmostEqual(fc.evaluate(48), 1.0, places=4)

    def test_a_key_between_frames_leaves_no_spike(self):
        ob, nt, bsdf, _out = self.card()
        animate(bsdf.inputs["Alpha"], [(1, 1.0), (20.5, 0.0), (24, 0.0)])
        fx.fix_opacity_loop(target_obj=ob)
        fc = self.curve(nt, bsdf.inputs["Alpha"])
        around = [fc.evaluate(f) for f in (20, 20.5, 21)]
        self.assertEqual(around, sorted(around))

    def test_hue_closes_by_the_short_way(self):
        """Matiz de 0,5 a 1,4: a mesma cor está em 1,5, a um passo, e não a uma volta para trás."""
        ob, nt, bsdf, _out = self.card()
        hue = nt.nodes.new("ShaderNodeHueSaturation")
        nt.links.new(hue.outputs[0], bsdf.inputs["Base Color"])
        animate(hue.inputs["Hue"], [(1, 0.5), (24, 1.4)])
        fx.fix_opacity_loop(target_obj=ob)
        values = [self.curve(nt, hue.inputs["Hue"]).evaluate(f) for f in range(1, 25)]
        self.assertEqual(values, sorted(values))
        self.assertAlmostEqual(values[-1], 1.5, places=4)


if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not unittest.main(argv=[sys.argv[0], *asked], exit=False, verbosity=2).result.wasSuccessful():
        sys.exit(1)
