"""Export Option C ("Mosaico Radial") 3D fractured stone & mummy meshes as single-mesh GLBs for Godot 4.7.

Reuses the exact slicing blueprints verified in tools/art/toques_pedra_mumia_blender.py:
  - assets/art/stones/rock_radial.glb  (2 central crater chips + 7 outer radial wedges from stone_scale.obj)
  - assets/art/stones/mummy_radial.glb (intact eye hub + 6 outer radial wedges from stone_mummy.obj)

Active FLOAT_COLOR vertex attribute "Col" (exported via export_vertex_color='ACTIVE', matching seal.glb):
  R = dir_x * 0.5 + 0.5   (Godot X = Blender X; 0.5 = zero X offset)
  G = dir_y * 0.5 + 0.5   (Godot Y = Blender Z; 0.5 = zero Y offset)
  B = role / drop fraction:
        0.05 = permanent outer wedge, tilt +
        0.25 = permanent outer wedge, tilt -
        0.45 = stone crater chip 1 (drops at frac >= 0.45)
        0.72 = stone crater chip 2 (drops at frac >= 0.72)
        0.58 = mummy wedge mw_tl (drops at frac >= 0.58)
        0.78 = mummy wedge mw_br (drops at frac >= 0.78)
        0.96 = intact mummy eye hub (zero outward shift, keeps eyes crisp)
  A = 0.0 on original textured outer faces, 1.0 on freshly cut interior fracture faces.

Run headlessly (no GUI Blender needed):
  blender.exe --background --factory-startup --python tools/art/export_radial_stones.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STONE_DIR = os.path.join(REPO, "assets", "art", "stones")


def clear_all():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials):
        for b in list(coll):
            if b.users == 0:
                coll.remove(b)


def norm2(x, z):
    return Vector((x, 0.0, z)).normalized()


def import_proto(kind):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.wm.obj_import(filepath=os.path.join(STONE_DIR, f"stone_{kind}.obj"))
    ob = bpy.context.selected_objects[0]
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    me = ob.data
    bpy.data.objects.remove(ob, do_unlink=True)
    return me


def build_planes_c_stone():
    cx, cz = 0.03, -0.02
    n_w = 7
    angs = [i * (math.tau / n_w) + 0.22 for i in range(n_w)]
    pieces = []
    crater_r = 0.19
    oct_planes = []
    for k in range(6):
        a = k * (math.tau / 6.0) + 0.3
        n = norm2(math.cos(a), math.sin(a))
        oct_planes.append(((cx + n.x * crater_r, 0.0, cz + n.z * crater_r), n))
    split_cr = norm2(0.85, -0.52)
    pieces.append(("crater_1", oct_planes + [((cx, 0, cz), split_cr)], Vector((0.0, 0.0, 0.0)), 0.45))
    pieces.append(("crater_2", oct_planes + [((cx, 0, cz), -split_cr)], Vector((0.0, 0.0, 0.0)), 0.72))
    for i in range(n_w):
        a0 = angs[i]
        a1 = angs[(i + 1) % n_w]
        mid = a0 + ((a1 - a0) % math.tau) * 0.5
        n0 = norm2(-math.sin(a0), math.cos(a0))
        n1 = norm2(math.sin(a1), -math.cos(a1))
        nm = norm2(math.cos(mid), math.sin(mid))
        pls = [
            ((cx, 0, cz), -n0),
            ((cx, 0, cz), -n1),
            ((cx + nm.x * (crater_r - 0.02), 0, cz + nm.z * (crater_r - 0.02)), -nm),
        ]
        role = 0.05 if (i % 2 == 0) else 0.25
        pieces.append((f"w_{i}", pls, Vector((nm.x, 0.0, nm.z)), role))
    return pieces


def build_planes_c_mummy():
    ex_w, ez_h = 0.275, 0.140
    hub = [
        ((0, 0, ez_h), Vector((0, 0, 1))),
        ((0, 0, -ez_h + 0.015), Vector((0, 0, -1))),
        ((-ex_w, 0, 0), Vector((-1, 0, 0))),
        ((ex_w, 0, 0), Vector((1, 0, 0))),
    ]
    pieces = [("mhub", hub, Vector((0.0, 0.0, 0.0)), 0.96)]
    segs = [
        ("mw_tr", norm2(0.0, 1.0), norm2(0.92, 0.39), (0.0, 0.0, ez_h), norm2(0, -1), Vector((0.62, 0.0, 0.78)), 0.05),
        ("mw_tl", norm2(-0.92, 0.39), norm2(0.0, 1.0), (0.0, 0.0, ez_h), norm2(0, -1), Vector((-0.62, 0.0, 0.78)), 0.58),
        ("mw_l", norm2(-0.92, -0.39), norm2(-0.92, 0.39), (-ex_w, 0.0, 0.0), norm2(1, 0), Vector((-0.94, 0.0, 0.0)), 0.25),
        ("mw_bl", norm2(0.0, -1.0), norm2(-0.92, -0.39), (0.0, 0.0, -ez_h + 0.015), norm2(0, 1), Vector((-0.62, 0.0, -0.78)), 0.05),
        ("mw_br", norm2(0.92, -0.39), norm2(0.0, -1.0), (0.0, 0.0, -ez_h + 0.015), norm2(0, 1), Vector((0.62, 0.0, -0.78)), 0.78),
        ("mw_r", norm2(0.92, 0.39), norm2(0.92, -0.39), (ex_w, 0.0, 0.0), norm2(-1, 0), Vector((0.94, 0.0, 0.0)), 0.25),
    ]
    for nm, v_start, v_end, inner_pt, inner_rm, dvec, role in segs:
        mid = (v_start + v_end).normalized()
        n1 = norm2(-v_start.z, v_start.x)
        if mid.dot(n1) > 0.0:
            n1 = -n1
        n2 = norm2(-v_end.z, v_end.x)
        if mid.dot(n2) > 0.0:
            n2 = -n2
        pls = [((0, 0, 0), n1), ((0, 0, 0), n2), (inner_pt, inner_rm)]
        pieces.append((nm, pls, dvec.normalized(), role))
    return pieces


def slice_and_tag(base_me, planes, name, dvec, role, mat, flat_outer=False):
    me = base_me.copy()
    me.name = f"Mesh_{name}"
    bm = bmesh.new()
    bm.from_mesh(me)
    for f in bm.faces:
        f.material_index = 0
    for co, no in planes:
        old_faces = set(bm.faces)
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        res = bmesh.ops.bisect_plane(
            bm, geom=geom, dist=0.0002,
            plane_co=Vector(co), plane_no=Vector(no).normalized(),
            use_snap_center=False, clear_outer=True, clear_inner=False,
        )
        cut_edges = [g for g in res["geom_cut"] if isinstance(g, bmesh.types.BMEdge) and g.is_valid]
        if cut_edges:
            bmesh.ops.holes_fill(bm, edges=cut_edges, sides=0)
        for f in (set(bm.faces) - old_faces):
            f.material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        if f.material_index == 1 or flat_outer:
            f.smooth = False
    rim_edges = [e for e in bm.edges if len(e.link_faces) == 2 and
                 e.link_faces[0].material_index != e.link_faces[1].material_index]
    if rim_edges:
        bmesh.ops.split_edges(bm, edges=rim_edges)
    # Triangulate cleanly before writing loop colors so GLTF indices match 1:1
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    # Assign vertex color directly inside bmesh float color layer (preserved by to_mesh)
    bm.to_mesh(me)
    bm.free()

    if len(me.polygons) == 0:
        bpy.data.meshes.remove(me)
        return None

    me.materials.clear()
    me.materials.append(mat)
    # Tag per-corner FLOAT_COLOR attribute "Col"
    ca = me.color_attributes.get("Col")
    if ca is None:
        ca = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    r_col = max(0.0, min(1.0, dvec.x * 0.5 + 0.5))
    g_col = max(0.0, min(1.0, dvec.z * 0.5 + 0.5))   # Blender Z -> Godot Y!
    for poly in me.polygons:
        alpha = 1.0 if poly.material_index == 1 else 0.0
        for li in poly.loop_indices:
            ca.data[li].color = (r_col, g_col, role, alpha)
    try:
        me.color_attributes.active_color = ca
    except Exception:
        pass
    try:
        me.color_attributes.render_color_index = list(me.color_attributes).index(ca)
    except Exception:
        pass

    # Reset material index to 0 so all faces share the single GLB surface
    for poly in me.polygons:
        poly.material_index = 0

    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def export_kind(kind, blueprint, out_name, flat_outer=False):
    clear_all()
    mat = bpy.data.materials.new(f"Mat_{out_name}")
    mat.use_nodes = True
    base_me = import_proto(kind)
    objs = []
    for nm, pls, dvec, role in blueprint:
        ob = slice_and_tag(base_me, pls, nm, dvec, role, mat, flat_outer=flat_outer)
        if ob is not None:
            objs.append(ob)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = out_name
    joined.data.name = out_name
    while len(joined.data.materials) > 1:
        joined.data.materials.pop(index=len(joined.data.materials) - 1)
    # Keep active color attribute explicitly named "Col"
    ca = joined.data.color_attributes.get("Col")
    if ca is not None:
        joined.data.color_attributes.active_color = ca
        try:
            joined.data.color_attributes.render_color_index = list(joined.data.color_attributes).index(ca)
        except Exception:
            pass

    xs = [v.co.x for v in joined.data.vertices]
    ys = [v.co.y for v in joined.data.vertices]
    zs = [v.co.z for v in joined.data.vertices]
    tris = len(joined.data.polygons)
    out_path = os.path.join(STONE_DIR, f"{out_name}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path, export_format="GLB", use_selection=True, export_yup=True,
        export_apply=True, export_vertex_color="ACTIVE", export_vertex_color_name="Col",
        export_all_vertex_colors=False,
    )
    sz = os.path.getsize(out_path)
    print(f"EXPORTED {out_name}.glb | verts={len(joined.data.vertices)} tris={tris} bytes={sz} | "
          f"blender x=[{min(xs):.3f},{max(xs):.3f}] y=[{min(ys):.3f},{max(ys):.3f}] z=[{min(zs):.3f},{max(zs):.3f}]")


def main():
    export_kind("scale", build_planes_c_stone(), "rock_radial", flat_outer=True)
    export_kind("mummy", build_planes_c_mummy(), "mummy_radial", flat_outer=False)


if __name__ == "__main__":
    main()
