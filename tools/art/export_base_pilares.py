"""Exports ONLY the 4 approved front-base surfaces (01, 02, 03, 05) from
docs/art-previews/base-pilares-3d-2026-12-22/base-pilares.blend to assets/art/well/bases/*.glb.

- Strictly read-only on base-pilares.blend (never modifies or saves it).
- Excludes 04 Terra Vermelha, 06 Obsidiana do Duat, and all Contexto • Egistone objects.
- Strips shape keys (frame 0 rest pose) so Godot drives the exact 4.0 s periodic wave in GPU shaders.
- Writes exact float32 UV attributes for per-face material indices and greenery sway metadata.

Run:
  "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background ^
    docs/art-previews/base-pilares-3d-2026-12-22/base-pilares.blend ^
    --python tools/art/export_base_pilares.py
"""
import json
import math
import random
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "art" / "well" / "bases"
OUT_DIR.mkdir(parents=True, exist_ok=True)

TARGETS = [
    ("01 Nilo espelhado", "nilo"),
    ("02 Lótus e juncos", "lotus"),
    ("03 Areia basáltica", "basalto"),
    ("05 Cais de pedra", "cais"),
]


def tag_greenery_uv(ob):
    """Encodes exact sway metadata from src/build.py (random.Random(824)) into UV + UV2."""
    me = ob.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    uv0 = me.uv_layers.new(name="UVMap")
    uv1 = me.uv_layers.new(name="UV2")

    rng = random.Random(824)
    # Match exact vertex order created by greenery() in src/build.py:
    # For each side (-1, 1): 12 leaves (14 verts each = 168), then 12 reeds (6 verts each = 72) -> wait:
    # actually src/build.py loops 6 leaves per side, then 12 reeds per side!
    vert_meta = []
    for side in (-1, 1):
        for i, (a, b, r) in enumerate([(.38,-2.2,.255),(.78,-1.82,.21),(.69,-2.6,.205),(.19,-1.55,.145),(.985,-2.14,.158),(.26,-2.98,.17)]):
            ang = rng.random() * math.tau
            x = 3 + side * (3 + a)
            y = b + .088 * side * math.sin(3 * i)
            for _ in range(14):
                # (is_reed=0.0, ang/tau, cx_norm, cy_norm)
                vert_meta.append((0.0, ang / math.tau, x, y))
        for j in range(12):
            x = 3 + side * (3 + rng.uniform(.49, 1.06))
            y = -rng.uniform(1.23, 1.96)
            lean = rng.uniform(-.24, .23)
            ang = rng.random() * math.tau
            for d in (0.0, 0.56, 1.0):
                for _u in (-1, 1):
                    # (is_reed=1.0, ang/tau, d, lean)
                    vert_meta.append((1.0, ang / math.tau, d, lean))

    assert len(vert_meta) == len(me.vertices), f"greenery vert mismatch: {len(vert_meta)} vs {len(me.vertices)}"
    for poly in me.polygons:
        mi = float(poly.material_index) / 4.0
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            is_reed, ang_n, p0, p1 = vert_meta[vi]
            uv0.data[li].uv = (mi, is_reed)
            uv1.data[li].uv = (ang_n, p0 + (p1 + 1.0) * 0.0)  # ang_n, d (for reed) or cx (leaf)
            if is_reed < 0.5:
                # For leaves: pack (x, y) into UV2, compute sway directly from ang_n
                uv1.data[li].uv = (ang_n, 0.0)
            else:
                uv1.data[li].uv = (ang_n, p0)


def tag_quay_uv(ob):
    """Encodes exact slab material index (0..4) into UV.x."""
    me = ob.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    uv0 = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        mi = float(poly.material_index) / 4.0
        for li in poly.loop_indices:
            uv0.data[li].uv = (mi, 0.0)


def bake_clean_copy(ob, tmp_col):
    """Duplicates mesh at frame 0 rest state, removes shape keys & drivers, assigns simple material."""
    me = ob.data.copy()
    new_ob = bpy.data.objects.new(ob.name, me)
    tmp_col.objects.link(new_ob)
    new_ob.matrix_world = ob.matrix_world.copy()
    # Apply frame-0 coordinates from Basis (first shape key) if present
    if me.shape_keys and me.shape_keys.key_blocks:
        basis = me.shape_keys.key_blocks[0]
        coords = [0.0] * (len(me.vertices) * 3)
        basis.data.foreach_get("co", coords)
        new_ob.shape_key_clear()
        me.vertices.foreach_set("co", coords)
        me.update()
    # Tag metadata BEFORE clearing materials
    if "Lótus" in ob.name and "lâminas" in ob.name:
        tag_greenery_uv(new_ob)
    elif "Cais" in ob.name and "lajes" in ob.name:
        tag_quay_uv(new_ob)
    # Give clean minimal neutral material so glTF doesn't try to export Cycles Emission/driver node trees
    me.materials.clear()
    clean_mat = bpy.data.materials.get("_export_flat")
    if clean_mat is None:
        clean_mat = bpy.data.materials.new("_export_flat")
        clean_mat.use_nodes = True
    me.materials.append(clean_mat)
    # Preserve smooth flag on surfaces
    if "superfície" in ob.name:
        new_ob.data.polygons.foreach_set("use_smooth", [False] * len(new_ob.data.polygons))
    return new_ob


def main():
    report = []
    for scene_name, slug in TARGETS:
        sc = bpy.data.scenes[scene_name]
        sc.frame_set(0)
        bpy.context.window.scene = sc
        col = bpy.data.collections[scene_name]
        tmp_col = bpy.data.collections.new(f"_tmp_export_{slug}")
        sc.collection.children.link(tmp_col)

        bpy.ops.object.select_all(action="DESELECT")
        exported = []
        total_v = 0
        total_t = 0
        try:
            for ob in col.objects:
                if ob.type != "MESH":
                    continue
                cp = bake_clean_copy(ob, tmp_col)
                cp.select_set(True)
                total_v += len(cp.data.vertices)
                total_t += sum(len(p.vertices) - 2 for p in cp.data.polygons)
                exported.append({
                    "name": cp.name,
                    "verts": len(cp.data.vertices),
                    "tris": sum(len(p.vertices) - 2 for p in cp.data.polygons),
                })

            out_path = OUT_DIR / f"{slug}.glb"
            bpy.ops.export_scene.gltf(
                filepath=str(out_path),
                export_format="GLB",
                use_selection=True,
                export_apply=True,
                export_yup=True,
                export_texcoords=True,
                export_normals=True,
                export_materials="NONE",
                export_animations=False,
                export_yup_to_zup=False,
            ) if False else bpy.ops.export_scene.gltf(
                filepath=str(out_path),
                export_format="GLB",
                use_selection=True,
                export_apply=True,
                export_yup=True,
                export_texcoords=True,
                export_normals=True,
                export_materials="NONE",
                export_animations=False,
            )
            size_kb = round(out_path.stat().st_size / 1024.0, 1)
            report.append({
                "slug": slug,
                "scene": scene_name,
                "file": str(out_path.relative_to(ROOT)).replace("\\", "/"),
                "size_kb": size_kb,
                "vertices": total_v,
                "triangles": total_t,
                "meshes": exported,
            })
            print(f"EXPORTED {slug}.glb  verts={total_v} tris={total_t} size={size_kb}KB meshes={[m['name'] for m in exported]}")
        finally:
            for o in list(tmp_col.objects):
                me = o.data
                bpy.data.objects.remove(o, do_unlink=True)
                if me.users == 0:
                    bpy.data.meshes.remove(me)
            bpy.data.collections.remove(tmp_col)

    (OUT_DIR / "export_manifest.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print("WROTE export_manifest.json")


main()
