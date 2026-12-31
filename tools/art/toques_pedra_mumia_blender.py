"""Three distinct 3D fracture & animation prototypes for stone (scale), red mummy, and blue fire mummy taps.

Nothing in this script writes to game code or assets/; it renders previews into:
  docs/art-previews/toques-pedra-mumia-2026-12-29/

Options:
  A  "Cunha de Pedreira" (Quarry Wedge Splitting): bold diagonal & cross-grain cleavage slabs stepping/tilting apart,
     2 corner wedges drop out at 45% & 72%. Mummy splits around the intact eye slot into 6 sarcophagus slabs.
  B  "Lascamento de Borda" (Edge Spalling & Flaking): 9 outer edge/corner flakes snap off cleanly around a cracked
     3-piece stone core, carving unmistakable notches into the silhouette on every tap. Mummy flakes 6 outer rim chunks.
  C  "Mosaico Radial" (Percussion Shatter Web): 9 Voronoi radial wedges around a central percussion crater; 2 crater
     chips sink & drop out leaving a real hole while 7 outer wedges splay outward in a starburst. Mummy starbursts
     radially around the intact eye hub.

Blue mummy (mummy_fire): same cracks/taps as red mummy, tinted BossFight.BLUE (#1f62d8) preserving yellow eyes;
on the final tap, cracks flare electric cyan-blue and 22 sculpted 3D blue-flame tongues + ember shards consume it.

Usage inside live Blender MCP (NEVER calls read_factory_settings):
  p = r'C:\\Users\\zerke\\OneDrive\\Área de Trabalho\\Z\\Egistone\\tools\\art\\toques_pedra_mumia_blender.py'
  ns = {'__file__': p, '__name__': 'toques_gen'}
  exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), ns)
  ns['render_test_stills']()
  ns['render_option']('a')
  ns['render_option']('b')
  ns['render_option']('c')
"""
import json
import math
import os
import random
import time

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STONE_DIR = os.path.join(REPO, "assets", "art", "stones")
OUT_DIR = os.path.join(REPO, "docs", "art-previews", "toques-pedra-mumia-2026-12-29")
TIMELINE_PATH = os.path.join(OUT_DIR, "timeline.json")

FPS = 24
VID_W, VID_H = 720, 480
STILL_SZ = 256
CELL = 1.06

_IMG_CACHE = {}
_PROTO_CACHE = {}


# ---------------------------------------------------------------------------
# Scene & material helpers
# ---------------------------------------------------------------------------

def clear_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights, bpy.data.materials,
                 bpy.data.textures, bpy.data.curves, bpy.data.collections):
        for b in list(coll):
            if b.users == 0:
                coll.remove(b)
    _PROTO_CACHE.clear()
    # Keep _IMG_CACHE valid only if images still exist in bpy.data.images
    for k in list(_IMG_CACHE.keys()):
        if _IMG_CACHE[k].name not in bpy.data.images:
            del _IMG_CACHE[k]


def purge_orphans():
    _PROTO_CACHE.clear()
    _IMG_CACHE.clear()
    try:
        bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)
    except Exception:
        pass


def load_img(name, colorspace="sRGB"):
    key = (name, colorspace)
    im = _IMG_CACHE.get(key)
    if im is not None and im.name in bpy.data.images:
        return im
    path = os.path.join(STONE_DIR, name)
    im = bpy.data.images.load(path, check_existing=True)
    try:
        im.colorspace_settings.name = colorspace
    except Exception:
        pass
    _IMG_CACHE[key] = im
    return im


def get_bsdf(mat):
    return next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def make_mat_node(nt, kind, **kw):
    n = nt.nodes.new(kind)
    for k, v in kw.items():
        setattr(n, k, v)
    return n


def set_eevee(sc):
    cur = sc.render.engine
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            pass
    if hasattr(sc, "eevee"):
        if hasattr(sc.eevee, "taa_render_samples"):
            sc.eevee.taa_render_samples = 16
        if hasattr(sc.eevee, "use_gtao"):
            sc.eevee.use_gtao = True


def setup_studio(w=VID_W, h=VID_H, samples=16):
    clear_scene()
    sc = bpy.context.scene
    set_eevee(sc)
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    sc.render.resolution_percentage = 100
    sc.render.fps = FPS
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGB"
    sc.render.film_transparent = False
    if hasattr(sc, "eevee") and hasattr(sc.eevee, "taa_render_samples"):
        sc.eevee.taa_render_samples = samples
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0

    # Warm dark sandstone temple backdrop (matches Egistone well)
    world = bpy.data.worlds.new("ToquesWorld") if not bpy.data.worlds else bpy.data.worlds[0]
    sc.world = world
    world.use_nodes = True
    bg = next((n for n in world.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg is not None:
        bg.inputs["Color"].default_value = (0.042, 0.032, 0.026, 1.0)
        bg.inputs["Strength"].default_value = 0.85

    # Sandstone backing wall behind the stones (gives dark contrast through open cracks!)
    wm = bpy.data.materials.new("WellBack")
    wm.use_nodes = True
    nt = wm.node_tree
    bsdf = get_bsdf(wm)
    tc = make_mat_node(nt, "ShaderNodeTexCoord")
    ns = make_mat_node(nt, "ShaderNodeTexNoise")
    ns.inputs["Scale"].default_value = 5.5
    ns.inputs["Detail"].default_value = 4.0
    nt.links.new(tc.outputs["Object"], ns.inputs["Vector"])
    mix = make_mat_node(nt, "ShaderNodeMix", data_type="RGBA")
    mix.inputs[6].default_value = (0.036, 0.028, 0.022, 1.0)
    mix.inputs[7].default_value = (0.088, 0.062, 0.044, 1.0)
    nt.links.new(ns.outputs["Fac"], mix.inputs[0])
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    bpy.ops.mesh.primitive_plane_add(size=22.0, location=(0.0, 0.44, 0.0), rotation=(math.pi * 0.5, 0.0, 0.0))
    wall = bpy.context.active_object
    wall.name = "WellBack"
    wall.data.materials.append(wm)

    # Subtle ground shelf far below camera view (kept out of ortho frames so bottom rows never darken!)
    bpy.ops.mesh.primitive_plane_add(size=22.0, location=(0.0, 0.0, -4.5))
    gnd = bpy.context.active_object
    gnd.name = "WellFloor"
    gnd.data.materials.append(wm)

    # Key: warm golden-hour sun from front-right-top
    bpy.ops.object.light_add(type="SUN", location=(3.0, -4.0, 5.0))
    sun = bpy.context.active_object
    sun.name = "KeySun"
    sun.data.energy = 2.6
    sun.data.color = (1.0, 0.89, 0.75)
    sun.data.angle = math.radians(14.0)
    sun.rotation_euler = Euler((math.radians(58), 0.0, math.radians(22)), "XYZ")

    # Fill: cool sky light from left-front
    bpy.ops.object.light_add(type="AREA", location=(-3.2, -3.2, 1.5))
    fill = bpy.context.active_object
    fill.name = "FillCool"
    fill.data.energy = 65.0
    fill.data.size = 3.8
    fill.data.color = (0.72, 0.82, 1.0)
    fill.rotation_euler = (Vector((0, 0, 0)) - fill.location).to_track_quat("-Z", "Y").to_euler()

    # Rim: warm edge light from back-right-top
    bpy.ops.object.light_add(type="AREA", location=(2.6, 1.2, 2.2))
    rim = bpy.context.active_object
    rim.name = "RimWarm"
    rim.data.energy = 60.0
    rim.data.size = 2.8
    rim.data.color = (1.0, 0.72, 0.45)
    rim.rotation_euler = (Vector((0, 0, 0)) - rim.location).to_track_quat("-Z", "Y").to_euler()

    # Front fill bounce so stone/mummy faces never read too dark
    bpy.ops.object.light_add(type="AREA", location=(0.0, -4.5, -0.4))
    bounce = bpy.context.active_object
    bounce.name = "FrontBounce"
    bounce.data.energy = 24.0
    bounce.data.size = 4.0
    bounce.data.color = (1.0, 0.90, 0.80)
    bounce.rotation_euler = (Vector((0, 0, 0)) - bounce.location).to_track_quat("-Z", "Y").to_euler()

    bpy.ops.object.camera_add(location=(0.0, -4.0, 0.0))
    cam = bpy.context.active_object
    cam.name = "Camera"
    cam.rotation_euler = (Vector((0, 0, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    return sc, cam, wall, gnd


def make_stone_material(kind, blue_mummy=False):
    name = f"Mat_{kind}_blue" if blue_mummy else f"Mat_{kind}"
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = get_bsdf(mat)
    alb = make_mat_node(nt, "ShaderNodeTexImage", image=load_img(f"stone_{kind}_albedo.png", "sRGB"))
    nrm = make_mat_node(nt, "ShaderNodeTexImage", image=load_img(f"stone_{kind}_normal.png", "Non-Color"))
    nmap = make_mat_node(nt, "ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.72
    nt.links.new(nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if blue_mummy:
        # Preserve dark ink creases & bright yellow slit eyes, recolor crimson wraps to BossFight.BLUE (#1f62d8)
        sep = make_mat_node(nt, "ShaderNodeSeparateColor")
        nt.links.new(alb.outputs["Color"], sep.inputs["Color"])
        # Luminance of original albedo
        lum_r = make_mat_node(nt, "ShaderNodeMath", operation="MULTIPLY")
        lum_r.inputs[1].default_value = 0.299
        nt.links.new(sep.outputs["Red"], lum_r.inputs[0])
        lum_g = make_mat_node(nt, "ShaderNodeMath", operation="MULTIPLY")
        lum_g.inputs[1].default_value = 0.587
        nt.links.new(sep.outputs["Green"], lum_g.inputs[0])
        lum_b = make_mat_node(nt, "ShaderNodeMath", operation="MULTIPLY")
        lum_b.inputs[1].default_value = 0.114
        nt.links.new(sep.outputs["Blue"], lum_b.inputs[0])
        rg = make_mat_node(nt, "ShaderNodeMath", operation="ADD")
        nt.links.new(lum_r.outputs[0], rg.inputs[0])
        nt.links.new(lum_g.outputs[0], rg.inputs[1])
        lum = make_mat_node(nt, "ShaderNodeMath", operation="ADD")
        nt.links.new(rg.outputs[0], lum.inputs[0])
        nt.links.new(lum_b.outputs[0], lum.inputs[1])

        # Eye mask: yellow/cream iris has high Green (> 0.30 linear) AND low Blue
        g_hi = make_mat_node(nt, "ShaderNodeMapRange", clamp=True)
        g_hi.inputs["From Min"].default_value = 0.26
        g_hi.inputs["From Max"].default_value = 0.48
        nt.links.new(sep.outputs["Green"], g_hi.inputs["Value"])

        # Recolored blue linen = lum * bright cobalt blue
        ramp = make_mat_node(nt, "ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.04
        ramp.color_ramp.elements[0].color = (0.008, 0.025, 0.11, 1.0)
        ramp.color_ramp.elements[1].position = 0.45
        ramp.color_ramp.elements[1].color = (0.045, 0.28, 0.96, 1.0)
        e = ramp.color_ramp.elements.new(0.85)
        e.color = (0.28, 0.62, 1.0, 1.0)
        nt.links.new(lum.outputs[0], ramp.inputs["Fac"])

        mix_eye = make_mat_node(nt, "ShaderNodeMix", data_type="RGBA")
        nt.links.new(g_hi.outputs["Result"], mix_eye.inputs[0])
        nt.links.new(ramp.outputs["Color"], mix_eye.inputs[6])
        nt.links.new(alb.outputs["Color"], mix_eye.inputs[7])
        nt.links.new(mix_eye.outputs[2], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.72
        # Subtle electric blue glow on the blue mummy so it reads as blazing Anubis fire mummy
        bsdf.inputs["Emission Color"].default_value = (0.05, 0.34, 1.0, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 0.28
    else:
        if kind == "scale":
            # Keep true game grey #8a8a86 look cleanly lit
            nt.links.new(alb.outputs["Color"], bsdf.inputs["Base Color"])
            bsdf.inputs["Roughness"].default_value = 0.84
        elif kind == "mummy":
            nt.links.new(alb.outputs["Color"], bsdf.inputs["Base Color"])
            bsdf.inputs["Roughness"].default_value = 0.78
        else:
            nt.links.new(alb.outputs["Color"], bsdf.inputs["Base Color"])
            bsdf.inputs["Roughness"].default_value = 0.76
    return mat


def make_interior_material(kind, tag="fresh"):
    """Fresh rough interior face revealed inside real cracks (high contrast so gaps scream at 80 px)."""
    name = f"Mat_Interior_{kind}_{tag}"
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = get_bsdf(mat)
    tc = make_mat_node(nt, "ShaderNodeTexCoord")
    ns = make_mat_node(nt, "ShaderNodeTexNoise")
    ns.inputs["Scale"].default_value = 26.0
    ns.inputs["Detail"].default_value = 6.0
    nt.links.new(tc.outputs["Object"], ns.inputs["Vector"])
    mix = make_mat_node(nt, "ShaderNodeMix", data_type="RGBA")
    if kind == "scale":
        # Fresh split pale granite core contrasted with dark edge shadow
        mix.inputs[6].default_value = (0.08, 0.08, 0.078, 1.0)
        mix.inputs[7].default_value = (0.48, 0.47, 0.44, 1.0)
    elif kind == "mummy":
        # Raw inner limestone + dark torn crimson linen core
        mix.inputs[6].default_value = (0.11, 0.025, 0.020, 1.0)
        mix.inputs[7].default_value = (0.48, 0.24, 0.18, 1.0)
    else:  # blue mummy interior (glows hotter cyan-blue on final break!)
        mix.inputs[6].default_value = (0.04, 0.20, 0.75, 1.0)
        mix.inputs[7].default_value = (0.28, 0.76, 1.0, 1.0)
        bsdf.inputs["Emission Color"].default_value = (0.12, 0.58, 1.0, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.4
    nt.links.new(ns.outputs["Fac"], mix.inputs[0])
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.94
    bump = make_mat_node(nt, "ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.65
    bump.inputs["Distance"].default_value = 0.018
    nt.links.new(ns.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_outline_material():
    name = "Mat_InkOutline"
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.010, 0.006, 0.005, 1.0)
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    mat.use_backface_culling = True
    return mat


def make_flame_material(name, color, strength):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (*color, 1.0)
    em.inputs["Strength"].default_value = strength
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return mat


def make_shard_material(kind):
    name = f"Mat_Shard_{kind}"
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = get_bsdf(mat)
    if kind == "scale":
        bsdf.inputs["Base Color"].default_value = (0.36, 0.36, 0.34, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.88
    elif kind == "mummy":
        bsdf.inputs["Base Color"].default_value = (0.40, 0.068, 0.052, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.84
    else:  # blue ember shard
        bsdf.inputs["Base Color"].default_value = (0.16, 0.56, 1.0, 1.0)
        bsdf.inputs["Emission Color"].default_value = (0.28, 0.82, 1.0, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 3.8
        bsdf.inputs["Roughness"].default_value = 0.4
    return mat


def add_outline(ob, thickness=0.011):
    omat = make_outline_material()
    names = [m.name if m else "" for m in ob.data.materials]
    if omat.name in names:
        oi = names.index(omat.name)
    else:
        ob.data.materials.append(omat)
        oi = len(ob.data.materials) - 1
    mod = ob.modifiers.new("InkOutline", "SOLIDIFY")
    mod.thickness = -thickness
    mod.offset = 1.0
    mod.use_flip_normals = True
    mod.material_offset = oi


# ---------------------------------------------------------------------------
# Stone importing & exact real 3D slicing
# ---------------------------------------------------------------------------

def import_base_mesh(kind):
    """Import OBJ once, bake orientation (front = -Y, up = +Z), keep raw Mesh data in cache."""
    if kind in _PROTO_CACHE and _PROTO_CACHE[kind].name in bpy.data.meshes:
        return _PROTO_CACHE[kind]
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.wm.obj_import(filepath=os.path.join(STONE_DIR, f"stone_{kind}.obj"))
    ob = bpy.context.selected_objects[0]
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # Normalize slight origin offset so tile centers on (0,0,0)
    me = ob.data
    me.name = f"Proto_{kind}"
    bpy.data.objects.remove(ob, do_unlink=True)
    _PROTO_CACHE[kind] = me
    return me


def slice_piece(base_me, planes, name, outer_mat, inner_mat, jagged=0.016, seed=1, outline_t=0.011, flat_outer=False):
    """Clip a copy of base_me against half-spaces [(point, outward_normal_to_REMOVE), ...].

    Faces on the cut cap receive material slot 1 (fresh fractured rock interior).
    """
    me = base_me.copy()
    me.name = f"Mesh_{name}"
    bm = bmesh.new()
    bm.from_mesh(me)
    # Ensure existing faces use slot 0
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
        new_faces = set(bm.faces) - old_faces
        for f in new_faces:
            f.material_index = 1
        # Subtle jagged displacement on cut vertices so fractures feel like chipped stone, not laser cuts
        if jagged > 0.0 and cut_edges:
            rng = random.Random(seed)
            n = Vector(no).normalized()
            t = n.cross(Vector((0, 1, 0)))
            if t.length < 0.01:
                t = n.cross(Vector((1, 0, 0)))
            t.normalize()
            moved = set()
            for e in cut_edges:
                for v in e.verts:
                    if v.index in moved or not v.is_valid:
                        continue
                    moved.add(v.index)
                    w = (math.sin(v.co.z * 23.0 + seed * 1.7) * 0.55 +
                         math.cos(v.co.x * 19.0 - seed * 2.3) * 0.45) * jagged
                    v.co += n * w * 0.45 + Vector((0, 0, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # Flat-shade freshly cut fracture faces (and all granite faces when flat_outer=True) so lighting stays razor-sharp!
    for f in bm.faces:
        if f.material_index == 1 or flat_outer:
            f.smooth = False
    rim_edges = [e for e in bm.edges if len(e.link_faces) == 2 and
                 e.link_faces[0].material_index != e.link_faces[1].material_index]
    if rim_edges:
        bmesh.ops.split_edges(bm, edges=rim_edges)
    bm.to_mesh(me)
    bm.free()
    if len(me.polygons) == 0:
        bpy.data.meshes.remove(me)
        return None
    me.materials.clear()
    me.materials.append(outer_mat)
    me.materials.append(inner_mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if outline_t > 0.0:
        add_outline(ob, outline_t)
    # Compute centroid in local space for radial/crack expansion
    cx = sum(v.co.x for v in me.vertices) / len(me.vertices)
    cy = sum(v.co.y for v in me.vertices) / len(me.vertices)
    cz = sum(v.co.z for v in me.vertices) / len(me.vertices)
    ob["cx"], ob["cy"], ob["cz"] = cx, cy, cz
    return ob


def make_shard_mesh(name, mat, size=0.085, seed=1):
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=size)
    for v in bm.verts:
        v.co.x *= rng.uniform(0.55, 1.35)
        v.co.y *= rng.uniform(0.35, 0.85)
        v.co.z *= rng.uniform(0.55, 1.30)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return me


def make_flame_tongue_mesh(name, mat):
    """Sculpted curved teardrop flame tongue (height ~0.48, base at z=0, sleek silhouette)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=8, radius=1.0)
    for v in bm.verts:
        u = (v.co.z + 1.0) * 0.5   # 0 bottom -> 1 tip
        w = (1.0 - u) ** 0.78 * math.sin(min(1.0, u * 1.12) * math.pi * 0.94 + 0.14)
        w = max(0.03, w)
        v.co.x *= 0.115 * w
        v.co.y *= 0.085 * w
        v.co.x += 0.048 * math.sin(u * math.pi * 1.75)   # organic lick bend
        v.co.z = u * 0.48
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return me


# ---------------------------------------------------------------------------
# Fracture blueprints for Options A, B, C (half-space cut sets)
# ---------------------------------------------------------------------------

def norm2(x, z):
    v = Vector((x, 0.0, z)).normalized()
    return v


def build_planes_a_stone():
    """Option A 'Cunha de Pedreira': bold full-height diagonal rift + cross-grain slabs + 2 corner wedges."""
    d_n = norm2(0.92, -0.39)     # main diagonal quarry plane (keeps negative side = left/upper-left)
    ml = norm2(-0.18, 0.98)      # cross-grain cut inside left half
    mr = norm2(0.20, 0.98)       # cross-grain cut inside right half
    tl = norm2(-0.76, 0.65)      # top-left corner wedge (drops at frac >= 0.45)
    br = norm2(0.74, -0.67)      # bottom-right corner wedge (drops at frac >= 0.72)
    return [
        # (name, planes_to_remove_outer, dir_vec, drop_frac, tilt_deg)
        ("L_wedge", [((0.02, 0, 0.0), d_n), ((-0.18, 0, 0.16), -tl)], Vector((-0.85, -0.25, 0.80)), 0.45, -18),
        ("L_top",   [((0.02, 0, 0.0), d_n), ((-0.18, 0, 0.16), tl), ((0, 0, -0.06), -ml)], Vector((-0.75, 0.10, 0.55)), 9.0, -14),
        ("L_bot",   [((0.02, 0, 0.0), d_n), ((0, 0, -0.06), ml)], Vector((-0.72, -0.14, -0.58)), 9.0, 11),
        ("R_top",   [((0.02, 0, 0.0), -d_n), ((0, 0, 0.11), -mr)], Vector((0.78, 0.15, 0.62)), 9.0, 15),
        ("R_mid",   [((0.02, 0, 0.0), -d_n), ((0, 0, 0.11), mr), ((0.18, 0, -0.17), br)], Vector((0.86, -0.12, -0.15)), 9.0, -10),
        ("R_wedge", [((0.02, 0, 0.0), -d_n), ((0.18, 0, -0.17), -br)], Vector((0.90, -0.25, -0.82)), 0.72, 22),
    ]


def build_planes_a_mummy():
    """Option A mummy: 6 sarcophagus slabs cut cleanly around the intact eye oval ([-0.27..0.27, -0.11..0.14])."""
    tl = norm2(-0.55, 0.83)
    tr = norm2(0.55, 0.83)
    bl = norm2(-0.85, -0.52)
    br = norm2(0.85, -0.52)
    return [
        # Eye center hub (untouched eyes!)
        ("eye_core", [((0, 0, 0.145), Vector((0, 0, 1))), ((0, 0, -0.125), Vector((0, 0, -1))),
                      ((-0.275, 0, 0), Vector((-1, 0, 0))), ((0.275, 0, 0), Vector((1, 0, 0)))],
         Vector((0.0, 0.08, 0.0)), 9.0, 0),
        ("crown_L",  [((0, 0, 0.145), Vector((0, 0, -1))), ((0.03, 0, 0.25), Vector((1, 0, -0.18)))],
         Vector((-0.55, -0.16, 0.90)), 0.58, -16),
        ("crown_R",  [((0, 0, 0.145), Vector((0, 0, -1))), ((0.03, 0, 0.25), Vector((-1, 0, 0.18)))],
         Vector((0.60, -0.06, 0.85)), 9.0, 15),
        ("cheek_L",  [((0, 0, 0.145), Vector((0, 0, 1))), ((0, 0, -0.125), Vector((0, 0, -1))),
                      ((-0.275, 0, 0), Vector((1, 0, 0)))],
         Vector((-0.95, -0.12, 0.08)), 9.0, -13),
        ("cheek_R",  [((0, 0, 0.145), Vector((0, 0, 1))), ((0, 0, -0.125), Vector((0, 0, -1))),
                      ((0.275, 0, 0), Vector((-1, 0, 0)))],
         Vector((0.95, 0.12, -0.06)), 9.0, 14),
        ("jaw_bot",  [((0, 0, -0.125), Vector((0, 0, 1)))],
         Vector((0.08, -0.16, -0.92)), 0.78, 12),
    ]


def build_planes_b_stone():
    """Option B 'Lascamento de Borda': 9 outer spall flakes clipped cleanly around a cracked 3-piece core."""
    # Each outer flake is defined by a bevel/corner plane separating it from the core + neighbor bounds
    c_tr = norm2(0.70, 0.71)
    c_bl = norm2(-0.72, -0.69)
    c_tl = norm2(-0.69, 0.72)
    c_br = norm2(0.71, -0.70)
    # Flake order = exact pop-off sequence (1..9 out of 10!)
    flakes = [
        ("f1_tr", [((0.24, 0, 0.24), -c_tr)], Vector((0.85, -0.35, 0.85)), 0.10),
        ("f2_bl", [((-0.24, 0, -0.24), -c_bl)], Vector((-0.85, -0.30, -0.82)), 0.20),
        ("f3_tl", [((-0.23, 0, 0.24), -c_tl)], Vector((-0.82, -0.35, 0.85)), 0.30),
        ("f4_r",  [((0.30, 0, 0.0), Vector((-1, 0, 0))), ((0.24, 0, 0.24), c_tr), ((0.24, 0, -0.24), c_br)],
         Vector((0.98, -0.28, 0.12)), 0.40),
        ("f5_br", [((0.24, 0, -0.24), -c_br)], Vector((0.84, -0.32, -0.82)), 0.50),
        ("f6_t",  [((0.0, 0, 0.30), Vector((0, 0, -1))), ((0.24, 0, 0.24), c_tr), ((-0.23, 0, 0.24), c_tl)],
         Vector((0.10, -0.34, 0.96)), 0.60),
        ("f7_l",  [((-0.29, 0, 0.0), Vector((1, 0, 0))), ((-0.23, 0, 0.24), c_tl), ((-0.24, 0, -0.24), c_bl)],
         Vector((-0.96, -0.30, -0.05)), 0.70),
        ("f8_b",  [((0.0, 0, -0.29), Vector((0, 0, 1))), ((0.24, 0, -0.24), c_br), ((-0.24, 0, -0.24), c_bl)],
         Vector((-0.08, -0.30, -0.96)), 0.80),
        # f9 trims upper-front bevel chunk off the remaining core so step 9/10 still visibly loses a chunk!
        ("f9_uf", [((0.0, -0.06, 0.19), Vector((0.2, -0.6, -0.78))), ((0.30, 0, 0.0), Vector((1, 0, 0))),
                   ((-0.29, 0, 0.0), Vector((-1, 0, 0))), ((0.0, 0, 0.30), Vector((0, 0, 1)))],
         Vector((0.22, -0.85, 0.55)), 0.90),
    ]
    core_bounds = [
        ((0.24, 0, 0.24), c_tr),
        ((-0.24, 0, -0.24), c_bl),
        ((-0.23, 0, 0.24), c_tl),
        ((0.24, 0, -0.24), c_br),
        ((0.30, 0, 0.0), Vector((1, 0, 0))),
        ((-0.29, 0, 0.0), Vector((-1, 0, 0))),
        ((0.0, 0, 0.30), Vector((0, 0, 1))),
        ((0.0, 0, -0.29), Vector((0, 0, -1))),
    ]
    split_c = norm2(0.88, 0.47)
    split_b = norm2(-0.35, 0.94)
    pieces = []
    # Core 3 pieces (stay until final break, subtly cracking open from frac >= 0.45)
    pieces.append(("core_A", core_bounds + [((0, 0, 0.0), split_c)], Vector((-0.55, 0.0, 0.42)), 9.0, -10))
    pieces.append(("core_B", core_bounds + [((0, 0, 0.0), -split_c), ((0, 0, -0.04), split_b)], Vector((0.55, 0.08, -0.45)), 9.0, 12))
    pieces.append(("core_C", core_bounds + [((0, 0, 0.0), -split_c), ((0, 0, -0.04), -split_b)], Vector((0.40, -0.10, 0.55)), 9.0, -12))
    for nm, pls, dvec, dfrac in flakes:
        pieces.append((nm, pls, dvec, dfrac, 0))
    return pieces


def build_planes_b_mummy():
    """Option B mummy: intact eye-core + 6 outer rim/corner flakes popping off outside-in."""
    c_tr = norm2(0.68, 0.73)
    c_bl = norm2(-0.70, -0.71)
    c_tl = norm2(-0.68, 0.73)
    c_br = norm2(0.70, -0.71)
    # Corners kept outside the eye oval (x in [-0.27..0.27], z in [-0.11..0.14])!
    core_bounds = [
        ((0.30, 0, 0.25), c_tr),
        ((-0.30, 0, -0.25), c_bl),
        ((-0.30, 0, 0.25), c_tl),
        ((0.30, 0, -0.25), c_br),
        ((0.0, 0, 0.30), Vector((0, 0, 1))),
        ((0.0, 0, -0.29), Vector((0, 0, -1))),
    ]
    flakes = [
        ("mf1_tr", [((0.30, 0, 0.25), -c_tr)], Vector((0.88, -0.30, 0.85)), 0.20),
        ("mf2_bl", [((-0.30, 0, -0.25), -c_bl)], Vector((-0.88, -0.30, -0.82)), 0.40),
        ("mf3_tl", [((-0.30, 0, 0.25), -c_tl)], Vector((-0.85, -0.30, 0.84)), 0.60),
        ("mf4_br", [((0.30, 0, -0.25), -c_br)], Vector((0.86, -0.30, -0.82)), 0.78),
        ("mf5_t",  [((0.0, 0, 0.30), Vector((0, 0, -1))), ((0.30, 0, 0.25), c_tr), ((-0.30, 0, 0.25), c_tl)],
         Vector((0.08, -0.32, 0.96)), 0.62),
        ("mf6_b",  [((0.0, 0, -0.29), Vector((0, 0, 1))), ((0.30, 0, -0.25), c_br), ((-0.30, 0, -0.25), c_bl)],
         Vector((-0.08, -0.32, -0.96)), 0.82),
    ]
    pieces = [("mcore", core_bounds, Vector((0, 0.08, 0)), 9.0, 0)]
    for nm, pls, dvec, dfrac in flakes:
        pieces.append((nm, pls, dvec, dfrac, 0))
    return pieces


def build_planes_c_stone():
    """Option C 'Mosaico Radial': 2 central percussion crater chips + 7 outer starburst wedges."""
    cx, cz = 0.03, -0.02
    n_w = 7
    angs = [i * (math.tau / n_w) + 0.22 for i in range(n_w)]
    # Helper: radial wedge between angle a0 and a1 outside crater radius r0
    pieces = []
    # 2 inner crater chips inside octagon radius ~0.18
    crater_r = 0.19
    oct_planes = []
    for k in range(6):
        a = k * (math.tau / 6.0) + 0.3
        n = norm2(math.cos(a), math.sin(a))
        oct_planes.append(((cx + n.x * crater_r, 0.0, cz + n.z * crater_r), n))
    split_cr = norm2(0.85, -0.52)
    pieces.append(("crater_1", oct_planes + [((cx, 0, cz), split_cr)], Vector((-0.25, 0.85, 0.15)), 0.45, -24))
    pieces.append(("crater_2", oct_planes + [((cx, 0, cz), -split_cr)], Vector((0.28, 0.85, -0.20)), 0.72, 26))

    for i in range(n_w):
        a0 = angs[i]
        a1 = angs[(i + 1) % n_w]
        mid = a0 + ((a1 - a0) % math.tau) * 0.5
        n0 = norm2(-math.sin(a0), math.cos(a0))   # inward side of ray a0 (remove negative = outside)
        n1 = norm2(math.sin(a1), -math.cos(a1))   # inward side of ray a1
        nm = norm2(math.cos(mid), math.sin(mid))
        pls = [
            ((cx, 0, cz), -n0),
            ((cx, 0, cz), -n1),
            ((cx + nm.x * (crater_r - 0.02), 0, cz + nm.z * (crater_r - 0.02)), -nm),
        ]
        y_off = 0.14 if (i % 2 == 0) else -0.18
        pieces.append((f"w_{i}", pls, Vector((nm.x * 0.95, y_off, nm.z * 0.95)), 9.0, (18 if i % 2 == 0 else -18)))
    return pieces


def build_planes_c_mummy():
    """Option C mummy: intact eye-hub island + 6 clean radial starburst wedges fanning outward."""
    ex_w, ez_h = 0.275, 0.140
    # Eye hub stays central with staring yellow eyes
    hub = [
        ((0, 0, ez_h), Vector((0, 0, 1))),
        ((0, 0, -ez_h + 0.015), Vector((0, 0, -1))),
        ((-ex_w, 0, 0), Vector((-1, 0, 0))),
        ((ex_w, 0, 0), Vector((1, 0, 0))),
    ]
    pieces = [("mhub", hub, Vector((0, 0.08, 0)), 9.0, 0)]
    # 6 outer radial wedges surrounding the eye rectangle cleanly:
    # For bisect_plane(clear_outer=True), the normal points TOWARD the region to REMOVE.
    segs = [
        ("mw_tr", norm2(0.0, 1.0),   norm2(0.92, 0.39),  (0.0, 0.0, ez_h),          norm2(0, -1),  Vector((0.62, 0.06, 0.78)), 9.0, 13),
        ("mw_tl", norm2(-0.92, 0.39), norm2(0.0, 1.0),   (0.0, 0.0, ez_h),          norm2(0, -1),  Vector((-0.62, -0.08, 0.78)), 0.58, -13),
        ("mw_l",  norm2(-0.92, -0.39), norm2(-0.92, 0.39), (-ex_w, 0.0, 0.0),       norm2(1, 0),   Vector((-0.94, 0.08, 0.0)), 9.0, -14),
        ("mw_bl", norm2(0.0, -1.0),  norm2(-0.92, -0.39), (0.0, 0.0, -ez_h + 0.015), norm2(0, 1),  Vector((-0.62, -0.10, -0.78)), 9.0, 14),
        ("mw_br", norm2(0.92, -0.39), norm2(0.0, -1.0),  (0.0, 0.0, -ez_h + 0.015), norm2(0, 1),   Vector((0.62, 0.08, -0.78)), 0.78, -14),
        ("mw_r",  norm2(0.92, 0.39), norm2(0.92, -0.39), (ex_w, 0.0, 0.0),          norm2(-1, 0),  Vector((0.94, -0.08, 0.0)), 9.0, 14),
    ]
    for nm, v_start, v_end, inner_pt, inner_rm, dvec, drop_f, tilt in segs:
        # v_start -> v_end is clockwise on XZ (wait: check atan2!). Remove outside sector:
        # Keep points with cross((v_start - 0), p) <= 0 (CW side of v_start) AND cross(v_end, p) >= 0 (CCW side of v_end)
        # In (X, Z) plane, signed CCW angle from a to b is (a.x*b.z - a.z*b.x).
        # Normal pointing OUT of CCW-from-v_end? Check explicitly with midpoint `mid = (v_start + v_end).normalized()`.
        mid = (v_start + v_end).normalized()
        n1 = norm2(-v_start.z, v_start.x)
        if mid.dot(n1) > 0.0:
            n1 = -n1
        n2 = norm2(-v_end.z, v_end.x)
        if mid.dot(n2) > 0.0:
            n2 = -n2
        pls = [((0, 0, 0), n1), ((0, 0, 0), n2), (inner_pt, inner_rm)]
        pieces.append((nm, pls, dvec, drop_f, tilt))
    return pieces


def build_fractured_block(opt, kind, parent_loc, name_prefix, is_blue=False, outline_t=0.011):
    """Build an intact mesh (shown ONLY at frac == 0) + fractured piece group at parent_loc."""
    base_kind = "mummy" if kind in ("mummy", "blue") else "scale"
    base_me = import_base_mesh(base_kind)
    outer_mat = make_stone_material(base_kind, blue_mummy=is_blue)
    inner_tag = "blue" if is_blue else base_kind
    inner_mat = make_interior_material(inner_tag)

    if opt == "a":
        blueprint = build_planes_a_stone() if base_kind == "scale" else build_planes_a_mummy()
    elif opt == "b":
        blueprint = build_planes_b_stone() if base_kind == "scale" else build_planes_b_mummy()
    else:
        blueprint = build_planes_c_stone() if base_kind == "scale" else build_planes_c_mummy()

    root = bpy.data.objects.new(f"{name_prefix}_root", None)
    bpy.context.collection.objects.link(root)
    root.location = Vector(parent_loc)

    # Intact whole block (zero seam lines when hits == 0!)
    intact_me = base_me.copy()
    intact_me.name = f"Mesh_{name_prefix}_intact"
    intact_me.materials.clear()
    intact_me.materials.append(outer_mat)
    intact_ob = bpy.data.objects.new(f"{name_prefix}_intact", intact_me)
    bpy.context.collection.objects.link(intact_ob)
    intact_ob.parent = root
    if outline_t > 0.0:
        add_outline(intact_ob, outline_t)

    pieces = []
    for idx, (nm, pls, dvec, drop_frac, tilt_deg) in enumerate(blueprint):
        ob = slice_piece(
            base_me, pls, f"{name_prefix}_{nm}",
            outer_mat, inner_mat, jagged=0.0,
            seed=idx * 17 + (3 if base_kind == "scale" else 91) + (ord(opt) * 7),
            outline_t=outline_t,
            flat_outer=(base_kind == "scale"),
        )
        if ob is None:
            continue
        ob.parent = root
        pieces.append({
            "ob": ob,
            "name": nm,
            "dir": Vector(dvec).normalized(),
            "drop_frac": float(drop_frac),
            "tilt": math.radians(tilt_deg),
            "is_flake": (opt == "b" and (nm.startswith("f") or nm.startswith("mf"))),
            "is_crater": (opt == "c" and nm.startswith("crater")),
            "idx": idx,
        })
    return {"root": root, "intact": intact_ob, "pieces": pieces, "opt": opt, "kind": kind, "is_blue": is_blue,
            "base_loc": Vector(parent_loc), "inner_mat": inner_mat, "outer_mat": outer_mat}


# ---------------------------------------------------------------------------
# Per-frame deterministic pose evaluation (clean, fast, zero stale keyframes!)
# ---------------------------------------------------------------------------

def camera_shake_offset(opt, events_for_seg, frame):
    """Tailored camera shake per option (NO phone vibration!)."""
    ox = oz = 0.0
    for ev in events_for_seg:
        dt = frame - ev["frame"]
        if dt < 0 or dt > 12:
            continue
        t = dt / FPS
        amp = (0.045 + 0.065 * ev["frac"]) * (1.85 if ev["broken"] else 1.0)
        if opt == "a":
            # Crisp downward hammer-drop jolt + damped vertical bounce
            oz -= amp * math.exp(-t * 14.0) * math.cos(t * 42.0)
            ox += amp * 0.22 * math.exp(-t * 18.0) * math.sin(t * 36.0)
        elif opt == "b":
            # Snappy lateral oblique flick opposite the detached chunk
            sgn = 1.0 if (ev["hit"] % 2 == 0) else -1.0
            ox += sgn * amp * 0.85 * math.exp(-t * 19.0) * math.cos(t * 50.0)
            oz += amp * 0.35 * math.exp(-t * 21.0) * math.sin(t * 44.0)
        else:
            # Concentric 2-axis micro-rumble escalating exponentially, 2-stage break jolt
            esc = 0.55 + 1.15 * (ev["frac"] ** 1.7)
            ox += amp * esc * 0.65 * math.exp(-t * 11.0) * math.sin(t * 78.0 + ev["hit"])
            oz += amp * esc * 0.65 * math.exp(-t * 11.0) * math.cos(t * 72.0 + ev["hit"] * 1.4)
            if ev["broken"] and dt >= 2:
                t2 = (dt - 2) / FPS
                oz -= amp * 0.72 * math.exp(-t2 * 12.0) * math.cos(t2 * 40.0)
    return Vector((ox, 0.0, oz))


def apply_block_state(blk, frac, impact_dt=999, drop_dts=None, broken_dt=-1, shard_scale=1.0):
    """Pose every sliced piece cleanly from damage fraction `frac` (0..1) and frames since last tap/break.

    `drop_dts`: dict mapping piece index -> frames since that chunk detached (None = still seated).
    `broken_dt`: >= 0 when final break happened `broken_dt` frames ago.
    """
    opt = blk["opt"]
    pieces = blk["pieces"]
    root = blk["root"]
    if drop_dts is None:
        drop_dts = {}

    # Subtle crisp squash/recoil on tap (instant response, settles in 3-4 frames)
    if 0 <= impact_dt <= 5 and broken_dt < 0:
        u = impact_dt / 5.0
        punch = math.exp(-u * 3.8)
        root.scale = Vector((1.0 + 0.075 * punch, 1.0 + 0.05 * punch, 1.0 - 0.095 * punch))
        root.location = blk["base_loc"] + Vector((0.0, 0.06 * punch, -0.025 * punch))
    elif broken_dt >= 0:
        root.scale = Vector((1.0, 1.0, 1.0))
        root.location = blk["base_loc"]
    else:
        root.scale = Vector((1.0, 1.0, 1.0))
        root.location = blk["base_loc"]

    # Show pure intact mesh when undamaged (zero pre-crack seams!); switch to sliced pieces on tap 1+
    is_intact = (frac <= 0.001 and broken_dt < 0)
    intact_ob = blk.get("intact")
    if intact_ob is not None:
        intact_ob.hide_render = not is_intact
    if is_intact:
        for p in pieces:
            p["ob"].hide_render = True
        return

    for p in pieces:
        ob = p["ob"]
        idx = p["idx"]
        d = p["dir"]
        dt_drop = drop_dts.get(idx)

        # Case 1: Final break explosion (or blue mummy rising flame disintegration!)
        if broken_dt >= 0:
            t = broken_dt / FPS
            if blk["is_blue"]:
                # Blue mummy: cracked slabs flare electric cyan-blue, lift, splay, and erode upward in flames!
                ob.hide_render = (t > 0.72)
                if not ob.hide_render:
                    k = min(1.0, t / 0.65)
                    ob.location = Vector((d.x * t * 1.15, d.y * t * 0.45, d.z * t * 0.60 + 0.95 * t - 0.45 * t * t)) * shard_scale
                    ob.rotation_euler = Euler((t * 2.2 * (1 if idx % 2 else -1), p["tilt"] + t * 2.6, t * 2.4 * (1 if idx % 2 else -1)))
                    sc = max(0.02, 1.0 - (k ** 1.35) * 0.98)
                    ob.scale = Vector((sc, sc, sc))
            else:
                ob.hide_render = (t > 1.15)
                if not ob.hide_render:
                    v0 = 2.6 + (idx % 3) * 0.55
                    # Heavy tumbling slabs falling with gravity
                    vx = d.x * v0 * 0.72 * shard_scale
                    vy = (d.y * 0.9 - 0.85) * 0.65 * shard_scale
                    vz = (d.z * 0.9 + 0.95) * v0 * 0.48 * shard_scale
                    g = 11.5 * shard_scale
                    ob.location = Vector((vx * t, vy * t, vz * t - 0.5 * g * t * t))
                    sp = (1.0 if idx % 2 == 0 else -1.0)
                    ob.rotation_euler = Euler((t * 5.2 * sp, p["tilt"] + t * 4.1 * sp, t * 6.0 * -sp))
                    fade = 1.0 if t < 0.70 else max(0.02, 1.0 - (t - 0.70) / 0.42)
                    ob.scale = Vector((fade, fade, fade))
            continue

        # Case 2: Chunk detached mid-sequence (ballistic drop!)
        if dt_drop is not None:
            if dt_drop < 0:
                ob.hide_render = False
                ob.location = Vector((0, 0, 0))
                ob.rotation_euler = Euler((0, 0, 0))
                ob.scale = Vector((1, 1, 1))
            elif dt_drop > 15:
                ob.hide_render = True
            else:
                ob.hide_render = False
                t = dt_drop / FPS
                v_xy = 1.9 * shard_scale
                g = 12.5 * shard_scale
                vy = (0.9 if p["is_crater"] else -0.55) * 1.4 * shard_scale
                vz_0 = (-0.2 if p["is_crater"] else 1.15) * shard_scale
                ob.location = Vector((d.x * v_xy * t, vy * t, d.z * 0.45 * t + vz_0 * t - 0.5 * g * t * t))
                sp = 1.0 if idx % 2 == 0 else -1.0
                ob.rotation_euler = Euler((t * 4.8 * sp, p["tilt"] + t * 5.4, t * 5.2 * -sp))
                sc = 1.0 if t < 0.35 else max(0.05, 1.0 - (t - 0.35) / 0.30)
                ob.scale = Vector((sc, sc, sc))
            continue

        # Case 3: Seated chunk wearing progressively with `frac` (0..0.95)
        ob.hide_render = False
        ob.scale = Vector((1, 1, 1))
        if frac <= 0.001:
            ob.location = Vector((0, 0, 0))
            ob.rotation_euler = Euler((0, 0, 0))
            continue

        if opt == "a":
            # Quarry wedge splitting: bold widening rifts + fault step, kept strictly inside 1 tile width!
            gap = (0.018 + 0.050 * (frac ** 0.92)) * (0.85 if blk["kind"] in ("mummy", "blue") else 1.0)
            if 0 <= impact_dt <= 3:
                gap += 0.013 * (1.0 - impact_dt / 4.0)
            step_z = (0.008 + 0.022 * frac) * (1.0 if p["name"] in ("L_top", "R_top", "crown_L", "crown_R") else -1.0)
            psc = 0.96 - 0.10 * frac
            ob.scale = Vector((psc, 1.0, psc))
            ob.location = Vector((d.x * gap, d.y * gap * 0.25, d.z * gap * 0.72 + step_z * 0.4))
            ang_y = p["tilt"] * (0.18 + 0.58 * frac)
            ob.rotation_euler = Euler((0.0, ang_y, 0.0))
        elif opt == "b":
            # Edge spalling: detached flakes vanish (Case 2 above); remaining core cracks slightly after frac >= 0.45
            if p["is_flake"]:
                wiggle = max(0.0, frac - (p["drop_frac"] - 0.18))
                ob.location = Vector((d.x * wiggle * 0.10, d.y * wiggle * 0.06, d.z * wiggle * 0.10))
                ob.rotation_euler = Euler((0, p["tilt"] * wiggle * 0.35, 0))
            else:
                k = max(0.0, (frac - 0.35) / 0.65)
                gap = 0.014 * k + (0.022 * (frac ** 1.1) if frac > 0.5 else 0.0)
                ob.scale = Vector((0.97 - 0.06 * k, 1.0, 0.97 - 0.06 * k))
                ob.location = Vector((d.x * gap * 1.25, d.y * gap * 0.2, d.z * gap * 1.0))
                ob.rotation_euler = Euler((0, p["tilt"] * k * 0.65, 0))
        else:
            # Radial shatter web: starburst cracks widen from central crater outward inside 1 tile width!
            gap = 0.016 + 0.048 * (frac ** 0.95)
            if 0 <= impact_dt <= 3:
                gap += 0.014 * (1.0 - impact_dt / 4.0)
            if p["is_crater"]:
                ob.scale = Vector((0.94 - 0.12 * frac, 1.0, 0.94 - 0.12 * frac))
                ob.location = Vector((d.x * gap * 0.15, 0.06 + 0.12 * frac, d.z * gap * 0.15))
                ob.rotation_euler = Euler((0.18 * frac, p["tilt"] * frac * 0.4, 0.0))
            else:
                psc = 0.95 - 0.13 * frac
                ob.scale = Vector((psc, 1.0, psc))
                ob.location = Vector((d.x * gap, d.y * gap * 0.35, d.z * gap))
                ob.rotation_euler = Euler((0.0, p["tilt"] * (0.16 + 0.55 * frac), 0.0))


def set_blue_emission(blk, dt_break):
    if not blk["is_blue"]:
        return
    outer = get_bsdf(blk["outer_mat"])
    inner = get_bsdf(blk["inner_mat"])
    if dt_break < 0:
        outer.inputs["Emission Strength"].default_value = 0.26
        inner.inputs["Emission Strength"].default_value = 1.4
    else:
        t = dt_break / FPS
        flare = math.exp(-((t - 0.08) ** 2) / 0.022)
        outer.inputs["Emission Strength"].default_value = 0.26 + 4.8 * flare
        inner.inputs["Emission Strength"].default_value = 1.4 + 14.0 * flare


# ---------------------------------------------------------------------------
# Solid shard pool + 3D blue flame pool
# ---------------------------------------------------------------------------

def make_shard_pool(kind, count=24, size=0.078):
    mat = make_shard_material(kind)
    pool = []
    for i in range(count):
        me = make_shard_mesh(f"Shard_{kind}_{i}", mat, size=size * (0.72 + (i % 4) * 0.22), seed=i * 31 + 7)
        ob = bpy.data.objects.new(f"Shard_{kind}_{i}", me)
        ob.hide_render = True
        bpy.context.collection.objects.link(ob)
        pool.append(ob)
    return pool


def make_blue_flame_pool(count=22):
    m_core = make_flame_material("FlameBlueCore", (0.34, 0.80, 1.0), 1.95)
    m_mid = make_flame_material("FlameBlueMid", (0.06, 0.44, 1.0), 1.65)
    m_outer = make_flame_material("FlameBlueOuter", (0.02, 0.14, 0.82), 1.45)
    mats = [m_outer, m_mid, m_core]
    pool = []
    rng = random.Random(404)
    for i in range(count):
        tier = 2 if i % 4 == 0 else (1 if i % 2 == 0 else 0)
        me = make_flame_tongue_mesh(f"FlameTongue_{i}", mats[tier])
        ob = bpy.data.objects.new(f"FlameTongue_{i}", me)
        ob.hide_render = True
        bpy.context.collection.objects.link(ob)
        pool.append({
            "ob": ob,
            "ox": rng.uniform(-0.30, 0.30),
            "oy": rng.uniform(-0.18, 0.08),
            "oz": rng.uniform(-0.32, 0.06),
            "speed": rng.uniform(0.95, 1.65),
            "scale": rng.uniform(0.58, 1.05) * (0.68 if tier == 2 else 1.0),
            "delay": rng.uniform(0.0, 0.16),
            "dur": rng.uniform(0.55, 1.02),
            "phase": rng.uniform(0.0, math.tau),
            "tier": tier,
        })
    return pool


def update_blue_flames(pool, origin, dt_break, idle=False, t_idle=0.0):
    for f in pool:
        ob = f["ob"]
        if idle:
            # Small licking ambient blue flames peeking behind the block rim
            if f["tier"] == 0 and f["oz"] > -0.25:
                ob.hide_render = False
                lick = 0.72 + 0.28 * math.sin(t_idle * 11.0 + f["phase"])
                ob.location = origin + Vector((f["ox"] * 1.15, 0.16, 0.34 + 0.04 * math.sin(t_idle * 8.0 + f["phase"])))
                ob.scale = Vector((0.48 * f["scale"], 0.48 * f["scale"], 0.36 * f["scale"] * lick))
                ob.rotation_euler = Euler((0.0, math.sin(t_idle * 9.0 + f["phase"]) * 0.22, 0.0))
            else:
                ob.hide_render = True
            continue
        if dt_break < 0:
            ob.hide_render = True
            continue
        t = (dt_break / FPS) - f["delay"]
        if t < 0.0 or t > f["dur"]:
            ob.hide_render = True
            continue
        u = t / f["dur"]
        env = math.sin(min(1.0, u / 0.22) * math.pi * 0.5) * ((1.0 - max(0.0, u - 0.22) / 0.78) ** 0.9)
        ob.hide_render = False
        sway = math.sin(t * 14.0 + f["phase"]) * 0.09
        ob.location = origin + Vector((f["ox"] * (1.0 + 0.55 * u) + sway, f["oy"], f["oz"] + f["speed"] * t * 0.68))
        sx = f["scale"] * env * (1.18 - 0.45 * u)
        sz = f["scale"] * env * (1.25 + 0.95 * math.sin(u * math.pi))
        ob.scale = Vector((sx, sx, sz))
        ob.rotation_euler = Euler((0.0, sway * 3.0, math.sin(f["phase"]) * 0.35))


def emit_shards_for_events(pool, origin, events_for_target, frame, spread_scale=1.0):
    """Deterministically place active ballistic shards emitted by recent tap/break events."""
    for ob in pool:
        ob.hide_render = True
    cur = 0
    for ev in events_for_target:
        dt = frame - ev["frame"]
        if dt < 0 or dt > 16:
            continue
        t = dt / FPS
        cnt = 10 if ev["broken"] else 4
        rng = random.Random(ev["frame"] * 131 + ev["hit"] * 17)
        for _ in range(cnt):
            if cur >= len(pool):
                return
            ob = pool[cur]
            cur += 1
            a = rng.uniform(0.0, math.tau)
            spd = rng.uniform(1.3, 3.0) * (1.35 if ev["broken"] else 0.85) * spread_scale
            vx = math.cos(a) * spd * (0.62 if spread_scale < 0.8 else 0.85)
            vz = (math.sin(a) * 0.65 + 1.05) * spd * 0.68
            vy = rng.uniform(-0.85, -0.15) * spread_scale
            g = 11.8 * max(0.7, spread_scale)
            ob.hide_render = False
            ox = rng.uniform(-0.22, 0.22) * spread_scale
            oz = rng.uniform(-0.18, 0.22) * spread_scale
            ob.location = origin + Vector((ox + vx * t, -0.26 + vy * t, oz + vz * t - 0.5 * g * t * t))
            sp = rng.uniform(-8.0, 8.0)
            ob.rotation_euler = Euler((sp * t, sp * 0.7 * t, sp * 1.1 * t))
            sc = max(0.15, 1.0 - max(0.0, t - 0.30) / 0.35)
            ob.scale = Vector((sc, sc, sc))


def piece_drop_map(blk, events_for_target, frame):
    """Map piece index -> frames since it detached (None if still seated or never drops)."""
    drops = {}
    # Find latest frac before/at frame
    hit_events = [e for e in events_for_target if e["frame"] <= frame]
    if not hit_events:
        return drops
    for p in blk["pieces"]:
        if p["drop_frac"] > 1.5:
            continue
        for ev in hit_events:
            if ev["frac"] + 1e-4 >= p["drop_frac"] and not ev["broken"]:
                drops[p["idx"]] = frame - ev["frame"]
                break
    return drops


def latest_hit(events_for_target, frame):
    frac = 0.0
    imp_dt = 999
    brk_dt = -1
    for ev in events_for_target:
        if ev["frame"] <= frame:
            if ev["broken"]:
                brk_dt = frame - ev["frame"]
                frac = 1.0
            else:
                frac = ev["frac"]
                imp_dt = frame - ev["frame"]
    return frac, imp_dt, brk_dt


def load_timeline():
    with open(TIMELINE_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def save_render(sc, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------------------
# Fast Test-Still Gate (Step 4: verify orientation, cracks, eyes, 80px scale)
# ---------------------------------------------------------------------------

def render_test_stills():
    t0 = time.time()
    test_dir = os.path.join(OUT_DIR, "_test_stills")
    os.makedirs(test_dir, exist_ok=True)
    for opt in ("a", "b", "c"):
        sc, cam, _, _ = setup_studio(w=VID_W, h=VID_H, samples=12)
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = 5.4
        cam.location = Vector((0.0, -4.0, 0.08))

        s0 = build_fractured_block(opt, "scale", (-1.85, 0, 0.62), f"s0_{opt}")
        s5 = build_fractured_block(opt, "scale", (-0.62, 0, 0.62), f"s5_{opt}")
        s9 = build_fractured_block(opt, "scale", (0.62, 0, 0.62), f"s9_{opt}")
        b_brk = build_fractured_block(opt, "blue", (1.85, 0, 0.56), f"bb_{opt}", is_blue=True)

        m0 = build_fractured_block(opt, "mummy", (-1.85, 0, -0.62), f"m0_{opt}")
        m2 = build_fractured_block(opt, "mummy", (-0.62, 0, -0.62), f"m2_{opt}")
        m4 = build_fractured_block(opt, "mummy", (0.62, 0, -0.62), f"m4_{opt}")
        s_sun_me = import_base_mesh("sun")
        sun_ob = bpy.data.objects.new(f"sun_ref_{opt}", s_sun_me)
        sun_ob.data.materials.append(make_stone_material("sun"))
        add_outline(sun_ob, 0.011)
        sun_ob.location = Vector((1.85, 0, -0.62))
        bpy.context.collection.objects.link(sun_ob)

        apply_block_state(s0, 0.0)
        apply_block_state(s5, 0.5, drop_dts={p["idx"]: 20 for p in s5["pieces"] if p["drop_frac"] <= 0.5})
        apply_block_state(s9, 0.9, drop_dts={p["idx"]: 20 for p in s9["pieces"] if p["drop_frac"] <= 0.9})
        apply_block_state(b_brk, 1.0, broken_dt=6)
        set_blue_emission(b_brk, 6)
        flames = make_blue_flame_pool(22)
        update_blue_flames(flames, Vector((1.85, 0, 0.56)), dt_break=6)

        apply_block_state(m0, 0.0)
        apply_block_state(m2, 0.4, drop_dts={p["idx"]: 20 for p in m2["pieces"] if p["drop_frac"] <= 0.4})
        apply_block_state(m4, 0.8, drop_dts={p["idx"]: 20 for p in m4["pieces"] if p["drop_frac"] <= 0.8})

        save_render(sc, os.path.join(test_dir, f"test_{opt}.png"))
    purge_orphans()
    print(f"TEST_STILLS_OK in {time.time() - t0:.1f}s -> {test_dir}")


# ---------------------------------------------------------------------------
# Full option render (stage stills + video segments 1..5)
# ---------------------------------------------------------------------------

def render_stage_stills(opt):
    """Render clean 256x256 stills for every individual stage of stone, red mummy, and blue mummy."""
    st_dir = os.path.join(OUT_DIR, "_raw_stills", opt)
    os.makedirs(st_dir, exist_ok=True)
    sc, cam, _, _ = setup_studio(w=STILL_SZ, h=STILL_SZ, samples=14)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1.62
    cam.location = Vector((0.0, -4.0, 0.0))

    # Stone 0..10 (10 = break peak)
    sblk = build_fractured_block(opt, "scale", (0, 0, 0), f"st_s_{opt}")
    for h in range(10):
        frac = h / 10.0
        drops = {p["idx"]: 20 for p in sblk["pieces"] if p["drop_frac"] <= frac + 1e-4} if h > 0 else {}
        apply_block_state(sblk, frac, drop_dts=drops)
        save_render(sc, os.path.join(st_dir, f"rock_{h:02d}.png"))
    apply_block_state(sblk, 1.0, broken_dt=4)
    save_render(sc, os.path.join(st_dir, "rock_10_brk.png"))

    # Stone 6-tap chisel strip (1..5; 6 = break peak)
    for h in range(1, 6):
        frac = h / 6.0
        drops = {p["idx"]: 20 for p in sblk["pieces"] if p["drop_frac"] <= frac + 1e-4}
        apply_block_state(sblk, frac, drop_dts=drops)
        save_render(sc, os.path.join(st_dir, f"rock6_{h}.png"))

    # Remove stone pieces + intact mesh
    if sblk.get("intact") is not None:
        bpy.data.objects.remove(sblk["intact"], do_unlink=True)
    for p in sblk["pieces"]:
        bpy.data.objects.remove(p["ob"], do_unlink=True)
    bpy.data.objects.remove(sblk["root"], do_unlink=True)

    # Red mummy 0..5 (5 = break peak)
    mblk = build_fractured_block(opt, "mummy", (0, 0, 0), f"st_m_{opt}")
    for h in range(5):
        frac = h / 5.0
        drops = {p["idx"]: 20 for p in mblk["pieces"] if p["drop_frac"] <= frac + 1e-4} if h > 0 else {}
        apply_block_state(mblk, frac, drop_dts=drops)
        save_render(sc, os.path.join(st_dir, f"mummy_{h}.png"))
    apply_block_state(mblk, 1.0, broken_dt=4)
    save_render(sc, os.path.join(st_dir, "mummy_5_brk.png"))
    for h in (1, 2):
        frac = h / 3.0
        drops = {p["idx"]: 20 for p in mblk["pieces"] if p["drop_frac"] <= frac + 1e-4}
        apply_block_state(mblk, frac, drop_dts=drops)
        save_render(sc, os.path.join(st_dir, f"mummy3_{h}.png"))

    if mblk.get("intact") is not None:
        bpy.data.objects.remove(mblk["intact"], do_unlink=True)
    for p in mblk["pieces"]:
        bpy.data.objects.remove(p["ob"], do_unlink=True)
    bpy.data.objects.remove(mblk["root"], do_unlink=True)

    # Blue mummy 0, 2, 4 + flame break peak
    bblk = build_fractured_block(opt, "blue", (0, 0, 0), f"st_b_{opt}", is_blue=True)
    flames = make_blue_flame_pool(22)
    for h in (0, 2, 4):
        frac = h / 5.0
        drops = {p["idx"]: 20 for p in bblk["pieces"] if p["drop_frac"] <= frac + 1e-4} if h > 0 else {}
        apply_block_state(bblk, frac, drop_dts=drops)
        set_blue_emission(bblk, -1)
        update_blue_flames(flames, Vector((0, 0, 0)), -1, idle=True, t_idle=h * 0.4)
        save_render(sc, os.path.join(st_dir, f"blue_{h}.png"))
    apply_block_state(bblk, 1.0, broken_dt=6)
    set_blue_emission(bblk, 6)
    update_blue_flames(flames, Vector((0, 0, 0)), 6)
    save_render(sc, os.path.join(st_dir, "blue_5_brk.png"))


def render_video_segments(opt, part="all"):
    """Render frames 0..615 (segments 1..5) matching timeline.json identically.

    part: 'all' | 'seg1' (0..135) | 'seg2' (136..289) | 'seg4' (386..489) | 'seg3' (290..385) | 'seg5' (490..615)
    """
    tl = load_timeline()
    events = tl["events"]
    fr_dir = os.path.join(OUT_DIR, "_raw_frames", opt)
    os.makedirs(fr_dir, exist_ok=True)

    # --- Segments 1, 2, 4: Hero single-block framing (stone or mummy large in center) ---
    if part in ("all", "seg1", "seg2", "seg4"):
        sc, cam, _, _ = setup_studio(w=VID_W, h=VID_H, samples=10)
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = 3.10
        base_cam = Vector((0.0, -4.0, 0.04))
        cam.location = base_cam

        sblk = build_fractured_block(opt, "scale", (0, 0, 0), f"hv_s_{opt}")
        mblk = build_fractured_block(opt, "mummy", (0, 0, 0), f"hv_m_{opt}")
        bblk = build_fractured_block(opt, "blue", (0, 0, 0), f"hv_b_{opt}", is_blue=True)
        r_shards = make_shard_pool("scale", 22, 0.072)
        m_shards = make_shard_pool("mummy", 20, 0.068)
        b_shards = make_shard_pool("blue", 18, 0.060)
        flames = make_blue_flame_pool(22)

        def show_only(target):
            for blk in (sblk, mblk, bblk):
                vis = (blk is target)
                if blk.get("intact") is not None:
                    blk["intact"].hide_render = not vis
                for p in blk["pieces"]:
                    p["ob"].hide_render = not vis
            if target is not bblk:
                for fl in flames:
                    fl["ob"].hide_render = True

        if part in ("all", "seg1"):
            ev1 = [e for e in events if e["seg"] == "pedra_10"]
            for f in range(0, 136):
                show_only(sblk)
                frac, idt, bdt = latest_hit(ev1, f)
                drops = piece_drop_map(sblk, ev1, f)
                apply_block_state(sblk, frac, idt, drops, bdt)
                emit_shards_for_events(r_shards, Vector((0, 0, 0)), ev1, f)
                cam.location = base_cam + camera_shake_offset(opt, ev1, f)
                save_render(sc, os.path.join(fr_dir, f"f_{f:04d}.png"))

        if part in ("all", "seg2"):
            for ob in r_shards:
                ob.hide_render = True
            ev2m = [e for e in events if e["seg"] == "mumia_5_e_azul" and e["kind"] == "mummy"]
            for f in range(136, 220):
                show_only(mblk)
                frac, idt, bdt = latest_hit(ev2m, f)
                drops = piece_drop_map(mblk, ev2m, f)
                apply_block_state(mblk, frac, idt, drops, bdt)
                emit_shards_for_events(m_shards, Vector((0, 0, 0)), ev2m, f)
                cam.location = base_cam + camera_shake_offset(opt, ev2m, f)
                save_render(sc, os.path.join(fr_dir, f"f_{f:04d}.png"))

            for ob in m_shards:
                ob.hide_render = True
            ev2b_real = [e for e in events if e["seg"] == "mumia_5_e_azul" and e["kind"] == "blue"]
            ev2b_with_pre = [{"frame": 195, "hit": 2, "max_hits": 5, "frac": 0.4, "broken": False}] + ev2b_real
            for f in range(220, 290):
                show_only(bblk)
                frac, idt, bdt = latest_hit(ev2b_with_pre, f)
                drops = piece_drop_map(bblk, ev2b_with_pre, f)
                apply_block_state(bblk, frac, idt if idt < 15 else 999, drops, bdt)
                set_blue_emission(bblk, bdt)
                update_blue_flames(flames, Vector((0, 0, 0)), bdt, idle=(bdt < 0), t_idle=f / FPS)
                emit_shards_for_events(b_shards, Vector((0, 0, 0)), ev2b_real, f)
                cam.location = base_cam + camera_shake_offset(opt, ev2b_real, f)
                save_render(sc, os.path.join(fr_dir, f"f_{f:04d}.png"))
            for ob in b_shards + [fl["ob"] for fl in flames]:
                ob.hide_render = True

        if part in ("all", "seg4"):
            ev4r = [e for e in events if e["seg"] == "rapidos" and e["kind"] == "rock"]
            ev4m = [e for e in events if e["seg"] == "rapidos" and e["kind"] == "mummy"]
            for f in range(386, 490):
                if f < 444:
                    show_only(sblk)
                    frac, idt, bdt = latest_hit(ev4r, f)
                    drops = piece_drop_map(sblk, ev4r, f)
                    apply_block_state(sblk, frac, idt, drops, bdt)
                    emit_shards_for_events(r_shards, Vector((0, 0, 0)), ev4r, f)
                    for ob in m_shards:
                        ob.hide_render = True
                    cam.location = base_cam + camera_shake_offset(opt, ev4r, f)
                else:
                    show_only(mblk)
                    frac, idt, bdt = latest_hit(ev4m, f)
                    drops = piece_drop_map(mblk, ev4m, f)
                    apply_block_state(mblk, frac, idt, drops, bdt)
                    emit_shards_for_events(m_shards, Vector((0, 0, 0)), ev4m, f)
                    for ob in r_shards:
                        ob.hide_render = True
                    cam.location = base_cam + camera_shake_offset(opt, ev4m, f)
                save_render(sc, os.path.join(fr_dir, f"f_{f:04d}.png"))

    # --- Segment 3: Cinzel do Pedreiro (side-by-side stone 6 taps + mummy 3 taps, 290..385) ---
    if part in ("all", "seg3"):
        sc, cam, _, _ = setup_studio(w=VID_W, h=VID_H, samples=10)
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = 4.25
        base_cam = Vector((0.0, -4.0, 0.04))
        s3 = build_fractured_block(opt, "scale", (-0.98, 0, 0), f"s3_{opt}")
        m3 = build_fractured_block(opt, "mummy", (0.98, 0, 0), f"m3_{opt}")
        rs3 = make_shard_pool("scale", 20, 0.068)
        ms3 = make_shard_pool("mummy", 18, 0.064)
        ev3r = [e for e in events if e["seg"] == "cinzel_6_3" and e["kind"] == "rock"]
        ev3m = [e for e in events if e["seg"] == "cinzel_6_3" and e["kind"] == "mummy"]
        ev3_all = ev3r + ev3m
        for f in range(290, 386):
            fr, ir, br = latest_hit(ev3r, f)
            apply_block_state(s3, fr, ir, piece_drop_map(s3, ev3r, f), br)
            emit_shards_for_events(rs3, Vector((-0.98, 0, 0)), ev3r, f)
            fm, im, bm = latest_hit(ev3m, f)
            apply_block_state(m3, fm, im, piece_drop_map(m3, ev3m, f), bm)
            emit_shards_for_events(ms3, Vector((0.98, 0, 0)), ev3m, f)
            cam.location = base_cam + camera_shake_offset(opt, ev3_all, f)
            save_render(sc, os.path.join(fr_dir, f"f_{f:04d}.png"))

    # --- Segment 5: Real 80px size inside 7x4 Egistone neighbor board (490..615) ---
    if part in ("all", "seg5"):
        sc, cam, _, _ = setup_studio(w=VID_W, h=VID_H, samples=10)
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = 9.54
        base_cam = Vector((0.0, -4.0, 0.0))
        grid_kinds = [
            ["sun", "eye", "lotus", "ankh", "scarab", "pyramid", "sun"],
            ["scarab", "pyramid", "TARGET_S", "sun", "TARGET_M", "eye", "lotus"],
            ["ankh", "lotus", "eye", "scarab", "pyramid", "ankh", "scarab"],
            ["pyramid", "sun", "ankh", "lotus", "eye", "sun", "eye"],
        ]
        mats_cache = {}
        s5_pos = None
        m5_pos = None
        for r in range(4):
            for c in range(7):
                x = (c - 3) * CELL
                z = (1.5 - r) * CELL
                gk = grid_kinds[r][c]
                if gk == "TARGET_S":
                    s5_pos = Vector((x, 0, z))
                    continue
                if gk == "TARGET_M":
                    m5_pos = Vector((x, 0, z))
                    continue
                me = import_base_mesh(gk)
                if gk not in mats_cache:
                    mats_cache[gk] = make_stone_material(gk)
                ob = bpy.data.objects.new(f"nb_{r}_{c}", me)
                if len(ob.data.materials) == 0:
                    ob.data.materials.append(mats_cache[gk])
                add_outline(ob, 0.011)
                ob.location = Vector((x, 0, z))
                bpy.context.collection.objects.link(ob)

        s5 = build_fractured_block(opt, "scale", s5_pos, f"s5b_{opt}")
        m5 = build_fractured_block(opt, "mummy", m5_pos, f"m5b_{opt}")
        rs5 = make_shard_pool("scale", 20, 0.068)
        ms5 = make_shard_pool("mummy", 18, 0.064)
        ev5r = [e for e in events if e["seg"] == "vizinhos_80px" and e["kind"] == "rock"]
        ev5m = [e for e in events if e["seg"] == "vizinhos_80px" and e["kind"] == "mummy"]
        ev5_all = ev5r + ev5m
        for f in range(490, 616):
            fr, ir, br = latest_hit(ev5r, f)
            apply_block_state(s5, fr, ir, piece_drop_map(s5, ev5r, f), br, shard_scale=0.58)
            emit_shards_for_events(rs5, s5_pos, ev5r, f, spread_scale=0.58)
            fm, im, bm = latest_hit(ev5m, f)
            apply_block_state(m5, fm, im, piece_drop_map(m5, ev5m, f), bm, shard_scale=0.58)
            emit_shards_for_events(ms5, m5_pos, ev5m, f, spread_scale=0.58)
            cam.location = base_cam + camera_shake_offset(opt, ev5_all, f)
            save_render(sc, os.path.join(fr_dir, f"f_{f:04d}.png"))


def render_option(opt):
    t0 = time.time()
    render_stage_stills(opt)
    render_video_segments(opt)
    purge_orphans()
    dt = time.time() - t0
    print(f"OPTION_{opt.upper()}_DONE in {dt:.1f}s ({dt/60:.2f} min)")
    return dt
