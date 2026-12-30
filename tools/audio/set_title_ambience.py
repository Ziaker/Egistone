"""Three options for the wind of Set's title screen (creator, 2026-12-29: desert wind that grows with every storm).
usage: python set_title_ambience.py <folder with the source files> <output folder>
Each option is two loops: <x>_calmo.ogg (always there) and <x>_tempestade.ogg (only while the storm blows).
Sources, all CC0 from freesound.org: 165526 and 156414 felix.blume, 438877 and 438885 craigsmith, 632771 gbayles, 627070 nicoproson."""
import sys, os
import numpy as np
args = sys.argv[1:3]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.argv = [sys.argv[0], *args, 'nothing']          # only its tools, not its files
import title_ambience_build as tb
from title_ambience_build import SR, load, filt, level, tame, loop, write

def unit(x): return x / np.sqrt((x ** 2).mean())
def mix(*parts):
    n = min(len(p) for p, _ in parts); return sum(unit(p[:n]) * g for p, g in parts)
def pour(secs):                                      # dry sand, without the gaps of the recording
    b = tame(level(filt(filt(load('627070.mp3', 24.6, 8.6), 'highpass', 1800), 'lowpass', 6500, 2), 1., .8), 1.8); m = int(1.2 * SR); g = b.copy(); t = np.linspace(0, np.pi / 2, m)[:, None]
    while len(g) < secs * SR: g = np.concatenate([g[:-m], g[-m:] * np.cos(t) + b[:m] * np.sin(t), b[m:]])
    return g
storm = lambda: tame(filt(tb.declick(load('438877.mp3', 8, 40), 6.), 'bandpass', [420, 4200], 1), 2.4)       # its tape ticks go

# A  warm, wide, even: air over the dunes, then the body of a sandstorm
write(loop(tame(level(filt(filt(load('165526.mp3', 10, 45), 'highpass', 90), 'lowpass', 2300, 4)), 3.), 37., 4.), 'a_calmo.ogg', -23, 5, pick_cut=True)
write(loop(tame(mix((storm(), 1.), (filt(load('165526.mp3', 70, 40), 'bandpass', [90, 700], 1), .8), (pour(40), .35)), 3.), 31., 4.), 'a_tempestade.ogg', -23, 5, pick_cut=True)
# B  the wind howls: low moan when calm, whistles that rise in the storm
write(loop(tame(level(filt(filt(load('632771.mp3', 20, 45), 'highpass', 140), 'lowpass', 1500, 2)), 3.), 37., 4.), 'b_calmo.ogg', -23, 5, pick_cut=True)
write(loop(tame(mix((filt(load('438885.mp3', 1.5, 38), 'bandpass', [180, 4200], 1), 1.), (storm(), .35), (pour(38), .22)), 3.), 31., 4.), 'b_tempestade.ogg', -23, 5, pick_cut=True)
# C  dry and near: gusts through thorns, and a lot of sand hitting things
write(loop(tame(level(filt(load('156414.mp3', 62, 45), 'bandpass', [150, 2600], 1), .5, .8), 3.), 37., 4.), 'c_calmo.ogg', -23, 5, pick_cut=True)
write(loop(tame(mix((filt(load('156414.mp3', 9, 40), 'highpass', 260), .8), (pour(40), 1.), (storm(), .3)), 3.2), 31., 4.), 'c_tempestade.ogg', -23, 5, pick_cut=True)
