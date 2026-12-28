"""Gerador do Dashboard HTML5/SVG/JS Interativo autocontido (100% offline, arquivo único)."""
from __future__ import annotations

import base64
import html
import json
import os
from typing import Any

from .models import AnalysisResult
from .version import VERSION_TEXT


def image_to_data_uri(path: str) -> str:
    with open(path, "rb") as handle:
        encoded = base64.b64encode(handle.read()).decode("ascii")
    return "data:image/png;base64," + encoded


def render_interactive_dashboard_html(
    analysis: AnalysisResult,
    report_text: str,
    sheet_images: list[tuple[str, str, int, str]],  # (id, title, cols, data_uri)
    comparison_before: dict[str, Any] | None = None,
) -> str:
    payload = analysis.to_json_dict()
    payload["sheets"] = [
        {"id": sid, "title": title, "cols": cols, "src": uri}
        for sid, title, cols, uri in sheet_images
    ]
    payload["comparison_before"] = comparison_before

    json_blob = json.dumps(payload, ensure_ascii=False).replace("<", "\\u003c")
    escaped_report = html.escape(report_text)
    escaped_version = html.escape(VERSION_TEXT)
    pillar_options = "\n        ".join(
        f'<option value="{key}">{html.escape(item.label)}</option>' for key, item in analysis.category_scores.items()
    )

    return f"""<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Motion Lens {escaped_version} — Studio Dashboard</title>
<style>
:root {{
  --bg: #0f1117;
  --panel: #171a23;
  --panel2: #1e2230;
  --border: #2b3145;
  --text: #eef1f8;
  --muted: #939bb2;
  --ok: #2ce083;
  --warn: #f9b938;
  --err: #f7524f;
  --accent: #47b5ff;
}}
* {{ box-sizing: border-box; }}
body {{
  margin: 0; font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
  background: var(--bg); color: var(--text); line-height: 1.45;
}}
header {{
  background: linear-gradient(135deg, #161925 0%, #1d2436 100%);
  border-bottom: 1px solid var(--border); padding: 20px 28px;
  display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 18px;
}}
.brand h1 {{ margin: 0; font-size: 1.45rem; letter-spacing: 0.4px; }}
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
.score-num {{ font-size: 2.1rem; font-weight: 800; }}
main {{ max-width: 1520px; margin: 0 auto; padding: 22px 26px 60px; display: grid; gap: 22px; }}
.cards-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 12px; }}
.card {{
  background: var(--panel); border: 1px solid var(--border); border-radius: 12px; padding: 14px 16px;
}}
.card h3 {{ margin: 0 0 6px; font-size: 0.85rem; color: var(--muted); text-transform: uppercase; letter-spacing: 0.6px; }}
.bar-track {{ height: 7px; background: #262b3d; border-radius: 4px; overflow: hidden; margin-top: 8px; }}
.bar-fill {{ height: 100%; border-radius: 4px; }}
section.panel {{
  background: var(--panel); border: 1px solid var(--border); border-radius: 14px; padding: 18px 20px;
}}
section.panel h2 {{ margin: 0 0 12px; font-size: 1.08rem; display: flex; align-items: center; justify-content: space-between; }}
.toolbar {{ display: flex; flex-wrap: wrap; gap: 8px; align-items: center; margin-bottom: 12px; }}
button, select, input[type="search"] {{
  background: var(--panel2); color: var(--text); border: 1px solid var(--border);
  border-radius: 8px; padding: 6px 11px; font-size: 0.83rem; cursor: pointer;
}}
button.active {{ border-color: var(--accent); background: #21344d; }}
.charts-stack {{ display: grid; gap: 14px; }}
.chart-box {{ background: #131620; border: 1px solid var(--border); border-radius: 10px; padding: 10px 12px; position: relative; }}
.chart-title {{ font-size: 0.8rem; color: var(--muted); margin-bottom: 4px; display: flex; justify-content: space-between; }}
svg.chart-svg {{ width: 100%; height: 175px; display: block; cursor: crosshair; }}
table {{ width: 100%; border-collapse: collapse; font-size: 0.86rem; }}
th, td {{ text-align: left; padding: 9px 10px; border-bottom: 1px solid #232838; }}
th {{ color: var(--muted); font-weight: 600; }}
tr.issue-row:hover {{ background: #202637; cursor: pointer; }}
.sev {{
  display: inline-block; padding: 2px 8px; border-radius: 6px; font-weight: 700; font-size: 0.73rem;
}}
.sev-ALTO {{ background: rgba(247,82,79,0.18); color: #ff7b78; border: 1px solid rgba(247,82,79,0.4); }}
.sev-MEDIO {{ background: rgba(249,185,56,0.16); color: #ffd06b; border: 1px solid rgba(249,185,56,0.4); }}
.sev-BAIXO, .sev-INFO {{ background: rgba(71,181,255,0.16); color: #7ecbff; border: 1px solid rgba(71,181,255,0.35); }}
.fix-badge {{
  display: inline-block; background: #1c352d; color: #5af0a5; border: 1px solid #2b634e;
  border-radius: 5px; padding: 1px 6px; font-size: 0.72rem; margin-right: 4px;
}}
.gantt-row {{ display: grid; grid-template-columns: 110px 1fr; align-items: center; gap: 10px; margin: 6px 0; font-size: 0.82rem; }}
.gantt-track {{ position: relative; height: 18px; background: #131620; border-radius: 6px; border: 1px solid var(--border); overflow: hidden; }}
.gantt-seg {{ position: absolute; top: 2px; bottom: 2px; border-radius: 3px; }}
.flipbook-layout {{ display: grid; grid-template-columns: 340px 1fr; gap: 18px; align-items: start; }}
@media (max-width: 960px) {{ .flipbook-layout {{ grid-template-columns: 1fr; }} }}
canvas#flip-canvas {{
  width: 100%; max-width: 340px; aspect-ratio: 1 / 1; background: #0b0c10;
  border: 1px solid var(--border); border-radius: 10px; display: block;
}}
.sheet-preview {{ overflow-x: auto; border: 1px solid var(--border); border-radius: 10px; background: #0c0d12; padding: 8px; }}
.sheet-preview img {{ max-width: 100%; height: auto; display: block; }}
details pre {{
  white-space: pre-wrap; background: #12141c; border: 1px solid var(--border);
  border-radius: 10px; padding: 14px; font-size: 0.8rem; color: #cfd5e6; overflow-x: auto;
}}
</style>
</head>
<body>
<script id="ml-payload" type="application/json">{json_blob}</script>
<header>
  <div class="brand">
    <h1>Motion Lens {escaped_version} <span style="color:var(--accent);font-weight:400">— Studio Dashboard</span></h1>
    <div class="meta-pills" id="meta-pills"></div>
  </div>
  <div class="score-hero">
    <div>
      <div style="font-size:0.75rem;color:var(--muted);text-transform:uppercase">Score Geral</div>
      <div class="score-num" id="overall-score">--</div>
    </div>
    <div id="playhead-readout" style="font-size:0.85rem;color:var(--muted);border-left:1px solid var(--border);padding-left:14px">
      Frame selecionado: <strong id="cur-frame-lbl" style="color:var(--text)">-</strong>
    </div>
  </div>
</header>

<main>
  <div class="cards-grid" id="category-cards"></div>

  <section class="panel">
    <h2>
      <span>Curvas Cinemáticas Sincronizadas (SVG Vetorial)</span>
      <span id="hover-tooltip" style="font-size:0.8rem;color:var(--accent);font-weight:400">Passe o mouse ou clique para inspecionar um frame</span>
    </h2>
    <div class="toolbar" id="bone-toggles"></div>
    <div class="charts-stack" id="charts-container"></div>
  </section>

  <section class="panel" id="diff-section" style="display:none">
    <h2>Comparação Antes / Depois</h2>
    <div id="diff-summary" style="display:flex;flex-wrap:wrap;gap:14px;margin-bottom:10px;font-size:0.9rem"></div>
    <div id="diff-strips" style="display:grid;gap:8px"></div>
  </section>

  <section class="panel" id="color-section" style="display:none">
    <h2>
      <span>Cor &amp; Ritmo (Animação de Shader)</span>
      <span id="color-summary-pill" style="font-size:0.8rem;color:var(--accent);font-weight:400"></span>
    </h2>
    <div id="color-swatches" style="display:flex;flex-wrap:wrap;gap:6px;margin-bottom:10px"></div>
    <div style="margin-bottom:10px">
      <div style="font-size:0.78rem;color:var(--muted);margin-bottom:4px">Tira de Cor (média por frame)</div>
      <div id="color-strip-bar" style="display:flex;height:28px;border-radius:7px;overflow:hidden;border:1px solid var(--border)"></div>
    </div>
    <div class="charts-stack" id="color-charts-container"></div>
  </section>

  <section class="panel" id="contacts-section">
    <h2>Linha do Tempo de Contatos & Apoio dos Pés</h2>
    <div id="contacts-gantt"></div>
  </section>

  <section class="panel">
    <h2>
      <span>Alertas Priorizados & Sugestões de Auto-Fix</span>
      <span id="issues-counter" style="font-size:0.82rem;color:var(--muted);font-weight:400"></span>
    </h2>
    <div class="toolbar">
      <select id="filter-sev">
        <option value="ALL">Todas severidades</option>
        <option value="ALTO">Apenas ALTO</option>
        <option value="MEDIO">MEDIO ou maior</option>
      </select>
      <select id="filter-cat">
        <option value="ALL">Todos os pilares</option>
        {pillar_options}
      </select>
      <input type="search" id="filter-search" placeholder="Filtrar por osso, tipo ou detalhe...">
    </div>
    <div style="overflow-x:auto">
      <table>
        <thead>
          <tr>
            <th>Sev</th><th>Frame</th><th>Tipo</th><th>Pilar</th><th>Osso</th><th>Score</th><th>Detalhe</th><th>Auto-Fix</th>
          </tr>
        </thead>
        <tbody id="issues-tbody"></tbody>
      </table>
    </div>
  </section>

  <section class="panel" id="flipbook-section" style="display:none">
    <h2>Flipbook Player & Folhas de Quadros (Front / Side / Top)</h2>
    <div class="toolbar">
      <select id="sheet-select"></select>
      <select id="view-row-select">
        <option value="0">Vista Frontal (FRONT)</option>
        <option value="1">Vista Lateral (SIDE)</option>
        <option value="2">Vista Topo (TOP)</option>
      </select>
      <button id="btn-play">Play</button>
      <select id="fps-select">
        <option value="6">6 FPS</option>
        <option value="12" selected>12 FPS</option>
        <option value="24">24 FPS</option>
      </select>
      <label style="font-size:0.82rem;color:var(--muted);display:flex;align-items:center;gap:5px">
        <input type="checkbox" id="chk-onion" checked> Onion-Skin
      </label>
      <input type="range" id="flip-slider" min="0" max="0" value="0" style="flex:1;min-width:140px">
      <span id="flip-cell-lbl" style="font-size:0.82rem;color:var(--muted)">Celula 1</span>
    </div>
    <div class="flipbook-layout">
      <canvas id="flip-canvas" width="320" height="320"></canvas>
      <div class="sheet-preview"><img id="full-sheet-img" alt="Contact sheet"></div>
    </div>
  </section>

  <section class="panel">
    <details>
      <summary style="cursor:pointer;font-weight:600">Relatório Textual Completo & Notas de Contrato</summary>
      <pre>{escaped_report}</pre>
    </details>
  </section>
</main>

<script>
(() => {{
  const data = JSON.parse(document.getElementById("ml-payload").textContent);
  const COLORS = {{
    Hips: "#f24033", Head: "#f2bf26", LeftHand: "#33b2ff",
    RightHand: "#1af28c", LeftFoot: "#9959ff", RightFoot: "#ff59bf", Energy: "#ffffff"
  }};
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => "&#" + c.charCodeAt(0) + ";");      // nome dado pelo usuário não vira HTML
  const scoreText = (s, digits) => s === null || s === undefined ? "NAO_AVALIADO" : s.toFixed(digits);
  const scoreColor = (s) => s === null || s === undefined ? "var(--muted)" : (s >= 85 ? "var(--ok)" : (s >= 65 ? "var(--warn)" : "var(--err)"));
  // Casas bastantes para duas marcas vizinhas do eixo não ficarem iguais
  const tickDigits = (step) => {{
    let d = 0;
    while (d < 9 && Math.abs(Number(step.toFixed(d)) - step) > Math.abs(step) * 0.02) d++;
    return d;
  }};
  const frames = data.frames || [1];
  const f0 = frames[0], f1 = frames[frames.length - 1];
  let selectedIdx = 0;

  // Header
  const ovEl = document.getElementById("overall-score");
  ovEl.textContent = scoreText(data.overall_score, 1);
  ovEl.style.color = scoreColor(data.overall_score);
  document.getElementById("cur-frame-lbl").textContent = "f" + f0;

  const target = data.target || {{}};
  const pills = [
    ["Alvo", target.name ? `${{target.name}}${{target.bone ? "/" + target.bone : ""}} (${{target.type}})` : data.armature],
    ["Escolhido por", target.chosen_by || "-"],
    ["Rig", (data.rig_map && data.rig_map.rig_type) || "custom"],
    ["Action", data.action],
    ["Perfil", data.profile],
    ["Frames", `${{f0}}..${{f1}} (${{frames.length}})`],
    ["FPS", data.fps.toFixed(1)],
    ["Cache", (data.cache_stats && data.cache_stats.mode) || "n/a"]
  ];
  document.getElementById("meta-pills").innerHTML = pills.map(
    ([k, v]) => `<span class="pill">${{k}}: <strong>${{esc(v)}}</strong></span>`
  ).join("");

  // Category Cards
  const catCards = document.getElementById("category-cards");
  Object.values(data.category_scores || {{}}).forEach((c) => {{
    const col = scoreColor(c.score);
    const known = c.score !== null;
    catCards.insertAdjacentHTML("beforeend", `
      <div class="card">
        <h3>${{c.label}}</h3>
        <div style="display:flex;justify-content:space-between;align-items:baseline;gap:8px">
          <span style="font-size:${{known ? "1.55rem" : "1rem"}};font-weight:700;color:${{col}}">${{scoreText(c.score, 0)}}</span>
          <span style="font-size:0.78rem;color:var(--muted)">${{c.issue_count}} alerta(s) · ${{known ? `peso ${{(c.weight*100).toFixed(0)}}%` : "fora da média"}}</span>
        </div>
        ${{known
          ? `<div class="bar-track"><div class="bar-fill" style="width:${{Math.max(2, c.score)}}%;background:${{col}}"></div></div>`
          : `<div style="font-size:0.78rem;color:var(--muted);margin-top:6px">${{esc(c.reason || "sem dados")}}</div>`}}
      </div>
    `);
  }});

  // Bone toggles & SVG Charts (personagem: os ossos principais; objeto: o próprio alvo)
  let boneNames = Object.keys(COLORS).filter((r) => r !== "Energy" && data.speed && data.speed[r]);
  if (!boneNames.length) {{
    boneNames = Object.keys(data.speed || {{}});
    boneNames.forEach((b) => {{ COLORS[b] = "#40ccff"; }});
  }}
  const activeBones = new Set(boneNames);
  const togglesEl = document.getElementById("bone-toggles");

  function renderToggles() {{
    togglesEl.innerHTML = "";
    boneNames.forEach((b) => {{
      const btn = document.createElement("button");
      btn.className = activeBones.has(b) ? "active" : "";
      btn.innerHTML = `<span style="display:inline-block;width:9px;height:9px;border-radius:50%;background:${{COLORS[b]}};margin-right:6px"></span>${{esc(b)}}`;
      btn.onclick = () => {{
        if (activeBones.has(b) && activeBones.size > 1) activeBones.delete(b);
        else activeBones.add(b);
        renderToggles();
        drawAllCharts();
      }};
      togglesEl.appendChild(btn);
    }});
  }}

  const chartSpecs = [
    {{ id: "spd", title: "Velocidade por Junta", unit: "m/frame", source: data.speed, multi: true, zero: true }},
    {{ id: "acc", title: "Aceleração Cinemática", unit: "m/frame²", source: data.acceleration, multi: true, zero: true }},
    {{ id: "hgt", title: "Altura Global (Z)", unit: "m", source: data.height, multi: true, zero: false }},
    {{ id: "eng", title: "Energia Corporal Ponderada", unit: "m/frame", source: {{ Energy: data.energy }}, multi: false, zero: true }}
  ];

  const playheadLines = [];
  function setPlayheadIndex(idx) {{
    selectedIdx = Math.max(0, Math.min(frames.length - 1, idx));
    const f = frames[selectedIdx];
    document.getElementById("cur-frame-lbl").textContent = "f" + f;
    const x = 56 + (920 * selectedIdx) / Math.max(1, frames.length - 1);
    playheadLines.forEach((ln) => {{ ln.setAttribute("x1", x); ln.setAttribute("x2", x); }});
    const parts = [`f${{f}}`];
    boneNames.forEach((b) => {{
      if (activeBones.has(b) && data.speed[b]) parts.push(`${{b}}: ${{data.speed[b][selectedIdx].toFixed(3)}} m/f`);
    }});
    document.getElementById("hover-tooltip").textContent = parts.join("  |  ");
  }}

  function drawAllCharts() {{
    playheadLines.length = 0;
    const wrap = document.getElementById("charts-container");
    wrap.innerHTML = "";
    const W = 1000, H = 165, L = 56, R = 976, T = 14, B = 142;

    chartSpecs.forEach((spec) => {{
      const seriesKeys = spec.multi ? boneNames.filter((b) => activeBones.has(b)) : ["Energy"];
      let vals = [];
      seriesKeys.forEach((k) => {{ if (spec.source && spec.source[k]) vals = vals.concat(spec.source[k]); }});
      let lo = spec.zero ? 0 : Math.min(...vals, 0);
      let hi = Math.max(...vals, lo + 1e-4);
      const pad = (hi - lo) * 0.08;
      hi += pad; if (!spec.zero) lo -= pad;

      let svgInner = "";
      for (let t = 0; t <= 4; t++) {{
        const y = B - ((B - T) * t) / 4;
        const v = lo + ((hi - lo) * t) / 4;
        svgInner += `<line x1="${{L}}" y1="${{y}}" x2="${{R}}" y2="${{y}}" stroke="#22283a" stroke-width="1"/>`;
        svgInner += `<text x="${{L - 6}}" y="${{y + 3}}" fill="#7d869e" font-size="10" text-anchor="end">${{v.toFixed(tickDigits((hi - lo) / 4))}}</text>`;
      }}
      // Issue ticks
      (data.issues || []).forEach((iss) => {{
        const idx = frames.indexOf(iss.frame);
        if (idx >= 0) {{
          const ix = L + ((R - L) * idx) / Math.max(1, frames.length - 1);
          const ic = iss.severity === "ALTO" ? "#f7524f" : "#f9b938";
          svgInner += `<circle cx="${{ix}}" cy="${{B}}" r="3" fill="${{ic}}" opacity="0.85"/>`;
        }}
      }});
      seriesKeys.forEach((k) => {{
        const arr = (spec.source && spec.source[k]) || [];
        if (arr.length < 2) return;
        const pts = arr.map((v, i) => {{
          const x = L + ((R - L) * i) / (arr.length - 1);
          const y = B - ((B - T) * (v - lo)) / Math.max(1e-8, hi - lo);
          return `${{x.toFixed(1)}},${{y.toFixed(1)}}`;
        }}).join(" ");
        svgInner += `<polyline fill="none" stroke="${{COLORS[k] || '#fff'}}" stroke-width="1.9" points="${{pts}}"/>`;
      }});
      const px = L + ((R - L) * selectedIdx) / Math.max(1, frames.length - 1);
      svgInner += `<line class="ph-line" x1="${{px}}" y1="${{T}}" x2="${{px}}" y2="${{B}}" stroke="#ffffff" stroke-width="1.4" stroke-dasharray="3,3"/>`;

      const box = document.createElement("div");
      box.className = "chart-box";
      box.innerHTML = `<div class="chart-title"><strong>${{spec.title}}</strong><span>${{spec.unit}}</span></div>
        <svg class="chart-svg" viewBox="0 0 ${{W}} ${{H}}" preserveAspectRatio="none">${{svgInner}}</svg>`;
      const svgEl = box.querySelector("svg");
      playheadLines.push(svgEl.querySelector(".ph-line"));

      const pick = (ev) => {{
        const rect = svgEl.getBoundingClientRect();
        const relX = ((ev.clientX - rect.left) / Math.max(1, rect.width)) * W;
        const ratio = Math.max(0, Math.min(1, (relX - L) / (R - L)));
        setPlayheadIndex(Math.round(ratio * (frames.length - 1)));
      }};
      svgEl.addEventListener("mousemove", pick);
      svgEl.addEventListener("click", pick);
      wrap.appendChild(box);
    }});
  }}
  renderToggles();
  drawAllCharts();

  // Before/After Comparison Section
  const bef = data.comparison_before;
  if (bef && typeof bef.overall_score === "number" && typeof data.overall_score === "number") {{
    document.getElementById("diff-section").style.display = "block";
    const delta = data.overall_score === null ? null : data.overall_score - bef.overall_score;
    const dCol = delta === null ? "var(--muted)" : (delta >= 0 ? "var(--ok)" : "var(--err)");
    document.getElementById("diff-summary").innerHTML =
      `<span class="pill">Antes: <strong>${{bef.overall_score.toFixed(1)}}</strong></span>` +
      `<span class="pill">Depois: <strong>${{scoreText(data.overall_score, 1)}}</strong></span>` +
      `<span class="pill">Delta: <strong style="color:${{dCol}}">${{delta === null ? "-" : (delta >= 0 ? "+" : "") + delta.toFixed(1) + " pts"}}</strong></span>`;
    const stripsWrap = document.getElementById("diff-strips");
    const befStrip = (bef.color_analysis && bef.color_analysis.color_strip_hex) || [];
    const aftStrip = (data.color_analysis && data.color_analysis.color_strip_hex) || [];
    if (befStrip.length && aftStrip.length) {{
      const mkBar = (lbl, arr) =>
        `<div><div style="font-size:0.75rem;color:var(--muted);margin-bottom:3px">${{lbl}}</div>` +
        `<div style="display:flex;height:20px;border-radius:6px;overflow:hidden;border:1px solid var(--border)">` +
        arr.map((hx) => `<div style="flex:1;background:${{hx}}"></div>`).join("") + `</div></div>`;
      stripsWrap.innerHTML = mkBar("Tira de Cor (Antes)", befStrip) + mkBar("Tira de Cor (Depois)", aftStrip);
    }}
  }}

  // Color Animation Section (shown only when animated shader color data exists)
  const cdata = data.color_analysis || {{}};
  if (cdata.has_animated_color && (cdata.delta_e || []).length >= 2) {{
    document.getElementById("color-section").style.display = "block";
    document.getElementById("color-summary-pill").textContent =
      `modo ${{cdata.mode}} · ΔE médio ${{(cdata.mean_delta_e || 0).toFixed(4)}} · loop ΔE ${{(cdata.loop_delta_e || 0).toFixed(4)}} · cobertura ${{((cdata.coverage_mean || 0)*100).toFixed(1)}}%`;
    const sw = document.getElementById("color-swatches");
    (cdata.dominant_colors || []).slice(0, 14).forEach((d) => {{
      sw.insertAdjacentHTML("beforeend",
        `<div title="${{d.hex}} (${{(d.fraction*100).toFixed(1)}}%)" style="display:flex;align-items:center;gap:5px;background:var(--panel2);border:1px solid var(--border);border-radius:6px;padding:3px 7px;font-size:0.75rem">` +
        `<span style="display:inline-block;width:14px;height:14px;border-radius:3px;background:${{d.hex}};border:1px solid rgba(255,255,255,0.2)"></span>${{d.hex}}</div>`
      );
    }});
    const stripEl = document.getElementById("color-strip-bar");
    const stripFrames = cdata.frames || frames;
    (cdata.color_strip_hex || []).forEach((hx, i) => {{
      const f = stripFrames[i] || i + 1;
      stripEl.insertAdjacentHTML("beforeend",
        `<div title="f${{f}}: ${{hx}}" data-idx="${{i}}" style="flex:1;background:${{hx}};cursor:pointer"></div>`
      );
    }});
    stripEl.querySelectorAll("div").forEach((seg, i) => {{
      seg.addEventListener("click", () => {{
        const idx = frames.indexOf(stripFrames[i]);
        setPlayheadIndex(idx >= 0 ? idx : Math.round((i * (frames.length - 1)) / Math.max(1, stripFrames.length - 1)));
      }});
    }});
    const cWrap = document.getElementById("color-charts-container");
    const cSpecs = [
      {{ title: "Energia de Cor (ΔE OKLab por frame)", unit: "ΔE", arr: cdata.delta_e || [], color: "#47b5ff" }},
      {{ title: "Cobertura de Tinta", unit: "fração", arr: cdata.coverage || [], color: "#2ce083" }}
    ];
    cSpecs.forEach((sp) => {{
      const W = 1000, H = 120, L = 56, R = 976, T = 12, B = 98;
      const hi = Math.max(...sp.arr, 0.01) * 1.1;
      const pts = sp.arr.map((v, i) => {{
        const x = L + ((R - L) * i) / Math.max(1, sp.arr.length - 1);
        const y = B - ((B - T) * v) / Math.max(1e-8, hi);
        return `${{x.toFixed(1)}},${{y.toFixed(1)}}`;
      }}).join(" ");
      const addPh = sp.arr.length >= 2;
      const px = L + ((R - L) * selectedIdx) / Math.max(1, frames.length - 1);
      const box = document.createElement("div");
      box.className = "chart-box";
      box.innerHTML = `<div class="chart-title"><strong>${{sp.title}}</strong><span>${{sp.unit}} (max ${{hi.toFixed(3)}})</span></div>` +
        `<svg class="chart-svg" style="height:125px" viewBox="0 0 ${{W}} ${{H}}" preserveAspectRatio="none">` +
        `<polyline fill="none" stroke="${{sp.color}}" stroke-width="2" points="${{pts}}"/>` +
        (addPh ? `<line class="ph-line" x1="${{px}}" y1="${{T}}" x2="${{px}}" y2="${{B}}" stroke="#ffffff" stroke-width="1.4" stroke-dasharray="3,3"/>` : "") +
        `</svg>`;
      const svgEl = box.querySelector("svg");
      if (addPh && sp.arr.length === frames.length) playheadLines.push(svgEl.querySelector(".ph-line"));
      const pick = (ev) => {{
        const rect = svgEl.getBoundingClientRect();
        const relX = ((ev.clientX - rect.left) / Math.max(1, rect.width)) * W;
        const ratio = Math.max(0, Math.min(1, (relX - L) / (R - L)));
        setPlayheadIndex(Math.round(ratio * (frames.length - 1)));
      }};
      svgEl.addEventListener("mousemove", pick);
      svgEl.addEventListener("click", pick);
      cWrap.appendChild(box);
    }});
  }}

  // Contacts Gantt
  const ganttEl = document.getElementById("contacts-gantt");
  const contacts = data.contacts || {{}};
  document.getElementById("contacts-section").style.display = Object.keys(contacts).length ? "block" : "none";
  Object.keys(contacts).forEach((foot) => {{
    const info = contacts[foot];
    const span = Math.max(1, f1 - f0 + 1);
    let bars = "";
    (info.stances || []).forEach(([s, e]) => {{
      const leftPct = ((s - f0) / span) * 100;
      const wPct = Math.max(1, ((e - s + 1) / span) * 100);
      bars += `<div class="gantt-seg" title="Apoio f${{s}}..f${{e}}" style="left:${{leftPct}}%;width:${{wPct}}%;background:rgba(44,224,131,0.45);border:1px solid #2ce083"></div>`;
    }});
    (data.issues || []).filter((i) => i.bone === foot && i.kind === "deslizamento").forEach((iss) => {{
      const leftPct = ((iss.frame - f0) / span) * 100;
      const wPct = Math.max(1.2, (((iss.frame_end || iss.frame) - iss.frame + 1) / span) * 100);
      bars += `<div class="gantt-seg" title="Slide ${{esc(iss.detail)}}" style="left:${{leftPct}}%;width:${{wPct}}%;background:rgba(247,82,79,0.75)"></div>`;
    }});
    ganttEl.insertAdjacentHTML("beforeend", `
      <div class="gantt-row">
        <div><strong>${{esc(foot)}}</strong><div style="font-size:0.72rem;color:var(--muted)">drift ${{info.max_drift || 0}}m</div></div>
        <div class="gantt-track">${{bars}}</div>
      </div>
    `);
  }});

  // Issues Table
  const tbody = document.getElementById("issues-tbody");
  const fSev = document.getElementById("filter-sev");
  const fCat = document.getElementById("filter-cat");
  const fSearch = document.getElementById("filter-search");

  function renderIssues() {{
    const sv = fSev.value, ct = fCat.value, q = fSearch.value.trim().toLowerCase();
    const list = (data.issues || []).filter((it) => {{
      if (sv === "ALTO" && it.severity !== "ALTO") return false;
      if (sv === "MEDIO" && it.severity !== "ALTO" && it.severity !== "MEDIO") return false;
      if (ct !== "ALL" && it.category !== ct) return false;
      if (q && !(`${{it.bone}} ${{it.kind}} ${{it.detail}}`.toLowerCase().includes(q))) return false;
      return true;
    }});
    document.getElementById("issues-counter").textContent = `Exibindo ${{list.length}} de ${{data.issue_count_total}} alertas`;
    tbody.innerHTML = list.map((it) => {{
      const flbl = it.frame_end > it.frame ? `f${{it.frame}}..${{it.frame_end}}` : `f${{it.frame}}`;
      const fixes = (it.fix_ids || []).map((f) => `<span class="fix-badge">${{esc(f)}}</span>`).join("") || "<span style='color:var(--muted)'>-</span>";
      return `<tr class="issue-row" data-frame="${{it.frame}}">
        <td><span class="sev sev-${{it.severity}}">${{it.severity}}</span></td>
        <td><strong>${{flbl}}</strong></td>
        <td>${{esc(it.kind)}}</td>
        <td style="color:var(--muted)">${{it.category}}</td>
        <td><strong>${{esc(it.bone)}}</strong></td>
        <td>${{it.score.toFixed(2)}}</td>
        <td>${{esc(it.detail)}}</td>
        <td>${{fixes}}</td>
      </tr>`;
    }}).join("");
    tbody.querySelectorAll(".issue-row").forEach((tr) => {{
      tr.onclick = () => {{
        const tf = parseInt(tr.dataset.frame, 10);
        const idx = frames.indexOf(tf);
        if (idx >= 0) setPlayheadIndex(idx);
      }};
    }});
  }}
  [fSev, fCat, fSearch].forEach((el) => el.addEventListener("input", renderIssues));
  renderIssues();

  // Flipbook Player
  const sheets = data.sheets || [];
  if (sheets.length > 0) {{
    document.getElementById("flipbook-section").style.display = "block";
    const sheetSel = document.getElementById("sheet-select");
    const rowSel = document.getElementById("view-row-select");
    const slider = document.getElementById("flip-slider");
    const playBtn = document.getElementById("btn-play");
    const fpsSel = document.getElementById("fps-select");
    const onionChk = document.getElementById("chk-onion");
    const fullImg = document.getElementById("full-sheet-img");
    const canvas = document.getElementById("flip-canvas");
    const ctx = canvas.getContext("2d");

    sheets.forEach((s, idx) => {{
      sheetSel.insertAdjacentHTML("beforeend", `<option value="${{idx}}">${{s.title}}</option>`);
    }});

    let loadedImg = new Image();
    let curCols = 1;
    let curCol = 0;
    let timer = null;

    function drawFlipCell() {{
      if (!loadedImg.complete || !loadedImg.naturalWidth) return;
      const cellW = loadedImg.naturalWidth / curCols;
      const rows = Math.max(1, Math.round(loadedImg.naturalHeight / cellW));
      const row = Math.min(rows - 1, parseInt(rowSel.value, 10));
      canvas.width = cellW; canvas.height = cellW;
      ctx.clearRect(0, 0, cellW, cellW);
      if (onionChk.checked && curCol > 0) {{
        ctx.globalAlpha = 0.28;
        ctx.drawImage(loadedImg, (curCol - 1) * cellW, row * cellW, cellW, cellW, 0, 0, cellW, cellW);
      }}
      ctx.globalAlpha = 1.0;
      ctx.drawImage(loadedImg, curCol * cellW, row * cellW, cellW, cellW, 0, 0, cellW, cellW);
      document.getElementById("flip-cell-lbl").textContent = `Quadro ${{curCol + 1}} / ${{curCols}}`;
    }}

    function loadSelectedSheet() {{
      const s = sheets[parseInt(sheetSel.value, 10)];
      curCols = Math.max(1, s.cols || 1);
      curCol = Math.min(curCol, curCols - 1);
      slider.max = String(curCols - 1);
      slider.value = String(curCol);
      fullImg.src = s.src;
      loadedImg = new Image();
      loadedImg.onload = drawFlipCell;
      loadedImg.src = s.src;
    }}

    sheetSel.onchange = loadSelectedSheet;
    rowSel.onchange = drawFlipCell;
    onionChk.onchange = drawFlipCell;
    slider.oninput = () => {{ curCol = parseInt(slider.value, 10); drawFlipCell(); }};

    function restartTimer() {{
      if (timer) clearInterval(timer);
      timer = setInterval(() => {{
        curCol = (curCol + 1) % curCols;
        slider.value = String(curCol);
        drawFlipCell();
      }}, 1000 / parseInt(fpsSel.value, 10));
    }}

    playBtn.onclick = () => {{
      if (timer) {{ clearInterval(timer); timer = null; playBtn.textContent = "Play"; }}
      else {{ playBtn.textContent = "Pause"; restartTimer(); }}
    }};
    fpsSel.onchange = () => {{ if (timer) restartTimer(); }};
    loadSelectedSheet();
  }}
}})();
</script>
</body>
</html>"""
