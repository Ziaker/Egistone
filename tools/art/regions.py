"""Region backgrounds. Usage: python regions.py <name|all> <k> <output_or_folder>

Every scene follows docs/art-references.md section 4: a wet-in-wet sky with one dominant hue, one warm x cool
pair, value layers (dark foreground, hazy middle, luminous back), dunes from real dune morphology (terrain.py),
monuments from real museum pieces (monument.py), form-following hatching and stippling, line weight by distance.
Palette: pigments sampled from the Inherkhau tomb painting (MET 30.4.1, CC0), see PIGMENTS.
"""
from __future__ import annotations

import math
import sys
import time
from dataclasses import dataclass

import numpy as np
import cv2

import ink
from ink import Layer, hexc, INK
import watercolor as wc
from terrain import DuneField, Camera, render, project, sun_screen, depth_edges
from monument import Silhouette, Placed

# pigments sampled from the Inherkhau painting (MET 30.4.1 facsimile, CC0)
PIGMENTS = {
    "red_ochre": "9a3d2f",
    "orange_ochre": "d2843d",
    "yellow_ochre": "dc994b",
    "serpent_blue": "9898b8",
    "deep_blue": "495372",
    "green_earth": "718d79",
    "carbon": "2e2626",
    "gypsum": "e6d8d7",
}
P = {k: hexc(v) for k, v in PIGMENTS.items()}


def _unit(x: float, y: float) -> tuple[float, float]:
    n = math.hypot(x, y) or 1.0
    return x / n, y / n


def edge_lines(e: np.ndarray, min_len: int) -> list[np.ndarray]:
    """1-px edge map -> polylines."""
    cs, _ = cv2.findContours(e.astype(np.uint8), cv2.RETR_LIST, cv2.CHAIN_APPROX_NONE)
    out = []
    for c in cs:
        p = c[:, 0, :].astype(np.float32)
        if len(p) < 2 * min_len:
            continue
        out.append(p[: len(p) // 2 + 1])
    return out


def paint_sky(L: Layer, sky: np.ndarray, sun: tuple[float, float], sun_r: float, k: float, seed: int,
              top: str, mid: str, low: str, cool: str, strength: float = 1.0, night: bool = False) -> None:
    """Wet-in-wet sky: dominant warm hue from the top, paler toward the horizon, sun reserved as paper,
    a cool complement dropped into the wet wash, blooms where the wash was re-wetted."""
    h, w = sky.shape
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    hz = float(np.max(np.nonzero(sky.any(1))[0])) if sky.any() else h * 0.5
    t = np.clip(yy / max(1.0, hz), 0, 1)
    dsun = np.hypot(xx - sun[0], yy - sun[1])
    reserve = np.clip((dsun - sun_r) / (max(sun_r, 1.0) * 0.06), 0, 1) if sun_r > 0 else np.ones_like(dsun)
    halo = np.exp(-((dsun / (max(sun_r, 0.08 * w) * 2.2)) ** 2))
    n1 = wc.fbm(h, w, w / 3, rng, 3)
    n2 = wc.fbm(h, w, w / 4, rng, 3)
    d_top = np.clip((1 - t) ** 1.3 * (0.75 + 0.5 * n1) - halo * 0.6, 0, 1)
    d_mid = np.clip(np.exp(-((t - 0.55) / 0.35) ** 2) * (0.7 + 0.6 * n2) - halo * 0.5, 0, 1)
    ring = np.exp(-(((dsun - sun_r * 1.2) / (max(sun_r, 1.0) * 0.6)) ** 2)) if sun_r > 0 else 0 * dsun
    d_low = np.clip(t ** 2 * 0.8 - halo * 0.3 + ring * 0.9, 0, 1)
    # cool complement: a few drops in the upper sky, away from the sun
    d_cool = np.zeros((h, w), np.float32)
    for _ in range(4):
        cx, cy = rng.uniform(0, w), rng.uniform(0, hz * 0.55)
        r = rng.uniform(0.12, 0.3) * w
        d_cool += np.exp(-(((xx - cx) / r) ** 2 + ((yy - cy) / (r * 0.6)) ** 2))
    d_cool = np.clip(d_cool * (1 - halo) * (0.6 + 0.8 * wc.fbm(h, w, w / 6, rng, 3)), 0, 1)
    wet = sky.astype(np.float32)
    S = strength
    pig = [(low, d_low * reserve, 0.55 * S), (mid, d_mid * reserve, 0.6 * S), (top, d_top * reserve, 0.7 * S),
           (cool, d_cool * reserve, 0.45 * S)]
    if night:   # night: the dominant hue laid twice, deep, everywhere but the moon and its halo
        pig.insert(0, (top, np.clip(1 - halo * 0.8, 0, 1) * reserve, 0.85))
    wc.wet_in_wet(L, wet, pig, edge_warp=0, diffusion=26 * k, edge=0.0, gran=0.35, floc=0.25, seed=seed)
    # a second, drier pass: the dominant hue again in the upper half, with a hard irregular lower edge
    m2 = (yy < hz * (0.42 + 0.12 * wc.fbm(h, w, w / 2.5, rng, 4))).astype(np.float32) * wet
    m2 = np.clip(wc.warp(m2, 14 * k, w / 18, rng), 0, 1)
    wc.wet_in_wet(L, m2, [(top, np.clip((1 - t) * 1.2, 0, 1) * reserve, 0.35 * strength)], edge_warp=6 * k,
                  diffusion=10 * k, edge=0.6, gran=0.5, seed=seed + 1)
    # blooms (backruns) in the second pass
    for _ in range(3):
        cx, cy = rng.uniform(0.05, 0.95) * w, rng.uniform(0.04, 0.3) * hz
        if math.hypot(cx - sun[0], cy - sun[1]) < sun_r * 2.5:
            continue
        wc.bloom(L, cx, cy, rng.uniform(0.03, 0.06) * w, top, lift=0.1, rim=0.85, rough=0.7, inside=m2,
                 seed=int(rng.integers(1 << 30)))


def paint_terrain(L: Layer, r: dict, k: float, seed: int, *, sand: str, light: str, shadow: str, deep: str,
                  haze_m: float, haze_col: np.ndarray, ink_far: float) -> None:
    h, w = r["sky"].shape
    rng = np.random.default_rng(seed)
    ground = (~r["sky"]).astype(np.float32)
    z = np.where(np.isfinite(r["depth"]), r["depth"], 1e9)
    haze = (1 - np.exp(-z / haze_m)).astype(np.float32) * ground
    # simplify the light/shadow pattern: a painter merges slivers into the big shapes
    sh = r["shadow"]
    ker = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (int(7 * k) | 1, int(7 * k) | 1))
    sh = cv2.morphologyEx(cv2.morphologyEx(sh, cv2.MORPH_CLOSE, ker), cv2.MORPH_OPEN, ker)
    lit = r["light"] * (1 - sh)
    # 1. sand in the light: warm wash only where the sun reaches (blue over orange would turn to mud)
    # shadow density from the continuous light: soft terminator on curved sand, hard edge only where a crest
    # casts its shadow
    v = r["light"] * (1 - sh)
    shm = np.clip(1 - v / 0.4, 0, 1) ** 1.3 * ground
    shm = cv2.GaussianBlur(shm, (0, 0), 0.6 * k)
    litm = ground * (1 - shm)
    wc.wet_in_wet(L, litm, [(sand, litm * (1 - haze * 0.7) * (0.55 + 0.45 * (1 - r["light"])), 0.55),
                            (light, litm * r["light"] * (1 - haze * 0.5), 0.35)],
                  edge_warp=0, diffusion=4 * k, edge=0.0, gran=0.55, seed=seed)
    # 2. shadow: the cool of the pair on clean paper, crisp. Surfaces facing up catch the warm sky (bounce),
    #    steep faces stay cool; the foreground is the darkest layer (value layers).
    up = np.clip((r["ny"] - 0.93) / 0.04, 0, 1)          # sharp split: warm OR cool, never both (mud)
    up = cv2.GaussianBlur(up, (0, 0), 1.0 * k)
    steep = 1 - up
    wc.wet_in_wet(L, shm, [(shadow, shm * (1 - haze * 0.8) * steep, 0.75),
                           (sand, shm * np.clip(up * 0.8 + haze * 0.5, 0, 1), 0.5)],
                  edge_warp=1.0 * k, diffusion=1.5 * k, edge=0.5, gran=0.6, floc=0.35, seed=seed + 1)
    near_dark = shm * np.clip(1 - (z - 140) / 500.0, 0, 1) ** 1.2
    wc.wet_in_wet(L, near_dark, [(deep, near_dark * (0.6 + 0.4 * steep), 0.8)], edge_warp=1.0 * k,
                  diffusion=2 * k, edge=0.35, gran=0.6, floc=0.3, seed=seed + 2)
    # 3. glints: slopes facing the sun lifted back toward the paper
    lift = np.clip(lit * 1.6 - 0.2, 0, 1) * (1 - haze * 0.5) * ground
    paper = np.asarray(L.paper_rgb, np.float32)
    lc = hexc(light)
    L.rgb = L.rgb * (1 - lift[..., None] * 0.5) + (paper * 0.6 + lc * 0.4)[None, None, :] * lift[..., None] * 0.5
    # 4. aerial perspective: the far field melts into the horizon color
    hz = (np.clip(haze * 1.1, 0, 1) ** 1.2 * 0.92)[..., None]
    L.rgb = L.rgb * (1 - hz) + haze_col[None, None, :] * hz
    far = np.clip((z - 2500.0) / 4000.0, 0, 1)[..., None] * ground[..., None]
    soft = cv2.GaussianBlur(L.rgb, (0, 0), 1.6 * k)
    L.rgb = L.rgb * (1 - far) + soft * far
    # 5. stippling on the sand (more in the foreground, more in the half tones)
    near = np.clip(1 - z / 1200.0, 0, 1)
    tone = np.clip(0.3 + 0.7 * (1 - r["light"]), 0, 1) * near * (1 - sh * 0.4)
    wc.stipple_tone(L, ground, tone, density=0.014, size=0.65 * k, gamma=2.0, color=P["carbon"],
                    opacity=0.55)
    # 7a. brinks: in the near field the edge between the lit windward slope and the slip face is a line
    br = (cv2.Canny((shm * 255).astype(np.uint8), 60, 140) > 0) & (z < 700)
    brl = [p for p in edge_lines(br, int(14 * k)) if np.ptp(p[:, 0]) + np.ptp(p[:, 1]) > 60 * k]
    if brl:
        L.ink_many(brl, width=1.1 * k, opacity=0.6, taper=0.35, pressure=0.5, jitter=0.5 * k)
    # 7. ink: crests that hide the ground behind them, line weight by distance
    e = depth_edges(r["depth"], 1.10) & (z < ink_far)
    lines = edge_lines(e, int(10 * k))
    groups = {}
    for p in lines:
        zi = int(np.clip(np.median(z[p[:, 1].astype(int).clip(0, h - 1), p[:, 0].astype(int).clip(0, w - 1)]),
                         0, 1e7))
        b = 0 if zi < 500 else 1 if zi < 1500 else 2 if zi < 4000 else 3
        groups.setdefault(b, []).append(p)
    for b, ls in groups.items():
        wdt = (3.0, 1.8, 0.9, 0.6)[b] * k
        op = (0.95, 0.8, 0.45, 0.25)[b]
        # long far ridges are broken into pieces, as a pen would leave them
        pieces = []
        for p in ls:
            i = 0
            while i < len(p) - 3:
                n = int(rng.integers(30, 160) * k)
                pieces.append(p[i:i + n])
                i += n + (int(rng.integers(3, 14) * k) if b >= 1 else 0)
        L.ink_many(pieces, width=wdt, opacity=op, taper=0.25, pressure=0.45, jitter=0.6 * k)


def paint_monument(L: Layer, pl: Placed, visible: np.ndarray, k: float, seed: int, *, body: str, shade: str,
                   rim_dir: tuple[float, float], rim_col: np.ndarray, haze: float, haze_col: np.ndarray,
                   hatch: bool = False, backlit: bool = True) -> None:
    h, w = visible.shape
    m = pl.mask(h, w) * visible
    tone = pl.tone(h, w) * m
    crease = pl.crease(h, w) * m
    # opaque body first (gouache): nothing behind shows through the stone; the antialiased fringe is covered
    # fully so the background cannot show as a light line under the contour
    L.flat(np.clip(m * 2.0, 0, 1), body, opacity=1.0, texture=0.1)
    # the photo's own light and shade as a transparent wash on top (stronger when the piece faces the light)
    wc.wet_in_wet(L, m, [(shade, np.clip(tone * 1.1, 0, 1), 0.45 if backlit else 0.75)], edge_warp=0,
                  diffusion=3 * k, edge=0.0, gran=0.6, floc=0.3, seed=seed + 1)
    # hatching only when the piece is close; in the hazy middle the stone keeps big simple shapes (Primal)
    if hatch:
        # stone takes straight hatching, crossed only in the darks (Arzach)
        L.hatch(m, angle=62.0, spacing=3.6 * k, width=0.7 * k, color=P["carbon"], opacity=0.55 * (1 - haze),
                tone=np.clip(tone, 0, 1), levels=(0.5, 0.7, 0.85), jitter=0.35 * k, broken=0.3)
    cr = np.clip((crease - 0.35) * 3, 0, 1)
    L._over(INK, cr * 0.7 * (1 - haze))
    L.ink_many(pl.lines(), width=0.9 * k, opacity=0.55 * (1 - haze), taper=0.3, pressure=0.4, jitter=0.4 * k,
               mask=visible)
    # haze over the whole piece
    hz = (m * haze)[..., None]
    L.rgb = L.rgb * (1 - hz) + haze_col[None, None, :] * hz
    # backlight: paper left between the contour and the body on the edges that face the sun
    rim = (pl.rim(h, w, rim_dir, (3.5 if backlit else 2.2) * k) - pl.rim(h, w, rim_dir, 1.3 * k)).clip(0, 1) * visible
    rim = cv2.GaussianBlur(rim, (0, 0), 0.7 * k)
    L.rgb = L.rgb * (1 - rim[..., None] * 0.85) + rim_col[None, None, :] * rim[..., None] * 0.85
    L.contour(m, width=1.8 * k, opacity=0.9 * (1 - haze * 0.5), jitter=0.6 * k, breaks=0.2)


@dataclass
class Region:
    """One region background. Colors are PIGMENTS keys; every choice is explained in `story`."""
    name: str
    story: str
    seed: int
    field: dict
    horizon: float = 0.44          # fraction of the height
    focal: float = 1.55            # fraction of the width
    eye: float = 90.0              # metres above the interdune floor
    z_near: float = 140.0
    sun_az: float = 84.0
    sun_el: float = 4.0
    sun_r: float = 0.1             # fraction of the width; 0 = no disk drawn
    sky: tuple = ("red_ochre", "orange_ochre", "yellow_ochre", "serpent_blue")   # top, mid, low, cool drops
    sky_strength: float = 1.0
    sky_night: bool = False
    ground: tuple = ("orange_ochre", "yellow_ochre", "serpent_blue", "deep_blue")  # sand, light, shadow, deep
    haze_m: float = 2600.0
    haze_paper: float = 0.55       # how much paper is in the haze colour (rest: the `low` sky pigment)
    monument: str = "sphinx"
    zm: float = 600.0              # monument distance, metres
    length: float = 230.0          # monument width in the world, metres
    anchor: tuple = ("sun", 0.56)  # ("sun", u): u of the silhouette under the sun; ("x", f): centre at f*W
    flip: bool = False
    bury: float = 0.38             # height of the sand drift, fraction of the monument height
    backlit: bool = True
    body: tuple = (("deep_blue", 0.7), ("red_ochre", 0.3))
    mon_haze: float = 0.3
    hatch: bool = False
    top_frac: float = 0.0          # > 0: size the monument so its top sits at this fraction of the height
    ground_glaze: tuple = ()       # (pigment, strength): a last wash over the ground (night)


def _mix(parts) -> np.ndarray:
    return sum(P[k] * w for k, w in parts)


def scene(cfg: Region, k: float = 1.0) -> Layer:
    W, H = int(720 * k), int(1280 * k)
    L = Layer(W, H, seed=cfg.seed, paper="efe4cc")
    field = DuneField(**cfg.field)
    cam = Camera(W, H, horizon=cfg.horizon * H, focal=cfg.focal * W, eye=cfg.eye)
    sun = sun_screen(cam, cfg.sun_az, cfg.sun_el)
    sil = Silhouette(cfg.monument)
    length = cfg.length
    if cfg.top_frac > 0:
        h0 = float(field.height(np.array([0.0]), np.array([cfg.zm]))[0])
        _, yb0 = project(cam, 0.0, h0, cfg.zm)
        length = (yb0 - cfg.top_frac * H) / sil.aspect * cfg.zm / cam.focal
    width_px = cam.focal * length / cfg.zm
    if cfg.anchor[0] == "sun":
        u = cfg.anchor[1] if not cfg.flip else 1 - cfg.anchor[1]
        x_left = sun[0] - u * width_px
    else:
        x_left = cfg.anchor[1] * W - width_px / 2
    Xm = (x_left + width_px / 2 - W / 2) * cfg.zm / cam.focal
    hm = float(field.height(np.array([Xm]), np.array([cfg.zm]))[0])
    mon_h = length * sil.aspect
    # sand drifted against the monument (the Dream Stele tells of the Great Sphinx buried in sand)
    if cfg.bury > 0:
        field.mounds.append((Xm, cfg.zm - length * 0.05, max(length * 1.2, mon_h * 0.6),
                             max(length * 0.5, mon_h * 0.25), mon_h * cfg.bury))
    t = time.time()
    r = render(field, cam, cfg.sun_az, cfg.sun_el, z_near=cfg.z_near, z_far=26000)
    print("  terrain %.1fs" % (time.time() - t))
    top, mid, low, cool = (PIGMENTS[c] for c in cfg.sky)
    paint_sky(L, r["sky"], sun, cfg.sun_r * W, k, cfg.seed + 10, top=top, mid=mid, low=low, cool=cool,
              strength=cfg.sky_strength, night=cfg.sky_night)
    haze_col = L.paper_rgb * cfg.haze_paper + hexc(low) * (1 - cfg.haze_paper)
    sand, light, shadow, deep = (PIGMENTS[c] for c in cfg.ground)
    paint_terrain(L, r, k, cfg.seed + 20, sand=sand, light=light, shadow=shadow, deep=deep, haze_m=cfg.haze_m,
                  haze_col=haze_col, ink_far=900)
    if cfg.ground_glaze:
        g = (~r["sky"]).astype(np.float32)
        wc.wet_in_wet(L, g, [(PIGMENTS[cfg.ground_glaze[0]], g, cfg.ground_glaze[1])], edge_warp=0,
                      diffusion=4 * k, edge=0.0, gran=0.4, floc=0.3, seed=cfg.seed + 25)
    _, yb = project(cam, Xm, hm, cfg.zm)
    pl = Placed(sil, x_left, yb, width_px, flip=cfg.flip)
    z = np.where(np.isfinite(r["depth"]), r["depth"], 1e9)
    visible = cv2.GaussianBlur((z > cfg.zm * 0.97).astype(np.float32), (0, 0), 0.6 * k)
    cx, cy = x_left + width_px * 0.5, yb - width_px * sil.aspect * 0.6
    if cfg.backlit:
        rim_dir = _unit(sun[0] - cx, sun[1] - cy)
    else:
        rim_dir = _unit(math.cos(math.radians(cfg.sun_az)), -0.6)
    paint_monument(L, pl, visible, k, cfg.seed + 30, body=_mix(cfg.body), shade=PIGMENTS["deep_blue"],
                   rim_dir=rim_dir, rim_col=L.paper_rgb * 0.6 + hexc(low) * 0.4, haze=cfg.mon_haze,
                   haze_col=haze_col, hatch=cfg.hatch, backlit=cfg.backlit)
    L.finish(grain=0.05, vignette=0.12)
    return L


REGIONS = {
    "ra": Region(
        name="ra",
        story="Ra: the sphinx as Horemakhet, 'Horus in the horizon' (the Great Sphinx's ancient name), half buried in "
              "drifting sand as in the Dream Stele of Thutmose IV, the sun setting behind its head. Backlit (Primal "
              "value layers). Pair: red/orange ochre sky x serpent blue shadows.",
        seed=101, field=dict(wavelength=300, gap=0.3, wind_deg=-35, sinuosity=0.45, height_var=0.6, seed=4),
        sun_az=84.0, sun_el=3.9),
    "sekhmet": Region(
        name="sekhmet",
        story="Sekhmet, the Eye of Ra's burning heat: glare (one dominant yellow ochre), raking light from the "
              "left so her face, wig and throne read, hard shadows in deep blue. A colossal seated Sekhmet "
              "(MET 15.8.4, granodiorite) sunk to the knees like the seated colossi of western Thebes.",
        seed=202, field=dict(wavelength=260, gap=0.3, wind_deg=-40, sinuosity=0.45, height_var=0.6, seed=8),
        horizon=0.42, eye=80.0, sun_az=175.0, sun_el=18.0, sun_r=0.0,
        sky=("orange_ochre", "yellow_ochre", "yellow_ochre", "green_earth"), sky_strength=0.75,
        ground=("yellow_ochre", "yellow_ochre", "deep_blue", "deep_blue"),
        monument="sekhmet", zm=480.0, anchor=("x", 0.6), bury=0.12, backlit=False, top_frac=0.12,
        body=(("yellow_ochre", 0.35), ("serpent_blue", 0.45), ("red_ochre", 0.2)), mon_haze=0.1, hatch=True),
    "set": Region(
        name="set",
        story="Set, lord of the red land (deshret) and of storms: a dust storm, red ochre everywhere, the sun a "
              "pale disk through the dust, low contrast and heavy haze. The striding Seth of Turin (S 1249) "
              "with his was-scepter, half buried.",
        seed=303, field=dict(wavelength=300, gap=0.25, wind_deg=-45, sinuosity=0.45, height_var=0.6, seed=21),
        horizon=0.47, eye=85.0, sun_az=70.0, sun_el=22.0, sun_r=0.07,
        sky=("red_ochre", "red_ochre", "orange_ochre", "deep_blue"), sky_strength=0.9,
        ground=("red_ochre", "orange_ochre", "deep_blue", "red_ochre"), haze_m=900.0, haze_paper=0.25,
        monument="seth", zm=420.0, anchor=("x", 0.4), bury=0.13, backlit=True, top_frac=0.2,
        body=(("carbon", 0.5), ("red_ochre", 0.5)), mon_haze=0.35),
    "thoth": Region(
        name="thoth",
        story="Thoth, lord of the moon and of writing: night, one dominant deep blue, the moon left as paper, "
              "moonlit sand in pale serpent blue. A colossal Thoth-ibis (Walters 54.2152) resting on a crest.",
        seed=404, field=dict(wavelength=180, gap=0.3, wind_deg=15, sinuosity=0.45, height_var=0.6, seed=16),
        horizon=0.45, eye=80.0, sun_az=80.0, sun_el=17.0, sun_r=0.07,
        sky=("deep_blue", "deep_blue", "serpent_blue", "serpent_blue"), sky_strength=1.0, sky_night=True,
        ground=("serpent_blue", "serpent_blue", "deep_blue", "carbon"), haze_m=3000.0, haze_paper=0.2,
        monument="ibis", zm=560.0, anchor=("x", 0.42), flip=False, bury=0.1, backlit=False, top_frac=0.3,
        body=(("serpent_blue", 0.6), ("deep_blue", 0.4)), mon_haze=0.2, hatch=True,
        ground_glaze=("deep_blue", 0.45)),
    "anubis": Region(
        name="anubis",
        story="Anubis, guardian of the western necropolis: the blue hour just after sunset in the west, one "
              "dominant deep blue dusk with the last orange/red ochre glow on the horizon. The recumbent Anubis "
              "(MET 69.105, originally painted black) lies on a crest as on his shrine, black against the glow.",
        seed=505, field=dict(wavelength=280, gap=0.3, wind_deg=-30, sinuosity=0.45, height_var=0.6, seed=24),
        horizon=0.5, eye=70.0, sun_az=92.0, sun_el=-2.0, sun_r=0.0,
        sky=("deep_blue", "serpent_blue", "orange_ochre", "red_ochre"), sky_strength=1.0,
        ground=("serpent_blue", "orange_ochre", "deep_blue", "carbon"), haze_m=2000.0, haze_paper=0.45,
        monument="anubis", zm=520.0, anchor=("x", 0.5), bury=0.12, backlit=True, top_frac=0.3,
        body=(("carbon", 0.85), ("deep_blue", 0.15)), mon_haze=0.08, ground_glaze=("deep_blue", 0.3)),
    "bastet": Region(
        name="bastet",
        story="Bastet, the gentle protector of the home: a lavender dawn (serpent blue laid over a red ochre "
              "glow), first warm light on the crests from the left, long cool shadows. The seated bronze cat "
              "(MET 56.16.1) with its green patina.",
        seed=606, field=dict(wavelength=240, gap=0.3, wind_deg=-50, sinuosity=0.45, height_var=0.6, seed=28),
        horizon=0.43, eye=75.0, sun_az=172.0, sun_el=9.0, sun_r=0.0,
        sky=("serpent_blue", "serpent_blue", "red_ochre", "orange_ochre"), sky_strength=0.85,
        ground=("orange_ochre", "yellow_ochre", "serpent_blue", "deep_blue"), haze_m=2400.0, haze_paper=0.5,
        monument="bastet", zm=470.0, anchor=("x", 0.56), bury=0.1, backlit=False, top_frac=0.17,
        body=(("green_earth", 0.6), ("carbon", 0.25), ("deep_blue", 0.15)), mon_haze=0.1, hatch=True),
    "horus": Region(
        name="horus",
        story="Horus, the falcon of the sky: a clear morning, one dominant deep blue sky fading to the "
              "horizon, sand in yellow ochre lit from the right. The bronze falcon in the double crown "
              "(MET 04.2.456) on a high crest.",
        seed=707, field=dict(wavelength=260, gap=0.3, wind_deg=-140, sinuosity=0.45, height_var=0.6, seed=32),
        horizon=0.46, eye=85.0, sun_az=20.0, sun_el=16.0, sun_r=0.0,
        sky=("deep_blue", "serpent_blue", "gypsum", "serpent_blue"), sky_strength=0.6,
        ground=("yellow_ochre", "yellow_ochre", "deep_blue", "deep_blue"), haze_m=2600.0, haze_paper=0.7,
        monument="horus", zm=480.0, anchor=("x", 0.45), flip=True, bury=0.1, backlit=False, top_frac=0.14,
        body=(("carbon", 0.35), ("red_ochre", 0.35), ("yellow_ochre", 0.3)), mon_haze=0.1, hatch=True),
    "isis": Region(
        name="isis",
        story="Isis, mistress of magic and mother of Horus: green mist of the Nile flood at dawn (one dominant "
              "green earth), soft light from behind-left. The faience Isis nursing the infant Horus "
              "(MET 55.121.5), throne sign on her head, turquoise against the mist.",
        seed=808, field=dict(wavelength=220, gap=0.35, wind_deg=-25, sinuosity=0.45, height_var=0.6, seed=36),
        horizon=0.44, eye=80.0, sun_az=110.0, sun_el=12.0, sun_r=0.06,
        sky=("green_earth", "green_earth", "yellow_ochre", "serpent_blue"), sky_strength=0.85,
        ground=("yellow_ochre", "yellow_ochre", "green_earth", "deep_blue"), haze_m=1800.0, haze_paper=0.45,
        monument="isis", zm=470.0, anchor=("x", 0.42), bury=0.1, backlit=False, top_frac=0.13,
        body=(("serpent_blue", 0.45), ("green_earth", 0.45), ("gypsum", 0.1)), mon_haze=0.12, hatch=True),
}

SCENES = {n: (lambda k, c=c: scene(c, k)) for n, c in REGIONS.items()}


if __name__ == "__main__":
    name, k, out = sys.argv[1], float(sys.argv[2]), sys.argv[3]
    names = list(SCENES) if name == "all" else [name]
    for n in names:
        t = time.time()
        L = SCENES[n](k)
        path = out if name != "all" else f"{out}/bg_{n}.png"
        L.save(path, opaque=True)
        print("ok", n, L.w, L.h, "%.1fs" % (time.time() - t))
