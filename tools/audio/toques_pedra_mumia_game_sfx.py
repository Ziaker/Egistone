"""Export final in-game Option C ("Percussão de Rocha e Tambor Oco") + chisel hit WAVs to assets/audio/duat/.

Reuses the exact DSP synthesizers verified in tools/audio/toques_pedra_mumia_sfx.py (44.1 kHz, 16-bit mono WAV,
HPF 85 Hz, mobile-speaker mid clarity, peak <= 0.84, 0 clips, zero external samples).

Writes:
  assets/audio/duat/rock_tap_0..3.wav       (early/mid stone percussion taps, 4 variations)
  assets/audio/duat/rock_tap_hi_0..3.wav    (near-break stone taps, longer crackle web, 4 variations)
  assets/audio/duat/rock_break.wav          (2-stage boulder shatter + rubble)
  assets/audio/duat/mummy_tap_0..3.wav      (early/mid hollow vessel knock, 4 variations)
  assets/audio/duat/mummy_tap_hi_0..3.wav   (near-break hollow knock + tension groan, 4 variations)
  assets/audio/duat/mummy_break.wav         (heavy hollow vessel shatter)
  assets/audio/duat/mummy_blue_break.wav    (deep ignition boom + blue-flame roar + crackles)
  assets/audio/duat/chisel_hit_0..3.wav     (crisp metallic-obsidian chisel strike, 4 variations)

Run: python tools/audio/toques_pedra_mumia_game_sfx.py
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import toques_pedra_mumia_sfx as sfx  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
DUAT_DIR = os.path.join(ROOT, "assets", "audio", "duat")


def synth_chisel_hit(rng, var):
    """Short, unmistakable crisp obsidian-on-granite chisel strike (~90 ms, clear on phone speakers)."""
    p = 1.0 + (var - 1.5) * 0.06
    n = sfx.n_of(0.11)
    x = np.zeros(n)
    sfx.add_at(x, sfx.modal_ping(rng, 0.09, [1680 * p, 2680 * p, 3920 * p],
                                 [0.022, 0.014, 0.009], [0.55, 0.36, 0.22], 0.0003), 0.0)
    sfx.add_at(x, sfx.noise_burst(rng, 0.045, 2100 * p, 5600 * p, 0.007, 0.0002, amp=0.72), 0.0)
    sfx.add_at(x, sfx.thud(0.06, 460 * p, 190 * p, 0.014, 0.32, 0.0003), 0.0)
    return sfx.mobile_polish(x, drive=1.18, peak=0.78)


def main():
    os.makedirs(DUAT_DIR, exist_ok=True)
    jobs = {}
    for v in range(4):
        jobs[f"rock_tap_{v}"] = sfx.synth_c_rock_tap(np.random.default_rng(7100 + v), 0.25, v)
        jobs[f"rock_tap_hi_{v}"] = sfx.synth_c_rock_tap(np.random.default_rng(7200 + v), 0.80, v)
        jobs[f"mummy_tap_{v}"] = sfx.synth_c_mummy_tap(np.random.default_rng(7300 + v), 0.30, v)
        jobs[f"mummy_tap_hi_{v}"] = sfx.synth_c_mummy_tap(np.random.default_rng(7400 + v), 0.80, v)
        jobs[f"chisel_hit_{v}"] = synth_chisel_hit(np.random.default_rng(7500 + v), v)
    jobs["rock_break"] = sfx.synth_c_rock_break(np.random.default_rng(7601))
    jobs["mummy_break"] = sfx.synth_c_mummy_break(np.random.default_rng(7602))
    jobs["mummy_blue_break"] = sfx.synth_c_blue_break(np.random.default_rng(7603))

    for name, wav in jobs.items():
        path = os.path.join(DUAT_DIR, f"{name}.wav")
        sfx.write_wav(path, wav)
        m = sfx.metrics(wav)
        print(f"WAV {name}.wav | dur={m['dur_s']}s peak={m['peak']} rms={m['rms']} centroid={m['centroid_hz']}Hz clips={m['clips']}")
        assert m["clips"] == 0, f"Clipping in {name}"
    print(f"DONE {len(jobs)} game WAVs -> {DUAT_DIR}")


if __name__ == "__main__":
    main()
