"""The two god pairs, Anubis and Ra, taken from the game's own portraits (assets/ui/nilo/full_*.webp).
Every opening is cut to the HUD contract of kit.py. Left: four spell cards and level dots. Right: achievement, raise rail, SUBIR."""
from kit import *
import kit
import random

LIM = 0.766          # nothing passes this half width: the board starts at 0.775


def rect(w, z0, z1, n=8):
    return rrect(w, z0, z1, 0.0008, n)


def disc(r, z, n=24, u=0.0):
    return [(u + r * cos(tau * k / n), z + r * sin(tau * k / n)) for k in range(n)]


def at(pts, du):
    return [(u + du, z) for u, z in pts]


def cell(mat, z0, z1, hole, y=-0.36):
    ring(mat, rect(.745, z0, z1), hole, y, -.10, bevel=0.012, name='cell')


def outer(mat, y=-0.36):
    s = -1 if kit.SIDE == 'L' else 1
    box(mat, min(s * .74, s * .95), max(s * .74, s * .95), y, .4, FOOT, .16, bevel=0.0, name='outer')


def dock(trim, y=-0.45):
    slab('fundo', disc(.585, KNOB_Z, 48), -.385, -.10, bevel=0, name='encaixe')
    a = np.linspace(.50, tau - .50, 60)
    slab(trim, [(.622 * sin(q), KNOB_Z + .622 * cos(q)) for q in a] + [(.572 * sin(q), KNOB_Z + .572 * cos(q)) for q in a[::-1]], y, -.12, bevel=.012, name='aro')


def slot(stone, trim, y=-0.45):
    cell(stone, -8.14, -2.45, rrect(.275, -7.94, -2.53, .02))
    slab('fundo', rrect(.29, -7.96, -2.51, .02), -.12, -.05, bevel=0, name='canal')
    slab(trim, [(-.318, -7.06), (-.318, -2.484), (.318, -2.484), (.318, -7.06), (.268, -7.02), (.268, -2.534), (-.268, -2.534), (-.268, -7.02)], y, -.12, bevel=.012, name='borda')
    dock(trim, y)


def solid(rows, mat, name, sharp=50, caps=True, closed=True):
    bm = bmesh.new()
    R = [[bm.verts.new(p) for p in r] for r in rows]
    n = len(rows[0])
    for a, b in zip(R, R[1:]):
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            bm.faces.new([a[i], a[j], b[j], b[i]])
    if caps:
        bm.faces.new(R[0][::-1])
        bm.faces.new(R[-1])
    return from_bm(bm, name, mat, sharp=sharp)


def band(mat, path, w, th=.03, name='faixa', seed=0):
    """A strip of cloth along (u, y, z): softly swollen across, with a slightly uneven edge."""
    g = random.Random(seed)
    P = [Vector(p) for p in path]
    rows = []
    for i, p in enumerate(P):
        t = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]
        k = math.hypot(t.x, t.z) or 1
        nu, nz = -t.z / k, t.x / k
        ww = w * (1 + g.uniform(-.09, .09))
        row = [(p.x + nu * s * ww, p.y - th * (1 - .55 * s * s), p.z + nz * s * ww) for s in (-1, -.55, 0, .55, 1)]
        row += [(p.x + nu * ww, p.y + .05, p.z + nz * ww), (p.x - nu * ww, p.y + .05, p.z - nz * ww)]
        rows.append([(max(-LIM, min(LIM, a)), b, c) for a, b, c in row])
    return solid(rows, mat, name, sharp=60)


def round_y(u, y=-.45, e=6, deep=.24):
    return y + deep * min(1, abs(u) / LIM) ** e


def across(z0, z1, y=-.45, sag=0.0, n=17, a=-LIM, b=LIM):
    """A path that goes round the front of the pillar."""
    return [(u, round_y(u, y), z0 + (z1 - z0) * i / (n - 1) - sag * sin(pi * i / (n - 1))) for i, u in enumerate(np.linspace(a, b, n))]


def pose(objs, M):
    for o in objs:
        o.data.transform(M)
        if M.determinant() < 0 and not any(m.type == 'REMESH' for m in o.modifiers):
            o.data.flip_normals()


def new_since(old):
    return [o for o in kit.COL.objects if o not in old]


def facets(mat, u0, u1, z0, z1, y, seed, step=.27, depth=.05):
    """Knapped volcanic glass: broad flat flakes with hard ridges."""
    g = random.Random(seed)
    n = max(2, round((z1 - z0) / step))
    bm = bmesh.new()
    rows = []
    for i in range(n + 1):
        z = z0 + (z1 - z0) * i / n
        jz = 0 if i in (0, n) else g.uniform(-.3, .3) * step
        m = u0 + (u1 - u0) * g.uniform(.25, .75)
        rows.append([bm.verts.new(p) for p in [(u0, -.12, z), (u0, y + g.uniform(0, .5) * depth, z + jz * .4), (m, y - g.uniform(.3, 1) * depth, z + jz),
                                               (u1, y + g.uniform(0, .5) * depth, z - jz * .4), (u1, -.12, z)]])
    for a, b in zip(rows, rows[1:]):
        for j in range(4):
            q = [a[j], a[j + 1], b[j + 1], b[j]]
            if g.random() < .5:
                bm.faces.new([q[0], q[1], q[2]])
                bm.faces.new([q[0], q[2], q[3]])
            else:
                bm.faces.new([q[0], q[1], q[3]])
                bm.faces.new([q[1], q[2], q[3]])
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return from_bm(bm, 'lasca', mat, sharp=8)


FIRE = [(0, 0), (.42, .03), (.80, .14), (.98, .30), (.92, .44), (.74, .55), (.86, .70), (.80, .80), (.55, .66), (.40, .60), (.42, .74), (.30, .88), (.02, 1.0),
        (.06, .86), (-.10, .74), (-.24, .64), (-.34, .56), (-.52, .64), (-.66, .78), (-.72, .66), (-.62, .52), (-.88, .40), (-.96, .26), (-.78, .11), (-.40, .02)]


def flame(mat, u, z, h, w, y, th=.05, lean=1.0, name='chama'):
    """Three tongues of fire, foot at z; the outline is drawn by points, then rounded."""
    P = [(u + (1 if lean >= 0 else -1) * a * w, z + b * h) for a, b in FIRE]
    out = []
    n = len(P)
    for k in range(n):                       # Catmull-Rom through the drawn points
        a, b, c, d = (P[(k + q) % n] for q in (-1, 0, 1, 2))
        for t in (0, .5):
            out.append(tuple(.5 * (2 * b[m] + (c[m] - a[m]) * t + (2 * a[m] - 5 * b[m] + 4 * c[m] - d[m]) * t * t + (3 * b[m] - a[m] - 3 * c[m] + d[m]) * t ** 3) for m in (0, 1)))
    if lean < 0:
        out = out[::-1]
    return slab(mat, out, y - th, y + .04, bevel=min(.010, w * .12), seg=1, name=name)


def cloth(path, r, closed=False, lobes=4, twist=.16, n=16, mat='linho', name='xale'):
    """A thick twist of linen: the folds run along it and slowly wind round."""
    P = [Vector(p) for p in path]
    N = len(P)
    rows = []
    for i, p in enumerate(P):
        t = (P[(i + 1) % N] - P[i - 1]) if closed else (P[min(N - 1, i + 1)] - P[max(0, i - 1)])
        t.normalize()
        a = Vector((0, 0, 1)) - t * t.z
        a.normalize()
        b = t.cross(a)
        q = float(r[i] if isinstance(r, (list, tuple)) else r)
        row = []
        for j in range(n):
            c = tau * j / n
            f = q * (1 + .17 * cos(lobes * c + (0 if closed else twist * i)) + .06 * cos(2 * c + (0 if closed else i * .3)))
            v = p + a * f * cos(c) + b * f * sin(c)
            row.append((max(-LIM, min(LIM, v.x)), v.y, v.z))
        rows.append(row)
    if closed:
        rows.append(rows[0])
    return solid(rows, mat, name, sharp=75, caps=not closed)


def spike(mat, a, b, c, r):
    """A curved lock of fur or a loose feather."""
    a, b, c = Vector(a), Vector(b), Vector(c)
    T = [i / 7 for i in range(8)]
    tube(mat, [a * (1 - t) ** 2 + b * 2 * t * (1 - t) + c * t * t for t in T], [r * (1 - t ** 1.8) + .002 for t in T], n=10, name='tufo')


def bead(mat, u, y, z, a, b, c, name='conta', n=14):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=n, v_segments=9, radius=1.0, matrix=Matrix.Translation((u, y, z)) @ Matrix.Diagonal((a, b, c, 1)))
    return from_bm(bm, name, mat, sharp=80)


# ================================================================= ANUBIS
def lantern(u, y, z, r, h, sy=.8, n=48, ring_=True):
    """The pierced brass lantern he carries: foot, cage of bars and arches, dome, ring. The Duat burns inside."""
    f = lambda prof, mat, nm: lathe(mat, [(q * r, z + k * h) for q, k in prof], u=u, y=y, sy=sy, n=n, name=nm)
    f([(.86, 0), (1.0, .02), (1.0, .07), (.84, .10), (.80, .14)], 'ouro', 'pe')
    f([(.56, .12), (.60, .2), (.60, .52), (.50, .60)], 'fogo', 'vidro')
    for k in range(10):
        q = tau * (k + .5) / 10
        if cos(q) > -.25:
            c = (u + r * .76 * sin(q), y - r * .76 * sy * cos(q))
            tube('ouro', [(c[0], c[1], z + .10 * h), (c[0], c[1], z + .50 * h)], r * .085, n=6, name='barra')
            q2 = tau * (k + 1) / 10
            tube('ouro', [(u + r * .76 * sin(q + (q2 - q) * t * 2), y - r * .76 * sy * cos(q + (q2 - q) * t * 2), z + h * (.46 + .09 * sin(pi * t))) for t in np.linspace(0, 1, 7)],
                 r * .08, n=6, name='arco')
    f([(.80, .55), (1.0, .57), (1.0, .63), (.88, .66), (.78, .74), (.56, .83), (.30, .885), (.17, .90), (.17, .94), (.24, .95), (.20, .98), (.02, .99)], 'ouro', 'cupula')
    if ring_:
        tube('ouro', [(u + r * .34 * cos(q), y, z + h * .98 + r * .30 + r * .34 * sin(q)) for q in np.linspace(0, tau, 20, endpoint=False)], r * .075, n=6, closed=True, name='argola')


def ear(s, base, tip, w, y):
    """A tall jackal ear seen from the front, hollow side forward."""
    bx, bz = base
    tx, tz = tip
    for mat, k, dy, hol in (('pelo', 1.0, 0, 0), ('orelha', .70, -.095, 1)):
        rows = []
        for i in range(15):
            t = i / 14
            g = t                                        # the hollow narrows to its own point
            if hol:
                t = .07 + t * .80
            ww = w * k * ((.62 + 1.25 * g - .55 * g * g) if g < .40 else 1.032 * (1 - ((g - .40) / .60) ** 1.7)) + .004
            cx = bx + (tx - bx) * t ** 1.15
            cz = bz + (tz - bz) * t
            row = []
            thin = min(1, ww / (w * k * .75))            # the tip closes in depth as well
            for j in range(11):
                q = -1 + 2 * j / 10
                row.append((s * (cx + q * ww), y + dy + (.035 * (1 - q * q) if hol else -.075 * abs(q) ** 3 - .02) * thin, cz))
            row += [(s * (cx + ww * .6), y + .08 * thin, cz), (s * (cx - ww * .6), y + .08 * thin, cz)]
            rows.append(row)
        solid(rows, mat, 'orelha', sharp=70)


def seal_wrap(z, k):
    """Bandages knotted over the stone between two cards, closed by a brass seal with the fire of the Duat."""
    f = 1 if k % 2 else -1
    band('linho', across(z + .13 * f, z + .20 * f, -.40), .085, .03, seed=k * 9 + 1)
    band('linho', across(z - .19 * f, z - .12 * f, -.40), .080, .03, seed=k * 9 + 2)
    band('linho', across(z - .20, z + .21, -.445, .02 * f), .078, .03, seed=k * 9 + 3)
    band('linho', across(z + .22, z - .19, -.475, -.02 * f), .078, .03, seed=k * 9 + 4)
    slab('obsidiana', disc(.205, z, 32), -.555, -.40, bevel=.02, name='selo')
    ring('ouro', disc(.235, z, 32), disc(.178, z, 32), -.590, -.42, bevel=.014, dish=.02, name='aro_selo')
    flame('fogo', 0, z - .130, .275, .108, -.565, .035, lean=f)


def scales(z):
    """The weighing of the heart: the beam, the jar of the heart, the feather of Maat."""
    y = -.44
    tube('ouro', [(0, y, z - .36), (0, y, z + .27)], .030, n=10, name='haste')
    slab('ouro', [(-.17, z - .395), (.17, z - .395), (.09, z - .335), (-.09, z - .335)], y - .05, -.30, bevel=.012, name='pe')
    tube('ouro', [(u, y - .02, z + .165 + .035 * cos(u * 3.4)) for u in np.linspace(-.40, .40, 15)], [.018 + .016 * (1 - abs(t)) for t in np.linspace(-1, 1, 15)], n=8, name='trave')
    slab('ouro', disc(.062, z + .20, 20), y - .07, y, bevel=.012, name='eixo')
    slab('ouro', [(-.05, z + .25), (.05, z + .25), (.075, z + .36), (.028, z + .305), (-.028, z + .305), (-.075, z + .36)], y - .04, y, bevel=.008, name='chacal')
    for s in (-1, 1):
        for q in (-.115, .115):
            tube('ouro', [(s * .37, y - .02, z + .175), (s * .37 + q, y - .02, z - .135)], .011, n=6, name='fio')
        lathe('ouro', [(.03, z - .205), (.10, z - .185), (.145, z - .145), (.150, z - .128), (.13, z - .128)], u=s * .37, y=y - .02, sy=.7, n=24, name='prato')
    lathe('coracao', [(.03, z - .145), (.075, z - .11), (.088, z - .045), (.062, z + .008), (.040, z + .02), (.052, z + .045), (.03, z + .055)], u=-.37, y=y - .03, sy=.7, n=24, name='coracao')
    slab('pena', [(.37 + a, z + b) for a, b in [(-.012, -.13), (.012, -.13), (.055, -.04), (.060, .05), (.030, .115), (-.025, .10), (-.052, .03), (-.045, -.05)]], y - .05, y, bevel=.012, name='maat')


def anubis_relic(z):
    """Iconic Anubis relic (no figure/bust): glowing blue Duat lantern on an obsidian pedestal, folded linen rolls & golden ankh seal."""
    start = set(kit.COL.objects)
    # Stepped obsidian altar pedestal with gilded rim.
    box('obsidiana', -.46, .46, -.78, -.22, z - .02, z + .15, bevel=.025, name='pedestal')
    box('ouro', -.48, .48, -.80, -.24, z + .15, z + .21, bevel=.012, name='pedestal_aro')
    box('obsidiana', -.34, .34, -.72, -.28, z + .21, z + .27, bevel=.02, name='pedestal_topo')
    # Central tall glowing blue Duat lantern (reuses the exact game lantern helper + glowing hora flame).
    lantern(0.0, -.52, z + .26, .205, .56, sy=.86, n=32)
    flame('hora', 0.0, z + .44, .30, .105, -.52, .05, lean=.0, name='chama_base')
    # Folded linen mummy-wrapping rolls flanking the lantern base, tied with thin gold bands.
    for s in (-1, 1):
        tube('linho', [(s * .35, -.42, z + .27), (s * .39, -.66, z + .25)], .068, n=12, name='rolo_linho')
        tube('linho', [(s * .38, -.66, z + .25), (s * .44, -.76, z + .08), (s * .46, -.80, z - .02)], .046, n=10, name='faixa_linho')
        tube('ouro', [(s * .368, -.53, z + .262 + .074 * sin(q)) for q in np.linspace(0, tau, 18, endpoint=False)], .012, n=6, closed=True, name='laco_ouro')
        band('linho', [(s * .28, -.78, z + .18), (s * .36, -.81, z + .09), (s * .41, -.82, z - .02)], .075, .026, seed=20 + s, name='fita_linho')
    # Crisp gilded Ankh seal mounted on the front face of the pedestal.
    ankh_y = -.815
    ankh_z = z + .08
    tube('ouro', [(.044 * cos(q), ankh_y, ankh_z + .055 + .058 * sin(q)) for q in np.linspace(0, tau, 20, endpoint=False)], .014, n=7, closed=True, name='ankh_aro')
    box('ouro', -.062, .062, ankh_y - .014, ankh_y + .014, ankh_z - .012, ankh_z + .012, bevel=.004, name='ankh_barra')
    box('ouro', -.014, .014, ankh_y - .014, ankh_y + .014, ankh_z - .095, ankh_z + .005, bevel=.004, name='ankh_haste')
    if kit.SIDE == 'R':
        pose(new_since(start), Matrix.Scale(-1, 4, (1, 0, 0)))


def cloak(z0, z1):
    """The plum lining of his cloak hangs behind him."""
    rows = []
    for i in range(9):
        t = i / 8
        rows.append([(u, -.165 - .035 * sin(u * 17 + 1.2 * sin(t * 2.2)) * (1 - .3 * t), z0 + (z1 - z0) * t) for u in np.linspace(-.615, .615, 41)])
    o = solid(rows, 'capa', 'capa', caps=False, closed=False, sharp=80)
    if sum(p.normal.y for p in o.data.polygons) > 0:
        o.data.flip_normals()


def anubis(side):
    begin('anubis', side)
    L = side == 'L'
    box('obsidiana', -.745, .745, -.10, .4, FOOT, .16, bevel=0, name='corpo')
    outer('obsidiana')
    # ---- capital: his shawl, his ears and his lantern
    moulding('ouro', [(-.01, .07), (.012, .085), (.02, .11), (.02, .15), (.012, .175), (-.01, .19)], .745, name='toro')
    lathe('obsidiana', [(.70, .17), (.66, .24), (.60, .34), (.40, .40)], y=.02, sy=.62, n=9, name='colo')
    for i, (z, r, t) in enumerate([(.245, .072, .03), (.345, .066, -.045), (.425, .054, .03)]):
        w = (.685, .62, .52)[i]
        Q = np.linspace(-1.9, 1.9, 33)
        cloth([(w * sin(q), .02 - w * .74 * cos(q), z - .03 * cos(q) + t * sin(q)) for q in Q], [r * (1.05 + .20 * sin(q * 2.4 + i * 2)) for q in Q], twist=.10)
    for s in (-1, 1):
        ear(s, (.50, .36), (.61, 1.205), .150, -.12)
    lantern(0, -.12, .42, .285, .74, sy=.72, n=48, ring_=False)
    if L:
        cell('obsidiana', -1.14, .10, rrect(.60, -.90, -.02, .02))
        slab('capa', rrect(.61, -.92, 0, .02), -.30, -.05, bevel=0, name='painel')
        ring('ouro', rrect(.665, -.965, .045, .05), rrect(.60, -.90, -.02, .02), -.44, -.12, bevel=.014, dish=.04, name='moldura')
        scales(-.455)
        for i, c in enumerate(CARDS):
            cell('obsidiana', c - (1.16 if i < 3 else 1.02), c + .94, rrect(.585, c - .84, c + .62, .03), y=-.33)
            slab('fundo', rrect(.60, c - .86, c + .64, .03), -.24, -.05, bevel=0, name='fundo')
            for s in (-1, 1):
                a, b = sorted((s * .628, s * .764))
                facets('obsidiana', a, b, c - .86, c + .70, -.385, i * 7 + s, depth=.055)
            ring('ouro', rrect(.630, c - .885, c + .665, .05), rrect(.585, c - .84, c + .62, .03), -.45, -.12, bevel=.012, dish=.03, name='moldura')
            seal_wrap(c + .94, i)
        low_z = CARDS[3] - 1.02
    else:
        cell('obsidiana', -2.45, .10, rrect(.60, -2.34, -.02, .02))
        slab('placa_an', rrect(.61, -2.36, 0, .02), -.32, -.05, bevel=0, name='placa')
        ring('ouro', rrect(.675, -2.415, .055, .05), rrect(.60, -2.34, -.02, .02), -.44, -.12, bevel=.014, dish=.04, name='moldura')
        for k, (s, z, d) in enumerate([(-1, -.02, -1), (1, -.02, -1), (-1, -2.34, 1), (1, -2.34, 1)]):     # bandages hold the tablet by its corners
            band('linho', [(s * (.764 - .42 * t), -.36 - .11 * max(0, sin(pi * t)) ** .4, z + d * (.33 - .43 * t)) for t in np.linspace(0, 1, 13)], .050, .026, seed=70 + k)
        slot('obsidiana', 'ouro')
        for s in (-1, 1):                               # the hours of the night: a lamp for each stretch of the climb
            a, b = sorted((s * .345, s * .762))
            facets('obsidiana', a, b, -6.93, -2.53, -.355, 40 + s, step=.36, depth=.03)
            for k in range(6):
                z = -6.80 + k * .725
                arch = at(rrect(.112, z, z + .50, .02, n=5, top=.108), s * .545)
                inn = at(rrect(.078, z + .035, z + .465, .01, n=5, top=.075), s * .545)
                slab('fundo', inn, -.40, -.2, bevel=0, name='nicho')
                ring('ouro', arch, inn, -.465, -.2, bevel=.010, dish=.02, name='arco')
                flame('hora', s * .545, z + .055, .36, .066, -.43, .03, lean=s * (1 if k % 2 else -1))
                if k < 5:
                    band('linho', [(s * u, -.40 + .16 * max(0, (u - .60) / .164) ** 3, z + .612 + .03 * sin(u * 9 + k)) for u in np.linspace(.345, .764, 7)], .062, .028, seed=100 + k * 2 + s)
        cell('obsidiana', -9.42, -8.14, rrect(.655, -8.79, -8.29, .02))
        slab('fundo', rrect(.67, -8.81, -8.27, .02), -.24, -.05, bevel=0, name='fundo')
        ring('ouro', rrect(.71, -8.845, -8.238, .05), rrect(.655, -8.79, -8.29, .03), -.45, -.12, bevel=.014, dish=.03, name='moldura')
        seal_wrap(-9.14, 1)
        low_z = -9.42
    # ---- base: iconic Duat lantern & linen relic (no 3D figure/bust)
    cell('obsidiana', FOOT, low_z, rrect(.605, -11.22, low_z - .09, .02, top=.30))
    cloak(-11.2, low_z - .05)
    ring('ouro', rrect(.665, -11.2, low_z - .03, .03, top=.35), rrect(.605, -11.2, low_z - .09, .02, top=.30), -.44, -.12, bevel=.014, dish=.04, name='moldura')
    box('obsidiana', -.764, .764, -.98, .2, FOOT, -11.12, bevel=.03, name='degrau')
    box('ouro', -.765, .765, -.992, .0, -11.26, -11.19, bevel=.012, name='friso')
    anubis_relic(-11.09)


# ================================================================= RA
def feather(u, z, length, w, y, mat):
    """One covert of the wing, tip down."""
    rows = []
    for i in range(9):
        t = i / 8
        ww = w * (.80 + .21 * sin(pi * t ** .8)) * (1 - max(0, (t - .62) / .38) ** 2.2) + .003
        zz, yy = z - length * t, y - .045 * t
        row = [(u + q * ww, yy - .028 * (1 - q * q), zz) for q in (-1, -.5, 0, .5, 1)] + [(u + ww, yy + .05, zz), (u - ww, yy + .05, zz)]
        rows.append([(max(-LIM, min(LIM, a)), b, c) for a, b, c in row])
    solid(rows, mat, 'pena', sharp=60)


def plumage(z0, z1, half=.697, w=.070, step=.175, seed=0):
    """Both edges of the pillar are wings: coverts overlap, laid from the foot up."""
    n = round((z0 - z1) / step)
    for s in (-1, 1):
        for k in range(n):
            z = z1 + (k + 1.0) * (z0 - z1) / n
            feather(s * half, z, step * 1.75, w, -.385 - .012 * (k % 2), ('pena', 'pena', 'pena_t', 'pena', 'pena_r')[(k + seed) % 5])


def half_sun(z):
    """The sun of his cloak: a red half disc and teeth of light on the vermilion cloth, his beads over it."""
    slab('manto', rrect(.755, z - .275, z + .285, .05, n=4), -.42, -.12, bevel=.022, name='pano')
    zc = z - .225
    slab('sol', [(.150 * cos(q), zc + .150 * sin(q)) for q in np.linspace(0, pi, 22)], -.535, -.40, bevel=.022, name='sol')
    slab('ouro', [(.205 * cos(q), zc + .205 * sin(q)) for q in np.linspace(0, pi, 22)] + [(.165 * cos(q), zc + .165 * sin(q)) for q in np.linspace(pi, 0, 22)], -.505, -.40, bevel=.010, name='aro')
    n = 9
    for j in range(n):
        a, d = pi * (j + .5) / n, pi / n * .40
        r0, r1, kx = .232, .400 if j % 2 == 0 else .355, 1.28
        slab('raio', [(kx * r0 * cos(a - d), zc + r0 * sin(a - d)), (kx * r1 * cos(a), zc + r1 * sin(a)), (kx * r0 * cos(a + d), zc + r0 * sin(a + d))], -.480, -.40, bevel=.010, name='raio')
    for j in range(11):
        bead('ouro' if j % 5 == 0 else 'turquesa', -.60 + .12 * j, -.455, z + .232 - .020 * sin(pi * j / 10), .056, .050, .040)


def rope(outline, y, r=.034):
    return tube('corda', [(u, y, z) for u, z in outline], r, n=8, closed=True, name='corda')


def dense(pts, step=.09):
    out = []
    for p, q in zip(pts, pts[1:] + pts[:1]):
        n = max(1, round(math.dist(p, q) / step))
        out += [(p[0] + (q[0] - p[0]) * i / n, p[1] + (q[1] - p[1]) * i / n) for i in range(n)]
    return out


def medal(u, y, z, r):
    slab('ouro', disc(r, z, 32, u), y - .05, y + .04, bevel=.014, name='medalha')
    ring('ouro', disc(r, z, 32, u), disc(r * .80, z, 32, u), y - .075, y, bevel=.010, name='orla')
    slab('sol', disc(r * .36, z, 20, u), y - .082, y, bevel=.016, name='rubi')
    for k in range(12):
        a = tau * k / 12
        slab('ouro', [(u + r * .46 * cos(a - .13), z + r * .46 * sin(a - .13)), (u + r * .74 * cos(a), z + r * .74 * sin(a)), (u + r * .46 * cos(a + .13), z + r * .46 * sin(a + .13))], y - .072, y, bevel=0, name='petala')


def tassel(u, y, z, h, w):
    lathe('ouro', [(w * .5, z), (w * .75, z - .02), (w * .75, z - .05), (w * .55, z - .06)], u=u, y=y, sy=.8, n=12, name='virola')
    lathe('pena', [(w * .5, z - .05), (w * .8, z - h * .5), (w, z - h), (w * .7, z - h - .008)], u=u, y=y, sy=.7, n=20, fn=lambda a, i: 1 + .10 * cos(7 * a), name='franja')


def pendant(z):
    """The chain he wears across his chest."""
    y = -.42
    for s in (-1, 1):
        for k in range(5):
            t = k / 4
            bead('ouro' if k % 2 else 'turquesa', s * (.225 + .285 * t), y, z + .165 + .215 * t ** .8, .052, .045, .046)
        tassel(s * .40, y, z + .02, .30, .055)
        bead('turquesa', s * .40, y, z + .065, .042, .04, .050)
    medal(0, y, z + .02, .235)
    tassel(0, y, z - .225, .16, .055)


def straw_hat(M, r, h, n=64, sy=1.0):
    """His wide straw hat: bound brim, low cone, small crown, the blue scarf tied round it."""
    old = set(kit.COL.objects)
    f = lambda mat, prof, nm, k=n, fn=None: lathe(mat, [(a * r, b * h) for a, b in prof], n=k, sy=sy, name=nm, fn=fn)
    f('palha', [(.30, -.02), (.70, -.18), (.97, -.36), (1, -.33), (1, -.26), (.97, -.22), (.70, .06), (.36, .32), (.30, .38)], 'aba')
    f('corda', [(.95, -.36), (.985, -.375), (1.0, -.34), (1.0, -.25), (.985, -.215), (.95, -.23)], 'vira')
    f('anil', [(.33, .30), (.36, .36), (.345, .50), (.32, .58), (.27, .60)], 'lenco', n // 2, lambda a, i: 1 + .03 * cos(9 * a + i))
    f('palha', [(.29, .54), (.265, .80), (.22, .94), (.12, 1), (.01, 1)], 'copa', n // 2)
    pose(new_since(old), M)


def ra_relic(z):
    """Iconic Ra relic (no figure/bust): golden solar brazier with red-gold sun disk, fanned turquoise/terracotta feathers & beaded collar."""
    start = set(kit.COL.objects)
    # Stepped sandstone & terracotta solar altar pedestal with braided gold rope trim.
    box('arenito', -.48, .48, -.78, -.20, z - .02, z + .15, bevel=.025, name='pedestal')
    box('manto', -.495, .495, -.80, -.22, z + .15, z + .21, bevel=.012, name='pedestal_faixa')
    tube('corda', [(-.49, -.805, z + .15), (.49, -.805, z + .15)], .020, n=8, name='corda_pedestal')
    tube('corda', [(-.49, -.805, z + .21), (.49, -.805, z + .21)], .020, n=8, name='corda_pedestal_topo')
    # Golden solar brazier / chalice bowl centered on the pedestal.
    prof = [(.20, .21), (.15, .28), (.11, .36), (.22, .44), (.29, .53), (.26, .56), (.19, .52)]
    Q = np.linspace(0, tau, 28, endpoint=False)
    rows = [[(r * sin(q), -.52 - r * .82 * cos(q), z + zz) for q in Q] for r, zz in prof]
    solid(rows, 'ouro', 'braseiro', caps=True, closed=True, sharp=42)
    # Fanned turquoise & terracotta symbolic feathers cradling the brazier (pure wing motif, no bird figure).
    for s in (-1, 1):
        for j, (ang, ln, mat) in enumerate([(22, .46, 'pena_t'), (44, .42, 'pena_r'), (66, .35, 'turquesa'), (86, .27, 'ouro')]):
            rad = math.radians(ang)
            ux = s * (.18 + .19 * sin(rad))
            zz = z + .42 + .18 * cos(rad)
            old_f = set(kit.COL.objects)
            feather(0, 0, ln, .092, -.44, mat)
            pose(new_since(old_f), Matrix.Translation((ux, 0, zz)) @ Matrix.Rotation(math.radians(s * (90 - ang) * -1), 4, 'Y'))
    # Radiant red-gold solar orb / disk hovering inside the brazier with stylized sun rays.
    slab('ouro', disc(.235, 0, 32), -.55, -.46, bevel=.018, name='anel_sol')
    pose([o for o in kit.COL.objects if o.name.startswith('anel_sol')], Matrix.Translation((0, 0, z + .68)))
    slab('sol', disc(.185, 0, 32), -.59, -.49, bevel=.022, name='orbe_sol')
    pose([o for o in kit.COL.objects if o.name.startswith('orbe_sol')], Matrix.Translation((0, 0, z + .68)))
    for k in range(9):
        a = math.radians(-80 + 20 * k)
        p0 = (0.21 * sin(a), -.49, z + .68 + 0.21 * cos(a))
        p1 = (0.29 * sin(a), -.49, z + .68 + 0.29 * cos(a))
        p2 = (0.37 * sin(a), -.48, z + .68 + 0.37 * cos(a))
        spike('raio', p0, p1, p2, .026)
    # Royal turquoise & gold beaded collar drape across the front of the pedestal.
    for k in range(9):
        q = -1.15 + 2.3 * k / 8
        bead('ouro' if k % 2 == 0 else 'turquesa', .26 * sin(q), -.82, z + .115 - .07 * cos(q), .030, .026, .028, n=10)
    if kit.SIDE == 'R':
        pose(new_since(start), Matrix.Scale(-1, 4, (1, 0, 0)))


def ra(side):
    begin('ra', side)
    L = side == 'L'
    box('arenito', -.745, .745, -.10, .4, FOOT, .16, bevel=0, name='corpo')
    outer('arenito')
    # ---- capital: his hat, and the red sun over it
    moulding('manto', [(-.02, .05), (.0, .06), (.0, .20), (-.02, .21)], .755, name='faixa')
    for z in (.065, .205):
        tube('corda', [(-.735, -.1, z), (-.735, -.40, z), (.735, -.40, z), (.735, -.1, z)], .030, n=8, name='corda')
    for j in range(11):
        bead('ouro' if j % 5 == 0 else 'turquesa', -.66 + .132 * j, -.42, .135, .058, .045, .046)
    lathe('arenito', [(.66, .20), (.56, .28), (.46, .40), (.40, .52)], y=.02, sy=.70, n=48, name='colo')
    for j in (0, 8, 1, 7, 2, 6, 3, 5, 4):                                      # a collar of broad feathers under the hat, the middle one on top
        k = abs(j - 4)
        u = .155 * (j - 4)
        top = .43 + .10 * u
        feather(u, top, top - .205 - .012 * k, .098, .02 - .50 * cos(u * 1.75) - .010 * (4 - k), ('pena_r', 'pena', 'pena_t', 'pena', 'pena_r')[k])
    straw_hat(Matrix.Translation((0, .02, .555)) @ Matrix.Rotation(math.radians(-5), 4, 'Y') @ Matrix.Rotation(math.radians(-13), 4, 'X'), .752, .40, sy=.74)
    for k in range(2):
        band('anil', [((-1 if L else 1) * (.20 + .46 * t), -.34 + .05 * t, .735 - .07 * k + .05 * sin(t * 5.5 + k * 1.3) + .03 * t) for t in np.linspace(0, 1, 10)], .042 - .006 * k, .02, seed=k + 3, name='fita')
    slab('sol', disc(.170, 1.040, 44), -.16, -.02, bevel=.035, seg=3, name='disco')
    if L:
        cell('arenito', -1.14, .06, rrect(.60, -.92, -.02, .04))
        slab('turquesa_p', rrect(.61, -.94, 0, .04), -.30, -.05, bevel=0, name='painel')
        rope(dense(rrect(.635, -.955, .015, .06)), -.40, .034)
        pendant(-.44)
        for i, c in enumerate(CARDS):
            cell('arenito', c - (1.16 if i < 3 else 1.02), c + .94, rrect(.585, c - .84, c + .62, .05), y=-.34)
            slab('fundo', rrect(.60, c - .86, c + .64, .05), -.24, -.05, bevel=0, name='fundo')
            plumage(c + .66, c - .82, seed=i)
            rope(dense(rrect(.606, c - .862, c + .642, .05)), -.425, .028)
            half_sun(c + .94)
        low_z = CARDS[3] - 1.02
    else:
        cell('arenito', -2.45, .06, rrect(.60, -2.34, -.02, .04))
        slab('placa_ra', rrect(.61, -2.36, 0, .04), -.32, -.05, bevel=0, name='placa')
        rope(dense(rrect(.640, -2.380, .015, .06)), -.41, .036)
        ring('ouro', rrect(.720, -2.45, .055, .05), rrect(.665, -2.405, .035, .05), -.39, -.12, bevel=.010, name='moldura')
        slot('arenito', 'ouro')
        for s in (-1, 1):                               # his necklace on both sides of the rail: every bead is a step of the sun
            a, b = sorted((s * .335, s * .762))
            slab('manto', at(rrect((b - a) / 2, -6.96, -2.51, .05, n=4), (a + b) / 2), -.385, -.2, bevel=.018, name='pano')
            for k in range(4):
                z = -2.80 - k * 1.27
                medal(s * .548, -.42, z, .150)
                if k < 3:
                    for j in range(5):
                        g = j % 2
                        bead('conta_g' if g else 'conta_t', s * .548, -.425, z - .255 - j * .190, .072 if g else .084, .06, .060 if g else .100, n=16)
        cell('arenito', -9.42, -8.14, rrect(.655, -8.79, -8.29, .04))
        slab('fundo', rrect(.67, -8.81, -8.27, .04), -.24, -.05, bevel=0, name='fundo')
        rope(dense(rrect(.684, -8.818, -8.264, .05)), -.42, .034)
        half_sun(-9.14)
        low_z = -9.42
    # ---- base: iconic solar brazier & feathers relic (no 3D figure/bust)
    cell('arenito', FOOT, low_z, rrect(.605, -11.22, low_z - .09, .02, top=.50))
    slab('turquesa_p', rrect(.62, -11.24, low_z - .07, .02, top=.50), -.15, .05, bevel=0, name='ceu')
    rope(dense(rrect(.640, -11.22, low_z - .055, .03, top=.53)), -.40, .036)
    slab('sol', disc(.150, low_z - .285, 36), -.22, -.10, bevel=.02, name='disco')
    box('arenito', -.764, .764, -.98, .2, FOOT, -11.12, bevel=.03, name='degrau')
    tube('corda', [(-.735, -.1, -11.20), (-.735, -.985, -11.20), (.735, -.985, -11.20), (.735, -.1, -11.20)], .030, n=8, name='corda')
    ra_relic(-11.09)
