"""Paints the two god pairs from the Blender passes: <name>_albedo (A = metal), _normal, _fx.
fx.r = the fire of the Duat / the sun, fx.g = marks beside the rail, fx.b = trim of each opening.   python paint.py anubis ra"""
import json
import sys

from pigment import *

LZ = -11.09           # foot of both busts


def hat_space(v, T, ry, rx, sy):
    """Local radius and angle of a straw hat, from the place of every texel (Blender axes, see gods.straw_hat)."""
    sg = -1 if (v.side == 'R' and T[2] < -5) else 1
    p = np.stack([v.u * sg - T[0], -v.d - T[1], v.z - T[2]], -1)
    a, b = np.radians(ry), np.radians(rx)
    Ry = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    Rx = np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]])
    q = p @ (Ry @ Rx)
    return np.hypot(q[..., 0], q[..., 1] / sy), np.arctan2(q[..., 0], -q[..., 1] / sy), q[..., 2]


def light(v):
    """0..1, how much a face looks at the game's sun."""
    return sm(-.1, .95, -v.n[..., 0] * .50 + v.n[..., 2] * .58 - v.n[..., 1] * .35)


def gold(v, a, b, patina, leaf=0.0):
    k = v.base('ouro', a, b, 130, .8, gold=1, grain=.03)
    dirt = np.maximum(sm(.50, .95, .7 * v.noise(46) + .3 * v.noise(9)) * .55, sm(.80, .45, v.ao)) * k
    v.col = mix(v.col, rgb(patina), dirt * .55)
    v.gold *= 1 - dirt * .5
    v.rel += np.where(k, .0016 * v.noise(9), 0)
    return k


def eyes(v, lid=.36):
    """Amber iris under a heavy lid."""
    k = v.base('olho', 'ffc648', 'f09a28', 20, grain=.01)
    lab, n = ndi.label(k)
    for i, s in enumerate(ndi.find_objects(lab)):
        m = lab[s] == i + 1
        if m.sum() < 30:
            continue
        z = v.z[s]
        top, low = z[m].max(), z[m].min()
        t = (z - low) / max(top - low, 1e-3)
        v.ink[s] = np.maximum(v.ink[s], m * sm(1 - lid, 1 - lid + .10, t))
        v.ink[s] = np.maximum(v.ink[s], m * sm(.12, .03, t) * .9)


def fire(v, name, ch):
    k = v.m(name)
    if not k.any():
        return
    d = ndi.distance_transform_edt(k) / PX
    n = v.noise(14, 26)
    lab, cnt = ndi.label(ndi.binary_dilation(k, iterations=2))
    t = np.zeros_like(v.z)
    for i, s in enumerate(ndi.find_objects(lab)):
        m = lab[s] == i + 1
        z = v.z[s]
        lo, hi = z[m].min(), z[m].max()
        t[s] = np.where(m, (z - lo) / max(hi - lo, 1e-3), t[s])
    core = np.clip(d / .036, 0, 1) * (1.12 - .75 * t) + .18 * (n - .5)
    c = mix(rgb('2348c8')[None, None], rgb('2fb6f4')[None, None], sm(.08, .42, core))
    c = mix(c, rgb('e6fbff'), sm(.50, .86, core))
    v.col[k] = c[k]
    v.fx[..., ch] = np.where(k, 1, v.fx[..., ch])


# ------------------------------------------------------------------------------------------------ ANUBIS
def anubis(v):
    lit = light(v)
    k = v.base('obsidiana', '2b2856', '1b1838', 120, 1.3, grain=.025)
    v.paint(k * sm(.42, .95, lit), '6d62b4', .62, 0)                                       # violet sheen of volcanic glass
    v.paint(k * sm(.20, .75, v.n[..., 0] * .9 + .05), '2f7f9e', .55, 0)                    # cold light from the board's side
    rip = np.hypot(v.u - np.where(v.u > 0, .95, -.95), ((v.z + 40) % .56) - .28)           # shell ripples of the flaking
    w = sm(.72, .98, np.abs(((rip / .034 + .4 * v.noise(40)) % 1) - .5) * 2) * (np.abs(v.u) > .62)
    v.rel += np.where(k, .004 * w, 0)
    v.paint(k * w * (v.noise(30) > .45), '8d83d6', .30, 0)
    v.paint((v.noise(4) > .955) * k, 'b7a9f0', .35, 0)
    v.base('fundo', '120f22', '1b1732', 60)
    gold(v, 'b98336', 'd9a54c', '4f3a34')
    pl = v.base('placa_an', '252248', '191733', 240, 1.6, grain=.012)
    if pl.any():
        smoke = v.noise(150, 60) * .6 + v.noise(44, 24) * .4
        v.paint(pl * sm(.30, 1.0, smoke), '3b3672', .60, 0)
        dist = ndi.distance_transform_edt(pl) / PX
        bd = ((dist > .042) & (dist < .056)).astype(np.float32)
        v.carve(bd, .006, .004)
        v.gild(bd, 'c9943f')
    # linen: weave, stained edges, creases along the bandage
    k = v.base('linho', 'efe0bf', 'dcc79c', 90, .7, grain=.03)
    wv = np.sin(v.u * 2 * np.pi / .017) * np.sin(v.z * 2 * np.pi / .017)
    v.rel += np.where(k, .0016 * wv, 0)
    v.paint(k * sm(.55, .85, .5 * v.noise(34) + .5 * v.noise(12)), 'b9966a', .42, 0)
    v.paint(k * sm(.45, .05, lit), '9a7c8c', .50, 0)
    wrap = k & (v.z < -.9) & (v.z > -9.5)
    cr = np.abs((((v.z + .10 * np.sin(v.u * 5) + .02 * v.noise(50)) / .044) % 1) - .5) * 2
    v.inked(wrap * sm(.90, .99, cr) * sm(.45, .65, v.noise(40, 10)), .45)
    fire(v, 'fogo', 0)
    fire(v, 'hora', 1)
    # the cloth of his cloak, his tunic, his fur
    k = v.base('capa', '84396c', '642552', 90, 1.5, grain=.02)
    v.paint(k * sm(.55, .95, lit), 'a9588a', .45, .05)
    v.base('tunica', '34705f', '255247', 60, grain=.03)
    k = v.base('pelo', '3d2d35', '2a1e26', 26, 60, grain=.03)
    v.paint(k * sm(.50, .95, lit), '8a7088', .62, .05)
    st = np.abs((((v.u * 1.0 + .25 * v.z + .02 * v.noise(20)) / .026) % 1) - .5) * 2
    v.inked(k * sm(.80, .98, st) * sm(.50, .70, v.noise(18, 40)), .55)
    k = v.base('orelha', 'a4624c', '74403a', 40, 2, grain=.03)
    st = np.abs((((v.u + .10 * v.z) / .030) % 1) - .5) * 2
    v.inked(k * sm(.82, .98, st) * sm(.42, .62, v.noise(14, 50)), .50)
    eyes(v, .40)
    v.base('nariz', '17101a', '0f0a12', 20)
    k = v.base('coracao', 'c23f2c', '9c2a22', 20)
    v.paint(k * sm(.6, .95, lit), 'f08a62', .6, 0)
    k = v.base('pena', 'f8f0de', 'e8dcc4', 30)
    if v.side == 'L':
        c, z = .37, -.455
        q = [[(c, z - .12), (c + .004, z + .09)]] + [[(c, z + a), (c + s * .06, z + a + .035)] for a in np.linspace(-.09, .06, 7) for s in (-1, 1)]
        v.inked(v.lines(.007, *q) * k, .75)
    au = v.m('ouro')
    v.fx[..., 2] = np.where(au & (v.z < -1.2) & (v.z > -9.35), 1, 0)
    # punched marks on the rims of the brass
    b = au & (v.z > .06) & (v.z < .20)
    v.inked(b * sm(.80, .95, np.abs(((v.u / .075) % 1) - .5) * 2), .6)


# ------------------------------------------------------------------------------------------------ RA
def ra(v):
    lit = light(v)
    k = v.base('arenito', 'e3a46c', 'd18752', 150, .5, grain=.05)
    bed = np.abs((((v.z + .05 * v.noise(120)) / .19) % 1) - .5) * 2                         # beds of the sandstone
    v.paint(k * sm(.80, .98, bed), 'b9663c', .40, .2)
    v.paint((v.noise(4) > .945) * k, 'f7cf96', .45, .1)
    v.paint((v.noise(5) > .945) * k, 'a75a38', .40, .1)
    v.base('fundo', '2a1524', '371c2a', 60)
    gold(v, 'e6a63e', 'f6c55c', 'b0652c')
    k = v.base('turquesa_p', '2b9da2', '217f90', 60, grain=.03)                             # glaze, as the sky behind his portrait
    v.paint(k * sm(.55, .8, .5 * v.noise(40) + .5 * v.noise(12)), '62c4bc', .45, .1)
    gl = np.minimum(np.abs((((v.u + .07) / .14) % 1) - .5), np.abs(((v.z / .14) % 1) - .5)) * .14
    v.paint(k * (v.z > -1) * sm(.007, .002, np.abs(gl)), '176573', .7, 0)
    pl = v.base('placa_ra', 'f7dfa8', 'efcb86', 200, .8, grain=.015)
    if pl.any():
        dist = ndi.distance_transform_edt(pl) / PX
        bd = ((dist > .040) & (dist < .066)).astype(np.float32)
        v.carve(bd, .007, .005)
        seg = np.abs((((v.u + v.z) / .16) % 1) - .5) * 2
        v.paint(bd * (seg < .72), '2a9ba0', 1, 0)
        v.paint(bd * (seg >= .72), 'c8442a', 1, 0)
        v.inked(bd * (np.abs(seg - .72) < .08), .6)
    # straw: rings bound by spokes, over and under
    k = v.base('palha', 'edc274', 'd9a04c', 60, grain=.03)
    M = [(0, .02, .555), -5, -13, .74] if True else None
    for (T, ry, rx, sy), part in (((M[0], M[1], M[2], M[3]), v.z > -5), (((-.03, -.44, LZ + .985), -8, -15, 1.0), v.z < -5)):
        r, a, h = hat_space(v, T, ry, rx, sy)
        big = 1 if T[2] > -5 else .72
        i = np.floor(r / (.036 * big)).astype(int)
        f = (r / (.036 * big)) % 1
        g = ((a / (2 * np.pi) * 72) + .5 * (i % 2)) % 1
        kk = k & part
        v.rel += np.where(kk, .009 * big * np.sin(np.pi * f) * (.4 + .6 * np.sin(np.pi * g)), 0)
        v.inked(kk * np.maximum(sm(.17, .05, np.minimum(f, 1 - f)) * .60, sm(.13, .04, np.minimum(g, 1 - g)) * .38), 1)
        v.paint(kk * sm(.45, .05, lit), 'a3633c', .55, 0)
    # twisted cord
    k = v.base('corda', 'efc67c', 'dda652', 50, grain=.03)
    tw = ((v.u + v.z * 1.0) / .062) % 1
    v.rel += np.where(k, .010 * np.sin(np.pi * tw), 0)
    v.inked(k * sm(.15, .04, np.minimum(tw, 1 - tw)), .75)
    v.fx[..., 2] = np.where(k & (v.z < -1.2) & (v.z > -9.35), 1, 0)
    # cloth
    k = v.base('manto', 'dc4e30', 'c03a24', 110, .8, grain=.025)
    v.paint(k * sm(.62, .98, lit), 'f2805a', .40, .05)
    v.rel += np.where(k, .0012 * np.sin(v.u * 2 * np.pi / .019) * np.sin(v.z * 2 * np.pi / .019), 0)
    for zc in ([c + .94 for c in CARDS] if v.side == 'L' else [-9.14]):                     # the pale hem of his cloak round every sun
        a = [(.70 * np.cos(q), zc - .235 + .392 * np.sin(q) ** .55) for q in np.linspace(.03, np.pi - .03, 50)]
        v.paint(v.lines(.013, a) * k, 'fbe8c4', .95, .15)
    if v.side == 'R':
        for s in (-1, 1):
            v.paint(v.lines(.011, *[[(s * x, -2.62), (s * x, -6.86)] for x in (.375, .722)]) * k, 'fbe8c4', .9, .2)
            z = np.arange(-6.80, -2.62, .10)
            v.paint(v.poly(*[[(s * .392, a - .024), (s * .392, a + .024), (s * .428, a)] for a in z], *[[(s * .705, a - .024), (s * .705, a + .024), (s * .669, a)] for a in z]) * k, 'fbe8c4', .9, .15)
    # on the bust: hem and the sun of the poncho
    b = k & (v.z < -9.9) & (v.d > .3)
    s = -1 if v.side == 'L' else 1
    uc, zc = s * .285, LZ + .015
    v.paint(v.lines(.012, [(uc + .115 * np.cos(q), zc + .115 * np.sin(q)) for q in np.linspace(0, np.pi, 24)], [(uc + .062 * np.cos(q), zc + .062 * np.sin(q)) for q in np.linspace(0, np.pi, 20)]) * b, 'fbe8c4', 1, .05)
    tri = []
    for j in range(7):
        q = np.pi * (j + .5) / 7
        tri.append([(uc + .135 * np.cos(q - .17), zc + .135 * np.sin(q - .17)), (uc + .205 * np.cos(q), zc + .205 * np.sin(q)), (uc + .135 * np.cos(q + .17), zc + .135 * np.sin(q + .17))])
    v.paint(v.poly(*tri) * b, 'fbe8c4', 1, .05)
    # the sun, its teeth of light
    k = v.base('sol', 'ff4a1c', 'e8300f', 70, grain=.015)
    v.paint(k * sm(.55, .95, lit), 'ff8a48', .55, 0)
    v.fx[..., 0] = np.where(k, 1, v.fx[..., 0])
    k = v.base('raio', 'fdebc6', 'f6d694', 30, grain=.015)
    v.fx[..., 0] = np.where(k, .75, v.fx[..., 0])
    # feathers
    for n, a, c, tip in (('pena', 'fbf4e6', 'eadccb', 'b59aa8'), ('pena_t', '3aaba8', '23808e', '125463'), ('pena_r', 'e0683e', 'c14a2a', '7d2a26')):
        k = v.base(n, a, c, 40, grain=.02)
        v.paint(k * sm(.42, .02, lit), tip, .55, 0)
        j = k & (v.z < -1.1) & (v.z > -9.35)
        v.inked(j * sm(.010, .004, np.abs(np.abs(v.u) - .697)), .8)
        barb = np.abs((((v.z * 1.0 + np.abs(np.abs(v.u) - .697) * 1.1) / .030) % 1) - .5) * 2
        v.inked(j * sm(.86, .98, barb) * sm(.42, .58, v.noise(16)), .42)
        o = k & (v.z < -9.9)
        v.ao = np.where(o, np.clip(v.ao * .55 + .45, 0, 1), v.ao)                             # the white face stays bright under the brim
        st = np.abs((((v.z + .5 * np.abs(v.u)) / .036) % 1) - .5) * 2
        v.inked(o * sm(.90, .99, st) * sm(.58, .72, v.noise(16, 9)), .35)
    for n in ('turquesa', 'conta_t'):
        k = v.base(n, '3fbfb6', '1f8f9a', 18, grain=.03)
        v.paint(k * sm(.66, .92, lit), 'b8f2e2', .75, 0)
        v.inked(k * sm(.62, .70, v.noise(9)) * sm(.80, .72, v.noise(9)), .35)               # the web of the matrix
    k = v.base('conta_g', 'eeb047', 'd98c2e', 18, gold=1, grain=.03)
    v.paint(k * sm(.70, .94, lit), 'fff0b8', .7, 0)
    rail = (v.side == 'R') & (v.z < -2.5) & (v.z > -7) & (np.abs(v.u) > .35)
    v.fx[..., 1] = np.where(v.m('conta_t', 'conta_g') | (v.m('sol', 'ouro') & rail & (v.d > .40)), 1, 0)
    v.fx[..., 0] *= 1 - rail
    k = v.base('anil', '665aae', '4b3f92', 40, grain=.03)
    v.paint(k * sm(.60, .95, lit), '9a90d8', .55, 0)
    k = v.base('bico', 'ffc24a', 'ee9a2c', 30, grain=.02)
    v.paint(k * sm(.5, .1, lit), 'b4552c', .55, 0)
    v.base('kohl', '17111a', '1f1722', 20)
    eyes(v, .30)


def side_of(job):
    """One pillar, half size: albedo, normal, fx."""
    name, side = job
    v = View(name, side, json.loads((WORK / 'ids.json').read_text()))
    globals()[name](v)
    v.finish(hatch=.5 if name == 'ra' else .3)
    idx = ndi.distance_transform_edt(~v.hit, return_distances=False, return_indices=True)
    pick = lambda a: a[idx[0], idx[1]]
    n = pick(v.nout)
    Image.fromarray((np.clip(v.out, 0, 1) * 255).astype(np.uint8)).save(WORK / f'{name}_{side}_paint.png')
    half = lambda a: a.reshape(a.shape[0] // 2, 2, a.shape[1] // 2, 2, -1).mean((1, 3))
    N = half(np.stack([n[..., 0], n[..., 2], -n[..., 1]], -1))                  # Blender -> Godot axes
    N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-4)
    return half(np.dstack([pick(v.out), pick(v.gold)])), N * .5 + .5, half(pick(v.fx))


if __name__ == '__main__':
    from concurrent.futures import ProcessPoolExecutor
    names = sys.argv[1:]
    OUT.mkdir(parents=True, exist_ok=True)
    with ProcessPoolExecutor(1, max_tasks_per_child=1) as pool:                 # one side at a time: each needs ~2 GB
        got = list(pool.map(side_of, [(n, s) for n in names for s in 'LR']))
    for i, n in enumerate(names):
        for k, (tag, bg) in enumerate((('albedo', (0, 0, 0, 0)), ('normal', (.5, .5, 1)), ('fx', (0, 0, 0)))):
            T = np.zeros((ATLAS[1], ATLAS[0], len(bg)), np.float32) + bg
            for a, x in ((got[2 * i][k], 0), (got[2 * i + 1][k], 257)):
                T[:a.shape[0], x:x + a.shape[1]] = a[:ATLAS[1]]
            Image.fromarray((np.clip(T, 0, 1) * 255 + .5).astype(np.uint8)).save(OUT / f'{n}_{tag}.png')
        print(n, 'painted', flush=True)
