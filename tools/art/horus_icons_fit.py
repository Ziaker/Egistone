"""Standardizes Horus's HUD B portrait, 5 reaction portraits, and Gods-row head icons
to match the exact framing, square-backdrop width, bottom alignment, and halo margins
of Ra, Anubis, and Set, with clean alpha cutouts and subtle bust zoom via torn bottom crop.

Sources (high-res 864x1152):
  docs/art-previews/horus-correcoes-2026-12-23/corrigidas/
    vantagem-v6.png, perigo.png, vitoria-opcao-1.jpg, derrota-v2.png, magia-v7.jpg

Outputs:
  assets/ui/hud_b/portrait_horus.png (+ _halo_0..2, _shadow)        368x454
  assets/ui/hud_b/reactions/horus_<r>.png (+ _halo_0..2, _shadow)   368x490
  assets/ui/nilo/head_horus.webp                                    340x442 RGB (white paper)
  assets/ui/nilo/night/head_horus.webp                              340x442 RGBA (clean cutout)

Run: python tools/art/horus_icons_fit.py
"""
import os
import shutil
import sys
import tempfile
import time

import numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation, binary_erosion, gaussian_filter, label

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hud_b_cards as cards

ROOT = cards.ROOT
SRC_DIR = os.path.join(ROOT, "docs", "art-previews", "horus-correcoes-2026-12-23", "corrigidas")
NILO_DIR = os.path.join(ROOT, "assets", "ui", "nilo")
NIGHT_DIR = os.path.join(NILO_DIR, "night")


def clean_rgba_png(path: str) -> Image.Image:
    """Keep the real RGBA alpha channel, drop faint matte fog/specks, and decontaminate white edges."""
    im = Image.open(path).convert("RGBA")
    arr = np.asarray(im, np.float32)
    rgb = arr[..., :3]
    a = arr[..., 3] / 255.0

    # Suppress very faint gray/white matte fog outside the main ink silhouette
    a = np.where(a < 0.08, 0.0, a)
    # Remove tiny disconnected specks
    lab, _ = label(a > 0.15)
    sizes = np.bincount(lab.ravel())
    sizes[0] = 0
    keep = sizes[lab] > 400
    keep = binary_dilation(keep, iterations=3)
    a = np.where(keep, a, 0.0)

    # Suppress bright white rim pixels left by anti-aliasing on white paper
    sat = rgb.max(axis=2) - rgb.min(axis=2)
    lum = rgb.min(axis=2)
    edge = (a > 0.0) & (a < 0.96)
    white_edge = edge & (lum > 205) & (sat < 28)
    a = np.where(white_edge, a * np.clip((250.0 - lum) / 45.0, 0.0, 1.0), a)

    # Decontaminate semi-transparent border pixels assumed composited over white
    decont = (rgb - 255.0 * (1.0 - a[..., None])) / np.maximum(a[..., None], 0.18)
    rgb_out = np.where(edge[..., None], np.clip(decont, 0, 255), rgb)
    a_out = np.clip(gaussian_filter(a, 0.45), 0.0, 1.0)
    a_out = np.where(a < 0.02, 0.0, a_out)
    out = np.dstack([np.clip(rgb_out, 0, 255), a_out * 255.0]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def clean_jpg(path: str, remove_spiral_pockets: bool = False) -> Image.Image:
    """Cut white paper background cleanly from RGB JPG, including enclosed pockets above the coral square."""
    im = Image.open(path).convert("RGB")
    rgb = np.asarray(im, np.float32)
    lum_min = rgb.min(axis=2)
    sat = rgb.max(axis=2) - lum_min

    # White / near-white paper (handles warm off-white JPEG grain)
    paper = (lum_min > 228) & (sat < 22)
    lab, _ = label(paper)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))

    # Find top of the coral backdrop square to catch white pockets enclosed by crown/spiral/strings
    coral = (rgb[..., 0] > 200) & (rgb[..., 0] - rgb[..., 2] > 75) & (rgb[..., 0] - rgb[..., 1] > 45)
    coral_rows = coral.mean(axis=1) > 0.35
    top_sq = int(np.argmax(coral_rows)) if coral_rows.any() else int(rgb.shape[0] * 0.25)

    whole = np.bincount(lab.ravel())
    above = np.bincount(lab[:top_sq].ravel(), minlength=lab.max() + 1)
    # Any paper region mostly above the coral square (like inside the spiral loop) goes away
    min_pocket = 18 if remove_spiral_pockets else 60
    shut = np.flatnonzero((above > 0.65 * whole) & (whole > min_pocket))
    gone = np.union1d(edge, shut)

    if remove_spiral_pockets:
        # Also remove pale neutral pockets sitting right next to the red spiral wire above the crown
        pale_near_top = (lum_min > 208) & (sat < 34)
        p_lab, _ = label(pale_near_top)
        p_whole = np.bincount(p_lab.ravel())
        p_above = np.bincount(p_lab[:int(top_sq * 0.92)].ravel(), minlength=p_lab.max() + 1)
        p_edge = np.unique(np.concatenate([p_lab[0], p_lab[:, 0], p_lab[:, -1]]))
        p_shut = np.flatnonzero((p_above > 0.80 * p_whole) & (p_whole > 12))
        p_gone = np.union1d(p_edge, p_shut)
        paper_mask = np.isin(lab, gone[gone > 0]) | np.isin(p_lab, p_gone[p_gone > 0])
    else:
        paper_mask = np.isin(lab, gone[gone > 0])

    ink = ~paper_mask
    # Remove disconnected paper grain crumbs
    il, _ = label(ink)
    isizes = np.bincount(il.ravel())
    isizes[0] = 0
    ink = isizes[il] > 5000

    # Soft eroded edge + white decontamination for anti-aliased fringe
    eroded = binary_erosion(ink, iterations=1)
    # Keep a slightly firmer edge right around the thin spiral wire near top
    top_band = np.zeros_like(ink)
    top_band[:top_sq, :] = True
    base_mask = np.where(top_band, ink, eroded)
    a = gaussian_filter(base_mask.astype(np.float32), 0.75)

    # Extra clean-up on semi-transparent pale paper wisps (especially around vitoria's spiral)
    wisp_band = top_band if remove_spiral_pockets else np.zeros_like(ink)
    wisp = wisp_band & (lum_min > 195) & (sat < 38)
    a = np.where(wisp, 0.0, a)
    # Also suppress pale fringe outside the solid interior
    near_out = binary_dilation(paper_mask, iterations=2) & ~paper_mask
    pale_fringe = near_out & (lum_min > 205) & (sat < 30)
    a = np.where(pale_fringe, a * np.clip((242.0 - lum_min) / 37.0, 0.0, 1.0), a)

    # Re-filter tiny floating debris left after wisp removal
    il2, _ = label(a > 0.2)
    is2 = np.bincount(il2.ravel())
    is2[0] = 0
    keep2 = binary_dilation(is2[il2] > 1500, iterations=2)
    a = np.where(keep2, a, 0.0)

    # Decontaminate white border
    edge_px = (a > 0.02) & (a < 0.98)
    decont = (rgb - 255.0 * (1.0 - a[..., None])) / np.maximum(a[..., None], 0.22)
    rgb_out = np.where(edge_px[..., None], np.clip(decont, 0, 255), rgb)
    out = np.dstack([np.clip(rgb_out, 0, 255), np.clip(a * 255.0, 0, 255)]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def crop_bottom_torn(im: Image.Image, keep_bot_y: int) -> Image.Image:
    """Trim excess bottom cloak above `keep_bot_y` using the image's own organic torn bottom profile."""
    arr = np.asarray(im, np.float32)
    h, w = arr.shape[:2]
    if keep_bot_y >= h - 10:
        return im
    a = arr[..., 3] / 255.0
    # Sample the original bottom torn edge offset across x
    orig_edge = np.full(w, float(h), np.float32)
    ys = np.arange(h)
    for x in range(w):
        col = np.where(a[:, x] > 0.5)[0]
        if len(col) > 0:
            orig_edge[x] = float(col[-1])
    valid = orig_edge < h
    if not valid.any():
        return im
    med = float(np.median(orig_edge[valid]))
    # Keep organic wiggle clamped gently so it looks hand-painted like the original edge
    wiggle = np.clip(orig_edge - med, -8.0, 8.0)
    # Also blend in subtle smooth hand-tear variation for any x outside original bottom
    rng = np.random.default_rng(keep_bot_y + w)
    tear = gaussian_filter(rng.standard_normal(w), 14.0)
    tear = tear / (np.abs(tear).max() + 1e-6) * 4.5
    fine = gaussian_filter(rng.standard_normal(w), 2.2)
    fine = fine / (np.abs(fine).max() + 1e-6) * 2.2
    cut_profile = keep_bot_y + np.where(valid, wiggle * 0.75 + tear * 0.4 + fine, tear + fine)

    yy = np.arange(h)[:, None]
    new_mask = np.clip((cut_profile[None, :] - yy) / 1.8, 0.0, 1.0)
    arr[..., 3] = np.minimum(arr[..., 3], new_mask * 255.0)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def measure_rgba(im: Image.Image) -> dict:
    arr = np.asarray(im)
    a = arr[..., 3] > 20
    ys, xs = np.where(a)
    rows = []
    for y in range(im.height):
        rx = np.where(a[y])[0]
        if len(rx) > 0:
            rows.append((y, int(rx[0]), int(rx[-1]), int(rx[-1] - rx[0] + 1)))
    maxw = max(r[3] for r in rows)
    sq = [r for r in rows if r[3] >= maxw * 0.88]
    return {
        "x0": int(xs.min()), "x1": int(xs.max()), "y0": int(ys.min()), "y1": int(ys.max()),
        "sq_x0": int(np.median([r[1] for r in sq])), "sq_x1": int(np.median([r[2] for r in sq])),
        "sq_y0": sq[0][0], "sq_y1": sq[-1][0],
        "sq_w": int(np.median([r[3] for r in sq])), "sq_h": sq[-1][0] - sq[0][0] + 1,
    }


def place_in_canvas(im: Image.Image, canvas_size: tuple, target_sq_w: float, target_sq_bot: float,
                    min_top: float = 24.0, min_side: float = 24.0) -> tuple[Image.Image, dict]:
    """Scale `im` with premultiplied alpha so its coral square matches target width & bottom,
    respecting safe top/side margins for HUD B ghost halos."""
    cw, ch = canvas_size
    m = measure_rgba(im)
    # Trim source strictly to nonzero alpha bbox (with 4px pad) for crisp resampling
    sx0 = max(0, m["x0"] - 4)
    sy0 = max(0, m["y0"] - 4)
    sx1 = min(im.width, m["x1"] + 5)
    sy1 = min(im.height, m["y1"] + 5)
    crop = im.crop((sx0, sy0, sx1, sy1))
    cm = measure_rgba(crop)

    # Ideal scale from square width
    scale = target_sq_w / float(cm["sq_w"])
    # Cap scale so top fits above min_top when square bottom lands at target_sq_bot
    h_above_bot = float(cm["sq_y1"] - cm["y0"] + 1)
    if h_above_bot * scale > (target_sq_bot - min_top):
        scale = (target_sq_bot - min_top) / h_above_bot
    # Cap scale so total width keeps side halo margins
    tot_w = float(cm["x1"] - cm["x0"] + 1)
    if tot_w * scale > (cw - 2.0 * min_side):
        scale = (cw - 2.0 * min_side) / tot_w

    nw = max(1, round(crop.width * scale))
    nh = max(1, round(crop.height * scale))

    # Premultiplied resize prevents white fringe
    arr = np.asarray(crop, np.float32)
    af = arr[..., 3:4] / 255.0
    pre = np.dstack([arr[..., :3] * af, arr[..., 3:4]])
    rs = np.dstack([np.asarray(Image.fromarray(pre[..., k]).resize((nw, nh), Image.LANCZOS)) for k in range(4)])
    al = np.clip(rs[..., 3], 0.0, 255.0)
    out_rgb = np.clip(rs[..., :3] / np.maximum(al[..., None] / 255.0, 1e-3), 0.0, 255.0)
    scaled = Image.fromarray(np.dstack([out_rgb, al]).astype(np.uint8), "RGBA")

    # Center horizontally on the coral square (not asymmetric spiral)
    sq_cx_scaled = (cm["sq_x0"] + cm["sq_x1"]) * 0.5 * scale
    sq_bot_scaled = cm["sq_y1"] * scale
    px = round(cw * 0.5 - sq_cx_scaled)
    py = round(target_sq_bot - sq_bot_scaled)
    # Clamp safely inside canvas keeping halo room
    sm = measure_rgba(scaled)
    if px + sm["x0"] < 14:
        px = 14 - sm["x0"]
    if px + sm["x1"] > cw - 15:
        px = (cw - 15) - sm["x1"]
    if py + sm["y0"] < 18:
        py = 18 - sm["y0"]
    if py + sm["y1"] > ch - 18:
        py = (ch - 18) - sm["y1"]

    page = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    page.paste(scaled, (px, py), scaled)
    return page, measure_rgba(page)


def _copy_retry(src: str, dst: str, tries: int = 4) -> None:
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    for i in range(tries):
        try:
            with open(src, "rb") as f:
                data = f.read()
            with open(dst, "wb") as f:
                f.write(data)
            return
        except OSError:
            if i == tries - 1:
                raise
            time.sleep(0.4)


def save_hud_portrait(im: Image.Image, rel_name: str, seed: int) -> None:
    tmp_dir = os.path.join(tempfile.gettempdir(), "horus_icons_out")
    old_out = cards.OUT
    os.makedirs(os.path.join(tmp_dir, os.path.dirname(rel_name)), exist_ok=True)
    cards.OUT = tmp_dir
    try:
        tmp_main = os.path.normpath(os.path.join(tmp_dir, rel_name + ".png"))
        im.save(tmp_main)
        a = np.asarray(im)[..., 3].astype(np.float32) / 255.0
        cards.ghost_frames(a, rel_name, seed)
        cards.shadow_of(a, rel_name)
    finally:
        cards.OUT = old_out
    names = [rel_name + ".png", rel_name + "_shadow.png"] + [f"{rel_name}_halo_{b}.png" for b in range(3)]
    for nm in names:
        _copy_retry(os.path.normpath(os.path.join(tmp_dir, nm)), os.path.normpath(os.path.join(old_out, nm)))


def main():
    # Clean sources once
    vantagem_raw = clean_rgba_png(os.path.join(SRC_DIR, "vantagem-v6.png"))
    perigo_raw = clean_rgba_png(os.path.join(SRC_DIR, "perigo.png"))
    vitoria_raw = clean_jpg(os.path.join(SRC_DIR, "vitoria-opcao-1.jpg"), remove_spiral_pockets=True)
    derrota_raw = clean_rgba_png(os.path.join(SRC_DIR, "derrota-v2.png"))
    magia_raw = clean_jpg(os.path.join(SRC_DIR, "magia-v7.jpg"), remove_spiral_pockets=False)

    # Organic bottom crops (gives subtle zoom inside the square without cutting faces, hands, spiral, or puppet!)
    vantagem_zoom = crop_bottom_torn(vantagem_raw, 1006)   # ~10% off bottom cloak; keeps puppet + pointing hand + beak finger intact
    perigo_zoom = crop_bottom_torn(perigo_raw, 995)        # ~11% off bottom cloak; puppet foot sits higher (~y=855)
    vitoria_zoom = crop_bottom_torn(vitoria_raw, 1020)     # ~9% off bottom cloak; keeps whole hand and puppet intact
    derrota_zoom = derrota_raw                             # do NOT crop hands/head on the floor
    magia_zoom = magia_raw                                 # do NOT crop flying puppet/robe

    # 1. HUD B main portrait (matches portrait_ra.png: 368x454, sq_w~298, sq_bot~413)
    p_base, m_base = place_in_canvas(vantagem_zoom, (368, 454), target_sq_w=298, target_sq_bot=412, min_top=24, min_side=24)
    save_hud_portrait(p_base, "portrait_horus", 714)
    print(f"portrait_horus.png      368x454  {m_base}")

    # 2. Gods-row head icon (matches head_ra/anubis/set/sobek: 340x442, sq_w~302, sq_y~115..409)
    tmp_head = os.path.join(tempfile.gettempdir(), "horus_icons_out")
    os.makedirs(tmp_head, exist_ok=True)
    h_night, m_head = place_in_canvas(vantagem_zoom, (340, 442), target_sq_w=302, target_sq_bot=409, min_top=20, min_side=12)
    h_night_tmp = os.path.join(tmp_head, "night_head_horus.webp")
    h_night.save(h_night_tmp, quality=92, alpha_quality=100, method=6)
    _copy_retry(h_night_tmp, os.path.join(NIGHT_DIR, "head_horus.webp"))
    h_day = Image.alpha_composite(Image.new("RGBA", (340, 442), (254, 254, 254, 255)), h_night).convert("RGB")
    h_day_tmp = os.path.join(tmp_head, "head_horus.webp")
    h_day.save(h_day_tmp, format="WEBP", quality=94)
    _copy_retry(h_day_tmp, os.path.join(NILO_DIR, "head_horus.webp"))
    print(f"head_horus.webp         340x442  {m_head}")

    # 3. Five HUD B reactions (368x490; matches poster.gd SRC=368x491 FOOT=445 and anubis_vantagem sq_y=139..444)
    specs = [
        ("vantagem", vantagem_zoom, 304, 445, 724),
        ("perigo",   perigo_zoom,   304, 445, 722),
        ("vitoria",  vitoria_zoom,  304, 445, 723),
        ("derrota",  derrota_zoom,  304, 445, 721),
        ("magia",    magia_zoom,    304, 445, 719),
    ]
    for r, src, tw, bot, seed in specs:
        im, mr = place_in_canvas(src, (368, 490), target_sq_w=tw, target_sq_bot=bot, min_top=24, min_side=24)
        save_hud_portrait(im, f"reactions/horus_{r}", seed)
        print(f"horus_{r:8s}.png      368x490  {mr}")


if __name__ == "__main__":
    main()
