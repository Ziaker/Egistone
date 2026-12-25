"""The three sound kits of Set over the videos the creator approved: docs/art-previews/sons-set-nos-videos-2026-12-25/.
The seconds below were read frame by frame in each video, at the moment scripts/fx/set_sounds.gd plays each part. No game is opened.
Run after set_sfx.py: python tools/audio/make_set_sfx_videos.py [SCENE ...] [--page]   (--page writes only index.html)"""
import os
import re
import subprocess
import sys
import wave

import numpy as np

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PREV = os.path.join(ROOT, "docs", "art-previews")
KITS = os.path.join(PREV, "sons-set-2026-12-24")
OUT = os.path.join(PREV, "sons-set-nos-videos-2026-12-25")
FFMPEG = os.environ.get("FFMPEG", "ffmpeg")
SR = 44100
SP, CU = "magias-set-2026-12-24/video/", "tambor-e-maldicoes-set-2026-12-24/video/"
NAMES = {"a": "Couro e Madeira", "b": "Trovão do Deserto", "c": "Festa do Tambor"}


def calls(start, end):
    """The block calls again and again, faster as its 3 s run out (set_curses_fx.gd, _pose_signal)."""
    out, t = [], start
    while t < end - 0.02:
        out.append((t, "boss_sinal"))
        t += 0.20 + 0.40 * max(0.0, 1.0 - (t - start + 0.22) / 3.0)
    return out


# The drum and the mallet begin before the blow: their files open with 0.36 s of creaking wood and 0.24 s of air.
SCENES = [
    ("copia", "Magia 1: Batida da Cópia", "Primeiro no nível 1, com uma pedra. Depois no nível 3, com duas.", SP + "copia-a.mp4",
     [(0.67, "copia_batida"), (1.43, "copia_vira"), (3.93, "copia_batida"), (4.06, "copia_batida"), (4.69, "copia_vira"), (4.82, "copia_vira")]),
    ("batucada", "Magia 2: Batucada", "As cinco quebras em seguida, cada uma com o som dela: Cintura, Eco, Areia, Pele e Onda.", SP + "batucada-seguida.mp4",
     [(0.30, "batucada_comeca"), (1.50, "quebra_aros"), (2.93, "quebra_eco"), (4.43, "quebra_areia"), (5.95, "quebra_pele"), (7.47, "quebra_onda"), (10.30, "batucada_acaba")]),
    ("tambor", "Magia 3: Bloco de Tambor", "Três pedras viram tambor, um toque rasga o couro, e dois matches levam os tambores.", CU + "tambor-magia.mp4",
     [(0.60, "tambor_vira"), (0.77, "tambor_vira"), (0.93, "tambor_vira"), (3.68, "tambor_batida"), (5.52, "tambor_match"), (7.52, "tambor_match")]),
    ("ritmo", "Magia 4: Ritmo", "Quatro toques. O segundo é um erro de propósito. Depois, dois matches com blocos musicais.", SP + "ritmo-a.mp4",
     [(0.05, "ritmo_acende"), (1.03, "ritmo_acerto_1"), (1.08, "ritmo_acende"), (1.66, "ritmo_erro"), (2.12, "ritmo_acende"), (3.10, "ritmo_acerto_2"),
      (3.13, "ritmo_acende"), (4.12, "ritmo_acerto_3"), (5.47, "batucada_comeca"), (6.93, "musical_match"), (8.53, "quebra_eco"), (8.53, "musical_match")]),
    ("m-tambor", "Maldição 1: Tambor", "O bloco vira o tambor dele e bate três vezes.", CU + "tambor-maldicao.mp4",
     [(1.78 - 0.36, "tambor_vira"), (5.53, "boss_batuque"), (9.53, "boss_batuque"), (13.53, "boss_batuque")]),
    ("m-sinal", "Maldição 2: Sinal", "O primeiro sinal é respondido. Os outros dois viram pedra.", CU + "sinal.mp4",
     [*calls(1.65, 3.72), *calls(3.88, 6.83), (6.83, "boss_pedra"), *calls(7.00, 9.87), (9.87, "boss_pedra")]),
    ("m-baqueta", "Maldição 3: Baqueta", "A baqueta bate embaixo da coluna.", CU + "baqueta.mp4", [(2.48 - 0.24, "boss_baqueta")]),
    ("m-ordem-certa", "Maldição 4: Ordem, certa", "Os três tons ensinam a ordem e se repetem até o toque. No fim, a ordem certa.", CU + "ordem-certa.mp4",
     [(1.70, "boss_ordem_1"), (2.30, "boss_ordem_2"), (2.90, "boss_ordem_3"), (3.78, "boss_ordem_1"), (4.04, "boss_ordem_2"), (4.30, "boss_ordem_3"),
      (5.06, "boss_ordem_1"), (5.89, "boss_ordem_2"), (6.73, "boss_ordem_3"), (6.90, "boss_ordem_certa")]),
    ("m-ordem-errada", "Maldição 4: Ordem, errada", "O primeiro toque já é no bloco errado.", CU + "ordem-errada.mp4",
     [(1.70, "boss_ordem_1"), (2.30, "boss_ordem_2"), (2.90, "boss_ordem_3"), (3.78, "boss_ordem_1"), (4.04, "boss_ordem_2"), (4.30, "boss_ordem_3"),
      (5.06, "boss_ordem_1"), (5.25, "boss_ordem_errada")]),
]


def part(kit, name):
    with wave.open(os.path.join(KITS, "audio", "%s_%s.wav" % (kit, name))) as w:
        assert (w.getnchannels(), w.getsampwidth(), w.getframerate()) == (1, 2, SR), name
        return np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float64) / 32768.0


def ff(*args):
    subprocess.run([FFMPEG, "-v", "error", "-y", *args], check=True)


def seconds(path):
    said = subprocess.run([FFMPEG, "-i", path], capture_output=True, text=True, encoding="utf8", errors="replace").stderr
    h, m, s = re.search(r"Duration: (\d+):(\d+):([\d.]+)", said).groups()
    return int(h) * 3600 + int(m) * 60 + float(s)


def render(only=()):
    os.makedirs(os.path.join(OUT, "video"), exist_ok=True)
    tmp = os.path.join(OUT, "video", "_")
    mixes, peak = {}, 0.0
    for sid, _t, _d, src, marks in SCENES:
        n = int(seconds(os.path.join(PREV, src)) * SR)
        for k in "abc":
            mix = np.zeros(n)
            for at, name in marks:
                p, i = part(k, name), int(at * SR)
                p = p[:max(0, n - i)]
                mix[i:i + len(p)] += p
            mixes[sid, k] = mix
            peak = max(peak, float(np.abs(mix).max()))
    chosen = [s for s in SCENES if not only or s[0] in only]
    gain = min(1.0, 0.89 / peak)          # the same for the 27 files: the three kits stay comparable
    print("peak %.2f, gain %.2f" % (peak, gain))
    for sid, _t, _d, src, _m in chosen:
        ff("-i", os.path.join(PREV, src), "-an", "-vf", "scale=480:-2", "-c:v", "libx264", "-crf", "25", "-preset", "medium", "-threads", "2", "-pix_fmt", "yuv420p", tmp + ".mp4")
        ff("-ss", "0.9", "-i", tmp + ".mp4", "-frames:v", "1", "-q:v", "4", os.path.join(OUT, "video", sid + ".jpg"))
        for k in "abc":
            with wave.open(tmp + ".wav", "wb") as w:
                w.setparams((1, 2, SR, 0, "NONE", ""))
                w.writeframes((mixes[sid, k] * gain * 32767).astype("<i2").tobytes())
            ff("-i", tmp + ".mp4", "-i", tmp + ".wav", "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", os.path.join(OUT, "video", "%s-%s.mp4" % (sid, k)))
    os.remove(tmp + ".mp4")
    os.remove(tmp + ".wav")


def page():
    old = open(os.path.join(KITS, "index.html"), encoding="utf8").read()
    css = re.search(r"<style>(.*?)</style>", old, re.S).group(1)
    parts = old[old.index("<h2>Um por um</h2>"):old.index("<h2>Como foram feitos</h2>")].replace('src="audio/', 'src="../sons-set-2026-12-24/audio/').replace("os aros giram", "a cintura aperta")
    about = dict(re.findall(r"<h3><b>([ABC])</b>[^<]*</h3><p>(.*?)</p>", old))
    css += """
.kits{display:grid;grid-template-columns:repeat(3,1fr);gap:24px}.kits p{margin:0}.pick{position:sticky;top:0;z-index:2;background:#efe3d3;padding:12px 0;display:flex;flex-wrap:wrap;gap:10px;border-bottom:3px solid #723d33}
.pick button{flex:1 1 180px;min-height:52px}.scenes{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:36px 24px;margin-top:24px}.scenes h3{font-size:20px}.scenes p{font-size:16px;line-height:1.4;margin:0 0 10px}
.scene{display:grid;grid-template-rows:auto 1fr auto}video{width:100%;display:block;background:#2c1a16}@media(max-width:860px){.scenes{grid-template-columns:repeat(2,minmax(0,1fr))}.kits{grid-template-columns:1fr}}@media(max-width:520px){.scenes{grid-template-columns:1fr}}"""
    h = ['<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Sons do Set nos vídeos</title><style>%s</style></head><body><main>' % css,
         '<h1>Sons do Set nos vídeos</h1><p class="lead">Os três kits de sons em cima dos vídeos que você já aprovou. Você escolheu o kit <b>B, Trovão do Deserto</b>, em 25/12. A e C ficam aqui só para comparar.</p>',
         '<div class="kits">%s</div>' % "".join("<div><h3><b>%s</b>%s</h3><p>%s</p></div>" % (k.upper(), NAMES[k], about[k.upper()]) for k in "abc"),
         "<h2>Assista com cada kit</h2><p>O botão troca o kit de todos os vídeos. Se um vídeo estiver tocando, ele continua do mesmo ponto com o outro kit. Aqui tocam só os sons do Set, sem a música e sem os outros sons do jogo.</p>",
         '<div class="pick" role="group" aria-label="Kit">%s</div>' % "".join('<button data-kit="%s" aria-pressed="false">%s: %s</button>' % (k, k.upper(), NAMES[k]) for k in "abc"),
         '<div class="scenes">']
    for sid, title, text, _s, _m in SCENES:
        h.append('<section class="scene"><h3>%s</h3><p>%s</p><video controls playsinline preload="none" poster="video/%s.jpg" data-id="%s" src="video/%s-a.mp4"></video></section>' % (title, text, sid, sid, sid))
    h.append("</div>" + parts)
    h.append("""<script>const $=s=>document.querySelectorAll(s);let one=new Audio(),last;const stop=()=>{one.pause();if(last)last.classList.remove('on')};
const hush=o=>$('audio,video').forEach(m=>m!==o&&m.pause());
$('audio,video').forEach(m=>m.addEventListener('play',()=>{stop();hush(m)}));
$('[data-p]').forEach(b=>b.onclick=()=>{stop();hush();one.src='../sons-set-2026-12-24/audio/'+b.dataset.p+'.wav';last=b;b.classList.add('on');one.onended=stop;one.play()});
const kit=k=>{$('[data-kit]').forEach(b=>{const y=b.dataset.kit===k;b.classList.toggle('on',y);b.setAttribute('aria-pressed',y)});
$('video').forEach(v=>{const at=v.currentTime,go=!v.paused&&!v.ended,src='video/'+v.dataset.id+'-'+k+'.mp4';if(v.getAttribute('src')===src)return;v.src=src;
if(go||(at>0&&!v.ended))v.addEventListener('loadedmetadata',()=>{v.currentTime=at;if(go)v.play()},{once:true});if(go)v.load()})};
$('[data-kit]').forEach(b=>b.onclick=()=>kit(b.dataset.kit));kit('b')</script></main></body></html>""")
    open(os.path.join(OUT, "index.html"), "w", encoding="utf8", newline="\n").write("\n".join(h))


if __name__ == "__main__":
    if "--page" not in sys.argv:
        render([a for a in sys.argv[1:] if not a.startswith("-")])
    page()
