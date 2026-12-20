"""Gold special variation - ALL 6 block symbols (sun, pyramid, scarab, ankh, eye, lotus) rendered in-game as gold
blocks (sp = "gold"), old look (cream/blue glyph on gold, no particles/glint) vs new look (dark bronze engraved glyph
on gold leaf with a bright lip + sparkle particles, star twinkles and a moving glint sweep), plus the normal row.

Builds docs/art-previews/bloco-dourado-todos-os-blocos-2026-12-20 from the Movie Maker recordings
captures/anubis/gold_old.avi (old shader/game code) and captures/anubis/gold_new.avi (new), 450x800, 30 fps, 133
frames; probe tests/probe_gold_blocks.gd (board.types = 6: row 4 = 6 gold blocks, row 5 = the same 6 normal blocks).
Run from the repository root: python tools/art/make_gold_blocks_review.py
"""
import json
import os
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FF = r"C:\Users\zerke\go\bin\ffmpeg.exe"
FP = r"C:\Users\zerke\go\bin\ffprobe.exe"
CAP = os.path.join(ROOT, "captures", "anubis")
RAW = os.path.join(CAP, "gold_raw")
OUT = os.path.join(ROOT, "docs", "art-previews", "bloco-dourado-todos-os-blocos-2026-12-20")
VID = os.path.join(OUT, "videos")
IMG = os.path.join(OUT, "img")
for d in (RAW, VID, IMG):
    os.makedirs(d, exist_ok=True)

START, LAST = 40, 132
FRAME = 58
NAMES = ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
# showcase cell centers on the 450x800 capture (row 4 = 6 gold blocks, row 5 = 6 normal blocks)
GOLD_ROW_Y = 356
NORMAL_ROW_Y = 406
COL_X = [100, 150, 200, 250, 300, 350]
NC = len(NAMES)

for name in ("gold_old", "gold_new"):
    d = os.path.join(RAW, name)
    os.makedirs(d, exist_ok=True)
    have = len([f for f in os.listdir(d) if f.startswith("f") and f.endswith(".png")])
    if have != LAST - START + 1:
        for f in os.listdir(d):
            if f.endswith(".png"):
                os.remove(os.path.join(d, f))
        subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, name + ".avi"),
                        "-vf", "select='between(n\\,%d\\,%d)',scale=450:800:flags=lanczos" % (START, LAST),
                        "-vsync", "0", "-start_number", str(START), os.path.join(d, "f%03d.png")], check=True)


def raw(name, fr):
    return Image.open(os.path.join(RAW, name, "f%03d.png" % fr)).convert("RGB")


old = raw("gold_old", FRAME)
new = raw("gold_new", FRAME)
old.save(os.path.join(OUT, "still_gold_old.jpg"), quality=93)
new.save(os.path.join(OUT, "still_gold_new.jpg"), quality=93)
new.save(os.path.join(OUT, "poster_gold.jpg"), quality=93)
# extra still a few frames later to catch star glints / sparkles in the poster frames
raw("gold_new", 65).save(os.path.join(OUT, "still_gold_new_sparkles.jpg"), quality=93)


def tile(im, cx, cy, crop=25, size=150):
    return im.crop((cx - crop, cy - crop, cx + crop, cy + crop)).resize((size, size), Image.LANCZOS)


for i, n in enumerate(NAMES):
    tile(new, COL_X[i], GOLD_ROW_Y, 25, 250).save(os.path.join(IMG, "gold_%s.jpg" % n), quality=94)
    tile(new, COL_X[i], NORMAL_ROW_Y, 25, 250).save(os.path.join(IMG, "normal_%s.jpg" % n), quality=94)

FONT_B = "C:/Windows/Fonts/arialbd.ttf"
FONT_R = "C:/Windows/Fonts/arial.ttf"


def font(size, bold=True):
    for p in ((FONT_B if bold else FONT_R), FONT_R):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


# 1) old gold vs new gold, 6 symbols, 180 px tiles
tsz, pad, lab, title_h = 180, 8, 20, 24
W = pad + NC * (tsz + pad)
H = pad + title_h + 2 * (lab + tsz + pad)
out = Image.new("RGB", (W, H), (10, 9, 8))
d = ImageDraw.Draw(out)
for r, (label, im, y) in enumerate((
        ("ANTIGO · dourado (glifo creme/azul sobre ouro, sem partículas nem brilho próprio)", old, GOLD_ROW_Y),
        ("NOVO · dourado (glifo em bronze escuro + sparkles, estrelas e brilho deslizante)", new, GOLD_ROW_Y))):
    ry = pad + r * (lab + tsz + pad)
    d.text((pad + 2, ry + 2), label, font=font(12), fill=(255, 232, 150))
    for c in range(NC):
        t = tile(im, COL_X[c], y, 25, tsz)
        x = pad + c * (tsz + pad)
        out.paste(t, (x, ry + lab))
        d.text((x + 3, ry + lab + 2), NAMES[c], font=font(11), fill=(255, 246, 214))
out.save(os.path.join(OUT, "contato_gold_antes_depois.jpg"), quality=92)
print("contato_gold_antes_depois.jpg", out.size)

# 2) complete sheet: old gold / new gold / normal x 6 symbols, 132 px tiles
tsz, pad, lab, title_h = 132, 8, 18, 20
W = pad + NC * (tsz + pad)
H = pad + title_h + 3 * (lab + tsz + pad)
out = Image.new("RGB", (W, H), (10, 9, 8))
d = ImageDraw.Draw(out)
d.text((pad + 2, pad + 2), "TODOS OS 6 BLOCOS · variação dourada (sp = gold) · 450×800, zoom 2.6×", font=font(12), fill=(255, 232, 150))
rows = [("ANTIGO · dourado", old, GOLD_ROW_Y), ("NOVO · dourado", new, GOLD_ROW_Y), ("NORMAL · referência", new, NORMAL_ROW_Y)]
for r, (label, im, y) in enumerate(rows):
    ry = pad + title_h + r * (lab + tsz + pad)
    d.text((pad + 2, ry + 2), label, font=font(11), fill=(255, 232, 150))
    for c in range(NC):
        t = tile(im, COL_X[c], y, 24, tsz)
        x = pad + c * (tsz + pad)
        out.paste(t, (x, ry + lab))
        d.text((x + 3, ry + lab + 2), NAMES[c], font=font(9), fill=(255, 246, 214))
out.save(os.path.join(OUT, "contato_gold_todos.jpg"), quality=92)
print("contato_gold_todos.jpg", out.size)

# 3) motion strip: gold row across frames to show sparkles, star twinkles and the glint sweep
frs = [44, 50, 56, 62, 65, 68, 71, 74, 77, 80, 83, 86, 89, 92, 98, 104]
fw, fh, pad2, lab2 = 250, 94, 6, 16
cols = 4
rows_n = (len(frs) + cols - 1) // cols
mout = Image.new("RGB", (pad2 + cols * (fw + pad2), pad2 + rows_n * (fh + lab2 + pad2)), (10, 9, 8))
md = ImageDraw.Draw(mout)
for i, fr in enumerate(frs):
    im = raw("gold_new", fr).crop((62, 330, 388, 452)).resize((fw, fh), Image.LANCZOS)
    x = pad2 + (i % cols) * (fw + pad2)
    y = pad2 + (i // cols) * (fh + lab2 + pad2)
    md.text((x + 3, y + 1), "NOVO · f%d" % fr, font=font(11), fill=(255, 232, 150))
    mout.paste(im, (x, y + lab2))
mout.save(os.path.join(OUT, "contato_gold_sparkles.jpg"), quality=92)
print("contato_gold_sparkles.jpg", mout.size)

# video: new showcase trimmed to the settled showcase (3.1 s)
mp4 = os.path.join(VID, "bloco_dourado_todos.mp4")
subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, "gold_new.avi"),
                "-vf", "trim=start_frame=%d,setpts=PTS-STARTPTS" % START, "-frames:v", str(LAST - START + 1),
                "-an", "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", mp4], check=True)
probe = subprocess.run([FP, "-v", "error", "-select_streams", "v:0", "-show_entries",
                        "stream=width,height,nb_frames,duration", "-of", "csv=p=0", mp4], capture_output=True, text=True).stdout.strip()
print("video", probe)

metricas = {
    "date": "2026-12-20",
    "theme": "Bloco dourado (sp = gold): glifo em bronze escuro bem visível + sparkles/estrelas/brilho deslizante + TODOS os 6 blocos na variação dourada (sol, pirâmide, escaravelho, ankh, olho, lótus)",
    "request": "creator: 'corrige o visual do bloco dourado então, o ankh deve estar notavelmente visivel nele' + 'me dê todos blocos com essa variação dourada, eu tbm tenho que ver se precisam de correção também' + 'eles n tem nenhum efeito de particulas de sparkles nem de brilho?' + 'e quanto a aquele bloco branco e azul cade a variação dourada dele?' (bloco branco e azul = lótus, símbolo 5, que entra no tabuleiro a partir da fase III: board.types = 6)",
    "shader_change": {
        "file": "prototypes/egistone/stone_common.gdshaderinc",
        "glyph_and_gold_leaf": "if (gilded > 0.0): leaf = base * 0.24 + gold * vec3(0.95, 0.72, 0.32) * (0.66 + fx.g * 0.34); base = mix(base, leaf, gf * fx.g); base = mix(base, vec3(0.050, 0.022, 0.009), gf * glyph); base += gold * vec3(1.0, 0.90, 0.62) * gf * clamp(glyph * (1 - glyph) * 4, 0, 1) * 0.55",
        "glint_sweep": "in if (shine > 0.0): e += vec3(1.0, 0.88, 0.56) * band * gilded * (0.25 + 0.48 * fx.g) — the same diagonal band used by the coin block now also sweeps the gold leaf and its glyph as a warm glint",
        "effect": "painted face = rich gold leaf; carved glyph = dark bronze ink with a thin bright gold lip; plus a moving glint band. Applies to every sp = gold block (all 6 symbols), including Ankh-returned gold blocks, relic-spawned gold blocks and Ra's gilded bonus",
    },
    "code_gold_particles": {
        "file": "scripts/game_3d.gd (_pose_piece)",
        "sparkles": "elif b.sp == \"gold\": emits _spark gold motes drifting up off the face at ~3.2/s (life 0.5-0.9 s, growth 0.45) and a star twinkle via coin_fx.coin_twinkle(pos + random offset, false) every 0.62 s (-0.14..+0.32 s random) = additive 4-point star glint + specks",
        "glint_drive": "for b.sp == \"gold\": _ip(mi, \"shine\", gk + 0.001 if gk < 1.0 else 0.0) with gk = fmod(time + P.phase * 0.47, 2.4) / 0.52 — a glint sweeps the gold leaf every 2.4 s, staggered per block",
        "gif_check": "the old look had neither particles nor glint: gold blocks were just the shader tint (2D fallback had 3 little orbiting dots; 3D had nothing)",
    },
    "recording": {
        "probe": "tests/probe_gold_blocks.gd (board.types = 6)",
        "layout": "row 4 (top visible row) = 6 GOLD blocks: sun, pyramid, scarab, ankh, eye, lotus; row 5 = the same 6 symbols as NORMAL blocks; rows 6..11 = background (c + 2*(r-6) + 1) % 6; rise_speed 0; no matches (find_matches = 0)",
        "old": "captures/anubis/gold_old.avi (old gilded formula only: cream/blue glyph on gold, no particles, no glint; 133 frames)",
        "new": "captures/anubis/gold_new.avi (new dark bronze glyph + sparkles + star twinkles + glint sweep; 133 frames)",
        "video": {"file": "videos/bloco_dourado_todos.mp4", "ffprobe": probe, "trim": "start_frame=40 -> frames 40..132 (93 frames, 3.1 s) showing the settled showcase with sparkles/glint"},
        "frame_used_for_stills": FRAME,
    },
    "files": {
        "sheets": ["contato_gold_antes_depois.jpg (old gold vs new gold, 6 symbols, 180 px tiles)", "contato_gold_todos.jpg (old gold / new gold / normal, 3 rows x 6 symbols)", "contato_gold_sparkles.jpg (16 frames of the gold row showing sparkles, stars and the glint sweep)"],
        "stills": ["still_gold_new.jpg", "still_gold_new_sparkles.jpg", "still_gold_old.jpg", "poster_gold.jpg"],
        "closeups": ["img/gold_%s.jpg" % n for n in NAMES] + ["img/normal_%s.jpg" % n for n in NAMES],
    },
    "tests": {"test_ankh_audio": "67 ok", "test_anubis_run": "56 ok", "test_anubis_spells": "109 ok"},
    "notes": ["The FX bug fix from the previous round stays: _ankh_fx_apply_visual applies gilded/wild/seal/sand/coin state from the swap on; HUD B Lv.3 video re-recorded with this gold look + sparkles.",
              "Nothing committed by this session."],
}
with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
    json.dump(metricas, f, ensure_ascii=False, indent=2)
print("saved", OUT)
print(sorted(os.listdir(OUT)))
