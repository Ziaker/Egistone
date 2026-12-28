"""Gerador SVG vetorial puro (Python + NumPy, sem PIL/GPU/Blender) para revisão do criador."""
from __future__ import annotations

import html
import math
from typing import Any

import numpy as np

from .models import CATEGORY_LABELS

_PALETTE = {
    "bg": "#0f1117",
    "panel": "#171a23",
    "panel2": "#131620",
    "border": "#2b3145",
    "text": "#eef1f8",
    "muted": "#939bb2",
    "accent": "#47b5ff",
    "ok": "#2ce083",
    "warn": "#f9b938",
    "err": "#f7524f",
    "before": "#6488b4",
}


def _normalize_mask_2d(mask: np.ndarray | None) -> np.ndarray | None:
    if mask is None:
        return None
    arr = np.asarray(mask)
    if arr.size == 0:
        return None
    if arr.ndim == 2:
        return arr.astype(bool)
    if arr.ndim == 3:
        if arr.shape[2] <= 4:
            return np.any(arr > 0, axis=2)
        return np.any(arr > 0, axis=0)
    raise ValueError(f"Máscara deve ser 2D ou 3D, recebido shape {arr.shape}.")


def _mask_to_rle_rects(
    mask_2d: np.ndarray,
    px: float,
    py: float,
    pw: float,
    ph: float,
) -> list[str]:
    h, w = mask_2d.shape
    if h <= 0 or w <= 0:
        return []
    sx = pw / float(w)
    sy = ph / float(h)
    rect_h = sy + 0.15 if sy < 4.0 else sy
    rects: list[str] = []
    for row_idx in range(h):
        row = mask_2d[row_idx]
        if not np.any(row):
            continue
        padded = np.empty(w + 2, dtype=np.int8)
        padded[0] = 0
        padded[1:-1] = row.astype(np.int8)
        padded[-1] = 0
        diff = np.diff(padded)
        starts = np.flatnonzero(diff == 1)
        ends = np.flatnonzero(diff == -1)
        ry = py + row_idx * sy
        for start, end in zip(starts, ends):
            rx = px + int(start) * sx
            rw = int(end - start) * sx
            rects.append(
                f'<rect x="{rx:.2f}" y="{ry:.2f}" width="{rw:.2f}" height="{rect_h:.2f}"/>'
            )
    return rects


def _map_action_line(
    action_line: np.ndarray,
    mask_shape: tuple[int, int] | None,
    px: float,
    py: float,
    pw: float,
    ph: float,
) -> str:
    pts = np.asarray(action_line, dtype=float)
    if pts.ndim != 2 or pts.shape[0] < 2 or pts.shape[1] < 2:
        return ""
    pts2 = pts[:, :2]
    finite_mask = np.all(np.isfinite(pts2), axis=1)
    pts2 = pts2[finite_mask]
    if pts2.shape[0] < 2:
        return ""

    min_v = float(np.min(pts2))
    max_v = float(np.max(pts2))
    if -0.02 <= min_v and max_v <= 1.02:
        nx = np.clip(pts2[:, 0], 0.0, 1.0)
        ny = np.clip(pts2[:, 1], 0.0, 1.0)
    elif mask_shape is not None and mask_shape[0] > 0 and mask_shape[1] > 0:
        mh, mw = mask_shape
        nx = np.clip(pts2[:, 0] / float(mw), 0.0, 1.0)
        ny = np.clip(pts2[:, 1] / float(mh), 0.0, 1.0)
    else:
        span_x = max(1e-6, float(np.ptp(pts2[:, 0])))
        span_y = max(1e-6, float(np.ptp(pts2[:, 1])))
        nx = (pts2[:, 0] - float(np.min(pts2[:, 0]))) / span_x
        ny = (pts2[:, 1] - float(np.min(pts2[:, 1]))) / span_y

    coords = [f"{px + float(x) * pw:.2f},{py + float(y) * ph:.2f}" for x, y in zip(nx, ny)]
    points_attr = " ".join(coords)
    first_x, first_y = coords[0].split(",")
    last_x, last_y = coords[-1].split(",")
    return (
        f'<polyline points="{points_attr}" fill="none" stroke="{_PALETTE["warn"]}" '
        f'stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>'
        f'<circle cx="{first_x}" cy="{first_y}" r="3.2" fill="{_PALETTE["warn"]}"/>'
        f'<circle cx="{last_x}" cy="{last_y}" r="3.2" fill="{_PALETTE["ok"]}"/>'
    )


def render_silhouette_svg(
    masks_before: np.ndarray | None,
    masks_after: np.ndarray | None,
    title: str = "Silhueta & EBU R95",
    width: int = 420,
    height: int = 300,
    show_safe_frame: bool = True,
    action_line: np.ndarray | None = None,
) -> str:
    """Renderiza silhuetas (RLE em ``<rect>``), margem EBU R95 3,5% e linha de ação."""
    w = max(180, int(width))
    h = max(140, int(height))
    m_before = _normalize_mask_2d(masks_before)
    m_after = _normalize_mask_2d(masks_after)
    escaped_title = html.escape(title)

    header_h = 32.0
    pad = 12.0
    gap = 12.0
    body_y = header_h + 4.0
    body_h = max(60.0, float(h) - body_y - pad)

    panels: list[tuple[str, np.ndarray | None, str, float, float, float, float, bool]] = []
    if m_before is not None and m_after is not None:
        panel_w = (float(w) - 2.0 * pad - gap) / 2.0
        panels.append(("Antes", m_before, _PALETTE["before"], pad, body_y, panel_w, body_h, False))
        panels.append(("Depois", m_after, _PALETTE["accent"], pad + panel_w + gap, body_y, panel_w, body_h, True))
    elif m_after is not None:
        panel_w = float(w) - 2.0 * pad
        panels.append(("Candidata", m_after, _PALETTE["accent"], pad, body_y, panel_w, body_h, True))
    elif m_before is not None:
        panel_w = float(w) - 2.0 * pad
        panels.append(("Referência", m_before, _PALETTE["before"], pad, body_y, panel_w, body_h, True))
    else:
        panel_w = float(w) - 2.0 * pad
        panels.append(("Sem silhueta", None, _PALETTE["muted"], pad, body_y, panel_w, body_h, True))

    parts: list[str] = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" role="img" aria-label="{escaped_title}">',
        f'<rect x="0" y="0" width="{w}" height="{h}" rx="10" fill="{_PALETTE["panel"]}" stroke="{_PALETTE["border"]}"/>',
        f'<text x="{pad:.1f}" y="21" fill="{_PALETTE["text"]}" font-family="system-ui, sans-serif" font-size="13" font-weight="700">{escaped_title}</text>',
    ]

    for label, mask, fill_color, px, py, pw, ph, draw_action in panels:
        parts.append(
            f'<rect x="{px:.2f}" y="{py:.2f}" width="{pw:.2f}" height="{ph:.2f}" '
            f'rx="6" fill="{_PALETTE["panel2"]}" stroke="{_PALETTE["border"]}"/>'
        )
        parts.append(
            f'<text x="{px + 8:.2f}" y="{py + 15:.2f}" fill="{_PALETTE["muted"]}" '
            f'font-family="system-ui, sans-serif" font-size="10.5" font-weight="600">{html.escape(label)}</text>'
        )

        inner_pad_top = 20.0
        inner_pad = 6.0
        ix = px + inner_pad
        iy = py + inner_pad_top
        iw = max(20.0, pw - 2.0 * inner_pad)
        ih = max(20.0, ph - inner_pad_top - inner_pad)

        if mask is not None:
            rects = _mask_to_rle_rects(mask, ix, iy, iw, ih)
            parts.append(f'<g fill="{fill_color}" fill-opacity="0.86">')
            parts.extend(rects)
            parts.append("</g>")
        else:
            parts.append(
                f'<text x="{ix + iw / 2:.2f}" y="{iy + ih / 2:.2f}" text-anchor="middle" '
                f'fill="{_PALETTE["muted"]}" font-family="system-ui, sans-serif" font-size="11">Sem máscara</text>'
            )

        if show_safe_frame:
            mx = iw * 0.035
            my = ih * 0.035
            parts.append(
                f'<rect x="{ix + mx:.2f}" y="{iy + my:.2f}" '
                f'width="{max(4.0, iw - 2.0 * mx):.2f}" height="{max(4.0, ih - 2.0 * my):.2f}" '
                f'fill="none" stroke="{_PALETTE["warn"]}" stroke-width="1.1" '
                f'stroke-dasharray="5,4" stroke-opacity="0.8"/>'
            )
            parts.append(
                f'<text x="{ix + iw - mx - 4:.2f}" y="{iy + ih - my - 4:.2f}" text-anchor="end" '
                f'fill="{_PALETTE["warn"]}" fill-opacity="0.85" font-family="system-ui, sans-serif" '
                f'font-size="9">EBU R95 3.5%</text>'
            )

        if draw_action and action_line is not None:
            shape = mask.shape if mask is not None else None
            overlay = _map_action_line(action_line, shape, ix, iy, iw, ih)
            if overlay:
                parts.append(overlay)

    parts.append("</svg>")
    return "\n".join(parts)


def _select_2d_axes(points_list: list[np.ndarray]) -> tuple[int, int]:
    stacked = np.vstack([pts for pts in points_list if pts.size > 0])
    if stacked.shape[1] <= 2:
        return (0, 1)
    variances = np.var(stacked[:, :3], axis=0)
    drop_axis = int(np.argmin(variances))
    axes = [idx for idx in (0, 1, 2) if idx != drop_axis]
    return (axes[0], axes[1])


def _speed_color(ratio: float) -> str:
    t = max(0.0, min(1.0, float(ratio)))
    if t <= 0.5:
        u = t / 0.5
        # azul (#3b82f6) -> amarelo (#f9b938)
        r = int(round(0x3B + (0xF9 - 0x3B) * u))
        g = int(round(0x82 + (0xB9 - 0x82) * u))
        b = int(round(0xF6 + (0x38 - 0xF6) * u))
    else:
        u = (t - 0.5) / 0.5
        # amarelo (#f9b938) -> vermelho (#f7524f)
        r = int(round(0xF9 + (0xF7 - 0xF9) * u))
        g = int(round(0xB9 + (0x52 - 0xB9) * u))
        b = int(round(0x38 + (0x4F - 0x38) * u))
    return f"#{r:02x}{g:02x}{b:02x}"


def render_arc_beads_svg(
    points_after: np.ndarray,
    points_before: np.ndarray | None = None,
    issue_indices: list[int] | None = None,
    title: str = "Arco & Espacamento",
    width: int = 420,
    height: int = 280,
) -> str:
    """Renderiza arcos 2D/3D com contas de espaçamento por velocidade e anéis de alerta."""
    w = max(200, int(width))
    h = max(160, int(height))
    escaped_title = html.escape(title)

    after_arr = np.asarray(points_after, dtype=float)
    if after_arr.ndim == 1 and after_arr.size >= 2:
        after_arr = after_arr.reshape(1, -1)
    before_arr: np.ndarray | None = None
    if points_before is not None:
        tmp_before = np.asarray(points_before, dtype=float)
        if tmp_before.ndim == 1 and tmp_before.size >= 2:
            tmp_before = tmp_before.reshape(1, -1)
        if tmp_before.ndim == 2 and tmp_before.shape[0] > 0 and tmp_before.shape[1] >= 2:
            before_arr = tmp_before

    pad = 14.0
    header_h = 34.0
    plot_x = pad + 8.0
    plot_y = header_h + 6.0
    plot_w = max(40.0, float(w) - 2.0 * (pad + 8.0))
    plot_h = max(40.0, float(h) - plot_y - pad - 18.0)

    parts: list[str] = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" role="img" aria-label="{escaped_title}">',
        f'<rect x="0" y="0" width="{w}" height="{h}" rx="10" fill="{_PALETTE["panel"]}" stroke="{_PALETTE["border"]}"/>',
        f'<text x="{pad:.1f}" y="22" fill="{_PALETTE["text"]}" font-family="system-ui, sans-serif" font-size="13" font-weight="700">{escaped_title}</text>',
        f'<rect x="{pad:.1f}" y="{header_h:.1f}" width="{w - 2 * pad:.1f}" height="{h - header_h - pad:.1f}" rx="8" fill="{_PALETTE["panel2"]}" stroke="{_PALETTE["border"]}"/>',
    ]

    if after_arr.ndim != 2 or after_arr.shape[0] == 0 or after_arr.shape[1] < 2:
        parts.append(
            f'<text x="{w / 2:.1f}" y="{h / 2:.1f}" text-anchor="middle" fill="{_PALETTE["muted"]}" '
            f'font-family="system-ui, sans-serif" font-size="11.5">Sem pontos suficientes</text>'
        )
        parts.append("</svg>")
        return "\n".join(parts)

    valid_sets = [after_arr]
    if before_arr is not None:
        valid_sets.append(before_arr)
    ax_x, ax_y = _select_2d_axes(valid_sets)
    axis_names = ("X", "Y", "Z")
    plane_label = f"Plano {axis_names[ax_x]}{axis_names[ax_y]}" if after_arr.shape[1] >= 3 else "Plano 2D"
    parts.append(
        f'<text x="{w - pad - 6:.1f}" y="22" text-anchor="end" fill="{_PALETTE["muted"]}" '
        f'font-family="system-ui, sans-serif" font-size="10.5">{plane_label}</text>'
    )

    after_2d = after_arr[:, [ax_x, ax_y]]
    all_2d = after_2d if before_arr is None else np.vstack([after_2d, before_arr[:, [ax_x, ax_y]]])
    finite_all = all_2d[np.all(np.isfinite(all_2d), axis=1)]
    if finite_all.shape[0] == 0:
        parts.append("</svg>")
        return "\n".join(parts)

    min_x, min_y = np.min(finite_all, axis=0)
    max_x, max_y = np.max(finite_all, axis=0)
    span_x = max(1e-6, float(max_x - min_x))
    span_y = max(1e-6, float(max_y - min_y))
    scale = min(plot_w / span_x, plot_h / span_y)
    offset_x = plot_x + (plot_w - span_x * scale) / 2.0
    offset_y = plot_y + (plot_h - span_y * scale) / 2.0

    def _to_svg(pt: np.ndarray) -> tuple[float, float]:
        sx = offset_x + (float(pt[0]) - float(min_x)) * scale
        sy = offset_y + (float(max_y) - float(pt[1])) * scale
        return sx, sy

    if before_arr is not None:
        b2d = before_arr[:, [ax_x, ax_y]]
        b_pts = [_to_svg(p) for p in b2d if np.all(np.isfinite(p))]
        if len(b_pts) >= 2:
            b_str = " ".join(f"{x:.2f},{y:.2f}" for x, y in b_pts)
            parts.append(
                f'<polyline points="{b_str}" fill="none" stroke="{_PALETTE["before"]}" '
                f'stroke-width="1.8" stroke-dasharray="5,4" stroke-opacity="0.85"/>'
            )

    a_pts = [_to_svg(p) if np.all(np.isfinite(p)) else None for p in after_2d]
    valid_a_pts = [p for p in a_pts if p is not None]
    if len(valid_a_pts) >= 2:
        a_str = " ".join(f"{x:.2f},{y:.2f}" for x, y in valid_a_pts)
        parts.append(
            f'<polyline points="{a_str}" fill="none" stroke="{_PALETTE["accent"]}" '
            f'stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>'
        )

    n_pts = after_arr.shape[0]
    speeds = np.zeros(n_pts, dtype=float)
    if n_pts >= 2:
        diffs = np.linalg.norm(np.diff(after_arr, axis=0), axis=1)
        diffs = np.where(np.isfinite(diffs), diffs, 0.0)
        speeds[1:] = diffs
        speeds[0] = diffs[0]
    max_speed = float(np.max(speeds)) if n_pts > 0 else 0.0
    min_speed = float(np.min(speeds)) if n_pts > 0 else 0.0
    speed_span = max(1e-9, max_speed - min_speed)

    issue_set = {int(idx) for idx in (issue_indices or []) if 0 <= int(idx) < n_pts}
    for idx, svg_pt in enumerate(a_pts):
        if svg_pt is None:
            continue
        ratio = (float(speeds[idx]) - min_speed) / speed_span if max_speed > min_speed else 0.35
        radius = 2.6 + 2.8 * ratio
        color = _speed_color(ratio)
        cx, cy = svg_pt
        parts.append(
            f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="{radius:.2f}" '
            f'fill="{color}" stroke="{_PALETTE["bg"]}" stroke-width="1"/>'
        )
        if idx in issue_set:
            parts.append(
                f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="{radius + 4.0:.2f}" '
                f'fill="none" stroke="{_PALETTE["err"]}" stroke-width="2"/>'
            )

    legend_y = h - pad - 5.0
    parts.append(
        f'<text x="{pad + 8:.1f}" y="{legend_y:.1f}" fill="{_PALETTE["muted"]}" '
        f'font-family="system-ui, sans-serif" font-size="9.5">'
        f'Tracejado: Antes | Sólido: Depois | Contas: lento (azul) → rápido (vermelho)</text>'
    )
    parts.append("</svg>")
    return "\n".join(parts)


def render_ab_metric_svg(
    before_scores: dict[str, float | None],
    after_scores: dict[str, float | None],
    width: int = 480,
    height: int = 220,
) -> str:
    """Gráfico de barras horizontal agrupado comparando notas Antes x Depois (0..100)."""
    w = max(280, int(width))
    keys: list[str] = []
    for source in (before_scores, after_scores):
        for k in source:
            if k not in keys:
                keys.append(k)

    header_h = 34.0
    pad = 14.0
    n_rows = max(1, len(keys))
    row_h = max(24.0, (float(height) - header_h - pad) / float(n_rows))
    h = max(int(height), int(math.ceil(header_h + pad + n_rows * row_h)))

    label_w = min(155.0, w * 0.34)
    delta_w = 68.0
    bar_x = pad + label_w
    bar_max_w = max(60.0, float(w) - bar_x - delta_w - pad)

    parts: list[str] = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" role="img" aria-label="Comparação A/B de Pilares">',
        f'<rect x="0" y="0" width="{w}" height="{h}" rx="10" fill="{_PALETTE["panel"]}" stroke="{_PALETTE["border"]}"/>',
        f'<text x="{pad:.1f}" y="22" fill="{_PALETTE["text"]}" font-family="system-ui, sans-serif" font-size="13" font-weight="700">Pilares A/B (Antes × Depois)</text>',
        f'<rect x="{w - 135:.1f}" y="12" width="10" height="10" rx="2" fill="{_PALETTE["before"]}"/>',
        f'<text x="{w - 121:.1f}" y="21" fill="{_PALETTE["muted"]}" font-family="system-ui, sans-serif" font-size="10">Antes</text>',
        f'<rect x="{w - 75:.1f}" y="12" width="10" height="10" rx="2" fill="{_PALETTE["accent"]}"/>',
        f'<text x="{w - 61:.1f}" y="21" fill="{_PALETTE["muted"]}" font-family="system-ui, sans-serif" font-size="10">Depois</text>',
    ]

    if not keys:
        parts.append(
            f'<text x="{w / 2:.1f}" y="{h / 2:.1f}" text-anchor="middle" fill="{_PALETTE["muted"]}" '
            f'font-family="system-ui, sans-serif" font-size="11.5">Sem pilares avaliados</text>'
        )
        parts.append("</svg>")
        return "\n".join(parts)

    def _valid_score(val: Any) -> float | None:
        if val is None or isinstance(val, bool):
            return None
        try:
            num = float(val)
        except (TypeError, ValueError):
            return None
        if not math.isfinite(num):
            return None
        return max(0.0, min(100.0, num))

    for idx, key in enumerate(keys):
        ry = header_h + idx * row_h
        label = CATEGORY_LABELS.get(key, key)
        b_val = _valid_score(before_scores.get(key))
        a_val = _valid_score(after_scores.get(key))

        parts.append(
            f'<text x="{pad:.1f}" y="{ry + row_h * 0.62:.2f}" fill="{_PALETTE["text"]}" '
            f'font-family="system-ui, sans-serif" font-size="11">{html.escape(str(label))}</text>'
        )

        bar_h = max(6.0, min(9.0, (row_h - 8.0) / 2.0))
        top_bar_y = ry + (row_h - 2.0 * bar_h - 2.0) / 2.0
        bot_bar_y = top_bar_y + bar_h + 2.0

        parts.append(
            f'<rect x="{bar_x:.2f}" y="{top_bar_y:.2f}" width="{bar_max_w:.2f}" height="{bar_h:.2f}" rx="3" fill="#23283a"/>'
        )
        parts.append(
            f'<rect x="{bar_x:.2f}" y="{bot_bar_y:.2f}" width="{bar_max_w:.2f}" height="{bar_h:.2f}" rx="3" fill="#23283a"/>'
        )

        if b_val is not None:
            bw = (b_val / 100.0) * bar_max_w
            parts.append(
                f'<rect x="{bar_x:.2f}" y="{top_bar_y:.2f}" width="{bw:.2f}" height="{bar_h:.2f}" rx="3" fill="{_PALETTE["before"]}"/>'
            )

        after_color = _PALETTE["accent"]
        if b_val is not None and a_val is not None:
            if a_val - b_val > 0.05:
                after_color = _PALETTE["ok"]
            elif a_val - b_val < -0.05:
                after_color = _PALETTE["err"]

        if a_val is not None:
            aw = (a_val / 100.0) * bar_max_w
            parts.append(
                f'<rect x="{bar_x:.2f}" y="{bot_bar_y:.2f}" width="{aw:.2f}" height="{bar_h:.2f}" rx="3" fill="{after_color}"/>'
            )

        if b_val is not None and a_val is not None:
            delta = a_val - b_val
            delta_text = f"{delta:+.1f}"
            delta_color = (
                _PALETTE["ok"]
                if delta > 0.05
                else _PALETTE["err"]
                if delta < -0.05
                else _PALETTE["muted"]
            )
        else:
            delta_text = "N/A"
            delta_color = _PALETTE["muted"]

        parts.append(
            f'<text x="{w - pad:.1f}" y="{ry + row_h * 0.62:.2f}" text-anchor="end" '
            f'fill="{delta_color}" font-family="system-ui, sans-serif" font-size="11" font-weight="700">{delta_text}</text>'
        )

    parts.append("</svg>")
    return "\n".join(parts)
