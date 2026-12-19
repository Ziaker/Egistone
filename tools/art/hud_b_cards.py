"""HUD B ("Retrato vivo") crayon cards for the left-pillar spell buttons, baked for Godot.

Port of the study's CSS/SVG card (docs/art-previews/hud-estudo-personagens-2026-12-18/hud.js, buildB):
a deckled paper square (crayon grain multiplied in), a sepia hatch over the grey base, and the sienna
off-register "ghost" contour (the halo filter: dilate 6 minus 4.4, displaced by noise, broken by a gate).
Everything is baked at 2x of game pixels: the card is 88 px in game, 176 px here, inside a 208 px canvas.

Outputs (assets/ui/hud_b/):
  card_paper_<i>.png   white paper with crayon grain, alpha = deckled edge (modulate with the fill colour)
  card_hatch_<i>.png   sepia hatch clipped to the same deckle
  card_halo_<i>_<b>.png  sienna ghost ring, 3 boil frames per card
  card_shadow_<i>.png  soft drop shadow of the deckled shape
"""
import os

import numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation, gaussian_filter, map_coordinates

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STUDY = os.path.join(ROOT, "docs", "art-previews", "hud-estudo-personagens-2026-12-18", "img")
OUT = os.path.join(ROOT, "assets", "ui", "hud_b")
S = 2                  # bake scale
CARD = 88 * S          # card side
PAD = 16 * S           # canvas margin for halo and shadow
N = CARD + 2 * PAD     # canvas side (208)
SEPIA = (0x3A, 0x1C, 0x18)
SIENNA = (0xC0, 0x57, 0x3A)


def smooth_noise(rng, shape, sigma):
    n = gaussian_filter(rng.standard_normal(shape), sigma)
    return n / (np.abs(n).max() + 1e-6)


def displace(mask, rng, sigma, amp):
    """feDisplacementMap: move every pixel by a smooth noise field."""
    dx = smooth_noise(rng, mask.shape, sigma) * amp
    dy = smooth_noise(rng, mask.shape, sigma) * amp
    yy, xx = np.mgrid[0:mask.shape[0], 0:mask.shape[1]].astype(np.float32)
    return map_coordinates(mask.astype(np.float32), [yy + dy, xx + dx], order=1, mode="constant")


def tile(img, n):
    a = np.asarray(img)
    reps = (n // a.shape[0] + 1, n // a.shape[1] + 1) + ((1,) if a.ndim == 3 else ())
    return np.tile(a, reps)[:n, :n]


def main():
    os.makedirs(OUT, exist_ok=True)
    # crayon grain: the study shows the 512 px texture at 256 px, so it is native density at 2x
    grain = tile(Image.open(os.path.join(STUDY, "crayon.png")).convert("L"), N).astype(np.float32) / 255.0
    hatch = tile(Image.open(os.path.join(STUDY, "hatch_a.png")).convert("RGBA"), N).astype(np.float32) / 255.0
    for i in range(4):
        rng = np.random.default_rng(31 + i * 7)
        square = np.zeros((N, N), np.float32)
        square[PAD:PAD + CARD, PAD:PAD + CARD] = 1.0
        # deckle: the study's feDisplacementMap scale 7 (±3.5 px) at baseFrequency .06, plus a fine tooth
        deck = displace(square, rng, 4.0 * S, 3.5 * S)
        deck = np.clip(deck + smooth_noise(rng, deck.shape, 0.8) * 0.35 * (deck > 0.05) * (deck < 0.95), 0, 1)
        deck = np.clip((deck - 0.5) * 3.0 + 0.5, 0, 1)
        # paper: white multiplied by the crayon grain (the fill colour multiplies in at runtime)
        paper = np.dstack([grain, grain, grain, deck])
        Image.fromarray((paper * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"card_paper_{i}.png"))
        hat = hatch.copy()
        hat[..., 3] *= deck
        Image.fromarray((hat * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"card_hatch_{i}.png"))
        sh = gaussian_filter(deck, 2.5 * S)
        sh_img = np.dstack([np.full_like(sh, SEPIA[0] / 255), np.full_like(sh, SEPIA[1] / 255),
                            np.full_like(sh, SEPIA[2] / 255), sh * 0.55])
        Image.fromarray((sh_img * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"card_shadow_{i}.png"))
        # ghost contour: ring between dilate 6 and dilate 4.4, displaced by noise (scale 11), gated
        solid = deck > 0.5
        d1 = binary_dilation(solid, iterations=6 * S)
        d2 = binary_dilation(solid, iterations=int(4.4 * S))
        ring = (d1 & ~d2).astype(np.float32)
        for b in range(3):
            rb = np.random.default_rng(101 + i * 13 + b * 5)
            rd = displace(ring, rb, 8.0 * S, 5.5 * S)
            gate = smooth_noise(rb, ring.shape, 18.0 * S) > -0.15
            a = np.clip(rd * 1.6, 0, 1) * gate * 0.7
            a = gaussian_filter(a, 0.6)
            img = np.dstack([np.full_like(a, SIENNA[0] / 255), np.full_like(a, SIENNA[1] / 255),
                             np.full_like(a, SIENNA[2] / 255), a])
            Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"card_halo_{i}_{b}.png"))
    top_cards(grain, hatch)
    print("ok", OUT)


def ghost_frames(alpha, name, seed, frames=3):
    """The sienna off-register contour around any alpha shape, as boil frames."""
    solid = alpha > 0.5
    ring = (binary_dilation(solid, iterations=6 * S) & ~binary_dilation(solid, iterations=int(4.4 * S))).astype(np.float32)
    for b in range(frames):
        rb = np.random.default_rng(seed + b * 5)
        rd = displace(ring, rb, 8.0 * S, 5.5 * S)
        gate = smooth_noise(rb, ring.shape, 18.0 * S) > -0.15
        a = gaussian_filter(np.clip(rd * 1.6, 0, 1) * gate * 0.7, 0.6)
        img = np.dstack([np.full_like(a, SIENNA[0] / 255), np.full_like(a, SIENNA[1] / 255),
                         np.full_like(a, SIENNA[2] / 255), a])
        Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"{name}_halo_{b}.png"))


def shadow_of(alpha, name, strength=0.42):
    sh = gaussian_filter(alpha, 1.0 * S)
    img = np.dstack([np.full_like(sh, 70 / 255), np.full_like(sh, 22 / 255), np.full_like(sh, 40 / 255), sh * strength])
    Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"{name}_shadow.png"))


def paper_card(name, w, h, seed, grain, hatch=None, hatch_mask=None, halo=True, circle=False):
    """A deckled crayon card w x h game px (baked at 2x inside a PAD margin)."""
    W, H = w * S + 2 * PAD, h * S + 2 * PAD
    rng = np.random.default_rng(seed)
    rect = np.zeros((H, W), np.float32)
    rect[PAD:PAD + h * S, PAD:PAD + w * S] = 1.0
    if circle:
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        rect = ((xx - W / 2) ** 2 + (yy - H / 2) ** 2 <= (w * S / 2) ** 2).astype(np.float32)
    deck = displace(rect, rng, 4.0 * S, 3.5 * S)
    deck = np.clip((deck - 0.5) * 3.0 + 0.5, 0, 1)
    g = np.asarray(Image.fromarray((grain * 255).astype(np.uint8)).resize((max(W, H), max(W, H))))[:H, :W] / 255.0 \
        if grain.shape[0] < max(W, H) else grain[:H, :W]
    Image.fromarray((np.dstack([g, g, g, deck]) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"{name}_paper.png"))
    if hatch is not None:
        ht = tile(Image.fromarray((hatch * 255).astype(np.uint8), "RGBA"), max(W, H))[:H, :W].astype(np.float32) / 255.0
        m = deck if hatch_mask is None else deck * hatch_mask(W, H)
        ht[..., 3] *= m
        Image.fromarray((ht * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"{name}_hatch.png"))
    shadow_of(deck, name)
    if halo:
        ghost_frames(deck, name, seed + 50)


def top_cards(grain, hatch):
    big_grain = tile(Image.open(os.path.join(STUDY, "crayon.png")).convert("L"), 600).astype(np.float32) / 255.0

    def diag(W, H):   # linear-gradient(135deg, transparent 55%, #000): hatch only toward the bottom-right corner
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        t = (xx / W + yy / H) * 0.5
        return np.clip((t - 0.55) / 0.45, 0, 1) * 0.7

    paper_card("score_front", 204, 90, 401, big_grain, hatch, diag)
    paper_card("score_back", 204, 90, 411, big_grain, halo=False)
    paper_card("phase_front", 172, 90, 421, big_grain)
    paper_card("phase_back", 172, 90, 431, big_grain, halo=False)
    paper_card("pause", 46, 46, 441, big_grain, halo=False)
    paper_card("apep", 68, 68, 451, big_grain)
    paper_card("mummy", 68, 68, 461, big_grain)
    paper_card("stamp", 58, 58, 471, big_grain, circle=True)
    # tight hatch for the phase bar, at the study's display density (256 px texture shown at 128)
    Image.open(os.path.join(STUDY, "hatch_a_tight.png")).convert("RGBA").resize((128, 128), Image.LANCZOS).save(
        os.path.join(OUT, "hatch_tight.png"))
    # the gods' inset portraits (study img/*_inset.png), 152 game px wide, with their ghost contour
    for god, src in [("ra", "ra_inset"), ("anubis", "anubis_inset"), ("set", "set_inset")]:
        im = Image.open(os.path.join(STUDY, src + ".png")).convert("RGBA")
        w = 152 * S
        h = round(im.height * w / im.width)
        im = im.resize((w, h), Image.LANCZOS)
        canvas = Image.new("RGBA", (w + 2 * PAD, h + 2 * PAD), (0, 0, 0, 0))
        canvas.alpha_composite(im, (PAD, PAD))
        canvas.save(os.path.join(OUT, f"portrait_{god}.png"))
        a = np.asarray(canvas)[..., 3].astype(np.float32) / 255.0
        ghost_frames(a, f"portrait_{god}", 700 + len(god))
        shadow_of(a, f"portrait_{god}")


if __name__ == "__main__":
    main()
