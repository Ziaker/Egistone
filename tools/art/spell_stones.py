"""Spell icons as carved stones (creator's direction, 2026-12-16): the same limestone block and pigments as the
tiles (tools/art/stones_blender.py), one per spell, rendered with a transparent background.
  blender -b --factory-startup -P tools/art/spell_stones.py -- <spell|all> <out.png|out_dir> [size]
Spells (each stone is the tile of the spell's own symbol, plus what the spell does to it):
  line_cut      scarab stone cut in two along the diagonal, a band of sunlight in the gap
  sun_beam      sun stone with a slit of light falling from the sun to the bottom edge
  divine_light  pyramid stone inside a halo of light
  light_burst   eye stone with an eight-point star inlaid in its corner
"""
import importlib.util
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("stones_blender", os.path.join(HERE, "stones_blender.py"))
sb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sb)

SPELLS = {"line_cut": "scarab", "sun_beam": "sun", "divine_light": "pyramid", "light_burst": "eye"}
SEEDS = {"line_cut": 25, "sun_beam": 31, "divine_light": 17, "light_burst": 43}
LIGHT = (1.0, 0.72, 0.22, 1.0)       # sunlight gold of the cut / slit / halo / star
STAR_UV = (0.82, 0.865)               # light_burst: star centre on the stone face (u, v), 0..1
STAR_R = 0.11                       # outer radius, in block widths
SPELL = "line_cut"
_orig_load_mask = sb.load_mask


def _grid(h, w):
    v, u = np.mgrid[0:h, 0:w]
    return u / (w - 1), v / (h - 1)      # row 0 = bottom


def slit_mask(h, w):
    """sun_beam: a slit from the sun's centre down through the bottom edge, widening as it falls."""
    u, v = _grid(h, w)
    fall = np.clip(1.0 - v / 0.5, 0, 1)                  # 0 at the sun, 1 at the bottom edge
    half = 0.022 + 0.03 * fall
    return ((np.abs(u - 0.5) < half) & (v < 0.5)).astype(np.float32)


def star_mask(h, w, uv=STAR_UV, outer=STAR_R, inner_k=0.42):
    """light_burst: eight-point star."""
    u, v = _grid(h, w)
    dx, dy = u - uv[0], v - uv[1]
    r = np.hypot(dx, dy)
    a = np.mod(np.arctan2(dy, dx) + math.pi / 2, math.pi / 4) / (math.pi / 4)
    tri = np.abs(1 - 2 * a)
    rb = outer * inner_k + outer * (1 - inner_k) * tri
    return (r < rb).astype(np.float32)


def load_mask(name, suffix=""):
    m, img = _orig_load_mask(name, suffix)
    if SPELL == "sun_beam" and name == "sun":
        m = np.maximum(m, slit_mask(*m.shape))
    elif SPELL == "light_burst" and name == "eye":
        m = np.maximum(m, star_mask(*m.shape))
    return m, img


sb.load_mask = load_mask


def emissive(name, strength, alpha_ramp=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = LIGHT
    em.inputs["Strength"].default_value = strength
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    if not alpha_ramp:
        nt.links.new(em.outputs[0], out_n.inputs[0])
        return mat
    # radial falloff: opaque near the rim of the disc's inner part, transparent at its edge
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sub = nt.nodes.new("ShaderNodeVectorMath")
    sub.operation = "SUBTRACT"
    sub.inputs[1].default_value = (0.5, 0.5, 0.5)
    ln = nt.nodes.new("ShaderNodeVectorMath")
    ln.operation = "LENGTH"
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = 0.5
    mr.inputs["From Max"].default_value = 0.22
    mr.inputs["To Min"].default_value = 0.0
    mr.inputs["To Max"].default_value = 1.0
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(tc.outputs["Generated"], sub.inputs[0])
    nt.links.new(sub.outputs[0], ln.inputs[0])
    nt.links.new(ln.outputs["Value"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], mix.inputs["Fac"])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out_n.inputs[0])
    return mat


def cut_in_two(ob, gap=0.05, slide=0.035):
    """Splits the stone along its lower-left to upper-right diagonal and moves the halves apart (a clean slice)."""
    n = np.array([1.0, 0.0, -1.0]) / math.sqrt(2.0)     # plane normal (local)
    t = np.array([1.0, 0.0, 1.0]) / math.sqrt(2.0)      # along the cut
    halves = []
    for sign in (1, -1):
        bpy.ops.object.select_all(action="DESELECT")
        cp = ob.copy()
        cp.data = ob.data.copy()
        bpy.context.scene.collection.objects.link(cp)
        bpy.context.view_layer.objects.active = cp
        cp.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.bisect(plane_co=(0, 0, 0), plane_no=tuple(n), use_fill=True,
                            clear_inner=(sign == 1), clear_outer=(sign == -1))
        bpy.ops.object.mode_set(mode="OBJECT")
        off = n * gap * 0.5 * sign + t * slide * sign
        cp.location = (off[0], off[1], off[2])
        halves.append(cp)
    bpy.data.objects.remove(ob)
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    bl = bpy.context.active_object
    bl.scale = (0.012, sb.D * 0.9, 1.5)
    bl.rotation_euler = (0, math.radians(45), 0)
    bl.data.materials.append(emissive("blade", 7.0))
    return halves + [bl]


def slit_light():
    """Light at the floor of the carved slit (the groove is CARVE deep; the floor is just behind the face)."""
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    bl = bpy.context.active_object
    floor_y = -sb.D / 2 + sb.CARVE - 0.008
    bl.scale = (0.2, 0.004, 0.5)
    bl.location = (0.0, floor_y, -0.25)
    bl.data.materials.append(emissive("slit", 2.6))
    return [bl]


def star_light():
    """The star's floor: a flat eight-point star of light at the bottom of its carving."""
    import bmesh
    floor_y = -sb.D / 2 + sb.CARVE - 0.008
    cx = (STAR_UV[0] - 0.5) * sb.W
    cz = (STAR_UV[1] - 0.5) * sb.H
    me = bpy.data.meshes.new("star")
    bm = bmesh.new()
    vs = []
    for k in range(16):
        a = math.radians(22.5 * k - 90.0)
        r = STAR_R * sb.W * (1.0 if k % 2 == 0 else 0.42)
        vs.append(bm.verts.new((cx + r * math.cos(a), floor_y, cz + r * math.sin(a))))
    bm.faces.new(vs)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("star", me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(emissive("star", 3.2))
    return [ob]


def halo():
    """divine_light: a disc of light behind the stone that fades toward its edge."""
    bpy.ops.mesh.primitive_plane_add(size=1.8, location=(0, 0.35, 0.0), rotation=(math.radians(90), 0, 0))
    hp = bpy.context.active_object
    hp.data.materials.append(emissive("halo", 1.5, alpha_ramp=True))
    return [hp]


def render(spell, out, size=512):
    global SPELL
    SPELL = spell
    sb.reset()
    sc = bpy.context.scene
    ob = sb.build_stone(SPELLS[spell], SEEDS[spell])
    if spell == "line_cut":
        parts = cut_in_two(ob)
    elif spell == "sun_beam":
        parts = [ob] + slit_light()
    elif spell == "light_burst":
        parts = [ob] + star_light()
    else:
        parts = [ob]
    root = bpy.data.objects.new("root", None)
    sc.collection.objects.link(root)
    for o in parts:
        o.parent = root
    root.rotation_euler = (0, 0, math.radians(-18))
    if spell == "divine_light":
        h = halo()[0]
        h.location = (0, 0.5, 0.0)       # outside the turning root: the halo stays square to the camera
    sb.light_rig()
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 1.9
    co = bpy.data.objects.new("cam", cam)
    co.location = (0.0, -8.0, 1.2)
    co.rotation_euler = (math.radians(81), 0, 0)
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 96
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.resolution_x = size
    sc.render.resolution_y = size
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    size = int(args[2]) if len(args) > 2 else 512
    if args[0] == "all":
        for sp in SPELLS:
            render(sp, os.path.abspath(os.path.join(args[1], sp + ".png")), size)
    else:
        render(args[0], os.path.abspath(args[1]), size)
