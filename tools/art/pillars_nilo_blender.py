"""Builds the three pillar options (tools/art/pillars_nilo_spec.py) in Blender, three levels of detail each, and
exports assets/art/pillars/<option>_<lod>.glb with two meshes: pillar_left and pillar_right (mirrored about x = 3).
Run inside Blender (MCP): exec(open(r"<this file>").read())
"""
import math
import os
import sys

import bmesh
import bpy

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in dir() else None
HERE = HERE or r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\tools\art"
sys.path.insert(0, HERE)
import importlib  # noqa: E402

import pillars_nilo_spec as S  # noqa: E402

importlib.reload(S)
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "assets", "art", "pillars")


def build(opt, lod, side):
    spec, rf, zf, _ = S.OPTIONS[opt]
    n, _ = S.segments_for(opt, lod)
    zs = sorted(set(round(z, 4) for z in zf(lod)))
    zs = [z for z in zs if spec["z0"] <= z <= spec["z1"]]
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings = []
    for z in zs:
        ring = []
        for j in range(n + 1):
            phi = -math.pi + math.tau * j / n
            r = rf(phi % math.tau if False else phi, z, lod)
            x = S.CX + r * math.sin(phi)
            y = S.CY - r * math.cos(phi)
            if side == "right":
                x = 2 * S.MIRROR_X - x
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)
    # the seam column shares positions: weld it after the UVs are set
    vt = lambda z: (z - spec["z0"]) / (spec["z1"] - spec["z0"])
    for i in range(len(rings) - 1):
        for j in range(n):
            q = [rings[i][j], rings[i][j + 1], rings[i + 1][j + 1], rings[i + 1][j]]
            if side == "right":
                q.reverse()
            f = bm.faces.new(q)
            for loop in f.loops:
                ii = 0 if loop.vert in (rings[i][j], rings[i][j + 1]) else 1
                jj = j if loop.vert in (rings[i][j], rings[i + 1][j]) else j + 1
                loop[uv].uv = (jj / n, vt(zs[i + ii]))
    for ring, top in ((rings[0], False), (rings[-1], True)):
        vs = ring[:n]
        if top != (side == "right"):
            pass
        cap = list(reversed(vs)) if (not top) != (side == "right") else vs
        f = bm.faces.new(cap)
        for loop in f.loops:
            loop[uv].uv = (0.5, vt(zs[-1] if top else zs[0]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    me = bpy.data.meshes.new(f"pillar_{side}")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(f"pillar_{side}", me)
    bpy.context.scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    ob.select_set(False)
    return ob


def material(opt):
    name = f"pillar_{opt}"
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    tex = next((nd for nd in nt.nodes if nd.type == "TEX_IMAGE"), None) or nt.nodes.new("ShaderNodeTexImage")
    path = os.path.join(OUT, f"{opt}_albedo.png")
    img = bpy.data.images.load(path, check_existing=True)
    img.reload()
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.32 if opt == "djed" else 0.9
    return m


def clear():
    for ob in list(bpy.data.objects):
        if ob.name.startswith("pillar_"):
            bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)


def export(opt, lod, preview_only=False):
    clear()
    obs = [build(opt, lod, s) for s in ("left", "right")]
    m = material(opt)
    for ob in obs:
        ob.data.materials.append(m)
    tri = sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob in obs) // 2
    if not preview_only:
        os.makedirs(OUT, exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        for ob in obs:
            ob.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"{opt}_{lod}.glb"), use_selection=True,
                                  export_format="GLB", export_materials="NONE", export_yup=True,
                                  export_normals=True, export_texcoords=True, export_apply=True)
    return obs, tri


if __name__ == "__main__":
    for o in S.OPTIONS:
        for l in S.LODS:
            _, t = export(o, l)
            print(o, l, "tris per pillar", t)
