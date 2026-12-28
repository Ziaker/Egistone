"""Renderizador de gráficos acelerado em NumPy (PNG) e gerador vetorial SVG."""
from __future__ import annotations

import os
from typing import Any

import bpy
import numpy as np

from .analysis import analyze_motion
from .common import GRAPH_COLORS, _context, _ensure_output_dir, _score_text


FONT = {
    "0": ("111", "101", "101", "101", "111"), "1": ("010", "110", "010", "010", "111"),
    "2": ("111", "001", "111", "100", "111"), "3": ("111", "001", "111", "001", "111"),
    "4": ("101", "101", "111", "001", "001"), "5": ("111", "100", "111", "001", "111"),
    "6": ("111", "100", "111", "101", "111"), "7": ("111", "001", "010", "010", "010"),
    "8": ("111", "101", "111", "101", "111"), "9": ("111", "101", "111", "001", "111"),
    "F": ("111", "100", "110", "100", "100"), "S": ("111", "100", "111", "001", "111"),
    "T": ("111", "010", "010", "010", "010"), "C": ("111", "100", "100", "100", "111"),
    "A": ("010", "101", "111", "101", "101"), "B": ("110", "101", "110", "101", "110"),
    "R": ("110", "101", "110", "101", "101"), "-": ("000", "000", "111", "000", "000"),
    "D": ("110", "101", "101", "101", "110"), "E": ("111", "100", "110", "100", "111"),
    "G": ("111", "100", "101", "101", "111"), "H": ("101", "101", "111", "101", "101"),
    "I": ("111", "010", "010", "010", "111"), "J": ("001", "001", "001", "101", "111"),
    "K": ("101", "101", "110", "101", "101"), "L": ("100", "100", "100", "100", "111"),
    "M": ("101", "111", "111", "101", "101"), "N": ("101", "111", "111", "111", "101"),
    "O": ("111", "101", "101", "101", "111"), "P": ("110", "101", "110", "100", "100"),
    "Q": ("111", "101", "101", "111", "001"), "U": ("101", "101", "101", "101", "111"),
    "V": ("101", "101", "101", "101", "010"), "W": ("101", "101", "111", "111", "101"),
    "X": ("101", "101", "010", "101", "101"), "Y": ("101", "101", "010", "010", "010"),
    "Z": ("111", "001", "010", "100", "111"), ".": ("000", "000", "000", "000", "010"),
    "/": ("001", "001", "010", "100", "100"), ":": ("000", "010", "000", "010", "000"),
    "=": ("000", "111", "000", "111", "000"), "+": ("000", "010", "111", "010", "000"),
    "&": ("010", "101", "010", "101", "011"), "%": ("101", "001", "010", "100", "101"),
    " ": ("000", "000", "000", "000", "000"),
}


# --- Helpers legados para buffers em lista Python ---
def _set_pixel(buf, width, height, x, y, rgb, alpha=1.0):
    if 0 <= x < width and 0 <= y < height:
        i = (y * width + x) * 4
        buf[i:i + 4] = [rgb[0], rgb[1], rgb[2], alpha]


def _draw_line(buf, width, height, x0, y0, x1, y1, rgb, thickness=1):
    if isinstance(buf, np.ndarray):
        np_draw_line(buf, x0, y0, x1, y1, rgb, thickness=thickness)
        return
    x0, y0, x1, y1 = int(x0), int(y0), int(x1), int(y1)
    dx, sx = abs(x1 - x0), 1 if x0 < x1 else -1
    dy, sy = -abs(y1 - y0), 1 if y0 < y1 else -1
    err = dx + dy
    while True:
        for ox in range(-thickness + 1, thickness):
            for oy in range(-thickness + 1, thickness):
                _set_pixel(buf, width, height, x0 + ox, y0 + oy, rgb)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def _draw_text(buf, width, height, x, y, text, rgb=(1, 1, 1), scale=2):
    if isinstance(buf, np.ndarray):
        np_draw_text(buf, x, y, text, rgb=rgb, scale=scale)
        return
    x, y, scale = int(round(x)), int(round(y)), max(1, int(scale))
    cursor = x
    for char in str(text).upper():
        glyph = FONT.get(char, FONT[" "])
        for row, bits in enumerate(reversed(glyph)):
            for col, bit in enumerate(bits):
                if bit == "1":
                    for oy in range(scale):
                        for ox in range(scale):
                            _set_pixel(buf, width, height, cursor + col * scale + ox, y + row * scale + oy, rgb)
        cursor += 4 * scale


# --- Rasterizadores vetorizados em NumPy (20x-50x mais rápidos) ---
def np_draw_line(
    canvas: np.ndarray,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    rgb: tuple[float, float, float],
    thickness: int = 1,
    alpha: float = 1.0,
) -> None:
    h, w, _ = canvas.shape
    ix0, iy0, ix1, iy1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
    steps = max(abs(ix1 - ix0), abs(iy1 - iy0), 1) + 1
    xs = np.rint(np.linspace(ix0, ix1, steps)).astype(np.int32)
    ys = np.rint(np.linspace(iy0, iy1, steps)).astype(np.int32)
    rgba = np.array([rgb[0], rgb[1], rgb[2], alpha], dtype=np.float32)

    rad = max(0, int(thickness) - 1)
    for ox in range(-rad, rad + 1):
        for oy in range(-rad, rad + 1):
            px = xs + ox
            py = ys + oy
            valid = (px >= 0) & (px < w) & (py >= 0) & (py < h)
            canvas[py[valid], px[valid]] = rgba


def np_draw_text(
    canvas: np.ndarray,
    x: float,
    y: float,
    text: str,
    rgb: tuple[float, float, float] = (1.0, 1.0, 1.0),
    scale: int = 2,
) -> None:
    h, w, _ = canvas.shape
    ix, iy, sc = int(round(x)), int(round(y)), max(1, int(scale))
    rgba = np.array([rgb[0], rgb[1], rgb[2], 1.0], dtype=np.float32)
    cursor = ix
    for char in str(text).upper():
        glyph = FONT.get(char, FONT[" "])
        for row, bits in enumerate(reversed(glyph)):
            py0 = iy + row * sc
            py1 = min(h, py0 + sc)
            if py1 <= 0 or py0 >= h:
                continue
            py0_c = max(0, py0)
            for col, bit in enumerate(bits):
                if bit == "1":
                    px0 = cursor + col * sc
                    px1 = min(w, px0 + sc)
                    if px1 > 0 and px0 < w:
                        canvas[py0_c:py1, max(0, px0):px1] = rgba
        cursor += 4 * sc


def tick_text(value: float, step: float) -> str:
    """Número de um eixo cujas marcas andam de `step` em `step`: com casas bastantes para duas marcas vizinhas não ficarem iguais."""
    digits = next((d for d in range(9) if abs(round(step, d) - step) <= abs(step) * 0.02), 9)
    text = f"{value:.{digits}f}"
    return text.lstrip("-") if float(text) == 0.0 else text


def render_graphs(context=None, output_path=None, analysis=None):
    """Salva PNG autocontido renderizado via NumPy: nomes, eixos, frames, unidades, alertas e picos."""
    context = _context(context)
    scene = context.scene
    data = analysis or analyze_motion(context)
    frames = data["frames"]
    cdata = data.get("color_analysis") or {}
    has_color = bool(cdata.get("has_animated_color")) and len(cdata.get("delta_e", ())) >= 2

    width = 1500
    height = 1480 if has_color else 1050
    y_shift = 430 if has_color else 0

    canvas = np.empty((height, width, 4), dtype=np.float32)
    canvas[..., 0] = 0.035
    canvas[..., 1] = 0.035
    canvas[..., 2] = 0.045
    canvas[..., 3] = 1.0

    left, right, info_x = 175, 1120, 1160
    # Personagem: os ossos principais; objeto: o próprio alvo
    roles = [r for r in ("Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot") if r in data["speed"]] or list(data["speed"])
    colors = {**dict.fromkeys(roles, (0.25, 0.80, 1.0)), **GRAPH_COLORS, "AngEnergy": (0.28, 0.85, 1.0)}
    energy_series: dict[str, Any] = {"Energy": data["energy"]}
    rots = data.get("rotations") or {}
    if rots and len(frames) >= 2:
        ang_e = np.zeros(len(frames), dtype=np.float64)
        for q_list in rots.values():
            if len(q_list) != len(frames):
                continue
            q_arr = np.array([(q.w, q.x, q.y, q.z) if hasattr(q, "w") else q for q in q_list], dtype=np.float64)
            dots = np.clip(np.abs(np.einsum("ij,ij->i", q_arr[:-1], q_arr[1:])), 0.0, 1.0)
            degs = np.degrees(2.0 * np.arccos(dots))
            ang_e[1:] = np.maximum(ang_e[1:], degs * 0.01)
        if float(np.max(ang_e)) > 1e-4:
            energy_series["AngEnergy"] = ang_e.tolist()

    panels = [
        {"title": "VELOCIDADE", "unit": "M/FRAME", "bottom": 720 + y_shift, "top": 970 + y_shift,
         "series": {r: data["speed"][r] for r in roles}, "zero": True},
        {"title": "ALTURA", "unit": "M", "bottom": 390 + y_shift, "top": 640 + y_shift,
         "series": {r: data["height"][r] for r in roles}, "zero": False},
        {"title": "ENERGIA", "unit": "LIN / ANG(0.01*GRAUS)", "bottom": 60 + y_shift, "top": 310 + y_shift,
         "series": energy_series, "zero": True},
    ]
    if has_color:
        panels.append({
            "title": "COR ENERGIA/DE",
            "unit": "OKLAB DE/FRAME",
            "bottom": 250,
            "top": 420,
            "series": {"ColorDE": cdata.get("delta_e", [])},
            "zero": True,
        })
        panels.append({
            "title": "COR COBERTURA",
            "unit": "FRACAO SUPERFICIE",
            "bottom": 95,
            "top": 205,
            "series": {"Coverage": cdata.get("coverage", [])},
            "zero": True,
        })
    frame_indices = sorted(set(round(i * (len(frames) - 1) / 4) for i in range(5)))

    for panel in panels:
        bottom, top, selected = panel["bottom"], panel["top"], panel["series"]
        flat = [value for values in selected.values() for value in values]
        if panel["zero"]:
            lo, hi = 0.0, max(flat, default=1.0)
        else:
            lo, hi = (min(flat), max(flat)) if flat else (0.0, 1.0)
        if abs(hi - lo) < 1e-9:
            hi = lo + 1.0
        pad = (hi - lo) * 0.06
        if panel["zero"]:
            hi += pad
        else:
            lo -= pad
            hi += pad

        np_draw_text(canvas, 20, top + 14, panel["title"], (0.92, 0.92, 0.95), 2)
        np_draw_text(canvas, 20, top - 28, panel["unit"], (0.65, 0.67, 0.72), 1)
        for tick in range(6):
            ratio = tick / 5.0
            y = bottom + (top - bottom) * ratio
            value = lo + (hi - lo) * ratio
            np_draw_line(canvas, left, y, right, y, (0.16, 0.16, 0.19), 1)
            np_draw_text(canvas, 92, y - 4, tick_text(value, (hi - lo) / 5.0), (0.68, 0.70, 0.74), 1)
        for index in frame_indices:
            x = left + (right - left) * index / max(1, len(frames) - 1)
            np_draw_line(canvas, x, bottom, x, top, (0.11, 0.11, 0.14), 1)
            np_draw_text(canvas, x - 10, bottom - 20, str(frames[index]), (0.72, 0.74, 0.78), 1)
        np_draw_text(canvas, right - 55, bottom - 35, "FRAME", (0.62, 0.64, 0.69), 1)

        for role, values in selected.items():
            color = colors.get(role, (0.28, 0.85, 1.0) if role == "ColorDE" else ((0.20, 0.92, 0.55) if role == "Coverage" else (0.85, 0.85, 0.90)))
            n_v = max(1, len(values) - 1)
            for i in range(1, len(values)):
                x0 = left + (right - left) * (i - 1) / n_v
                x1 = left + (right - left) * i / n_v
                y0 = bottom + (top - bottom) * (values[i - 1] - lo) / (hi - lo)
                y1 = bottom + (top - bottom) * (values[i] - lo) / (hi - lo)
                np_draw_line(canvas, x0, y0, x1, y1, color, 2)
            if values:
                peak_i = max(range(len(values)), key=values.__getitem__)
                px = left + (right - left) * peak_i / n_v
                py = bottom + (top - bottom) * (values[peak_i] - lo) / (hi - lo)
                np_draw_line(canvas, px - 5, py, px + 5, py, color, 2)
                np_draw_line(canvas, px, py - 5, px, py + 5, color, 2)

        np_draw_line(canvas, left, bottom, right, bottom, (0.7, 0.7, 0.75), 1)
        np_draw_line(canvas, left, bottom, left, top, (0.7, 0.7, 0.75), 1)

    if has_color:
        # Tira de cor (média sRGB por frame ao longo do tempo)
        strip = cdata.get("color_strip_srgb", [])
        if strip:
            np_draw_text(canvas, 20, 38, "TIRA DE COR", (0.92, 0.92, 0.95), 2)
            sy0, sy1 = 24, 58
            n_s = len(strip)
            for i, rgb in enumerate(strip):
                x0 = int(left + (right - left) * (i / float(n_s)))
                x1 = max(x0 + 1, int(left + (right - left) * ((i + 1) / float(n_s))))
                canvas[sy0:sy1, x0:min(right, x1), :3] = np.clip(rgb[:3], 0.0, 1.0)
                canvas[sy0:sy1, x0:min(right, x1), 3] = 1.0
        # Marcações de alertas de cor no painel de ΔE
        c_issues = cdata.get("issues", [])
        if c_issues:
            f0, f1 = frames[0], frames[-1]
            fspan = max(1, f1 - f0)
            for ci in c_issues:
                col_i = (1.0, 0.25, 0.22) if ci.get("severity") == "ALTO" else (1.0, 0.76, 0.18)
                ix = int(left + (right - left) * ((ci["frame"] - f0) / float(fspan)))
                np_draw_line(canvas, ix, 250, ix, 268, col_i, 2)

        np_draw_text(canvas, info_x, 405, "COR & RITMO", (0.28, 0.85, 1.0), 2)
        np_draw_text(canvas, info_x, 375, f"DE MEDIO {cdata.get('mean_delta_e', 0.0):.4f}", (0.88, 0.90, 0.94), 1)
        np_draw_text(canvas, info_x, 350, f"DE PICO  {cdata.get('peak_delta_e', 0.0):.4f}", (0.88, 0.90, 0.94), 1)
        np_draw_text(canvas, info_x, 325, f"LOOP DE  {cdata.get('loop_delta_e', 0.0):.4f}", (0.88, 0.90, 0.94), 1)
        np_draw_text(canvas, info_x, 300, f"COB MED  {cdata.get('coverage_mean', 0.0)*100:.1f}%", (0.88, 0.90, 0.94), 1)
        np_draw_text(canvas, info_x, 275, f"DOMINANTES {cdata.get('dominant_count', 0)}", (0.88, 0.90, 0.94), 1)
        dom = cdata.get("dominant_colors", [])[:12]
        for di, dcol in enumerate(dom):
            cx = info_x + (di % 6) * 44
            cy = 215 - (di // 6) * 34
            canvas[cy:cy + 24, cx:cx + 34, :3] = np.clip(dcol["srgb"][:3], 0.0, 1.0)
            canvas[cy:cy + 24, cx:cx + 34, 3] = 1.0

    known = data.get("overall_score") is not None
    np_draw_text(canvas, info_x, 985 + y_shift, f"SCORE {_score_text(data.get('overall_score'), 0)}{'/100' if known else ''}", (0.25, 0.95, 0.60), 2)
    np_draw_text(canvas, info_x, 950 + y_shift, "LEGENDA", (1, 1, 1), 2)
    for row, role in enumerate(roles):
        y = (912 + y_shift) - row * 34
        np_draw_line(canvas, info_x, y, info_x + 32, y, colors[role], 3)
        np_draw_text(canvas, info_x + 45, y - 5, role.upper(), (0.88, 0.89, 0.92), 1)
    for row, (name, text) in enumerate((("Energy", "LINEAR"), ("AngEnergy", "ANGULAR"))):
        if name in energy_series:
            np_draw_line(canvas, info_x, 300 + y_shift - row * 34, info_x + 32, 300 + y_shift - row * 34, colors[name], 3)
            np_draw_text(canvas, info_x + 45, 295 + y_shift - row * 34, text, (0.88, 0.89, 0.92), 1)
    np_draw_text(canvas, info_x, 665 + y_shift, "PICOS", (1, 1, 1), 2)
    for row, role in enumerate(roles):
        values = data["speed"][role]
        peak_i = max(range(len(values)), key=values.__getitem__)
        text = f"{role.upper()} F{frames[peak_i]} {values[peak_i]:.3f}"
        np_draw_text(canvas, info_x, (630 + y_shift) - row * 32, text, colors[role], 1)

    image = bpy.data.images.get("ML_Graphs") or bpy.data.images.new("ML_Graphs", width, height)
    if image.size[0] != width or image.size[1] != height:
        bpy.data.images.remove(image)
        image = bpy.data.images.new("ML_Graphs", width, height)
    image.pixels.foreach_set(canvas.ravel())
    image.update()
    output_path = output_path or os.path.join(_ensure_output_dir(scene), "motion_lens_graphs.png")
    image.filepath_raw = output_path
    image.file_format = 'PNG'
    image.save()
    return output_path
