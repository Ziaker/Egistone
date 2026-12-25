"""The War Barrel of tools/art/drum_block_blender.py, made ready for the game (Egistone, 2026-12-24). The model and the paint are the ones
of that file, vertex by vertex; this one only packs them so that a block can be the drum with one mesh and one material.

    blender -b --factory-startup -P tools/art/set_barrel_game.py [-- path/to/drum_block_blender.py]

assets/art/set_fx/barrel.glb        whole drum: UV paint, UV2 stone, CUSTOM0 place on the stone block (xyz) and order of the paint,
                                    CUSTOM1 way of the skin (-1 body, 0 rim .. 1 middle) and normal on the stone
assets/art/set_fx/barrel_torn.glb   torn drum: UV paint, UV2 (what it is: 0 painted stave, 1 inside of a stave, 2 skin, 3 hollow; edge of the rag),
                                    CUSTOM0 place before it tore and a die, CUSTOM1 middle of the piece and its number
assets/art/set_fx/barrel_*.png      the painted barrel, unrolled, one per symbol, and barrel_skin.png
"""
import json
import math
import os
import random
import struct
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "assets", "art", "set_fx")
arg = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = arg[0] if arg else os.path.join(HERE, "drum_block_blender.py")
G = {"__file__": SRC, "__name__": "barrel"}
exec(compile(open(SRC, encoding="utf-8").read(), SRC, "exec"), G)
C_LEN, C_N, barrel_r, c_space, c_wall = (G[k] for k in ("C_LEN", "C_N", "barrel_r", "c_space", "c_wall"))
BACK = 2.35        # rad: behind this the wall of the drum is never seen


def game(v):       # Blender (x, y back, z up) to the game (x, y up, z to the camera)
    v = np.asarray(v, np.float64)
    return np.c_[v[:, 0], v[:, 2], -v[:, 1]]


def normals(v, tris):
    n = np.zeros_like(v)
    f = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]


def read(ob):
    me, o = ob.data, np.array(ob.location)
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    out = {"v": co.reshape(-1, 3) + o, "name": ob.name}
    li = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", li)
    for u in me.uv_layers:
        b = np.empty(len(me.loops) * 2, np.float32)
        u.data.foreach_get("uv", b)
        q = np.zeros((len(me.vertices), 2))
        q[li] = b.reshape(-1, 2)
        out[u.name] = q
    for n in ("ordem", "borda"):
        if n in me.attributes:
            b = np.empty(len(me.vertices), np.float32)
            me.attributes[n].data.foreach_get("value", b)
            out[n] = b
    if me.shape_keys:
        for k in me.shape_keys.key_blocks[1:]:
            b = np.empty(len(me.vertices) * 3, np.float32)
            k.data.foreach_get("co", b)
            out[k.name] = b.reshape(-1, 3) + o
    t = []
    for p in me.polygons:
        q = list(p.vertices)
        t += [(q[0], q[i], q[i + 1]) for i in range(1, len(q) - 1)]
    out["t"] = np.array(t, np.int64)
    return out


def glb(path, name, a, tris):
    """a: {attribute: array}. Only the vertices in use are written. Every channel stays a float."""
    used = np.unique(tris)
    mp = np.full(tris.max() + 1, -1)
    mp[used] = np.arange(len(used))
    a, tris = {k: np.asarray(v, np.float32)[used] for k, v in a.items()}, mp[tris].astype(np.uint16)
    blob, views, acc, att = b"", [], [], {}
    for k, v in [*a.items(), (None, tris.ravel())]:
        raw = v.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": 34962 if k else 34963})
        d = {"bufferView": len(views) - 1, "componentType": 5126 if k else 5123, "count": len(v), "type": {1: "SCALAR", 2: "VEC2", 3: "VEC3"}[v.shape[1] if v.ndim > 1 else 1]}
        if k == "POSITION":
            d["min"], d["max"] = v.min(0).tolist(), v.max(0).tolist()
        acc.append(d)
        if k:
            att[k] = len(acc) - 1
        blob += raw + b"\0" * (-len(raw) % 4)
    js = {"asset": {"version": "2.0", "generator": "set_barrel_game.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
          "meshes": [{"name": name, "primitives": [{"attributes": att, "indices": len(acc) - 1, "material": 0}]}], "materials": [{"name": name}],
          "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    head = json.dumps(js).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(blob)) + struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + blob)
    print("%s: %d triangles, %d vertices" % (name, len(tris), len(used)))


def down(uv):      # the pictures of the game start at the top
    return np.c_[uv[:, 0], 1 - uv[:, 1]]


def whole(parts):
    cols, tris, base = {}, [], 0
    for p in parts:
        v, st, t = game(p["v"]), game(p["pedra"]), p["t"]
        if p["name"].endswith("_pele") and normals(v, t)[:, 1].mean() < 0:
            t = t[:, ::-1]                                              # Blender shows both sides, the game only the front
        n, sn = normals(v, t), normals(st, t)
        if p["name"].endswith("_corpo"):
            th = (p["Pintura"][:, 0] - 0.5) * math.tau
            seam = np.isclose(np.abs(th), math.pi)                      # both ends of the open seam shine alike
            far = (np.abs(th)[t].min(1) > BACK) & (p["Pintura"][:, 1][t].max(1) < 0.93)
            t = t[~far & ~(p["Pintura"][:, 1][t].max(1) < 0.01)]
            n[seam, 0] = 0.0
            skin = np.full(len(v), -1.0)
        else:
            r = np.hypot(*(p["Pintura"] - 0.5).T) / 0.47
            skin = np.clip(1 - r ** 2, 0, 1)
        for k, x in (("POSITION", v), ("NORMAL", n), ("TEXCOORD_0", down(p["Pintura"])), ("TEXCOORD_1", down(p["Pedra"])), ("TEXCOORD_2", st[:, :2]),
                     ("TEXCOORD_3", np.c_[st[:, 2], p["ordem"]]), ("TEXCOORD_4", np.c_[skin, sn[:, 0]]), ("TEXCOORD_5", sn[:, 1:])):
            cols.setdefault(k, []).append(x)
        tris.append(t + base)
        base += len(v)
    glb(os.path.join(OUT, "barrel.glb"), "barrel", {k: np.vstack(v) for k, v in cols.items()}, np.vstack(tris))


def staves():
    """The staves of build_C again, with their place before they sprang open and one normal per side (its numbers and its die)."""
    rng = random.Random(5)
    for i in range(C_N):
        a0, a1 = -math.pi + math.tau * (i - 0.5) / C_N + 0.010, -math.pi + math.tau * (i + 0.5) / C_N - 0.010
        cut = {9: 0.64, 5: 0.80, 8: 0.93}.get(i, 1.0)
        T, H = np.meshgrid(np.linspace(a0, a1, 6), np.linspace(0, cut, 12))
        if cut < 1:
            H[-1] += np.array([0.03, -0.05, 0.05, -0.03, 0.07, -0.02])
        o_, i_ = c_wall(T, H, barrel_r(H)), c_wall(T, H, barrel_r(H) - 0.045)
        c = (a0 + a1) / 2
        lean = math.radians({7: 4.0, 6: 5.0, 8: 5.5}.get(i, 8.5 + 4 * rng.random()))
        Rm = np.array(G["Matrix"].Rotation(lean, 3, G["Vector"]((math.cos(c), math.sin(c), 0))))
        pv = np.array((math.sin(c) * 0.372, -math.cos(c) * 0.372 * 0.8, -C_LEN / 2))
        both = np.vstack([o_, i_])
        torn = c_space((both - pv) @ Rm.T * np.array((0.92, 0.92, 0.95)) + pv * np.array((0.92, 0.92, 1.0)))
        yield i, torn, c_space(both), np.c_[(T / math.tau + 0.5).ravel(), np.clip(H, 0.002, 0.998).ravel()], abs(c) > BACK


def torn(parts):
    cols, tris, base = {}, [], 0

    def add(v, shut, uv, kind, edge, t, at, num, die):
        nonlocal base
        v, shut = game(v), game(shut)
        n = len(v)
        for k, x in (("POSITION", v), ("NORMAL", normals(v, t)), ("TEXCOORD_0", down(uv)), ("TEXCOORD_1", np.c_[np.full(n, float(kind)), edge]), ("TEXCOORD_2", shut[:, :2]),
                     ("TEXCOORD_3", np.c_[shut[:, 2], np.full(n, die)]), ("TEXCOORD_4", np.tile(at[:2], (n, 1))), ("TEXCOORD_5", np.tile((at[2], num), (n, 1)))):
            cols.setdefault(k, []).append(np.asarray(x, np.float64))
        tris.append(t + base)
        base += n

    dice = random.Random(9)
    mine = {p["name"].split("_")[-1]: p for p in parts}
    for i, v, shut, uv, back in staves():
        assert np.allclose(v, mine["aduela%d" % i]["v"], atol=1e-4), "the stave is not the one of build_C"
        at, die, zero = game(v).mean(0), dice.random(), np.zeros
        grid = np.array(G["grid_faces"](12, 6, False))
        out = np.vstack([grid[:, [0, 1, 2]], grid[:, [0, 2, 3]]])
        if not back:                                       # the painted side of the staves behind is never seen
            add(v[:72], shut[:72], uv, 0, zero(72), out, at, i, die)
        add(v[72:], shut[72:], uv, 1, zero(72), out[:, ::-1], at, i, die)
        b, q = 72, []
        for j in range(11):
            q += [(j * 6, (j + 1) * 6, (j + 1) * 6 + b, j * 6 + b), (j * 6 + 5, j * 6 + 5 + b, (j + 1) * 6 + 5 + b, (j + 1) * 6 + 5)]
        q += [(66 + j, 67 + j, 67 + j + b, 66 + j + b) for j in range(5)]
        q = np.array(q).ravel()                            # the thickness has corners of its own
        k = np.arange(len(q)).reshape(-1, 4)
        add(v[q], shut[q], np.vstack([uv, uv])[q], 1, zero(len(q)), np.vstack([k[:, [0, 1, 2]], k[:, [0, 2, 3]]]), at, i, die)
    for k, (name, p) in enumerate(sorted((n, p) for n, p in mine.items() if n.startswith("trapo"))):
        add(p["v"], p["fechada"], p["Pintura"], 2, p["borda"], p["t"], game(p["v"]).mean(0), 20 + k, dice.random())
    p = mine["oco"]
    add(p["v"], p["v"], np.zeros((len(p["v"]), 2)), 3, np.zeros(len(p["v"])), p["t"], game(p["v"]).mean(0), 40, 0.5)
    glb(os.path.join(OUT, "barrel_torn.glb"), "barrel_torn", {k: np.vstack(v) for k, v in cols.items()}, np.vstack(tris))


def picture(im, name):
    """Half of the size painted: 640 px round the barrel is one pixel per pixel on a phone 1440 wide."""
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(h // 2, 2, w // 2, 2, 4).mean((1, 3))
    q = bpy.data.images.new(name, w // 2, h // 2, alpha=False)
    q.pixels.foreach_set(a.ravel())
    q.filepath_raw, q.file_format = os.path.join(OUT, name + ".png"), "PNG"
    q.save()


sc = G["new_scene"]("barril", 64, 64)
root = G["empty"]("raiz")
w, t = G["build_C"]("sun", "B", root)
whole([read(o) for o in w])
torn([read(o) for o in t])
for s in G["SYMS"]:
    picture(G["img_C"](s), "barrel_" + s)
picture(G["img_C_head"](), "barrel_skin")
