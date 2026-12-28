"""Benchmark de performance do Motion Lens v1.0 (Cold Scan vs Incremental vs Cache Hit + Rasterização NumPy)."""
from __future__ import annotations

import os
import shutil
import sys
import tempfile
import time

import bpy

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

import motion_lens  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402


def main() -> int:
    motion_lens.register()
    tmp = tempfile.mkdtemp(prefix="ml_bench_")
    try:
        fixtures.reset_scene()
        bpy.context.scene.motion_lens_output_dir = tmp
        bpy.context.scene.frame_end = 120

        arm = fixtures.make_custom_alien_tail_rig()
        # Subdivide a malha do personagem para ~2.000 vértices para medir ganho real de _fast_mesh_min_z
        meshes = motion_lens._meshes_of(arm)
        if meshes:
            bpy.context.view_layer.objects.active = meshes[0]
            bpy.ops.object.mode_set(mode='EDIT')
            bpy.ops.mesh.subdivide(number_cuts=15)
            bpy.ops.object.mode_set(mode='OBJECT')
            bpy.context.view_layer.objects.active = arm

        rm = motion_lens.resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm, frame_start=1, frame_end=120)
        motion_lens.clear_sample_cache()

        t0 = time.perf_counter()
        r_cold = motion_lens.analyze_motion(use_cache=True)
        ms_cold = (time.perf_counter() - t0) * 1000.0

        t0 = time.perf_counter()
        r_hit = motion_lens.analyze_motion(use_cache=True)
        ms_hit = (time.perf_counter() - t0) * 1000.0

        fixtures.inject_pop(arm, rm.bone_for("LeftArm"), frame=60)
        t0 = time.perf_counter()
        r_inc = motion_lens.analyze_motion(use_cache=True)
        ms_inc = (time.perf_counter() - t0) * 1000.0

        t0 = time.perf_counter()
        motion_lens.render_graphs(analysis=r_inc)
        ms_graph = (time.perf_counter() - t0) * 1000.0

        print(
            f"BENCH_RESULTS (120 frames, mesh verts={len(meshes[0].data.vertices) if meshes else 0}):\n"
            f"  Cold Full Analysis : {ms_cold:.2f} ms ({r_cold.cache_stats['sampled_frames']} frames sampled)\n"
            f"  Incremental 1-Key  : {ms_inc:.2f} ms ({r_inc.cache_stats['sampled_frames']} frames sampled) -> {ms_cold / max(ms_inc, 0.01):.1f}x speedup\n"
            f"  Full Cache Hit     : {ms_hit:.2f} ms ({r_hit.cache_stats['sampled_frames']} frames sampled) -> {ms_cold / max(ms_hit, 0.01):.1f}x speedup\n"
            f"  NumPy Graphs PNG   : {ms_graph:.2f} ms"
        )
        return 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
        motion_lens.unregister()


if __name__ == "__main__":
    sys.exit(main())
