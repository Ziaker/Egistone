"""Coin Egistone: struck gold flan with a cloisonné cell, modelled and baked in Blender 5.2 (headless).

Universal block: one coin cut, one map set per symbol. The gold flan follows a Ptolemaic octadrachm (thick,
slightly irregular struck flan, off-centre die, beaded border); the central cell follows the cloisonné of
Tutankhamun's pectorals (gold walls holding coloured glass). The glass takes the symbol's face pigment and the
symbol's glyph stands raised over it in the stone's own glyph pigment, so the coin matches like its colour while reading as metal and
round, unlike the square painted sun stone (docs/art-references.md §25).

Same pipeline as tools/art/stones_blender.py: high-poly (voxel remesh + height field) -> decimated low-poly
-> Cycles bake to albedo / normal / fx (r glyph, g glass cover, b AO) -> OBJ at assets/art/stones/coin_*.

Run:  blender -b --factory-startup -P tools/art/coin_stone_blender.py -- bake <out_dir> [names...]
      blender -b --factory-startup -P tools/art/coin_stone_blender.py -- preview <out.png>
"""
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import stones_blender as sb  # noqa: E402

R = 0.485            # flan radius (the stone block is 1.0 wide)
D = 0.30             # flan thickness (y); the stones are 0.46 deep
FIELD = 0.74         # glass cell radius, fraction of R
WALL = 0.035         # gold cloison wall around the cell, fraction of R
BEAD_R = 0.875       # beaded border centre, fraction of R
BEADS = 44
GLYPH_SCALE = 0.62   # glyph image (spans ~0.76 of its square) scaled into the cell
NAMES = ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
GOLD = "#d6a03c"
GOLD_DARK = "#8a5a1c"


def flan_radius(theta, seed):
    """Struck flan: the metal spreads unevenly under the die (low-frequency lobes)."""
    rng = np.random.default_rng(seed)
    out = np.ones_like(theta)
    for k, amp in ((2, 0.012), (3, 0.010), (5, 0.006), (7, 0.003)):
        out += amp * np.sin(k * theta + rng.uniform(0, math.tau))
    return R * out


def height_field(u, v, glyph, seed):
    """Front relief in metres for face coords u, v in [-0.5, 0.5] (relative to the die centre).
    Returns (height, glass_cover, glyph_cover)."""
    r = np.sqrt(u * u + v * v) / R
    th = np.arctan2(v, u)
    h = np.zeros_like(r)
    # raised rim band between the cell wall and the edge, a shallow dish towards the beads
    rim = sb.smooth(FIELD + WALL, FIELD + WALL + 0.03, r)
    h += rim * 0.010
    # beaded border: dome bumps on a ring
    a = (th / math.tau * BEADS) % 1.0 - 0.5
    arc = a * math.tau * BEAD_R * R / BEADS          # metres along the ring from the nearest bead centre
    bead_d = np.sqrt(arc ** 2 + ((r - BEAD_R) * R) ** 2)
    bead = np.clip(1.0 - (bead_d / 0.0155) ** 2, 0, 1)
    h += np.sqrt(bead) * 0.012
    # cloison wall: a raised gold ring around the cell
    wall = sb.smooth(FIELD - 0.012, FIELD, r) * sb.smooth(FIELD + WALL + 0.012, FIELD + WALL, r)
    h += wall * 0.014
    # glass cell: sunk below the field, faint dome
    cell = sb.smooth(FIELD + 0.004, FIELD - 0.004, r)
    glass_h = -0.016 + 0.006 * (1.0 - np.clip(r / FIELD, 0, 1) ** 2)
    h = h * (1 - cell) + glass_h * cell
    # the glyph: raised gold cloisons standing out of the glass
    gu = u / GLYPH_SCALE + 0.5
    gv = v / GLYPH_SCALE + 0.5
    inside = (gu > 0) & (gu < 1) & (gv > 0) & (gv < 1)
    g = np.where(inside, sb.sample(glyph, np.clip(gu, 0, 1), np.clip(gv, 0, 1)), 0.0) * cell
    h = h * (1 - g) + 0.006 * g
    return h, cell * (1 - g), g


def build_coin(name, seed, relief=True):
    bpy.ops.mesh.primitive_cylinder_add(vertices=128, radius=R, depth=D, rotation=(math.radians(90), 0, 0))
    ob = bpy.context.active_object
    ob.name = "coin_" + name
    bpy.ops.object.transform_apply(rotation=True)
    bev = ob.modifiers.new("bev", "BEVEL")
    bev.width = 0.03
    bev.segments = 3
    bpy.ops.object.modifier_apply(modifier="bev")
    rem = ob.modifiers.new("rem", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = 0.0042
    bpy.ops.object.modifier_apply(modifier="rem")
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    rng = np.random.default_rng(seed)
    # irregular struck outline: scale each vertex radially
    th = np.arctan2(z, x)
    rr = np.sqrt(x * x + z * z)
    target = flan_radius(th, seed)
    k = target / R
    co[:, 0] *= k
    co[:, 2] *= k
    x, z = co[:, 0], co[:, 2]
    # thickness varies slightly across the flan (hand-struck)
    co[:, 1] *= 1.0 + 0.05 * sb.fbm(np.stack([x * 2, z * 2, np.zeros(n)], 1) + seed, 2, seed)
    y = co[:, 1]
    front = sb.smooth(0.025, 0.0, y + D / 2 * 0.95) * sb.smooth(R * 0.97, R * 0.90, rr)
    # off-centre die strike
    du, dv = rng.uniform(-0.018, 0.018, 2)
    gl = np.zeros((8, 8), np.float32) if name == "icon" else sb.load_mask(name)[0]
    glyph = sb.smooth(0.3, 0.7, sb.blur(gl, 2.0))
    h, glass, gcov = height_field(x - du, z - dv, glyph, seed)
    # painted detail of the stone (eye pupil, pyramid cap) on top of the glyph, same placement
    dm = np.zeros((8, 8), np.float32) if name == "icon" else sb.load_mask(name, "_detail")[0]
    gu = (x - du) / GLYPH_SCALE + 0.5
    gv = (z - dv) / GLYPH_SCALE + 0.5
    inside = (gu > 0) & (gu < 1) & (gv > 0) & (gv < 1)
    det = np.where(inside, sb.sample(sb.blur(dm, 1.0), np.clip(gu, 0, 1), np.clip(gv, 0, 1)), 0.0)
    # metal surface: fine wear and tiny dents everywhere outside the glass
    p = co * 1.0
    wear = (sb.fbm(p * 9.0 + seed, 3, seed + 3) - 0.5) * 0.0025 + (sb.vnoise(p * 160.0, seed + 7) - 0.5) * 0.0005
    disp_front = (h + wear * (1 - glass)) * front * (1.0 if relief else 0.0)
    # outward = -y on the front face
    co[:, 1] -= disp_front
    # the edge: worn, a few soft knocks
    edge = sb.smooth(R * 0.90, R * 0.99, rr)
    knock = np.clip((sb.fbm(p * 5.0 + 3.0 + seed, 2, seed + 11) - 0.64) * 1.5, 0, 0.012) * edge
    co[:, 0] -= knock * np.cos(th)
    co[:, 2] -= knock * np.sin(th)
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    for an, val in (("glass", glass * front), ("glyph", gcov * front), ("detail", det * front),
                    ("front", front)):
        at = me.attributes.new(an, "FLOAT", "POINT")
        at.data.foreach_set("value", np.clip(val, 0, 1).astype(np.float32))
    bpy.ops.object.shade_smooth()
    ob.data.materials.append(coin_material(name))
    return ob


ICON_STONE = ("#c08a2a", "#c08a2a", "#c08a2a")   # HUD counter icon: the cell is plain sunk gold, no glyph


def coin_material(name):
    stone = ICON_STONE if name == "icon" else sb.STONES[name]
    face = stone[0]
    m = bpy.data.materials.new("coin_mat_" + name)
    m.use_nodes = True
    nt = m.node_tree
    L = nt.links
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    node = sb.node
    tc = node(nt, "ShaderNodeTexCoord", (-1400, 0))

    def attr(nm, loc):
        return node(nt, "ShaderNodeAttribute", loc, attribute_name=nm).outputs["Fac"]

    # gold: warm metal, darker tarnish in the hollows (AO) and a broad mottling
    mott = node(nt, "ShaderNodeTexNoise", (-1100, -300))
    mott.inputs["Scale"].default_value = 7.0
    mott.inputs["Detail"].default_value = 5.0
    L.new(tc.outputs["Object"], mott.inputs["Vector"])
    gold = node(nt, "ShaderNodeMix", (-800, -300), data_type="RGBA")
    gold.inputs["A"].default_value = sb.hexc(GOLD)
    gold.inputs["B"].default_value = sb.hexc("#e8bb58")
    L.new(mott.outputs["Fac"], gold.inputs["Factor"])
    ao = node(nt, "ShaderNodeAmbientOcclusion", (-800, -600))
    ao.inputs["Distance"].default_value = 0.03
    aor = node(nt, "ShaderNodeMapRange", (-600, -600))
    aor.inputs["From Min"].default_value = 0.35
    aor.inputs["From Max"].default_value = 0.95
    aor.inputs["To Min"].default_value = 1.0
    aor.inputs["To Max"].default_value = 0.0
    L.new(ao.outputs["AO"], aor.inputs["Value"])
    tarn = node(nt, "ShaderNodeMix", (-400, -350), data_type="RGBA")
    L.new(aor.outputs[0], tarn.inputs["Factor"])
    L.new(gold.outputs["Result"], tarn.inputs["A"])
    tarn.inputs["B"].default_value = sb.hexc(GOLD_DARK)
    # glass: the symbol's pigment, deeper at the wall, a lighter heart (light through the dome)
    sep = node(nt, "ShaderNodeSeparateXYZ", (-1200, 300))
    L.new(tc.outputs["Object"], sep.inputs[0])
    rad = node(nt, "ShaderNodeVectorMath", (-1000, 300), operation="LENGTH")
    cxz = node(nt, "ShaderNodeCombineXYZ", (-1100, 450))
    L.new(sep.outputs[0], cxz.inputs[0])
    L.new(sep.outputs[2], cxz.inputs[1])
    L.new(cxz.outputs[0], rad.inputs[0])
    rr = node(nt, "ShaderNodeMapRange", (-800, 300))
    rr.inputs["From Min"].default_value = R * FIELD
    rr.inputs["From Max"].default_value = 0.0
    L.new(rad.outputs["Value"], rr.inputs["Value"])
    gl = node(nt, "ShaderNodeMix", (-500, 200), data_type="RGBA")
    L.new(rr.outputs[0], gl.inputs["Factor"])
    c = sb.hexc(face)
    gl.inputs["A"].default_value = [v * 0.86 for v in c[:3]] + [1.0]
    gl.inputs["B"].default_value = [min(1.0, v * 1.25 + 0.03) for v in c[:3]] + [1.0]
    glass = attr("glass", (-500, 0))
    mix = node(nt, "ShaderNodeMix", (-100, 0), data_type="RGBA")
    L.new(glass, mix.inputs["Factor"])
    L.new(tarn.outputs["Result"], mix.inputs["A"])
    L.new(gl.outputs["Result"], mix.inputs["B"])
    # the glyph keeps the stone's own glyph pigment, so each coin reads exactly like its stone in the cell
    gmix = node(nt, "ShaderNodeMix", (100, 0), data_type="RGBA")
    L.new(attr("glyph", (-200, -150)), gmix.inputs["Factor"])
    L.new(mix.outputs["Result"], gmix.inputs["A"])
    gmix.inputs["B"].default_value = sb.hexc(stone[1])
    dmix = node(nt, "ShaderNodeMix", (250, 0), data_type="RGBA")
    L.new(attr("detail", (0, -250)), dmix.inputs["Factor"])
    L.new(gmix.outputs["Result"], dmix.inputs["A"])
    dmix.inputs["B"].default_value = sb.hexc(stone[2])
    L.new(dmix.outputs["Result"], bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 0.5
    # fx: r = glyph, g = glass cover, b = AO
    cc = node(nt, "ShaderNodeCombineColor", (100, 300))
    L.new(attr("glyph", (-200, 400)), cc.inputs[0])
    L.new(glass, cc.inputs[1])
    L.new(ao.outputs["AO"], cc.inputs[2])
    em = node(nt, "ShaderNodeEmission", (300, 300))
    em.name = "fx_emit"
    L.new(cc.outputs[0], em.inputs["Color"])
    return m


def layout_uv(ob):
    """Front planar over the main atlas square; back planar small; the edge a cylindrical strip."""
    import bmesh
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.verify()
    F = 0.72
    span = 1.0  # face coords span x,z in [-0.5, 0.5]
    for f in bm.faces:
        c = f.calc_center_median()
        n = f.normal
        rr = math.hypot(c.x, c.z)
        if n.y < -0.35 and rr < R * 0.93:
            for lp in f.loops:
                v = lp.vert.co
                lp[uv].uv = ((v.x / span + 0.5) * F, (v.z / span + 0.5) * F)
        elif n.y > 0.35 and rr < R * 0.93:
            for lp in f.loops:
                v = lp.vert.co
                lp[uv].uv = (0.74 + (v.x + 0.5) * 0.25, (v.z + 0.5) * 0.25)
        else:
            ang = [((math.atan2(lp.vert.co.z, lp.vert.co.x) / math.tau) % 1.0) for lp in f.loops]
            # keep a face from wrapping across the seam
            if max(ang) - min(ang) > 0.5:
                ang = [a if a > 0.5 else a + 1.0 for a in ang]
                ang = [a - 1.0 if min(ang) > 1.0 else a for a in ang]
            for lp, a in zip(f.loops, ang):
                v = lp.vert.co
                lp[uv].uv = (min(0.995, a * 0.97 + 0.005), 0.76 + (v.y / D + 0.5) * 0.2)
    bm.to_mesh(me)
    bm.free()


def bake(out_dir, names, res=512, tris=2400):
    os.makedirs(out_dir, exist_ok=True)
    sb.reset()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = 0.03
    sc.render.bake.max_ray_distance = 0.08
    sc.render.bake.margin = 8
    lo = None
    for i, nm in enumerate(NAMES):
        if nm not in names:
            continue
        seed = 91
        hi = build_coin(nm, seed)
        if lo is None:
            lo = build_coin(nm, seed, relief=False)   # one shared cut for every colour
            lo.name = "coin_low"
            lo.data.materials.clear()
            lm = bpy.data.materials.new("coin_low")
            lm.use_nodes = True
            lo.data.materials.append(lm)
            bpy.ops.object.select_all(action="DESELECT")
            bpy.context.view_layer.objects.active = lo
            lo.select_set(True)
            dec = lo.modifiers.new("dec", "DECIMATE")
            dec.ratio = tris / max(1, sum(len(p.vertices) - 2 for p in lo.data.polygons))
            bpy.ops.object.modifier_apply(modifier="dec")
            layout_uv(lo)
            bpy.ops.object.shade_smooth()
            bpy.ops.wm.obj_export(filepath=os.path.join(out_dir, "coin.obj"), export_selected_objects=True,
                                  export_materials=False, export_uv=True, export_normals=True,
                                  forward_axis="NEGATIVE_Z", up_axis="Y")
            print("coin low tris", sum(len(p.vertices) - 2 for p in lo.data.polygons))
        bpy.ops.object.select_all(action="DESELECT")
        hi.select_set(True)
        lo.select_set(True)
        bpy.context.view_layer.objects.active = lo
        hm = hi.data.materials[0]
        lo.data.materials[0] = hm.copy()
        lo.data.materials[0].name = "low_" + nm
        sb.set_surface(hm, False)
        img = sb.bake_target(lo, nm + "_albedo", res, "sRGB")
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
        sb.save(img, os.path.join(out_dir, f"coin_{nm}_albedo.png"))
        img = sb.bake_target(lo, nm + "_normal", res, "Non-Color")
        bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
        sb.save(img, os.path.join(out_dir, f"coin_{nm}_normal.png"))
        sb.set_surface(hm, True)
        img = sb.bake_target(lo, nm + "_fx", res, "Non-Color")
        bpy.ops.object.bake(type="EMIT")
        sb.save(img, os.path.join(out_dir, f"coin_{nm}_fx.png"))
        sb.set_surface(hm, False)
        print("baked coin", nm)
        bpy.data.objects.remove(hi)


def preview(out):
    sb.reset()
    for i, nm in enumerate(NAMES):
        ob = build_coin(nm, 91)
        ob.location = ((i - 2.5) * 1.15, 0, 0)
        mat = ob.data.materials[0]
        b = next(nd for nd in mat.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
        b.inputs["Metallic"].default_value = 0.0
    sb.light_rig()
    sc = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 7.6
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, -10, 0)
    co.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 300
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)


def icon(out, size=128):
    """HUD coin counter icon: the plain gold coin seen slightly from above, transparent background."""
    sb.reset()
    ob = build_coin("icon", 91)
    ob.rotation_euler = (math.radians(-18), 0, math.radians(-14))
    b = next(nd for nd in ob.data.materials[0].node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
    b.inputs["Metallic"].default_value = 0.85
    b.inputs["Roughness"].default_value = 0.32
    sb.light_rig()
    sc = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 1.08
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, -10, 0)
    co.rotation_euler = (math.radians(90), 0, 0)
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
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["preview", "coin_preview.png"]
    if args[0] == "preview":
        preview(os.path.abspath(args[1]))
    elif args[0] == "icon":
        icon(os.path.abspath(args[1]))
    elif args[0] == "bake":
        bake(os.path.abspath(args[1]), args[2:] or NAMES)
