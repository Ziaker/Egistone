"""Testes do texture_fx em materiais complexos: compara pixels renderizados com o material original."""
from __future__ import annotations

import math
import os
import shutil
import sys
import tempfile

import bpy
import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import motion_lens  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402
from motion_lens_parts.texture_fx import TextureFxNotApplicable  # noqa: E402

F0, F1, RES = 1, 25, 48
RED, BLUE, GREEN = (.8, .1, .1, 1), (.1, .1, .8, 1), (.1, .8, .1, 1)
TMP = tempfile.mkdtemp(prefix="ml_texfx_")


# ------------------------------------------------------------------ cena e render

def _scene(build):
    fixtures.reset_scene()
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = F0, F1
    r = sc.render
    r.resolution_x = r.resolution_y = RES
    r.resolution_percentage = 100
    r.film_transparent = True
    r.image_settings.file_format = 'PNG'
    r.image_settings.color_mode = 'RGBA'
    sc.view_settings.view_transform = 'Standard'
    sc.world = bpy.data.worlds.new("W")
    ob = _plane("Alvo")
    sun = bpy.data.objects.new("L", bpy.data.lights.new("L", 'SUN'))
    sun.data.energy = 3
    sun.rotation_euler = (math.pi / 2, 0, 0)
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 2
    cam.location = (0, -4, 0)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    build(ob)
    return ob


def _plane(name):
    bpy.ops.mesh.primitive_plane_add(size=2, rotation=(math.pi / 2, 0, 0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def _shot(frame):
    sc = bpy.context.scene
    sc.frame_set(frame)
    sc.render.filepath = os.path.join(TMP, "shot.png")
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(sc.render.filepath, check_existing=False)
    im.colorspace_settings.name = 'Non-Color'
    px = np.array(im.pixels[:]).reshape(RES, RES, 4)
    bpy.data.images.remove(im)
    px[..., :3] *= px[..., 3:4]  # cor de pixel transparente nao conta
    return px


def _diff(a, b):
    return float(np.abs(a - b).max(axis=2).mean())


# ------------------------------------------------------------------ materiais

def _mat(ob, name="M", color=RED):
    m = bpy.data.materials.new(name)
    ob.data.materials.append(m)
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs["Base Color"].default_value = color
    return m, nt, b, next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')


def simple(ob):
    _mat(ob)


def emission(ob):
    _m, nt, b, o = _mat(ob)
    nt.nodes.remove(b)
    e = nt.nodes.new("ShaderNodeEmission")
    e.inputs["Color"].default_value = RED
    nt.links.new(e.outputs[0], o.inputs["Surface"])


def _mix(ob, other, sock):
    _m, nt, b, o = _mat(ob)
    s = nt.nodes.new(other)
    s.inputs[sock].default_value = BLUE
    x = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(b.outputs[0], x.inputs[1])
    nt.links.new(s.outputs[0], x.inputs[2])
    nt.links.new(x.outputs[0], o.inputs["Surface"])


def mix_principled(ob):
    _mix(ob, "ShaderNodeBsdfPrincipled", "Base Color")


def mix_emission(ob):
    _mix(ob, "ShaderNodeEmission", "Color")


def image_cutout(ob):
    _m, nt, b, _o = _mat(ob)
    n = 32
    px = np.zeros((n, n, 4), np.float32)
    px[..., 0] = np.linspace(0, 1, n)[None]
    px[..., 1] = np.linspace(0, 1, n)[:, None]
    px[:, :n // 2, 3] = 1
    im = bpy.data.images.new("T", n, n, alpha=True)
    im.pixels = px.ravel()
    im.pack()
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = im
    uv = nt.nodes.new("ShaderNodeUVMap")
    nt.links.new(uv.outputs[0], t.inputs["Vector"])
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])


def noise_color(ob):
    _m, nt, b, _o = _mat(ob)
    t = nt.nodes.new("ShaderNodeTexNoise")
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])


def two_slots(ob):
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.subdivide()
    bpy.ops.object.mode_set(mode='OBJECT')
    _mat(ob, "M1", RED)
    _mat(ob, "M2", GREEN)
    for i, p in enumerate(ob.data.polygons):
        p.material_index = i % 2


def half_alpha(ob):
    m, _nt, b, _o = _mat(ob)
    b.inputs["Alpha"].default_value = 0.5
    m.surface_render_method = 'BLENDED'  # sem o pontilhado do DITHERED, que mascararia a comparacao


# ------------------------------------------------------------------ testes

def _apply(ob, preset, **kw):
    return motion_lens.apply_texture_fx_preset(target_obj=ob, preset=preset, frame_start=F0, frame_end=F1, **kw)


def test_pixels():
    """No inicio do fade/dissolve o material e identico ao original; no fim some por inteiro."""
    for build in (simple, emission, mix_principled, mix_emission, image_cutout, two_slots, half_alpha):
        ob = _scene(build)
        base = _shot(F0)
        assert base[..., 3].mean() > 0.2, build.__name__
        for preset in ("FADE_OUT", "DISSOLVE"):
            ob = _scene(build)
            _apply(ob, preset)
            d0, a1 = _diff(_shot(F0), base), float(_shot(F1)[..., 3].mean())
            assert d0 < 0.01, f"{build.__name__}/{preset}: inicio difere do original ({d0:.4f})"
            assert a1 < 0.005, f"{build.__name__}/{preset}: sobra opacidade no fim ({a1:.4f})"
        print(f"  pixels {build.__name__}: OK")


def test_front_surface_only():
    """No meio do fade, uma face atras de outra na mesma malha nao pode aparecer."""
    def layered(ob):
        me = bpy.data.meshes.new("Camadas")
        # A face vermelha (y=-0.5) cobre a verde (y=+0.5); a verde vem depois na malha
        verts = [(x, y, z) for y in (-0.5, 0.5) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        me.from_pydata(verts, [], [(0, 1, 2, 3), (4, 5, 6, 7)])
        ob.matrix_world.identity()
        ob.data = me
        _m, nt, _b, o = _mat(ob)
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.interpolation = 'CONSTANT'
        ramp.color_ramp.elements[0].color = (1, 0, 0, 1)
        ramp.color_ramp.elements[1].position = 0.25
        ramp.color_ramp.elements[1].color = (0, 1, 0, 1)
        emit = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(geo.outputs["Position"], sep.inputs[0])
        nt.links.new(sep.outputs["Y"], ramp.inputs[0])
        nt.links.new(ramp.outputs["Color"], emit.inputs["Color"])
        nt.links.new(emit.outputs[0], o.inputs["Surface"])

    for preset in ("FADE_OUT", "DISSOLVE", "PULSE_LOOP"):
        ob = _scene(layered)
        _apply(ob, preset)
        px = _shot((F0 + F1) // 2 if preset != "PULSE_LOOP" else (F0 + F1) // 4)
        assert px[..., 0].mean() > 0.1, f"{preset}: a face da frente sumiu"
        assert px[..., 1].max() < 0.02, f"{preset}: a face de tras aparece ({px[..., 1].max():.3f})"


def test_dissolve_pacing():
    """O dissolve segue a curva escolhida e ocupa o intervalo inteiro, nos pixels e na analise."""
    curves = {"LINEAR": lambda t: 1 - t, "SMOOTH": lambda t: 1 - t * t * (3 - 2 * t), "EXPO": lambda t: 2 ** (-10 * t)}
    for easing, visible in curves.items():
        ob = _scene(simple)
        # Ruido fino: a amostra do plano representa a distribuicao inteira
        _apply(ob, "DISSOLVE", easing=easing, noise_scale=12.0)
        op = motion_lens.analyze_opacity_animation(target_obj=ob)["opacity"]
        for f in (4, 7, 13, 19, 22):
            want = visible((f - F0) / (F1 - F0))
            got = float(_shot(f)[..., 3].mean())
            assert abs(got - want) < 0.06, f"{easing} f{f}: visivel {got:.3f}, esperado {want:.3f}"
            assert abs(op[f - F0] - want) < 0.02, f"{easing} f{f}: analise {op[f - F0]:.3f}, esperado {want:.3f}"


def test_scroll_pixels():
    ob = _scene(image_cutout)
    base = _shot(F0)
    method = ob.material_slots[0].material.surface_render_method
    res = _apply(ob, "SCROLL_LOOP")
    assert res["loop_closed"] is True and not res["warnings"], res["warnings"]
    assert ob.material_slots[0].material.surface_render_method == method
    assert _diff(_shot(F0), base) < 0.01, "scroll mudou a textura no primeiro quadro"
    assert _diff(_shot((F0 + F1) // 2), base) > 0.2, "scroll nao moveu a textura"
    assert _diff(_shot(F1), base) < 0.01, "scroll de imagem nao fechou o loop"

    ob = _scene(noise_color)
    base = _shot(F0)
    res = _apply(ob, "SCROLL_LOOP")
    assert res["loop_closed"] is False and any("loop" in w for w in res["warnings"])
    assert _diff(_shot(F0), base) < 0.01, "scroll procedural mudou a coordenada original"
    assert _diff(_shot(F1), base) > 0.01


def test_scroll_not_applicable():
    for build in (simple, emission):
        ob = _scene(build)
        mat, n_mats = ob.material_slots[0].material, len(bpy.data.materials)
        n_nodes = len(mat.node_tree.nodes)
        try:
            _apply(ob, "SCROLL_LOOP")
        except TextureFxNotApplicable:
            pass
        else:
            raise AssertionError("scroll sem textura deveria avisar e nao aplicar")
        assert ob.material_slots[0].material == mat and len(bpy.data.materials) == n_mats
        assert len(mat.node_tree.nodes) == n_nodes and mat.node_tree.animation_data is None
        # O operador avisa, sem erro
        bpy.context.view_layer.objects.active = ob
        bpy.context.scene.motion_lens_texfx_preset = "SCROLL_LOOP"
        assert bpy.ops.motionlens.apply_texture_fx() == {'CANCELLED'}


def test_source_action_untouched():
    """Material com cor animada: a copia ganha Action propria e a original nao recebe curvas."""
    ob = _scene(simple)
    src = ob.material_slots[0].material
    b = next(n for n in src.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    for f, c in ((F0, RED), (F1, BLUE)):
        b.inputs["Base Color"].default_value = c
        b.inputs["Base Color"].keyframe_insert("default_value", frame=f)
    act = src.node_tree.animation_data.action

    def snap(a):
        return sorted((fc.data_path, fc.array_index, k.co.x, k.co.y, k.interpolation)
                      for fc in iter_action_fcurves(a) for k in fc.keyframe_points)
    before = snap(act)
    _apply(ob, "FADE_OUT", easing="LINEAR")
    new_act = ob.material_slots[0].material.node_tree.animation_data.action
    assert new_act != act and snap(act) == before, "Action do material original foi alterada"
    assert set(before) <= set(snap(new_act)), "a curva de cor mudou na copia"


def test_targets():
    """Armature com duas malhas e material compartilhado; objeto de fora com a mesma malha fica intacto."""
    a = _scene(simple)
    shared = a.material_slots[0].material
    b = _plane("Arma")
    b.data.materials.append(shared)
    _mat(b, "Extra", GREEN)
    outside = bpy.data.objects.new("Fora", b.data)
    bpy.context.scene.collection.objects.link(outside)
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    a.parent = b.parent = arm
    res = _apply(arm, "FADE_OUT")
    assert len(res["materials"]) == 3
    assert a.material_slots[0].material == b.material_slots[0].material != shared
    assert [s.material.name for s in outside.material_slots] == [shared.name, "Extra"]
    op = motion_lens.analyze_opacity_animation(target_obj=arm)
    assert len(op["materials"]) == 2 and all(m["loop_delta_alpha"] > 0.99 for m in op["materials"])
    fix = motion_lens.fix_opacity_loop(target_obj=arm)
    assert len(fix["cloned_actions"]) == 2
    assert all(m["loop_delta_alpha"] < 0.02 for m in motion_lens.analyze_opacity_animation(target_obj=arm)["materials"])


def test_reapply_and_combine():
    """Reaplicar nao empilha nos; fade e dissolve juntos se multiplicam; scroll fica fora do fechar loop."""
    for build in (half_alpha, emission, image_cutout):
        ob = _scene(build)
        _apply(ob, "FADE_OUT")
        n = len(ob.material_slots[0].material.node_tree.nodes)
        _apply(ob, "PULSE_LOOP")
        _apply(ob, "FADE_IN")
        nt = ob.material_slots[0].material.node_tree
        assert len(nt.nodes) == n, f"{build.__name__}: nos empilhados"
        op = motion_lens.analyze_opacity_animation(target_obj=ob)
        assert op["opacity"][0] < 0.01 and op["opacity"] == sorted(op["opacity"]), "sobraram chaves do pulso"
        peak = 0.5 if build is half_alpha else 1.0
        assert abs(op["opacity"][-1] - peak) < 0.01

    ob = _scene(simple)
    _apply(ob, "FADE_OUT", min_alpha=0.5)
    _apply(ob, "DISSOLVE", min_alpha=0.5)
    n = len(ob.material_slots[0].material.node_tree.nodes)
    _apply(ob, "DISSOLVE", min_alpha=0.5, noise_scale=20.0)
    assert len(ob.material_slots[0].material.node_tree.nodes) == n, "dissolve empilhado"
    op = motion_lens.analyze_opacity_animation(target_obj=ob)
    assert op["source_mode"] == "dissolve_map_range"
    assert abs(op["opacity"][0] - 1.0) < 0.01 and abs(op["opacity"][-1] - 0.25) < 0.01, op["opacity"]

    ob = _scene(image_cutout)
    _apply(ob, "SCROLL_LOOP")
    n = len(ob.material_slots[0].material.node_tree.nodes)
    _apply(ob, "SCROLL_LOOP")
    assert len(ob.material_slots[0].material.node_tree.nodes) == n, "mapping empilhado"
    assert motion_lens.fix_opacity_loop(target_obj=ob)["cloned_actions"] == []


TESTS = (test_scroll_not_applicable, test_source_action_untouched, test_targets, test_reapply_and_combine,
         test_front_surface_only, test_dissolve_pacing, test_scroll_pixels, test_pixels)


def main() -> int:
    motion_lens.register()
    try:
        for test in TESTS:
            test()
            print(f"{test.__name__}: OK")
        print("TEXTURE_FX_MATERIALS_TESTS: ALL PASSED")
        return 0
    finally:
        shutil.rmtree(TMP, ignore_errors=True)
        try:
            motion_lens.unregister()
        except Exception:
            pass


if __name__ == "__main__":
    sys.exit(main())
