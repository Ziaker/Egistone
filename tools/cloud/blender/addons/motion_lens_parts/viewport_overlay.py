"""Motor de visualização ao vivo no Viewport 3D via GPU/BLF (zero objetos temporários na cena)."""
from __future__ import annotations

import math
from typing import Any

import bpy
from mathutils import Vector

from .analysis import analyze_motion, get_last_analysis
from .common import GRAPH_COLORS, SKELETON_EDGES, _color, resolve_target
from .fixes import get_preview_session
from .models import AnalysisResult, CATEGORY_CONTRACT, SEVERITY_HIGH, SEVERITY_MEDIUM, STATUS_NOT_EVALUATED, score_text
from .sampler import add_live_callback, remove_live_callback
from .version import VERSION_TEXT


_HANDLE_3D = None
_HANDLE_2D = None

# Geometria do HUD 2D em pixels (x, y, largura, altura) para hit-testing no operador modal
HUD_RECT = (18, 18, 430, 148)
HUD_GRAPH_RECT = (32, 34, 398, 62)

# Cache leve de segmentos de esqueleto por frame para Onion-Skin GPU sem criar objetos na cena
_GHOST_SEG_CACHE: dict[tuple[str, str], dict[int, list[tuple[tuple[float, float, float], tuple[float, float, float]]]]] = {}


_GAP = "  ·  "


def _two_lines(parts: list[str], room: float, measure) -> list[str] | None:
    """As partes em uma linha ou, sem espaço, nas duas mais iguais que couberem; None se nem assim couberem."""
    cuts = [len(parts)] + sorted(range(1, len(parts)), key=lambda i: abs(2 * i - len(parts)))
    for cut in cuts:
        lines = [_GAP.join(group) for group in (parts[:cut], parts[cut:]) if group]
        if max(measure(line) for line in lines) <= room:
            return lines
    return None


def pillar_lines(scores, tail: str, room: float, measure) -> list[str]:
    """Pilares com nota em uma linha ou duas; só encurta os nomes se nem assim couberem no cartão."""
    used = [c for c in scores if c.weight > 0]
    parts = [tail]
    for size in (40, 12, 9, 7, 5, 4, 3):
        parts = [f"{c.label[:size].strip()} {score_text(c.score)}" for c in used] + [tail]
        lines = _two_lines(parts, room, measure)
        if lines:
            return lines
    return [line for line in (_GAP.join(parts[:-1]), tail) if line]


def title_text(parts: list[str], tag: str, room: float, measure) -> tuple[str, int]:
    """Título do HUD e o tamanho da letra em que ele cabe ao lado da nota: sai a etiqueta do cache, a letra diminui, sai o nome do add-on."""
    name, short = "  |  ".join(parts), "  |  ".join(parts[1:])
    for text, size in ((f"{name}  {tag}", 13), *((t, size) for t in (name, short) for size in (13, 12, 11, 10))):
        if measure(text, size) <= room:
            break
    return text, size


def clear_overlay_caches() -> None:
    _GHOST_SEG_CACHE.clear()


def tag_redraw_all_view3d() -> None:
    wm = getattr(bpy.context, "window_manager", None)
    if wm is None:
        return
    for win in getattr(wm, "windows", ()):
        scr = getattr(win, "screen", None)
        if scr is None:
            continue
        for area in getattr(scr, "areas", ()):
            if area.type == 'VIEW_3D':
                area.tag_redraw()


def _get_shader(kind: str):
    import gpu
    if kind == "SMOOTH":
        for name in ("SMOOTH_COLOR", "3D_SMOOTH_COLOR", "2D_SMOOTH_COLOR"):
            try:
                return gpu.shader.from_builtin(name)
            except Exception:
                continue
    for name in ("UNIFORM_COLOR", "3D_UNIFORM_COLOR", "2D_UNIFORM_COLOR"):
        try:
            return gpu.shader.from_builtin(name)
        except Exception:
            continue
    return None


def _severity_rgba(severity: str, alpha: float = 0.95) -> tuple[float, float, float, float]:
    if severity == SEVERITY_HIGH:
        return (1.0, 0.22, 0.20, alpha)
    if severity == SEVERITY_MEDIUM:
        return (1.0, 0.72, 0.16, alpha)
    return (0.28, 0.76, 1.0, alpha)


_SHORT_LABELS = {
    "timing": "Timing", "arcs_overlap": "Arcos", "contacts_weight": "Contato", "rig_hygiene": "Rig", "contract": "Contrato",
    "handoff": "Gesto", "screen_reading": "Tela", "spin": "Giro", "color_rhythm": "Cor",
}


def _pillar_parts(analysis: AnalysisResult) -> list[str]:
    """Personagem: os quatro pilares de sempre, contrato e cor. Objeto: os quatro de nota mais baixa. E quantos ficaram sem dados."""
    scores = analysis.category_scores
    known = [k for k, c in scores.items() if c.evaluated]
    shown = sorted(known, key=lambda k: scores[k].score)[:4] if analysis.rig_map.rig_type == "object" else known
    # Em objeto, os nomes do painel: lá esses mesmos pilares se chamam Ritmo, Trajetória, Pouso
    names = {k: c.label for k, c in scores.items()} if analysis.rig_map.rig_type == "object" else _SHORT_LABELS
    parts = [f"{names[k]} {scores[k].score_text}" for k in known if k in shown]
    blank = sum(1 for k, c in scores.items() if not c.evaluated and k != CATEGORY_CONTRACT)
    if blank:
        parts.append(f"sem dados: {blank}")
    alerts, notices = analysis.counts
    return [*parts, f"Alertas: {alerts}", *([f"Avisos: {notices}"] if notices else [])]


def _pillar_line(analysis: AnalysisResult) -> str:
    return _GAP.join(_pillar_parts(analysis))


def _score_rgba(score: float | None, alpha: float = 1.0) -> tuple[float, float, float, float]:
    if score is None:
        return (0.58, 0.62, 0.70, alpha)
    if score >= 85.0:
        return (0.18, 0.88, 0.52, alpha)
    if score >= 65.0:
        return (0.98, 0.74, 0.18, alpha)
    return (0.96, 0.26, 0.24, alpha)


def _heat_rgba(norm_val: float, alpha: float = 0.92) -> tuple[float, float, float, float]:
    t = max(0.0, min(1.0, float(norm_val)))
    if t < 0.5:
        u = t * 2.0
        return (0.15 + 0.80 * u, 0.55 + 0.35 * u, 1.0 - 0.80 * u, alpha)
    u = (t - 0.5) * 2.0
    return (0.95 + 0.05 * u, 0.90 - 0.72 * u, 0.20 - 0.12 * u, alpha)


def _build_skeleton_segments_from_analysis(
    analysis: AnalysisResult,
    frame_idx: int,
) -> list[tuple[tuple[float, float, float], tuple[float, float, float]]]:
    pos = analysis.positions
    segs = []
    used_pairs = set()
    for r_a, r_b in SKELETON_EDGES:
        if r_a == "Hips" and r_b == "Head" and ("Spine" in pos or "Chest" in pos):
            continue
        if r_a in pos and r_b in pos and frame_idx < len(pos[r_a]) and frame_idx < len(pos[r_b]):
            if (r_a, r_b) in used_pairs:
                continue
            used_pairs.add((r_a, r_b))
            pa = pos[r_a][frame_idx]
            pb = pos[r_b][frame_idx]
            segs.append(((float(pa.x), float(pa.y), float(pa.z)), (float(pb.x), float(pb.y), float(pb.z))))
    return segs


def _diamond_lines_3d(center: tuple[float, float, float], radius: float) -> list[tuple[float, float, float]]:
    cx, cy, cz = center
    top = (cx, cy, cz + radius)
    bot = (cx, cy, cz - radius)
    px = (cx + radius, cy, cz)
    nx = (cx - radius, cy, cz)
    py = (cx, cy + radius, cz)
    ny = (cx, cy - radius, cz)
    pairs = [
        (top, px), (top, nx), (top, py), (top, ny),
        (bot, px), (bot, nx), (bot, py), (bot, ny),
        (px, py), (py, nx), (nx, ny), (ny, px),
    ]
    coords = []
    for a, b in pairs:
        coords.append(a)
        coords.append(b)
    return coords


def _draw_3d_overlay() -> None:
    context = bpy.context
    if context is None or context.scene is None:
        return
    scene = context.scene
    if not getattr(scene, "motion_lens_overlay_enabled", False):
        return
    analysis = get_last_analysis()
    if analysis is None or not analysis.frames:
        return

    try:
        import gpu
        from gpu_extras.batch import batch_for_shader
    except Exception:
        return

    shader_u = _get_shader("UNIFORM")
    shader_s = _get_shader("SMOOTH")
    if shader_u is None:
        return

    frames = analysis.frames
    n = len(frames)
    f_cur = int(scene.frame_current)
    frame_to_idx = {f: idx for idx, f in enumerate(frames)}
    cur_idx = frame_to_idx.get(f_cur)
    is_object = analysis.rig_map.rig_type == "object"

    old_blend = gpu.state.blend_get()
    old_depth = gpu.state.depth_test_get()
    old_lw = gpu.state.line_width_get()

    try:
        gpu.state.blend_set('ALPHA')
        gpu.state.depth_test_set('LESS_EQUAL')

        # 1. Trilhas 3D coloridas por Velocidade / Curvatura / Tempo
        if getattr(scene, "motion_lens_overlay_trails", True):
            requested_roles = [s.strip() for s in getattr(scene, "motion_lens_bones", "").split(",") if s.strip()]
            if is_object:
                requested_roles = list(analysis.positions)
            color_mode = getattr(scene, "motion_lens_overlay_color_mode", "SPEED")
            gpu.state.line_width_set(2.4)

            for role in requested_roles:
                pts = analysis.positions.get(role)
                if not pts or len(pts) < 2:
                    continue
                coords = [(float(p.x), float(p.y), float(p.z)) for p in pts]
                spds = analysis.speed.get(role, [0.0] * len(coords))
                curvs = analysis.arc_curvature.get(role, [0.0] * len(coords))
                max_spd = max(max(spds, default=0.01), 1e-5)
                base_rgb = GRAPH_COLORS.get(role, (0.25, 0.80, 1.0))

                if shader_s is not None:
                    line_verts = []
                    line_cols = []
                    for i in range(1, len(coords)):
                        for k in (i - 1, i):
                            line_verts.append(coords[k])
                            if color_mode == "SPEED":
                                line_cols.append(_heat_rgba(spds[k] / max_spd, 0.90))
                            elif color_mode == "CURVATURE":
                                line_cols.append(_heat_rgba(curvs[k] / 90.0, 0.90))
                            elif color_mode == "BONE":
                                line_cols.append((*base_rgb, 0.90))
                            else:
                                line_cols.append((*_color(k / max(1, len(coords) - 1)), 0.90))
                    batch = batch_for_shader(shader_s, 'LINES', {"pos": line_verts, "color": line_cols})
                    shader_s.bind()
                    batch.draw(shader_s)
                else:
                    batch = batch_for_shader(shader_u, 'LINE_STRIP', {"pos": coords})
                    shader_u.bind()
                    shader_u.uniform_float("color", (*base_rgb, 0.88))
                    batch.draw(shader_u)

                # Ticks de espaçamento (spacing dots)
                step = max(1, int(getattr(scene, "motion_lens_tick_step", 5)))
                tick_pts = [coords[i] for i in range(0, len(coords), step)]
                if tick_pts:
                    gpu.state.point_size_set(5.5)
                    pt_batch = batch_for_shader(shader_u, 'POINTS', {"pos": tick_pts})
                    shader_u.bind()
                    shader_u.uniform_float("color", (*base_rgb, 0.95))
                    pt_batch.draw(shader_u)

                if cur_idx is not None and cur_idx < len(coords):
                    gpu.state.point_size_set(9.5)
                    cur_batch = batch_for_shader(shader_u, 'POINTS', {"pos": [coords[cur_idx]]})
                    shader_u.bind()
                    shader_u.uniform_float("color", (1.0, 1.0, 1.0, 1.0))
                    cur_batch.draw(shader_u)

        # 2. Ghosts Onion-Skin em GPU (Esqueleto passado = ciano, futuro = laranja; zero objetos na cena)
        if getattr(scene, "motion_lens_overlay_ghosts", True) and cur_idx is not None:
            step = max(1, int(getattr(scene, "motion_lens_ghost_step", 3)))
            count = max(1, int(getattr(scene, "motion_lens_ghost_count", 2)))
            gpu.state.line_width_set(1.8)
            for k in range(1, count + 1):
                alpha = max(0.18, float(getattr(scene, "motion_lens_alpha", 0.45)) * (1.0 - (k - 1) / max(1.5, float(count))))
                for sign, rgb in ((-1, (0.15, 0.85, 1.0)), (1, (1.0, 0.55, 0.15))):
                    g_idx = cur_idx + sign * k * step
                    if 0 <= g_idx < n:
                        segs = _build_skeleton_segments_from_analysis(analysis, g_idx)
                        if segs:
                            flat = [pt for seg in segs for pt in seg]
                            g_batch = batch_for_shader(shader_u, 'LINES', {"pos": flat})
                            shader_u.bind()
                            shader_u.uniform_float("color", (*rgb, alpha))
                            g_batch.draw(shader_u)

        # 3. Centro de Massa (COM), Linha de Prumo e Apoio no Chão
        if getattr(scene, "motion_lens_overlay_com", True) and cur_idx is not None and cur_idx < len(analysis.center_of_mass):
            com = analysis.center_of_mass[cur_idx]
            gz = float(getattr(scene, "motion_lens_ground_z", 0.0))
            sup_d = analysis.support_distance[cur_idx] if cur_idx < len(analysis.support_distance) else None
            margin = float(getattr(scene, "motion_lens_support_margin", 0.12))
            stable = (sup_d is None) or (sup_d <= margin)
            com_rgba = (0.18, 0.92, 0.50, 0.92) if stable else (1.0, 0.22, 0.20, 0.96)

            proj = (float(com.x), float(com.y), gz)
            com_pt = (float(com.x), float(com.y), float(com.z))
            cross_r = 0.07
            plumb_lines = [
                com_pt, proj,
                (proj[0] - cross_r, proj[1], gz), (proj[0] + cross_r, proj[1], gz),
                (proj[0], proj[1] - cross_r, gz), (proj[0], proj[1] + cross_r, gz),
            ]
            # Segmento entre pés plantados no frame atual
            planted_pts = []
            for foot in ("LeftFoot", "RightFoot"):
                if foot in analysis.contacts and f_cur in analysis.contacts[foot].get("frames", ()):
                    fp = analysis.positions.get(foot, [])[cur_idx]
                    planted_pts.append((float(fp.x), float(fp.y), gz + 0.005))
            if len(planted_pts) == 2:
                plumb_lines.extend(planted_pts)

            gpu.state.line_width_set(2.2)
            c_batch = batch_for_shader(shader_u, 'LINES', {"pos": plumb_lines})
            shader_u.bind()
            shader_u.uniform_float("color", com_rgba)
            c_batch.draw(shader_u)

            dia = _diamond_lines_3d(com_pt, 0.045)
            d_batch = batch_for_shader(shader_u, 'LINES', {"pos": dia})
            shader_u.bind()
            shader_u.uniform_float("color", com_rgba)
            d_batch.draw(shader_u)

        # 4. Pins 3D nos ossos com alertas
        if getattr(scene, "motion_lens_overlay_pins", True):
            gpu.state.depth_test_set('NONE')
            for issue in analysis.issues:
                role = issue.bone
                if is_object:
                    role = next(iter(analysis.positions), role)      # em objeto, `bone` é o canal do alerta
                pts = analysis.positions.get(role)
                if not pts:
                    continue
                is_active_now = issue.frame <= f_cur <= (issue.frame_end or issue.frame)
                target_f = f_cur if is_active_now else issue.frame
                idx = frame_to_idx.get(target_f)
                if idx is None or idx >= len(pts):
                    continue
                p = pts[idx]
                rad = 0.055 if is_active_now else 0.032
                alpha = 0.98 if is_active_now else 0.48
                gpu.state.line_width_set(2.6 if is_active_now else 1.4)
                pin_lines = _diamond_lines_3d((float(p.x), float(p.y), float(p.z)), rad)
                p_batch = batch_for_shader(shader_u, 'LINES', {"pos": pin_lines})
                shader_u.bind()
                shader_u.uniform_float("color", _severity_rgba(issue.severity, alpha))
                p_batch.draw(shader_u)

        # 5. Linha de Ação (opcional, para inspeção rápida no Viewport)
        if getattr(scene, "motion_lens_overlay_line_of_action", False) and not is_object and cur_idx is not None:
            spine_pts = []
            for role in ("Hips", "Spine", "Chest", "Neck", "Head"):
                pts = analysis.positions.get(role)
                if pts and cur_idx < len(pts):
                    p = pts[cur_idx]
                    spine_pts.append((float(p.x), float(p.y), float(p.z)))
            if len(spine_pts) >= 2:
                gpu.state.depth_test_set('NONE')
                gpu.state.line_width_set(3.2)
                loa_batch = batch_for_shader(shader_u, 'LINE_STRIP', {"pos": spine_pts})
                shader_u.bind()
                shader_u.uniform_float("color", (0.98, 0.35, 0.85, 0.92))
                loa_batch.draw(shader_u)

    except Exception:
        pass
    finally:
        gpu.state.line_width_set(old_lw)
        gpu.state.depth_test_set(old_depth)
        gpu.state.blend_set(old_blend)


def _rect_tris_2d(x: float, y: float, w: float, h: float) -> list[tuple[float, float]]:
    return [
        (x, y), (x + w, y), (x + w, y + h),
        (x, y), (x + w, y + h), (x, y + h),
    ]


def _draw_safe_frame_2d(shader_u, region) -> None:
    """Desenha margem de seguranca EBU R95 (3.5%) tracejada no Viewport 2D."""
    import gpu
    from gpu_extras.batch import batch_for_shader

    rw = float(getattr(region, "width", 0) or 0)
    rh = float(getattr(region, "height", 0) or 0)
    if rw < 40.0 or rh < 40.0:
        return
    mx, my = rw * 0.035, rh * 0.035
    x0, y0, x1, y1 = mx, my, rw - mx, rh - my
    verts: list[tuple[float, float]] = []
    dash = 14.0
    gap = 9.0
    # Arestas horizontais
    for y in (y0, y1):
        x = x0
        while x < x1:
            verts.extend(((x, y), (min(x + dash, x1), y)))
            x += dash + gap
    # Arestas verticais
    for x in (x0, x1):
        y = y0
        while y < y1:
            verts.extend(((x, y), (x, min(y + dash, y1))))
            y += dash + gap
    if not verts:
        return
    old_lw = gpu.state.line_width_get()
    try:
        gpu.state.line_width_set(1.5)
        batch = batch_for_shader(shader_u, 'LINES', {"pos": verts})
        shader_u.bind()
        shader_u.uniform_float("color", (0.98, 0.74, 0.18, 0.72))
        batch.draw(shader_u)
    finally:
        gpu.state.line_width_set(old_lw)


def _draw_2d_hud() -> None:
    context = bpy.context
    if context is None or context.scene is None:
        return
    scene = context.scene
    if not getattr(scene, "motion_lens_overlay_enabled", False):
        return
    draw_hud = bool(getattr(scene, "motion_lens_overlay_hud", True))
    draw_safe = bool(getattr(scene, "motion_lens_overlay_safe_frame", False))
    if not (draw_hud or draw_safe):
        return

    try:
        import blf
        import gpu
        from gpu_extras.batch import batch_for_shader
    except Exception:
        return

    shader_u = _get_shader("UNIFORM")
    if shader_u is None:
        return

    old_blend = gpu.state.blend_get()
    if draw_safe:
        try:
            gpu.state.blend_set('ALPHA')
            _draw_safe_frame_2d(shader_u, getattr(context, "region", None))
        except Exception:
            pass
        finally:
            gpu.state.blend_set(old_blend)

    if not draw_hud:
        return
    analysis = get_last_analysis()
    if analysis is None or not analysis.frames:
        return

    hx, hy, hw, hh = HUD_RECT
    gx, gy, gw, gh = HUD_GRAPH_RECT

    try:
        gpu.state.blend_set('ALPHA')

        # Fundo translúcido do card HUD
        bg_batch = batch_for_shader(shader_u, 'TRIS', {"pos": _rect_tris_2d(hx, hy, hw, hh)})
        shader_u.bind()
        shader_u.uniform_float("color", (0.07, 0.08, 0.11, 0.86))
        bg_batch.draw(shader_u)

        # Caixa do mini-gráfico
        gbg_batch = batch_for_shader(shader_u, 'TRIS', {"pos": _rect_tris_2d(gx, gy, gw, gh)})
        shader_u.bind()
        shader_u.uniform_float("color", (0.12, 0.13, 0.17, 0.92))
        gbg_batch.draw(shader_u)

        # Barra lateral indicadora do Score Geral
        sc_rgba = _score_rgba(analysis.overall_score, 0.95)
        pill_batch = batch_for_shader(shader_u, 'TRIS', {"pos": _rect_tris_2d(hx, hy, 5, hh)})
        shader_u.bind()
        shader_u.uniform_float("color", sc_rgba)
        pill_batch.draw(shader_u)

        # Curva de Energia corporal no mini-gráfico
        frames = analysis.frames
        n = len(frames)
        energy = analysis.energy
        max_e = max(max(energy, default=0.01), 1e-6)
        if n >= 2:
            pts_2d = [
                (
                    gx + gw * (i / float(n - 1)),
                    gy + 6.0 + (gh - 12.0) * min(1.0, energy[i] / max_e),
                )
                for i in range(n)
            ]
            gpu.state.line_width_set(2.0)
            c_batch = batch_for_shader(shader_u, 'LINE_STRIP', {"pos": pts_2d})
            shader_u.bind()
            shader_u.uniform_float("color", (0.28, 0.82, 1.0, 0.95))
            c_batch.draw(shader_u)

            # Marcadores de alertas ao longo da base da mini-timeline
            f0, f1 = frames[0], frames[-1]
            span_f = max(1, f1 - f0)
            for issue in analysis.issues[:24]:
                tx = gx + gw * ((issue.frame - f0) / float(span_f))
                t_batch = batch_for_shader(shader_u, 'TRIS', {"pos": _rect_tris_2d(tx - 2.0, gy, 4.0, 8.0)})
                shader_u.bind()
                shader_u.uniform_float("color", _severity_rgba(issue.severity, 0.95))
                t_batch.draw(shader_u)

            # Agulha vertical do frame atual (Playhead)
            f_cur = max(f0, min(f1, int(scene.frame_current)))
            px = gx + gw * ((f_cur - f0) / float(span_f))
            gpu.state.line_width_set(2.0)
            ph_batch = batch_for_shader(shader_u, 'LINES', {"pos": [(px, gy), (px, gy + gh)]})
            shader_u.bind()
            shader_u.uniform_float("color", (1.0, 1.0, 1.0, 0.95))
            ph_batch.draw(shader_u)

        # Tira de cor (se houver cor animada) na base do mini-gráfico
        color_data = analysis.color_analysis or {}
        color_strip = color_data.get("color_strip_srgb") or []
        color_active = bool(color_data.get("has_animated_color")) and bool(color_strip)
        if color_active:
            bar_h = 6.0
            bar_y = gy - 7.0
            n_s = len(color_strip)
            for i, rgb in enumerate(color_strip):
                x0 = gx + (gw * i) / float(n_s)
                bar_w = gw / float(n_s)
                seg_batch = batch_for_shader(shader_u, 'TRIS', {"pos": _rect_tris_2d(x0, bar_y, bar_w, bar_h)})
                shader_u.bind()
                shader_u.uniform_float("color", (float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0))
                seg_batch.draw(shader_u)

        # Textos via BLF (Blender 5.x signature: blf.size(font_id, size))
        font_id = 0

        def width(text, size):
            blf.size(font_id, size)
            return blf.dimensions(font_id, text)[0]

        # A nota do painel, com a casa decimal: arredondada, 99.7 com um alerta virava 100
        known = analysis.overall_score is not None
        score, score_size = (f"SCORE {analysis.score_text}", 15) if known else (STATUS_NOT_EVALUATED, 12)
        score_w = width(score, score_size)
        blf.color(font_id, *sc_rgba)
        blf.position(font_id, hx + hw - 14 - score_w, hy + hh - 23, 0)
        blf.draw(font_id, score)

        cache_tag = analysis.cache_stats.get("mode", "cold").upper()
        title, title_size = title_text(
            [f"MOTION LENS {VERSION_TEXT}", analysis.rig_map.rig_type.upper(), analysis.profile], f"[{cache_tag}]", hw - 40 - score_w, width)
        blf.color(font_id, 0.94, 0.95, 0.98, 1.0)
        blf.size(font_id, title_size)
        blf.position(font_id, hx + 14, hy + hh - 22, 0)
        blf.draw(font_id, title)

        # Resumo dos pilares
        blf.color(font_id, 0.75, 0.78, 0.84, 1.0)
        blf.size(font_id, 11)
        parts = _pillar_parts(analysis)
        if color_active:
            parts.append(f"ΔE {float(color_data.get('mean_delta_e', 0.0)):.3f}")
        for row, line in enumerate(_two_lines(parts, hw - 28, lambda text: blf.dimensions(font_id, text)[0]) or [_GAP.join(parts)]):
            blf.position(font_id, hx + 14, hy + hh - 43 - 14 * row, 0)
            blf.draw(font_id, line)

        prv = get_preview_session()
        blf.size(font_id, 10)
        blf.position(font_id, gx, hy + 5, 0)
        if prv is not None:
            delta = prv["result"]["score_delta"]
            blf.color(font_id, 0.30, 1.0, 0.62, 1.0)
            blf.draw(font_id, f"PREVIEW ATIVO ({delta:+.1f} pts) — Aceite ou Rejeite no painel lateral")
        else:
            blf.color(font_id, 0.58, 0.62, 0.70, 1.0)
            blf.draw(font_id, f"f{frames[0]}..f{frames[-1]} (atual f{scene.frame_current}) — use 'Interagir HUD' p/ clicar nos alertas")

    except Exception:
        pass
    finally:
        gpu.state.blend_set(old_blend)


def hud_frame_from_mouse(mouse_region_x: float, mouse_region_y: float) -> tuple[int | None, int | None]:
    """Converte clique dentro do mini-gráfico do HUD em (frame, issue_index_ou_None)."""
    analysis = get_last_analysis()
    if analysis is None or not analysis.frames:
        return None, None
    gx, gy, gw, gh = HUD_GRAPH_RECT
    if not (gx <= mouse_region_x <= gx + gw and (gy - 8) <= mouse_region_y <= (gy + gh + 8)):
        return None, None
    ratio = max(0.0, min(1.0, (mouse_region_x - gx) / max(1.0, float(gw))))
    f0, f1 = analysis.frames[0], analysis.frames[-1]
    clicked = int(round(f0 + ratio * (f1 - f0)))

    # Se clicou próximo a um marcador de alerta (±2 frames), vai para o mais perto do clique e diz qual é
    best_idx = min(range(len(analysis.issues)), key=lambda i: abs(analysis.issues[i].frame - clicked), default=None)
    if best_idx is None or abs(analysis.issues[best_idx].frame - clicked) > 2:
        return clicked, None
    return analysis.issues[best_idx].frame, best_idx


def _on_live_sampler_tick(context) -> None:
    try:
        scene = context.scene
        if not (getattr(scene, "motion_lens_overlay_enabled", False) or getattr(scene, "motion_lens_live_auto", False)):
            return
        # Só personagem tem cache de quadros: reamostrar um objeto a cada edição dispararia outra edição, sem fim
        if not resolve_target(context).character:
            return
        analyze_motion(context, use_cache=True)
        ensure_overlay_handlers()
        tag_redraw_all_view3d()
    except Exception:
        pass


def register_live_overlay() -> None:
    """Desde o registro: o Auto-Live responde mesmo sem Analisar nem Overlay antes, e em arquivo salvo com ele ligado."""
    add_live_callback(_on_live_sampler_tick)


def ensure_overlay_handlers() -> None:
    global _HANDLE_3D, _HANDLE_2D
    if bpy.app.background:
        return
    if _HANDLE_3D is None:
        _HANDLE_3D = bpy.types.SpaceView3D.draw_handler_add(_draw_3d_overlay, (), 'WINDOW', 'POST_VIEW')
    if _HANDLE_2D is None:
        _HANDLE_2D = bpy.types.SpaceView3D.draw_handler_add(_draw_2d_hud, (), 'WINDOW', 'POST_PIXEL')
    tag_redraw_all_view3d()


def remove_overlay_handlers() -> None:
    global _HANDLE_3D, _HANDLE_2D
    remove_live_callback(_on_live_sampler_tick)
    if _HANDLE_3D is not None:
        try:
            bpy.types.SpaceView3D.draw_handler_remove(_HANDLE_3D, 'WINDOW')
        except Exception:
            pass
        _HANDLE_3D = None
    if _HANDLE_2D is not None:
        try:
            bpy.types.SpaceView3D.draw_handler_remove(_HANDLE_2D, 'WINDOW')
        except Exception:
            pass
        _HANDLE_2D = None
    clear_overlay_caches()
    if not bpy.app.background:
        tag_redraw_all_view3d()
