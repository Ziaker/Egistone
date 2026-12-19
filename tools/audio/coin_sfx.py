"""Default coin block payout sounds = creator's chosen option A ("Caca-niquel: cascata", 2026-12-19).

coin_ching.wav      the coin block detonates: lever/coin hit + bright FM bell ching + 26 coins into the steel tray
coin_clink_0..3.wav one coin landing in the steel tray (played once per coin as each streak arrives, the game
                    stepping the pitch up like a slot-machine payout)

The synthesis lives in tools/audio/coin_sfx_options.py (option A); this entry point regenerates only the
shipped default files with the exact same RNG stream as option A there. 44.1 kHz mono 16-bit, peak -2.5 dBFS
for the ching and -3 dBFS for the clinks.
Run: python tools/audio/coin_sfx.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coin_sfx_options as opt  # noqa: E402


def main():
    out = opt.OUT_DEFAULT
    os.makedirs(out, exist_ok=True)
    rng = np.random.default_rng(2026_12_19_3)
    opt.write_wav(os.path.join(out, "coin_ching.wav"), opt.a_ching(rng), -2.5)
    for i, f0 in enumerate((1568.0, 1760.0, 1975.53, 2217.46)):
        opt.write_wav(os.path.join(out, "coin_clink_%d.wav" % i), opt.a_clink(rng, f0))


if __name__ == "__main__":
    main()
