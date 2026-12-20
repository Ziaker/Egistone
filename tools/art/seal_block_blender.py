"""Negative seal block - three visual prototypes (Egistone, 2026-12-19).

Creator's brief for block #2: "Bloco de selo. Este bloco pode ser destruido tocando 6 vezes, ele proibe o jogador
de realizar qualquer magia, alem de ter um efeito visual encima dos icones de magias que indica que estao seladas."
Following docs/decisions.md, this first step shows three visual ideas for the block itself on the real game stones:

  A  "Lacre de Cera"   deep carmine wax seal stamped over a carmine ribbon that wraps the block (shen ring imprint);
  B  "Grilhao de Bronze" two dark bronze bands with rivets and a central bronze lock plate (shen ring);
  C  "Bulla de Argila"  a lumpy earth-clay slab pressed over the face, tied by crossed hemp ropes, stamped with rings.

Each option is a still scene with three blocks (sun, eye, scarab) at 0, 3 and 5 taps (the 6th tap breaks the seal).

Run inside Blender MCP:
    p = r'...\\tools\\art\\seal_block_blender.py'
    exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), {'__file__': p, '__name__': 'seal_builder'})
    build_still('A'); build_still('B'); build_still('C')
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# reuse the studio / stone helpers from the sand block prototypes (no side effects: it only defines functions)
_p = os.path.join(REPO, "tools", "art", "sand_block_blender.py")
_g = {"__file__": _p, "__name__": "sand_helpers"}
exec(compile(open(_p, encoding="utf-8").read(), _p, "exec"), _g)
clear_scene = _g["clear_scene"]
activate = _g["activate"]
node_math = _g["node_math"]
node_mix = _g["node_mix"]
node_maprange = _g["node_maprange"]
node_noise = _g["node_noise"]
node_bump = _g["node_bump"]
stone_material = _g["stone_material"]
import_stone = _g["import_stone"]
make_box = _g["make_box"]
make_crust_chunk = _g["make_crust_chunk"]
setup_studio = _g["setup_studio"]
render_still = _g["render_still"]
OUT_DIR = os.path.join(REPO, "docs", "art-previews", "bloco-selo-3-opcoes-2026-12-19")
XS = [-1.18, 0.0, 1.18]
KINDS = ["sun", "eye", "scarab"]
TAPS = [0, 3, 5]


# ------------------------------------------------------------------ materials

def principled(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    return mat, mat.node_tree, mat.node_tree.nodes["Principled BSDF"]


def wax_material(name="WaxSeal", bright=False):
    mat, nt, bsdf = principled(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n1 = node_noise(nt, tc.outputs["Object"], 7.0, 4.0, 0.6)
    n2 = node_noise(nt, tc.outputs["Object"], 46.0, 2.0, 0.65)
    lo = (0.24, 0.016, 0.012, 1.0) if bright else (0.15, 0.008, 0.006, 1.0)
    hi = (0.44, 0.030, 0.022, 1.0) if bright else (0.28, 0.018, 0.012, 1.0)
    col = node_mix(nt, n1, lo, hi)
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.38
    bsdf.inputs["Specular IOR Level"].default_value = 0.55
    nt.links.new(node_bump(nt, n2, 0.25, 0.012), bsdf.inputs["Normal"])
    return mat


def ribbon_material(name="RibbonCarmine"):
    mat, nt, bsdf = principled(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n1 = node_noise(nt, tc.outputs["Object"], 9.0, 3.0, 0.6)
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    nt.links.new(tc.outputs["Object"], wave.inputs["Vector"])
    wave.inputs["Scale"].default_value = 34.0
    wave.inputs["Distortion"].default_value = 1.2
    col = node_mix(nt, n1, (0.13, 0.006, 0.005, 1.0), (0.26, 0.014, 0.010, 1.0))
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    nt.links.new(node_bump(nt, wave.outputs["Fac"], 0.25, 0.008), bsdf.inputs["Normal"])
    return mat


def rope_material(name="HempRope"):
    mat, nt, bsdf = principled(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n1 = node_noise(nt, tc.outputs["Object"], 12.0, 4.0, 0.65)
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'DIAGONAL'
    nt.links.new(tc.outputs["Object"], wave.inputs["Vector"])
    wave.inputs["Scale"].default_value = 22.0
    wave.inputs["Distortion"].default_value = 2.0
    col = node_mix(nt, n1, (0.11, 0.06, 0.018, 1.0), (0.27, 0.16, 0.055, 1.0))
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', wave.outputs["Fac"], 0.6), n1)
    nt.links.new(node_bump(nt, h, 0.7, 0.02), bsdf.inputs["Normal"])
    return mat


def bronze_material(name="BronzeDark", bright=False):
    mat, nt, bsdf = principled(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n1 = node_noise(nt, tc.outputs["Object"], 6.0, 4.0, 0.62)
    n2 = node_noise(nt, tc.outputs["Object"], 40.0, 2.0, 0.65)
    if bright:
        lo, hi, pat = (0.22, 0.12, 0.028, 1.0), (0.48, 0.30, 0.07, 1.0), (0.07, 0.16, 0.11, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.92
        bsdf.inputs["Roughness"].default_value = 0.30
    else:
        lo, hi, pat = (0.036, 0.024, 0.010, 1.0), (0.085, 0.055, 0.020, 1.0), (0.035, 0.12, 0.095, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.85
        bsdf.inputs["Roughness"].default_value = 0.44
    col = node_mix(nt, n1, lo, hi)
    col = node_mix(nt, node_maprange(nt, n2, 0.60, 0.85, 0.0, 0.45), col, pat)
    nt.links.new(col, bsdf.inputs["Base Color"])
    nt.links.new(node_bump(nt, n2, 0.35, 0.010), bsdf.inputs["Normal"])
    return mat


def clay_material(name="ClayBulla", dark=False):
    mat, nt, bsdf = principled(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n1 = node_noise(nt, tc.outputs["Object"], 5.5, 5.0, 0.62)
    n2 = node_noise(nt, tc.outputs["Object"], 38.0, 3.0, 0.68)
    if dark:
        lo, hi = (0.13, 0.07, 0.030, 1.0), (0.27, 0.155, 0.070, 1.0)
    else:
        lo, hi = (0.24, 0.14, 0.065, 1.0), (0.50, 0.32, 0.16, 1.0)
    col = node_mix(nt, n1, lo, hi)
    col = node_mix(nt, node_maprange(nt, n2, 0.62, 0.86, 0.0, 0.35), col, (0.62, 0.44, 0.25, 1.0))
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.95
    nt.links.new(node_bump(nt, n2, 0.55, 0.02), bsdf.inputs["Normal"])
    return mat


def crack_material(name="Crack", col=(0.015, 0.004, 0.003, 1.0)):
    mat, nt, bsdf = principled(name)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = 0.85
    return mat


def blank_stone_material(name="BlankStone", tint=(0.62, 0.60, 0.55)):
    """Universal block: unpainted neutral-grey limestone, NO glyph (the creator: "nao compartilha figura ou cor")."""
    mat, nt, bsdf = principled(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n1 = node_noise(nt, tc.outputs["Object"], 4.5, 5.0, 0.62)
    n2 = node_noise(nt, tc.outputs["Object"], 38.0, 3.0, 0.68)
    lo = (tint[0] * 0.52, tint[1] * 0.51, tint[2] * 0.49, 1.0)
    hi = (tint[0] * 1.08, tint[1] * 1.06, tint[2] * 1.02, 1.0)
    col = node_mix(nt, n1, lo, hi)
    col = node_mix(nt, node_maprange(nt, n2, 0.62, 0.86, 0.0, 0.35), col, (tint[0] * 0.32, tint[1] * 0.32, tint[2] * 0.31, 1.0))
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.82
    nt.links.new(node_bump(nt, n2, 0.45, 0.018), bsdf.inputs["Normal"])
    return mat


def import_blank_stone(name, loc):
    """The real game tile mesh (beveled, chipped carved stone) with a blank neutral-grey material: no glyph, no symbol colour."""
    ob = import_stone("sun", name, loc)
    ob.data.materials.clear()
    ob.data.materials.append(blank_stone_material("BlankStone_" + name))
    return ob


# ------------------------------------------------------------------ geometry helpers

def add_cyl(name, r, depth, loc, mat, rot=(math.radians(90), 0.0, 0.0), verts=28):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    activate(ob)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if mat is not None:
        ob.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return ob


def add_torus(name, R, r, loc, mat, rot=(math.radians(90), 0.0, 0.0), segs=40):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=segs, minor_segments=10,
                                     location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    activate(ob)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if mat is not None:
        ob.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return ob


def add_sphere(name, r, loc, mat, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=r, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = scale
    activate(ob)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if mat is not None:
        ob.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return ob


def add_cracks(prefix, cx, y, cz, specs, mat, depth=0.005, thickness=0.013):
    """Crack lines in the face plane (XZ): each spec = (angle, radius_offset, length, extra_z). Returns the boxes."""
    out = []
    for i, (ang, off, length, dz) in enumerate(specs):
        bx = cx + math.cos(ang) * off
        bz = cz + math.sin(ang) * off + dz
        b = make_box("%s_%d" % (prefix, i), (length * 0.5, depth * 0.5, thickness * 0.5), (bx, y, bz), mat)
        b.rotation_euler = (0.0, -ang, 0.0)
        out.append(b)
    return out


def radial_cracks(n, r0, r1, seed=1.0, jitter=0.35, start_angle=0.0):
    out = []
    for k in range(n):
        a = start_angle + k * math.tau / float(n) + jitter * math.sin(k * 2.7 + seed)
        mid = (r0 + r1) * 0.5
        out.append((a, mid, (r1 - r0), 0.0))
    return out


def add_shard(name, half, loc, rot, mat):
    b = make_box(name, half, loc, mat, bevel=0.01)
    b.rotation_euler = Euler(rot, 'XYZ')
    return b


# ------------------------------------------------------------------ Option A: Lacre de Cera

def build_wax_block(name, kind, loc, taps, wax, wax_b, ribbon, crack):
    x0, y0, z0 = loc
    stone = import_blank_stone(name, loc)
    # carmine ribbon wrapping the block vertically (front strip + top + bottom + back)
    make_box(name + "_ribF", (0.135, 0.012, 0.50), (x0, y0 - 0.243, z0), ribbon, bevel=0.006)
    make_box(name + "_ribT", (0.135, 0.255, 0.012), (x0, y0, z0 + 0.512), ribbon, bevel=0.006)
    make_box(name + "_ribB", (0.135, 0.255, 0.012), (x0, y0, z0 - 0.512), ribbon, bevel=0.006)
    # wax seal: irregular thick disc over the ribbon, rim + shen-ring imprint + drips
    seal = add_cyl(name + "_seal", 0.21, 0.045, (x0, y0 - 0.268, z0), wax, verts=44)
    for v in seal.data.vertices:
        rr = math.hypot(v.co.x, v.co.z)
        if rr > 0.16:
            ang = math.atan2(v.co.z, v.co.x)
            k = 1.0 + 0.055 * math.sin(ang * 3.0 + 1.1) + 0.035 * math.sin(ang * 7.0 + 2.3)
            v.co.x *= k
            v.co.z *= k
    add_torus(name + "_rim", 0.152, 0.012, (x0, y0 - 0.293, z0), wax_b)
    add_torus(name + "_shen", 0.070, 0.013, (x0, y0 - 0.296, z0 + 0.022), wax_b, segs=32)
    make_box(name + "_shenBar", (0.060, 0.012, 0.014), (x0, y0 - 0.296, z0 - 0.078), wax_b, bevel=0.005)
    add_sphere(name + "_drip1", 0.05, (x0 - 0.145, y0 - 0.262, z0 - 0.185), wax, scale=(1.0, 0.5, 1.5))
    add_sphere(name + "_drip2", 0.04, (x0 + 0.155, y0 - 0.262, z0 - 0.165), wax, scale=(0.9, 0.5, 1.6))
    # cracks grow with the taps: 3 taps = 4 cracks; 5 taps = 8 cracks + split gap + a broken wax piece at the foot
    if taps >= 3:
        add_cracks(name + "_crk", x0, y0 - 0.299, z0, radial_cracks(4, 0.03, 0.21, seed=1.0), crack, depth=0.006, thickness=0.014)
    if taps >= 5:
        add_cracks(name + "_crk2", x0, y0 - 0.299, z0, radial_cracks(8, 0.05, 0.24, seed=2.6, jitter=0.5, start_angle=0.4),
                   crack, depth=0.006, thickness=0.014)
        split = make_box(name + "_split", (0.245, 0.008, 0.010), (x0, y0 - 0.300, z0 + 0.01), crack)
        split.rotation_euler = (0.0, 0.25, 0.0)
        add_shard(name + "_waxShard", (0.07, 0.025, 0.05), (x0 + 0.42, y0 - 0.58, z0 - 0.49), (0.2, 0.5, 0.3), wax)
    return stone


def build_wax_still():
    clear_scene()
    setup_studio(video=False)
    wax = wax_material("WaxSeal_A")
    wax_b = wax_material("WaxSealBright_A", bright=True)
    ribbon = ribbon_material("Ribbon_A")
    crack = crack_material("WaxCrack_A")
    for i in range(3):
        build_wax_block("WaxBlock%d" % i, KINDS[i], (XS[i], 0.0, 0.0), TAPS[i], wax, wax_b, ribbon, crack)
    bpy.context.scene.frame_set(1)


# ------------------------------------------------------------------ Option B: Grilhao de Bronze

def build_bronze_block(name, kind, loc, taps, bronze, bronze_b, crack):
    x0, y0, z0 = loc
    stone = import_blank_stone(name, loc)
    # two horizontal bands wrapping the block (front + sides) with rivets
    for bi, bz in enumerate((0.29, -0.29)):
        make_box("%s_bandF%d" % (name, bi), (0.515, 0.016, 0.065), (x0, y0 - 0.248, z0 + bz), bronze, bevel=0.012)
        make_box("%s_bandL%d" % (name, bi), (0.016, 0.245, 0.065), (x0 - 0.514, y0, z0 + bz), bronze, bevel=0.012)
        make_box("%s_bandR%d" % (name, bi), (0.016, 0.245, 0.065), (x0 + 0.514, y0, z0 + bz), bronze, bevel=0.012)
        for ri, rx in enumerate((-0.36, -0.18, 0.18, 0.36)):
            if taps >= 3 and bi == 0 and ri == 1:
                continue   # a rivet popped out after 3 taps
            if taps >= 5 and bi == 1 and ri == 2:
                continue
            add_sphere("%s_riv%d_%d" % (name, bi, ri), 0.030, (x0 + rx, y0 - 0.272, z0 + bz), bronze_b,
                       scale=(1.0, 0.55, 1.0))
    # vertical strap behind the lock plate joining the two bands
    make_box(name + "_strap", (0.035, 0.012, 0.30), (x0, y0 - 0.246, z0), bronze, bevel=0.008)
    # central bronze lock plate with rim and shen ring
    make_box(name + "_plate", (0.20, 0.022, 0.20), (x0, y0 - 0.260, z0), bronze, bevel=0.055)
    add_torus(name + "_rim", 0.156, 0.014, (x0, y0 - 0.287, z0), bronze_b)
    add_torus(name + "_shen", 0.074, 0.014, (x0, y0 - 0.289, z0 + 0.024), bronze_b, segs=32)
    make_box(name + "_shenBar", (0.062, 0.013, 0.015), (x0, y0 - 0.289, z0 - 0.076), bronze_b, bevel=0.005)
    # cracks on bands / plate
    if taps >= 3:
        add_cracks(name + "_crkP", x0, y0 - 0.290, z0, radial_cracks(3, 0.06, 0.24, seed=1.4, jitter=0.4), crack, depth=0.006, thickness=0.012)
        c1 = make_box(name + "_crkB0", (0.10, 0.004, 0.008), (x0 - 0.34, y0 - 0.268, z0 + 0.29), crack)
        c1.rotation_euler = (0.0, 0.5, 0.0)
    if taps >= 5:
        add_cracks(name + "_crkP2", x0, y0 - 0.290, z0, radial_cracks(6, 0.08, 0.27, seed=3.1, jitter=0.5, start_angle=0.35), crack, depth=0.006, thickness=0.012)
        split = make_box(name + "_split", (0.25, 0.008, 0.011), (x0, y0 - 0.291, z0 - 0.005), crack)
        split.rotation_euler = (0.0, -0.35, 0.0)
        c2 = make_box(name + "_crkB1", (0.12, 0.005, 0.010), (x0 + 0.28, y0 - 0.268, z0 - 0.29), crack)
        c2.rotation_euler = (0.0, -0.55, 0.0)
        add_shard(name + "_brShard", (0.08, 0.020, 0.055), (x0 + 0.44, y0 - 0.58, z0 - 0.49), (0.15, 0.4, 0.2), bronze)
    return stone


def build_bronze_still():
    clear_scene()
    setup_studio(video=False)
    bronze = bronze_material("Bronze_B")
    bronze_b = bronze_material("BronzeBright_B", bright=True)
    crack = crack_material("IronCrack_B", (0.008, 0.007, 0.006, 1.0))
    for i in range(3):
        build_bronze_block("BronzeBlock%d" % i, KINDS[i], (XS[i], 0.0, 0.0), TAPS[i], bronze, bronze_b, crack)
    bpy.context.scene.frame_set(1)


# ------------------------------------------------------------------ Option C: Bulla de Argila


def _jag(p0, p1, n, amp, seed):
    """Jagged polyline points between p0 and p1 (perpendicular zigzag)."""
    out = []
    dx, dz = p1[0] - p0[0], p1[1] - p0[1]
    L = math.hypot(dx, dz) or 1.0
    nx, nz = -dz / L, dx / L
    for i in range(1, n):
        t = i / float(n)
        off = amp * math.sin(i * 2.3 + seed) * (0.65 + 0.35 * math.sin(i * 1.1 + seed * 2.0))
        out.append((p0[0] + dx * t + nx * off, p0[1] + dz * t + nz * off))
    return out


def seal_piece_polys():
    """Three big irregular stone pieces (top, bottom-left, bottom-right) whose shared jagged borders are real cracks
    running through the whole block face and edges (creator: the block itself must crack, visibly)."""
    A = (-0.5, 0.0)
    X = (0.05, 0.05)
    B = (0.5, 0.11)
    C = (0.02, -0.5)
    h1 = [A] + _jag(A, X, 5, 0.034, 1.0) + [X]
    h2 = [X] + _jag(X, B, 5, 0.032, 2.0) + [B]
    h = h1 + h2[1:]
    v = [X] + _jag(X, C, 6, 0.036, 3.0) + [C]
    top = [(-0.5, 0.5), (0.5, 0.5)] + list(reversed(h))
    bl = h1 + v[1:] + [(-0.5, -0.5)]
    br = h2 + [(0.5, -0.5)] + list(reversed(v[1:]))
    return [top, bl, br]


def make_prism(name, poly_xz, mat, y0=-0.232, y1=0.232, bevel=0.020):
    """Extruded stone piece from an XZ polygon (front face at y0, back at y1), beveled edges."""
    bm = bmesh.new()
    front = [bm.verts.new((x, y0, z)) for (x, z) in poly_xz]
    back = [bm.verts.new((x, y1, z)) for (x, z) in poly_xz]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    n = len(poly_xz)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([front[i], front[j], back[j], back[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    activate(ob)
    bev = ob.modifiers.new("bev", "BEVEL")
    bev.width = bevel
    bev.segments = 2
    bpy.ops.object.modifier_apply(modifier=bev.name)
    ob.data.materials.append(mat)
    return ob


PIECE_STEPS = [0.0, 0.028, 0.055, 0.090, 0.130, 0.170]
PIECE_ROTS = [0.0, 0.014, 0.028, 0.050, 0.075, 0.100]


def _piece_offsets(taps):
    """Outward shift / tilt of the three stone pieces: 0 taps = tight; 3 taps = open gaps; 5 taps = wide gaps."""
    k = max(0, min(5, int(taps)))
    d, r = PIECE_STEPS[k], PIECE_ROTS[k]
    return [((0.0, 0.0, d), (0.0, r, 0.0)),
            ((-0.8 * d, 0.0, -0.6 * d), (0.0, 0.8 * r, 0.0)),
            ((0.8 * d, 0.0, -0.6 * d), (0.0, -0.8 * r, 0.0))]


def build_seal_pieces(name, loc, taps, mat):
    """The universal grey stone block as 3 cracking pieces (no glyph, no symbol colour)."""
    x0, y0, z0 = loc
    polys = seal_piece_polys()
    offs = _piece_offsets(taps)
    out = []
    for i, poly in enumerate(polys):
        ob = make_prism("%s_piece%d" % (name, i), poly, mat)
        (ox, oy, oz), (rx, ry, rz) = offs[i]
        ob.location = (x0 + ox, y0 + oy, z0 + oz)
        ob.rotation_euler = (rx, ry, rz)
        out.append(ob)
    return out


def add_crack_path(prefix, cx, y, cz, pts, mat, w0=0.018, w1=0.004, depth=0.005):
    """Tapered jagged crack lying flush on the surface, through points pts = [(x, z), ...] relative to (cx, cz)."""
    out = []
    n = len(pts) - 1
    for i in range(n):
        ax, az = pts[i]
        bx, bz = pts[i + 1]
        dx, dz = bx - ax, bz - az
        L = math.hypot(dx, dz)
        if L < 1e-4:
            continue
        t = i / float(max(1, n - 1))
        w = w0 * (1.0 - t) + w1 * t
        b = make_box("%s_%d" % (prefix, i), (L * 0.56, depth * 0.5, w * 0.5),
                     (cx + (ax + bx) * 0.5, y, cz + (az + bz) * 0.5), mat, bevel=min(0.003, w * 0.3))
        b.rotation_euler = (0.0, -math.atan2(dz, dx), 0.0)
        out.append(b)
    return out


def radial_crack_paths(count, r0, r1, seed=1.0, jitter=0.45, start_angle=0.0, branch=True):
    """Jagged radial crack polylines (relative x,z) from r0 to r1 around the seal; optional short forks."""
    paths = []
    for k in range(count):
        ang = start_angle + 2.0 * math.pi * k / float(count) + jitter * 0.55 * math.sin(k * 2.7 + seed * 3.1)
        L = r1 - r0
        p = [(math.cos(ang) * r0, math.sin(ang) * r0)]
        segs = 5
        for i in range(1, segs + 1):
            t = i / float(segs)
            r = r0 + L * t
            lat = 0.030 * math.sin(i * 2.1 + k * 1.7 + seed) * (0.55 + 0.45 * t)
            a = ang + lat / max(0.05, r)
            p.append((math.cos(a) * r, math.sin(a) * r))
        paths.append(p)
        if branch and k % 2 == 0:
            bx, bz = p[2]
            b_ang = ang + (0.75 if k % 4 == 0 else -0.75)
            q = [(bx, bz)]
            for i in range(1, 4):
                rr = 0.055 * i / 3.0
                lat = 0.012 * math.sin(i * 2.3 + k)
                q.append((bx + math.cos(b_ang) * rr - math.sin(b_ang) * lat, bz + math.sin(b_ang) * rr + math.cos(b_ang) * lat))
            paths.append(q)
    return paths


def build_clay_block(name, kind, loc, taps, clay, clay_d, rope, crack, stone_mat):
    x0, y0, z0 = loc
    pieces = build_seal_pieces(name, loc, taps, stone_mat)
    # crossed hemp ropes behind the clay slab (ends show around the slab)
    add_cyl(name + "_ropeV", 0.030, 1.04, (x0, y0 - 0.250, z0), rope, rot=(0.0, 0.0, 0.0))
    add_cyl(name + "_ropeH", 0.030, 1.04, (x0, y0 - 0.250, z0), rope, rot=(0.0, math.radians(90), 0.0))
    # lumpy clay slab pressed over the face
    make_crust_chunk(name + "_clay", [((0.35, 0.036, 0.35), (0.0, 0.0, 0.0))], clay,
                     (x0, y0 - 0.262, z0), seed=1.0 + taps)
    # stamped seal impression: two pressed rings + shen bar + boss (darker clay)
    add_torus(name + "_ring1", 0.150, 0.022, (x0, y0 - 0.306, z0), clay_d)
    add_torus(name + "_ring2", 0.078, 0.020, (x0, y0 - 0.308, z0 + 0.020), clay_d, segs=32)
    make_box(name + "_bar", (0.070, 0.018, 0.022), (x0, y0 - 0.308, z0 - 0.088), clay_d, bevel=0.008)
    add_sphere(name + "_boss", 0.040, (x0, y0 - 0.306, z0 + 0.020), clay_d, scale=(1.0, 0.5, 1.0))
    # cracks across the clay slab: jagged, tapered, flush on the clay surface (not rods standing proud)
    cy = y0 - 0.305
    if taps >= 3:
        for ci, pts in enumerate(radial_crack_paths(4, 0.19, 0.335, seed=1.2, jitter=0.45, start_angle=0.5)):
            add_crack_path("%s_crk%d" % (name, ci), x0, cy, z0, pts, crack, w0=0.020, w1=0.006)
    if taps >= 5:
        for ci, pts in enumerate(radial_crack_paths(7, 0.17, 0.340, seed=2.4, jitter=0.55, start_angle=0.2)):
            add_crack_path("%s_crkB%d" % (name, ci), x0, cy, z0, pts, crack, w0=0.024, w1=0.007)
        add_shard(name + "_clayShard", (0.085, 0.035, 0.06), (x0 + 0.44, y0 - 0.58, z0 - 0.49), (0.2, 0.5, 0.3), clay)
        add_shard(name + "_stoneChip", (0.085, 0.03, 0.065), (x0 - 0.42, y0 - 0.60, z0 - 0.49), (0.25, 0.4, 0.35), stone_mat)
    return pieces


def build_clay_still():
    clear_scene()
    setup_studio(video=False)
    clay = clay_material("Clay_C")
    clay_d = clay_material("ClayDark_C", dark=True)
    rope = rope_material("Rope_C")
    crack = crack_material("ClayCrack_C", (0.03, 0.014, 0.006, 1.0))
    stone_mat = blank_stone_material("BlankStone_C")
    for i in range(3):
        build_clay_block("ClayBlock%d" % i, KINDS[i], (XS[i], 0.0, 0.0), TAPS[i], clay, clay_d, rope, crack, stone_mat)
    bpy.context.scene.frame_set(1)


BUILDERS = {"A": build_wax_still, "B": build_bronze_still, "C": build_clay_still}


# ------------------------------------------------------------------ videos: 5 taps crack the seal, the 6th breaks it

TAP_F = [16, 30, 44, 58, 72]
BREAK_F = 88
END_F = 116


def key_scale(ob, f, s):
    ob.scale = Vector(s)
    ob.keyframe_insert(data_path="scale", frame=f)


def key_loc(ob, f, loc):
    ob.location = Vector(loc)
    ob.keyframe_insert(data_path="location", frame=f)


def key_rot(ob, f, rot):
    ob.rotation_euler = Euler(rot, 'XYZ')
    ob.keyframe_insert(data_path="rotation_euler", frame=f)


def reveal(objs, f):
    for ob in objs:
        key_scale(ob, 1, (0.001, 0.001, 0.001))
        key_scale(ob, f - 1, (0.001, 0.001, 0.001))
        key_scale(ob, f + 2, (1.18, 1.18, 1.18))
        key_scale(ob, f + 4, (1.0, 1.0, 1.0))


def fall(ob, f0, f1, loc1, rot1, s0=1.0, s1=0.001):
    l0 = ob.location.copy()
    r0 = tuple(ob.rotation_euler)
    key_loc(ob, f0, l0)
    key_rot(ob, f0, r0)
    key_scale(ob, f0, (s0, s0, s0))
    key_loc(ob, f1, loc1)
    key_rot(ob, f1, rot1)
    key_scale(ob, f1, (s1, s1, s1))


def block_taps(stone, break_f=BREAK_F):
    key_scale(stone, 1, (1, 1, 1))
    key_loc(stone, 1, (0, 0, 0))
    for f in TAP_F:
        key_scale(stone, f, (1, 1, 1))
        key_scale(stone, f + 2, (1.045, 1.03, 0.94))
        key_scale(stone, f + 5, (1, 1, 1))
    key_scale(stone, break_f, (1, 1, 1))
    key_loc(stone, break_f, (0, 0, 0))
    key_scale(stone, break_f + 4, (1.04, 1.04, 0.86))
    key_scale(stone, break_f + 15, (0.92, 0.92, 0.10))
    key_loc(stone, break_f + 15, (0, 0, -0.44))
    key_scale(stone, break_f + 17, (0.001, 0.001, 0.001))
    key_loc(stone, break_f + 17, (0, 0, -0.47))


def _video_scene():
    clear_scene()
    sc = setup_studio(video=True)
    sc.frame_start = 1
    sc.frame_end = END_F
    return sc


def build_wax_video():
    _video_scene()
    wax = wax_material("WaxSeal_VA")
    wax_b = wax_material("WaxSealBright_VA", bright=True)
    ribbon = ribbon_material("Ribbon_VA")
    crack = crack_material("WaxCrack_VA")
    stone = import_blank_stone("SealBlock", (0, 0, 0))
    block_taps(stone)
    parts = []
    parts.append(make_box("ribF", (0.135, 0.012, 0.50), (0, -0.243, 0), ribbon, bevel=0.006))
    parts.append(make_box("ribT", (0.135, 0.255, 0.012), (0, 0, 0.512), ribbon, bevel=0.006))
    parts.append(make_box("ribB", (0.135, 0.255, 0.012), (0, 0, -0.512), ribbon, bevel=0.006))
    seal = add_cyl("seal", 0.21, 0.045, (0, -0.268, 0), wax, verts=44)
    for v in seal.data.vertices:
        rr = math.hypot(v.co.x, v.co.z)
        if rr > 0.16:
            ang = math.atan2(v.co.z, v.co.x)
            k = 1.0 + 0.055 * math.sin(ang * 3.0 + 1.1) + 0.035 * math.sin(ang * 7.0 + 2.3)
            v.co.x *= k
            v.co.z *= k
    rim = add_torus("rim", 0.152, 0.012, (0, -0.293, 0), wax_b)
    shen = add_torus("shen", 0.070, 0.013, (0, -0.296, 0.022), wax_b, segs=32)
    bar = make_box("shenBar", (0.060, 0.012, 0.014), (0, -0.296, -0.078), wax_b, bevel=0.005)
    d1 = add_sphere("drip1", 0.05, (-0.145, -0.262, -0.185), wax, scale=(1.0, 0.5, 1.5))
    d2 = add_sphere("drip2", 0.04, (0.155, -0.262, -0.165), wax, scale=(0.9, 0.5, 1.6))
    # five crack groups revealed one per tap
    groups = [
        add_cracks("g1", 0, -0.299, 0, [(0.3, 0.13, 0.12, 0.0)], crack),
        add_cracks("g2", 0, -0.299, 0, [(2.5, 0.13, 0.11, 0.0)], crack),
        add_cracks("g3", 0, -0.299, 0, [(1.3, 0.14, 0.13, 0.0), (4.4, 0.12, 0.11, 0.0)], crack),
        add_cracks("g4", 0, -0.299, 0, [(5.3, 0.13, 0.12, 0.0)], crack),
        add_cracks("g5", 0, -0.299, 0, [(3.4, 0.14, 0.13, 0.0), (0.9, 0.10, 0.10, 0.0)], crack),
    ]
    for f, g in zip(TAP_F, groups):
        reveal(g, f)
    # 6th tap: the seal bursts off, the ribbon slips and the block crumbles
    fall(seal, BREAK_F, BREAK_F + 14, (-0.42, -0.50, -0.42), (1.3, 0.4, 0.6))
    fall(rim, BREAK_F, BREAK_F + 13, (-0.36, -0.55, -0.43), (1.2, 0.2, 0.3))
    fall(shen, BREAK_F, BREAK_F + 12, (0.40, -0.55, -0.43), (1.5, -0.3, 0.5))
    fall(bar, BREAK_F, BREAK_F + 13, (0.30, -0.52, -0.44), (1.1, 0.5, -0.4))
    fall(d1, BREAK_F, BREAK_F + 11, (-0.55, -0.42, -0.46), (0.4, 0.2, 0.2))
    fall(d2, BREAK_F, BREAK_F + 12, (0.56, -0.45, -0.46), (0.3, 0.5, 0.1))
    for i, p in enumerate(parts):
        fall(p, BREAK_F + 2, BREAK_F + 15, (0.0, -0.35 - 0.05 * i, -0.45), (1.2, 0.1 * i, 0.2))
    for g in groups:
        for ob in g:
            key_scale(ob, BREAK_F + 2, (1, 1, 1))
            key_scale(ob, BREAK_F + 6, (0.001, 0.001, 0.001))


def build_bronze_video():
    _video_scene()
    bronze = bronze_material("Bronze_VB")
    bronze_b = bronze_material("BronzeBright_VB", bright=True)
    crack = crack_material("IronCrack_VB", (0.008, 0.007, 0.006, 1.0))
    stone = import_blank_stone("SealBlock", (0, 0, 0))
    block_taps(stone)
    parts = []
    bands = []
    for bi, bz in enumerate((0.29, -0.29)):
        bands.append(make_box("bandF%d" % bi, (0.515, 0.016, 0.065), (0, -0.248, bz), bronze, bevel=0.012))
        bands.append(make_box("bandL%d" % bi, (0.016, 0.245, 0.065), (-0.514, 0, bz), bronze, bevel=0.012))
        bands.append(make_box("bandR%d" % bi, (0.016, 0.245, 0.065), (0.514, 0, bz), bronze, bevel=0.012))
        for ri, rx in enumerate((-0.36, -0.18, 0.18, 0.36)):
            riv = add_sphere("riv%d_%d" % (bi, ri), 0.030, (rx, -0.272, bz), bronze_b, scale=(1.0, 0.55, 1.0))
            bands.append(riv)
    parts.append(make_box("strap", (0.035, 0.012, 0.30), (0, -0.246, 0), bronze, bevel=0.008))
    plate = make_box("plate", (0.20, 0.022, 0.20), (0, -0.260, 0), bronze, bevel=0.055)
    rim = add_torus("rim", 0.156, 0.014, (0, -0.287, 0), bronze_b)
    shen = add_torus("shen", 0.074, 0.014, (0, -0.289, 0.024), bronze_b, segs=32)
    bar = make_box("shenBar", (0.062, 0.013, 0.015), (0, -0.289, -0.076), bronze_b, bevel=0.005)
    groups = [
        add_cracks("g1", 0, -0.291, 0, [(0.4, 0.15, 0.13, 0.0)], crack, depth=0.007, thickness=0.016),
        add_cracks("g2", 0, -0.291, 0, [(2.6, 0.15, 0.12, 0.0)], crack, depth=0.007, thickness=0.016),
        add_cracks("g3", 0, -0.291, 0, [(1.3, 0.15, 0.14, 0.0), (4.6, 0.14, 0.12, 0.0)], crack, depth=0.007, thickness=0.016),
        add_cracks("g4", 0, -0.291, 0, [(5.4, 0.14, 0.13, 0.0)], crack, depth=0.007, thickness=0.016),
        add_cracks("g5", 0, -0.291, 0, [(3.5, 0.15, 0.14, 0.0), (0.9, 0.11, 0.11, 0.0)], crack, depth=0.007, thickness=0.016),
    ]
    for f, g in zip(TAP_F, groups):
        reveal(g, f)
    # 6th tap: the plate blows off, the bands spring open and the block crumbles
    fall(plate, BREAK_F, BREAK_F + 14, (0.0, -0.55, -0.42), (1.25, 0.25, 0.15))
    fall(rim, BREAK_F, BREAK_F + 13, (-0.38, -0.55, -0.43), (1.3, 0.1, 0.3))
    fall(shen, BREAK_F, BREAK_F + 12, (0.40, -0.55, -0.43), (1.5, -0.3, 0.5))
    fall(bar, BREAK_F, BREAK_F + 13, (0.26, -0.52, -0.44), (1.1, 0.4, -0.4))
    for i, b in enumerate(bands):
        sgn = -1.0 if i % 2 == 0 else 1.0
        fall(b, BREAK_F + 1, BREAK_F + 14, (sgn * (0.45 + 0.12 * (i % 4)), -0.42 - 0.05 * (i % 3), -0.45),
             (1.1, 0.3 * sgn, 0.4))
    for g in groups:
        for ob in g:
            key_scale(ob, BREAK_F + 2, (1, 1, 1))
            key_scale(ob, BREAK_F + 6, (0.001, 0.001, 0.001))


def build_clay_video():
    _video_scene()
    clay = clay_material("Clay_VC")
    clay_d = clay_material("ClayDark_VC", dark=True)
    rope = rope_material("Rope_VC")
    crack = crack_material("ClayCrack_VC", (0.03, 0.014, 0.006, 1.0))
    stone_mat = blank_stone_material("BlankStone_VC")
    polys = seal_piece_polys()
    pieces = [make_prism("piece%d" % i, poly, stone_mat) for i, poly in enumerate(polys)]

    def apply_step(f, k):
        offs = _piece_offsets(k)
        for i, ob in enumerate(pieces):
            (ox, oy, oz), (rx, ry, rz) = offs[i]
            key_loc(ob, f, (ox, oy, oz))
            key_rot(ob, f, (rx, ry, rz))

    apply_step(1, 0)
    for k, f in enumerate(TAP_F, start=1):
        apply_step(f - 1, k - 1)
        apply_step(f + 2, k)
    rv = add_cyl("ropeV", 0.030, 1.04, (0, -0.250, 0), rope, rot=(0.0, 0.0, 0.0))
    rh = add_cyl("ropeH", 0.030, 1.04, (0, -0.250, 0), rope, rot=(0.0, math.radians(90), 0.0))
    slab = make_crust_chunk("claySlab", [((0.35, 0.036, 0.35), (0.0, 0.0, 0.0))], clay, (0, -0.262, 0), seed=3.0)
    ring1 = add_torus("ring1", 0.150, 0.022, (0, -0.306, 0), clay_d)
    ring2 = add_torus("ring2", 0.078, 0.020, (0, -0.308, 0.020), clay_d, segs=32)
    bar = make_box("shenBar", (0.070, 0.018, 0.022), (0, -0.308, -0.088), clay_d, bevel=0.008)
    boss = add_sphere("boss", 0.040, (0, -0.306, 0.020), clay_d, scale=(1.0, 0.5, 1.0))
    # jagged tapered cracks flush on the clay, revealed one group per tap (same look as the still)
    cy = -0.305
    p3 = radial_crack_paths(4, 0.19, 0.335, seed=1.2, jitter=0.45, start_angle=0.5)
    p5 = radial_crack_paths(7, 0.17, 0.340, seed=2.4, jitter=0.55, start_angle=0.2)

    def mk(prefix, paths, w0, w1):
        out = []
        for ci, pts in enumerate(paths):
            out.extend(add_crack_path("%s_%d" % (prefix, ci), 0, cy, 0, pts, crack, w0=w0, w1=w1))
        return out

    groups = [
        mk("g1", p3[0:2], 0.020, 0.006),
        mk("g2", p3[2:4], 0.020, 0.006),
        mk("g3", p3[4:6] + p5[0:2], 0.022, 0.006),
        mk("g4", p5[2:5], 0.024, 0.007),
        mk("g5", p5[5:8] + p5[8:11], 0.024, 0.007),
    ]
    for f, g in zip(TAP_F, groups):
        reveal(g, f)
    # 6th tap: the three stone pieces split apart and fall to the ground; clay, ropes and emblem drop with them
    apply_step(BREAK_F - 1, 5)
    key_loc(pieces[0], BREAK_F + 14, (0.08, 0.34, -0.33))
    key_rot(pieces[0], BREAK_F + 14, (0.62, 0.38, 0.16))
    key_loc(pieces[1], BREAK_F + 14, (-0.48, -0.42, -0.32))
    key_rot(pieces[1], BREAK_F + 14, (0.50, 0.34, 0.60))
    key_loc(pieces[2], BREAK_F + 14, (0.48, -0.42, -0.32))
    key_rot(pieces[2], BREAK_F + 14, (0.56, -0.34, -0.50))
    fall(slab, BREAK_F, BREAK_F + 15, (0.0, -0.52, -0.44), (1.3, 0.2, 0.25))
    fall(rv, BREAK_F + 1, BREAK_F + 12, (0.32, -0.38, -0.46), (0.4, 0.5, 1.0))
    fall(rh, BREAK_F + 1, BREAK_F + 12, (-0.34, -0.38, -0.46), (0.3, 0.5, -0.8))
    fall(ring1, BREAK_F, BREAK_F + 13, (-0.36, -0.55, -0.43), (1.3, 0.2, 0.3))
    fall(ring2, BREAK_F, BREAK_F + 12, (0.40, -0.55, -0.43), (1.5, -0.3, 0.5))
    fall(bar, BREAK_F, BREAK_F + 13, (0.24, -0.52, -0.44), (1.1, 0.4, -0.4))
    fall(boss, BREAK_F, BREAK_F + 12, (-0.10, -0.56, -0.45), (1.2, 0.2, 0.4))
    for g in groups:
        for ob in g:
            key_scale(ob, BREAK_F + 2, (1, 1, 1))
            key_scale(ob, BREAK_F + 6, (0.001, 0.001, 0.001))


VIDEO_BUILDERS = {"A": build_wax_video, "B": build_bronze_video, "C": build_clay_video}


def build_video(opt):
    VIDEO_BUILDERS[opt]()
    bpy.context.scene.frame_set(1)
    print("SEAL VIDEO BUILT", opt)


def render_frames(out_dir, f_start, f_end):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.frame_start = f_start
    sc.frame_end = f_end
    sc.render.filepath = os.path.join(out_dir, "f")
    sc.render.image_settings.file_format = 'PNG'
    bpy.ops.render.render(animation=True)
    print("FRAMES", f_start, f_end, out_dir)


def build_still(opt):
    BUILDERS[opt]()
    print("SEAL STILL BUILT", opt)


def render_opt_still(opt):
    path = os.path.join(OUT_DIR, "img", "blender_%s.png" % opt)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    build_still(opt)
    render_still(path)


# ------------------------------------------------------------------ in-game mesh (assets/art/stones/seal.glb)
# One joined mesh, rest pose (taps = 0). Vertex color encodes what each vertex belongs to so the game shader
# (prototypes/egistone/stone_common.gdshaderinc, seal branch) can colour the parts and slide the 3 stone pieces apart:
#   COLOR.r = piece id: 0.0 top stone piece, 0.25 bottom-left, 0.5 bottom-right, 1.0 static (clay, ropes, seal stamp)
#   COLOR.g = part: 0.0 grey stone, 0.25 terracotta clay slab, 0.5 hemp rope, 0.75 dark stamped seal

GAME_OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
                        "assets", "art", "stones", "seal.glb")


def _tag_vcol(ob, r, g):
    me = ob.data
    ca = me.color_attributes.get("Col")
    if ca is None:
        ca = me.color_attributes.new(name="Col", type='FLOAT_COLOR', domain='CORNER')
    for d in ca.data:
        d.color = (r, g, 0.0, 1.0)
    try:
        me.color_attributes.active_color = ca
    except Exception:
        pass
    try:
        me.color_attributes.render_color_index = list(me.color_attributes).index(ca)
    except Exception:
        pass


def export_game_mesh():
    clear_scene()
    mat = bpy.data.materials.new("SealMesh")
    mat.use_nodes = True
    objs = []
    for i, poly in enumerate(seal_piece_polys()):
        ob = make_prism("stone%d" % i, poly, mat)
        _tag_vcol(ob, i * 0.25, 0.0)
        objs.append(ob)
    rv = add_cyl("ropeV", 0.030, 1.04, (0, -0.250, 0), mat, rot=(0.0, 0.0, 0.0))
    _tag_vcol(rv, 1.0, 0.5)
    objs.append(rv)
    rh = add_cyl("ropeH", 0.030, 1.04, (0, -0.250, 0), mat, rot=(0.0, math.radians(90), 0.0))
    _tag_vcol(rh, 1.0, 0.5)
    objs.append(rh)
    slab = make_crust_chunk("claySlab", [((0.35, 0.036, 0.35), (0.0, 0.0, 0.0))], mat, (0, -0.262, 0), seed=3.0)
    _tag_vcol(slab, 1.0, 0.25)
    objs.append(slab)
    for ob in [add_torus("ring1", 0.150, 0.022, (0, -0.306, 0), mat),
               add_torus("ring2", 0.078, 0.020, (0, -0.308, 0.020), mat, segs=32),
               make_box("shenBar", (0.070, 0.018, 0.022), (0, -0.308, -0.088), mat, bevel=0.008),
               add_sphere("boss", 0.040, (0, -0.306, 0.020), mat, scale=(1.0, 0.5, 1.0))]:
        _tag_vcol(ob, 1.0, 0.75)
        objs.append(ob)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = "seal"
    ob.data.name = "seal"
    # one material slot only (the game overrides the material anyway)
    while len(ob.data.materials) > 1:
        ob.data.materials.pop(index=len(ob.data.materials) - 1)
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    os.makedirs(os.path.dirname(GAME_OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=GAME_OUT, export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=True, export_vertex_color='ACTIVE', export_vertex_color_name='Col',
                              export_all_vertex_colors=False)
    print("GAME MESH EXPORTED", GAME_OUT, len(ob.data.vertices), len(ob.data.polygons))
