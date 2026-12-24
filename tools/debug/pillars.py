"""dbg pillars: every pillar of the game in every scene of pillars.txt, in one game, compared by the pictures (docs/debug-tools.md).

A pillar added to PILLAR_STYLES and an effect added to pillars.txt are checked without touching this file. Each scene is held still and seen in
layers (kit.gd, c_layers): everything, without the HUD of the pillars, without the effect or without the pillars. The difference between two
layers says exactly where the one that left was, so nothing here depends on how a pillar or an effect is drawn."""
import json
import re
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
START = "run ra 5; lang pt; waves off; stops off; rise off; god on; hour 0"
BEFORE_THE_RULE = ["rock", "papiro", "pilone", "djed"]      # every later pillar is modelled around the HUD (docs/decisions.md, section 27)

# What each measure may reach. The nine pillars approved by the creator until 2026-12-24 are inside, with room to spare.
MAX_TRIS = 10000        # per pillar (creator)
OVER_STONES = 0.01      # part of the stones a pillar, or an effect, may cover
INTO_THE_WELL = 12      # px a pillar may reach over the edge of the board, behind the stones (today: 4 to 6) ...
INTO_THE_WELL_OLD = 36  # ... and the four that came before the rule below (today: 18 to 31)
UNDER_HUD = 0.90        # part of a card, of the rail or of the caption that must have the pillar behind it ...
UNDER_HUD_OLD = 0.60    # ... and in the four that came before that rule
PLAIN = 0.15            # part of the pillar that may have no drawing at all (today: up to 0.03): more is a texture that did not load ...
PLAIN_ROCK = 0.50       # ... and in the walls of rock, which have wide bare faces (today: 0.40)
HUD_CONTRAST = 28.0     # how far from what is behind it a part of the HUD must be (0 to 255)
FX_LEFT = 0.60          # an effect keeps at least this much of what it shows on the median pillar ...
FX_LEFT_OWN = 0.15      # ... or this much, when each pillar has its own version of it (a scene with commands after each pillar)
CHANGED = 22            # a pixel changed (0 to 255)


def scenes(words):
    """-> [(name, setup, after each pillar, effect nodes)] and the words that are not scenes (pillars)."""
    all_ = []
    for s in (HERE / "pillars.txt").read_text(encoding="utf-8").splitlines():
        if "|" in s and not s.startswith("#"):
            name, setup, each, nodes = ([p.strip() for p in s.split("|")] + ["", "", ""])[:4]
            all_.append((name, setup, each or "step 2", nodes))
    picked = [s for s in all_ if any(s[0].startswith(w) for w in words)]
    rest = [w for w in words if not any(s[0].startswith(w) for s in all_)]
    return picked or all_, rest


def pic(path, size):
    return np.fromfile(path, dtype=np.uint8).reshape(size[1], size[0], 3).astype(np.int16)


def far(a, b):
    """How far apart two pictures are, pixel by pixel: the channel that changed most."""
    return np.abs(a - b).max(axis=2)


def cut(m, r):
    x, y, w, h = (int(round(v)) for v in r)
    return m[max(0, y):y + h, max(0, x):x + w]


def solid(mask, k=7):
    """Closes the pinholes: a pixel of the pillar may have the colour of what is behind it."""
    im = Image.fromarray(mask.astype(np.uint8) * 255)
    return np.asarray(im.filter(ImageFilter.MaxFilter(k)).filter(ImageFilter.MinFilter(k))) > 0


def plain(a, mask, side, k=12):
    """Part of the pillar, in squares of k px, where nothing is drawn: one colour, or a smooth change of it."""
    g, on = a[:, side].mean(axis=2), mask[:, side]
    h, w = g.shape[0] // k * k, g.shape[1] // k * k
    cells = g[:h, :w].reshape(h // k, k, w // k, k)
    used = on[:h, :w].reshape(h // k, k, w // k, k).mean(axis=(1, 3)) > 0.95
    edge = np.abs(np.diff(cells, axis=1)).mean(axis=(1, 3)) + np.abs(np.diff(cells, axis=3)).mean(axis=(1, 3))
    return float((edge[used] < 0.8).mean()) if used.any() else 0.0


def measure(d, name):
    """The numbers of one scene with one pillar."""
    info = json.loads((d / f"{name}.json").read_text(encoding="utf-8"))
    has_fx = info["fx"] > 0
    full, no_hud, more, less = (pic(d / f"{name}.{k}.rgb", info["size"]) for k in
        ("tudo", "sem_hud", *(("sem_hud", "sem_efeito") if has_fx else ("sem_sombra", "sem_pilar"))))
    Image.fromarray(full.astype(np.uint8)).save(d / f"{name}.jpg", quality=92)
    h, w = full.shape[:2]
    stones = np.zeros((h, w), bool)
    x0, y0 = info["board"]
    for c, top in enumerate(info["tops"]):
        stones[int(top) + 4:int(min(h, y0 + 12 * 80 - 60)), int(x0 + c * 80) + 4:int(x0 + (c + 1) * 80) - 4] = True
    left, right = slice(0, int(x0)), slice(int(x0) + 480, w)
    layer = far(more, less) > CHANGED             # the effect, or the pillar when the scene has no effect
    on_stones = float(layer[stones].mean())
    m = {"tris": info["tris"], "hud": {}}
    hud = far(full, no_hud)
    for part, r in info["hud"].items():
        seen = cut(hud, r)
        on = seen > 10
        m["hud"][part] = float(np.percentile(seen[on], 85)) if on.mean() > 0.05 else 0.0
    if has_fx:
        m["fx"] = {"esquerdo": float(layer[:, left].mean()), "direito": float(layer[:, right].mean())}
        m["fx_stones"] = on_stones
    else:
        m["stones"] = on_stones
        if info["hour"] > 0.5:                      # at night a dark pillar and the dark behind it look the same; its shape was measured by day
            return m, info
        inside = np.nonzero(layer[:, int(x0):int(x0) + 480].mean(axis=0) > 0.02)[0]      # columns of the well with some of the pillar
        m["reach"] = max([0] + [min(c + 1, 480 - c) for c in inside.tolist()])
        m["body"] = float(layer[:, left].mean() + layer[:, right].mean()) / 2
        m["plain"] = max(plain(no_hud, layer, left), plain(no_hud, layer, right))
        m["under"] = {}
        for part, r in info["hud"].items():
            x, y, rw, rh = r
            m["under"][part] = float(cut(solid(cut(layer, [x - 12, y - 12, rw + 24, rh + 24]), 11), [12, 12, rw, rh]).mean())
    return m, info


def judge(res, own):
    """res[scene][pillar] = numbers -> [(pillar, scene, what is wrong)]. `own` = the scenes where each pillar has its own version of the effect."""
    bad = []
    for scene, by in res.items():
        for p, m in by.items():
            say = lambda t: bad.append((p, scene, t))      # noqa: E731
            for side, n in m["tris"].items():
                if n > MAX_TRIS and p != "rock":
                    say(f"pilar {side} com {n} triângulos (máximo {MAX_TRIS})")
            if m.get("body", 1.0) < 0.25:
                say(f"o pilar quase não aparece: cobre {m['body'] * 100:.0f}% das laterais")
            reach = INTO_THE_WELL_OLD if p in BEFORE_THE_RULE else INTO_THE_WELL
            if m.get("plain", 0.0) > (PLAIN_ROCK if p == "rock" else PLAIN):
                say(f"{m['plain'] * 100:.0f}% do pilar está liso, sem desenho: textura que não carregou?")
            if m.get("reach", 0) > reach:
                say(f"o pilar invade o poço: passa {m['reach']} px da borda (máximo {reach})")
            if m.get("stones", 0.0) > OVER_STONES:
                say(f"o pilar entra na frente das pedras: {m['stones'] * 100:.1f}% delas")
            if m.get("fx_stones", 0.0) > OVER_STONES:
                say(f"o efeito entra na frente das pedras: {m['fx_stones'] * 100:.1f}% delas")
            for part, k in m.get("under", {}).items():
                if k < (UNDER_HUD_OLD if p in BEFORE_THE_RULE else UNDER_HUD):
                    say(f"falta pilar atrás de {part}: só {k * 100:.0f}%")
            for part, k in m["hud"].items():
                if k < HUD_CONTRAST:
                    say(f"{part} some no fundo: contraste {k:.0f} (mínimo {HUD_CONTRAST:.0f})")
            if "fx" in m:
                for side in m["fx"]:
                    usual = float(np.median([o["fx"][side] for o in by.values()]))
                    if max(m["fx"].values()) < 0.002:
                        say("o efeito não aparece")
                        break
                    if usual > 0.01 and m["fx"][side] < usual * (FX_LEFT_OWN if scene in own else FX_LEFT):
                        say(f"o efeito some no lado {side}: {m['fx'][side] / usual * 100:.0f}% do que aparece nos outros pilares")
    return bad


def run(args, tools):
    """tools = the module dbg.py. --with "COMMANDS": extra commands after each pillar asked for, in every scene (a pillar broken on purpose, a setting)."""
    more = tools.take(args, "--with", "")
    numbers = tools.flag(args, "--numbers")
    todo, only = scenes(args)
    t = time.time()
    d = tools.folder("pillars")
    for old in list(d.glob("_*.png")) + list(d.glob("*.rgb")) + list(d.glob("*.jpg")) + list(d.glob("*.json")):
        old.unlink()
    src = (tools.REPO / "scripts" / "game_3d.gd").read_text(encoding="utf-8")
    styles = re.findall(r'"(\w+)"', re.search(r"const PILLAR_STYLES := \[(.*?)\]", src, re.S).group(1))
    wrong = [w for w in only if w not in styles]
    if wrong:
        print(f"não há cena nem pilar com o nome {' '.join(wrong)}. Cenas: {' '.join(s[0] for s in scenes([])[0])}. Pilares: {' '.join(styles)}")
        return 1
    looked = [s for s in styles if s in only] if only else styles
    # an effect is compared with what it shows on the other pillars, so a single pillar brings two for company
    company = [s for s in styles if s not in looked][:max(0, 3 - len(looked))] + looked
    cmds = []
    for name, setup, each, nodes in todo:
        cmds += ["freeze off", "screen phone", "set opt.map_style deserto", START, setup, "freeze on"]
        for p in company:
            cmds += [f"pillar {p}", *([more] if more and p in looked else []), each, f"layers {name}.{p} {nodes}".strip()]
    script = "; ".join(c for c in cmds if c)
    code, said, secs = tools.game("pillars", script, show=True, timeout=600)
    errors = sorted({s.strip()[:200] for s in said.splitlines() if re.search(r"ERRO |PROBLEMA |SCRIPT ERROR|SHADER ERROR|Parse Error", s)})
    res, info = {}, None
    for name, *_ in todo:
        there = [p for p in company if (d / f"{name}.{p}.json").exists()]
        with ThreadPoolExecutor(4) as pool:
            for p, (m, info) in zip(there, pool.map(lambda p, n=name: measure(d, f"{n}.{p}"), there)):
                res.setdefault(name, {})[p] = m
    for raw in d.glob("*.rgb"):
        raw.unlink()
    bad = [b for b in judge(res, [s[0] for s in todo if s[2] != "step 2"]) if b[0] in looked]
    if info:
        for p in looked:
            for where, text in (("sold", "não está em Save.PILLAR_IDS: ninguém consegue comprar"), ("plates", "não tem placa de conquista em LOOKS (scripts/ui/wall_carving.gd)"),
                    ("named", f"não tem nome em locale/strings.csv (SET_PILLAR_{p.upper()})")):
                if p not in info[where]:
                    bad.append((p, "cadastro", text))
    missing = [f"{n}.{p}" for n, *_ in todo for p in looked if p not in res.get(n, {})]
    if numbers:
        for n, by in res.items():
            for p, m in by.items():
                low = [f"{k} {min(m[k].values()):.2f} ({min(m[k], key=m[k].get)})" for k in ("hud", "under") if k in m]
                print(f"{n:<11}{p:<10}", *low, *[f"{k} {m[k]:.3f}" for k in ("reach", "plain", "body", "stones", "fx_stones") if k in m], m.get("fx", ""), m["tris"])
    for p in looked:
        mine = [b for b in bad if b[0] == p]
        print(f"{'FALHA' if mine else 'ok   '} {p}", *[f"        {s}: {t_}" for _, s, t_ in mine], sep="\n")
    for e in errors:
        print("  " + e)
    if missing:
        print("sem foto:", " ".join(missing[:12]))
    for n, by in res.items():
        tools.sheet([(f"{p}{'  <<< ver' if any(b[0] == p and b[1] == n for b in bad) else ''}", d / f"{n}.{p}.jpg") for p in by], d / f"_{n}.png", 300)
    print(f"{len(looked)} pilares x {len(res)} cenas em {time.time() - t:.0f} s (jogo: {secs:.0f} s). Uma folha por cena em {d}")
    return 0 if code == 0 and not bad and not missing and not errors else 1
