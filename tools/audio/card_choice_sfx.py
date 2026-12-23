"""Sounds of the card-choice screen (Egistone, 2026-12-22, scripts/ui/choice_board.gd).

Creator: "animadas e com audio criado específico para elas"; and, as the screen interrupts a run, "não devia assustar o jogador durante o
jogo" (2026-12-23): until the pick no sound is louder than the play it interrupts, and the first one swells instead of hitting.
Paper, an ink stamp and a thumb piano: every card is torn paper laid on the poster, 0.07 s later its emblem is stamped on it, and the stamp
rings with the card's own note.
  open      the big sheet is unrolled slowly from the top, 0 to 0.75 s, and its foot comes to rest
  god       the portrait is laid on the sheet at 0, and the lowest tongue (A4) hums
  title     the ribbon runs out in 0.26 s, higher and higher, and its two tails flick as it stops
  card_1..3 paper at 0, stamp and note at 0.07: A5, D6, E6
  curse     the same with a wide heavy paper; the note is a low E5 with loose rings that rattle on it
  touch     a fingertip, the card's note under the finger, and the corner of the paper comes up
  back      the paper lies down again and shuts the note
  pick      the card snaps off and its note rings with the octave
  away      0.04 s after pick: the other cards come unstuck at 0 and 0.05 and flutter down, while drops of ink spread, bigger and bigger, until
            0.31 s after the pick
  level     the big stamp at 0, on four tongues at once, A4 E5 A5 E6; the wet ink lets go at 0.12; gold sparks
  close     the sheet peels off from the foot up; the card lands on the HUD at 0.30, with a high A
The game plays touch, back and pick transposed to the note of each card: they are written on A5, the note of card_1, and hold nothing that
has to stay on the clock (a transposed file also runs faster or slower), so the drops of ink are in away.

Synthesized from scratch, no samples, in A minor pentatonic like the matches and the music. 44.1 kHz mono 16 bit. Paper is a crowd of tiny
breaks, never filtered noise, with the energies and gaps measured in torn and crumpled paper (Salminen, Tolvanen and Alava 2002; Houle and
Sethna 1996); a tongue is its note and one overtone at 5.3 to 5.9 times it (Chapman 2006), and here also its octave and,
in the cards and pick, a neighbour that beats with it, or it would ring like a test tone. Sources: captures/cc/research.json, key "som".
Writes docs/art-previews/escolha-carta-2026-12-22/audio/choice_<part>.wav. Awaiting the creator's judgment.
Run: python tools/audio/card_choice_sfx.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from results_sfx import (A4, A5, A6, D6, E4, E5, E6, ROOT, SR, add_at, fade_edges, hp, loudness, lp, n_of, normalize, sat, signal, silence, thud, write_wav)

OUT = os.path.join(ROOT, "docs", "art-previews", "escolha-carta-2026-12-22", "audio")
D7, E7, A7 = 2349.32, 2637.02, 3520.0
STAMP = 0.07                                # s from the paper to the stamp of its emblem
UNROLL, RIBBON, LAND = 0.75, 0.26, 0.30     # s: open, title, close
AWAY, FLOOD = 0.04, 0.31                    # s after the pick: away starts, the last drop of ink falls


def lay(x, layer, at, db):
    """Adds a layer by how loud it sounds, in dB against the part's main layer (0), not by its peak: paper is all peaks."""
    add_at(x, layer, at, 10.0 ** ((db - loudness(layer)) / 20.0))


# ---------------------------------------------------------------- paper
def strengths(rng, n, beta=1.35, low=0.001):
    """How hard each fibre breaks: energies as E^-beta over three decades (measured: 1.25 torn, 1.3 to 1.6 crumpled)."""
    a = 1.0 - beta
    return np.sqrt((low ** a + rng.random(n) * (1.0 - low ** a)) ** (1.0 / a))


def instants(rng, sec, rate):
    """When they break: gaps spread evenly on a log scale over a factor of 58, as measured. rate(u): breaks a second along the way."""
    at, t = [], 0.0
    while True:
        t += 0.0713 * 58.0 ** rng.random() / rate(t / sec)
        if t >= sec:
            return np.array(at)
        at.append(t)


def snaps(rng, sec, at, amp, pitch, ring=0.0009, spread=0.40, wet=0.0):
    """One break per instant: the sheet answers on four tones at once for about a millisecond. wet: the film of ink pulls the tone up."""
    n = len(at)
    t = np.arange(n_of(ring * 9.0)) / SR
    r = np.stack([np.ones(n), rng.uniform(1.25, 1.9, n), rng.uniform(2.0, 3.1, n), rng.uniform(0.40, 0.68, n)], 1)
    f = (pitch * np.exp(spread * rng.standard_normal(n)))[:, None] * r
    tau = ring * rng.uniform(0.6, 1.8, (n, 4)) / np.sqrt(r)
    ph = 2.0 * np.pi * (f[..., None] * t * (1.0 + wet * t / (ring * 9.0)) + rng.random((n, 4, 1)))
    y = (np.array([1.0, 0.65, 0.35, 0.75])[:, None] * np.sin(ph) * np.exp(-t / tau[..., None])).sum(1) * (1.0 - np.exp(-t / 0.00006))
    x = np.zeros(n_of(sec) + len(t))
    np.add.at(x, np.round(at * SR).astype(int)[:, None] + np.arange(len(t)), y * amp[:, None])
    return x[:n_of(sec)]


def clumps(rng, at, db=4.0):
    """Fibres lie in clumps, so the sheet gives way unevenly, 10 to 40 times a second."""
    g = rng.normal(0.0, db, int(at[-1] / 0.018) + 2)
    return 10.0 ** (np.interp(at / 0.018, np.arange(len(g)), g) / 20.0)


def pat(rng, n, width, f, ring=0.0012):
    """Something soft lands: `n` small touches within a few times `width` seconds."""
    at = np.sort(np.abs(rng.normal(0.0, width, n)))
    return snaps(rng, 0.03 + 4.0 * width, at, rng.uniform(0.2, 1.0, n) * np.exp(-at / (2.0 * width)), np.full(n, f), ring, 0.45)


def run(rng, sec, rate, pitch, pull, ring=0.0008, beta=1.4):
    """Paper on the move for `sec` seconds. rate, pitch and pull (strength) follow the way, 0 to 1."""
    at = instants(rng, sec, rate)
    u = at / sec
    return snaps(rng, sec + 0.02, at, strengths(rng, len(at), beta) * clumps(rng, at, 3.0) * pull(u), pitch(u), ring)


def slap(rng, big=1.0, crumbs=-10.0):
    """A torn sheet closes on the poster: the front crosses it in a few milliseconds, the poster answers, the wrinkles settle."""
    x = silence(0.26)
    n = 300
    at = np.sort(rng.exponential(0.0042 * big, n))
    lay(x, snaps(rng, 0.09, at, strengths(rng, n, 1.2, 0.02) * np.exp(-at / (0.011 * big)), np.full(n, 1900.0 / big ** 0.7), 0.0011, 0.5), 0.0, 0.0)
    lay(x, board(rng, 330.0 / big, 120.0 / big, 30, 0.050, 0.0003), 0.0, -7.0)
    at = np.sort(rng.exponential(0.035, 60))
    at = at[at < 0.20]
    lay(x, snaps(rng, 0.24, at, strengths(rng, len(at), 1.45) * np.exp(-at / 0.05), np.full(len(at), 2100.0 / big ** 0.7)), 0.010, crumbs)
    return x


def flap(rng, f=1250.0, width=0.007):
    """A loose piece of paper beats the air once."""
    n = 110
    at = np.sort(np.clip(rng.normal(2.5 * width, width, n), 0.0, 6.0 * width))
    x = snaps(rng, 0.03 + 7.0 * width, at, strengths(rng, n, 1.5, 0.01), np.full(n, f), 0.0010, 0.45)
    lay(x, thud(0.08, 300.0, 190.0, 0.014, attack=0.005), 1.5 * width, loudness(x) - 7.0)
    return x


def unstick(rng, f=2000.0, rest=0.028):
    """Paper pulled off the poster: the edge gives first and hard, then the rest follows in `rest` seconds, quicker and higher."""
    at = np.sort(np.concatenate([rng.exponential(0.0010, 26), 0.004 + rest * rng.random(int(2500 * rest)) ** 0.7]))
    amp = strengths(rng, len(at), 1.25, 0.01) * np.where(at < 0.004, 1.6, 0.55 + 6.0 * at)
    return snaps(rng, 0.06, at, amp, f * (1.0 + 18.0 * at), 0.0009, 0.38)


# ---------------------------------------------------------------- ink, wood, thumb piano
def board(rng, lo, gap, count, loss=0.045, touch=0.00025):
    """Card or wood, struck: bending modes crowd evenly up the scale, each dies in 1 / (pi f loss) s, and a small sheet hardly radiates
    the low ones. touch: s of contact, the longer the duller."""
    f = lo + gap * (np.arange(count) + rng.uniform(-0.35, 0.35, count))
    a = rng.uniform(0.6, 1.0, count) * rng.choice([-1.0, 1.0], count) * f / (f + 700.0) / (1.0 + (2.2 * f * touch) ** 2)
    t = np.arange(n_of(0.16))[:, None] / SR
    return np.sum(a * np.sin(2.0 * np.pi * f * t) * np.exp(-t * np.pi * f * loss), axis=1) * (1.0 - np.exp(-t[:, 0] / 0.00012))


def sticky(rng, n, sec, lo, hi):
    """Wet ink lets go: films that stretch and break, each one with a rising tone, quicker and higher towards the end."""
    at = sec * np.sort(rng.random(n)) ** 0.8
    return snaps(rng, sec + 0.03, at, strengths(rng, n, 1.3, 0.05), lo + (hi - lo) * at / sec, 0.0022, 0.30, wet=0.45)


def drop(f, tau):
    """One drop of ink: a bubble closes under it, and its tone climbs while it dies."""
    t = np.arange(n_of(7.0 * tau)) / SR
    return np.sin(2.0 * np.pi * f * (t + 0.10 * t * t / tau)) * np.exp(-t / tau) * (1.0 - np.exp(-t / 0.0006))


def stamp(rng, big=1.0, ink=0.035):
    """An ink stamp: soft rubber under a block of wood lands, and `ink` seconds later the wet ink lets go of it."""
    x = silence(0.26)
    lay(x, sat(board(rng, 420.0 / big, 105.0 / big, 30, 0.036, 0.00035), 1.6), 0.0, 0.0)
    lay(x, thud(0.16, 240.0 / big, 140.0 / big, 0.020 * big), 0.0, -9.0)
    lay(x, pat(rng, 40, 0.0016 * big, 1000.0 / big ** 0.5, 0.0014), 0.0, -7.0)                  # the ink is pressed out
    lay(x, sticky(rng, int(20 * big), 0.026 * big, 1100.0, 2100.0), ink, -13.0)
    return x


def tongue(f, tau, over=0.28, r=5.6, twin=0.0):
    """A steel tongue let go by the thumb: the note, a hair sharp at first, its octave, which the box holds almost as long, and high overtones,
    half of them gone in 25 ms and the rest in 60. twin: how much its neighbour, 10 cents sharper, sounds along, so that the note beats slowly."""
    t = np.arange(n_of(min(6.0 * tau, 1.0))) / SR
    ph = 2.0 * np.pi * f * (t + 0.00005 * (1.0 - np.exp(-t / 0.012)))
    x = np.sin(ph) * (0.40 * np.exp(-t / (0.28 * tau)) + 0.60 * np.exp(-t / tau)) + 0.33 * np.sin(2.0 * ph) * np.exp(-t / (0.9 * tau))
    x += twin * np.sin(1.006 * ph) * np.exp(-t / tau)
    x += over * np.sin(2.0 * np.pi * f * r * t) * 0.5 * (np.exp(-t / min(0.022, 0.3 * tau)) + np.exp(-t / min(0.055, 0.6 * tau)))
    if f * 11.7 < 15000.0:
        x += 0.04 * np.sin(2.0 * np.pi * f * 11.7 * t) * np.exp(-t / 0.009)
    return x * (1.0 - np.exp(-t / 0.0007))


def rattle(f, tau):
    """Two loose rings lie on the tongue. Every swing throws them up and they fall back on it, out of step at first, once a swing later on,
    until the swing is weaker than their weight and they lie still."""
    n = n_of(tau * 2.8)
    w = 2.0 * np.pi * f / SR
    x = np.zeros(n)
    for weight, bounce, modes in ((0.09, 0.40, (1430.0, 2180.0, 3370.0)), (0.17, 0.25, (1760.0, 2640.0, 4120.0))):
        z, v, hits = 0.0, 0.0, np.zeros(n)
        for i in range(n):
            g = np.exp(-i / SR / tau)
            y, vy = g * np.sin(w * i), g * w * np.cos(w * i)
            v -= weight * w * w
            z += v
            if z <= y:
                if v < vy:
                    hits[i] = (vy - v) * g ** 0.8
                    v = vy + bounce * (vy - v)
                z = y
        x += sum(k * signal.lfilter(*signal.iirpeak(m, q, fs=SR), hits) for m, q, k in zip(modes, (13.0, 16.0, 18.0), (1.0, 0.8, 0.4)))
    return x


def _wall():
    """The poster and the wall behind it: a few early echoes and 30 ms of a small dry room."""
    rng = np.random.default_rng(3)
    t = np.arange(n_of(0.14)) / SR
    ir = lp(hp(rng.standard_normal(len(t)) * np.exp(-t / 0.030), 300.0), 4200.0)
    ir *= 0.10 / np.sqrt(np.sum(ir ** 2))
    for d, g in ((0.0019, 0.15), (0.0034, -0.10), (0.0061, 0.08), (0.0098, -0.05)):
        ir[n_of(d)] += g
    return ir


WALL = _wall()


def done(x, fout=0.06):
    return fade_edges(hp(x + signal.fftconvolve(x, WALL)[:len(x)], 45.0), fin=0.0003, fout=fout)


# ---------------------------------------------------------------- the moments
def open_(rng):
    """The hand lets the roll go little by little, as the sheet on the screen; it limps a little at each of its six turns."""
    x = silence(0.95)
    speed = lambda u: 0.06 + 0.94 * np.sin(np.pi * np.clip(u, 0.0, 1.0)) ** 1.2
    lay(x, run(rng, UNROLL, lambda u: 3600.0 * speed(u), lambda u: 1050.0 + 900.0 * speed(u), lambda u: speed(u) * (0.65 + 0.35 * np.cos(12.0 * np.pi * u)), 0.0010, 1.45), 0.0, 0.0)
    lay(x, flap(rng, 950.0, 0.009), UNROLL - 0.03, -10.0)
    return done(x, 0.10)


def god(rng):
    x = silence(0.58)
    lay(x, pat(rng, 220, 0.010, 1150.0, 0.0014), 0.0, 0.0)                                      # a big soft sheet, laid down by hand
    lay(x, thud(0.22, 190.0, 92.0, 0.040, attack=0.006), 0.0, -8.0)
    lay(x, tongue(A4, 0.17, 0.12), 0.010, 1.5)
    lay(x, tongue(E5, 0.14, 0.05, 5.3), 0.016, -3.0)
    lay(x, tongue(A5, 0.11, 0.04, 5.86), 0.022, -4.0)
    return done(x, 0.10)


def title(rng):
    x = silence(0.38)
    lay(x, unstick(rng, 3300.0), 0.0, 0.0)                                                      # it jumps out of its fold
    lay(x, run(rng, RIBBON, lambda u: 2600.0 + 3400.0 * u, lambda u: 1700.0 + 1600.0 * u, lambda u: 0.45 + 0.55 * u), 0.0, 0.0)
    for at, db in ((RIBBON - 0.045, -2.0), (RIBBON - 0.010, -5.0)):
        lay(x, pat(rng, 30, 0.0022, 2500.0, 0.0010), at, db)
    return done(x)


def card(rng, i):
    x = silence(0.56)
    lay(x, slap(rng, 0.92 - 0.05 * i), 0.0, -3.0)
    lay(x, stamp(rng, 0.95 - 0.05 * i), STAMP, 0.0)
    lay(x, tongue([A5, D6, E6][i], 0.15, [0.18, 0.26, 0.26][i], [5.86, 5.6, 5.5][i], 0.25), STAMP + 0.001, 1.0)
    return done(x)


def curse(rng):
    x = silence(0.60)
    lay(x, slap(rng, 1.7, -12.0), 0.0, -3.0)
    lay(x, stamp(rng, 1.35), STAMP, 0.0)
    lay(x, tongue(E5, 0.17, 0.30, 5.3), STAMP + 0.001, 0.0)
    lay(x, tongue(E4, 0.17, 0.0), STAMP + 0.001, -6.0)
    lay(x, sat(rattle(E4, 0.16), 1.6), STAMP + 0.002, -3.0)
    return done(x)


def touch(rng):
    x = silence(0.155)
    lay(x, pat(rng, 40, 0.0018, 1500.0), 0.0, -3.0)
    lay(x, tongue(A5, 0.034, 0.12, 5.86), 0.001, 0.0)
    lay(x, run(rng, 0.075, lambda u: 2200.0 + 2600.0 * u, lambda u: 1500.0 + 1400.0 * u, lambda u: np.sin(np.pi * u ** 0.8)), 0.030, -9.0)
    return done(x, 0.03)


def back(rng):
    x = silence(0.155)
    lay(x, run(rng, 0.060, lambda u: 4200.0 - 2200.0 * u, lambda u: 2200.0 - 900.0 * u, lambda u: 1.0 - 0.6 * u), 0.0, 0.0)
    lay(x, pat(rng, 50, 0.0022, 1100.0, 0.0014), 0.052, 0.0)
    lay(x, tongue(A5, 0.014, 0.06, 5.86), 0.053, -2.0)
    return done(x, 0.03)


def pick(rng):
    x = silence(0.58)
    lay(x, unstick(rng, 1700.0, 0.016), 0.0, 0.0)
    lay(x, board(rng, 620.0, 190.0, 24, 0.042, 0.00015), 0.0, 0.0)                              # the stiff card springs back
    lay(x, thud(0.14, 260.0, 150.0, 0.026), 0.0, -3.0)
    x = sat(x, 3.5)
    snap = loudness(x)
    lay(x, tongue(A5, 0.12, 0.20, 5.86, 0.25), 0.001, snap + 2.0)
    lay(x, tongue(A6, 0.08, 0.10, 5.5), 0.002, snap - 5.0)
    return done(x)


def away(rng):
    x = silence(0.50)
    for at, f, db in ((0.0, 2500.0, 2.5), (0.05, 2050.0, 0.0)):
        lay(x, unstick(rng, f), at, db)
        lay(x, board(rng, 700.0, 230.0, 18, 0.045, 0.0002), at, db - 4.0)
        t, gap = at + 0.060, 0.046
        for k in range(5):                                                                      # they turn over as they fall, slower and farther
            lay(x, flap(rng, 1500.0 - 130.0 * k, 0.0050 + 0.0006 * k), t, db - 8.0 - 3.2 * k)
            t += gap
            gap *= 1.18
    for k in range(8):                                                                          # the ink spreads in drops: lower and louder
        u = k / 7.0
        at = 0.115 + (FLOOD - 0.115) * u + (rng.uniform(-0.009, 0.009) if k < 7 else 0.0)
        lay(x, drop(2100.0 * 0.38 ** u * rng.uniform(0.86, 1.16), 0.005 + 0.007 * u), at - AWAY, -9.0 + 6.0 * u + rng.uniform(-1.5, 1.5))
    return done(x, 0.08)


def level(rng):
    x = silence(0.92)
    lay(x, slap(rng, 1.5, -14.0), 0.0, -2.0)
    lay(x, stamp(rng, 1.7, 0.12), 0.0, -3.0)
    lay(x, board(rng, 620.0, 170.0, 26, 0.026, 0.00015), 0.0, 0.0)                             # the handle
    lay(x, thud(0.16, 260.0, 150.0, 0.034), 0.0, -2.0)                                          # its weight
    x = sat(x, 2.0)
    blow = loudness(x)
    for f, tau, db, r in ((A4, 0.26, -12.0, 5.6), (E5, 0.22, -13.0, 5.3), (A5, 0.28, -4.5, 5.86), (E6, 0.24, -5.5, 5.5)):
        lay(x, tongue(f, tau, 0.16, r), 0.001, blow + db)
    for k, f in enumerate((A7, E7, A7, D7, E7, A7, A6, E7, D7, A6, E7, A6)):                    # sparks fly out thick and die out
        lay(x, tongue(f, 0.030 + 0.012 * rng.random(), 0.0), 0.075 + 0.52 * (k / 11.0) ** 1.3 + rng.uniform(-0.006, 0.006), blow - 14.0 - 1.0 * k)
    return done(x, 0.20)


def close(rng):
    x = silence(0.64)
    lay(x, run(rng, 0.27, lambda u: 1800.0 + 3600.0 * u, lambda u: 1100.0 + 1700.0 * u, lambda u: (0.55 + 0.45 * u) * np.minimum(1.0, 6.0 * (1.0 - u))), 0.0, -2.0)
    lay(x, slap(rng, 0.75, -12.0), LAND, 0.0)
    lay(x, sat(board(rng, 760.0, 230.0, 20, 0.036, 0.0002), 1.5), LAND, -2.0)
    lay(x, tongue(A6, 0.085, 0.10, 5.5), LAND + 0.001, -2.0)
    lay(x, tongue(A5, 0.085, 0.0), LAND + 0.001, -6.0)
    return done(x)


PARTS = {"open": (open_, -25.0), "god": (god, -24.0), "title": (title, -26.0), "card_1": (lambda r: card(r, 0), -22.5), "card_2": (lambda r: card(r, 1), -22.5),
         "card_3": (lambda r: card(r, 2), -22.5), "curse": (curse, -21.5), "touch": (touch, -24.0), "back": (back, -27.0), "pick": (pick, -17.0),
         "away": (away, -24.0), "level": (level, -16.0), "close": (close, -22.0)}


def main():
    os.makedirs(OUT, exist_ok=True)
    for j, (part, (fn, target)) in enumerate(PARTS.items()):
        x = normalize(fn(np.random.default_rng(20261222 + 300 + j)))
        peak = min(0.86, 10.0 ** ((target - loudness(x)) / 20.0))
        write_wav(os.path.join(OUT, "choice_%s.wav" % part), x, peak)
        print("choice_%-7s %.2f s  %.1f LUFS (%.1f)  peak %.2f  on a phone %+.1f dB" % (
            part, len(x) / SR, loudness(x * peak), target, peak, loudness(hp(x, 800.0, 4)) - loudness(x)))


if __name__ == "__main__":
    main()
