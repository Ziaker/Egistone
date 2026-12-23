"""Exports the two bases of docs/art-previews/base-pilares-3d-2026-12-22/revisao-04-06/revisao.blend:
04 Terra Vermelha -> assets/art/well/bases/terra_vermelha.glb, 06 Obsidiana do Duat -> obsidiana.glb, their secondary
effects (*_fx.glb) and the noise texture of their shaders. The .blend is only read; the other four GLBs are not touched and
keep their rows in export_manifest.json.

The shape keys and the armature are not exported: scripts/fx/base_revisao.gdshaderinc has both contributions as formulas.
The meshes carry what the shaders need: the ant lions go out in the raised pose, the grains as flight data.

Run: blender -b --factory-startup -P tools/art/export_base_revisao.py -- [revisao.blend]
"""
import json
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "art" / "well" / "bases"
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BLEND = Path(args[0]) if args else ROOT / "docs/art-previews/base-pilares-3d-2026-12-22/revisao-04-06/revisao.blend"
PITS = [(1.18, -1.95, 31), (4.67, -2.095, 89)]
tau = math.tau


def bell(t, c, s):
    return math.exp((math.cos(t - c) - 1) / (s * s))


def key(ob, name):
    k = ob.data.shape_keys.key_blocks[name]
    a = np.empty(len(k.data) * 3, "f")
    k.data.foreach_get("co", a)
    return a.reshape(-1, 3).astype(float)


def new_object(name, verts, faces, uv=None, uv2=None, smooth=None):
    """uv / uv2: one pair per face corner, in face order."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    for nm, data in (("UVMap", uv), ("UV2", uv2)):
        if data is not None:
            layer = me.uv_layers.new(name=nm)
            layer.data.foreach_set("uv", np.asarray(data, "f").ravel())
    me.polygons.foreach_set("use_smooth", smooth if smooth is not None else [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def ground(col, src, name):
    ob = col.objects[src]
    return new_object(name, key(ob, "F000"), [list(p.vertices) for p in ob.data.polygons])


def antlions(col):
    """Both heads in one mesh, raised: the strike of frame 0 is undone from the shape keys."""
    verts, faces, uv, uv2, smooth = [], [], [], [], []
    for j, (cx, cy, f) in enumerate(PITS):
        ob = col.objects["Formiga-leão • " + "LR"[j]]
        rest, bite = key(ob, "F000"), key(ob, "F%03d" % (f + 3))
        close = lambda t: bell(t, tau * (f + 3) / 120, 0.18)
        jaw = (rest[:, 0] - bite[:, 0]) / (1 - close(0))
        rest[:, 0] += jaw * close(0)
        squash = 0.91 * (1 - bell(-tau * f / 120, 0, 0.33))
        up = np.maximum(0, rest[:, 2] + 11.951) / (1 - squash)
        rest[:, 2] = np.where(rest[:, 2] > -11.951, -11.951 + up, rest[:, 2])
        base = len(verts)
        verts += list(rest)
        for p in ob.data.polygons:
            faces.append([base + i for i in p.vertices])
            smooth.append(p.use_smooth)
            for i in p.vertices:
                uv.append((p.material_index, 1 - j))   # glTF turns v into 1 - v
                uv2.append((jaw[i], 0))
    return new_object("04 Terra Vermelha • formigas", verts, faces, uv, uv2, smooth)


def grains(col):
    """Flight data of build.py (same random sequence); see base_terra_grain.gdshader for the packing."""
    verts, faces, uv, uv2 = [], [], [], []
    for j, (cx, cy, f) in enumerate(PITS):
        ob = col.objects["Arremesso • " + "LR"[j]]
        rng = random.Random(94 + j)
        rays = [(rng.uniform(-1.45, 1.45), rng.uniform(-.46, 1.12), rng.uniform(-3, 4), rng.uniform(9, 16),
                 rng.uniform(.007, .022), rng.uniform(.08, .25)) for _ in range(41)]
        for i, (dx, dy, lag, dur, w, apex) in enumerate(rays):
            faces.append([len(verts) + c for c in range(3)])
            for c in range(3):
                # a hair apart, so that no exporter welds the three corners
                verts.append((cx + dx + c * 1e-3, cy + dy + (c == 1) * 1e-3, -11.9 + apex))
                uv.append((c + 3 * ob.data.polygons[i].material_index + 9 * j + 18 * i, 1 - w))
                uv2.append((lag, 1 - dur))
    return new_object("04 Terra Vermelha • grãos", verts, faces, uv, uv2)


def patch(name, nx, ny, w, d, curve):
    """A soft sheet for base_fx_soft.gdshader: w x d, bent by curve(u, v) -> (dx, dy, dz)."""
    verts, uvs, faces, uv = [], [], [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            u, v = i / nx, j / ny
            dx, dy, dz = curve(u, v)
            verts.append(((u - .5) * w + dx, (v - .5) * d + dy, dz))
            uvs.append((u, v))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append([a, a + 1, a + nx + 2, a + nx + 1])
            uv += [uvs[k] for k in faces[-1]]
    return new_object(name, verts, faces, uv)


def terra_fx():
    s = math.sin
    # Three long gusts that run over the dunes, and the breath of dust each strike blows out of its pit.
    out = [patch(f"gust_{i}", 12, 2, 2.6, .50, lambda u, v: (0, .10 * s(u * 5 + i), .05 * s(u * 3.1) * (.4 + v))) for i in range(3)]
    out += [patch(f"puff_{t}", 6, 3, 1.0, .55, lambda u, v: (0, 0, .5 * v)) for t in "LR"]
    return out


def duat_fx():
    s, c = math.sin, math.cos
    # Low mist in layers and thin threads of vein that lift off the folds, curl and dissolve.
    out = [patch(f"mist_{i}", 8, 2, 3.0, .62, lambda u, v: (0, .09 * s(u * 6 + 2 * i), .03 * s(u * 3.1))) for i in range(3)]
    for i in range(6):
        k = 1 + .22 * i
        out.append(patch(f"thread_{i}", 12, 1, .95, .03, lambda u, v: (.10 * s(u * 5.2 + i), .20 * s(u * 3.6 * k), .20 * u * u + .05 * c(u * 6 * k + i) + .055 * v)))
    return out


def export(objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
                              export_texcoords=True, export_normals=True, export_materials="NONE", export_animations=False)
    rows = [{"name": o.name, "verts": len(o.data.vertices), "tris": sum(len(p.vertices) - 2 for p in o.data.polygons)} for o in objs]
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    print("RESULT", path.name, "verts", sum(r["verts"] for r in rows), "tris", sum(r["tris"] for r in rows))
    return rows


def merge(manifest, row):
    path = OUT / manifest
    old = json.loads(path.read_text("utf-8")) if path.exists() else []
    if isinstance(old, dict):
        old[row["slug"]] = row
    else:
        old = [r for r in old if r.get("slug") != row["slug"]] + [row]
    path.write_text(json.dumps(old, ensure_ascii=False, indent=2), "utf-8")


# ---- noise: Perlin fBm with the spread of the Noise Texture node, tiling every 32 cells ----

def perlin(n, cells, seed):
    rng = np.random.default_rng(seed)
    grad = rng.normal(size=(cells, cells, 3))
    grad /= np.linalg.norm(grad, axis=2, keepdims=True)
    grad *= math.sqrt(2)
    q = (np.arange(n) + .5) * cells / n
    x, y = np.meshgrid(q, q)
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy, fz = x - x0, y - y0, .37
    fade = lambda f: f * f * f * (f * (f * 6 - 15) + 10)
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            g = grad[(y0 + dy) % cells, (x0 + dx) % cells]
            out = out + (fade(fx) if dx else 1 - fade(fx)) * (fade(fy) if dy else 1 - fade(fy)) * (g[..., 0] * (fx - dx) + g[..., 1] * (fy - dy) + g[..., 2] * fz)
    return out * .982


def fbm(n, octaves, seed):
    total = sum(perlin(n, 32 << o, seed + o) * .5 ** o for o in range(octaves))
    return .5 + .5 * total / sum(.5 ** o for o in range(octaves))


def noise_texture():
    n = 512
    rgb = np.stack([fbm(n, 4, 11), fbm(n, 4, 41), fbm(n, 3, 71)], 2)
    print("RESULT noise std", rgb.std(axis=(0, 1)).round(3), "min", rgb.min().round(3), "max", rgb.max().round(3))
    px = np.ones((n, n, 4), "f")
    px[..., :3] = np.clip(rgb, 0, 1)
    im = bpy.data.images.new("base_noise", n, n, alpha=False)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw = str(OUT / "base_noise.png")
    im.file_format = "PNG"
    im.save()


def main():
    bpy.ops.wm.open_mainfile(filepath=str(BLEND))
    jobs = [
        ("04 Terra Vermelha", "terra_vermelha", lambda c: [ground(c, "Dunas • escavação", "04 Terra Vermelha • superfície"), antlions(c), grains(c)], terra_fx),
        ("06 Obsidiana do Duat", "obsidiana", lambda c: [ground(c, "Obsidiana • compressão", "06 Obsidiana do Duat • superfície")], duat_fx),
    ]
    for scene, slug, base, fx in jobs:
        bpy.context.window.scene = bpy.data.scenes[scene]
        col = bpy.data.collections[scene]
        path = OUT / (slug + ".glb")
        rows = export(base(col), path)
        merge("export_manifest.json", {"slug": slug, "scene": scene, "file": path.relative_to(ROOT).as_posix(), "size_kb": round(path.stat().st_size / 1024, 1),
                                       "vertices": sum(r["verts"] for r in rows), "triangles": sum(r["tris"] for r in rows), "meshes": rows})
        path = OUT / (slug + "_fx.glb")
        rows = export(fx(), path)
        merge("fx_export_manifest.json", {"slug": slug + "_fx", "verts": sum(r["verts"] for r in rows), "tris": sum(r["tris"] for r in rows),
                                          "size_kb": round(path.stat().st_size / 1024, 1), "objects": [r["name"] for r in rows]})
    noise_texture()


main()
