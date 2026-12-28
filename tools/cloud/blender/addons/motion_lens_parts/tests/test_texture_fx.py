"""Testes automatizados do módulo texture_fx (efeitos de textura e opacidade Alpha não destrutivos)."""
from __future__ import annotations

import os
import sys

import bpy

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import motion_lens  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402


def _make_cube_with_mat(name: str = "FxCube"):
    fixtures.reset_scene()
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, 25
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    ob = bpy.context.active_object
    ob.name = name
    mat = bpy.data.materials.new(name + "_BaseMat")
    bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = (0.2, 0.5, 0.9, 1.0)
    ob.data.materials.append(mat)
    return ob, mat


def main() -> int:
    motion_lens.register()
    try:
        # 1. FADE_OUT não destrutivo + análise de opacidade + detecção de loop aberto + fix_opacity_loop
        ob, src_mat = _make_cube_with_mat()
        res_out = motion_lens.apply_texture_fx_preset(
            target_obj=ob, preset="FADE_OUT", frame_start=1, frame_end=25, min_alpha=0.1, max_alpha=1.0, easing="SMOOTH"
        )
        assert res_out["result_material"] != src_mat.name
        assert ob.material_slots[0].material.name == res_out["result_material"]
        assert src_mat.node_tree.animation_data is None, "Material original nao pode ser mutado"

        op_out = motion_lens.analyze_opacity_animation(target_obj=ob)
        assert op_out["has_opacity_data"] and op_out["has_alpha_animation"]
        assert abs(op_out["opacity"][0] - 1.0) < 1e-2
        assert abs(op_out["opacity"][-1] - 0.1) < 1e-2
        assert any(i["kind"] == "alpha_loop_aberto" for i in op_out["issues"])

        fix_res = motion_lens.fix_opacity_loop(target_obj=ob, blend_frames=6)
        assert fix_res["modified_curves"] >= 1
        op_closed = motion_lens.analyze_opacity_animation(target_obj=ob)
        assert op_closed["loop_delta_alpha"] < 0.02, f"Loop ainda aberto: {op_closed['loop_delta_alpha']}"
        print("1_FADE_OUT_AND_LOOP_FIX: OK")

        # 2. FADE_IN
        ob, _ = _make_cube_with_mat("FadeInCube")
        motion_lens.apply_texture_fx_preset(target_obj=ob, preset="FADE_IN", frame_start=1, frame_end=25, min_alpha=0.0, max_alpha=1.0)
        op_in = motion_lens.analyze_opacity_animation(target_obj=ob)
        assert op_in["opacity"][0] < 0.02 and op_in["opacity"][-1] > 0.98
        print("2_FADE_IN: OK")

        # 3. PULSE_LOOP (loop fechado natural)
        ob, _ = _make_cube_with_mat("PulseCube")
        motion_lens.apply_texture_fx_preset(target_obj=ob, preset="PULSE_LOOP", frame_start=1, frame_end=25, min_alpha=0.2, max_alpha=0.9)
        op_pulse = motion_lens.analyze_opacity_animation(target_obj=ob)
        assert op_pulse["has_alpha_animation"] and op_pulse["loop_delta_alpha"] < 0.02
        print("3_PULSE_LOOP: OK")

        # 4. DISSOLVE orgânico (Noise + Map Range)
        ob, _ = _make_cube_with_mat("DissolveCube")
        res_dis = motion_lens.apply_texture_fx_preset(target_obj=ob, preset="DISSOLVE", frame_start=1, frame_end=25, noise_scale=8.0)
        op_dis = motion_lens.analyze_opacity_animation(target_obj=ob)
        assert op_dis["source_mode"] == "dissolve_map_range" and op_dis["has_alpha_animation"]
        print("4_DISSOLVE: OK", res_dis["surface_render_method"])

        # 5. SCROLL_LOOP
        ob, mat = _make_cube_with_mat("ScrollCube")
        bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        tex = mat.node_tree.nodes.new("ShaderNodeTexNoise")
        mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        res_scr = motion_lens.apply_texture_fx_preset(target_obj=ob, preset="SCROLL_LOOP", frame_start=1, frame_end=25)
        assert res_scr["action"] != ""
        print("5_SCROLL_LOOP: OK")

        # 6. Detecção de alpha_pop
        ob, mat = _make_cube_with_mat("PopAlphaCube")
        bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        for f, a in ((1, 1.0), (10, 1.0), (11, 0.1), (25, 0.1)):
            bsdf.inputs["Alpha"].default_value = a
            bsdf.inputs["Alpha"].keyframe_insert("default_value", frame=f)
        op_pop = motion_lens.analyze_opacity_animation(target_obj=ob)
        assert any(i["kind"] == "alpha_pop" for i in op_pop["issues"]), f"Esperado alpha_pop: {op_pop['issues']}"
        print("6_ALPHA_POP: OK")

        # 7. Operadores registrados
        assert hasattr(bpy.ops.motionlens, "apply_texture_fx")
        assert hasattr(bpy.ops.motionlens, "analyze_opacity")
        assert hasattr(bpy.ops.motionlens, "fix_opacity_loop")
        print("7_OPERATORS: OK")
        print("TEXTURE_FX_TESTS: ALL PASSED")
        return 0
    finally:
        try:
            motion_lens.unregister()
        except Exception:
            pass


if __name__ == "__main__":
    sys.exit(main())
