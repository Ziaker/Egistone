"""Build the review videos for the red mummy block prototypes.

Outputs in docs/art-previews/mummy-block-2026-12-16/:
  opt<N>_final.mp4       4 s loop, 720x720, 30 fps (rendered Motion Lens polished action)
  opt<N>_final_loop.mp4  the same loop twice (8 s) for the review page
  opt<N>_process.mp4     process video: base clip -> Motion Lens analysis -> optimizer -> final clip
  opt<N>_calm.png / opt<N>_alert.png   stills picked from the final frames
"""
import json
import os
import shutil
import subprocess
from PIL import Image, ImageDraw, ImageFont

BASE = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\docs\art-previews\mummy-block-2026-12-16"
FF = r"C:\Users\zerke\go\bin\ffmpeg.exe"
FONT_B = "C:/Windows/Fonts/segoeuib.ttf"
FONT_R = "C:/Windows/Fonts/segoeui.ttf"
FONT_L = "C:/Windows/Fonts/segoeuil.ttf"
W = H = 720
BG = (18, 21, 28)
CREAM = (243, 234, 214)
GOLD = (230, 177, 78)
DIM = (176, 164, 142)
RED = (200, 62, 42)
BAR = (92, 44, 38)
BAR_FILL = (196, 74, 48)
GREEN = (118, 196, 128)

OPTIONS = {
    1: {"nome": "Abrigo", "conceito": "Pacote clássico enfaixado: faixas carmesim cruzadas, duas pontas vivas e olhos de brasa na fenda."},
    2: {"nome": "Sarcófago", "conceito": "Máscara funerária dourada (cartonnage) com olhos de kohl, capuz nemes listrado e braços de faixa."},
    3: {"nome": "Casulo", "conceito": "Casulo caótico: faixa vertical de pacote, três faixas rastejantes e antenas de faixa por todos os lados."},
}


def font(size, style="r"):
    return ImageFont.truetype({"b": FONT_B, "r": FONT_R, "l": FONT_L}[style], size)


def background():
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=(int(16 + 14 * t), int(19 + 13 * t), int(26 + 15 * t)))
    return im, d


def wrap(d, text, fnt, maxw):
    words = text.split()
    lines, cur = [], ""
    for w in words:
        test = (cur + " " + w).strip()
        if d.textlength(test, font=fnt) <= maxw:
            cur = test
        else:
            if cur:
                lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def draw_center(d, y, text, fnt, fill):
    d.text((W / 2, y), text, font=fnt, fill=fill, anchor="mm")


def put_fit(im, path, box):
    """Paste an image scaled to fit inside box=(x,y,w,h), centered, with a thin frame."""
    x, y, bw, bh = box
    src = Image.open(path).convert("RGB")
    sw, sh = src.size
    k = min(bw / sw, bh / sh)
    nw, nh = max(1, int(sw * k)), max(1, int(sh * k))
    src = src.resize((nw, nh), Image.LANCZOS)
    px, py = int(x + (bw - nw) / 2), int(y + (bh - nh) / 2)
    d = ImageDraw.Draw(im)
    d.rectangle([px - 2, py - 2, px + nw + 1, py + nh + 1], outline=(70, 56, 40), width=2)
    im.paste(src, (px, py))
    return px, py, nw, nh


def write_mp4(frames, out_path, fps=30, size=(W, H)):
    cmd = [FF, "-y", "-loglevel", "error", "-f", "rawvideo", "-vcodec", "rawvideo", "-pix_fmt", "rgb24",
           "-s", "%dx%d" % size, "-r", str(fps), "-i", "-", "-an", "-c:v", "libx264", "-preset", "medium",
           "-crf", "19", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out_path]
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    n = 0
    for im in frames:
        if im.size != size:
            im = im.resize(size, Image.LANCZOS)
        p.stdin.write(im.convert("RGB").tobytes())
        n += 1
    p.stdin.close()
    rc = p.wait()
    if rc != 0:
        raise RuntimeError("ffmpeg failed %s rc=%d" % (out_path, rc))
    print("ENCODED", out_path, n, "frames")


def final_frames(n, loops=1):
    for _ in range(loops):
        for f in range(1, 121):
            yield Image.open(os.path.join(BASE, "frames_final_opt%d" % n, "f_%04d.png" % f))


def base_sized(n, size=540):
    for f in range(1, 121, 2):
        p = os.path.join(BASE, "frames_base_opt%d" % n, "f_%04d.png" % f)
        yield Image.open(p).convert("RGB").resize((size, size), Image.LANCZOS)


PILLARS = [("timing", "Timing & Spacing"), ("arcs_overlap", "Arcos & Overlap"),
           ("contacts_weight", "Contatos & Peso"), ("rig_hygiene", "Higiene do Rig")]


def process_frames(n, summary):
    base = summary["base"]
    pol = summary["polished"]
    log = summary.get("optimizer_log", {})
    steps = log.get("steps", [])
    accepted = [s for s in steps if s.get("accepted")]
    rejected = [s for s in steps if not s.get("accepted")]
    st = summary["stats"]
    ml_dir = os.path.join(BASE, "ml_option%d" % n)
    name = "Opção %d — %s" % (n, OPTIONS[n]["nome"])

    # 1) title card 75 frames (2.5 s)
    im, d = background()
    d.rectangle([44, 44, 676, 676], outline=(70, 56, 40), width=2)
    draw_center(d, 150, "EGISTONE  ·  PROTÓTIPO VISUAL", font(19, "b"), GOLD)
    draw_center(d, 235, "BLOCO DA MÚMIA", font(44, "b"), CREAM)
    draw_center(d, 292, "VERMELHA", font(44, "b"), RED)
    draw_center(d, 372, name, font(34, "b"), CREAM)
    lines = wrap(d, OPTIONS[n]["conceito"], font(21), 560)
    for i, ln in enumerate(lines):
        draw_center(d, 430 + i * 30, ln, font(21), DIM)
    draw_center(d, 560, "Blender 5.2 · Motion Lens 1.0.0 · loop 4 s @ 30 fps", font(19), GOLD)
    draw_center(d, 596, "calmo 0–2 s  →  alerta (chacoalha) 2–4 s", font(19), DIM)
    draw_center(d, 642, "aguardando o julgamento do criador", font(17, "l"), DIM)
    title = im.copy()
    for _ in range(75):
        yield title

    # 2) base animation 120 frames (4 s: 60 base frames at 15 fps)
    for bf in base_sized(n, 520):
        im, d = background()
        im.paste(bf, (100, 26))
        d.rectangle([60, 566, 660, 642], fill=(14, 16, 22), outline=(70, 56, 40), width=1)
        draw_center(d, 586, "1 · Base procedural — keyframes em 4 s (0–2 s calmo, 2–4 s alerta)", font(19, "b"), CREAM)
        draw_center(d, 620, "Action %s · 60 amostras (15 fps no vídeo)" % base["action"], font(16), DIM)
        yield im
        yield im

    # 3) Motion Lens analysis card 150 frames (5 s)
    im, d = background()
    d.text((40, 38), "2 · Motion Lens — análise", font=font(31, "b"), fill=GOLD)
    d.text((40, 84), "perfil STYLIZED_CARTOON · rig %s · 30 fps · 121 frames" % base["rig_type"], font=font(17), fill=DIM)
    d.text((40, 126), "Score base  %.1f / 100" % base["score"], font=font(37, "b"), fill=CREAM)
    d.text((40, 174), "%d alertas no diagnóstico · chão -0.482 m (piso do estúdio)" % base["issue_count"], font=font(17), fill=DIM)
    cats = base["categories"]
    y0 = 230
    for i, (key, label) in enumerate(PILLARS):
        c = cats.get(key, {"score": 0.0})
        sc = float(c.get("score", 0.0))
        y = y0 + i * 46
        d.text((40, y), label, font=font(18, "b"), fill=CREAM)
        d.rectangle([250, y + 4, 540, y + 22], fill=BAR)
        d.rectangle([250, y + 4, 250 + int(290 * max(0.02, min(1.0, sc / 100.0))), y + 22], fill=BAR_FILL)
        d.text((550, y), "%d" % round(sc), font=font(18), fill=GOLD)
    kinds = base.get("kinds", {})
    kinds_txt = " · ".join("%s %d" % (k, v) for k, v in sorted(kinds.items(), key=lambda kv: -kv[1]))
    d.text((40, 432), "Alertas:", font=font(17, "b"), fill=CREAM)
    for i, ln in enumerate(wrap(d, kinds_txt, font(16), 640)):
        d.text((40, 458 + i * 22), ln, font=font(16), fill=DIM)
    put_fit(im, os.path.join(ml_dir, "motion_lens_graphs.png"), (40, 506, 410, 186))
    put_fit(im, os.path.join(ml_dir, "motion_lens_contact_sheet.png"), (462, 506, 218, 186))
    analysis = im.copy()
    for _ in range(150):
        yield analysis

    # 4) Motion Lens optimizer card 135 frames (4.5 s)
    im, d = background()
    d.text((40, 38), "3 · Motion Lens — otimização em loop fechado", font=font(28, "b"), fill=GOLD)
    d.text((40, 82), "operador motionlens.optimize_closed_loop", font=font(17), fill=DIM)
    d.text((40, 122), "Score  %.1f  →  %.1f" % (base["score"], pol["score"]), font=font(38, "b"), fill=CREAM)
    d.text((40, 174), "%d fixes aceitos · %d tentativas · %d rejeitados pelo gate" % (
        len(accepted), len(steps), len(rejected)), font=font(18), fill=DIM)
    yy = 226
    d.rectangle([40, yy - 8, 680, yy + 6], fill=(60, 48, 36))
    yy += 26
    for s in accepted[:6]:
        fr = s.get("frame_range", [0, 0])
        f_txt = "f%d" % fr[0] if fr[0] == fr[1] else "f%d-%d" % (fr[0], fr[1])
        d.text((48, yy), "• passo %d · %s · %s · %s" % (s.get("step", 0), s.get("fix_id", ""), s.get("bone", ""), f_txt),
               font=font(18, "b"), fill=GREEN)
        d.text((88, yy + 26), "Score %.2f → %.2f  (%+.2f)" % (s.get("score_before", 0), s.get("score_after", 0),
                                                             s.get("score_after", 0) - s.get("score_before", 0)),
               font=font(17), fill=CREAM)
        yy += 62
    if rejected:
        d.text((48, yy + 2), "rejeitados: sem ganho líquido ou com regressão de alertas", font=font(15, "l"), fill=DIM)
    d.rectangle([40, 556, 680, 664], fill=(14, 16, 22), outline=(70, 56, 40), width=1)
    d.text((56, 570), "Action final (a renderizada):", font=font(16), fill=DIM)
    d.text((56, 596), summary.get("final_action", ""), font=font(24, "b"), fill=GOLD)
    d.text((56, 634), "evidence: report · graphs · contact sheet · silhouette · html_report", font=font(14, "l"), fill=DIM)
    opt_card = im.copy()
    for _ in range(135):
        yield opt_card

    # 5) final animation: 2 loops = 240 frames (8 s)
    for ff_ in final_frames(n, loops=1):
        im, d = background()
        big = ff_.resize((620, 620), Image.LANCZOS)
        im.paste(big, (50, 14))
        d.rectangle([30, 640, 690, 704], fill=(14, 16, 22), outline=(70, 56, 40), width=1)
        draw_center(d, 660, "4 · Resultado final — %s · 4 s loop ×2" % summary.get("final_action", ""), font(18, "b"), CREAM)
        draw_center(d, 686, "faixas vivas: calmas 0–2 s → chacoalham 2–4 s (aviso do movimento automático)", font(15), DIM)
        yield im
    # second loop (no need to reload twice; do it again)
    for ff_ in final_frames(n, loops=1):
        im, d = background()
        big = ff_.resize((620, 620), Image.LANCZOS)
        im.paste(big, (50, 14))
        d.rectangle([30, 640, 690, 704], fill=(14, 16, 22), outline=(70, 56, 40), width=1)
        draw_center(d, 660, "4 · Resultado final — %s · 4 s loop ×2" % summary.get("final_action", ""), font(18, "b"), CREAM)
        draw_center(d, 686, "faixas vivas: calmas 0–2 s → chacoalham 2–4 s (aviso do movimento automático)", font(15), DIM)
        yield im

    # 6) end card 60 frames (2 s)
    im, d = background()
    d.rectangle([44, 44, 676, 676], outline=(70, 56, 40), width=2)
    draw_center(d, 210, "AGUARDANDO O JULGAMENTO", font(29, "b"), GOLD)
    draw_center(d, 252, "DO CRIADOR", font(29, "b"), GOLD)
    draw_center(d, 340, name, font(34, "b"), CREAM)
    draw_center(d, 404, "%d tris · %d ossos · %d malhas · ação %s" % (st["tris"], st["bones"], st["meshes"], summary["stats"]["action"]),
                font(18), DIM)
    draw_center(d, 444, "Motion Lens: %.1f → %.1f · %d fixes aceitos" % (base["score"], pol["score"], len(accepted)),
                font(20, "b"), CREAM)
    draw_center(d, 510, "option%d.blend · opt%d_final_loop.mp4 · opt%d_process.mp4" % (n, n, n), font(17), GOLD)
    draw_center(d, 564, "Fontes e auditoria na página de revisão", font(16, "l"), DIM)
    end_card = im
    for _ in range(60):
        yield end_card


def main():
    for n in (1, 2, 3):
        summary = json.load(open(os.path.join(BASE, "ml_option%d" % n, "summary.json"), encoding="utf-8"))
        # pure final clips
        write_mp4(final_frames(n, loops=1), os.path.join(BASE, "opt%d_final.mp4" % n), fps=30)
        write_mp4(final_frames(n, loops=2), os.path.join(BASE, "opt%d_final_loop.mp4" % n), fps=30)
        # process video
        write_mp4(process_frames(n, summary), os.path.join(BASE, "opt%d_process.mp4" % n), fps=30)
        # stills
        for f, tag in ((1, "calm"), (76, "warn"), (101, "alert")):
            shutil.copyfile(os.path.join(BASE, "frames_final_opt%d" % n, "f_%04d.png" % f),
                            os.path.join(BASE, "opt%d_%s.png" % (n, tag)))
    print("ALL_VIDEOS_DONE")


if __name__ == "__main__":
    main()
