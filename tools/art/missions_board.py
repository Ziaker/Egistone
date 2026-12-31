"""Mural, papyri, roll and seal of the missions board. SVG layers -> Edge -> numpy (stone, pigment, chisel) -> webp.
python tools/art/missions_board.py [folder] [day|night|day_blue|night_blue] [wall foot sheets roll seal]. Units: the 720-wide layout of the game; K px per unit."""
import subprocess, math, sys
from pathlib import Path
import numpy as np, cv2
from scipy.ndimage import gaussian_filter, map_coordinates
OUT = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/ui/missions"); TMP = Path(__import__("tempfile").gettempdir()) / "egistone_missions"; TMP.mkdir(exist_ok=True); OUT.mkdir(parents=True, exist_ok=True)
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
K = 1.5
THEMES = {   # line, paint, half tone, pale paint, plaster, wall, lintel, signs on the wall, papyrus, its rim
    "day": ("#0a2a21", "#17543f", "#4f9474", "#a3c4a4", "#d3dcc0", "#2c6a53", "#174b3a", "#79b392", (.800, .838, .705), (.05, .20, .15)),
    "night": ("#030d0a", "#0f3a2d", "#1f5c48", "#3f8068", "#7fae92", "#0a2019", "#071812", "#b99a4e", (.100, .222, .182), (.42, .66, .53)),
    # the board of the first steps, in lapis (creator, 2026-12-31)
    "day_blue": ("#0b1a3e", "#1d3f86", "#5479c2", "#a9bee0", "#dadfee", "#2d4f96", "#183370", "#86a3dc", (.765, .815, .895), (.06, .12, .30)),
    "night_blue": ("#04081a", "#14295c", "#284684", "#4a6cb0", "#8fa6d6", "#0b1533", "#080f26", "#b99a4e", (.105, .155, .290), (.45, .56, .85))}
TH = next((a for a in sys.argv[2:] if a in THEMES), "day")
TMP = TMP/TH; TMP.mkdir(exist_ok=True)
DEEP, MAL, JADE, PALE, WHITE, WALL, LINTEL, SIGN, SHEET, RIM = THEMES[TH]
BLUE, NIGHT = TH.endswith("_blue"), TH.startswith("night")
SHAFT = WHITE if not NIGHT else ("#1f3767" if BLUE else "#1c4a3b")          # the columns of the night stay in the shade

def svg(body, w, h, name, bg="none"):
    f = TMP / (name + ".html")
    f.write_text(f'<body style="margin:0;background:transparent"><svg xmlns="http://www.w3.org/2000/svg" width="{w*K:.0f}" height="{h*K:.0f}" viewBox="0 0 {w} {h}">'
                 + (f'<rect width="{w}" height="{h}" fill="{bg}"/>' if bg != "none" else "") + body + "</svg>", encoding="utf-8")
    p = (TMP / (name + ".png")).resolve(); p.unlink(missing_ok=True)
    subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--default-background-color=00000000", f"--user-data-dir={TMP.resolve()/'prof'}",
                    f"--window-size={round(w*K)},{round(h*K)}", f"--screenshot={p}", f.resolve().as_uri()], capture_output=True, timeout=90)
    return cv2.cvtColor(cv2.imread(str(p), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA).astype(np.float32) / 255

def noise(h, w, s, seed, sy=None):
    r = np.random.default_rng(seed).standard_normal((h, w)).astype(np.float32)
    g = gaussian_filter(r, (sy or s, s), mode="wrap"); return (g - g.mean()) / g.std()

# ---- drawings: f = fill, stroke is the chisel line ----
S = f'stroke="{DEEP}" stroke-width="1.5" stroke-linejoin="round" stroke-linecap="round"'
def lotus(x, y, s, c=MAL, c2=PALE):
    """Open lotus seen from the side, foot at x,y, s = height."""
    o = ""
    for a, l, w, f in [(-62, .80, .20, c), (62, .80, .20, c), (-34, .95, .21, c2), (34, .95, .21, c2), (-15, 1., .18, c), (15, 1., .18, c), (0, 1.04, .19, c2)]:
        L, W = l*s, w*s
        o += f'<path transform="translate({x},{y}) rotate({a})" d="M0 0C{-W} {-L*.35} {-W*.8} {-L*.75} 0 {-L}C{W*.8} {-L*.75} {W} {-L*.35} 0 0Z" fill="{f}" {S}/>'
    return o + f'<path d="M{x-s*.2} {y-s*.05}Q{x} {y+s*.17} {x+s*.2} {y-s*.05}Q{x} {y-s*.2} {x-s*.2} {y-s*.05}Z" fill="{DEEP}" {S}/>'
def bud(x, y, s, c=JADE):
    return (f'<path d="M{x} {y}C{x-s*.36} {y-s*.3} {x-s*.24} {y-s*.8} {x} {y-s}C{x+s*.24} {y-s*.8} {x+s*.36} {y-s*.3} {x} {y}Z" fill="{c}" {S}/>'
            f'<path d="M{x} {y}C{x-s*.1} {y-s*.3} {x-s*.08} {y-s*.6} {x} {y-s*.8}C{x+s*.08} {y-s*.6} {x+s*.1} {y-s*.3} {x} {y}Z" fill="{WHITE}" {S}/>')
def papyrus(x, y, h, lean=0, s=1.0, c=MAL):
    """Papyrus stem with its umbel; foot at x,y."""
    tx, ty = x+lean, y-h; r = 44*s
    o = f'<path d="M{x-3.2*s} {y}Q{x+lean*.25-2} {y-h*.55} {tx-2*s} {ty}L{tx+2*s} {ty}Q{x+lean*.25+3} {y-h*.55} {x+3.2*s} {y}Z" fill="{c}" {S}/>'
    fan = f'M{tx} {ty}C{tx-r*.35} {ty-r*.25} {tx-r*.8} {ty-r*.5} {tx-r} {ty-r*.86}Q{tx} {ty-r*1.35} {tx+r} {ty-r*.86}C{tx+r*.8} {ty-r*.5} {tx+r*.35} {ty-r*.25} {tx} {ty}Z'
    o += f'<path d="{fan}" fill="{PALE}" {S}/>'
    for i in range(-5, 6):
        k = i/5; o += f'<path d="M{tx} {ty}Q{tx+k*r*.45} {ty-r*.42} {tx+k*r*.97} {ty-r*(1.1-.24*k*k)}" fill="none" stroke="{MAL}" stroke-width="{2.2*s}"/>'
    for a in (-34, 0, 34):
        o += f'<path transform="translate({tx},{ty+2}) rotate({a})" d="M0 0C{-7*s} {-8*s} {-5*s} {-20*s} 0 {-25*s}C{5*s} {-20*s} {7*s} {-8*s} 0 0Z" fill="{c}" {S}/>'
    return o
def water(x0, x1, y, a=5, n=13, c=MAL, w=3):
    p = f"M{x0} {y}"; x = x0; i = 0
    while x < x1: x += n; i += 1; p += f"L{x} {y-(a if i%2 else -a)}"
    return f'<path d="{p}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linejoin="round"/>'
def column(cx, top, bot, w):
    """Papyrus-bundle column: open capital, bound neck, reeded shaft, base."""
    o = ""; h = w/2
    o += f'<rect x="{cx-h*.86}" y="{top+92}" width="{w*.86}" height="{bot-top-92}" fill="{SHAFT}" {S}/>'
    for k in (-.52, -.18, .18, .52): o += f'<path d="M{cx+k*w*.8} {top+150}V{bot}" stroke="{JADE}" stroke-width="2.4"/>'
    o += f'<path d="M{cx-h*1.35} {top}Q{cx-h*1.1} {top+66} {cx-h*.72} {top+94}H{cx+h*.72}Q{cx+h*1.1} {top+66} {cx+h*1.35} {top}Z" fill="{PALE}" {S}/>'
    for k in (-1, -.5, 0, .5, 1): o += f'<path d="M{cx+k*h*.5} {top+94}Q{cx+k*h*.75} {top+50} {cx+k*h*1.15} {top+4}" stroke="{MAL}" stroke-width="3.4" fill="none"/>'
    o += f'<rect x="{cx-h*1.45}" y="{top-9}" width="{w*1.45}" height="10" fill="{MAL}" {S}/>'
    for i, c in enumerate((MAL, SHAFT, JADE, SHAFT, MAL)): o += f'<rect x="{cx-h*.92}" y="{top+94+i*9}" width="{w*.92}" height="9" fill="{c}" {S}/>'
    y = top+420
    while y < bot-140:
        for i, c in enumerate((MAL, SHAFT, JADE, SHAFT, MAL)): o += f'<rect x="{cx-h*.9}" y="{y+i*8}" width="{w*.9}" height="8" fill="{c}" {S}/>'
        y += 330
    return o
G = f'fill="none" stroke="{SIGN}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"'
GLYPHS = ['<path d="M0 26V8M-9 10H9M0 8C-10 -2 -7 -14 0 -14S10 -2 0 8" {G}/>', '<path d="M-15 0l5 -7 5 7 5 -7 5 7 5 -7 5 7M-15 12l5 -7 5 7 5 -7 5 7 5 -7 5 7" {G}/>',
          '<path d="M-14 0Q0 -13 14 0Q0 11 -14 0ZM-3 6L-7 18M5 5Q7 15 15 14" {G}/><circle r="4" fill="%s"/>' % SIGN, '<circle r="11" {G}/><circle r="3" fill="%s"/>' % SIGN,
          '<path d="M-5 24V-4M5 24V-4M-11 -4H11M-10 -10H10M-9 -16H9M-9 24H9" {G}/>', '<path d="M0 24V-10L-8 -14Q-2 -22 6 -14L12 -10M-4 24L0 18L4 24" {G}/>',
          '<path d="M-12 14V-12H12V14M-4 14V0H4V14" {G}/>', '<path d="M-3 22Q-9 0 0 -20Q9 0 3 22ZM0 -18V22" {G}/>', '<path d="M-14 10Q-14 -8 0 -8T14 10Z" {G}/><path d="M-14 16H14" {G}/>']

def wall():
    w, h = 720, 1600; o = f'<rect width="{w}" height="{h}" fill="{WALL}"/>'
    # mural: columns of signs between green rules, seen between and beside the papyri
    rng = np.random.default_rng(5); x = 62
    for c in range(12):
        o += f'<path d="M{x} 210V{h}" stroke="{JADE}" stroke-width="2"/>'; y = 250
        while y < h-40:
            g = GLYPHS[rng.integers(len(GLYPHS))].replace("{G}", G)
            if NIGHT:                      # the ceiling of a tomb: rows of five-pointed stars
                k = .8+.35*rng.random(); g = "".join(f'<path transform="rotate({a}) scale({k:.2f})" d="M0 0L-2.6 -3L0 -15L2.6 -3Z" fill="{SIGN}"/>' for a in range(int(rng.integers(-12, 12)), 350, 72))
            o += f'<g transform="translate({x+25},{y})" opacity="{.5 if not NIGHT else .3+.6*rng.random():.2f}">' + g + "</g>"; y += 56
        x += 50
    o += f'<path d="M{x} 210V{h}" stroke="{JADE}" stroke-width="2"/>'
    for cx in (16, 704): o += column(cx, 182, h, 54)
    # cornice: flaring leaves, the bound roll, the lintel, the lotus chain
    for i in range(37):
        x = i*20-10; o += f'<path d="M{x+2} 34V9Q{x+2} 0 {x+10} 0T{x+18} 9V34Z" fill="{(MAL, WHITE, JADE, WHITE)[i%4]}" {S}/>'
    o += f'<rect x="-4" y="34" width="728" height="11" fill="{WHITE}" {S}/>' + "".join(f'<path d="M{x} 45l9 -11h8l-9 11Z" fill="{MAL}"/>' for x in range(-10, 730, 26))
    o += f'<rect x="-4" y="45" width="728" height="99" fill="{LINTEL}" {S}/><rect x="-4" y="144" width="728" height="42" fill="{WALL}" {S}/><rect x="-4" y="139" width="728" height="6" fill="{MAL}" {S}/>'
    for i in range(15):
        x = i*52-4
        o += f'<path d="M{x} 182Q{x+13} 194 {x+26} 182Q{x+39} 194 {x+52} 182" fill="none" stroke="{MAL}" stroke-width="3"/>' + lotus(x, 181, 30, MAL, WHITE) + bud(x+26, 181, 25, JADE)
    o += f'<rect x="-4" y="184" width="728" height="8" fill="{MAL}" {S}/>'
    return o, w, h
def foot():
    """Marsh at the foot of the wall: papyrus, lotus and the lines of the Nile."""
    w, h = 720, 260; o = ""; rng = np.random.default_rng(12)
    for i in range(23):
        x = i*33-6+rng.uniform(-7, 7); m = abs(x-360)/360
        o += papyrus(x, 214, 40+100*m**1.5+rng.uniform(-12, 14), rng.uniform(-12, 12), .62+.3*m, MAL if i % 3 else JADE)
    o += f'<rect x="-4" y="200" width="728" height="64" fill="{MAL}" {S}/>'
    for j in range(4): o += water(-6+j*5, 730, 211+j*14, 4.4, 11, PALE if j % 2 == 0 else JADE, 2.6)
    for i in range(9): o += (lotus(40+i*80, 206, 34) if i % 2 == 0 else bud(40+i*80, 206, 30))
    return o, w, h

def chisel(rgba, seed, wear=.5, stone=True):
    """Pigment on cut limestone: worn paint, a lit lower lip on every line, grain."""
    h, w = rgba.shape[:2]; a = rgba[..., 3]; rgb = rgba[..., :3]
    big, mid, fine = noise(h, w, 90, seed), noise(h, w, 9, seed+1), noise(h, w, 1.0, seed+2)
    tex = 1+.030*big+.022*mid+.030*fine
    ink = np.array([int(DEEP[i:i+2], 16)/255 for i in (1, 3, 5)], np.float32)
    line = np.clip(1.25-np.abs(rgb-ink).sum(-1)/.22, 0, 1)*a
    keep = np.clip(1.02-wear*np.clip(.55*mid+.45*noise(h, w, 2.2, seed+3)-.95, 0, 1)*1.7, 0, 1)
    stone = np.array([int(PALE[i:i+2], 16)/255 for i in (1, 3, 5)], np.float32)     # what worn paint lets through
    out = (rgb*keep[..., None]+(rgb*.62+stone*.38)*(1-keep[..., None]))*tex[..., None]
    H = -gaussian_filter(line, 1.1)*1.5-.10*gaussian_filter(np.clip(-mid-1.5, 0, 1), 1.0)
    gy, gx = np.gradient(H); lit = np.clip(-(gx+gy)*1.0, -.4, .4)      # light from the upper left
    out = out*(1+.55*lit[..., None])
    return np.clip(out, 0, 1), a

def save(name, rgb, a=None, q=90):
    im = np.clip(rgb, 0, 1) if a is None else np.dstack([np.clip(rgb, 0, 1), np.clip(a, 0, 1)])
    im = (im*255+.5).astype(np.uint8); im = cv2.cvtColor(im, cv2.COLOR_RGB2BGR if a is None else cv2.COLOR_RGBA2BGRA)
    cv2.imwrite(str(OUT/name), im, [cv2.IMWRITE_WEBP_QUALITY, q]); print(name, im.shape)

def sheet(w, h, seed, name, pad=14, torn=5.0, tone=None):
    """A papyrus sheet w x h units inside pad of air for its shadow: crossed strips, frayed edges, ink rim."""
    tone = tone or SHEET
    W, H = round((w+2*pad)*K), round((h+2*pad)*K); p = pad*K
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    ex, ey = noise(H, W, 60, seed, 9)*1.2+noise(H, W, 6, seed+1, 1.6)*.42, noise(H, W, 9, seed+2, 60)*1.1+noise(H, W, 1.6, seed+3, 6)*.36
    d = np.minimum(np.minimum(xx-p, W-1-p-xx)+ex*torn*.42, np.minimum(yy-p, H-1-p-yy)+ey*torn*.42)
    a = np.clip(d+.5, 0, 1)
    fib = .5*noise(H, W, 70, seed+4, .8)+.35*noise(H, W, .8, seed+5, 60)+.35*noise(H, W, 40, seed+6, 2.2)
    strips = np.sin(xx/K*TAU/47+noise(H, W, 30, seed+7)*.5)*.5+np.sin(yy/K*TAU/39)*.35
    blot = noise(H, W, 55, seed+8)
    v = 1+.024*fib+.020*strips+.014*blot-.10*np.exp(-np.maximum(d, 0)/(9*K))-.05*np.exp(-np.maximum(d, 0)/(30*K))
    rgb = np.array(tone, np.float32)*v[..., None]; rgb[..., 0] *= 1-.012*np.clip(blot, 0, 2)-.05*np.exp(-np.maximum(d, 0)/(10*K)); rgb[..., 2] *= 1-.03*np.clip(-blot, 0, 2)
    rim = np.clip(1.9-np.abs(d-1.0), 0, 1); rgb = rgb*(1-rim[..., None])+np.array(RIM)*rim[..., None]
    sh = gaussian_filter(np.roll(a, (round(5*K), round(2*K)), (0, 1)), 4.2*K)*.42
    A = a+sh*(1-a); col = (rgb*a[..., None]+np.array([.05, .09, .20] if BLUE else [.05, .16, .12])*(sh*(1-a))[..., None])/np.maximum(A, 1e-4)[..., None]
    save(name, col, A)

TAU = math.tau
def roll(w, r, name):
    """The rolled end of the papyrus: a cylinder with a painted cap each side."""
    pad = 12; W, H = round((w+2*pad)*K), round((2*r+2*pad)*K); yy, xx = np.mgrid[0:H, 0:W].astype(np.float32); cy, R = H/2, r*K
    t = np.clip((yy-cy)/R, -1, 1); nz = np.sqrt(1-t*t); cap = 13*K; x0 = pad*K; x1 = W-x0
    body = (xx > x0+cap) & (xx < x1-cap) & (abs(yy-cy) < R); knob = (((xx > x0) & (xx <= x0+cap)) | ((xx >= x1-cap) & (xx < x1))) & (abs(yy-cy) < R*.62)
    fib = .5*noise(H, W, 60, 71, .8)+.4*noise(H, W, .8, 72, 20)
    light = .60+.44*np.clip(nz*.75-t*.52, 0, 1)
    rgb = np.where(body[..., None], np.array(SHEET)*1.04*(light*(1+.018*fib))[..., None], np.array([.15, .33, .72] if BLUE else [.12, .50, .38])*(light*1.05)[..., None])
    for k in (-.35, .2, .62): rgb *= 1-.28*(np.exp(-((t-k-.02*noise(1, W, 40, 9)[0])/.03)**2)*body)[..., None]
    a = gaussian_filter((body | knob).astype(np.float32), .6); edge = a-cv2.erode(a, np.ones((3, 3))); rgb = rgb*(1-.8*edge[..., None])
    sh = gaussian_filter(np.roll(a, round(7*K), 0), 4*K)*.45; A = a+sh*(1-a)
    save(name, rgb*(a/np.maximum(A, 1e-4))[..., None], A)
def seal():
    """What stays on a mission already paid: a stamp of green ink with the lotus."""
    s = 120; o = f'<g transform="translate(60,60)"><circle r="54" fill="none" stroke="{MAL}" stroke-width="5"/><circle r="45" fill="{MAL}"/>'
    o += "".join(f'<path transform="rotate({i*15})" d="M0 -49.5v1" stroke="{MAL}" stroke-width="3"/>' for i in range(24)) + '</g>'
    o += lotus(60, 80, 50, WHITE, PALE) + water(28, 90, 90, 3, 6, WHITE, 2.4)
    if NIGHT: o = o.replace(MAL, "#3f74d6" if BLUE else "#2f8a6a")
    im = svg(o, s, s, "seal"); h, w = im.shape[:2]
    worn = np.clip(1.15-np.clip(noise(h, w, 1.6, 31)*.5+noise(h, w, 9, 32)*.5-.55, 0, 1)*1.1, 0, 1)
    save("seal.webp", im[..., :3], im[..., 3]*worn)

OUT = OUT/TH; OUT.mkdir(exist_ok=True)
what = [a for a in sys.argv[2:] if a not in THEMES] or ["wall", "foot", "sheets", "roll", "seal"]
if "wall" in what:
    b, w, h = wall(); rgb, _ = chisel(svg(b, w, h, "wall"), 1); save("wall.webp", rgb, None, 88)
if "foot" in what:
    b, w, h = foot(); rgb, a = chisel(svg(b, w, h, "foot"), 40, .45); save("foot.webp", rgb, a, 90)
if "sheets" in what:
    for i in range(3): sheet(640, 88, 100+20*i, f"slip_{i}.webp")
    sheet(648, 640, 200, "sheet.webp", torn=6.0)
if "roll" in what: roll(672, 17, "roll.webp")
if "seal" in what: seal()
