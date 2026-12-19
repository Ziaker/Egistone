"""Shared spec of the three pillar options (creator, 2026-12-18): the shape of each pillar as a radial function
r(phi, z) around a vertical axis, the z samples per level of detail, and the texture layout. Used by
tools/art/pillars_nilo_blender.py (mesh, run inside Blender) and tools/art/pillars_nilo_tex.py (texture, PIL).

References (docs/art-references.md §18):
  A "Papiro"  - bundled papyrus column with tie bands, bulb base and closed-bud capital (Karnak hypostyle hall;
                buffaloah.com illustrated dictionary, egyptology.nl columns).
  B "Pilone"  - battered square pier, stone courses, torus roll on the corners, painted cavetto cornice
                (Digital Karnak "architectural features"; Wikipedia "Cavetto").
  C "Djed"    - the djed pillar of stability: a shaft topped by four crossbars, here repeated like vertebrae, in
                glazed turquoise faience (Met 89.2.539, Liverpool djed amulets, JHU Archaeological Museum).

Blender coordinates (Z up, -Y towards the camera). The board spans x 0..6; the screen shows x -1.5..7.5, so each
pillar sits on the visible strip: left axis x = -0.775, right axis mirrored about x = 3.
Angles: phi = 0 faces the camera (-Y); u = 0.5 + phi / tau, the seam is at the back.
"""
import math

CX, CY = -0.775, 0.5
MIRROR_X = 3.0
BAND_Z = [-1.05, -3.15, -5.25, -7.35, -9.45]   # between the four spell buttons (screen y 378/546/714/882)
TRI_CAP = 10000                                 # creator's hard cap per model
LODS = {"high": 1.0, "medium": 0.5, "low": 0.22}  # target share of the cap (graphics quality preset)


def smooth(e0, e1, x):
    t = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def superellipse(phi, n):
    c, s = abs(math.cos(phi)), abs(math.sin(phi))
    return 1.0 / (c ** n + s ** n) ** (1.0 / n)


# --------------------------------------------------------------------------------------------------- A: papyrus
A = {"name": "papiro", "z0": -14.5, "z1": 1.3}
A_BAND_H = 0.48


def a_radius(phi, z, lod):
    t = (z - A["z0"]) / (A["z1"] - A["z0"])
    R = 0.78 - 0.05 * t
    lobe_amp = {"high": 0.13, "medium": 0.11, "low": 0.07}[lod]
    lobe = (1.0 - lobe_amp) + lobe_amp * abs(math.cos(4 * phi)) ** 0.6
    if z < -12.3:                                   # round plinth drum
        return 1.08
    if z < -10.5:                                   # bulb base: swells, stems fade into it
        k = max(0.0, math.sin(math.pi * (z + 12.3) / 1.8)) ** 0.8
        return R * (1.0 + 0.30 * k) * (lobe * (1 - 0.5 * k) + 0.5 * k)
    if -0.4 <= z <= 1.0:                            # closed-bud capital
        tt = (z + 0.4) / 1.4
        f = 0.36 * smooth(0.0, 0.5, tt) - 0.48 * smooth(0.55, 1.0, tt) ** 1.4
        return R * (1.0 + f) * lobe
    if z > 1.0:                                     # square abacus
        return 0.62 * superellipse(phi - math.pi / 4 + math.pi / 4, 10)
    for zb in BAND_Z[1:]:                           # tie bands: a round, slightly proud collar
        if abs(z - zb) <= A_BAND_H * 0.5:
            return R * 1.035
    return R * lobe


def a_z(lod):
    zs = [A["z0"], -12.3, -12.3 + 0.001]
    n_bulb = {"high": 9, "medium": 6, "low": 4}[lod]
    zs += [-12.3 + 1.8 * (i + 1) / n_bulb for i in range(n_bulb)]
    for zb in BAND_Z[1:]:
        h = A_BAND_H * 0.5
        e = 0.03 if lod != "low" else 0.0
        zs += [zb - h - e, zb - h, zb + h, zb + h + e] if e else [zb - h, zb + h]
    n_cap = {"high": 12, "medium": 8, "low": 5}[lod]
    zs += [-0.4 + 1.4 * i / n_cap for i in range(n_cap + 1)]
    zs += [1.0 + 0.001, A["z1"]]
    n_shaft = {"high": 3, "medium": 1, "low": 0}[lod]   # extra rings per shaft run (taper)
    runs = [(-10.5, BAND_Z[4] - A_BAND_H / 2), (BAND_Z[1] + A_BAND_H / 2, -0.4)]
    for i in range(1, 4):
        runs.append((BAND_Z[i + 1] + A_BAND_H / 2, BAND_Z[i] - A_BAND_H / 2))
    for a, b in runs:
        zs += [a + (b - a) * (k + 1) / (n_shaft + 1) for k in range(n_shaft)]
    return zs


# ----------------------------------------------------------------------------------------------------- B: pylon
B = {"name": "pilone", "z0": -14.5, "z1": 1.2}
B_COURSE = 1.05
B_CORNICE = (-0.15, 1.05)   # torus roll -0.15..0.0, cavetto 0.0..0.85, fillet 0.85..1.05


def b_halfwidth(z):
    t = (z - B["z0"]) / (B_CORNICE[0] - B["z0"])
    return 0.80 - 0.10 * min(1.0, max(0.0, t))     # battered: narrower towards the top


def b_joints():
    z, out = B["z0"] + 2.0, []
    while z < B_CORNICE[0] - 0.4:
        out.append(z)
        z += B_COURSE
    return out


def b_radius(phi, z, lod):
    w = b_halfwidth(min(z, B_CORNICE[0]))
    sq = superellipse(phi + math.pi / 4 - math.pi / 4, 9)
    corner = 0.0
    if lod != "low":
        for k in range(4):
            d = math.atan2(math.sin(phi - (math.pi / 4 + k * math.pi / 2)), math.cos(phi - (math.pi / 4 + k * math.pi / 2)))
            corner += 0.075 * math.exp(-(d / 0.11) ** 2)  # torus roll down each corner
    r = w * sq + corner
    if z < B["z0"] + 2.0:                           # plinth
        return (w + 0.12) * sq
    if z >= B_CORNICE[0]:
        zz = z - B_CORNICE[0]
        if zz < 0.15:                               # horizontal torus under the cornice
            r = w * sq + 0.07 * math.sin(math.pi * zz / 0.15) + corner * 0.5
        elif zz < 1.0:                              # cavetto: concave flare
            c = (zz - 0.15) / 0.85
            r = (w + 0.34 * c ** 2.2) * sq
        else:
            r = (w + 0.36) * sq                     # fillet
        return r
    if lod == "high":
        for j in b_joints():                        # V groove at each course joint
            if abs(z - j) < 0.035:
                return r - 0.025
    return r


def b_z(lod):
    zs = [B["z0"], B["z0"] + 2.0 - 0.001, B["z0"] + 2.0]
    if lod == "high":
        for j in b_joints():
            zs += [j - 0.035, j, j + 0.035]
    else:
        zs += b_joints() if lod == "medium" else []
    c0 = B_CORNICE[0]
    zs += [c0 - 0.001, c0]
    n_t = {"high": 4, "medium": 3, "low": 2}[lod]
    zs += [c0 + 0.15 * (i + 1) / n_t for i in range(n_t)]
    n_c = {"high": 9, "medium": 6, "low": 3}[lod]
    zs += [c0 + 0.15 + 0.85 * (i + 1) / n_c for i in range(n_c)]
    zs += [c0 + 1.0 + 0.001, B["z1"]]
    return zs


# ------------------------------------------------------------------------------------------------------ C: djed
C = {"name": "djed", "z0": -14.5, "z1": -0.42}   # ends on its crossbars, like the sign
C_DISC_H, C_GAP = 0.15, 0.075
C_SHAFT = 0.56


def c_groups():
    """(z of the lowest disc's bottom, disc radius) per crossbar group; the top one is the big capital."""
    out = []
    for i, zb in enumerate(BAND_Z):
        span = 4 * C_DISC_H + 3 * C_GAP
        out.append((zb - span / 2, 0.98 if i == 0 else 0.86))
    return out


def c_radius(phi, z, lod):
    if z < -12.0:                                   # stepped plinth
        return 1.06 if z < -12.6 else 0.86
    t = (z + 12.0) / 13.4
    r = C_SHAFT * (1.0 + 0.06 * math.sin(math.pi * t))  # slight entasis
    if z > BAND_Z[0] + 0.45:                       # the stub above the crossbars
        r = C_SHAFT * 0.9
    for zb, rd in c_groups():
        if lod == "low" and zb - 1e-4 <= z <= zb + 4 * C_DISC_H + 3 * C_GAP + 1e-4:
            return rd * 0.95                        # low: one block per group, the four bars are painted
        for k in range(4):
            a = zb + k * (C_DISC_H + C_GAP)
            if a - 1e-4 <= z <= a + C_DISC_H + 1e-4:
                if lod != "high":
                    return rd * 0.95
                e = max(0.0, min(z - a, a + C_DISC_H - z))   # 0 at the edges: a small round-over of 0.04
                return rd * (0.90 + 0.10 * min(1.0, e / 0.04) ** 0.5)
    return r


def c_z(lod):
    zs = [C["z0"], -12.6 - 0.001, -12.6, -12.0 - 0.001, -12.0]
    for zb, _ in c_groups():
        if lod == "low":
            top = zb + 4 * C_DISC_H + 3 * C_GAP
            zs += [zb - 0.002, zb, top, top + 0.002]
            continue
        for k in range(4):
            a = zb + k * (C_DISC_H + C_GAP)
            if lod == "high":
                zs += [a, a + 0.04, a + C_DISC_H - 0.04, a + C_DISC_H]
            else:
                zs += [a, a + C_DISC_H]
            if k < 3 and lod != "low":          # the neck between two crossbars (chamfered steps)
                zs += [a + C_DISC_H + 0.02, a + C_DISC_H + C_GAP - 0.02]
    n_s = {"high": 3, "medium": 1, "low": 0}[lod]
    edges = sorted([zb for zb, _ in c_groups()] + [zb + 4 * C_DISC_H + 3 * C_GAP for zb, _ in c_groups()])
    runs = [(-12.0, edges[0])] + [(edges[i], edges[i + 1]) for i in range(1, len(edges) - 1, 2)]
    for a, b in runs:
        zs += [a + 0.02, b - 0.02] if lod != "low" else []
        zs += [a + (b - a) * (k + 1) / (n_s + 1) for k in range(n_s)]
    zs += [BAND_Z[0] + 0.45, C["z1"]]
    return zs


OPTIONS = {
    "papiro": (A, a_radius, a_z, 8),   # segments must be a multiple of this (crease / corner alignment)
    "pilone": (B, b_radius, b_z, 8),
    "djed": (C, c_radius, c_z, 4),
}


SEGMENTS = {   # segments around the axis per level of detail (multiples of 8 keep creases and corners on edges)
    "papiro": {"high": 80, "medium": 56, "low": 32},
    "pilone": {"high": 80, "medium": 48, "low": 16},
    "djed": {"high": 32, "medium": 24, "low": 16},
}


def segments_for(opt, lod):
    _, _, zf, _ = OPTIONS[opt]
    rings = len(sorted(set(round(z, 4) for z in zf(lod))))
    return SEGMENTS[opt][lod], rings


def tris(opt, lod):
    n, rings = segments_for(opt, lod)
    return 2 * n * (rings - 1) + 2 * (n - 2)
