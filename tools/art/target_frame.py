"""Target frame for the Egistone board (docs/art-references.md §10): one full portrait screen at final quality,
rendered in Blender, to be matched later by the Godot scene. Built only from the researched craft rules:
low-poly egistones with baked carving (the in-game assets), a slot cut in eroded sandstone (Arzach strata and
stipple), the back wall in cool shade so the painted stones carry the eye, one raking sun whose shadows anchor
the stones, distance haze (Sable), the sleeping god as a colossus beyond the rim (falcon, MET 04.2.456, CC0).
Coordinates: x right, z up, -y toward the camera; board cell (r, c) centre = (c + 0.5, -(r + 0.5)).
Run: blender -b --factory-startup -P tools/art/target_frame.py -- <out.png> [calm|chain]
"""
import json
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import stones_blender as sb  # noqa: E402

STONES = os.path.join(ROOT, "assets", "art", "stones")
NAMES = ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
CAM_D = 30.0
EYE_Z = -1.6
PASSES = os.environ.get("EG_PASSES") == "1"   # plain PBR surfaces + render passes, for the filter study
SUN_TO = (-0.55, -0.62, 0.5)          # direction toward the sun (x left, -y toward camera, z up)


def hexc(h):
    return sb.hexc(h)


def mat_principled(name, col, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = rough
    return m


# ------------------------------------------------------------------ stones
def stone_material(name):
    m = bpy.data.materials.new("st_" + name)
    m.use_nodes = True
    nt = m.node_tree
    L = nt.links
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    uv = nt.nodes.new("ShaderNodeUVMap")
    alb = nt.nodes.new("ShaderNodeTexImage")
    alb.image = bpy.data.images.load(os.path.join(STONES, f"stone_{name}_albedo.png"))
    nrm = nt.nodes.new("ShaderNodeTexImage")
    nrm.image = bpy.data.images.load(os.path.join(STONES, f"stone_{name}_normal.png"))
    nrm.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    for t in (alb, nrm):
        L.new(uv.outputs["UV"], t.inputs["Vector"])
    L.new(alb.outputs["Color"], b.inputs["Base Color"])
    L.new(nrm.outputs["Color"], nm.inputs["Color"])
    L.new(nm.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = 0.85
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.25
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sz = nt.nodes.new("ShaderNodeSeparateXYZ")
    L.new(geo.outputs["Normal"], sz.inputs[0])
    up = nt.nodes.new("ShaderNodeMapRange")
    up.inputs["From Min"].default_value = 0.2
    up.inputs["From Max"].default_value = 0.8
    L.new(sz.outputs[2], up.inputs["Value"])
    rim = nt.nodes.new("ShaderNodeMath")
    rim.operation = "MULTIPLY"
    L.new(lw.outputs["Facing"], rim.inputs[0])
    L.new(up.outputs[0], rim.inputs[1])
    rs = nt.nodes.new("ShaderNodeMath")
    rs.operation = "MULTIPLY"
    rs.inputs[1].default_value = 0.55
    L.new(rim.outputs[0], rs.inputs[0])
    b.inputs["Emission Color"].default_value = hexc("#a8c0ff")
    L.new(rs.outputs[0], b.inputs["Emission Strength"])
    return m


def outline_material():
    m = bpy.data.materials.new("ink")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = hexc("#2a1f1a")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(geo.outputs["Backfacing"], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    m.use_backface_culling = True
    return m


def load_stone_meshes():
    meshes = {}
    ink = outline_material()
    for n in NAMES + ["scale"]:
        bpy.ops.wm.obj_import(filepath=os.path.join(STONES, f"stone_{n}.obj"), forward_axis="NEGATIVE_Z", up_axis="Y")
        ob = bpy.context.selected_objects[0]
        me = ob.data
        import mathutils
        me.transform(mathutils.Matrix.Rotation(math.radians(90), 4, "X"))
        me.materials.clear()
        me.materials.append(stone_material(n))
        me.materials.append(ink)
        meshes[n] = me
        bpy.data.objects.remove(ob)
    return meshes


def place_stone(meshes, kind, r, c, rng, y=-0.3, scale=0.9, extra_rot=(0, 0, 0)):
    ob = bpy.data.objects.new(f"s{r}_{c}", meshes[kind])
    bpy.context.scene.collection.objects.link(ob)
    ob.location = (c + 0.5, y, -(r + 0.5))
    ob.rotation_euler = (math.radians(rng.uniform(-1.5, 1.5)) + extra_rot[0], math.radians(rng.uniform(-2, 2)) + extra_rot[1],
                         math.radians(rng.uniform(-1.5, 1.5)) + extra_rot[2])
    ob.scale = (scale,) * 3
    sol = ob.modifiers.new("ink", "SOLIDIFY")
    sol.thickness = 0.022
    sol.offset = 1.0
    sol.use_flip_normals = True
    sol.material_offset = 1
    return ob


def glow_material(base, strength):
    """A stone whose carving fills with light (the match): emission through the baked glyph mask."""
    m = base.copy()
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    uv = next(n for n in nt.nodes if n.type == "UVMAP")
    fx = nt.nodes.new("ShaderNodeTexImage")
    name = base.name[3:]
    fx.image = bpy.data.images.load(os.path.join(STONES, f"stone_{name}_fx.png"), check_existing=True)
    fx.image.colorspace_settings.name = "Non-Color"
    nt.links.new(uv.outputs["UV"], fx.inputs["Vector"])
    sp = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(fx.outputs["Color"], sp.inputs[0])
    b.inputs["Emission Color"].default_value = hexc("#ffd27a")
    nt.links.new(sp.outputs[0], b.inputs["Emission Strength"])
    mul = nt.nodes.new("ShaderNodeMath")
    mul.name = "glow_mul"
    mul.operation = "MULTIPLY"
    mul.inputs[1].default_value = strength
    nt.links.new(sp.outputs[0], mul.inputs[0])
    nt.links.new(mul.outputs[0], b.inputs["Emission Strength"])
    return m


def fracture(me_src, cuts, rng, interior):
    """Pre-fractured chunks (cheap in game): recursive bisection by random planes, caps in raw limestone."""
    import bmesh
    import mathutils
    pieces = []
    bm0 = bmesh.new()
    bm0.from_mesh(me_src)
    pieces.append(bm0)
    for _ in range(cuts):
        nxt = []
        for bm in pieces:
            no = mathutils.Vector(rng.normal(size=3)).normalized()
            co = mathutils.Vector(rng.uniform(-0.18, 0.18, 3))
            for keep in (0, 1):
                b2 = bm.copy()
                geom = b2.verts[:] + b2.edges[:] + b2.faces[:]
                res = bmesh.ops.bisect_plane(b2, geom=geom, plane_co=co, plane_no=no, clear_inner=keep == 0,
                                             clear_outer=keep == 1)
                cut = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
                if cut:
                    f = bmesh.ops.holes_fill(b2, edges=cut, sides=0)
                    for face in f["faces"]:
                        face.material_index = 2
                if len(b2.faces) > 3:
                    nxt.append(b2)
                else:
                    b2.free()
            bm.free()
        pieces = nxt
    out = []
    for bm in pieces:
        me = bpy.data.meshes.new("chunk")
        bm.to_mesh(me)
        bm.free()
        for m in me_src.materials:
            me.materials.append(m)
        me.materials.append(interior)
        out.append(me)
    return out


def emit_mat(name, col, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nb = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    m.node_tree.nodes.remove(nb)
    em = m.node_tree.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = hexc(col)
    em.inputs["Strength"].default_value = strength
    m.node_tree.links.new(em.outputs[0], next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
    return m


def light_streak(a, b, frac=0.45, width=0.11):
    """A soul of light leaving a broken stone for the cartouche: a bright orb and a tail tapering back to the
    stone (only the travelled part of the arc)."""
    import mathutils
    A = mathutils.Vector(a)
    B = mathutils.Vector(b)
    side = 1.0 if a[0] < 3.0 else -1.0
    C = (A + B) / 2 + mathutils.Vector((-side * 1.2, -0.6, 0.4))
    def q(t):
        return A * (1 - t) ** 2 + C * 2 * (1 - t) * t + B * t * t
    cu = bpy.data.curves.new("streak", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = width
    cu.bevel_resolution = 4
    sp = cu.splines.new("POLY")
    n = 16
    sp.points.add(n - 1)
    for i in range(n):
        t = frac * i / (n - 1)
        p = q(t)
        sp.points[i].co = (p.x, p.y, p.z, 1.0)
        sp.points[i].radius = (i / (n - 1)) ** 1.6
    ob = bpy.data.objects.new("streak", cu)
    bpy.context.scene.collection.objects.link(ob)
    cu.materials.append(emit_mat("tail", "#ffb54a", 2.2))
    head = q(frac)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=width * 1.6, location=head)
    orb = bpy.context.active_object
    bpy.ops.object.shade_smooth()
    orb.data.materials.append(emit_mat("orb", "#fff0c8", 6.0))
    return ob


def dust(at, rng, n=14, col="#f0c99a"):
    m = bpy.data.materials.get("dust") or mat_principled("dust", hexc(col), 1.0)
    for _ in range(n):
        r = rng.uniform(0.05, 0.16)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r)
        d = bpy.context.active_object
        v = rng.normal(size=3)
        d.location = (at[0] + v[0] * 0.5, at[1] - abs(v[1]) * 0.5 - 0.3, at[2] + v[2] * 0.4)
        d.data.materials.append(m)


def key_glow(mat, values):
    """Keyframes the glyph light of a glow_material: values = [(frame, strength), ...]."""
    mul = mat.node_tree.nodes["glow_mul"]
    for f, v in values:
        mul.inputs[1].default_value = v
        mul.inputs[1].keyframe_insert("default_value", frame=f)


def soul_path(a, b):
    import mathutils
    A = mathutils.Vector(a)
    B = mathutils.Vector(b)
    side = 1.0 if a[0] < 3.0 else -1.0
    C = (A + B) / 2 + mathutils.Vector((-side * 1.2, -0.6, 0.4))
    return lambda t: A * (1 - t) ** 2 + C * 2 * (1 - t) * t + B * t * t


def animate_soul(a, b, f0, f1, width=0.11):
    q = soul_path(a, b)
    cu = bpy.data.curves.new("soul", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = width
    cu.bevel_resolution = 4
    cu.bevel_factor_mapping_start = "SPLINE"
    cu.bevel_factor_mapping_end = "SPLINE"
    sp = cu.splines.new("POLY")
    n = 40
    sp.points.add(n - 1)
    for i in range(n):
        p = q(i / (n - 1))
        sp.points[i].co = (p.x, p.y, p.z, 1.0)
        sp.points[i].radius = 1.0
    ob = bpy.data.objects.new("soul", cu)
    bpy.context.scene.collection.objects.link(ob)
    cu.materials.append(emit_mat("tail", "#ffb54a", 2.2))
    for f, st, en in ((0, 0.0, 0.0), (f0, 0.0, 0.0), (f0 + (f1 - f0) * 0.4, 0.0, 0.4), (f1, 0.62, 1.0), (f1 + 5, 1.0, 1.0)):
        cu.bevel_factor_start = st
        cu.bevel_factor_end = en
        cu.keyframe_insert("bevel_factor_start", frame=int(f))
        cu.keyframe_insert("bevel_factor_end", frame=int(f))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=width * 1.6, location=q(0.0))
    orb = bpy.context.active_object
    bpy.ops.object.shade_smooth()
    orb.data.materials.append(emit_mat("orb", "#fff0c8", 6.0))
    orb.scale = (0.0,) * 3
    orb.keyframe_insert("scale", frame=f0 - 1)
    for k in range(0, 11):
        t = k / 10
        f = f0 + (f1 - f0) * t
        orb.location = q(t * t * (3 - 2 * t))
        orb.keyframe_insert("location", frame=int(round(f)))
        orb.scale = (1.0,) * 3 if t < 1.0 else (1.4,) * 3
        orb.keyframe_insert("scale", frame=int(round(f)))
    orb.scale = (0.0,) * 3
    orb.keyframe_insert("scale", frame=f1 + 4)


def animate_break(meshes, kind, r, c, rng, interior, f_glow, f_break):
    """The match: the carving fills with light, the stone holds a breath, then bursts into 3D chunks that fly at
    the camera, tumble and fall; a soul of light leaves for the cartouche."""
    import mathutils
    st = place_stone(meshes, kind, r, c, rng)
    st.data = st.data.copy()
    gm = glow_material(st.data.materials[0], 0.0)
    st.data.materials[0] = gm
    key_glow(gm, [(0, 0.0), (f_glow, 0.0), (f_break - 4, 3.2), (f_break, 4.5)])
    st.keyframe_insert("scale", frame=f_glow)
    st.scale = (0.97,) * 3
    st.keyframe_insert("scale", frame=f_break - 3)
    st.scale = (0.0,) * 3
    st.keyframe_insert("scale", frame=f_break)
    ctr = mathutils.Vector((c + 0.5, -0.3, -(r + 0.5)))
    for me in fracture(meshes[kind], 3, rng, interior):
        ob = bpy.data.objects.new("chunk", me)
        bpy.context.scene.collection.objects.link(ob)
        cen = sum((v.co for v in me.vertices), mathutils.Vector()) / max(1, len(me.vertices))
        out_v = cen.normalized() if cen.length > 1e-4 else mathutils.Vector((0, -1, 0))
        burst = 0.35 + rng.uniform(0.0, 0.4)
        toward = rng.uniform(0.8, 2.2)
        spin = mathutils.Vector(rng.uniform(-1.6, 1.6, 3))
        me.materials[0] = glow_material(me.materials[0], 0.0)
        key_glow(me.materials[0], [(f_break, 4.0), (f_break + 20, 0.6), (f_break + 40, 0.0)])
        ob.scale = (0.0,) * 3
        ob.location = ctr
        ob.keyframe_insert("scale", frame=f_break - 1)
        ob.keyframe_insert("location", frame=f_break - 1)
        ob.scale = (0.9,) * 3
        for k in range(0, 9):
            t = k / 8.0                          # 0 → 1 over ~1.4 s
            f = f_break + int(t * 34)
            ease = 1 - (1 - min(1.0, t * 2.2)) ** 3
            fall = max(0.0, t - 0.35) ** 2 * 3.2
            ob.location = ctr + mathutils.Vector((out_v.x * burst * ease, -toward * ease, out_v.z * burst * ease + 0.1 - fall))
            ob.rotation_euler = tuple(spin * t * 2.0)
            ob.keyframe_insert("location", frame=f)
            ob.keyframe_insert("rotation_euler", frame=f)
            ob.keyframe_insert("scale", frame=f)
        ob.scale = (0.9,) * 3
        ob.keyframe_insert("scale", frame=f_break + 22 + int(rng.integers(0, 6)))
        ob.scale = (0.0,) * 3
        ob.keyframe_insert("scale", frame=f_break + 32 + int(rng.integers(0, 6)))
    animate_soul((ctr.x, ctr.y - 0.6, ctr.z), (3.0, -0.4, 0.75), f_break + 1, f_break + 24)


def stack_layout(rng):
    heights = [7, 9, 6, 8, 7, 5]
    grid = [[-1] * 6 for _ in range(12)]
    for c in range(6):
        for k in range(heights[c]):
            r = 11 - k
            while True:
                t = int(rng.integers(0, 6))
                bad = (r <= 9 and grid[r + 1][c] == t and grid[r + 2][c] == t) or \
                      (c >= 2 and grid[r][c - 1] == t and grid[r][c - 2] == t)
                if not bad:
                    break
            grid[r][c] = t
    return grid


# ------------------------------------------------------------------ rock
def grid_object(name, nx, nz, x0, x1, z0, z1, y):
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=nx, y_subdivisions=nz, size=1.0)
    ob = bpy.context.active_object
    ob.name = name
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    u = co[:, 0] + 0.5
    v = co[:, 1] + 0.5
    co[:, 0] = x0 + u * (x1 - x0)
    co[:, 2] = z0 + v * (z1 - z0)
    co[:, 1] = y
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    return ob


def strata_disp(co, seed, amp=1.0):
    """Ledges with undercuts along horizontal strata + erosion; returns inward depth (>= 0)."""
    p = co * 1.0
    y = co[:, 2] * 2.2 + sb.fbm(p * 0.7, 3, seed) * 0.9
    f = y - np.floor(y)
    ledge = sb.smooth(0.0, 0.12, f) * (1.0 - sb.smooth(0.72, 1.0, f) * 0.7)
    ero = sb.fbm(p * 1.1 + 4.0, 4, seed + 3)
    return (0.28 * (1 - ledge) + 0.35 * ero + 0.04 * sb.vnoise(p * 9.0, seed + 7)) * amp


def moebius_light(nt, base_socket, shade_tint="#6d5f9a", lit_warm="#fff0dc", hatch=1.0, lines=40.0,
                  lo=0.5, hi=0.78):
    """Real light (sun + sky, with shadows) read back as a value; flat lit/shade bands; ink hatching that wraps
    the form and thickens as light falls (horizontal on walls, cross-hatch in deep shade). Returns the colour
    socket. Same recipe ports to a Godot light() function."""
    L = nt.links
    dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
    dif.inputs["Color"].default_value = (1, 1, 1, 1)
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    L.new(dif.outputs[0], s2r.inputs[0])
    lum = nt.nodes.new("ShaderNodeRGBToBW")
    L.new(s2r.outputs["Color"], lum.inputs[0])
    band = nt.nodes.new("ShaderNodeMapRange")
    band.inputs["From Min"].default_value = lo
    band.inputs["From Max"].default_value = hi
    L.new(lum.outputs[0], band.inputs["Value"])
    shade = nt.nodes.new("ShaderNodeMix")
    shade.data_type = "RGBA"
    shade.blend_type = "MULTIPLY"
    shade.inputs["Factor"].default_value = 1.0
    L.new(base_socket, shade.inputs["A"])
    shade.inputs["B"].default_value = hexc(shade_tint)
    lit = nt.nodes.new("ShaderNodeMix")
    lit.data_type = "RGBA"
    lit.blend_type = "MULTIPLY"
    lit.inputs["Factor"].default_value = 1.0
    L.new(base_socket, lit.inputs["A"])
    lit.inputs["B"].default_value = hexc(lit_warm)
    col = nt.nodes.new("ShaderNodeMix")
    col.data_type = "RGBA"
    L.new(band.outputs[0], col.inputs["Factor"])
    L.new(shade.outputs["Result"], col.inputs["A"])
    L.new(lit.outputs["Result"], col.inputs["B"])
    if hatch <= 0.0:
        return col.outputs["Result"]
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sp = nt.nodes.new("ShaderNodeSeparateXYZ")
    L.new(geo.outputs["Position"], sp.inputs[0])
    sn = nt.nodes.new("ShaderNodeSeparateXYZ")
    L.new(geo.outputs["Normal"], sn.inputs[0])
    wob = nt.nodes.new("ShaderNodeTexNoise")
    wob.inputs["Scale"].default_value = 1.6
    L.new(geo.outputs["Position"], wob.inputs["Vector"])

    def lines_mask(axis_expr, darkness_from, darkness_to, max_cov):
        # phase = axis * lines + wobble, wave01 = (sin + 1) / 2, ink where wave01 > 1 - coverage
        ph = nt.nodes.new("ShaderNodeMath")
        ph.operation = "MULTIPLY_ADD"
        L.new(axis_expr, ph.inputs[0])
        ph.inputs[1].default_value = lines
        wb = nt.nodes.new("ShaderNodeMath")
        wb.operation = "MULTIPLY"
        L.new(wob.outputs["Fac"], wb.inputs[0])
        wb.inputs[1].default_value = 5.0
        L.new(wb.outputs[0], ph.inputs[2])
        sn_ = nt.nodes.new("ShaderNodeMath")
        sn_.operation = "SINE"
        L.new(ph.outputs[0], sn_.inputs[0])
        w01 = nt.nodes.new("ShaderNodeMapRange")
        w01.inputs["From Min"].default_value = -1.0
        w01.inputs["From Max"].default_value = 1.0
        L.new(sn_.outputs[0], w01.inputs["Value"])
        cov = nt.nodes.new("ShaderNodeMapRange")
        cov.inputs["From Min"].default_value = darkness_from
        cov.inputs["From Max"].default_value = darkness_to
        cov.inputs["To Min"].default_value = 0.0
        cov.inputs["To Max"].default_value = max_cov
        L.new(lum.outputs[0], cov.inputs["Value"])
        thr = nt.nodes.new("ShaderNodeMath")
        thr.operation = "SUBTRACT"
        thr.inputs[0].default_value = 1.0
        L.new(cov.outputs[0], thr.inputs[1])
        m = nt.nodes.new("ShaderNodeMath")
        m.operation = "GREATER_THAN"
        L.new(w01.outputs[0], m.inputs[0])
        L.new(thr.outputs[0], m.inputs[1])
        return m.outputs[0]

    # horizontal strokes on walls (|n.z| small), following the strata
    vert = nt.nodes.new("ShaderNodeMath")
    vert.operation = "ABSOLUTE"
    L.new(sn.outputs[2], vert.inputs[0])
    wall = nt.nodes.new("ShaderNodeMapRange")
    wall.inputs["From Min"].default_value = 0.6
    wall.inputs["From Max"].default_value = 0.4
    L.new(vert.outputs[0], wall.inputs["Value"])
    h1 = lines_mask(sp.outputs[2], hi, lo * 0.6, 0.32)
    h1w = nt.nodes.new("ShaderNodeMath")
    h1w.operation = "MULTIPLY"
    L.new(h1, h1w.inputs[0])
    L.new(wall.outputs[0], h1w.inputs[1])
    # diagonal cross-hatch in deep shade (any face)
    dsum = nt.nodes.new("ShaderNodeVectorMath")
    dsum.operation = "DOT_PRODUCT"
    L.new(geo.outputs["Position"], dsum.inputs[0])
    dsum.inputs[1].default_value = (0.62, 0.45, -0.62)
    h2 = lines_mask(dsum.outputs["Value"], lo, lo * 0.4, 0.28)
    both = nt.nodes.new("ShaderNodeMath")
    both.operation = "MAXIMUM"
    L.new(h1w.outputs[0], both.inputs[0])
    L.new(h2, both.inputs[1])
    # Moebius stipple: dots that grow as the light falls toward the shade line
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 22.0
    L.new(geo.outputs["Position"], vor.inputs["Vector"])
    rad = nt.nodes.new("ShaderNodeMapRange")
    rad.inputs["From Min"].default_value = hi + 0.12
    rad.inputs["From Max"].default_value = lo
    rad.inputs["To Min"].default_value = 0.0
    rad.inputs["To Max"].default_value = 0.17
    L.new(lum.outputs[0], rad.inputs["Value"])
    dot = nt.nodes.new("ShaderNodeMath")
    dot.operation = "LESS_THAN"
    L.new(vor.outputs["Distance"], dot.inputs[0])
    L.new(rad.outputs[0], dot.inputs[1])
    both2 = nt.nodes.new("ShaderNodeMath")
    both2.operation = "MAXIMUM"
    L.new(both.outputs[0], both2.inputs[0])
    L.new(dot.outputs[0], both2.inputs[1])
    both = both2
    amt = nt.nodes.new("ShaderNodeMath")
    amt.operation = "MULTIPLY"
    L.new(both.outputs[0], amt.inputs[0])
    amt.inputs[1].default_value = 0.8 * hatch
    ink = nt.nodes.new("ShaderNodeMix")
    ink.data_type = "RGBA"
    L.new(amt.outputs[0], ink.inputs["Factor"])
    L.new(col.outputs["Result"], ink.inputs["A"])
    ink.inputs["B"].default_value = hexc("#2e2230")
    return ink.outputs["Result"]


def emit_surface(m, color_socket):
    nt = m.node_tree
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(color_socket, em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])


def rock_material(name, light, band, dark, stipple=0.4, shade_tint="#6d5f9a", hatch=1.0, lo=0.5, hi=0.78):
    """Sandstone with strata tints, varnish streaks, ink seams, stipple in shade (procedural, matchable in Godot)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    L = nt.links
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs[0])
    wob = nt.nodes.new("ShaderNodeTexNoise")
    wob.inputs["Scale"].default_value = 0.8
    L.new(tc.outputs["Object"], wob.inputs["Vector"])
    zz = nt.nodes.new("ShaderNodeMath")
    zz.operation = "MULTIPLY_ADD"
    L.new(sep.outputs[2], zz.inputs[0])
    zz.inputs[1].default_value = 0.9
    L.new(wob.outputs["Fac"], zz.inputs[2])
    fr = nt.nodes.new("ShaderNodeMath")
    fr.operation = "FRACT"
    L.new(zz.outputs[0], fr.inputs[0])
    fl = nt.nodes.new("ShaderNodeMath")
    fl.operation = "FLOOR"
    L.new(zz.outputs[0], fl.inputs[0])
    # per-stratum tint
    wn = nt.nodes.new("ShaderNodeAttribute")
    wn.attribute_type = "OBJECT"
    wn.attribute_name = "tint"
    c1 = nt.nodes.new("ShaderNodeMix")
    c1.data_type = "RGBA"
    c1.inputs["A"].default_value = hexc(light)
    c1.inputs["B"].default_value = hexc(band)
    L.new(wn.outputs["Fac"], c1.inputs["Factor"])
    # darker foot of each stratum (under the ledge)
    foot = nt.nodes.new("ShaderNodeMapRange")
    foot.inputs["From Min"].default_value = 0.8
    foot.inputs["From Max"].default_value = 1.0
    foot.inputs["To Max"].default_value = 0.6
    L.new(fr.outputs[0], foot.inputs["Value"])
    c2 = nt.nodes.new("ShaderNodeMix")
    c2.data_type = "RGBA"
    L.new(foot.outputs[0], c2.inputs["Factor"])
    L.new(c1.outputs["Result"], c2.inputs["A"])
    c2.inputs["B"].default_value = hexc(dark)
    # desert varnish streaks
    st = nt.nodes.new("ShaderNodeTexNoise")
    st.inputs["Scale"].default_value = 3.0
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (3.2, 3.2, 0.35)
    L.new(tc.outputs["Object"], mp.inputs["Vector"])
    L.new(mp.outputs["Vector"], st.inputs["Vector"])
    sr = nt.nodes.new("ShaderNodeMapRange")
    sr.inputs["From Min"].default_value = 0.58
    sr.inputs["From Max"].default_value = 0.75
    sr.inputs["To Max"].default_value = 0.0
    L.new(st.outputs["Fac"], sr.inputs["Value"])
    c3 = nt.nodes.new("ShaderNodeMix")
    c3.data_type = "RGBA"
    L.new(sr.outputs[0], c3.inputs["Factor"])
    L.new(c2.outputs["Result"], c3.inputs["A"])
    c3.inputs["B"].default_value = hexc(dark)
    # ink seam at the top of each stratum, broken like a pen line
    seam = nt.nodes.new("ShaderNodeMapRange")
    seam.inputs["From Min"].default_value = 0.955
    seam.inputs["From Max"].default_value = 0.985
    L.new(fr.outputs[0], seam.inputs["Value"])
    brk = nt.nodes.new("ShaderNodeTexNoise")
    brk.inputs["Scale"].default_value = 6.0
    L.new(tc.outputs["Object"], brk.inputs["Vector"])
    bk = nt.nodes.new("ShaderNodeMapRange")
    bk.inputs["From Min"].default_value = 0.45
    bk.inputs["From Max"].default_value = 0.5
    L.new(brk.outputs["Fac"], bk.inputs["Value"])
    sm = nt.nodes.new("ShaderNodeMath")
    sm.operation = "MULTIPLY"
    L.new(seam.outputs[0], sm.inputs[0])
    L.new(bk.outputs[0], sm.inputs[1])
    c4 = nt.nodes.new("ShaderNodeMix")
    c4.data_type = "RGBA"
    L.new(sm.outputs[0], c4.inputs["Factor"])
    L.new(c3.outputs["Result"], c4.inputs["A"])
    c4.inputs["B"].default_value = hexc("#3a2a22")
    # stipple specks (Moebius dots)
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 70.0
    L.new(tc.outputs["Object"], vor.inputs["Vector"])
    dots = nt.nodes.new("ShaderNodeMapRange")
    dots.inputs["From Min"].default_value = 0.0
    dots.inputs["From Max"].default_value = 0.09
    dots.inputs["To Min"].default_value = 1.0 - stipple
    dots.inputs["To Max"].default_value = 1.0
    L.new(vor.outputs["Distance"], dots.inputs["Value"])
    c5 = nt.nodes.new("ShaderNodeMix")
    c5.data_type = "RGBA"
    c5.blend_type = "MULTIPLY"
    c5.inputs["Factor"].default_value = 1.0
    L.new(c4.outputs["Result"], c5.inputs["A"])
    L.new(dots.outputs[0], c5.inputs["B"])
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sepn = nt.nodes.new("ShaderNodeSeparateXYZ")
    L.new(geo.outputs["Normal"], sepn.inputs[0])
    top = nt.nodes.new("ShaderNodeMapRange")
    top.inputs["From Min"].default_value = 0.55
    top.inputs["From Max"].default_value = 0.8
    L.new(sepn.outputs[2], top.inputs["Value"])
    c6 = nt.nodes.new("ShaderNodeMix")
    c6.data_type = "RGBA"
    L.new(top.outputs[0], c6.inputs["Factor"])
    L.new(c5.outputs["Result"], c6.inputs["A"])
    c6.inputs["B"].default_value = hexc("#e9bd86")
    under = nt.nodes.new("ShaderNodeMapRange")
    under.inputs["From Min"].default_value = -0.3
    under.inputs["From Max"].default_value = -0.7
    L.new(sepn.outputs[2], under.inputs["Value"])
    c7 = nt.nodes.new("ShaderNodeMix")
    c7.data_type = "RGBA"
    L.new(under.outputs[0], c7.inputs["Factor"])
    L.new(c6.outputs["Result"], c7.inputs["A"])
    c7.inputs["B"].default_value = hexc("#3a2a26")
    L.new(c7.outputs["Result"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 1.0
    b.inputs["Specular IOR Level"].default_value = 0.1
    if not PASSES:
        emit_surface(m, moebius_light(nt, c7.outputs["Result"], shade_tint, hatch=hatch, lo=lo, hi=hi))
    return m


def slab(name, poly, z0, z1, mat, tint):
    """One stratum: an extruded footprint with a small bevel (crisp ledge, flat faces)."""
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    lo = [bm.verts.new((x, y, z0)) for x, y in poly]
    hi = [bm.verts.new((x, y, z1)) for x, y in poly]
    n = len(poly)
    bm.faces.new(lo[::-1])
    bm.faces.new(hi)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bev = ob.modifiers.new("b", "BEVEL")
    bev.width = 0.035
    bev.segments = 2
    bev.limit_method = "ANGLE"
    me.materials.append(mat)
    ob["tint"] = tint
    for f in me.polygons:
        f.use_smooth = False
    return ob


def footprint(x_in, side, width, y0, y1, rng, rough):
    """Outer edges wander in broad, smooth curves (eroded); the slot edge stays straight so it never crosses
    the board."""
    ph = rng.uniform(0, 6.28, 4)
    def wav(t, k):
        return (math.sin(t * 2.1 + ph[k]) * 0.6 + math.sin(t * 4.3 + ph[k + 1]) * 0.4)
    pts = []
    k = 24
    for i in range(k + 1):              # front edge, slot → outside
        t = i / k
        pts.append((x_in + side * t * width, y0 + rough * (0.5 + 0.5 * wav(t * 3.0, 0)) * min(1.0, t * 6.0)))
    for i in range(1, k):                # outer edge, front → back
        t = i / k
        pts.append((x_in + side * (width + rough * wav(t * 3.0, 2)), y0 + t * (y1 - y0)))
    for i in range(k, -1, -1):          # back edge, outside → slot
        t = i / k
        pts.append((x_in + side * t * width, y1 - rough * 0.5 * (0.5 + 0.5 * wav(t * 2.0, 1))))
    if side < 0:
        pts = pts[::-1]
    return pts


def rock_mass(name, x_in, side, seed, mat, tops):
    """Stacked strata (Arzach mesas, Lara Croft GO flat planes): each slab a little inset or proud of the one
    below; above the rim the mass splits into pinnacles."""
    rng = np.random.default_rng(seed)
    z = -15.0
    i = 0
    while z < 0.4:
        h = rng.choice([rng.uniform(0.28, 0.5), rng.uniform(0.6, 1.3)])
        proud = rng.uniform(-0.35, 0.12) if i % 3 else rng.uniform(0.0, 0.3)
        w = 3.6 + rng.uniform(-0.2, 0.2)
        poly = footprint(x_in, side, w, -0.75 - proud * 0.5, 2.2, rng, 0.32)
        slab(f"{name}{i}", poly, z, z + h, mat, rng.uniform(0, 1))
        z += h
        i += 1
    for (cx, base_w, top) in tops:      # hoodoos: a soft column under a wider cap rock
        zz = z
        w = base_w
        while zz < top:
            last = zz + 0.9 >= top
            h = min(rng.uniform(0.3, 0.75), top - zz + 0.05)
            r = (w * (1.35 if last else 1.0)) / 2
            k = 16
            poly = []
            for j in range(k):
                a = j / k * 2 * math.pi
                rr = r * (1 + rng.uniform(-0.18, 0.18))
                poly.append((cx + math.cos(a) * rr * 1.15, 0.3 + math.sin(a) * rr * 1.25))
            if side < 0:
                poly = poly[::-1]
            slab(f"{name}p{i}", poly[::-1] if side < 0 else poly, zz, zz + h, mat, rng.uniform(0, 1))
            zz += h
            w *= rng.uniform(0.78, 0.98)
            i += 1


def back_wall(mat):
    ob = grid_object("back", 160, 300, -0.4, 6.4, -13.5, 0.15, 0.62)
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    d = strata_disp(co, 31, 0.5)
    co[:, 1] += d * 0.35
    # the rim: an eroded top edge just above row 0
    top = 0.05 + (sb.fbm(np.stack([co[:, 0] * 1.3, np.zeros(n), np.zeros(n)], 1), 3, 5) - 0.5) * 0.25
    co[:, 2] = np.minimum(co[:, 2], top)
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    bpy.ops.object.shade_smooth()
    me.materials.append(mat)
    return ob


def sand(mat):
    ob = grid_object("sand", 120, 90, -6.0, 12.0, -14.5, 3.0, 0.0)
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    # lay it flat: grid z becomes depth (y), height from dunes
    depth = co[:, 2].copy()
    co[:, 1] = -depth - 3.0          # from y = -6 (toward camera) back to y = +11.5
    x = co[:, 0]
    y = co[:, 1]
    p = np.stack([x * 0.35, y * 0.35, np.zeros(n)], 1)
    dune = (sb.fbm(p, 3, 9) - 0.5) * 0.5
    bank = sb.smooth(1.2, 0.0, np.minimum(np.abs(x - 0.0), np.abs(x - 6.0))) * 0.35 * (y < 1.0)
    front = sb.smooth(-1.6, -4.0, y)      # flat in front of the well (the next row is still buried), then dips away
    co[:, 2] = -12.02 - front * 0.9 + dune * front + bank * (1 - front)
    # ripples
    co[:, 2] += np.sin(x * 9.0 + np.sin(y * 2.0) * 2.0) * 0.012
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    bpy.ops.object.shade_smooth()
    me.materials.append(mat)
    return ob


def sand_material():
    m = bpy.data.materials.new("sand")
    m.use_nodes = True
    nt = m.node_tree
    L = nt.links
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "X"
    wave.inputs["Scale"].default_value = 3.2
    wave.inputs["Distortion"].default_value = 6.0
    wave.inputs["Detail"].default_value = 2.0
    L.new(tc.outputs["Object"], wave.inputs["Vector"])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    L.new(wave.outputs["Fac"], bump.inputs["Height"])
    L.new(bump.outputs["Normal"], b.inputs["Normal"])
    base = nt.nodes.new("ShaderNodeMix")
    base.data_type = "RGBA"
    base.inputs["A"].default_value = hexc("#e9b57f")
    base.inputs["B"].default_value = hexc("#d79a68")
    L.new(wave.outputs["Fac"], base.inputs["Factor"])
    # Moebius light on the sand with lit ripple crests
    dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
    L.new(bump.outputs["Normal"], dif.inputs["Normal"])
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    L.new(dif.outputs[0], s2r.inputs[0])
    lum = nt.nodes.new("ShaderNodeRGBToBW")
    L.new(s2r.outputs["Color"], lum.inputs[0])
    band = nt.nodes.new("ShaderNodeMapRange")
    band.inputs["From Min"].default_value = 0.45
    band.inputs["From Max"].default_value = 0.7
    L.new(lum.outputs[0], band.inputs["Value"])
    sh = nt.nodes.new("ShaderNodeMix")
    sh.data_type = "RGBA"
    sh.blend_type = "MULTIPLY"
    sh.inputs["Factor"].default_value = 1.0
    L.new(base.outputs["Result"], sh.inputs["A"])
    sh.inputs["B"].default_value = hexc("#8c7aae")
    col = nt.nodes.new("ShaderNodeMix")
    col.data_type = "RGBA"
    L.new(band.outputs[0], col.inputs["Factor"])
    L.new(sh.outputs["Result"], col.inputs["A"])
    L.new(base.outputs["Result"], col.inputs["B"])
    # ink on the lee side of every few ripples
    rl = nt.nodes.new("ShaderNodeMapRange")
    rl.inputs["From Min"].default_value = 0.93
    rl.inputs["From Max"].default_value = 0.97
    L.new(wave.outputs["Fac"], rl.inputs["Value"])
    brk = nt.nodes.new("ShaderNodeTexNoise")
    brk.inputs["Scale"].default_value = 2.0
    L.new(tc.outputs["Object"], brk.inputs["Vector"])
    bk = nt.nodes.new("ShaderNodeMapRange")
    bk.inputs["From Min"].default_value = 0.5
    bk.inputs["From Max"].default_value = 0.56
    bk.inputs["To Max"].default_value = 0.55
    L.new(brk.outputs["Fac"], bk.inputs["Value"])
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    L.new(rl.outputs[0], mul.inputs[0])
    L.new(bk.outputs[0], mul.inputs[1])
    ink = nt.nodes.new("ShaderNodeMix")
    ink.data_type = "RGBA"
    L.new(mul.outputs[0], ink.inputs["Factor"])
    L.new(col.outputs["Result"], ink.inputs["A"])
    ink.inputs["B"].default_value = hexc("#7a4e3e")
    if PASSES:
        mix0 = nt.nodes.new("ShaderNodeMix")
        mix0.data_type = "RGBA"
        L.new(mul.outputs[0], mix0.inputs["Factor"])
        L.new(base.outputs["Result"], mix0.inputs["A"])
        mix0.inputs["B"].default_value = hexc("#7a4e3e")
        L.new(mix0.outputs["Result"], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 1.0
    else:
        emit_surface(m, ink.outputs["Result"])
    return m


def light_shafts(rng):
    """Cheap sun shafts (light volumes along the sun direction, additive, noise-scrolled in game) with motes."""
    import mathutils
    d = mathutils.Vector(SUN_TO).normalized()
    m = bpy.data.materials.new("shaft")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    # fade along the length and across the width
    along = nt.nodes.new("ShaderNodeFloatCurve")
    nt.links.new(sep.outputs[0], along.inputs["Value"])
    across = nt.nodes.new("ShaderNodeMath")
    across.operation = "PINGPONG"
    across.inputs[1].default_value = 0.5
    nt.links.new(sep.outputs[1], across.inputs[0])
    soft = nt.nodes.new("ShaderNodeMapRange")
    soft.inputs["From Min"].default_value = 0.0
    soft.inputs["From Max"].default_value = 0.5
    nt.links.new(across.outputs[0], soft.inputs["Value"])
    a = nt.nodes.new("ShaderNodeMath")
    a.operation = "MULTIPLY"
    nt.links.new(along.outputs[0], a.inputs[0])
    nt.links.new(soft.outputs[0], a.inputs[1])
    s = nt.nodes.new("ShaderNodeMath")
    s.operation = "MULTIPLY"
    nt.links.new(a.outputs[0], s.inputs[0])
    s.inputs[1].default_value = 0.22
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = hexc("#ffd9a8")
    nt.links.new(s.outputs[0], em.inputs["Strength"])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    add = nt.nodes.new("ShaderNodeAddShader")
    nt.links.new(em.outputs[0], add.inputs[0])
    nt.links.new(tr.outputs[0], add.inputs[1])
    nt.links.new(add.outputs[0], out.inputs["Surface"])
    try:
        m.surface_render_method = "BLENDED"
    except Exception:
        pass
    for k, (x0, z0, w) in enumerate([(0.4, 1.8, 0.55), (1.6, 2.4, 0.35), (2.9, 2.0, 0.7), (4.3, 2.6, 0.3)]):
        bpy.ops.mesh.primitive_plane_add(size=1.0)
        pl = bpy.context.active_object
        L_ = 16.0
        pl.scale = (L_, w, 1.0)
        start = mathutils.Vector((x0, 0.25, z0))
        pl.location = start - d * (L_ / 2)
        q = (-d).to_track_quat("X", "Z")
        pl.rotation_euler = q.to_euler()
        pl.rotation_euler.rotate_axis("X", math.radians(90))
        pl.data.materials.append(m)
        pl.visible_shadow = False
    mote = emit_mat("mote", "#ffc97a", 1.6)
    for _ in range(12):                 # sand motes only inside the well, never against the sky
        x0, z0 = rng.uniform(0.4, 5.6), rng.uniform(-5.5, -0.8)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=rng.uniform(0.012, 0.03), location=(x0, rng.uniform(-0.9, 0.2), z0))
        bpy.context.active_object.data.materials.append(mote)
        bpy.context.active_object.visible_shadow = False


def colossus():
    d = json.load(open(os.path.join(ROOT, "tools", "art", "silhouettes", "sphinx", "silhouette.json")))
    w, h = d["size"]
    out = d["outline"]
    H = 30.0 * h / w
    W_ = 30.0
    verts = [((x - 0.5) * W_, 0.0, (1.0 - y / h * 1.0) * H if False else (h - y) / h * H) for x, y in out]
    me = bpy.data.meshes.new("colossus")
    me.from_pydata(verts, [], [list(range(len(verts)))])
    me.update()
    ob = bpy.data.objects.new("colossus", me)
    bpy.context.scene.collection.objects.link(ob)
    # tone from the photo, hazed toward the sky colour
    m = bpy.data.materials.new("colossus")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out_n = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Location"].default_value = (0.5, 0.0, 0.0)
    mp.inputs["Scale"].default_value = (1.0 / W_, 1.0, 1.0 / H)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(mp.outputs["Vector"], sep.inputs[0])
    cb = nt.nodes.new("ShaderNodeCombineXYZ")
    add = nt.nodes.new("ShaderNodeMath")
    add.operation = "ADD"
    add.inputs[1].default_value = 0.0
    nt.links.new(sep.outputs[0], add.inputs[0])
    nt.links.new(add.outputs[0], cb.inputs[0])
    nt.links.new(sep.outputs[2], cb.inputs[1])
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(os.environ.get("TONE_SOFT", os.path.join(ROOT, "tools", "art", "silhouettes", "sphinx", "tone.png")))
    img.image.colorspace_settings.name = "Non-Color"
    nt.links.new(cb.outputs[0], img.inputs["Vector"])
    vr = nt.nodes.new("ShaderNodeValToRGB")
    vr.color_ramp.interpolation = "CONSTANT"
    el = vr.color_ramp.elements
    el[0].position = 0.0
    el[0].color = hexc("#7c6f93")      # shade, hazed violet
    el[1].position = 0.66
    el[1].color = hexc("#f3d2ad")      # sunlit, warm
    mid = el.new(0.42)
    mid.color = hexc("#c49c8c")        # half-tone
    nt.links.new(img.outputs["Color"], vr.inputs["Fac"])
    cr = nt.nodes.new("ShaderNodeTexImage")
    cr.image = bpy.data.images.load(os.path.join(ROOT, "tools", "art", "silhouettes", "sphinx", "crease.png"))
    cr.image.colorspace_settings.name = "Non-Color"
    nt.links.new(cb.outputs[0], cr.inputs["Vector"])
    crr = nt.nodes.new("ShaderNodeMapRange")
    crr.inputs["From Min"].default_value = 0.35
    crr.inputs["From Max"].default_value = 0.6
    nt.links.new(cr.outputs["Color"], crr.inputs["Value"])
    inkmix = nt.nodes.new("ShaderNodeMix")
    inkmix.data_type = "RGBA"
    nt.links.new(crr.outputs[0], inkmix.inputs["Factor"])
    nt.links.new(vr.outputs["Color"], inkmix.inputs["A"])
    inkmix.inputs["B"].default_value = hexc("#4b3a52")
    em = nt.nodes.new("ShaderNodeEmission")
    grad = nt.nodes.new("ShaderNodeMix")
    grad.data_type = "RGBA"
    gz = nt.nodes.new("ShaderNodeMapRange")
    gz.inputs["From Min"].default_value = 0.3
    gz.inputs["From Max"].default_value = 1.0
    nt.links.new(sep.outputs[2], gz.inputs["Value"])
    nt.links.new(gz.outputs[0], grad.inputs["Factor"])
    grad.inputs["A"].default_value = hexc("#a99ab8")     # near the dune: lighter, more haze
    grad.inputs["B"].default_value = hexc("#7d7aa6")     # crown of the head: a touch deeper
    nt.links.new(grad.outputs["Result"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out_n.inputs["Surface"])
    me.materials.append(m)
    # ink contour: the same outline, a touch larger, just behind
    ink = ob.copy()
    ink.data = me.copy()
    ink.data.materials.clear()
    ink_m = bpy.data.materials.new("colossus_ink")
    ink_m.use_nodes = True
    nb = next(n for n in ink_m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    ink_m.node_tree.nodes.remove(nb)
    e2 = ink_m.node_tree.nodes.new("ShaderNodeEmission")
    e2.inputs["Color"].default_value = hexc("#4b3a52")
    ink_m.node_tree.links.new(e2.outputs[0], next(n for n in ink_m.node_tree.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
    ink.data.materials.append(ink_m)
    ob["ink"] = ink
    return ob


def far_layers():
    """Distant mesas in two haze layers (Monument Valley distance gradient, Arzach stepped mesas)."""
    rng = np.random.default_rng(5)
    for depth, col, g, top, var in ((45.0, "#b9a3b5", 2.0, 3.6, 0.7), (90.0, "#cdbcc6", 4.0, 6.4, 1.2)):
        pts = []
        x = -40.0
        while x < 46.0:
            gap = rng.uniform(1.5, 7.0)
            w = rng.uniform(4.0, 12.0)
            h = top + rng.uniform(-var, var)
            sl = rng.uniform(0.6, 1.4)
            pts += [(x, g), (x + gap, g), (x + gap + sl, h - 0.25), (x + gap + sl * 1.25, h), (x + gap + w - sl * 1.25, h),
                    (x + gap + w - sl, h - 0.3), (x + gap + w, g)]
            x += gap + w
        verts = [(-40.0, depth, -20.0)] + [(px, depth, pz) for px, pz in pts] + [(x, depth, -20.0)]
        me = bpy.data.meshes.new("far")
        me.from_pydata(verts, [], [list(range(len(verts)))])
        ob = bpy.data.objects.new("far", me)
        bpy.context.scene.collection.objects.link(ob)
        m = bpy.data.materials.new("far")
        m.use_nodes = True
        nb = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        m.node_tree.nodes.remove(nb)
        em = m.node_tree.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = hexc(col)
        m.node_tree.links.new(em.outputs[0], next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
        me.materials.append(m)


def god_eye(at, power):
    """The colossus' eye kindles with the light of every match: the power gauge."""
    bpy.ops.mesh.primitive_circle_add(vertices=24, radius=0.3, fill_type="NGON")
    e = bpy.context.active_object
    e.rotation_euler = (math.radians(90), 0, 0)
    e.scale = (1.5, 1.0, 0.75)
    e.location = at
    m = bpy.data.materials.new("eye")
    m.use_nodes = True
    nb = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    m.node_tree.nodes.remove(nb)
    em = m.node_tree.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = hexc("#ffb347")
    em.inputs["Strength"].default_value = 1.0 + 3.0 * power
    m.node_tree.links.new(em.outputs[0], next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
    e.data.materials.append(m)
    return e


# ------------------------------------------------------------------ world, light, camera
def world():
    w = bpy.data.worlds.new("sky")
    w.use_nodes = True
    nt = w.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_WORLD":
            nt.nodes.remove(n)
    out = next(n for n in nt.nodes if n.type == "OUTPUT_WORLD")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    # (Generated on the world = view direction; z is the elevation)
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 2.5
    noise.inputs["Detail"].default_value = 6.0
    nt.links.new(tc.outputs["Generated"], noise.inputs["Vector"])
    add = nt.nodes.new("ShaderNodeMath")
    add.operation = "MULTIPLY_ADD"
    nt.links.new(noise.outputs["Fac"], add.inputs[0])
    add.inputs[1].default_value = 0.12
    nt.links.new(sep.outputs[2], add.inputs[2])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position = 0.0
    cr.elements[0].color = hexc("#f7c98c")
    cr.elements[1].position = 0.34
    cr.elements[1].color = hexc("#3a5a9c")
    e = cr.elements.new(0.06)
    e.color = hexc("#eeae85")
    e = cr.elements.new(0.17)
    e.color = hexc("#a3a6c6")
    nt.links.new(add.outputs[0], ramp.inputs["Fac"])
    bl = nt.nodes.new("ShaderNodeTexNoise")
    bl.inputs["Scale"].default_value = 3.5
    bl.inputs["Detail"].default_value = 3.0
    nt.links.new(tc.outputs["Generated"], bl.inputs["Vector"])
    edge = nt.nodes.new("ShaderNodeMath")
    edge.operation = "SUBTRACT"
    edge.inputs[1].default_value = 0.52
    nt.links.new(bl.outputs["Fac"], edge.inputs[0])
    ab = nt.nodes.new("ShaderNodeMath")
    ab.operation = "ABSOLUTE"
    nt.links.new(edge.outputs[0], ab.inputs[0])
    rimm = nt.nodes.new("ShaderNodeMapRange")
    rimm.inputs["From Min"].default_value = 0.03
    rimm.inputs["From Max"].default_value = 0.0
    rimm.inputs["To Max"].default_value = 0.16
    nt.links.new(ab.outputs[0], rimm.inputs["Value"])
    pool = nt.nodes.new("ShaderNodeMapRange")
    pool.inputs["From Min"].default_value = 0.5
    pool.inputs["From Max"].default_value = 0.66
    pool.inputs["To Max"].default_value = 0.12
    nt.links.new(bl.outputs["Fac"], pool.inputs["Value"])
    dk = nt.nodes.new("ShaderNodeMath")
    dk.operation = "ADD"
    nt.links.new(rimm.outputs[0], dk.inputs[0])
    nt.links.new(pool.outputs[0], dk.inputs[1])
    wash = nt.nodes.new("ShaderNodeMix")
    wash.data_type = "RGBA"
    wash.blend_type = "MULTIPLY"
    nt.links.new(dk.outputs[0], wash.inputs["Factor"])
    nt.links.new(ramp.outputs["Color"], wash.inputs["A"])
    wash.inputs["B"].default_value = hexc("#7d6fa6")
    sky_bg = nt.nodes.new("ShaderNodeBackground")
    nt.links.new(wash.outputs["Result"], sky_bg.inputs["Color"])
    amb = nt.nodes.new("ShaderNodeBackground")
    amb.inputs["Color"].default_value = hexc("#8378b0")
    amb.inputs["Strength"].default_value = 0.9
    lp = nt.nodes.new("ShaderNodeLightPath")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(amb.outputs[0], mix.inputs[1])
    nt.links.new(sky_bg.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    bpy.context.scene.world = w


def sun():
    s = bpy.data.lights.new("sun", "SUN")
    s.energy = 4.6
    s.angle = math.radians(1.5)
    s.color = (1.0, 0.8, 0.6)
    ob = bpy.data.objects.new("sun", s)
    bpy.context.scene.collection.objects.link(ob)
    d = np.array(SUN_TO, float)
    d /= np.linalg.norm(d)
    import mathutils
    ob.rotation_euler = mathutils.Vector(d).to_track_quat("Z", "Y").to_euler()


def camera():
    cam = bpy.data.cameras.new("cam")
    cam.lens = 36.0 * CAM_D / 16.0
    cam.sensor_fit = "AUTO"
    centre_z = -((1280 / 2) - 210) / 80.0
    cam.shift_y = (centre_z - EYE_Z) / 16.0
    cam.clip_end = 400
    ob = bpy.data.objects.new("cam", cam)
    ob.location = (3.0, -0.4 - CAM_D, EYE_Z)
    ob.rotation_euler = (math.radians(90), 0, 0)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.scene.camera = ob


def build(mode="calm"):
    sb.reset()
    sc = bpy.context.scene
    rng = np.random.default_rng(20261207)
    meshes = load_stone_meshes()
    grid = stack_layout(rng)
    grid[5][3] = 6                                       # one of Apep's petrified scales
    breaking, glowing = set(), set()
    if mode in ("chain", "anim"):
        for c in (1, 2, 3):                 # the match breaking now: three ankhs
            grid[8][c] = 3
        breaking = {(8, 1), (8, 2), (8, 3)}
        for r in (9, 10, 11):               # the next link of the chain, already lit: three suns
            grid[r][4] = 0
        glowing = {(9, 4), (10, 4), (11, 4)}
        interior = mat_principled("raw", hexc("#d9c4a0"), 0.95)
    for r in range(12):
        for c in range(6):
            t = grid[r][c]
            if t < 0:
                continue
            kind = (NAMES + ["scale"])[t]
            if (r, c) in breaking and mode == "anim":
                animate_break(meshes, kind, r, c, rng, interior, 4 + 2 * c, 14 + 2 * c)
                continue
            if (r, c) in breaking:
                ctr = (c + 0.5, -0.3, -(r + 0.5))
                for k, me in enumerate(fracture(meshes[kind], 3, rng, interior)):
                    ob = bpy.data.objects.new("chunk", me)
                    bpy.context.scene.collection.objects.link(ob)
                    cen = sum((v.co for v in me.vertices), __import__("mathutils").Vector()) / max(1, len(me.vertices))
                    out_v = cen.normalized() if cen.length > 1e-4 else __import__("mathutils").Vector((0, -1, 0))
                    burst = 0.3 + rng.uniform(0.0, 0.35)
                    ob.location = (ctr[0] + out_v.x * burst, ctr[1] - 0.8 - rng.uniform(0, 1.6), ctr[2] + out_v.z * burst + 0.1)
                    ob.rotation_euler = tuple(rng.uniform(-0.9, 0.9, 3))
                    ob.scale = (0.9,) * 3
                    me.materials[0] = glow_material(me.materials[0], 3.0)
                light_streak((ctr[0], ctr[1] - 0.6, ctr[2]), (3.0, -0.4, 0.75), rng.uniform(0.35, 0.6))
                continue
            ob = place_stone(meshes, kind, r, c, rng)
            if mode == "anim" and c in (1, 2, 3) and r < 8 and grid[r][c] >= 0:
                f0 = 14 + 2 * c + 10
                z0 = -(r + 0.5)
                ob.keyframe_insert("location", frame=f0)
                ob.keyframe_insert("scale", frame=f0)
                for k in range(1, 7):
                    t = k / 6
                    ob.location.z = z0 - t * t
                    ob.keyframe_insert("location", frame=f0 + k)
                ob.scale = (0.98, 0.98, 0.8)
                ob.keyframe_insert("scale", frame=f0 + 7)
                ob.scale = (0.9, 0.9, 0.9)
                ob.keyframe_insert("scale", frame=f0 + 11)
            if (r, c) in glowing:
                ob.data = ob.data.copy()
                ob.data.materials[0] = glow_material(ob.data.materials[0], 2.2)
                ob.scale = (0.96,) * 3
                if mode == "anim":              # the next link of the chain kindles when the souls have flown
                    key_glow(ob.data.materials[0], [(0, 0.0), (34 + (11 - r) * 2, 0.0), (42 + (11 - r) * 2, 2.6), (59, 2.2)])
                    ob.scale = (0.9,) * 3
                    ob.keyframe_insert("scale", frame=36 + (11 - r) * 2)
                    ob.scale = (0.98,) * 3
                    ob.keyframe_insert("scale", frame=42 + (11 - r) * 2)
                    ob.scale = (0.94,) * 3
                    ob.keyframe_insert("scale", frame=48 + (11 - r) * 2)
    for c in range(6):                                    # the next row, still rising out of the sand
        place_stone(meshes, NAMES[int(rng.integers(0, 6))], 12, c, rng, y=-0.3)
    rock_lit = rock_material("rock", "#c48a63", "#b07856", "#6a4537", 0.3, shade_tint="#7b6aa6")
    rock_shade = rock_material("back", "#8a7290", "#7b6585", "#4c4060", 0.2, shade_tint="#8073a8", hatch=0.8,
                               lo=0.55, hi=0.85)
    back_wall(rock_shade)
    rock_mass("left", -0.02, -1, 3, rock_lit, [])
    rock_mass("right", 6.02, 1, 8, rock_lit, [(7.6, 2.4, 4.8), (6.55, 0.9, 1.3)])
    sand(sand_material())
    far_layers()
    if not PASSES:
        light_shafts(rng)
    # the dune that buries the sphinx up to the chest, hazed
    bpy.ops.mesh.primitive_plane_add(size=1.0)
    dn = bpy.context.active_object
    dn.scale = (160.0, 1.0, 1.0)
    dn.rotation_euler = (math.radians(90), 0, 0)
    dn.location = (3.0, 52.0, 0.0)
    dme = dn.data
    dme.materials.append(mat_principled("dune", hexc("#e7c39a"), 1.0))
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.subdivide(number_cuts=60)
    bpy.ops.object.mode_set(mode="OBJECT")
    co = np.empty(len(dme.vertices) * 3)
    dme.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    top = co[:, 1] > 0.0
    xx = co[:, 0] * 160.0 + 3.0
    co[:, 1] = np.where(top, 0.5 + 0.02 * np.sin(xx * 0.13) + 0.015 * np.sin(xx * 0.31 + 1.0) + np.clip((xx - 9.0) * -0.004, -0.02, 0.03), -4.0)
    dme.vertices.foreach_set("co", co.ravel())
    dme.update()
    dn.scale = (160.0, 1.0, 9.0)
    world()
    sun()
    camera()
    sc.render.resolution_x = 720
    sc.render.resolution_y = 1280
    sc.view_settings.view_transform = "Standard"
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except TypeError:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    return sc


def _select_only(obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]


def export_env(out_dir):
    """The well for Godot (glTF): rock strata joined per side with each slab's tint as a vertex colour, the back
    wall and sand decimated to a phone budget, the far mesa layers and the dune. Shading is redone in Godot."""
    build("calm")
    os.makedirs(out_dir, exist_ok=True)
    keep = ("left", "right", "back", "sand", "far", "Plane")
    for ob in list(bpy.data.objects):
        if ob.type in ("MESH", "CURVE") and not ob.name.startswith(keep):
            bpy.data.objects.remove(ob)
    out = []
    for side in ("left", "right"):
        obs = [o for o in bpy.data.objects if o.name.startswith(side)]
        for o in obs:
            _select_only([o])
            for md in list(o.modifiers):
                bpy.ops.object.modifier_apply(modifier=md.name)
            me = o.data
            ca = me.color_attributes.new("tint", "FLOAT_COLOR", "POINT")
            t = float(o.get("tint", 0.5))
            ca.data.foreach_set("color", [t, t, t, 1.0] * len(me.vertices))
            me.color_attributes.active_color = ca
            me.color_attributes.render_color_index = me.color_attributes.active_color_index
        _select_only(obs)
        bpy.ops.object.join()
        j = bpy.context.active_object
        j.name = "rock_" + side
        out.append(j)
    for name, ratio in (("back", 0.12), ("sand", 0.3)):
        o = bpy.data.objects[name]
        _select_only([o])
        dec = o.modifiers.new("dec", "DECIMATE")
        dec.ratio = ratio
        bpy.ops.object.modifier_apply(modifier="dec")
        out.append(o)
    fars = [o for o in bpy.data.objects if o.name.startswith("far")]
    for k, o in enumerate(fars):
        o.name = f"far_{k}"
        out.append(o)
    dune = bpy.data.objects.get("Plane")
    if dune:
        dune.name = "dune"
        out.append(dune)
    _select_only(out)
    path = os.path.join(out_dir, "well.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True)
    print("exported", path, [o.name for o in out])


def export_chunks(out_dir):
    """Pre-fractured chunks for every stone (cheap 3D breakage in game): 8 pieces each, origin at the piece's
    centre, painted surface + raw limestone interior as two materials."""
    import mathutils
    sb.reset()
    meshes = load_stone_meshes()
    interior = mat_principled("raw", hexc("#d9c4a0"), 0.95)
    rng = np.random.default_rng(77)
    obs = []
    for kind in NAMES + ["scale"]:
        for k, me in enumerate(fracture(meshes[kind], 3, rng, interior)):
            c = sum((v.co for v in me.vertices), mathutils.Vector()) / max(1, len(me.vertices))
            me.transform(mathutils.Matrix.Translation(-c))
            me.materials[1] = interior
            ob = bpy.data.objects.new(f"chunk_{kind}_{k}", me)
            bpy.context.scene.collection.objects.link(ob)
            ob.location = c
            obs.append(ob)
    _select_only(obs)
    path = os.path.join(out_dir, "chunks.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_materials="EXPORT", export_normals=True, export_texcoords=True, export_image_format="NONE")
    print("exported", path, len(obs))


def _box(a, r, axis):
    c = np.cumsum(np.pad(a, [(r + 1, r) if i == axis else (0, 0) for i in range(a.ndim)], mode="edge"), axis=axis)
    hi = np.take(c, np.arange(2 * r + 1, c.shape[axis]), axis=axis)
    lo = np.take(c, np.arange(0, c.shape[axis] - 2 * r - 1), axis=axis)
    return (hi - lo) / (2 * r + 1)


def bloom(exr, out):
    """Light above 1.0 (glyph fire, souls) spills into a warm halo; everything else is untouched."""
    img = bpy.data.images.load(exr)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    rgb = px[:, :, :3]
    lum = rgb.max(axis=2, keepdims=True)
    hot = rgb * np.clip(lum - 0.95, 0, None) / np.maximum(lum, 1e-4)
    halo = np.zeros_like(hot)
    for r, wgt in ((4, 0.6), (12, 0.5), (30, 0.4)):
        b = hot
        for _ in range(3):
            b = _box(_box(b, r, 0), r, 1)
        halo += b * wgt
    rgb = rgb + halo * np.array([1.0, 0.85, 0.55], np.float32)
    yy, xx = np.mgrid[0:h, 0:w]
    rr = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
    rgb = rgb * (1.0 - 0.18 * np.clip(rr - 0.75, 0, 1) ** 1.5)[:, :, None]
    rgb = np.clip(rgb, 0, 1)
    srgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.power(rgb, 1 / 2.4) - 0.055)
    o = bpy.data.images.new("out", w, h, alpha=False)
    o.pixels.foreach_set(np.concatenate([srgb, np.ones((h, w, 1))], 2).astype(np.float32).ravel())
    o.filepath_raw = out
    o.file_format = "PNG"
    o.save()


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    out = os.path.abspath(args[0])
    if len(args) > 1 and args[1] in ("export_env", "export_chunks"):
        (export_env if args[1] == "export_env" else export_chunks)(out)
        sys.exit(0)
    sc = build(args[1] if len(args) > 1 else "calm")
    if len(args) > 1 and args[1] == "anim":
        vl = bpy.context.view_layer
        for pn in ("use_pass_z", "use_pass_normal", "use_pass_diffuse_color", "use_pass_diffuse_direct",
                   "use_pass_diffuse_indirect", "use_pass_emit", "use_pass_environment", "use_pass_glossy_direct",
                   "use_pass_glossy_color"):
            setattr(vl, pn, True)
        sc.frame_start = 0
        sc.frame_end = int(os.environ.get("EG_FRAMES", "60")) - 1
        sc.render.fps = 24
        sc.render.resolution_percentage = 75
        sc.render.image_settings.media_type = "MULTI_LAYER_IMAGE"
        sc.render.image_settings.file_format = "OPEN_EXR_MULTILAYER"
        sc.render.image_settings.color_depth = "16"
        sc.render.filepath = out + "/f####"
        bpy.ops.render.render(animation=True)
        print("rendered", out)
        sys.exit(0)
    exr = out.replace(".png", ".exr")
    sc.render.image_settings.file_format = "OPEN_EXR"
    sc.render.filepath = exr
    bpy.ops.render.render(write_still=True)
    bloom(exr, out)
    print("rendered", out)
