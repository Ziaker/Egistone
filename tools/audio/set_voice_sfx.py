"""Voice of Set (creator, 2026-12-25): first "um Hehe! seguido de um som de batida", then "deixa só o hehe": no beat. It plays from a sequence of 4 on and when he casts as a boss.
Real laughs, never above 0.80 s (the creator's limit for the voice of Anubis).
  A  the laugh as recorded: open and mocking      B  another "hehe" of the same man, 4 semitones down      C  a laugh between the teeth, low
Sources (docs/art-previews/voz-set-2026-12-25/sources, HQ previews of Freesound, both CC0 1.0):
  fs610940.mp3  "Laugh 5.mp3", TheJaguar55, https://freesound.org/s/610940/
  fs818171.mp3  "Sadiquecat MKE600 - Laughing - Nervous laugh Hehe", Sadiquecat, https://freesound.org/s/818171/
Run: FFMPEG=... python tools/audio/set_voice_sfx.py [--page]"""
import os
import subprocess
import sys
import wave

import numpy as np
from scipy import signal

import make_set_sfx_videos as V
from set_sfx import carry, loudness

SR = 44100
OUT = os.path.join(V.PREV, "voz-set-2026-12-25")
LIMIT, LUFS = 0.80, -10.5
# source, [(start, end) of each "he"], semitones, seconds of each "he", saturation
OPTIONS = {
    "a": ("Deboche aberto", "Riso solto e claro, com o primeiro “He” mais alto. O mais alegre e o mais fácil de ouvir.", "fs610940.mp3", [(3.968, 4.165), (4.285, 4.395)], 0.0, (0.0, 0.235), 1.4),
    "b": ("Riso do deus", "O mesmo homem, com a voz mais grave: os dois “He” são curtos e iguais. Soa maior e mais ameaçador.", "fs610940.mp3", [(2.92, 3.02), (3.085, 3.19)], -4.0, (0.0, 0.20), 1.8),
    "c": ("Entre os dentes", "Riso baixo, de boca quase fechada. O mais contido, e o que mais some com outros sons por cima.", "fs818171.mp3", [(0.085, 0.215), (0.225, 0.345)], 0.0, (0.0, 0.175), 3.0),
}


def source(name):
    raw = subprocess.run([V.FFMPEG, "-v", "error", "-i", os.path.join(OUT, "sources", name), "-ac", "1", "-ar", str(SR), "-f", "s16le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<i2") / 32768.0


def make(key):
    _n, _t, src, cuts, semi, at, drive = OPTIONS[key]
    x, out = source(src), np.zeros(int(LIMIT * SR))
    for (a, b), t in zip(cuts, at):
        y = x[int(a * SR):int(b * SR)]
        if semi:
            y = signal.resample(y, int(len(y) * 2.0 ** (-semi / 12.0)))
        y = signal.sosfilt(signal.butter(2, 85.0, "high", fs=SR, output="sos"), y)
        n, m = int(0.006 * SR), int(0.022 * SR)
        y[:n] *= np.linspace(0, 1, n)
        y[-m:] *= np.linspace(1, 0, m)
        y = np.tanh(drive * y / np.abs(y).max()) / np.tanh(drive)
        i = int(t * SR)
        out[i:i + len(y)] += 0.80 * y
    if key == "c":
        out = carry(out) * np.abs(out).max()          # its low laugh would vanish on a phone speaker
    out = out[:np.flatnonzero(np.abs(out) > 1e-4)[-1] + 1]
    g = 1.0
    for _ in range(12):                                # up to the loudness of the other voices, the peaks rounded off
        y = 0.89 * np.tanh(g * out / 0.89)
        g *= 10.0 ** ((LUFS - loudness(y)) / 20.0)
    assert len(y) / SR <= LIMIT
    return y


def save(path, y):
    with wave.open(path, "wb") as w:
        w.setparams((1, 2, SR, 0, "NONE", ""))
        w.writeframes((np.clip(y, -1, 1) * 32767).astype("<i2").tobytes())


# the second of the video in which the voice comes in: the 4th and 5th matches in a row; the moment the boss casts
SHOW = [("batucada", "Combo", "A voz sai no quarto match seguido e outra vez no quinto.", (5.95, 7.47)),
        ("m-baqueta", "Boss: Baqueta", "A voz sai quando o Set lança a maldição.", (1.07,)),
        ("m-tambor", "Boss: Tambor", "A voz sai no lançamento. As três batidas do tambor vêm depois.", (1.07,))]


def render():
    os.makedirs(os.path.join(OUT, "audio"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "video"), exist_ok=True)
    voices = {k: make(k) for k in OPTIONS}
    for k, y in voices.items():
        save(os.path.join(OUT, "audio", "set_voz_%s.wav" % k), y)
        print(k, "%.3f s, %.1f LUFS, peak %.2f, rms %.3f" % (len(y) / SR, loudness(y), np.abs(y).max(), np.sqrt((y ** 2).mean())))
    with wave.open(os.path.join(V.ROOT, "assets", "audio", "duat", "anubis_duat_cast.wav")) as w:
        ch = w.getnchannels()
        cast = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, ch).mean(1) / 32768.0 * 10 ** (-3 / 20)
        assert w.getframerate() == SR
    tmp = os.path.join(OUT, "video", "_.wav")
    for sid, _t, _d, at in SHOW:
        base = os.path.join(V.OUT, "video", sid + "-b.mp4")
        n, marks = int(V.seconds(base) * SR), next(s[4] for s in V.SCENES if s[0] == sid)
        for k, y in voices.items():
            mix = np.zeros(n)
            for t, p in [(t, V.part("b", name)) for t, name in marks] + [(t, y) for t in at] + ([(at[0], cast)] if sid[0] == "m" else []):
                i = int(t * SR)
                p = p[:n - i]
                mix[i:i + len(p)] += p
            over = np.abs(mix).max()
            save(tmp, mix if over <= 0.95 else np.where(np.abs(mix) < 0.7, mix, np.sign(mix) * (0.7 + 0.25 * np.tanh((np.abs(mix) - 0.7) / 0.25))))
            V.ff("-i", base, "-i", tmp, "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", os.path.join(OUT, "video", "%s-%s.mp4" % (sid, k)))
        V.ff("-ss", str(at[0] + 0.5), "-i", base, "-frames:v", "1", "-q:v", "4", os.path.join(OUT, "video", sid + ".jpg"))
    os.remove(tmp)


CSS = """*{box-sizing:border-box}body{margin:0;background:#efe3d3;color:#2c1a16;font:17px/1.55 Georgia,serif}main{max-width:1040px;margin:auto;padding:44px 28px 80px}
h1{font-size:clamp(32px,4.4vw,50px);line-height:1.08;margin:0 0 14px;font-weight:600}h2{font-size:28px;line-height:1.15;margin:52px 0 10px;padding-top:22px;border-top:3px solid #723d33;font-weight:600}h2 b{color:#fff;background:#723d33;padding:0 13px 2px;margin-right:12px}
h3{font-size:19px;margin:0 0 4px;font-weight:600}p{margin:0 0 14px;max-width:70ch}.lead{font-size:20px;line-height:1.5}audio{width:100%;display:block;margin:10px 0 24px}video{width:100%;display:block;background:#2c1a16}
.row{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:24px}.row section{display:grid;grid-template-rows:auto 1fr auto}.row p{font-size:16px;line-height:1.4;margin:0 0 10px}@media(max-width:640px){main{padding:28px 16px 60px}.row{grid-template-columns:1fr}}"""


def page():
    h = ['<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Voz do Set: Hehe!</title><style>%s</style></head><body><main>' % CSS,
         "<h1>Voz do Set: “Hehe!”</h1>",
         '<p class="lead">Três risos de verdade, agora sem a batida no fim. Todos têm menos de meio segundo. Falta você escolher um.</p>',
         "<p>Nos vídeos tocam só os sons do Set e, nas maldições, o som de lançamento que o jogo já usa. A música e os outros sons do jogo ficaram de fora.</p>"]
    for k, o in OPTIONS.items():
        h.append('<h2><b>%s</b>%s</h2><p>%s</p><audio controls preload="metadata" src="audio/set_voz_%s.wav"></audio><div class="row">' % (k.upper(), o[0], o[1], k))
        for sid, title, text, _at in SHOW:
            h.append('<section><h3>%s</h3><p>%s</p><video controls playsinline preload="none" poster="video/%s.jpg" src="video/%s-%s.mp4"></video></section>' % (title, text, sid, sid, k))
        h.append("</div>")
    h.append("""<script>const m=document.querySelectorAll('audio,video');m.forEach(a=>a.addEventListener('play',()=>m.forEach(o=>o!==a&&o.pause())))</script></main></body></html>""")
    open(os.path.join(OUT, "index.html"), "w", encoding="utf8", newline="\n").write("\n".join(h))


if __name__ == "__main__":
    if "--page" not in sys.argv:
        render()
    page()
