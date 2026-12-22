"""Builds the title ambience from the recordings listed in docs/audio-credits.md (plus the synthesized flame hum).
usage: python ambience_build.py <folder with the source files> <output folder>
Every loop is cut longer than needed and its tail is cross-faded (equal power) into its head, so the loop point is
sample-continuous."""
import subprocess, sys, os
import numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt
SR = 44100
SRC, OUT = sys.argv[1], sys.argv[2]

def load(name, start=0., dur=None):
    a = ['ffmpeg', '-v', 'error', '-ss', str(start)] + (['-t', str(dur)] if dur else []) + ['-i', os.path.join(SRC, name), '-ac', '2', '-ar', str(SR), '-f', 'f32le', '-']
    return np.frombuffer(subprocess.run(a, capture_output=True, check=True).stdout, np.float32).reshape(-1, 2).astype(np.float64)

def filt(x, kind, f, order=2): return sosfiltfilt(butter(order, f, kind, fs=SR, output='sos'), x, axis=0)

def loudness(x):
    """BS.1770 K-weighted loudness, ungated (steady beds)"""
    from scipy.signal import lfilter
    y = lfilter([1.53512485958697, -2.69169618940638, 1.19839281085285], [1., -1.69065929318241, .73248077421585], x, axis=0)
    y = lfilter([1., -2., 1.], [1., -1.99004745483398, .99007225036621], y, axis=0)
    return -0.691 + 10 * np.log10((y ** 2).mean(0).sum() + 1e-12)

def level(x, slow=.35, depth=.6):
    """evens out passing swells: slow gain ride towards the median level"""
    n = int(SR * .05); e = np.sqrt(np.convolve((x ** 2).mean(1), np.ones(n) / n, 'same') + 1e-12)
    e = sosfiltfilt(butter(1, slow, 'low', fs=SR, output='sos'), np.log(e)); g = np.exp((np.median(e) - e) * depth)
    return x * g[:, None]

def tame(x, k=3.2):
    """soft ceiling for isolated knocks, relative to the bed"""
    r = np.sqrt((x ** 2).mean()) * k; return np.tanh(x / r) * r

def loop(x, secs, xf=3.0):
    n, m = int(secs * SR), int(xf * SR); assert len(x) >= n + m, (len(x) / SR, secs)
    y = x[:n + m].copy(); t = np.linspace(0, np.pi / 2, m)[:, None]
    head = y[:m] * np.sin(t) + y[n:n + m] * np.cos(t); y = y[:n]; y[:m] = head
    return y

def best_cut(x, name, q, tries=48):
    """The codec rounds the two ends of a file on its own, which can leave a tiny step at the loop point. The loop is
    circular, so it may start anywhere: encode it from several starts, decode, keep the one with the smoothest join."""
    from concurrent.futures import ThreadPoolExecutor
    def enc(r):
        y = np.roll(x, -r, axis=0); c = ['-f', 'f32le', '-ar', str(SR), '-ac', '2']
        o = subprocess.run(['ffmpeg', '-v', 'error', *c, '-i', '-', '-c:a', 'libvorbis', '-q:a', str(q), '-f', 'ogg', '-'], input=y.astype(np.float32).tobytes(), capture_output=True, check=True).stdout
        z = np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', '-', *c, '-'], input=o, capture_output=True, check=True).stdout, np.float32).reshape(-1, 2)
        assert len(z) == len(x); w = np.concatenate([z[-6:], z[:6]]); return np.abs(np.diff(w, 2, axis=0)).max(), r
    with ThreadPoolExecutor(6) as e: b = sorted(e.map(enc, np.random.default_rng(1).integers(0, len(x), tries)))
    print(f'  {name}: join step {b[-1][0]:.5f} worst -> {b[0][0]:.5f} chosen'); return np.roll(x, -b[0][1], axis=0)

def declick(x, k=9., r=5):
    """single-sample ticks of the recordings: found against their own 20 ms neighbourhood, bridged with a straight line"""
    y = x.copy(); w = int(.02 * SR); n = 0
    for _ in range(3):
        d = np.abs(np.diff(y, 2, axis=0)).max(1); e = np.sqrt(np.convolve(d ** 2, np.ones(w) / w, 'same')) + 1e-7
        idx = np.where((d / e > k) & (d > 2e-3))[0] + 1
        if not len(idx): break
        for g in np.split(idx, np.where(np.diff(idx) > r)[0] + 1):
            a, b = max(0, g[0] - r), min(len(y) - 1, g[-1] + r); n += 1
            y[a:b + 1] = y[a] + (y[b] - y[a]) * np.linspace(0, 1, b - a + 1)[:, None]
    print('  ticks removed:', n); return y

def write(x, name, lufs, q=5, peak=.7, pick_cut=False):
    if 'ave' not in name and 'grilo' not in name: x = declick(x)
    x = x * 10 ** ((lufs - loudness(x)) / 20)
    if abs(x).max() > peak: x = np.tanh(x / peak * .98) * peak
    if pick_cut:
        x = best_cut(x, name, q)
    p = subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '2', '-i', '-', '-c:a', 'libvorbis', '-q:a', str(q), os.path.join(OUT, name)], input=x.astype(np.float32).tobytes(), check=True)
    print(f'{name:16s} {len(x)/SR:6.2f}s  {loudness(x):6.1f} LUFS  peak {20*np.log10(abs(x).max()):5.1f} dB  seam jump {abs(x[0]-x[-1]).max():.5f} (typical step {np.abs(np.diff(x,axis=0)).mean():.5f})')

which = set(sys.argv[3:])
def want(n): return not which or n in which

if want('ra_agua'):      # small slaps against a gondola's hull
    x = load('843242.mp3', 92, 50); x = filt(x, 'highpass', 170); x = filt(x, 'lowpass', 5200, 1)
    write(loop(tame(level(x), 4.), 41.), 'ra_agua.ogg', -23)
if want('ra_brisa'):     # the Chergui, a hot wind recorded in Agadir
    x = load('718973.mp3', 28, 40); x = filt(x, 'highpass', 120); x = filt(x, 'lowpass', 2600, 1)
    write(loop(level(x), 29.), 'ra_brisa.ogg', -23, 5, pick_cut=True)
if want('areia'):        # sandstorm body + poured sand for the grains
    a = filt(load('438877.mp3', 8, 24), 'bandpass', [500, 5200], 1); b = load('627070.mp3', 24.6, 8.6); b = level(filt(b, 'highpass', 2400), 1., .8)
    m = int(1.2 * SR); g = b.copy(); t = np.linspace(0, np.pi / 2, m)[:, None]
    while len(g) < 22 * SR: g = np.concatenate([g[:-m], g[-m:] * np.cos(t) + b[:m] * np.sin(t), b[m:]])
    n = min(len(a), len(g)); a, g = a[:n], g[:n]
    x = a / np.sqrt((a ** 2).mean()) + .55 * g / np.sqrt((g ** 2).mean())
    write(loop(tame(x, 3.), 17.), 'areia.ogg', -23)
if want('an_agua'):      # small lake waves, close, rounded off for a still night
    x = load('518467.mp3', 1, 58); x = filt(x, 'highpass', 150); x = filt(x, 'lowpass', 2400, 1)
    write(loop(tame(level(x, .12, .55), 3.4), 47., 5.), 'an_agua.ogg', -23)
if want('an_brisa'):     # cold, low wind
    x = load('117136.mp3', 3, 52); x = filt(x, 'highpass', 70); x = filt(x, 'lowpass', 520, 2)
    write(loop(tame(level(x), 3.), 37., 4.), 'an_brisa.ogg', -23, 5, pick_cut=True)
if want('an_chama'):     # ethereal hum of the blue flame: synthesized, partials with whole cycles in the loop
    L = 19.; n = int(L * SR); t = np.arange(n) / SR; q = lambda f: round(f * L) / L; rng = np.random.default_rng(4); x = np.zeros((n, 2))
    for f, a in ((110., .9), (164.8, .55), (220.4, .5), (277.6, .16), (329.6, .22), (440.7, .10), (659.3, .035)):
        for c in (0, 1):
            fm = q(f * (1 + (.0011 if c else -.0011))); am = .62 + .38 * np.sin(2 * np.pi * q(.05 + .13 * rng.random()) * t + rng.random() * 6.28)
            x[:, c] += a * am * np.sin(2 * np.pi * fm * t + 1.1 * np.sin(2 * np.pi * q(.21) * t + rng.random() * 6.28) + rng.random() * 6.28)
    w = np.fft.rfft(rng.standard_normal((n, 2)), axis=0); fr = np.fft.rfftfreq(n, 1 / SR)[:, None]
    air = np.fft.irfft(w * np.exp(-((np.log2(np.maximum(fr, 1) / 620.)) / .55) ** 2), n, axis=0); air /= air.std()
    x = x / x.std() + .20 * air * (1 + .35 * np.sin(2 * np.pi * q(3.1) * t)[:, None])
    write(x, 'an_chama.ogg', -23, 5, pick_cut=True)

def far(x, wet=.8, lp=2600, seed=1):
    """distance: air absorption + diffuse open-air tail"""
    x = filt(x, 'lowpass', lp, 1); rng = np.random.default_rng(seed); n = int(1.3 * SR); t = np.arange(n) / SR
    ir = rng.standard_normal((n, 2)) * np.exp(-t / .30)[:, None] * (1 - np.exp(-t / .02))[:, None]; ir = filt(ir, 'bandpass', [350, 2300], 1); ir /= np.sqrt((ir ** 2).sum(0))
    N = len(x) + n; y = np.fft.irfft(np.fft.rfft(x, N, axis=0) * np.fft.rfft(ir, N, axis=0), N, axis=0) * wet
    y[:len(x)] += x * (1 - wet); return y
def clip(name, a, d, hp, fade=.05):
    x = load(name, a, d); x = x.mean(1, keepdims=True).repeat(2, 1); x = filt(x, 'highpass', hp, 3); k = int(fade * SR)
    x[:k] *= np.linspace(0, 1, k)[:, None] ** 2; x[-k:] *= np.linspace(1, 0, k)[:, None] ** 2; return x
def pan(x, p): return x * np.array([np.cos((p + 1) * np.pi / 4), np.sin((p + 1) * np.pi / 4)]) * 1.414
CALLS = {}
cf = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'title_ambience_calls.json')
if os.path.exists(cf):
    import json; CALLS = json.load(open(cf))
for out, c in CALLS.items():
    if want(out.split('.')[0]):
        x = clip(c['src'], c['at'], c['dur'], c['hp'], c.get('fade', .05)); x = pan(far(x, c['wet'], c['lp']), c['pan'])
        k = int(.25 * SR); x[-k:] *= np.linspace(1, 0, k)[:, None]
        write(x, out, c['lufs'])
