"""Ankh do Retorno - animated selection HUD v2 (--ankh-hud=1|2; option C deleted/ignored) + block-field halftone removal.

Builds the review assets in docs/art-previews/anubis-ankh-hud-v2-2026-12-20 from the Movie Maker recordings
captures/anubis/ankh_hud_{0,1,2}.avi (450x800, 30 fps):
  - ankh_hud_0.avi: previous HUD reference (204 frames; keep)
  - ankh_hud_1.avi / ankh_hud_2.avi: animated Papiro do Escriba / Estandarte de Faiência (213 frames)
  - trimmed mp4 videos (start_frame=40; 1/2: 173 frames = 5.767 s; ref: 164 frames = 5.467 s)
  - posters, full-frame stills, HUD close-ups, contact sheets (HUD 2x3, flow 2x5, entrance, hover, place, halftone)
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
RAW = os.path.join(CAP, "ahud2_raw")
OUT = os.path.join(ROOT, "docs", "art-previews", "anubis-ankh-hud-v2-2026-12-20")
VID = os.path.join(OUT, "videos")
IMG = os.path.join(OUT, "img")
for d in (RAW, VID, IMG):
    os.makedirs(d, exist_ok=True)

START = 40
F0 = 35
LAST = {0: 203, 1: 212, 2: 212}
F_CHOOSE, F_WARN, F_PLACE, F_FX, F_REST = 118, 146, 172, 183, 205
F_ENTRADA = [80, 84, 88, 95]
F_HOVER = [102, 116, 140, 146]          # hover chip 1, chip 3, chip 2, then warning + chip 2
F_PLACE_SEQ = [154, 158, 166, 174]
REF = {"choose": 110, "warn": 146, "place": 158}

FONT_B = "C:/Windows/Fonts/arialbd.ttf"
FONT_R = "C:/Windows/Fonts/arial.ttf"


def font(size, bold=True):
    for p in ((FONT_B if bold else FONT_R), FONT_R):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


OPTIONS = {
    1: {"name": "Papiro do Escriba", "file": "opcao_1_papiro_do_escriba"},
    2: {"name": "Estandarte de Faiência", "file": "opcao_2_estandarte_de_faiencia"},
}
ALL = (0, 1, 2)

# ---- extract raw frames (450x800) from every AVI ----
for st in ALL:
    d = os.path.join(RAW, str(st))
    os.makedirs(d, exist_ok=True)
    have = len([f for f in os.listdir(d) if f.startswith("f") and f.endswith(".png")])
    if have != LAST[st] - F0 + 1:
        for f in os.listdir(d):
            if f.endswith(".png"):
                os.remove(os.path.join(d, f))
        subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, "ankh_hud_%d.avi" % st),
                        "-vf", "select='between(n\\,%d\\,%d)',scale=450:800:flags=lanczos" % (F0, LAST[st]),
                        "-vsync", "0", "-start_number", str(F0), os.path.join(d, "f%03d.png")], check=True)


def raw(st, fr):
    return Image.open(os.path.join(RAW, str(st), "f%03d.png" % fr)).convert("RGB")


meta = {}
for st in ALL:
    key = "ref" if st == 0 else OPTIONS[st]["file"]
    avi = os.path.join(CAP, "ankh_hud_%d.avi" % st)
    mp4 = os.path.join(VID, key + ".mp4")
    nfr = LAST[st] - START + 1
    subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", avi,
                    "-vf", "trim=start_frame=%d,setpts=PTS-STARTPTS" % START, "-frames:v", str(nfr),
                    "-an", "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p",
                    "-movflags", "+faststart", mp4], check=True)
    info = subprocess.run([FP, "-v", "error", "-select_streams", "v:0", "-show_entries",
                           "stream=width,height,nb_frames,duration", "-of", "csv=p=0", mp4],
                          capture_output=True, text=True).stdout.strip()
    meta[key] = {"video": "videos/%s.mp4" % key, "ffprobe": info}
    print("video", key, info)

# ---- posters + full-frame stills ----
for st in (1, 2):
    raw(st, F_CHOOSE).save(os.path.join(OUT, "poster_%d.jpg" % st), quality=93)
    raw(st, F_CHOOSE).save(os.path.join(IMG, "opt%d_1_escolha.jpg" % st), quality=93)
    raw(st, F_WARN).save(os.path.join(IMG, "opt%d_2_aviso.jpg" % st), quality=93)
    raw(st, F_PLACE).save(os.path.join(IMG, "opt%d_3_colocacao.jpg" % st), quality=93)
    raw(st, F_FX).save(os.path.join(IMG, "opt%d_4_transformacao.jpg" % st), quality=93)
    raw(st, F_REST).save(os.path.join(IMG, "opt%d_5_repouso.jpg" % st), quality=93)
raw(0, REF["choose"]).save(os.path.join(OUT, "poster_ref.jpg"), quality=93)
raw(0, REF["choose"]).save(os.path.join(IMG, "ref_1_escolha.jpg"), quality=93)
raw(0, REF["warn"]).save(os.path.join(IMG, "ref_2_aviso.jpg"), quality=93)
raw(0, REF["place"]).save(os.path.join(IMG, "ref_3_colocacao.jpg"), quality=93)

CROP = (48, 120, 402, 252)   # 354x132 at 450x800 (design 77..643 x 192..403)


def zoom(st, fr, scale=2.0):
    c = raw(st, fr).crop(CROP)
    return c.resize((int(round(c.size[0] * scale)), int(round(c.size[1] * scale))), Image.LANCZOS)


for st in (1, 2):
    zoom(st, F_CHOOSE, 2.0).save(os.path.join(IMG, "zoom_%d_1_escolha.jpg" % st), quality=93)
    zoom(st, F_WARN, 2.0).save(os.path.join(IMG, "zoom_%d_2_aviso.jpg" % st), quality=93)
    zoom(st, F_PLACE, 2.0).save(os.path.join(IMG, "zoom_%d_3_colocacao.jpg" % st), quality=93)
    for i, fr in enumerate(F_HOVER[:3]):
        zoom(st, fr, 2.0).save(os.path.join(IMG, "zoom_%d_hover%d.jpg" % (st, i + 1)), quality=93)

# ---- contact sheet: HUD close-ups 2 options x 3 states ----
TW, TH = 470, 175
LAB, PAD = 22, 8
sheet = Image.new("RGB", (PAD + 3 * (TW + PAD), PAD + 2 * (TH + LAB + PAD)), (10, 9, 8))
dr = ImageDraw.Draw(sheet)
cols = [(F_CHOOSE, "escolha (f118)"), (F_WARN, "aviso de tempo curto (f146)"), (F_PLACE, "colocação (f172)")]
for r, st in enumerate((1, 2)):
    for c, (fr, cname) in enumerate(cols):
        tile = zoom(st, fr, TW / 354.0)
        x = PAD + c * (TW + PAD)
        y = PAD + r * (TH + LAB + PAD)
        dr.text((x + 4, y + 2), "%d %s  ·  %s" % (st, OPTIONS[st]["name"], cname), font=font(14), fill=(255, 232, 150))
        sheet.paste(tile, (x, y + LAB))
sheet.save(os.path.join(OUT, "contato_hud.jpg"), quality=91)

# ---- contact sheet: full flow 2 options x 5 moments ----
FW, FH, LBL = 190, 338, 17
ffr = [(F_CHOOSE, "escolha"), (F_WARN, "aviso"), (F_PLACE, "colocação"), (F_FX, "Virada do Ankh"), (F_REST, "repouso")]
sheet2 = Image.new("RGB", (PAD + 5 * (FW + PAD), PAD + 2 * (FH + LBL + PAD)), (10, 9, 8))
dr2 = ImageDraw.Draw(sheet2)
for r, st in enumerate((1, 2)):
    for c, (fr, cname) in enumerate(ffr):
        tile = raw(st, fr).resize((FW, FH), Image.LANCZOS)
        x = PAD + c * (FW + PAD)
        y = PAD + r * (FH + LBL + PAD)
        dr2.text((x + 3, y + 1), "Opção %d · %s (f%d)" % (st, cname, fr), font=font(12), fill=(255, 232, 150))
        sheet2.paste(tile, (x, y + LBL))
sheet2.save(os.path.join(OUT, "contato_fluxo.jpg"), quality=90)

# ---- movement contact sheets (2 options x 4 frames, zoomed HUD strip) ----
def strip_sheet(frs, col_labels, name, w=322):
    h = int(round(w * 132 / 354))
    out = Image.new("RGB", (PAD + 4 * (w + PAD), PAD + 2 * (h + LBL + PAD)), (10, 9, 8))
    d = ImageDraw.Draw(out)
    for r, st in enumerate((1, 2)):
        for c, fr in enumerate(frs):
            tile = zoom(st, fr, w / 354.0)
            x = PAD + c * (w + PAD)
            y = PAD + r * (h + LBL + PAD)
            d.text((x + 3, y + 1), "%d %s · %s (f%d)" % (st, OPTIONS[st]["name"].split(" ")[0], col_labels[c], fr),
                   font=font(11), fill=(255, 232, 150))
            out.paste(tile, (x, y + LBL))
    out.save(os.path.join(OUT, name), quality=91)
    print(name, out.size)


strip_sheet(F_ENTRADA, ["abertura 1", "abertura 2", "abrindo", "quase aberto"], "contato_entrada.jpg")
strip_sheet(F_HOVER, ["hover 1º chip", "hover 3º chip", "hover 2º chip", "aviso + hover 2º"], "contato_hover.jpg")
strip_sheet(F_PLACE_SEQ, ["colocação 1", "colocação 2", "colocação 3", "assentada"], "contato_colocacao.jpg")

# ---- contact sheet: halftone before / after ----
before_path = os.path.join(ROOT, "docs", "art-previews", "anubis-ankh-transform-2026-12-20", "img", "fluxo_1_picker.jpg")
before = Image.open(before_path).convert("RGB").resize((450, 800), Image.LANCZOS)
after_ref = raw(0, REF["choose"])
after_new = raw(2, F_CHOOSE)
tiles = [
    (before, "ANTES · halftone 50% sobre os blocos", "gravação de antes da mudança (HUD anterior)", "recorte: blocos cobertos pelo pontilhado escuro"),
    (after_ref, "DEPOIS · zero halftone nos blocos", "HUD anterior (--ankh-hud=0) + véu só no entorno", "recorte: blocos nítidos, sem pontos"),
    (after_new, "DEPOIS · zero halftone + HUD novo", "opção 2 Estandarte de Faiência (--ankh-hud=2)", "recorte: blocos nítidos, sem pontos"),
]
CW = 300
CH = int(round(CW * 800 / 450))
crop_box = (72, 300, 378, 660)
chh = crop_box[3] - crop_box[1]
cw2 = crop_box[2] - crop_box[0]
ZH = int(round(CW * chh / cw2))
LH = 40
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
    "theme": "Ankh do Retorno (Anubis spell 3) - selection HUD v2: Papiro do Escriba (A) and Estandarte de Faiência (B) with much more animation/movement; option C (Lintel Pintado) deleted and ignored; halftone removed from the block field",
    "request": "creator: 'eu quero melhorias na opção A e B, mais animação, mais movimento, delete a opcao C e a ignore' (A = Papiro do Escriba, B = Estandarte de Faiência, C = Lintel Pintado)",
    "changes_from_previous_review": {
        "option_c": "DELETED: _draw_ankh_hud_3, _ankh_hud3_frieze and _ankh_arch_pts removed from scripts/game_3d.gd; _parse_ankh_hud_style() only accepts 1 (Papiro) or 2 (Estandarte) and --ankh-hud=3 is ignored (falls back to 0, the previous panel); old review folder and capture deleted",
        "more_animation_A": [
            "picker: torn papyrus unrolls from the top with a slow spring bounce (visible rolled rod with gold caps that flattens out), then sways in the breeze with a boiling hand-drawn outline (8 fps boil like the glyphs) and a travelling cream sheen",
            "medallion pops in with a spin, then bobs with a pulsing turquoise halo; as in-game glyph boil",
            "title slides in with the double hand-drawn underline writing itself progressively and waving; timer track reveals, ink trail ripples and the red wax bead floats/pulses, warning turns red with jitter + pulsing ring + 5 flying droplets",
            "3 pigment-wash tags drop in staggered (25 px drop + spin + squash bounce), rock idle at +/-3.7 deg and bob; hovering lifts (+5 px, +10% scale, straightens), adds a pulsing golden halo, enlarges/wiggles the wax seal and twinkles a star; pigment wash breathes and the specular arc brightens",
            "place: the smaller sheet re-unrolls with spring bounce; the chosen tag stamps in big + tilted and lands with a squash into its final -2.6 deg rock; the red wax pin slams on its corner with bounce, splat droplets and a thin highlight ring; text slides in line by line; ink arrow bobs with a fading echo arrow marching below",
        ],
        "more_animation_B": [
            "picker: gold rod extends from the centre outward with finials popping on; the lapis pennant unfurls downward from the rod with a spring overshoot and sway; the cloth keeps waving (bottom tip swings +/-5.5 px, corners swing +/-2.2 px); the rod/banner floats and kicks on entry",
            "central lapis badge pops with a -150 deg spin and settles upright with a slow idle wobble and pulsing gold halo; title slides in; gold diamonds pulse and sparkle; enamel cartouche reveals from the centre, sheen runs along the turquoise fill, gem ends breathe/pulse (coral + flashing rings + bar jitter in the warning)",
            "faience plaques hang as real pendulums from the gold rail: staggered drop with 0.34 rad swing decaying, then continuous +/-8.5 deg sway (plus second harmonic); glaze reflection glides across the plaque; hovering shortens the thread (+lift), grows the plaque (+10%), damps the swing by 55%, adds a pulsing golden halo and brightens the highlight",
            "place: rod extends, the smaller banner unfurls with spring bounce and keeps waving; the chosen plaque swings in hard on its thread (0.34 rad decay) with a pulsing halo; text slides in line by line; 3 gold chevrons march with a downward-travelling brightness pulse and bob in sequence; badge pops on the rod",
        ],
    },
    "kept_from_previous_delivery": {
        "ankh_fx": "Option A 'Virada do Ankh' is the default transform effect (ankh_fx_style = 1, --ankh-fx=1; --ankh-fx=0 keeps the old shatter + pop path). All videos show this approved Virada do Ankh when the target block is tapped.",
        "halftone": "During the 3 s choice the block field has NO halftone: scripts/fx/halftone_dim.gdshader block_opacity = 0.0 and block_rect = (116, 207, 488, 966) covering the Z_PIECE block cells. The dark halftone veil stays only over the environment around the board (below the HUD on layer 4) and fades out in place phase. Applies to every HUD including --ankh-hud=0.",
    },
    "hud_prototypes": {
        "flag": "--ankh-hud=0|1|2 (0 = previous carved sepia panel, default; 3 was deleted and is ignored -> 0)",
        1: {"name": "Papiro do Escriba", "video": "videos/opcao_1_papiro_do_escriba.mp4"},
        2: {"name": "Estandarte de Faiência", "video": "videos/opcao_2_estandarte_de_faiencia.mp4"},
    },
    "all_tile_effects_rule": "HUD prototypes only; the placed block transforms with the approved option A 'Virada do Ankh' on the stone itself per docs/tile-effects-rule.md (no overlays/particles on the tile)",
    "recording": {
        "tool": "Godot 4.7.2 Movie Maker, 450x800, 30 fps",
        "hud_1_2": {"raw_frames": 213, "raw_seconds": 7.1, "trim_start_frame": START, "frames": 173, "seconds": 5.767},
        "ref_hud_0": {"raw_frames": 204, "raw_seconds": 6.8, "trim_start_frame": START, "frames": 164, "seconds": 5.467},
        "probe": "tests/probe_ankh_hud.gd (real ankh glyph in slow-mo, picks the ankh chip among 3 destroyed blocks, hovers chips 1 -> 3 -> 2 with InputEventMouseMotion, waits through the warning state, then taps the target sun block)",
    },
    "timeline_frames_hud_1_2": {
        "aim_start": 56, "cast_picker_opens": 78, "enter_frames": F_ENTRADA, "hover_frames": F_HOVER,
        "warning_starts": 138, "warning_and_pick": 151, "place_entry": 151, "place_frames": F_PLACE_SEQ,
        "tap": 178, "transform_fx_end_approx": 195, "end": 212,
        "stills": {"escolha": F_CHOOSE, "aviso": F_WARN, "colocacao": F_PLACE, "transformacao": F_FX, "repouso": F_REST},
    },
    "halftone_before_after": {"before": "docs/art-previews/anubis-ankh-transform-2026-12-20/img/fluxo_1_picker.jpg", "after_hud0": "img/ref_1_escolha.jpg", "after_hud2": "img/opt2_1_escolha.jpg", "sheet": "contato_halftone.jpg"},
    "files": {
        "contact_sheets": ["contato_hud.jpg", "contato_fluxo.jpg", "contato_entrada.jpg", "contato_hover.jpg", "contato_colocacao.jpg", "contato_halftone.jpg"],
        "stills": ["img/opt%d_%d_%s.jpg" % (n, k, nm) for n in (1, 2) for k, nm in ((1, "escolha"), (2, "aviso"), (3, "colocacao"), (4, "transformacao"), (5, "repouso"))],
        "zooms": ["img/zoom_%d_%d_%s.jpg" % (n, k, nm) for n in (1, 2) for k, nm in ((1, "escolha"), (2, "aviso"), (3, "colocacao"))]
                 + ["img/zoom_%d_hover%d.jpg" % (n, k) for n in (1, 2) for k in (1, 2, 3)],
        "reference": ["img/ref_1_escolha.jpg", "img/ref_2_aviso.jpg", "img/ref_3_colocacao.jpg", "poster_ref.jpg"],
        "videos_meta": meta,
    },
    "code": {
        "scripts/game_3d.gd": ["ankh_hud_style, ankh_hud_hover, ankh_hud_hover_k, ankh_hud_prev_phase, ankh_hud_enter_t",
                               "_ankh_hud_tick (phase entry time + eased hover weights, called from _process)",
                               "_on_ankh_input: InputEventMouseMotion updates the hovered chip index",
                               "easing/transform helpers _ankh_ease_out, _ankh_spring, _ankh_a, _ankh_xf_local, _ankh_xf_about",
                               "option 1 rewritten: _ankh_hud1_sheet, _ankh_hud1_sheen, _ankh_hud1_roll, _ankh_hud1_tag, _draw_ankh_hud_1",
                               "option 2 rewritten: _ankh_hud2_plaque, _ankh_hud2_rod, _draw_ankh_hud_2",
                               "_draw_ankh_overlay dispatch only for 1 (Papiro) and 2 (Estandarte)",
                               "_parse_ankh_hud_style accepts 1 or 2; anything else (including the deleted 3) -> 0"],
        "deleted": ["_draw_ankh_hud_3", "_ankh_hud3_frieze", "_ankh_arch_pts (option C)"],
        "scripts/fx/halftone_dim.gdshader": ["block_opacity = 0.0", "block_rect = vec4(116.0, 207.0, 488.0, 966.0)"],
        "gameplay_unchanged": "3 s destroyed-block picker, world paused, chip pick -> place phase, placement on an idle block, immediate board.replace_block_with (t=3 at once), sounds, tests",
    },
    "tests": {"test_ankh_audio": "67 ok, 0 failures", "test_anubis_run": "56 ok, 0 failures", "test_anubis_spells": "109 ok, 0 failures"},
    "motion_check": "frame-to-frame mean abs diff of the HUD strip across frames 78..177: hud 1 mean 8.07, min 1.64; hud 2 mean 5.62, min 1.57 -> no static frame between opening and tap",
    "notes": ["Prototypes only: default --ankh-hud=0 keeps the previous panel; --ankh-fx default is 1 (approved Virada do Ankh).",
              "Option C (Lintel Pintado) was deleted from code, probe, captures and review assets as requested.",
              "Nothing committed or pushed by this session."],
}
with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
    json.dump(metricas, f, ensure_ascii=False, indent=2)
print("saved", OUT)
print(sorted(os.listdir(OUT)))
print(sorted(os.listdir(IMG)))

