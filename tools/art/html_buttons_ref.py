# -*- coding: utf-8 -*-
"""Reference strips from the approved HTML (Egistone-Botoes.html), for the direct B / C / Godot comparison.

Runs the real draw() of the HTML in headless Chromium (Playwright) and saves 720x200 transparent PNG strips for
option B (m=1) and option C (m=2) at the comparison instants, for the 3 title ribbons (Jornada=0, Infinito=1,
Desafio diario=2) -- the same 720-wide canvas space as the game.

    python tools/art/html_buttons_ref.py [--html PATH] [--out DIR]
"""
import asyncio, base64, os, sys
from playwright.async_api import async_playwright

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HTML = r"C:\Users\zerke\Downloads\Egistone-Botoes.html"
OUT = os.path.join(ROOT, "captures", "elastic_ref")

PRESS_T = [0, 32, 64, 96, 128, 250, 500, 1000]
RELEASE_R = [0, 50, 100, 125, 200, 250, 375, 500, 720]
CASES = [
    (0, "jornada", 0.5),
    (1, "infinito", 0.2),
    (2, "desafio", 0.8),
]

JS = r"""
([sel, m, kind, ms, u]) => {
    selected = sel;
    const c = document.createElement('canvas'); c.width = 720; c.height = 200;
    const g = c.getContext('2d');
    const dur = [170, 720, 390][m];
    const den = [76, 128, 255][m];
    let spec = {};
    if (kind === 'p') {
        spec = {held: true, ms: ms, pos: u};
    } else if (kind === 'r') {
        if (ms >= dur) { spec = {}; }
        else { spec = {held: false, release: ms, amount: out(Math.max(1000, 32) / den), pos: u, abort: false}; }
    } else if (kind === 'tap') {
        // 60 ms tap clamped to the 65 ms minimum effective hold by end()
        if (ms < 60) spec = {held: true, ms: ms, pos: u};
        else if (ms - 60 >= dur) spec = {};
        else spec = {held: false, release: ms - 60, amount: out(Math.max(65, 32) / den), pos: u, abort: false};
    } else if (kind === 'cancel') {
        // hold 250 ms then abort
        if (ms < 250) spec = {held: true, ms: ms, pos: u};
        else if (ms - 250 >= 190) spec = {};
        else spec = {held: false, release: ms - 250, amount: out(Math.max(250, 32) / den), pos: u, abort: true};
    } else if (kind === 'drag') {
        // [ms, u] pairs passed as ms = [t, u]
        spec = {held: true, ms: ms[0], pos: ms[1]};
    } else {
        spec = {};
    }
    draw(g, m, spec);
    return c.toDataURL('image/png').split(',')[1];
}
"""


async def main():
    global HTML, OUT
    args = sys.argv[1:]
    for i, a in enumerate(args):
        if a == "--html" and i + 1 < len(args):
            HTML = args[i + 1]
        if a == "--out" and i + 1 < len(args):
            OUT = os.path.abspath(args[i + 1])
    os.makedirs(OUT, exist_ok=True)
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        page = await browser.new_page(viewport={"width": 1100, "height": 1000})
        await page.goto("file:///" + HTML.replace("\\", "/"))
        await page.wait_for_function("window.ok === true", timeout=15000)

        async def strip(name, sel, m, kind, ms, u):
            b64 = await page.evaluate(JS, [sel, m, kind, ms, u])
            with open(os.path.join(OUT, name + ".png"), "wb") as f:
                f.write(base64.b64decode(b64))

        n = 0
        for sel, label, u in CASES:
            for m, opt in [(1, "b"), (2, "c")]:
                await strip(f"{label}_{opt}_rest", sel, m, "rest", 0, u)
                for t in PRESS_T:
                    await strip(f"{label}_{opt}_p{t:04d}", sel, m, "p", t, u)
                    n += 1
                for r in RELEASE_R:
                    await strip(f"{label}_{opt}_r{r:04d}", sel, m, "r", r, u)
                    n += 1
                for t in [0, 32, 60, 65, 130, 165, 190, 250, 375, 500, 720]:
                    await strip(f"{label}_{opt}_tap{t:04d}", sel, m, "tap", t, u)
                    n += 1
                for t in [250, 300, 350, 410, 435]:
                    await strip(f"{label}_{opt}_cancel{t:04d}", sel, m, "cancel", t, u)
                    n += 1
        print("HTML reference strips written:", n, "->", OUT)
        await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
