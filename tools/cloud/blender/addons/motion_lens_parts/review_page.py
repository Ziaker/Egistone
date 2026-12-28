"""Pacote HTML5/SVG/JS offline de aprovação do criador (Motion Lens 2.0)."""
from __future__ import annotations

import html
import json
import math
import os
import re
from typing import Any

from .models import CATEGORY_LABELS
from .visual_svg import render_ab_metric_svg

_SCRIPT_TAG_RE = re.compile(r"<\s*/?\s*script\b[^>]*>", re.IGNORECASE)


def _extract_overall_score(summary: dict[str, Any]) -> float | None:
    raw = summary.get("overall_score")
    if raw is None or isinstance(raw, bool):
        return None
    try:
        val = float(raw)
    except (TypeError, ValueError):
        return None
    return val if math.isfinite(val) else None


def _extract_pillar_scores(summary: dict[str, Any]) -> dict[str, float | None]:
    raw_cats = summary.get("category_scores") or {}
    out: dict[str, float | None] = {}
    if not isinstance(raw_cats, dict):
        return out
    for key, val in raw_cats.items():
        if isinstance(val, dict):
            score = val.get("score")
        else:
            score = val
        if score is None or isinstance(score, bool):
            out[str(key)] = None
        else:
            try:
                num = float(score)
                out[str(key)] = num if math.isfinite(num) else None
            except (TypeError, ValueError):
                out[str(key)] = None
    return out


def _pillar_label(key: str, before_summary: dict[str, Any], after_summary: dict[str, Any]) -> str:
    for summary in (after_summary, before_summary):
        raw = (summary.get("category_scores") or {}).get(key)
        if isinstance(raw, dict) and raw.get("label"):
            return str(raw["label"])
    return CATEGORY_LABELS.get(key, key)


def _score_str(score: float | None, digits: int = 1) -> str:
    return "N/A" if score is None else f"{score:.{digits}f}"


def _delta_str(before: float | None, after: float | None) -> tuple[str, str]:
    if before is None or after is None:
        return "N/A", "var(--muted)"
    delta = after - before
    color = "var(--ok)" if delta > 0.05 else "var(--err)" if delta < -0.05 else "var(--muted)"
    return f"{delta:+.1f}", color


def _sanitize_svg_fragment(svg_text: str) -> str:
    return _SCRIPT_TAG_RE.sub("", str(svg_text))


def _data_uri_from_b64(raw: str) -> str:
    text = str(raw).strip()
    if text.startswith("data:image/"):
        return text
    return "data:image/png;base64," + text


def _normalize_issue_dict(issue: dict[str, Any], idx: int) -> dict[str, Any]:
    meta = issue.get("metadata") if isinstance(issue.get("metadata"), dict) else {}
    metric_name = str(issue.get("metric_name") or meta.get("canal") or "")
    raw_val = issue.get("metric_value")
    if raw_val is None and "valor" in meta:
        raw_val = meta.get("valor")
    metric_value: float | None = None
    if raw_val is not None and not isinstance(raw_val, bool):
        try:
            num = float(raw_val)
            if math.isfinite(num):
                metric_value = num
        except (TypeError, ValueError):
            metric_value = None

    frame_val = issue.get("frame")
    try:
        frame = None if frame_val is None else int(frame_val)
    except (TypeError, ValueError):
        frame = None

    frame_end_val = issue.get("frame_end")
    try:
        frame_end = None if frame_end_val is None else int(frame_end_val)
    except (TypeError, ValueError):
        frame_end = None

    return {
        "index": idx,
        "id": str(issue.get("id") or f"issue_{idx}"),
        "kind": str(issue.get("kind") or "DESCONHECIDO"),
        "severity": str(issue.get("severity") or "INFO"),
        "bone": str(issue.get("bone") or ""),
        "frame": frame,
        "frame_end": frame_end,
        "score": issue.get("score"),
        "detail": str(issue.get("detail") or ""),
        "metric_name": metric_name,
        "metric_value": metric_value,
    }


def build_creator_review_html(
    title: str,
    before_summary: dict[str, Any],
    after_summary: dict[str, Any],
    applied_steps: list[dict[str, Any]] | None = None,
    issues_after: list[dict[str, Any]] | None = None,
    svg_blocks: list[tuple[str, str]] | None = None,
    images_b64: list[tuple[str, str]] | None = None,
    calibration_info: dict[str, Any] | None = None,
    output_path: str | None = None,
) -> str:
    """Gera página HTML5 autocontida e offline para o criador julgar a candidata."""
    before_overall = _extract_overall_score(before_summary)
    after_overall = _extract_overall_score(after_summary)
    overall_delta, overall_delta_color = _delta_str(before_overall, after_overall)

    before_pillars = _extract_pillar_scores(before_summary)
    after_pillars = _extract_pillar_scores(after_summary)
    pillar_keys: list[str] = []
    for src in (before_pillars, after_pillars):
        for k in src:
            if k not in pillar_keys:
                pillar_keys.append(k)

    profile = str(after_summary.get("profile") or before_summary.get("profile") or "CUSTOM")
    action_name = str(after_summary.get("action") or before_summary.get("action") or "")
    armature_name = str(after_summary.get("armature") or before_summary.get("armature") or "")

    norm_issues = [_normalize_issue_dict(item, i) for i, item in enumerate(issues_after or [])]
    steps = list(applied_steps or [])

    ab_chart_svg = render_ab_metric_svg(before_pillars, after_pillars)
    all_svgs: list[tuple[str, str]] = [("Comparação de Pilares (Antes × Depois)", ab_chart_svg)]
    for blk_title, blk_svg in (svg_blocks or []):
        all_svgs.append((blk_title, _sanitize_svg_fragment(blk_svg)))

    payload = {
        "title": title,
        "profile": profile,
        "action": action_name,
        "armature": armature_name,
        "before_overall": before_overall,
        "after_overall": after_overall,
        "issues": norm_issues,
        "steps": [
            {
                "index": idx,
                "fix_id": str(step.get("fix_id") or step.get("kind") or f"step_{idx}"),
                "title": str(step.get("title") or step.get("fix_id") or f"Passo {idx + 1}"),
            }
            for idx, step in enumerate(steps)
        ],
    }
    json_blob = json.dumps(payload, ensure_ascii=False).replace("<", "\\u003c")

    pillar_cards_html: list[str] = []
    for key in pillar_keys:
        lbl = html.escape(_pillar_label(key, before_summary, after_summary))
        b_s = before_pillars.get(key)
        a_s = after_pillars.get(key)
        d_txt, d_col = _delta_str(b_s, a_s)
        pillar_cards_html.append(
            f"""<div class="card">
  <h3>{lbl}</h3>
  <div class="pillar-row">
    <span class="muted">{_score_str(b_s)}</span>
    <span class="arrow">→</span>
    <strong style="font-size:1.25rem">{_score_str(a_s)}</strong>
    <span class="delta-badge" style="color:{d_col}">{html.escape(d_txt)}</span>
  </div>
</div>"""
        )

    steps_rows_html: list[str] = []
    for idx, step in enumerate(steps):
        s_title = html.escape(str(step.get("title") or step.get("fix_id") or f"Ajuste {idx + 1}"))
        s_bone = html.escape(str(step.get("bone") or "-"))
        s_desc = html.escape(str(step.get("reason") or step.get("description") or ""))
        fr = step.get("frame_range")
        if isinstance(fr, (list, tuple)) and len(fr) >= 2:
            frame_txt = f"f{html.escape(str(fr[0]))}..{html.escape(str(fr[1]))}"
        elif step.get("frame_start") is not None:
            frame_txt = f"f{html.escape(str(step.get('frame_start')))}..{html.escape(str(step.get('frame_end', step.get('frame_start'))))}"
        else:
            frame_txt = "-"
        sb = step.get("score_before")
        sa = step.get("score_after")
        sd_txt, sd_col = _delta_str(
            float(sb) if sb is not None else None,
            float(sa) if sa is not None else None,
        )
        accepted = step.get("accepted", True)
        status_cls = "badge-ok" if accepted else "badge-warn"
        status_lbl = "Aplicado" if accepted else "Revertido"
        steps_rows_html.append(
            f"""<tr>
  <td><span class="badge {status_cls}">{status_lbl}</span></td>
  <td><strong>{s_title}</strong></td>
  <td>{s_bone}</td>
  <td>{frame_txt}</td>
  <td style="color:{sd_col};font-weight:700">{html.escape(sd_txt)}</td>
  <td>{s_desc}</td>
  <td><input type="text" class="step-note-input" data-step-idx="{idx}" placeholder="Nota opcional sobre o ajuste..."></td>
</tr>"""
        )

    issues_rows_html: list[str] = []
    for item in norm_issues:
        sev = html.escape(item["severity"])
        sev_cls = "sev-ALTO" if item["severity"] == "ALTO" else "sev-MEDIO" if item["severity"] == "MEDIO" else "sev-BAIXO"
        frame_txt = f"f{item['frame']}" if item["frame"] is not None else "-"
        if item["frame"] is not None and item["frame_end"] is not None and int(item["frame_end"]) > item["frame"]:
            frame_txt = f"f{item['frame']}..{int(item['frame_end'])}"
        metric_txt = ""
        if item["metric_name"]:
            val_txt = "-" if item["metric_value"] is None else f"{item['metric_value']:.3f}"
            metric_txt = f"<div class=\"muted\" style=\"font-size:0.75rem\">{html.escape(item['metric_name'])}: {html.escape(val_txt)}</div>"
        issues_rows_html.append(
            f"""<tr data-issue-idx="{item['index']}">
  <td><span class="sev {sev_cls}">{sev}</span></td>
  <td>{html.escape(frame_txt)}</td>
  <td><code>{html.escape(item['kind'])}</code>{metric_txt}</td>
  <td>{html.escape(item['bone'] or '-')}</td>
  <td>{html.escape(item['detail'])}</td>
  <td>
    <div class="verdict-actions">
      <button type="button" class="btn-defect" data-idx="{item['index']}" data-v="defeito">É defeito</button>
      <button type="button" class="btn-ignore" data-idx="{item['index']}" data-v="bom_ignorar">Ficou bom (ignorar)</button>
    </div>
  </td>
</tr>"""
        )

    svg_cards_html = "\n".join(
        f"""<div class="visual-card">
  <div class="visual-title">{html.escape(blk_title)}</div>
  <div class="visual-body">{blk_svg}</div>
</div>"""
        for blk_title, blk_svg in all_svgs
    )

    images_html = ""
    if images_b64:
        img_cards = "\n".join(
            f"""<div class="visual-card">
  <div class="visual-title">{html.escape(img_title)}</div>
  <img class="preview-img" src="{html.escape(_data_uri_from_b64(img_data), quote=True)}" alt="{html.escape(img_title, quote=True)}">
</div>"""
            for img_title, img_data in images_b64
        )
        images_html = f"""<section class="panel">
  <h2>Capturas de Prévia</h2>
  <div class="visual-grid">{img_cards}</div>
</section>"""

    cal_html = ""
    if calibration_info:
        resumo = calibration_info.get("resumo") or {}
        total_v = int(resumo.get("total", len(calibration_info.get("vereditos", []))))
        suppressed_n = len(calibration_info.get("suppressed_kinds", []))
        thresholds_n = len(calibration_info.get("thresholds", {}))
        sugg = calibration_info.get("ajustes_sugeridos") or {}
        pending_n = len(sugg.get("suppressed_kinds", [])) + len(sugg.get("thresholds", {}))
        cal_html = f"""<section class="panel">
  <h2>Contexto de Calibração</h2>
  <div class="meta-pills">
    <span class="pill">Vereditos históricos: <strong>{total_v}</strong></span>
    <span class="pill">Tipos suprimidos confirmados: <strong>{suppressed_n}</strong></span>
    <span class="pill">Limiares confirmados: <strong>{thresholds_n}</strong></span>
    <span class="pill">Sugestões pendentes: <strong>{pending_n}</strong></span>
  </div>
</section>"""

    escaped_title = html.escape(title)
    escaped_profile = html.escape(profile)
    escaped_action = html.escape(action_name or "-")
    escaped_armature = html.escape(armature_name or "-")

    html_doc = f"""<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{escaped_title} — Revisão do Criador</title>
<style>
:root {{
  --bg: #0f1117;
  --panel: #171a23;
  --panel2: #1e2230;
  --border: #2b3145;
  --text: #eef1f8;
  --muted: #939bb2;
  --accent: #47b5ff;
  --ok: #2ce083;
  --warn: #f9b938;
  --err: #f7524f;
}}
* {{ box-sizing: border-box; }}
body {{
  margin: 0; font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
  background: var(--bg); color: var(--text); line-height: 1.45;
}}
.notice-banner {{
  background: linear-gradient(90deg, rgba(71,181,255,0.16), rgba(249,185,56,0.14));
  border-bottom: 1px solid var(--border);
  padding: 10px 26px; font-size: 0.9rem; font-weight: 600; color: var(--text);
}}
header {{
  background: linear-gradient(135deg, #161925 0%, #1d2436 100%);
  border-bottom: 1px solid var(--border); padding: 20px 26px;
  display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 16px;
}}
header h1 {{ margin: 0; font-size: 1.4rem; }}
.meta-pills {{ display: flex; flex-wrap: wrap; gap: 8px; margin-top: 8px; }}
.pill {{
  background: var(--panel2); border: 1px solid var(--border); border-radius: 999px;
  padding: 3px 11px; font-size: 0.8rem; color: var(--muted);
}}
.pill strong {{ color: var(--text); }}
.score-hero {{
  display: flex; align-items: center; gap: 16px; background: var(--panel);
  border: 1px solid var(--border); border-radius: 14px; padding: 12px 18px;
}}
.score-num {{ font-size: 2rem; font-weight: 800; }}
main {{ max-width: 1440px; margin: 0 auto; padding: 20px 24px 60px; display: grid; gap: 20px; }}
.cards-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 12px; }}
.card {{
  background: var(--panel); border: 1px solid var(--border); border-radius: 12px; padding: 14px 16px;
}}
.card h3 {{ margin: 0 0 8px; font-size: 0.8rem; color: var(--muted); text-transform: uppercase; letter-spacing: 0.5px; }}
.pillar-row {{ display: flex; align-items: baseline; gap: 8px; }}
.delta-badge {{ margin-left: auto; font-weight: 700; font-size: 0.9rem; }}
.muted {{ color: var(--muted); }}
.arrow {{ color: var(--muted); }}
section.panel {{
  background: var(--panel); border: 1px solid var(--border); border-radius: 14px; padding: 18px 20px;
}}
section.panel h2 {{ margin: 0 0 12px; font-size: 1.06rem; display: flex; align-items: center; justify-content: space-between; gap: 10px; }}
.visual-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(360px, 1fr)); gap: 14px; }}
.visual-card {{ background: #131620; border: 1px solid var(--border); border-radius: 10px; padding: 10px; }}
.visual-title {{ font-size: 0.83rem; color: var(--muted); margin-bottom: 8px; font-weight: 600; }}
.visual-body svg {{ width: 100%; height: auto; display: block; }}
.preview-img {{ max-width: 100%; height: auto; border-radius: 6px; display: block; }}
table {{ width: 100%; border-collapse: collapse; font-size: 0.86rem; }}
th, td {{ text-align: left; padding: 9px 10px; border-bottom: 1px solid #232838; vertical-align: middle; }}
th {{ color: var(--muted); font-weight: 600; }}
button, input[type="text"], textarea {{
  background: var(--panel2); color: var(--text); border: 1px solid var(--border);
  border-radius: 8px; padding: 7px 12px; font-size: 0.84rem;
}}
button {{ cursor: pointer; font-weight: 600; transition: border-color 0.15s, background 0.15s; }}
button:hover {{ border-color: var(--accent); }}
button.selected-ok {{ border-color: var(--ok); background: rgba(44,224,131,0.18); color: var(--ok); }}
button.selected-err {{ border-color: var(--err); background: rgba(247,82,79,0.18); color: #ff8c89; }}
button.selected-warn {{ border-color: var(--warn); background: rgba(249,185,56,0.18); color: var(--warn); }}
button.primary {{ border-color: var(--accent); background: rgba(71,181,255,0.18); color: #8ad3ff; }}
.verdict-actions {{ display: flex; flex-wrap: wrap; gap: 6px; }}
.creator-bar {{ display: flex; flex-wrap: wrap; gap: 10px; align-items: center; margin-bottom: 12px; }}
textarea#candidate-note {{ width: 100%; min-height: 64px; resize: vertical; margin-bottom: 12px; font-family: inherit; }}
.sev {{ display: inline-block; padding: 2px 8px; border-radius: 6px; font-weight: 700; font-size: 0.72rem; }}
.sev-ALTO {{ background: rgba(247,82,79,0.18); color: #ff7b78; border: 1px solid rgba(247,82,79,0.4); }}
.sev-MEDIO {{ background: rgba(249,185,56,0.16); color: #ffd06b; border: 1px solid rgba(249,185,56,0.4); }}
.sev-BAIXO {{ background: rgba(71,181,255,0.16); color: #7ecbff; border: 1px solid rgba(71,181,255,0.35); }}
.badge {{ display: inline-block; padding: 2px 8px; border-radius: 6px; font-size: 0.74rem; font-weight: 700; }}
.badge-ok {{ background: rgba(44,224,131,0.16); color: var(--ok); border: 1px solid rgba(44,224,131,0.4); }}
.badge-warn {{ background: rgba(249,185,56,0.16); color: var(--warn); border: 1px solid rgba(249,185,56,0.4); }}
.step-note-input {{ width: 100%; min-width: 170px; }}
pre#json-preview {{
  background: #12141c; border: 1px solid var(--border); border-radius: 8px; padding: 12px;
  font-size: 0.78rem; color: #cfd5e6; overflow-x: auto; max-height: 240px;
}}
</style>
</head>
<body>
<script id="ml-review-payload" type="application/json">{json_blob}</script>

<div class="notice-banner">
  A ferramenta mede e prepara a candidata. Quem aprova ou reprova é o criador.
</div>

<header>
  <div>
    <h1>{escaped_title}</h1>
    <div class="meta-pills">
      <span class="pill">Perfil: <strong>{escaped_profile}</strong></span>
      <span class="pill">Action: <strong>{escaped_action}</strong></span>
      <span class="pill">Rig: <strong>{escaped_armature}</strong></span>
      <span class="pill">Alertas restantes: <strong>{len(norm_issues)}</strong></span>
    </div>
  </div>
  <div class="score-hero">
    <div>
      <div style="font-size:0.74rem;color:var(--muted);text-transform:uppercase">Medição Geral (Antes → Depois)</div>
      <div class="score-num">
        <span class="muted" style="font-size:1.3rem">{_score_str(before_overall)}</span>
        <span class="arrow" style="font-size:1.3rem"> → </span>
        <span>{_score_str(after_overall)}</span>
      </div>
    </div>
    <div style="border-left:1px solid var(--border);padding-left:14px">
      <div style="font-size:0.74rem;color:var(--muted);text-transform:uppercase">Delta</div>
      <div style="font-size:1.3rem;font-weight:800;color:{overall_delta_color}">{html.escape(overall_delta)}</div>
    </div>
  </div>
</header>

<main>
  <div class="cards-grid">
    {"".join(pillar_cards_html) if pillar_cards_html else '<div class="card"><div class="muted">Sem pilares numéricos informados.</div></div>'}
  </div>

  <section class="panel">
    <h2>Guias Visuais (Silhueta, Arcos &amp; Métricas)</h2>
    <div class="visual-grid">{svg_cards_html}</div>
  </section>

  {images_html}

  <section class="panel">
    <h2>Edições Preparadas pela IA ({len(steps)})</h2>
    {f'<div style="overflow-x:auto"><table><thead><tr><th>Status</th><th>Ajuste</th><th>Osso</th><th>Frames</th><th>Delta</th><th>Motivo</th><th>Observação do criador</th></tr></thead><tbody>{"".join(steps_rows_html)}</tbody></table></div>' if steps_rows_html else '<div class="muted">Nenhuma edição aplicada automaticamente nesta candidata.</div>'}
  </section>

  <section class="panel">
    <h2>
      <span>Alertas Restantes para Julgamento ({len(norm_issues)})</span>
      <span id="issue-verdict-counter" class="muted" style="font-size:0.82rem;font-weight:400">0 julgados</span>
    </h2>
    {f'<div style="overflow-x:auto"><table><thead><tr><th>Sev</th><th>Frames</th><th>Tipo &amp; Métrica</th><th>Osso</th><th>Detalhe</th><th>Julgamento</th></tr></thead><tbody>{"".join(issues_rows_html)}</tbody></table></div>' if issues_rows_html else '<div class="muted">Nenhum alerta restante medido.</div>'}
  </section>

  {cal_html}

  <section class="panel">
    <h2>
      <span>Veredito Final do Criador</span>
      <span id="candidate-status-lbl" class="muted" style="font-size:0.84rem;font-weight:600">Aguardando decisão do criador</span>
    </h2>
    <div class="creator-bar">
      <button type="button" id="btn-approve">Aprovar candidata</button>
      <button type="button" id="btn-reject">Reprovar candidata</button>
    </div>
    <textarea id="candidate-note" placeholder="Comentário opcional do criador (ex.: motivo de aprovação, reprovação ou ajuste pedido)..."></textarea>
    <div class="creator-bar">
      <button type="button" class="primary" id="btn-download-json">Baixar veredito.json</button>
      <button type="button" id="btn-copy-json">Copiar JSON</button>
      <span id="export-feedback" class="muted" style="font-size:0.82rem"></span>
    </div>
    <details>
      <summary style="cursor:pointer;font-size:0.84rem;color:var(--muted)">Pré-visualizar payload veredito.json</summary>
      <pre id="json-preview"></pre>
    </details>
  </section>
</main>

<script>
(() => {{
  const payload = JSON.parse(document.getElementById("ml-review-payload").textContent);
  const state = {{
    candidateVerdict: null,
    candidateNote: "",
    issueVerdicts: {{}},
    stepNotes: {{}},
  }};

  const btnApprove = document.getElementById("btn-approve");
  const btnReject = document.getElementById("btn-reject");
  const noteInput = document.getElementById("candidate-note");
  const statusLbl = document.getElementById("candidate-status-lbl");
  const issueCounter = document.getElementById("issue-verdict-counter");
  const jsonPreview = document.getElementById("json-preview");
  const feedbackLbl = document.getElementById("export-feedback");

  function buildVerdictPayload() {{
    const vereditos = [];
    if (state.candidateVerdict) {{
      const stepNotesList = Object.entries(state.stepNotes)
        .filter(([, v]) => String(v || "").trim().length > 0)
        .map(([k, v]) => "step#" + k + ": " + v);
      const combinedNote = [state.candidateNote.trim(), ...stepNotesList].filter(Boolean).join(" | ");
      vereditos.push({{
        issue_kind: "CANDIDATA",
        verdict: state.candidateVerdict,
        profile: payload.profile || "CUSTOM",
        note: combinedNote,
        action: payload.action || "",
        frame: null,
        metric_name: "",
        metric_value: null
      }});
    }}
    for (const issue of (payload.issues || [])) {{
      const v = state.issueVerdicts[issue.index];
      if (!v) continue;
      vereditos.push({{
        issue_id: issue.id,
        issue_kind: issue.kind,
        verdict: v,
        profile: payload.profile || "CUSTOM",
        frame: issue.frame,
        bone: issue.bone || "",
        metric_name: issue.metric_name || "",
        metric_value: issue.metric_value ?? null,
        note: state.candidateNote.trim(),
        action: payload.action || ""
      }});
    }}
    return {{
      schema: "motion-lens.veredito/1",
      exported_at: new Date().toISOString(),
      title: payload.title,
      action: payload.action || "",
      profile: payload.profile || "CUSTOM",
      candidate_verdict: state.candidateVerdict,
      candidate_note: state.candidateNote,
      vereditos: vereditos
    }};
  }}

  function refreshUI() {{
    btnApprove.classList.toggle("selected-ok", state.candidateVerdict === "aprovar");
    btnReject.classList.toggle("selected-err", state.candidateVerdict === "reprovar");
    if (state.candidateVerdict === "aprovar") {{
      statusLbl.textContent = "Decisão do criador: APROVADA";
      statusLbl.style.color = "var(--ok)";
    }} else if (state.candidateVerdict === "reprovar") {{
      statusLbl.textContent = "Decisão do criador: REPROVADA";
      statusLbl.style.color = "var(--err)";
    }} else {{
      statusLbl.textContent = "Aguardando decisão do criador";
      statusLbl.style.color = "var(--muted)";
    }}

    const judgedCount = Object.keys(state.issueVerdicts).length;
    issueCounter.textContent = judgedCount + " julgado(s) de " + (payload.issues || []).length;
    jsonPreview.textContent = JSON.stringify(buildVerdictPayload(), null, 2);
  }}

  btnApprove.addEventListener("click", () => {{
    state.candidateVerdict = state.candidateVerdict === "aprovar" ? null : "aprovar";
    refreshUI();
  }});

  btnReject.addEventListener("click", () => {{
    state.candidateVerdict = state.candidateVerdict === "reprovar" ? null : "reprovar";
    refreshUI();
  }});

  noteInput.addEventListener("input", () => {{
    state.candidateNote = noteInput.value;
    refreshUI();
  }});

  document.querySelectorAll(".step-note-input").forEach((el) => {{
    el.addEventListener("input", () => {{
      state.stepNotes[el.dataset.stepIdx] = el.value;
      refreshUI();
    }});
  }});

  document.querySelectorAll(".btn-defect, .btn-ignore").forEach((btn) => {{
    btn.addEventListener("click", () => {{
      const idx = Number(btn.dataset.idx);
      const verdict = btn.dataset.v;
      if (state.issueVerdicts[idx] === verdict) {{
        delete state.issueVerdicts[idx];
      }} else {{
        state.issueVerdicts[idx] = verdict;
      }}
      const row = btn.closest("tr");
      if (row) {{
        const defBtn = row.querySelector(".btn-defect");
        const ignBtn = row.querySelector(".btn-ignore");
        const cur = state.issueVerdicts[idx];
        if (defBtn) defBtn.classList.toggle("selected-err", cur === "defeito");
        if (ignBtn) ignBtn.classList.toggle("selected-warn", cur === "bom_ignorar");
      }}
      refreshUI();
    }});
  }});

  document.getElementById("btn-download-json").addEventListener("click", () => {{
    const text = JSON.stringify(buildVerdictPayload(), null, 2);
    const blob = new Blob([text], {{ type: "application/json;charset=utf-8" }});
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = "veredito.json";
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
    feedbackLbl.textContent = "Arquivo veredito.json baixado.";
  }});

  document.getElementById("btn-copy-json").addEventListener("click", async () => {{
    const text = JSON.stringify(buildVerdictPayload(), null, 2);
    try {{
      if (navigator.clipboard && navigator.clipboard.writeText) {{
        await navigator.clipboard.writeText(text);
        feedbackLbl.textContent = "JSON copiado para a área de transferência.";
      }} else {{
        feedbackLbl.textContent = "Clipboard indisponível; use Baixar veredito.json.";
      }}
    }} catch (err) {{
      feedbackLbl.textContent = "Não foi possível copiar automaticamente; use Baixar veredito.json.";
    }}
  }});

  refreshUI();
}})();
</script>
</body>
</html>
"""

    if output_path:
        parent = os.path.dirname(os.path.abspath(output_path))
        if parent:
            os.makedirs(parent, exist_ok=True)
        with open(output_path, "w", encoding="utf-8") as handle:
            handle.write(html_doc)

    return html_doc
