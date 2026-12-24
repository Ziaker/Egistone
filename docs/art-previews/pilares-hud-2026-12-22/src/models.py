"""The three pillar pairs. Every opening is cut to the HUD contract of kit.py: the left pillar holds the four spell cards and
their level dots, the right one the achievement, the raise rail with its sign, and the SUBIR caption."""
from kit import *
import kit


def rect(w, z0, z1, n=8):
    return rrect(w, z0, z1, 0.0008, n)


def disc(r, z, n=24, u=0.0):
    return [(u + r * cos(tau * k / n), z + r * sin(tau * k / n)) for k in range(n)]


def cell(mat, z0, z1, hole, w=0.745, y=-0.36, back=-0.10):
    """One course of masonry with an opening. `hole` is an rrect outline."""
    ring(mat, rect(w, z0, z1), hole, y, back, bevel=0.014, name='cell')


def outer(mat, z0, z1, y=-0.36):
    s = -1 if kit.SIDE == 'L' else 1
    box(mat, min(s * .74, s * .95), max(s * .74, s * .95), y, .4, z0, z1, bevel=0.0, name='outer')


# ================================================================= 01  NILOMETRO
def dock(trim, floor='fundo', y=-0.45):
    """The round seat of the slider's handle, at its place of rest, open upwards into the slot."""
    slab(floor, disc(.585, KNOB_Z, 48), -.385, -.10, bevel=0, name='encaixe')
    n = 60
    a = np.linspace(.50, tau - .50, n)                         # the ring leaves the mouth of the slot free
    out = [(.618 * sin(q), KNOB_Z + .618 * cos(q)) for q in a]
    inn = [(.572 * sin(q), KNOB_Z + .572 * cos(q)) for q in a]
    slab(trim, out + inn[::-1], y, -.12, bevel=.012, name='aro_encaixe')


def slot(cellmat, trim, r, y=-0.45):
    """The channel of the rail: high enough for the whole sign, ending inside the round seat."""
    cell(cellmat, -8.14, -2.45, rrect(.275, -7.94, -2.53, r), y=-.36)
    slab('fundo', rrect(.29, -7.96, -2.51, r), -.12, -.05, bevel=0, name='canal')
    pts = [(-.315, -7.06), (-.315, -2.487), (.315, -2.487), (.315, -7.06), (.268, -7.02), (.268, -2.534), (-.268, -2.534), (-.268, -7.02)]
    slab(trim, pts, y, -.12, bevel=.012, name='borda_canal')
    dock(trim, y=y)


def lion_spout(z):
    slab('pedra_clara', [(.226 * (1 + .075 * cos(9 * a)) * cos(a), z + .212 * (1 + .075 * cos(9 * a)) * sin(a)) for a in np.linspace(0, tau, 90, endpoint=False)],
         -.445, -.30, bevel=.026, name='juba')
    c = Clay()
    c.ball(0, -.43, z + .012, .160, .12, .158)
    c.pair(.138, -.45, z + .128, .046, .04, .046)
    c.limb((0, -.525, z + .075), (0, -.60, z - .010), .040, .046, 5)
    c.pair(.052, -.575, z - .045, .056, .045, .036)
    c.ball(0, -.535, z - .115, .062, .045, .028)
    c.pair(.072, -.535, z + .080, .042, .025, .016)
    c.done('pedra_clara', 'leao', voxel=.0095, smooth=3)


def frog(z):
    from figures import frog as sculpt
    sculpt(z)


def nilometro(side):
    begin('nilometro', side)
    L = side == 'L'
    box('greywacke', -.745, .745, -.10, .4, FOOT, .16, bevel=0, name='corpo')
    outer('greywacke', FOOT, .16)
    # ---- capital: an open papyrus basin that overflows
    lathe('pedra_clara', [(.70, .10), (.735, .13), (.735, .20), (.70, .23)], y=.02, sy=.62, n=72, e=.8, name='toro')
    lathe('faianca', [(.60, .20), (.57, .30), (.585, .44), (.64, .60), (.73, .77), (.83, .90), (.875, .965)], y=.02, sy=.72, n=96, name='cesto',
          fn=lambda a, i: 1.0 + .018 * cos(16 * a))
    lathe('pedra_clara', [(.88, .95), (.905, .98), (.905, 1.06), (.88, 1.09), (.80, 1.09), (.78, 1.03)], y=.02, sy=.72, n=96, name='borda')
    lathe('agua', [(.80, 1.02), (.80, 1.055)], y=.02, sy=.72, n=48, name='espelho')

    def frame(hole, grow=.075, lip='pedra_clara'):
        w, z0, z1, r, t = hole
        ring('agua', rrect(w + grow + .035, z0 - grow - .035, z1 + grow + .035, r + .1, top=t + .1),
             rrect(w + grow - .02, z0 - grow + .02, z1 + grow - .02, r + .06, top=t + .06), -.372, -.2, bevel=0, name='fio')
        ring(lip, rrect(w + grow, z0 - grow, z1 + grow, r + .07, top=t + .07), rrect(w, z0, z1, r, top=t), -.455, -.12, bevel=.016, dish=.05, name='moldura')

    def spout_row(z):
        lion_spout(z)
        for s in (-1, 1):
            slab('faianca', [(u + s * .475, zz) for u, zz in rrect(.195, z - .125, z + .125, .02, n=3)], -.385, -.30, bevel=.012, name='azulejo')

    if L:
        h = (.55, -.90, -.02, .05, .44)
        cell('greywacke', -1.16, .16, rrect(h[0], h[1], h[2], h[3], top=h[4]))
        slab('pedra_clara', rrect(.56, -.92, 0, .05, top=.45), -.33, -.05, bevel=0, name='estela')
        frame(h)
        for i, c in enumerate(CARDS):
            h = (.595, c - .84, c + .62, .09, .09)
            cell('greywacke', c - 1.16 if i < 3 else c - 1.02, c + .94, rrect(*h[:4]))
            slab('fundo', rrect(.61, c - .86, c + .64, .09), -.24, -.05, bevel=0, name='fundo')
            frame(h)
            spout_row(c + .94)
        low_z = CARDS[3] - 1.02
    else:
        h = (.60, -2.34, -.02, .05, .47)
        cell('greywacke', -2.45, .16, rrect(h[0], h[1], h[2], h[3], top=h[4]))
        slab('pedra_clara', rrect(.61, -2.36, 0, .05, top=.48), -.33, -.05, bevel=0, name='estela')
        frame(h)
        slot('greywacke', 'pedra_clara', .02)
        for s in (-1, 1):
            slab('regua', [(u + s * .535, zz) for u, zz in rrect(.165, -6.94, -2.54, .03, n=3)], -.392, -.30, bevel=.014, name='regua')
        cell('greywacke', -9.42, -8.14, rrect(.655, -8.79, -8.29, .05))
        slab('fundo', rrect(.67, -8.81, -8.27, .05), -.24, -.05, bevel=0, name='fundo')
        ring('pedra_clara', rrect(.71, -8.845, -8.238, .09), rrect(.655, -8.79, -8.29, .05), -.45, -.12, bevel=.014, dish=.04, name='moldura')
        spout_row(-9.13)
        low_z = -9.42
    # ---- base: Heqet, the frog of the flood, in her chapel
    cell('greywacke', FOOT, low_z, rrect(.60, -11.22, low_z - .16, .04, top=.52))
    slab('faianca', rrect(.61, -11.24, low_z - .14, .04, top=.53), -.17, .05, bevel=0, name='esteira')
    ring('pedra_clara', rrect(.665, -11.2, low_z - .095, .03, top=.585), rrect(.60, -11.2, low_z - .16, .03, top=.52), -.45, -.12, bevel=.016, dish=.05, name='moldura')
    box('pedra_clara', -.76, .76, -.98, .2, FOOT, -11.12, bevel=.025, name='degrau')
    frog(-11.13)


# ================================================================= 02  NAOS
def cobra(u, z):
    """A rearing uraeus seen from the front: spread hood, small head, the sun on it. Big and plain: the halftone of the HUD lies on it."""
    c = Clay()
    c.ball(u, -.60, z + .205, .205, .055, .140)
    c.ball(u, -.60, z + .095, .135, .055, .095)
    c.ball(u, -.61, z + .020, .090, .06, .050)
    c.limb((u, -.62, z + .29), (u, -.67, z + .355), .074, .066, 4)
    c.ball(u, -.73, z + .345, .050, .06, .035)
    c.done('ouro', 'uraeus', voxel=.0105, smooth=3)
    slab('cornalina', disc(.105, z + .480, 22, u), -.70, -.60, bevel=.02, name='disco')


def jackal(z):
    c = Clay()
    c.ball(0, -.42, z + .36, .33, .32, .38)
    c.pair(.30, -.30, z + .24, .17, .26, .24)
    c.limb((0, -.46, z + .55), (0, -.56, z + .98), .225, .155)
    c.ball(0, -.62, z + 1.06, .185, .19, .155)
    c.limb((0, -.72, z + 1.04), (0, -1.0, z + .93), .115, .062)
    c.ball(0, -1.045, z + .945, .045, .03, .035)
    c.pair(.078, -.76, z + 1.115, .05, .06, .035)
    c.limbs((.205, -.52, z + .22), (.205, -1.0, z + .085), .115, .082)
    c.pair(.205, -1.05, z + .065, .098, .11, .062)
    c.done('ebano', 'chacal', voxel=.0135, smooth=4)
    for s in (-1, 1):
        e = Clay()
        for k in range(9):
            t = k / 8
            e.ball(s * (.118 + .070 * t), -.58, z + 1.16 + .38 * t, .084 * (1 - .82 * t ** 1.6) + .008, .042, .07)
        e.done('ebano', 'orelha', voxel=.011, smooth=3)
        e = Clay()
        for k in range(8):
            t = k / 7
            e.ball(s * (.122 + .062 * t), -.612, z + 1.19 + .315 * t, .050 * (1 - .8 * t ** 1.5) + .005, .02, .045)
        e.done('ouro', 'orelha_ouro', voxel=.009, smooth=2)
        Clay().ball(s * .088, -.792, z + 1.095, .040, .025, .021, rot=('Y', s * -.35)).done('ouro', 'olho', voxel=.0075, smooth=1)
    for r, dz, m in [(.285, .53, 'ouro'), (.262, .60, 'lapis'), (.24, .665, 'ouro')]:
        tube(m, [(r * sin(a), -.49 - r * .86 * cos(a), z + dz - .06 * cos(a)) for a in np.linspace(-pi / 1.7, pi / 1.7, 26)], .034, n=8, name='colar')
    slab('ouro', rrect(.075, z + .27, z + .47, .012, n=3), -.775, -.70, bevel=.012, name='peitoral')
    slab('faianca', rrect(.045, z + .30, z + .44, .008, n=3), -.785, -.76, bevel=.006, name='peitoral2')


def sun_boss(z):
    slab('cornalina', disc(.092, z), -.60, -.40, bevel=.02, name='sol')
    ring('ouro', disc(.122, z), disc(.086, z), -.585, -.40, bevel=.01, name='aro')


def cornice(z, w=.67):
    """Torus roll, feathered cavetto and fillet over an opening, 0.28 tall."""
    moulding('ouro', [(.0, z), (.03, z + .01), (.045, z + .035), (.045, z + .055), (.03, z + .08), (0, z + .09)], .69, name='toro')
    moulding('plumas', [(.0, z + .075), (.005, z + .135), (.03, z + .195), (.065, z + .235)], w, name='caveto')
    moulding('ouro', [(.055, z + .23), (.075, z + .237), (.075, z + .275), (.055, z + .283)], w, name='filete')
    sun_boss(z + .175)


def naos(side):
    begin('naos', side)
    L = side == 'L'
    box('ebano', -.745, .745, -.10, .4, FOOT, .16, bevel=0, name='corpo')
    outer('ebano', FOOT, .16)
    # ---- capital: torus, cavetto of coloured feathers, a frieze of cobras
    moulding('ouro', [(.02, .08), (.075, .10), (.10, .15), (.10, .19), (.075, .24), (.02, .26)], .64, name='toro')
    moulding('plumas', [(.03, .24), (.03, .34), (.05, .46), (.10, .58), (.17, .67), (.215, .70)], .64, name='caveto')
    moulding('ouro', [(.20, .69), (.235, .70), (.235, .775), (.20, .79)], .64, name='filete')
    for u in (-.53, 0, .53):
        cobra(u, .785)

    def frame(z0, z1, w=.60, y=-.45):
        ring('ouro', rrect(w + .075, z0 - .07, z1 + .07, .012), rrect(w + .012, z0 - .012, z1 + .012, .008), y, -.10, bevel=.014, dish=.03, name='moldura')

    if L:
        cell('ebano', -1.05, .16, rrect(.60, -.93, .03, .01), y=-.38)
        slab('ouro', rrect(.61, -.95, .05, .01), -.34, -.05, bevel=0, name='folha')
        frame(-.93, .03)
        for i, c in enumerate(CARDS):
            cell('ebano', c - 1.05, c + 1.05, rrect(.60, c - .86, c + .62, .01), y=-.34)
            slab('fundo', rrect(.61, c - .88, c + .64, .01), -.24, -.05, bevel=0, name='fundo')
            for s in (-1, 1):
                box('ouro', s * .665 - .062, s * .665 + .062, -.45, -.1, c - .90, c + .66, bevel=.016, name='ombreira')
            box('ouro', -.735, .735, -.50, -.1, c - .965, c - .865, bevel=.018, name='soleira')
            cornice(c + .625)
            slab('lapis', [(.60 * cos(a), c + .90 + .135 * sin(a) ** .8) for a in np.linspace(0, pi, 22)], -.50, -.2, bevel=.02, name='teto')
        low_z = CARDS[3] - 1.05
    else:
        cell('ebano', -2.45, .16, rrect(.60, -2.34, .03, .01), y=-.38)
        slab('ouro', rrect(.61, -2.36, .05, .01), -.34, -.05, bevel=0, name='folha')
        frame(-2.34, .03)
        slot('ebano', 'ouro', .01)
        for s in (-1, 1):
            slab('faianca', [(u + s * .535, zz) for u, zz in rrect(.150, -6.92, -2.56, .008, n=2)], -.375, -.30, bevel=.006, name='vitral')
            ring('ouro', [(u + s * .535, zz) for u, zz in rrect(.182, -6.955, -2.525, .012, n=2)],
                 [(u + s * .535, zz) for u, zz in rrect(.148, -6.92, -2.56, .008, n=2)], -.42, -.30, bevel=.010, name='caixilho')
        cell('ebano', -9.32, -8.14, rrect(.655, -8.79, -8.29, .01), y=-.36)
        slab('fundo', rrect(.67, -8.81, -8.27, .01), -.24, -.05, bevel=0, name='fundo')
        ring('ouro', rrect(.70, -8.835, -8.245, .012), rrect(.652, -8.787, -8.293, .008), -.45, -.12, bevel=.014, dish=.03, name='moldura')
        cornice(-9.215)
        low_z = -9.32
    # ---- base: palace facade, sledge, and Anubis on guard
    cell('ebano', FOOT, low_z, rrect(.625, -11.2, low_z - .08, .01), y=-.36)
    slab('fachada', rrect(.64, -11.22, low_z - .06, .01), -.10, 0, bevel=0, name='fachada')
    for s in (-1, 1):
        box('ouro', s * .665 - .05, s * .665 + .05, -.45, -.1, -11.2, low_z - .03, bevel=.016, name='ombreira')
    box('ebano', -.76, .76, -1.0, .2, FOOT, -11.10, bevel=.03, name='treno')
    box('ouro', -.762, .762, -1.012, .0, -11.24, -11.17, bevel=.012, name='friso')
    jackal(-11.11)


# ================================================================= 03  CANOPOS
def head_human(z):
    c = Clay()
    c.ball(0, -.16, z + .36, .335, .22, .27)
    c.limbs((.215, -.20, z + .44), (.275, -.24, z + .12), .115, .135)
    c.ball(0, -.12, z + .10, .37, .22, .14)
    c.ball(0, -.36, z + .33, .175, .115, .20)
    c.ball(0, -.40, z + .22, .115, .085, .09)
    c.limb((0, -.465, z + .38), (0, -.50, z + .30), .022, .034, 4)
    c.ball(0, -.472, z + .225, .055, .03, .017)
    c.pair(.215, -.31, z + .34, .04, .045, .065)
    c.pair(.075, -.455, z + .395, .045, .025, .017)
    c.done('calcita', 'imsety', voxel=.0105, smooth=3)


def head_baboon(z):
    c = Clay()
    c.pair(.19, -.20, z + .34, .20, .22, .25)
    c.ball(0, -.16, z + .12, .37, .23, .16)
    c.ball(0, -.34, z + .39, .155, .13, .14)
    c.limb((0, -.42, z + .33), (0, -.60, z + .22), .105, .092, 6)
    c.pair(.035, -.655, z + .25, .03, .03, .028)
    c.pair(.07, -.45, z + .455, .06, .05, .025)
    c.done('calcita', 'hapy', voxel=.0105, smooth=3)


def head_jackal(z):
    c = Clay()
    c.ball(0, -.16, z + .26, .30, .22, .24)
    c.pair(.25, -.22, z + .14, .13, .17, .19)
    c.ball(0, -.12, z + .11, .36, .22, .15)
    c.ball(0, -.33, z + .35, .145, .13, .12)
    c.limb((0, -.42, z + .33), (0, -.62, z + .24), .082, .048, 6)
    c.pair(.065, -.42, z + .385, .042, .035, .022)
    for s in (-1, 1):
        for k in range(7):
            t = k / 6
            c.ball(s * (.135 + .035 * t), -.24, z + .42 + .165 * t, .066 * (1 - .78 * t ** 1.7) + .01, .04, .045)
    c.done('calcita', 'duamutef', voxel=.0105, smooth=2)


def head_falcon(z):
    c = Clay()
    c.ball(0, -.20, z + .36, .30, .25, .255)
    c.limbs((.225, -.20, z + .36), (.275, -.24, z + .11), .10, .125)
    c.ball(0, -.12, z + .10, .37, .22, .14)
    c.ball(0, -.34, z + .38, .20, .15, .17)
    c.limb((0, -.44, z + .40), (0, -.55, z + .345), .072, .052, 5)
    c.limb((0, -.55, z + .345), (0, -.575, z + .25), .050, .014, 6)
    c.pair(.105, -.44, z + .478, .075, .045, .022, rot=('Y', -.38))
    c.done('calcita', 'qebehsenuef', voxel=.0105, smooth=2)


def lion(z):
    from figures import lion as sculpt
    sculpt(z)


def petal(a, r0, r1, z0, z1, w, mat, lift):
    bm = bmesh.new()
    rows = []
    n = 12
    for i in range(n + 1):
        t = i / n
        wid = w * (sin(pi * min(1, t * .62 + .19)) ** .9) * (1 - t ** 5)
        r = r0 + (r1 - r0) * t ** .85 + lift
        row = []
        for j in range(7):
            q = (j - 3) / 3
            ang = a + q * wid / max(r, .2)
            rr = r + .035 * (1 - q * q)
            row.append(bm.verts.new((rr * sin(ang), .02 - rr * cos(ang) * .70, z0 + (z1 - z0) * t)))
        rows.append(row)
    for p, q in zip(rows, rows[1:]):
        for j in range(6):
            bm.faces.new([p[j], p[j + 1], q[j + 1], q[j]])
    o = from_bm(bm, 'petala', mat, sharp=80)
    if sum(p.normal.y for p in o.data.polygons) > 0:
        o.data.flip_normals()


def canopos(side):
    begin('canopos', side)
    L = side == 'L'
    box('lapis', -.745, .745, -.02, .4, FOOT, .16, bevel=0, name='arca')
    outer('lapis', FOOT, .16, y=-.10)
    for s in (-1, 1):
        box('ouro', s * .722 - .024, s * .722 + .024, -.16, 0, FOOT, .10, bevel=.012, name='filete')
    # ---- capital: the wishing cup, an open white lotus of alabaster
    lathe('ouro', [(.60, .06), (.64, .09), (.64, .13), (.60, .16)], y=.02, sy=.55, n=64, name='anel')
    lathe('calcita', [(.36, .14), (.40, .20), (.52, .36), (.655, .58), (.745, .82), (.79, 1.0)], y=.02, sy=.70, n=96, name='calice')
    for k in range(-3, 4):
        petal(k * .52 + .26, .38, .815, .17, 1.15, .235, 'petala', .015)
    for k in range(-3, 4):
        petal(k * .52, .39, .80, .15, 1.04, .205, 'petala', .045)
    for k in range(-2, 3):                       # the green sepals that held the bud
        petal(k * .62, .40, .765, .13, .78, .115, 'sepala', .095)
    lathe('luz', [(.74, .985), (.74, 1.02)], y=.02, sy=.70, n=48, name='oleo')
    if L:
        slab('lapis', rrect(.665, -.66, .03, .03), -.24, -.0, bevel=.014, name='lintel')
        ring('ouro', rrect(.70, -.695, .065, .035), rrect(.65, -.645, .015, .012), -.30, 0, bevel=.013, name='moldura')
        prof = [(.44, -.83), (.50, -.825), (.515, -.80), (.57, -.68), (.635, -.45), (.675, -.15), (.695, .15), (.69, .35), (.655, .47), (.57, .56), (.45, .605), (.42, .615)]
        for i, c in enumerate(CARDS):
            lathe('calcita', [(r, c + z) for r, z in prof], y=.0, sy=.62, n=96, name='jarro')
            lathe('ouro', [(.40, c + .60), (.435, c + .612), (.435, c + .645), (.40, c + .655)], y=-.05, sy=.62, n=64, name='gargalo')
            (head_human, head_baboon, head_jackal, head_falcon)[i](c + .655)
        low_z = CARDS[3] - .90
    else:
        slab('calcita', rrect(.60, -2.34, .0, .05, top=.12), -.30, -.0, bevel=.05, seg=4, name='placa')
        ring('ouro', rrect(.675, -2.415, .065, .05, top=.12), rrect(.61, -2.35, .005, .05, top=.12), -.33, 0, bevel=.013, name='moldura')
        prof = [(.62, -8.12), (.69, -8.08), (.70, -7.9), (.665, -7.7), (.65, -5.4), (.665, -2.86), (.70, -2.68), (.69, -2.52), (.62, -2.46)]
        lathe('calcita', prof, y=.02, sy=.62, n=96, name='fuste')
        box('fundo', -.268, .268, -.425, -.1, -7.4, -2.534, bevel=.0, name='fenda')
        pts = [(-.315, -7.06), (-.315, -2.487), (.315, -2.487), (.315, -7.06), (.268, -7.02), (.268, -2.534), (-.268, -2.534), (-.268, -7.02)]
        slab('ouro', pts, -.455, -.1, bevel=.012, name='borda_fenda')
        slab('fundo', disc(.585, KNOB_Z, 48), -.43, -.10, bevel=0, name='encaixe')
        a = np.linspace(.50, tau - .50, 60)
        slab('ouro', [(.618 * sin(q), KNOB_Z + .618 * cos(q)) for q in a] + [(.572 * sin(q), KNOB_Z + .572 * cos(q)) for q in a[::-1]], -.475, -.12, bevel=.012, name='aro_encaixe')
        slab('fundo', rrect(.665, -8.80, -8.28, .04), -.36, -.0, bevel=.01, name='fundo')
        ring('ouro', rrect(.70, -8.835, -8.245, .06), rrect(.652, -8.787, -8.293, .03), -.42, 0, bevel=.014, name='moldura')
        lathe('calcita', [(.60, -8.89), (.665, -8.92), (.69, -9.02), (.665, -9.12), (.60, -9.15)], y=.0, sy=.62, n=80, name='rolo')
        low_z = -9.20
    # ---- base: the lion of the unguent jar, on the chest's sledge
    slab('lapis', rrect(.655, -11.2, low_z - .06, .03, top=.45), -.14, 0, bevel=.0, name='fundo_leao')
    ring('ouro', rrect(.70, -11.2, low_z - .015, .03, top=.49), rrect(.65, -11.2, low_z - .065, .03, top=.44), -.24, 0, bevel=.013, name='moldura')
    box('calcita', -.76, .76, -1.05, .2, FOOT, -11.10, bevel=.04, seg=3, name='treno')
    box('ouro', -.762, .762, -1.062, .0, -11.27, -11.20, bevel=.012, name='friso')
    lion(-11.11)
