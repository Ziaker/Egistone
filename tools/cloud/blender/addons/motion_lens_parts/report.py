"""Geração de relatório HTML5/SVG interativo autocontido (sem dupla análise)."""
from __future__ import annotations

import os

from .analysis import analyze_motion, build_report
from .common import _armature, _context, _ensure_output_dir, _meshes_of
from .dashboard import image_to_data_uri, render_interactive_dashboard_html
from .graphs import render_graphs
from .sheets import render_contact_sheet, render_skeleton_sheet, sheet_frames


def _image_data_uri(path):
    return image_to_data_uri(path)


def build_html_report(context=None, output_path=None, include_renders=True, analysis=None):
    """Gera o Studio Dashboard HTML5/SVG interativo autocontido."""
    context = _context(context)
    scene = context.scene
    # Analisa uma única vez e reutiliza o resultado em texto, gráficos e dashboard!
    analysis = analysis or analyze_motion(context)
    report_text = build_report(context, analysis=analysis)

    # Renderiza também o PNG clássico de gráficos na pasta de saída para uso externo
    render_graphs(context, analysis=analysis)

    frames_sample = sheet_frames(scene, analysis.frames[0], analysis.frames[-1])
    cols = max(1, len(frames_sample))

    # As folhas desenham o esqueleto e as malhas de uma Armature: só entram quando foi ela a analisada
    sheet_images: list[tuple[str, str, int, str]] = []
    arm = _armature(context, analysis.armature)
    if arm is not None:
        skeleton_path = render_skeleton_sheet(context, frames=frames_sample, armature_name=arm.name)
        sheet_images.append(("skeleton", "Esqueleto 3 Vistas", cols, image_to_data_uri(skeleton_path)))
    has_meshes = bool(arm and _meshes_of(arm))
    if include_renders and has_meshes and len(frames_sample) <= 16:
        contact_path = render_contact_sheet(context, frames=frames_sample, armature_name=arm.name)
        silhouette_path = render_contact_sheet(context, frames=frames_sample, silhouette=True, armature_name=arm.name)
        sheet_images.insert(0, ("silhouette", "Silhueta Binarizada", cols, image_to_data_uri(silhouette_path)))
        sheet_images.insert(0, ("contact", "Contact Sheet Workbench", cols, image_to_data_uri(contact_path)))

    document = render_interactive_dashboard_html(
        analysis=analysis,
        report_text=report_text,
        sheet_images=sheet_images,
    )
    output_path = output_path or os.path.join(_ensure_output_dir(scene), "motion_lens_report.html")
    with open(output_path, "w", encoding="utf-8") as handle:
        handle.write(document)
    return output_path
