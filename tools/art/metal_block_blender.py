"""Negative METAL block - three visual prototypes (Egistone, 2026-12-21).

Creator's brief:
  - Non-universal negative block of random active symbol type.
  - Always destroys 1 block directly below when it falls on top of it, and stops there
    (does not crush another metal block; crushed block simply vanishes).
  - Can only be moved if there are no left/right adjacent blocks (empty cells).
  - Destroyed in 1 match or by spells.
  - Own wave from phase 9, 1 block (phases 9-12) or random 1..3 (phase 13+),
    first timer 60 s, interval max(40, 60 - 3*(phase - 9)) s.

Three visual options transforming the real game stone itself (no loose stickers):
  A "Bronze Forjado"   - dark hammered iron-bronze metalization, beveled rim, 4 corner rivets,
                         symbol color tinted into the metallic painted face + crisp recessed glyph.
  B "Aço Escovado"     - cold brushed steel/lead sheen with strong diagonal specular contrast,
                         thick chamfered ingot edge, symbol color inlaid in crisp enamel.
  C "Ferro Fundido"    - rough cast iron with horizontal forged bands & subtle copper/rust patina
                         on edges, enameled symbol center reading clearly at 80 px.

Uses an Armature (`MetalRig`) for the drop-and-crush animation so Motion Lens
can analyze the heavy metallic timing, impact stop, and secondary settle.

Run inside Blender MCP:
    p = r'...\\tools\\art\\metal_block_blender.py'
    exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), {'__file__': p, '__name__': 'metal_builder'})
    run_all()
"""
import bpy
import json
import math
import os
import random
from mathutils import Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_p = os.path.join(REPO, "tools", "art", "sand_block_blender.py")
_g = {"__file__": _p, "__name__": "sand_helpers"}
exec(compile(open(_p, encoding="utf-8").read(), _p, "exec"), _g)
for _n in ("clear_scene", "activate", "node_math", "node_mix", "node_maprange", "node_noise", "node_bump",
           "stone_material", "import_stone", "make_box", "setup_studio", "render_still", "load_img"):
    globals()[_n] = _g[_n]

OUT_DIR = os.path.join(REPO, "docs", "art-previews", "bloco-metal-3-opcoes-2026-12-21")
IMG_DIR = os.path.join(OUT_DIR, "img")
VID_DIR = os.path.join(OUT_DIR, "video")
PITCH = 1.18
FPS = 24
SYMBOLS = ("sun", "ankh", "eye")


# ------------------------------------------------------------------ helpers

def ensure_dirs():
    for d in (OUT_DIR, IMG_DIR, VID_DIR):
        os.makedirs(d, exist_ok=True)


def set_input(node, name, val):
    if name in node.inputs:
        node.inputs[name].default_value = val


def new_mat(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    return mat, nt, nt.nodes["Principled BSDF"]


def load_stone_textures(kind):
    albedo = load_img("stone_%s_albedo.png" % kind, "sRGB")
    fx = load_img("stone_%s_fx.png" % kind, "Non-Color")
    return albedo, fx


def make_metal_stone_material(kind, opt):
    """Transforms the real stone texture into a heavy metallic block while keeping symbol & color legible."""
    mat, nt, bsdf = new_mat("Metal_%s_%s" % (opt, kind))
    tc = nt.nodes.new("ShaderNodeTexCoord")
    uv = tc.outputs["UV"]
    obj = tc.outputs["Object"]

    tex_col = nt.nodes.new("ShaderNodeTexImage")
    tex_col.image, tex_fx_img = load_stone_textures(kind)
    nt.links.new(uv, tex_col.inputs["Vector"])

    tex_fx = nt.nodes.new("ShaderNodeTexImage")
    tex_fx.image = tex_fx_img
    nt.links.new(uv, tex_fx.inputs["Vector"])

    sep_fx = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex_fx.outputs["Color"], sep_fx.inputs["Color"])
    glyph = sep_fx.outputs["Green"]  # 1 inside glyph/carving, 0 on flat face

    # Procedural textures per option
    if opt in ("A", "D"):
        # Hammered dark bronze-iron (also used for creator's D = A texture + B steel frame)
        vor = nt.nodes.new("ShaderNodeTexVoronoi")
        vor.feature = 'F1'
        vor.inputs["Scale"].default_value = 18.0
        nt.links.new(obj, vor.inputs["Vector"])
        n_fine = node_noise(nt, obj, 45.0, 4.0, 0.65)
        metal_base = (0.20, 0.16, 0.12, 1.0)
        metal_hi = (0.44, 0.34, 0.22, 1.0)
        metal_col = node_mix(nt, vor.outputs["Distance"], metal_base, metal_hi)
        # Blend symbol albedo firmly so type/color stays unmistakably readable
        tinted = node_mix(nt, 0.50, tex_col.outputs["Color"], metal_col)
        # Recessed darkened border + bright metallic rim around glyph
        glyph_dark = node_mix(nt, 0.42, tex_col.outputs["Color"], (0.06, 0.04, 0.03, 1.0))
        final_col = node_mix(nt, glyph, tinted, glyph_dark)
        rough = node_maprange(nt, vor.outputs["Distance"], 0.0, 0.85, 0.24, 0.46)
        metallic = 0.88
        h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', vor.outputs["Distance"], 0.65),
                      node_math(nt, 'MULTIPLY', n_fine, 0.22))
        bump_str = 0.52
    elif opt == "B":
        # Cold brushed steel / heavy lead ingot
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (1.8, 1.8, 22.0)
        nt.links.new(obj, mp.inputs["Vector"])
        brush = node_noise(nt, mp.outputs["Vector"], 16.0, 3.0, 0.72)
        steel_lo = (0.16, 0.19, 0.24, 1.0)
        steel_hi = (0.44, 0.49, 0.56, 1.0)
        metal_col = node_mix(nt, brush, steel_lo, steel_hi)
        # Keep symbol vivid like colored enamel inlaid into brushed steel
        face_col = node_mix(nt, 0.36, tex_col.outputs["Color"], metal_col)
        glyph_col = node_mix(nt, 0.18, tex_col.outputs["Color"], (0.68, 0.74, 0.82, 1.0))
        final_col = node_mix(nt, glyph, face_col, glyph_col)
        rough = node_maprange(nt, brush, 0.15, 0.85, 0.16, 0.34)
        metallic = 0.94
        h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', brush, 0.45),
                      node_math(nt, 'MULTIPLY', glyph, 0.35))
        bump_str = 0.32
    else:
        # Option C: Rough cast iron with copper/rust patina
        n_coarse = node_noise(nt, obj, 9.0, 6.0, 0.72)
        n_pit = node_noise(nt, obj, 36.0, 4.0, 0.78)
        iron_lo = (0.09, 0.095, 0.105, 1.0)
        iron_hi = (0.24, 0.22, 0.20, 1.0)
        rust = (0.34, 0.14, 0.06, 1.0)
        metal_col = node_mix(nt, n_coarse, iron_lo, iron_hi)
        rust_mask = node_maprange(nt, n_coarse, 0.60, 0.84, 0.0, 0.58)
        metal_col = node_mix(nt, rust_mask, metal_col, rust)
        face_col = node_mix(nt, 0.44, tex_col.outputs["Color"], metal_col)
        glyph_col = node_mix(nt, 0.25, tex_col.outputs["Color"], (0.14, 0.10, 0.08, 1.0))
        final_col = node_mix(nt, glyph, face_col, glyph_col)
        rough = node_maprange(nt, n_pit, 0.2, 0.85, 0.42, 0.72)
        metallic = 0.76
        h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', n_pit, 0.58),
                      node_math(nt, 'MULTIPLY', n_coarse, 0.30))
        bump_str = 0.68

    nt.links.new(final_col, bsdf.inputs["Base Color"])
    set_input(bsdf, "Metallic", metallic)
    nt.links.new(rough, bsdf.inputs["Roughness"])
    set_input(bsdf, "Specular IOR Level", 0.62)
    bump = node_bump(nt, h, bump_str, 0.022)
    nt.links.new(bump, bsdf.inputs["Normal"])
    return mat


def make_trim_material(opt):
    mat, nt, bsdf = new_mat("MetalTrim_%s" % opt)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n = node_noise(nt, tc.outputs["Object"], 28.0, 4.0, 0.68)
    if opt == "A":
        col = node_mix(nt, n, (0.28, 0.20, 0.11, 1.0), (0.62, 0.44, 0.22, 1.0))
        met, r0, r1 = 0.94, 0.20, 0.36
    elif opt in ("B", "D"):
        col = node_mix(nt, n, (0.24, 0.28, 0.34, 1.0), (0.72, 0.77, 0.84, 1.0))
        met, r0, r1 = 0.97, 0.12, 0.26
    else:
        col = node_mix(nt, n, (0.11, 0.10, 0.095, 1.0), (0.28, 0.16, 0.10, 1.0))
        met, r0, r1 = 0.82, 0.38, 0.62
    nt.links.new(col, bsdf.inputs["Base Color"])
    set_input(bsdf, "Metallic", met)
    nt.links.new(node_maprange(nt, n, 0.2, 0.8, r0, r1), bsdf.inputs["Roughness"])
    nt.links.new(node_bump(nt, n, 0.35, 0.015), bsdf.inputs["Normal"])
    return mat


def add_metal_details(parent, opt, trim_mat):
    """Adds subtle structural metal silhouette parts parented to the block."""
    parts = []
    if opt == "A":
        # 4 corner forged rivets + thin corner brackets on front/back rim
        for sx in (-1, 1):
            for sz in (-1, 1):
                bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.068,
                                                     location=(sx * 0.39, -0.24, sz * 0.39))
                rv = bpy.context.active_object
                rv.name = "%s_Rivet_%d_%d" % (parent.name, sx, sz)
                rv.scale = (1.0, 0.55, 1.0)
                bpy.ops.object.transform_apply(scale=True)
                rv.data.materials.append(trim_mat)
                bpy.ops.object.shade_smooth()
                parts.append(rv)
        # Top/bottom forged flange strips
        for sz in (-1, 1):
            bar = make_box("%s_Flange_%d" % (parent.name, sz), (0.495, 0.245, 0.036),
                           (0.0, 0.0, sz * 0.472), trim_mat, bevel=0.010)
            parts.append(bar)
    elif opt in ("B", "D"):
        # Thick chamfered steel side rails / ingot collar (no rivets)
        for sx in (-1, 1):
            rail = make_box("%s_Rail_%d" % (parent.name, sx), (0.044, 0.255, 0.495),
                            (sx * 0.478, 0.0, 0.0), trim_mat, bevel=0.014)
            parts.append(rail)
        for sz in (-1, 1):
            cap = make_box("%s_Cap_%d" % (parent.name, sz), (0.495, 0.255, 0.042),
                           (0.0, 0.0, sz * 0.478), trim_mat, bevel=0.014)
            parts.append(cap)
    else:
        # Option C: Heavy cast-iron horizontal bands wrapping the stone + corner lugs
        for sz in (-0.36, 0.36):
            band = make_box("%s_Band_%d" % (parent.name, int(sz * 100)), (0.518, 0.268, 0.056),
                            (0.0, 0.0, sz), trim_mat, bevel=0.014)
            parts.append(band)
        for sx in (-1, 1):
            for sz in (-1, 1):
                lug = make_box("%s_Lug_%d_%d" % (parent.name, sx, sz), (0.068, 0.274, 0.068),
                               (sx * 0.452, 0.0, sz * 0.448), trim_mat, bevel=0.012)
                parts.append(lug)

    for p in parts:
        p.parent = parent
    return parts


def build_metal_block(kind, opt, name, loc=(0, 0, 0), trim_mat=None):
    ob = import_stone(kind, name, loc=loc)
    mat = make_metal_stone_material(kind, opt)
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    if trim_mat is None:
        trim_mat = make_trim_material(opt)
    add_metal_details(ob, opt, trim_mat)
    return ob


def setup_metal_studio(cam_loc, cam_target, lens=52.0, res=(720, 460)):
    setup_studio(video=False)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = res[0]
    sc.render.resolution_y = res[1]
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.exposure = 0.25
    cam = sc.camera
    if cam is not None:
        cam.location = cam_loc
        d_cam = Vector(cam_target) - Vector(cam_loc)
        cam.rotation_euler = d_cam.to_track_quat('-Z', 'Y').to_euler()
        cam.data.lens = lens
    # Add crisp metallic rim/key light so brushed steel & bronze read immediately
    bpy.ops.object.light_add(type='AREA', location=(-2.4, -2.6, 2.2))
    key = bpy.context.active_object
    key.name = "MetalSpecKey"
    key.data.energy = 120.0
    key.data.size = 1.8
    d = Vector(cam_target) - key.location
    key.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.object.light_add(type='AREA', location=(2.6, -1.8, 1.4))
    rim = bpy.context.active_object
    rim.name = "MetalRim"
    rim.data.energy = 95.0
    rim.data.color = (0.78, 0.88, 1.0)
    rim.data.size = 1.2
    d = Vector(cam_target) - rim.location
    rim.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    return sc


def build_row_scene(opt):
    clear_scene()
    trim = make_trim_material(opt)
    for i, kind in enumerate(SYMBOLS):
        x = (i - 1) * PITCH
        build_metal_block(kind, opt, "Metal_%s_%s" % (opt, kind), loc=(x, 0.0, 0.0), trim_mat=trim)
    sc = setup_metal_studio((0.0, -5.65, 0.88), (0.0, 0.0, -0.02), lens=48.0, res=(1020, 420))
    return sc


def build_close_scene(opt):
    clear_scene()
    trim = make_trim_material(opt)
    ob = build_metal_block("ankh", opt, "MetalClose_%s" % opt, loc=(0.0, 0.0, 0.0), trim_mat=trim)
    ob.rotation_euler = (0.06, 0.0, -0.22)
    sc = setup_metal_studio((0.0, -2.05, 0.42), (0.0, 0.0, 0.0), lens=55.0, res=(540, 540))
    return sc


def build_drop_anim(opt):
    """Creates a rigged drop-and-crush animation (MetalRig) for Motion Lens + MP4 video."""
    clear_scene()
    trim = make_trim_material(opt)

    # Create Armature for Motion Lens analysis
    arm_data = bpy.data.armatures.new("MetalRigData")
    rig = bpy.data.objects.new("MetalRig", arm_data)
    bpy.context.scene.collection.objects.link(rig)
    activate(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    b_metal = arm_data.edit_bones.new("metal_body")
    b_metal.head = (0.0, 0.0, 0.0)
    b_metal.tail = (0.0, 0.0, 0.5)
    b_victim = arm_data.edit_bones.new("victim_block")
    b_victim.head = (0.0, 0.0, 0.0)
    b_victim.tail = (0.0, 0.0, 0.5)
    bpy.ops.object.mode_set(mode='OBJECT')

    # Parent using bone constraints (Copy Transforms / Child Of) or simple Copy Location+Scale
    # so world positions are crystal clear and predictable!
    metal = build_metal_block("sun", opt, "AnimMetal_%s" % opt, loc=(0.0, 0.0, 0.0), trim_mat=trim)
    c_m = metal.constraints.new('COPY_LOCATION')
    c_m.target = rig
    c_m.subtarget = "metal_body"
    c_ms = metal.constraints.new('COPY_SCALE')
    c_ms.target = rig
    c_ms.subtarget = "metal_body"

    victim = import_stone("pyramid", "AnimVictim_%s" % opt, loc=(0.0, 0.0, -1.0))
    c_v = victim.constraints.new('COPY_LOCATION')
    c_v.target = rig
    c_v.subtarget = "victim_block"
    c_vs = victim.constraints.new('COPY_SCALE')
    c_vs.target = rig
    c_vs.subtarget = "victim_block"

    # Floor slab below victim for visual context
    floor_mat, _, bsdf = new_mat("FloorSlate")
    set_input(bsdf, "Base Color", (0.09, 0.075, 0.06, 1.0))
    set_input(bsdf, "Roughness", 0.85)
    make_box("Floor", (2.8, 1.4, 0.08), (0.0, 0.0, -1.58), floor_mat, bevel=0.02)

    sc = bpy.context.scene
    sc.frame_start = 1
    sc.frame_end = 42
    sc.render.fps = FPS

    activate(rig)
    bpy.ops.object.mode_set(mode='POSE')
    pm = rig.pose.bones["metal_body"]
    pv = rig.pose.bones["victim_block"]
    pm.rotation_mode = 'XYZ'
    pv.rotation_mode = 'XYZ'

    def key_bone(pb, f, loc, scale=(1, 1, 1), rot=(0, 0, 0)):
        sc.frame_set(f)
        pb.location = loc
        pb.scale = scale
        pb.rotation_euler = rot
        pb.keyframe_insert(data_path="location", frame=f)
        pb.keyframe_insert(data_path="scale", frame=f)
        pb.keyframe_insert(data_path="rotation_euler", frame=f)

    # Floor of setup_studio() sits around z = -0.50, so victim sits at z = 0.0 and metal falls from +2.35 down to 0.0!
    key_bone(pm, 1,  (0.0, 2.35, 0.0), (1.0, 1.0, 1.0))
    key_bone(pm, 8,  (0.0, 2.22, 0.0), (1.0, 1.0, 1.0))
    key_bone(pm, 14, (0.0, 1.35, 0.0), (0.98, 1.03, 0.98))
    key_bone(pm, 18, (0.0, 0.00, 0.0), (1.05, 0.92, 1.05))
    key_bone(pm, 21, (0.0, 0.04, 0.0), (0.99, 1.01, 0.99))
    key_bone(pm, 25, (0.0, 0.00, 0.0), (1.0, 1.0, 1.0))
    key_bone(pm, 42, (0.0, 0.00, 0.0), (1.0, 1.0, 1.0))

    # Victim sits at z = 0.0 (on studio floor), gets crushed at frame 18 and vanishes
    key_bone(pv, 1,  (0.0, 0.00, 0.0), (1.0, 1.0, 1.0))
    key_bone(pv, 17, (0.0, 0.00, 0.0), (1.0, 1.0, 1.0))
    key_bone(pv, 19, (0.0, -0.34, 0.0), (1.26, 0.24, 1.26))
    key_bone(pv, 21, (0.0, -0.46, 0.0), (0.001, 0.001, 0.001))
    key_bone(pv, 42, (0.0, -0.46, 0.0), (0.001, 0.001, 0.001))

    bpy.ops.object.mode_set(mode='OBJECT')
    sc.frame_set(1)
    print("DEBUG f1 metal:", tuple(round(v, 2) for v in metal.matrix_world.translation),
          "victim:", tuple(round(v, 2) for v in victim.matrix_world.translation))
    sc.frame_set(18)
    print("DEBUG f18 metal:", tuple(round(v, 2) for v in metal.matrix_world.translation),
          "victim:", tuple(round(v, 2) for v in victim.matrix_world.translation))
    setup_metal_studio((0.0, -6.8, 1.35), (0.0, 0.0, 0.85), lens=44.0, res=(480, 480))
    # Remove the redundant Floor slab since setup_studio provides the ground
    fl = bpy.data.objects.get("Floor")
    if fl is not None:
        bpy.data.objects.remove(fl, do_unlink=True)
    return sc, rig


def run_motion_lens(rig):
    activate(rig)
    res = {"ran": False}
    try:
        r = bpy.ops.motionlens.analyze()
        res["ran"] = True
        res["op_result"] = str(r)
        # Collect summary properties if present on scene
        sc = bpy.context.scene
        ml = getattr(sc, "motionlens", None)
        if ml is not None:
            for attr in ("score", "overall_score", "summary", "issues_count"):
                if hasattr(ml, attr):
                    res[attr] = str(getattr(ml, attr))
        report_dir = os.path.join(OUT_DIR, "motion_lens")
        os.makedirs(report_dir, exist_ok=True)
        try:
            bpy.ops.motionlens.report()
        except Exception as e:
            res["report_err"] = str(e)
        res["scene_attrs"] = [a for a in dir(sc) if "motion" in a.lower() or "ml_" in a.lower()]
    except Exception as e:
        res["error"] = str(e)
    return res


def render_to(path):
    sc = bpy.context.scene
    sc.render.image_settings.file_format = 'PNG'
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def render_video(opt):
    import shutil, subprocess
    sc = bpy.context.scene
    frames_dir = os.path.join(VID_DIR, "_frames_%s" % opt)
    if os.path.isdir(frames_dir):
        shutil.rmtree(frames_dir)
    os.makedirs(frames_dir, exist_ok=True)
    sc.render.image_settings.file_format = 'PNG'
    sc.render.filepath = os.path.join(frames_dir, "f_")
    bpy.ops.render.render(animation=True)
    out_mp4 = os.path.join(VID_DIR, "metal_%s_drop.mp4" % opt)
    ff = shutil.which("ffmpeg")
    if ff:
        subprocess.run([
            ff, "-y", "-framerate", str(FPS),
            "-i", os.path.join(frames_dir, "f_%04d.png"),
            "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20",
            out_mp4,
        ], check=True)
        shutil.rmtree(frames_dir, ignore_errors=True)
    return out_mp4


def run_all():
    ensure_dirs()
    ml_summary = {}
    for opt in ("A", "B", "C"):
        build_row_scene(opt)
        render_to(os.path.join(IMG_DIR, "metal_%s_row.png" % opt))

        build_close_scene(opt)
        render_to(os.path.join(IMG_DIR, "metal_%s_close.png" % opt))

        sc, rig = build_drop_anim(opt)
        # Render impact still (frame 18) and post-crush still (frame 26)
        sc.frame_set(18)
        render_to(os.path.join(IMG_DIR, "metal_%s_impact.png" % opt))
        sc.frame_set(26)
        render_to(os.path.join(IMG_DIR, "metal_%s_after.png" % opt))

        if opt == "A":
            ml_summary = run_motion_lens(rig)

        render_video(opt)
        print("DONE option", opt)

    with open(os.path.join(OUT_DIR, "motion_lens_summary.json"), "w", encoding="utf-8") as f:
        json.dump(ml_summary, f, indent=2, ensure_ascii=False)
    print("ML SUMMARY:", json.dumps(ml_summary, ensure_ascii=False))
