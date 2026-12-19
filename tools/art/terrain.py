"""Dune fields built from real dune morphology, seen in perspective.

Shape rules (see docs/art-references.md, section 6):
  - transverse dunes: a gentle windward slope (about 12 degrees) up to a sharp brink, then the slip face at the
    angle of repose of dry sand (about 33 degrees), then a flat interdune corridor;
  - crest lines are sinuous and their height varies along the crest;
  - small wind ripples run parallel to the crests.

The field is a height function h(X, Z) evaluated analytically. `render()` ray-casts it column by column
(painter's order with a running horizon) and returns per-pixel world position, depth, light and cast shadow,
which the painter turns into washes, stippling and ink.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field

import numpy as np
import cv2

TAN_WINDWARD = math.tan(math.radians(12.0))
TAN_LEE = math.tan(math.radians(33.0))


@dataclass
class DuneField:
    wavelength: float = 60.0        # metres between crests
    gap: float = 0.25               # fraction of the wavelength that is flat interdune
    wind_deg: float = 30.0          # wind direction in the ground plane (0 = +X)
    sinuosity: float = 0.22         # crest bending, in wavelengths
    height_var: float = 0.35        # crest height variation along the crest
    ripple: float = 0.0             # ripple amplitude, metres (ink detail only; keep 0 for shading)
    seed: int = 1
    waves: list = field(default_factory=list)
    mounds: list = field(default_factory=list)   # (X, Z, radius_x, radius_z, height): sand drifted against monuments

    def __post_init__(self):
        rng = np.random.default_rng(self.seed)
        # sum of sines with random directions: smooth, analytic, cheap
        self.waves = []
        for scale, amp in ((3.5, 0.6), (1.5, 1.0), (0.9, 0.75)):
            for _ in range(3):
                a = rng.uniform(0, math.tau)
                k = math.tau / (self.wavelength * scale * rng.uniform(0.7, 1.3))
                self.waves.append((k * math.cos(a), k * math.sin(a), rng.uniform(0, math.tau), amp))
        self.hwaves = []
        for _ in range(4):
            a = rng.uniform(0, math.tau)
            k = math.tau / (self.wavelength * rng.uniform(2.0, 5.0))
            self.hwaves.append((k * math.cos(a), k * math.sin(a), rng.uniform(0, math.tau)))

    def _noise(self, X, Z, waves):
        out = np.zeros_like(X)
        tot = 0.0
        for kx, kz, ph, *amp in waves:
            a = amp[0] if amp else 1.0
            out += a * np.sin(kx * X + kz * Z + ph)
            tot += a
        return out / max(tot, 1e-6)

    def height(self, X: np.ndarray, Z: np.ndarray) -> np.ndarray:
        c, s = math.cos(math.radians(self.wind_deg)), math.sin(math.radians(self.wind_deg))
        U = X * c + Z * s            # along the wind
        V = -X * s + Z * c           # along the crest
        lam = self.wavelength
        phase = U / lam + self.sinuosity * self._noise(X, Z, self.waves)
        u = (phase - np.floor(phase)) * lam
        A = (lam * (1 - self.gap)) / (1 / TAN_WINDWARD + 1 / TAN_LEE)
        A = A * (1 + self.height_var * self._noise(X + 17.0, Z - 9.0, self.hwaves))
        lw = A / TAN_WINDWARD
        ll = A / TAN_LEE
        h = np.where(u < lw, u * TAN_WINDWARD, np.where(u < lw + ll, A - (u - lw) * TAN_LEE, 0.0))
        # the brink is sharp but not a knife: round it over ~3% of the wavelength
        d = np.abs(u - lw)
        r = lam * 0.03
        h = np.where(d < r, h - (r - d) ** 2 / (4 * r) * (TAN_WINDWARD + TAN_LEE), h)
        if self.ripple > 0:
            h = h + self.ripple * np.sin(U * math.tau / 0.9 + 3 * np.sin(V * 0.05))
        for mx, mz, rx, rz, mh in self.mounds:
            q = ((X - mx) / rx) ** 2 + ((Z - mz) / rz) ** 2
            # drift: a broad rise the dunes keep running over (a dome on its own looks man-made)
            h = h + mh * np.exp(-1.8 * q)
        return h


@dataclass
class Camera:
    width: int
    height: int
    horizon: float          # screen y of the horizon
    focal: float            # pixels
    eye: float              # camera height above the interdune floor, metres
    x0: float = 0.0         # camera X in the world
    z0: float = 0.0


def render(field_: DuneField, cam: Camera, sun_az_deg: float, sun_el_deg: float, z_near: float = 4.0,
           z_far: float = 3000.0, shadow_steps: int = 48) -> dict:
    """Ray-casts the dune field. Returns float32 maps (height x width):
    X, Z (world), depth (z, inf in the sky), light (n.l, 0..1), shadow (1 = in shadow), sky (bool).
    Sun azimuth 0 = +X (screen right), 90 = +Z (straight ahead, behind the scene)."""
    W, H = cam.width, cam.height
    # the nearest sample must project below the bottom edge, or the rows under it would repeat it
    z_near = min(z_near, 0.6 * cam.focal * cam.eye / max(1.0, H - cam.horizon))
    n = int(H * 3.0)
    invz = np.linspace(1 / z_near, 1 / z_far, n)
    zs = 1 / invz
    cols = np.arange(W, dtype=np.float64) + 0.5
    Xs = cam.x0 + (cols[None, :] - W / 2) * zs[:, None] / cam.focal
    Zs = cam.z0 + np.repeat(zs[:, None], W, 1)
    Hs = field_.height(Xs, Zs)
    Y = cam.horizon + cam.focal * (cam.eye - Hs) / zs[:, None]
    Ymin = np.minimum.accumulate(Y, axis=0)
    rows = np.arange(H, dtype=np.float64) + 0.5
    idx = np.empty((H, W), np.int64)
    for c in range(W):
        # first depth sample whose running horizon reaches this row
        idx[:, c] = np.searchsorted(-Ymin[:, c], -rows, side="left")
    sky = idx >= n
    idc = np.minimum(idx, n - 1)
    cc = np.broadcast_to(np.arange(W), (H, W))
    X = Xs[idc, cc]
    Z = Zs[idc, cc]
    depth = np.where(sky, np.inf, zs[idc])
    h = field_.height(X, Z)
    e = 0.05
    hx = (field_.height(X + e, Z) - field_.height(X - e, Z)) / (2 * e)
    hz = (field_.height(X, Z + e) - field_.height(X, Z - e)) / (2 * e)
    nrm = np.stack([-hx, np.ones_like(hx), -hz], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    az, el = math.radians(sun_az_deg), math.radians(sun_el_deg)
    sd = np.array([math.cos(el) * math.cos(az), math.sin(el), math.cos(el) * math.sin(az)])
    light = np.clip(nrm @ sd, 0, 1)
    # cast shadow: march toward the sun with growing steps
    shadow = (nrm @ sd) <= 0.0
    t = 0.3
    px, py, pz = X.copy(), h.copy() + 0.02, Z.copy()
    alive = ~sky & ~shadow
    for _ in range(shadow_steps):
        t_step = t
        px = px + sd[0] * t_step
        py = py + sd[1] * t_step
        pz = pz + sd[2] * t_step
        hit = alive & (field_.height(px, pz) > py)
        shadow |= hit
        alive &= ~hit
        t *= 1.18
        if not alive.any():
            break
    out = {
        "X": X.astype(np.float32), "Z": Z.astype(np.float32), "h": h.astype(np.float32),
        "depth": depth.astype(np.float32), "light": light.astype(np.float32),
        "shadow": (shadow & ~sky).astype(np.float32), "sky": sky,
        "ny": nrm[..., 1].astype(np.float32),
        "sun_dir": sd,
    }
    return out


def project(cam: Camera, X: float, Y: float, Z: float) -> tuple[float, float]:
    """World point -> screen pixel."""
    z = Z - cam.z0
    return cam.width / 2 + (X - cam.x0) * cam.focal / z, cam.horizon + cam.focal * (cam.eye - Y) / z


def sun_screen(cam: Camera, sun_az_deg: float, sun_el_deg: float) -> tuple[float, float]:
    """Screen position of the sun (at infinity)."""
    az, el = math.radians(sun_az_deg), math.radians(sun_el_deg)
    dx, dy, dz = math.cos(el) * math.cos(az), math.sin(el), math.cos(el) * math.sin(az)
    if dz <= 0.05:   # behind the viewer or straight up: off the picture
        return -1e6, -1e6
    return cam.width / 2 + cam.focal * dx / dz, cam.horizon - cam.focal * dy / dz


def depth_edges(depth: np.ndarray, ratio: float = 1.12) -> np.ndarray:
    """Occluding contours: where depth jumps between neighbours (a nearer crest hides farther ground)."""
    d = np.where(np.isfinite(depth), depth, 1e6).astype(np.float32)
    up = np.roll(d, 1, 0)
    left = np.roll(d, 1, 1)
    e = ((up / d) > ratio) | ((d / up) > ratio) | ((left / d) > ratio) | ((d / left) > ratio)
    e[0, :] = False
    e[:, 0] = False
    return e
