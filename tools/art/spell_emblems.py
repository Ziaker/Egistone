"""Ra's four spell emblems as 3D sculptures, set into the left pillar of the well (creator, 2026-12-16).
Face in the XY plane, relief towards +Z while building; rotated at the end so glTF +Z faces the camera.
  blender -b --factory-startup -P tools/art/spell_emblems.py -- export <out_dir>
  blender -b --factory-startup -P tools/art/spell_emblems.py -- preview <out.png>
Each emblem is about 0.9 units wide and under 4,000 triangles.
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

GOLD, LAPIS, TURQ, CREAM, DARK = "#d89830", "#2048b0", "#20a8a0", "#f0e8e8", "#1a1310"


def lin(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c] + [1.0]


_mats = {}


def mat(hexcol, metal=0.0, rough=0.5):
    key = (hexcol, metal, rough)
    if key not in _mats:
        m = bpy.data.materials.new("m_" + hexcol.lstrip("#") + "_%d" % int(metal * 10))
        m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = lin(hexcol)
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        _mats[key] = m
    return _mats[key]


def finish(ob, m, bevel=0.012, smooth=True):
    ob.data.materials.append(m)
    if bevel > 0:
        bv = ob.modifiers.new("bv", "BEVEL")
        bv.width = bevel
        bv.segments = 2
        bv.limit_method = "ANGLE"
    if smooth:
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.shade_smooth()
    return ob


def sphere(loc, scale, m, seg=20, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, location=loc)
    ob = bpy.context.active_object
    ob.scale = scale
    return finish(ob, m, 0)


def box(loc, size, m, rot=(0, 0, 0), bevel=0.01):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    ob = bpy.context.active_object
    ob.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    ob.rotation_euler = rot
    bpy.ops.object.transform_apply(scale=True)
    return finish(ob, m, bevel, smooth=False)


def bar(p0, p1, w, d, m, z=0.06):
    """A flat bar between two points of the face plane (w wide, d deep)."""
    p0, p1 = Vector(p0), Vector(p1)
    mid = (p0 + p1) / 2
    ang = math.atan2(p1.y - p0.y, p1.x - p0.x)
    return box((mid.x, mid.y, z), ((p1 - p0).length, w, d), m, rot=(0, 0, ang), bevel=min(w, d) * 0.3)


def torus(loc, major, minor, m, rot=(0, 0, 0), mseg=40, nseg=12):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=mseg, minor_segments=nseg,
                                     location=loc, rotation=rot)
    return finish(bpy.context.active_object, m, 0)


def cone(loc, r1, r0, depth, m, verts=4, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r0, depth=depth, location=loc, rotation=rot)
    return finish(bpy.context.active_object, m, 0.008, smooth=False)


def slab(points, depth, m, z0=0.0, bevel=0.02):
    """A flat polygon (face plane XY) extruded towards +Z with a bevelled edge: raised relief."""
    me = bpy.data.meshes.new("slab")
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, z0)) for x, y in points]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    vz = [v for v in r["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, 0, depth), verts=vz)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("slab", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    return finish(ob, m, bevel, smooth=False)


def tube(points, radius, m, z=0.06, res=6):
    cu = bpy.data.curves.new("c", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 2
    cu.resolution_u = res
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for i, p in enumerate(points):
        sp.points[i].co = (p[0], p[1], z, 1.0)
    ob = bpy.data.objects.new("tube", cu)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.active_object
    ob.data.materials.append(m)
    bpy.ops.object.shade_smooth()
    return ob


# ------------------------------------------------------------------------------------------------ emblems
def scarab():
    g, t, c = mat(GOLD, 0.6, 0.35), mat(TURQ, 0.1, 0.45), mat(DARK, 0.0, 0.6)
    sphere((0, -0.06, 0.07), (0.27, 0.34, 0.13), t)                          # wing cases
    box((0, -0.07, 0.2), (0.02, 0.55, 0.03), c, bevel=0.004)                  # centre seam
    sphere((0, 0.24, 0.09), (0.19, 0.11, 0.10), g)                            # pronotum
    sphere((0, 0.37, 0.08), (0.11, 0.07, 0.08), g)                            # head
    for sx in (-1, 1):
        bar((sx * 0.07, 0.42), (sx * 0.14, 0.50), 0.035, 0.05, g)             # horns
        for (y0, kx, ky) in ((0.20, 0.30, 0.14), (-0.02, 0.38, 0.0), (-0.24, 0.32, -0.20)):
            p0 = (sx * 0.21, y0)
            p1 = (sx * (0.21 + kx * 0.6), y0 + ky * 0.7)
            p2 = (sx * (0.21 + kx), y0 + ky + (0.05 if ky >= 0 else -0.05))
            bar(p0, p1, 0.05, 0.06, g, z=0.05)
            bar(p1, p2, 0.045, 0.055, g, z=0.05)
    sphere((0, 0.52, 0.0), (0.0, 0.0, 0.0), g, 4, 3)


def sun():
    g, g2 = mat(GOLD, 0.6, 0.35), mat("#f0c050", 0.5, 0.3)
    torus((0, 0, 0.07), 0.30, 0.075, g)
    sphere((0, 0, 0.04), (0.15, 0.15, 0.13), g2, 24, 12)
    for k in range(12):
        a = math.radians(30 * k)
        cx, cy = math.cos(a) * 0.43, math.sin(a) * 0.43
        cone((cx, cy, 0.06), 0.06, 0.0, 0.18, g, verts=4, rot=(0, math.radians(90), a))


def pyramid():
    g, g2, l = mat(GOLD, 0.6, 0.35), mat("#f0c050", 0.5, 0.3), mat(LAPIS, 0.1, 0.45)
    slab([(-0.44, -0.40), (0.44, -0.40), (0.44, -0.30), (-0.44, -0.30)], 0.11, g)             # plinth
    slab([(-0.38, -0.22), (0.38, -0.22), (0.0, 0.30), ], 0.15, g, bevel=0.03)                # pyramid body
    slab([(-0.085, 0.36), (0.085, 0.36), (0.0, 0.50)], 0.15, l, bevel=0.02)                  # separated capstone
    slab([(-0.30, -0.16), (0.30, -0.16), (0.0, 0.22)], 0.05, g2, z0=0.15, bevel=0.015)         # lit inner face


def eye():
    c, l, g, d = mat(CREAM, 0.0, 0.4), mat(LAPIS, 0.1, 0.4), mat(GOLD, 0.6, 0.35), mat(DARK, 0.0, 0.6)
    top = [(-0.44 + 0.88 * i / 14, 0.19 * (1 - ((-0.44 + 0.88 * i / 14) / 0.44) ** 2) ** 0.8) for i in range(15)]
    low = [(x, -0.62 * y) for x, y in reversed(top[1:-1])]
    slab(top + low, 0.10, c, bevel=0.03)                                                      # almond eyeball
    sphere((0.0, 0.0, 0.11), (0.125, 0.125, 0.07), l, 22, 10)                                 # iris
    sphere((0.0, 0.0, 0.17), (0.062, 0.062, 0.035), d, 14, 8)                                 # pupil
    tube([(-0.46 + 0.92 * i / 12, 0.30 + 0.07 * math.sin(math.pi * i / 12)) for i in range(13)], 0.04, g, z=0.07)
    tube([(0.06, -0.10), (0.06, -0.34)], 0.035, g, z=0.07)                                    # tear line
    tube([(-0.30, -0.06), (-0.22, -0.16), (-0.10, -0.20), (0.04, -0.16)], 0.03, g, z=0.07)    # lower lashline
    sp = []
    for i in range(26):
        a = i * 0.42
        r = 0.02 + 0.0065 * i
        sp.append((0.34 + r * math.cos(a), -0.26 + r * math.sin(a)))
    tube([(0.30, -0.12), (0.34, -0.2)], 0.03, g, z=0.07)
    tube(sp, 0.03, g, z=0.07)                                                                  # wedjat curl


BUILD = {"line_cut": scarab, "sun_beam": sun, "divine_light": pyramid, "light_burst": eye}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()


def orient_and_join(name):
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH" and o.users_scene]
    for o in objs:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for md in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=md.name)
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    for o in objs:
        o.parent = root
    root.rotation_euler = (math.radians(90), 0, 0)   # face plane XY -> XZ, relief +Z -> -Y (Blender front), glTF +Z
    return root, objs


def tri_count(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    n = 0
    for o in objs:
        me = o.evaluated_get(dg).to_mesh()
        me.calc_loop_triangles()
        n += len(me.loop_triangles)
    return n


def export(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    for name, fn in BUILD.items():
        clear()
        fn()
        root, objs = orient_and_join("emblem_" + name)
        print("EMBLEM", name, "tris", tri_count(objs))
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "emblem_%s.glb" % name), export_format="GLB",
                                  use_selection=True, export_apply=True)


def preview(out):
    clear()
    objs_all = []
    for i, (name, fn) in enumerate(BUILD.items()):
        before = set(bpy.context.scene.objects)
        fn()
        new = [o for o in bpy.context.scene.objects if o not in before and o.type == "MESH"]
        for o in new:
            o.location.x += (i - 1.5) * 1.1
        objs_all += new
    sun_l = bpy.data.lights.new("sun", "SUN")
    sun_l.energy = 4.0
    so = bpy.data.objects.new("sun", sun_l)
    so.rotation_euler = (math.radians(50), math.radians(-25), math.radians(-35))
    bpy.context.scene.collection.objects.link(so)
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == "BACKGROUND").inputs["Color"].default_value = (0.5, 0.36, 0.28, 1)
    bpy.context.scene.world = w
    bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, -0.02))
    bpy.context.active_object.data.materials.append(mat("#b4724e", 0, 0.9))
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 5.0
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, -2.0, 8)
    co.rotation_euler = (math.radians(14), 0, 0)
    bpy.context.scene.collection.objects.link(co)
    sc = bpy.context.scene
    sc.camera = co
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.render.resolution_x = 1400
    sc.render.resolution_y = 420
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    if a[0] == "export":
        export(os.path.abspath(a[1]))
    else:
        preview(os.path.abspath(a[1]))
