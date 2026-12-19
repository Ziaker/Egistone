# Egistone HUD 3D kit (Blender 5.x, EEVEE + Freestyle). Executar dentro do Blender: exec(open(path).read())
# Filtro "Lapis": material toon + rashura em espaco de tela + grao de papel, contorno Freestyle com tremor.
import bpy, math, random

PX = 100.0  # 100 px do layout 720x1280 = 1 unidade

INK = (0.05, 0.026, 0.016, 1)   # valores lineares (sRGB ~ #3a2418)
PAPER = (0.94, 0.89, 0.78, 1)
GYPSUM = (0.965, 0.925, 0.83)
PIG = {
    'ocre': (0.90, 0.78, 0.55), 'turq': (0.56, 0.78, 0.75), 'mal': (0.62, 0.76, 0.63), 'lapis': (0.58, 0.66, 0.81),
    'vio': (0.66, 0.61, 0.79), 'rose': (0.87, 0.54, 0.48), 'gold': (0.89, 0.70, 0.24), 'blood': (0.71, 0.22, 0.17),
    'gypsum': GYPSUM, 'carve': (0.30, 0.19, 0.12), 'sand': (0.88, 0.64, 0.37), 'stone': (0.85, 0.63, 0.42), 'grey': (0.80, 0.77, 0.70),
}
_cache = {}


def pencil_mat(name, color, hatch=1.0, grain=1.0, line=INK):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()

    def N(t, x, y):
        n = nt.nodes.new(t); n.location = (x, y); return n
    out = N('ShaderNodeOutputMaterial', 1800, 0)
    em = N('ShaderNodeEmission', 1600, 0)
    dif = N('ShaderNodeBsdfDiffuse', -900, 200)
    s2r = N('ShaderNodeShaderToRGB', -700, 200)
    bw = N('ShaderNodeRGBToBW', -500, 200)
    ramp = N('ShaderNodeValToRGB', -300, 300); ramp.color_ramp.interpolation = 'CONSTANT'
    ramp.color_ramp.elements[0].position = 0.0; ramp.color_ramp.elements[0].color = (0.45, 0.45, 0.45, 1)
    e1 = ramp.color_ramp.elements.new(0.18); e1.color = (0.72, 0.72, 0.72, 1)
    e2 = ramp.color_ramp.elements.new(0.42); e2.color = (1, 1, 1, 1)
    rbw = N('ShaderNodeRGBToBW', -100, 300)
    tc = N('ShaderNodeTexCoord', -1100, -300)

    def hatch_tex(ang, scale, y, seed):
        mp = N('ShaderNodeMapping', -900, y)
        mp.inputs['Rotation'].default_value = (0, 0, math.radians(ang)); mp.inputs['Scale'].default_value = (scale, scale, scale)
        ns = N('ShaderNodeTexNoise', -900, y - 220); ns.noise_dimensions = '4D'
        ns.inputs['Scale'].default_value = 3.0; ns.inputs['Detail'].default_value = 2; ns.inputs['W'].default_value = seed
        add = N('ShaderNodeVectorMath', -700, y); add.operation = 'ADD'
        mul = N('ShaderNodeVectorMath', -700, y - 200); mul.operation = 'SCALE'; mul.inputs['Scale'].default_value = 0.5
        wv = N('ShaderNodeTexWave', -500, y); wv.wave_type = 'BANDS'; wv.bands_direction = 'Y'; wv.wave_profile = 'SAW'
        wv.inputs['Scale'].default_value = 1.0; wv.inputs['Distortion'].default_value = 0.35
        wv.inputs['Detail'].default_value = 0.5; wv.inputs['Detail Scale'].default_value = 2.0
        nt.links.new(tc.outputs['Window'], mp.inputs['Vector'])
        nt.links.new(mp.outputs['Vector'], add.inputs[0]); nt.links.new(ns.outputs['Color'], mul.inputs[0]); nt.links.new(mul.outputs['Vector'], add.inputs[1])
        nt.links.new(add.outputs['Vector'], wv.inputs['Vector'])
        th = N('ShaderNodeMath', -300, y); th.operation = 'GREATER_THAN'; th.inputs[1].default_value = 0.72
        nt.links.new(wv.outputs['Fac'], th.inputs[0])
        return th
    h1 = hatch_tex(48, 36 * hatch, -100, 0.3)
    h2 = hatch_tex(-42, 40 * hatch, -500, 1.7)
    lt1 = N('ShaderNodeMath', 100, 300); lt1.operation = 'LESS_THAN'; lt1.inputs[1].default_value = 0.7
    lt2 = N('ShaderNodeMath', 100, 100); lt2.operation = 'LESS_THAN'; lt2.inputs[1].default_value = 0.5
    nt.links.new(dif.outputs['BSDF'], s2r.inputs[0]); nt.links.new(s2r.outputs['Color'], bw.inputs['Color'])
    nt.links.new(bw.outputs['Val'], ramp.inputs['Fac']); nt.links.new(ramp.outputs['Color'], rbw.inputs['Color'])
    nt.links.new(rbw.outputs['Val'], lt1.inputs[0]); nt.links.new(rbw.outputs['Val'], lt2.inputs[0])
    m1 = N('ShaderNodeMath', 300, 200); m1.operation = 'MULTIPLY'; nt.links.new(h1.outputs[0], m1.inputs[0]); nt.links.new(lt1.outputs[0], m1.inputs[1])
    m2 = N('ShaderNodeMath', 300, -100); m2.operation = 'MULTIPLY'; nt.links.new(h2.outputs[0], m2.inputs[0]); nt.links.new(lt2.outputs[0], m2.inputs[1])
    mx = N('ShaderNodeMath', 500, 100); mx.operation = 'MAXIMUM'; nt.links.new(m1.outputs[0], mx.inputs[0]); nt.links.new(m2.outputs[0], mx.inputs[1])
    pg = N('ShaderNodeRGB', 300, 500); pg.outputs[0].default_value = (color[0], color[1], color[2], 1)
    gr = N('ShaderNodeTexNoise', 300, 650); gr.inputs['Scale'].default_value = 900 * grain; gr.inputs['Detail'].default_value = 3
    nt.links.new(tc.outputs['Window'], gr.inputs['Vector'])
    gm = N('ShaderNodeMapRange', 500, 650)
    gm.inputs['From Min'].default_value = 0.3; gm.inputs['From Max'].default_value = 0.7; gm.inputs['To Min'].default_value = 0.8; gm.inputs['To Max'].default_value = 1.08
    nt.links.new(gr.outputs['Fac'], gm.inputs['Value'])
    mc = N('ShaderNodeMix', 700, 500); mc.data_type = 'RGBA'; mc.blend_type = 'MULTIPLY'; mc.inputs[0].default_value = 1
    gcol = N('ShaderNodeCombineColor', 600, 650)
    for i in range(3): nt.links.new(gm.outputs[0], gcol.inputs[i])
    nt.links.new(pg.outputs[0], mc.inputs[6]); nt.links.new(gcol.outputs[0], mc.inputs[7])
    mt = N('ShaderNodeMix', 900, 500); mt.data_type = 'RGBA'; mt.blend_type = 'MULTIPLY'; mt.inputs[0].default_value = 1
    nt.links.new(mc.outputs[2], mt.inputs[6]); nt.links.new(ramp.outputs['Color'], mt.inputs[7])
    ln = N('ShaderNodeRGB', 900, 250); ln.outputs[0].default_value = line
    fin = N('ShaderNodeMix', 1300, 300); fin.data_type = 'RGBA'
    nt.links.new(mx.outputs[0], fin.inputs[0]); nt.links.new(mt.outputs[2], fin.inputs[6]); nt.links.new(ln.outputs[0], fin.inputs[7])
    nt.links.new(fin.outputs[2], em.inputs['Color']); nt.links.new(em.outputs[0], out.inputs['Surface'])
    return m


def M(key):
    col = PIG[key] if isinstance(key, str) else key
    k = tuple(round(c, 3) for c in col)
    if k not in _cache:
        _cache[k] = pencil_mat('L_%02x%02x%02x' % tuple(int(c * 255) for c in col), col)
    return _cache[k]


def setup_scene(resx=720, resy=1280, paper=True):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = resx, resy
    sc.render.resolution_percentage = 100
    try: sc.view_settings.view_transform = 'Standard'
    except Exception: pass
    w = sc.world or bpy.data.worlds.new('World'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = PAPER
    w.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.12
    # freestyle
    sc.render.use_freestyle = True; sc.render.line_thickness_mode = 'ABSOLUTE'; sc.render.line_thickness = 1.0
    vl = bpy.context.view_layer; vl.use_freestyle = True
    fs = vl.freestyle_settings
    if not fs.linesets:
        ls = fs.linesets.new('Grafite')
        ls.select_silhouette = True; ls.select_border = True; ls.select_crease = True
        fs.crease_angle = math.radians(110)
        st = bpy.data.linestyles.new('GrafiteSepia'); ls.linestyle = st
        st.color = INK[:3]; st.thickness = 2.6; st.alpha = 0.95; st.caps = 'ROUND'
        m = st.geometry_modifiers.new('Tremor', 'PERLIN_NOISE_1D'); m.frequency = 3.0; m.amplitude = 2.2; m.seed = 3
        m2 = st.geometry_modifiers.new('Sketch', 'SINUS_DISPLACEMENT'); m2.wavelength = 26; m2.amplitude = 0.5
        t = st.thickness_modifiers.new('Pressao', 'ALONG_STROKE'); t.value_min = 1.4; t.value_max = 3.6
    # camera
    cam = bpy.data.objects.get('Camera')
    if cam is None:
        bpy.ops.object.camera_add(); cam = bpy.context.object; cam.name = 'Camera'
    cam.data.type = 'PERSP'; cam.data.lens = 90; cam.data.sensor_fit = 'VERTICAL'; cam.data.sensor_height = 36
    d = (resy / PX) / (2 * math.tan(math.atan(18 / 90)))
    cam.location = (0, -d, 0); cam.rotation_euler = (math.radians(90), 0, 0); sc.camera = cam
    # sol
    sun = next((o for o in bpy.data.objects if o.type == 'LIGHT'), None)
    if sun is None:
        bpy.ops.object.light_add(type='SUN'); sun = bpy.context.object
    sun.data.energy = 2.6; sun.rotation_euler = (math.radians(55), 0, math.radians(-30))
    # papel
    pap = bpy.data.objects.get('Papel')
    if pap is None:
        bpy.ops.mesh.primitive_plane_add(size=30); pap = bpy.context.object; pap.name = 'Papel'
        pap.rotation_euler = (math.radians(90), 0, 0)
        m = bpy.data.materials.new('Papel'); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
        o = nt.nodes.new('ShaderNodeOutputMaterial'); e = nt.nodes.new('ShaderNodeEmission')
        tc = nt.nodes.new('ShaderNodeTexCoord'); ns = nt.nodes.new('ShaderNodeTexNoise'); ns.inputs['Scale'].default_value = 700; ns.inputs['Detail'].default_value = 4
        nt.links.new(tc.outputs['Window'], ns.inputs['Vector'])
        mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 0.5
        mr = nt.nodes.new('ShaderNodeMapRange'); mr.inputs['To Min'].default_value = 0.85; mr.inputs['To Max'].default_value = 1.05
        mr.inputs['From Min'].default_value = 0.3; mr.inputs['From Max'].default_value = 0.7
        nt.links.new(ns.outputs['Fac'], mr.inputs['Value']); cc = nt.nodes.new('ShaderNodeCombineColor')
        for i in range(3): nt.links.new(mr.outputs[0], cc.inputs[i])
        mx.inputs[6].default_value = PAPER; nt.links.new(cc.outputs[0], mx.inputs[7]); nt.links.new(mx.outputs[2], e.inputs['Color']); nt.links.new(e.outputs[0], o.inputs['Surface'])
        pap.data.materials.append(m)
    pap.location = (0, 3, 0); pap.scale = (3, 3, 3)


def clear_hud():
    _tripo.clear()
    for o in list(bpy.data.objects):
        if o.name not in ('Camera', 'Papel') and o.type not in ('LIGHT',):
            bpy.data.objects.remove(o, do_unlink=True)


def _loc(x, y, w, h, lay=0.0, d=0.2):
    return ((x + w / 2 - 360) / PX, -(lay + d / 2), (640 - (y + h / 2)) / PX)


def slab(name, x, y, w, h, d=0.22, col='ocre', lay=0.0, rot=0.0, bevel=0.05):
    X, Y, Z = _loc(x, y, w, h, lay, d)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(X, Y, Z))
    o = bpy.context.object; o.name = name; o.scale = (w / PX, d, h / PX)
    o.rotation_euler = (math.radians(rot * 0.3), math.radians(rot * 0.5), math.radians(rot))
    mod = o.modifiers.new('B', 'BEVEL'); mod.width = bevel / max(w / PX, h / PX, 0.5) * 0.9; mod.segments = 2; mod.limit_method = 'ANGLE'
    o.data.materials.append(M(col))
    return o


def disc(name, x, y, dia, d=0.2, col='ocre', lay=0.0):
    X, Y, Z = _loc(x, y, dia, dia, lay, d)
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=dia / PX / 2, depth=d, location=(X, Y, Z), rotation=(math.radians(90), 0, 0))
    o = bpy.context.object; o.name = name
    mod = o.modifiers.new('B', 'BEVEL'); mod.width = 0.03; mod.segments = 2
    bpy.ops.object.shade_smooth(); o.data.materials.append(M(col))
    return o


def label(name, txt, x, y, size, col=INK[:3], lay=0.25, align='LEFT', ext=0.008, bold=False):
    cu = bpy.data.curves.new(name, 'FONT'); cu.body = txt; cu.size = size / PX; cu.extrude = ext
    cu.align_x = align; cu.align_y = 'CENTER'
    o = bpy.data.objects.new(name, cu); _nolines().objects.link(o); o.visible_shadow = False
    o.location = ((x - 360) / PX, -lay, (640 - y) / PX); o.rotation_euler = (math.radians(90), 0, 0)
    o.data.materials.append(ink_mat(col))
    return o


def ink_mat(col):
    k = ('ink',) + tuple(round(c, 3) for c in col[:3])
    if k not in _cache:
        m = bpy.data.materials.new('INK'); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
        o = nt.nodes.new('ShaderNodeOutputMaterial'); e = nt.nodes.new('ShaderNodeEmission')
        e.inputs['Color'].default_value = (col[0], col[1], col[2], 1)
        nt.links.new(e.outputs[0], o.inputs['Surface']); _cache[k] = m
    return _cache[k]


def prim(kind, cx, cy, s, col='gypsum', lay=0.2):
    """Glifos simples em 3D (placeholders de Tripo quando nao ha modelo)."""
    X = (cx - 360) / PX; Z = (640 - cy) / PX; Y = -lay; r = s / PX / 2
    ob = []
    def add(op, c=None, **kw):
        op(**kw); o = bpy.context.object; o.data.materials.append(M(c or col)); ob.append(o); return o
    if kind == 'sun':
        o = add(bpy.ops.mesh.primitive_uv_sphere_add, radius=r * 0.55, location=(X, Y, Z)); o.scale[1] = 0.35
        for i in range(8):
            a = i * math.pi / 4
            add(bpy.ops.mesh.primitive_cone_add, vertices=4, radius1=r * 0.12, depth=r * 0.5, location=(X + math.cos(a) * r * 0.85, Y, Z + math.sin(a) * r * 0.85), rotation=(0, math.radians(90) - a, 0))
    elif kind == 'pyr':
        add(bpy.ops.mesh.primitive_cone_add, vertices=4, radius1=r * 1.0, depth=r * 1.5, location=(X, Y, Z), rotation=(math.radians(-18), 0, math.radians(45)))
    elif kind == 'eye':
        o = add(bpy.ops.mesh.primitive_uv_sphere_add, radius=r, location=(X, Y, Z - r * 0.1)); o.scale = (1, 0.22, 0.52)
        o = add(bpy.ops.mesh.primitive_uv_sphere_add, c='gypsum', radius=r * 0.42, location=(X + r * 0.05, Y - r * 0.12, Z - r * 0.1)); o.scale = (1, 0.3, 1)
        o = add(bpy.ops.mesh.primitive_uv_sphere_add, c='lapis', radius=r * 0.2, location=(X + r * 0.05, Y - r * 0.24, Z - r * 0.1)); o.scale = (1, 0.3, 1)
        o = add(bpy.ops.mesh.primitive_cube_add, size=1, location=(X, Y, Z + r * 0.62)); o.scale = (r * 1.7, r * 0.16, r * 0.14); o.rotation_euler = (0, math.radians(-5), 0)
        o = add(bpy.ops.mesh.primitive_cube_add, size=1, location=(X + r * 0.2, Y, Z - r * 0.78)); o.scale = (r * 0.16, r * 0.16, r * 0.34)
    elif kind == 'ankh':
        add(bpy.ops.mesh.primitive_torus_add, major_radius=r * 0.38, minor_radius=r * 0.1, location=(X, Y, Z + r * 0.45), rotation=(math.radians(90), 0, 0))
        o = add(bpy.ops.mesh.primitive_cube_add, size=1, location=(X, Y, Z - r * 0.2)); o.scale = (r * 0.2, r * 0.18, r * 1.1)
        o = add(bpy.ops.mesh.primitive_cube_add, size=1, location=(X, Y, Z + r * 0.05)); o.scale = (r * 0.9, r * 0.18, r * 0.2)
    elif kind == 'scarab':
        o = add(bpy.ops.mesh.primitive_uv_sphere_add, radius=r * 0.7, location=(X, Y, Z - r * 0.12)); o.scale = (0.8, 0.32, 1.0)
        add(bpy.ops.mesh.primitive_uv_sphere_add, radius=r * 0.3, location=(X, Y, Z + r * 0.78)).scale[1] = 0.45
        o = add(bpy.ops.mesh.primitive_cube_add, c='gypsum', size=1, location=(X, Y - r * 0.2, Z - r * 0.1)); o.scale = (r * 0.07, r * 0.07, r * 1.15)
        for sgn in (-1, 1):
            for k, ang in ((-0.35, 35), (0.05, 0), (0.45, -35)):
                o = add(bpy.ops.mesh.primitive_cube_add, size=1, location=(X + sgn * r * 0.95, Y, Z - k * r)); o.scale = (r * 0.55, r * 0.1, r * 0.1); o.rotation_euler = (0, math.radians(sgn * ang), 0)
    elif kind == 'hourglass':
        add(bpy.ops.mesh.primitive_cone_add, vertices=24, radius1=r * 0.7, depth=r * 0.95, location=(X, Y, Z + r * 0.5), rotation=(math.radians(180), 0, 0))
        add(bpy.ops.mesh.primitive_cone_add, vertices=24, radius1=r * 0.7, depth=r * 0.95, location=(X, Y, Z - r * 0.5))
        for zz in (1.05, -1.05):
            o = add(bpy.ops.mesh.primitive_cube_add, size=1, location=(X, Y, Z + zz * r)); o.scale = (r * 1.0, r * 0.4, r * 0.12)
    elif kind == 'lotus':
        for i, a in enumerate((-35, 0, 35)):
            add(bpy.ops.mesh.primitive_cone_add, vertices=6, radius1=r * 0.32, depth=r * 1.5, location=(X + math.sin(math.radians(a)) * r * 0.4, Y, Z + r * 0.1), rotation=(0, math.radians(a), 0)).scale[1] = 0.45
    for o in ob:
        o.select_set(False)
        if o.type == 'MESH':
            try: bpy.context.view_layer.objects.active = o; bpy.ops.object.shade_smooth()
            except Exception: pass
    return ob


def _nolines():
    coll = bpy.data.collections.get('Texto')
    if coll is None:
        coll = bpy.data.collections.new('Texto'); bpy.context.scene.collection.children.link(coll)
    return coll


def photo(name, path, x, y, w, h=None, lay=0.25):
    img = bpy.data.images.load(path, check_existing=True)
    if h is None: h = w * img.size[1] / img.size[0]
    X, Y, Z = _loc(x, y, w, h, lay, 0.0)
    bpy.ops.mesh.primitive_plane_add(size=1, location=(X, Y, Z), rotation=(math.radians(90), 0, 0))
    o = bpy.context.object; o.name = name; o.scale = (w / PX, h / PX, 1); o.visible_shadow = False
    for c in list(o.users_collection): c.objects.unlink(o)
    _nolines().objects.link(o)
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); em = nt.nodes.new('ShaderNodeEmission'); im = nt.nodes.new('ShaderNodeTexImage')
    tr = nt.nodes.new('ShaderNodeBsdfTransparent'); mx = nt.nodes.new('ShaderNodeMixShader')
    im.image = bpy.data.images.load(path, check_existing=True)
    nt.links.new(im.outputs['Color'], em.inputs['Color'])
    nt.links.new(im.outputs['Alpha'], mx.inputs[0]); nt.links.new(tr.outputs[0], mx.inputs[1]); nt.links.new(em.outputs[0], mx.inputs[2])
    nt.links.new(mx.outputs[0], out.inputs['Surface'])
    try: m.surface_render_method = 'BLENDED'
    except Exception: pass
    o.data.materials.append(m)
    return o


MODELS = r'C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\tools\hud3d\models'
_tripo = {}


def tripo(name, key, cx, cy, w, col='gypsum', lay=0.2, rotz=-90, h=None, rotx=0, roty=0):
    """Instancia um modelo gerado no Tripo (glb) com a largura w em px de tela, mirando a camera (-Y)."""
    import os
    if key not in _tripo:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, key + '.glb'))
        new = [o for o in bpy.data.objects if o not in before]
        mesh = next(o for o in new if o.type == 'MESH')
        for o in new:
            if o is not mesh: bpy.data.objects.remove(o, do_unlink=True)
        mesh.parent = None; mesh.hide_render = True; mesh.hide_viewport = True; mesh.name = 'SRC_' + key
        _tripo[key] = mesh
    src = _tripo[key]
    o = src.copy(); o.data = src.data.copy(); bpy.context.collection.objects.link(o)
    o.hide_render = False; o.hide_viewport = False; o.name = name
    o.rotation_mode = 'XYZ'; o.rotation_euler = (math.radians(rotx), math.radians(roty), math.radians(rotz))
    bpy.context.view_layer.update()
    # largura visivel apos rotacao
    import mathutils
    bb = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    cur_w = max(v.x for v in bb) - min(v.x for v in bb); cur_h = max(v.z for v in bb) - min(v.z for v in bb)
    s = (w / PX) / cur_w
    if h is not None: s = min(s, (h / PX) / cur_h)
    o.scale = (s, s, s); bpy.context.view_layer.update()
    bb = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    mx = (max(v.x for v in bb) + min(v.x for v in bb)) / 2; mz = (max(v.z for v in bb) + min(v.z for v in bb)) / 2
    my_back = max(v.y for v in bb)
    o.location = ((cx - 360) / PX - (mx - o.location.x), -lay - (my_back - o.location.y), (640 - cy) / PX - (mz - o.location.z))
    o.data.materials.clear(); o.data.materials.append(M(col))
    dm = o.modifiers.new('Dec', 'DECIMATE'); dm.ratio = 0.06
    if w <= 130:   # glifos pequenos: so rashura, sem contorno (o traco ficaria denso demais)
        for c in list(o.users_collection): c.objects.unlink(o)
        _nolines().objects.link(o)
    return o


def fx_quality(crease=135, thickness=1.9):
    fs = bpy.context.view_layer.freestyle_settings
    fs.crease_angle = math.radians(crease)
    coll = bpy.data.collections.get('Texto')
    for ls in fs.linesets:
        ls.linestyle.thickness = thickness
        if coll is not None:
            ls.select_by_collection = True; ls.collection = coll; ls.collection_negation = 'EXCLUSIVE'


def look_at_rest():
    bpy.ops.object.select_all(action='DESELECT')
