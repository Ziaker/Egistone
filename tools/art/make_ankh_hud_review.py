"""Ankh do Retorno - Option B "Estandarte de Faiência" FINAL (approved, default): purple palette (Anubis portrait
purple a bit darker), full offer with 5 choices + specials (Lv.3) and the 3-choice Lv.1 version.

Builds docs/art-previews/anubis-ankh-hud-b-completo-2026-12-20 from the Movie Maker recordings
captures/anubis/ankh_hud_{b3,b5,0}.avi (450x800, 30 fps):
  - ankh_hud_b3.avi: default HUD, 3 choices (Lv.1) - 213 frames
  - ankh_hud_b5.avi: default HUD, 5 choices + specials wild / mummy / gold (Lv.3) - 209 frames
  - ankh_hud_0.avi: previous HUD reference - 204 frames
  - trimmed mp4s start at frame 40; posters, full stills, zooms, contact sheets, metricas.json
Run from the repository root: python tools/art/make_ankh_hud_review.py
"""
import json
import os
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FF = r"C:\Users\zerke\go\bin\ffmpeg.exe"
FP = r"C:\Users\zerke\go\bin\ffprobe.exe"
CAP = os.path.join(ROOT, "captures", "anubis")
RAW = os.path.join(CAP, "ahud3_raw")
OUT = os.path.join(ROOT, "docs", "art-previews", "anubis-ankh-hud-b-completo-2026-12-20")
VID = os.path.join(OUT, "videos")
IMG = os.path.join(OUT, "img")
for d in (RAW, VID, IMG):
    os.makedirs(d, exist_ok=True)

START, F0 = 40, 35
SRC = {
    "b3": {"avi": "ankh_hud_b3.avi", "last": 212, "video": "opcao_b_3_escolhas_lv1.mp4"},
    "b5": {"avi": "ankh_hud_b5.avi", "last": 208, "video": "opcao_b_5_escolhas_especiais_lv3_v4.mp4"},
    "ref": {"avi": "ankh_hud_0.avi", "last": 203, "video": "ref_hud_anterior.mp4"},
}

B3 = {"choose": 118, "warn": 146, "place": 172, "fx": 187, "rest": 205}
B5 = {"choose": 124, "warn": 146, "place": 172, "fx": 183, "rest": 203,
      "entrada": [80, 84, 88, 92], "place_seq": [150, 155, 160, 172],
      "hover": [(101, "hover 1º chip"), (110, "hover 2º chip"), (119, "hover 3º chip"),
                (128, "hover 4º chip"), (137, "hover 5º chip"), (146, "aviso + hover 5º")],
      "flow": [(101, "hover 1º · 5 placas caindo"), (119, "hover 3º chip"), (146, "aviso + hover 5º"),
               (166, "colocação"), (183, "Virada do Ankh"), (203, "repouso")]}
REF = {"choose": 110, "warn": 146, "place": 158}

FONT_B = "C:/Windows/Fonts/arialbd.ttf"
FONT_R = "C:/Windows/Fonts/arial.ttf"


def font(size, bold=True):
    for p in ((FONT_B if bold else FONT_R), FONT_R):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


# ---- extract raw frames (450x800) from every AVI ----
for key, info in SRC.items():
    d = os.path.join(RAW, key)
    os.makedirs(d, exist_ok=True)
    have = len([f for f in os.listdir(d) if f.startswith("f") and f.endswith(".png")])
    if have != info["last"] - F0 + 1:
        for f in os.listdir(d):
            if f.endswith(".png"):
                os.remove(os.path.join(d, f))
        subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, info["avi"]),
                        "-vf", "select='between(n\\,%d\\,%d)',scale=450:800:flags=lanczos" % (F0, info["last"]),
                        "-vsync", "0", "-start_number", str(F0), os.path.join(d, "f%03d.png")], check=True)


def raw(key, fr):
    return Image.open(os.path.join(RAW, key, "f%03d.png" % fr)).convert("RGB")


# ---- videos ----
meta = {}
for key, info in SRC.items():
    mp4 = os.path.join(VID, info["video"])
    nfr = info["last"] - START + 1
    subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, info["avi"]),
                    "-vf", "trim=start_frame=%d,setpts=PTS-STARTPTS" % START, "-frames:v", str(nfr),
                    "-an", "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p",
                    "-movflags", "+faststart", mp4], check=True)
    probe = subprocess.run([FP, "-v", "error", "-select_streams", "v:0", "-show_entries",
                            "stream=width,height,nb_frames,duration", "-of", "csv=p=0", mp4],
                           capture_output=True, text=True).stdout.strip()
    meta[key] = {"video": "videos/%s" % info["video"], "source": "captures/anubis/%s" % info["avi"], "ffprobe": probe}
    print("video", key, probe)

# ---- posters + full stills ----
raw("b3", B3["choose"]).save(os.path.join(OUT, "poster_b3.jpg"), quality=93)
raw("b5", B5["choose"]).save(os.path.join(OUT, "poster_b5.jpg"), quality=93)
raw("ref", REF["choose"]).save(os.path.join(OUT, "poster_ref.jpg"), quality=93)
for key, frs in (("b3", B3), ("b5", B5)):
    raw(key, frs["choose"]).save(os.path.join(IMG, "%s_1_escolha.jpg" % key), quality=93)
    raw(key, frs["warn"]).save(os.path.join(IMG, "%s_2_aviso.jpg" % key), quality=93)
    raw(key, frs["place"]).save(os.path.join(IMG, "%s_3_colocacao.jpg" % key), quality=93)
    raw(key, frs["fx"]).save(os.path.join(IMG, "%s_4_transformacao.jpg" % key), quality=93)
    raw(key, frs["rest"]).save(os.path.join(IMG, "%s_5_repouso.jpg" % key), quality=93)
raw("b5", 101).save(os.path.join(IMG, "b5_0_hover1.jpg"), quality=93)
raw("ref", REF["choose"]).save(os.path.join(IMG, "ref_1_escolha.jpg"), quality=93)
raw("ref", REF["warn"]).save(os.path.join(IMG, "ref_2_aviso.jpg"), quality=93)
raw("ref", REF["place"]).save(os.path.join(IMG, "ref_3_colocacao.jpg"), quality=93)

CROP = (48, 120, 402, 252)   # 354x132 at 450x800 (design 77..643 x 192..403)


def zoom(key, fr, scale=2.0, crop=CROP):
    c = raw(key, fr).crop(crop)
    return c.resize((int(round(c.size[0] * scale)), int(round(c.size[1] * scale))), Image.LANCZOS)


for key, frs in (("b3", B3), ("b5", B5)):
    zoom(key, frs["choose"], 2.0).save(os.path.join(IMG, "zoom_%s_escolha.jpg" % key), quality=93)
    zoom(key, frs["warn"], 2.0).save(os.path.join(IMG, "zoom_%s_aviso.jpg" % key), quality=93)
    zoom(key, frs["place"], 2.0).save(os.path.join(IMG, "zoom_%s_colocacao.jpg" % key), quality=93)
# big close-up of the 5 plaques (badges of the 3 special plaques readable)
zoom("b5", 124, 3.0, (104, 178, 348, 242)).save(os.path.join(IMG, "zoom_b5_especiais.jpg"), quality=94)


def grid_sheet(tiles, cols, name, tile_w=None, crop=CROP, raw_tiles=False, label_font=13, pad=8, lab=20, quality=91):
    """tiles: list of (key, fr, label)"""
    if raw_tiles:
        cw, ch = 450, 800
        crop = (0, 0, 450, 800)
    else:
        cw, ch = crop[2] - crop[0], crop[3] - crop[1]
    tw = tile_w
    th = int(round(tw * ch / cw))
    rows = (len(tiles) + cols - 1) // cols
    out = Image.new("RGB", (pad + cols * (tw + pad), pad + rows * (th + lab + pad)), (10, 9, 8))
    d = ImageDraw.Draw(out)
    for i, (key, fr, label) in enumerate(tiles):
        tile = raw(key, fr).crop(crop).resize((tw, th), Image.LANCZOS)
        x = pad + (i % cols) * (tw + pad)
        y = pad + (i // cols) * (th + lab + pad)
        d.text((x + 3, y + 2), label, font=font(label_font), fill=(255, 232, 150))
        out.paste(tile, (x, y + lab))
    out.save(os.path.join(OUT, name), quality=quality)
    print(name, out.size)


# 1) close-ups of both offer sizes x 3 states
grid_sheet([
    ("b3", B3["choose"], "B · 3 escolhas (Lv.1) · escolha (f118)"),
    ("b3", B3["warn"], "B · 3 escolhas (Lv.1) · aviso (f146)"),
    ("b3", B3["place"], "B · 3 escolhas (Lv.1) · colocação (f172)"),
    ("b5", B5["choose"], "B · 5 escolhas + especiais (Lv.3) · escolha (f124)"),
    ("b5", B5["warn"], "B · 5 escolhas + especiais (Lv.3) · aviso + hover no 5º (f146)"),
    ("b5", B5["place"], "B · 5 escolhas + especiais (Lv.3) · colocação (f172)"),
], 3, "contato_hud.jpg", tile_w=470)

# 2) hover sequence across all 5 plaques + warning
grid_sheet([("b5", fr, "5 escolhas · %s (f%d)" % (lab, fr)) for fr, lab in B5["hover"]],
           3, "contato_b5_hover.jpg", tile_w=440, label_font=12)

# 3) entrance strip
grid_sheet([("b5", fr, "abertura · f%d" % fr) for fr in B5["entrada"]],
           4, "contato_b5_entrada.jpg", tile_w=322, label_font=12)

# 4) place strip
grid_sheet([("b5", fr, "colocação · f%d" % fr) for fr in B5["place_seq"]],
           4, "contato_b5_colocacao.jpg", tile_w=322, label_font=12)

# 5) full flow of the 5-choice + specials video (full frames)
grid_sheet([("b5", fr, "f%d · %s" % (fr, lab)) for fr, lab in B5["flow"]],
           6, "contato_b5_fluxo.jpg", tile_w=176, raw_tiles=True, label_font=11, quality=90)

# 6) halftone before/after
before_path = os.path.join(ROOT, "docs", "art-previews", "anubis-ankh-transform-2026-12-20", "img", "fluxo_1_picker.jpg")
before = Image.open(before_path).convert("RGB").resize((450, 800), Image.LANCZOS)
after_ref = raw("ref", REF["choose"])
after_new = raw("b5", B5["choose"])
tiles = [
    (before, "ANTES · halftone 50% sobre os blocos", "gravação de antes da mudança (HUD anterior)", "recorte: blocos cobertos pelo pontilhado escuro"),
    (after_ref, "DEPOIS · zero halftone nos blocos", "HUD anterior (--ankh-hud=0) + véu só no entorno", "recorte: blocos nítidos, sem pontos"),
    (after_new, "DEPOIS · zero halftone + HUD B", "B Estandarte de Faiência (padrão) com 5 escolhas + especiais", "recorte: blocos nítidos, sem pontos"),
]
CW = 300
CH = int(round(CW * 800 / 450))
crop_box = (72, 300, 378, 660)
ZH = int(round(CW * (crop_box[3] - crop_box[1]) / (crop_box[2] - crop_box[0])))
LH = 40
PAD = 8
sheet3 = Image.new("RGB", (PAD + 3 * (CW + PAD), PAD + LH + CH + LH + ZH + PAD), (10, 9, 8))
dr3 = ImageDraw.Draw(sheet3)
for i, (im, title, sub, clabel) in enumerate(tiles):
    x = PAD + i * (CW + PAD)
    y = PAD
    dr3.text((x + 3, y + 1), title, font=font(14), fill=(255, 232, 150))
    dr3.text((x + 3, y + 19), sub, font=font(12, False), fill=(190, 180, 160))
    sheet3.paste(im.resize((CW, CH), Image.LANCZOS), (x, y + LH))
    y2 = y + LH + CH + 6
    dr3.text((x + 3, y2 + 1), clabel, font=font(11, False), fill=(190, 180, 160))
    sheet3.paste(im.crop(crop_box).resize((CW, ZH), Image.LANCZOS), (x, y2 + LH - 6))
sheet3.save(os.path.join(OUT, "contato_halftone.jpg"), quality=91)

# ---- metricas.json ----
metricas = {
    "date": "2026-12-20",
    "theme": "Ankh do Retorno - Option B 'Estandarte de Faiência' APPROVED (default): Anubis-purple pennant, full offer with 5 choices + specials (Lv.3) and 3 choices (Lv.1)",
    "request": "creator: 'opção B mas cade a versão com todas opções + especiais? inclusive troque o azul pelo roxo do fundo do personagem só que um pouco mais escuro'",
    "approval": {
        "hud": "Option B 'Estandarte de Faiência' chosen by the creator -> ankh_hud_style default is now 2 (no flag needed). --ankh-hud=1 keeps Papiro do Escriba as alternate; --ankh-hud=0 keeps the previous sepia panel; the deleted value 3 and any unknown value are ignored and fall through to the default 2.",
        "cloth_palette": {
            "source": "HUDB_GODS['anubis'].bg = #8a4d65 (the purple behind the Anubis portrait in the top HUD)",
            "cloth_outer": "#6a3a4e (ANKH_HUD2_CLOTH, ~24% darker than #8a4d65)",
            "cloth_inner": "#7c445a (ANKH_HUD2_CLOTH_HI, ~12% darker than #8a4d65)",
            "badge_bg": "#3b2131 (ANKH_HUD2_BADGE_BG)",
            "empty_timer_track": "#2c1623 (ANKH_HUD2_TRACK)",
            "unchanged": "gold rod/trim/badge, faience plaques (green/turquoise/blue/amber/red symbol colors), turquoise enamel timer fill (coral in warning), cream text",
        },
        "option_a": "Papiro do Escriba still available behind --ankh-hud=1; option C (Lintel Pintado) remains deleted and ignored.",
    },
    "full_offer": {
        "game_rule": "spell_controller.begin_ankh_choose: history = [3, 5, 5] destroyed blocks by level; specials = [false, false, true] -> Lv.1 offers 3 normal blocks, Lv.2 offers 5 normal blocks, Lv.3 offers 5 including specials (sp != '')",
        "3_choices_layout": {"chip": 68, "gap": 12, "y0": 304, "plaque": 66, "v_tip_y": 392, "v_corner_y": 356, "rail_y": 301},
        "5_choices_layout": {"chip": 62, "gap": 8, "y0": 302, "plaque": 62, "v_tip_y": 398, "v_corner_y": 360, "rail_y": 297,
                             "swap_amp_scale": 0.8, "note": "deeper V and slightly smaller plaques so all 5 fit inside the banner; pendulum swing scaled 0.8 so neighbours do not collide"},
        "specials": {
            "marking": "each special plaque (sp != '') gets a pulsing golden aura (glow + orbiting sparkles, behind all plaques) and a bright pulsing gold ring drawn over its shadow, plus a gem medallion badge on the top-right corner whose emblem identifies the kind",
            "badges": {
                "wild": "cream gem + four-point compass star (universal wildcard)",
                "gold": "gold gem + dark diamond (gilded block)",
                "coin": "gold gem + ring and dot (coin block)",
                "radiant": "ivory gem + sun disc with 4 rays (Radiant)",
                "light_burst": "light-gold gem + 6-ray starburst",
                "mummy": "carmine gem + cream bandage bars/diagonal (red mummy, negative)",
                "sand": "ochre gem + 3 sand grains (sand block, negative)",
                "seal": "stone-grey gem + square seal and crack (seal block, negative)",
                "scale": "rock-grey gem + zigzag crack (Apep rock, negative)",
            },
            "placed_choice": "the chosen special plaque keeps its badge and gets the gold ring in the place banner too",
        },
        "probe_full": "tests/probe_ankh_hud_full.gd: Lv.3 Ankh, destroyed_history oldest->newest = sun (normal), scarab WILD, pyramid (normal), eye MUMMY, ankh GOLD; hovers plaques 1..5 with InputEventMouseMotion, waits through the low-time warning while hovering the 5th, picks the gilded ankh (index 4), holds the place banner, taps a sun block (old t=0 -> new t=3 sp=gold) with the approved Virada do Ankh FX",
    },
    "recording": {
        "tool": "Godot 4.7.2 Movie Maker, 450x800, 30 fps",
        "b3": {"raw_frames": 213, "raw_seconds": 7.1, "trim_start_frame": 40, "frames": 173, "seconds": 5.767},
        "b5": {"raw_frames": 209, "raw_seconds": 6.967, "trim_start_frame": 40, "frames": 169, "seconds": 5.633},
        "ref": {"raw_frames": 204, "raw_seconds": 6.8, "trim_start_frame": 40, "frames": 164, "seconds": 5.467},
        "timeline_b3": {"cast_picker_opens": 78, "preview_hovers": [102, 116, 140], "warning_and_pick": 151, "tap": 178, "fx_end_approx": 195, "end": 212,
                        "stills": {"escolha": 118, "aviso": 146, "colocacao": 172, "transformacao": 187, "repouso": 205}},
        "timeline_b5": {"cast_picker_opens": 78, "enter": 97, "hover_marks": {"hover0": 106, "hover1": 115, "hover2": 124, "hover3": 133, "hover4_and_warn": 147},
                        "warning_starts": 138, "pick": 147, "tap": 174, "fx_end_approx": 191, "end": 208,
                        "stills": {"escolha": 124, "aviso": 146, "colocacao": 172, "transformacao": 183, "repouso": 203},
                        "hover_frames": [101, 110, 119, 128, 137, 146]},
    },
    "bugfix_fx_special": {
        "report": "creator: 'esse bloco assim tá certo? quando troca parece bug nos ultimos segundos do video' (gilded ankh returned by the Lv.3 Ankh at the end of the 5-choice video)",
        "cause": "in _pose_ankh_fx the FX tile is the returned block's own piece; styles 1-3 switched mesh/material but did not apply the special instance uniforms (gilded, wild, seal/sand/wrap, coin shine) of the block being shown. A returned gold block (sp='gold') showed as a normal teal block during the whole Virada do Ankh and only turned gold after the FX ended, which read as a glitch in the last seconds.",
        "fix": "new _ankh_fx_apply_visual(mi, b) sets gilded/wild/wrap/sand/coin state; style 1 applies old_b while showing the old block and the new block from the half-turn swap on; style 2 live phase and style 3 stamped phase apply the new block; style 3 windup applies old_b. _ankh_fx_zero still zeroes everything at the end.",
        "result": "the returned gilded ankh already appears gold with the gold flash at the swap (f183), with no teal phase; the final resting block is identical to the game's natural gold block (gold-leaf face + cream glyph, sp='gold'). Reference: a natural gold ankh placed beside the returned one in the same frame.",
        "sheet": "img/correcao_bloco_dourado.jpg",
        "re_recorded": "captures/anubis/ankh_hud_b5.avi and the b5 video/stills/sheets rebuilt with the fix; b3 unaffected (normal target block).",
    },
    "halftone": {"note": "unchanged: block field has zero halftone during the choice (block_opacity 0.0 + block_rect (116,207,488,966)); only the environment around the board gets the veil", "sheet": "contato_halftone.jpg"},
    "files": {
        "contact_sheets": ["contato_hud.jpg", "contato_b5_hover.jpg", "contato_b5_entrada.jpg", "contato_b5_colocacao.jpg", "contato_b5_fluxo.jpg", "contato_halftone.jpg"],
        "stills": ["img/%s_%d_%s.jpg" % (k, n, nm) for k in ("b3", "b5") for n, nm in ((1, "escolha"), (2, "aviso"), (3, "colocacao"), (4, "transformacao"), (5, "repouso"))] + ["img/b5_0_hover1.jpg"],
        "zooms": ["img/zoom_b3_%s.jpg" % s for s in ("escolha", "aviso", "colocacao")] + ["img/zoom_b5_%s.jpg" % s for s in ("escolha", "aviso", "colocacao", "especiais")],
        "extra": ["img/correcao_bloco_dourado.jpg"],
        "reference": ["img/ref_1_escolha.jpg", "img/ref_2_aviso.jpg", "img/ref_3_colocacao.jpg", "poster_ref.jpg"],
        "videos_meta": meta,
    },
    "code": {
        "scripts/game_3d.gd": ["ankh_hud_style = 2 (default), _parse_ankh_hud_style accepts 0/1/2 else falls through to 2",
                               "ankh_hud_hover_k now has 5 slots; _ankh_hud_tick walks 5 chips; hover hit test grows 4 px",
                               "_on_ankh_input mouse motion updates hover for styles 1..2",
                               "Option B: ANKH_HUD2_CLOTH/CLOTH_HI/BADGE_BG/TRACK purple constants; _ankh_hud2_sp_col, _ankh_hud2_sp_badge, _ankh_hud2_sp_aura, _ankh_hud2_sp_ring; _ankh_hud2_plaque badge; _ankh_hud2_rod plum inner; _draw_ankh_hud_2 dynamic 3/5-chip layout (two-pass: auras behind, plaques + rings in front), special aura + badge in place too"],
        "tests/new": ["tests/probe_ankh_hud_full.gd (Lv.3 5 choices + specials)"],
        "tests/updated": ["tests/probe_ankh_hud.gd (Lv.1 3 choices; now records the default style 2 when run without flags)"],
        "tools": ["tools/art/make_ankh_hud_review.py (this builder)"],
        "gameplay_unchanged": "3 s picker, paused world, chip pick -> place, immediate board.replace_block_with (keeps sp special), approved Virada do Ankh transform effect, sounds, tests",
    },
    "tests": {"test_ankh_audio": "67 ok, 0 failures", "test_anubis_run": "56 ok, 0 failures", "test_anubis_spells": "109 ok, 0 failures"},
    "notes": ["HUD Option B is now the DEFAULT (no flag); --ankh-hud=2 is optional, --ankh-hud=1 keeps Papiro, --ankh-hud=0 keeps the old panel, 3 deleted/ignored.",
              "Nothing committed or pushed by this session."],
}
with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
    json.dump(metricas, f, ensure_ascii=False, indent=2)
print("saved", OUT)
print(sorted(os.listdir(OUT)))
print(sorted(os.listdir(IMG)))
