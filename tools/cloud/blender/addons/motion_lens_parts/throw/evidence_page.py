"""Página das evidências: um arquivo só, sem rede e sem dependências, que abre do disco, do servidor local e no celular."""
from __future__ import annotations

from html import escape
import re
from typing import Any

from .evidence_view import alert_name, alert_text, frame_name, number, passage_rows
from .evidence_words import accents


CSS = """
:root{--bg:#0d1117;--panel:#181d25;--line:#2b323c;--ink:#f0efec;--soft:#b0b6be;--faint:#8a929d;--antes:#d95926;--depois:#3987e5;
--dedo:#199e70;--alerta:#fab219;color-scheme:dark}
*{box-sizing:border-box}
html{scroll-behavior:smooth;scroll-padding-top:4rem}
body{margin:0;background:var(--bg);color:var(--ink);font:1rem/1.55 "Segoe UI",system-ui,-apple-system,Roboto,sans-serif}
h1,h2,h3,.nome{font-family:Bahnschrift,"DIN Alternate","Roboto Condensed","Segoe UI",system-ui,sans-serif;font-weight:600;line-height:1.12;margin:0}
h1{font-size:clamp(2.1rem,6vw,3.9rem);letter-spacing:-.01em;text-wrap:balance}
h2{font-size:clamp(1.5rem,3.4vw,2.3rem)}
h3{font-size:1.06rem}
p{margin:0;max-width:68ch}
a{color:inherit}
a:focus-visible,summary:focus-visible,video:focus-visible,.rolar:focus-visible{outline:2px solid var(--ink);outline-offset:3px}
main,header{max-width:104rem;margin:auto;padding:0 clamp(1rem,3.4vw,2.5rem)}
header{padding-top:clamp(2rem,6vw,4.5rem);display:grid;gap:1.1rem}
.abre{font-size:1.12rem;color:var(--soft)}
.juiz{border-left:3px solid var(--ink);padding-left:.9rem}
.cores{display:flex;flex-wrap:wrap;gap:.4rem 1.4rem;list-style:none;margin:0;padding:0;color:var(--soft)}
.cores i,.par i,h3 i{display:inline-block;width:.72em;height:.72em;border-radius:50%;margin-right:.45em;background:var(--c)}
.tri{width:.95em;height:.85em;margin-right:.45em;fill:var(--alerta);flex:none}
.gestos{display:grid;grid-template-columns:repeat(var(--colunas),minmax(0,1fr));gap:1px;background:var(--line);border:1px solid var(--line);margin-top:1.4rem}
.gestos a{background:var(--bg);text-decoration:none;padding:.55rem .55rem .8rem;display:grid;gap:.25rem;align-content:start;transition:background .15s}
.gestos a:hover{background:var(--panel)}
.gestos svg.rota{width:100%;height:auto;max-height:23rem;display:block}
.gestos .nome{font-size:clamp(.92rem,1.9vw,1.2rem)}
.gestos small{color:var(--soft)}
section{padding-top:clamp(2.6rem,7vw,5rem);display:grid;grid-template-columns:minmax(0,1fr);gap:1.3rem}
.titulo{display:flex;flex-wrap:wrap;align-items:baseline;gap:.2rem 1rem;border-top:1px solid var(--line);padding-top:1.1rem}
.titulo code{color:var(--faint);font-size:.95rem;overflow-wrap:anywhere}
.titulo a{margin-left:auto;color:var(--soft);font-size:.95rem}
.lado{display:grid;grid-template-columns:minmax(0,1fr);gap:1.4rem}
video,.filme img{width:100%;height:auto;display:block;background:#000}
.rolar{overflow-x:auto;-webkit-overflow-scrolling:touch}
table{border-collapse:collapse;width:100%;font-variant-numeric:tabular-nums}
th,td{padding:.42rem .7rem;border-bottom:1px solid var(--line);text-align:right;white-space:nowrap;vertical-align:baseline}
th{font-weight:500;color:var(--soft)}
th[scope=row],th.nomes{text-align:left;color:var(--ink);white-space:normal}
.um td{white-space:normal}
.todos th[scope=row],.todos th.nomes{position:sticky;left:0;background:var(--bg);min-width:8.5rem;white-space:nowrap}
.todos thead tr:first-child th{border-bottom:0;padding-bottom:0;text-align:center;color:var(--ink)}
.todos .grupo{border-left:1px solid var(--line)}
.par{white-space:nowrap}
.alertas,.texto{display:grid;gap:1.2rem;align-content:start}
.alertas ul{list-style:none;margin:.5rem 0 0;padding:0;display:grid;gap:.75rem}
.alertas li{display:grid;grid-template-columns:auto 1fr;align-items:baseline}
.alertas p,.texto p{font-size:.95rem;color:var(--soft)}
.alertas b{font-weight:600}
.alertas .curtos{gap:.3rem}
figure{margin:0;display:grid;grid-template-columns:minmax(0,1fr);gap:.5rem;align-content:start}
figure a{display:block;overflow-x:auto}
figure img{width:100%;height:auto;display:block}
figcaption{color:var(--soft);font-size:.95rem;max-width:90ch}
details{border-top:1px solid var(--line);padding-top:.8rem}
summary{cursor:pointer;font-weight:600}
details[open]>summary{margin-bottom:1rem}
.folhas{display:grid;grid-template-columns:minmax(0,1fr);gap:1.4rem}
footer{color:var(--soft);padding:clamp(2.5rem,6vw,4rem) 0 3rem}
@media(max-width:46rem){figure:not(.filme) img{width:56rem;max-width:none}figure:not(.filme)::before{content:"Arraste a imagem para o lado, ou toque nela para abrir inteira.";color:var(--faint);font-size:.85rem}}
@media(min-width:62rem){.lado{grid-template-columns:minmax(0,1.6fr) minmax(20rem,1fr);align-items:start}.pares{grid-template-columns:repeat(2,minmax(0,1fr));gap:1.2rem 3rem}}
@media(prefers-reduced-motion:reduce){html{scroll-behavior:auto}*{transition:none!important}}
"""

TRIANGLE = '<svg class="tri" viewBox="0 0 23 20" role="img" aria-label="alerta"><path d="M11.5 0 23 20H0z"/><path d="M11.5 7v5.5m0 2.6v1.2" stroke="#0d1117" stroke-width="2.6" stroke-linecap="round"/></svg>'
VERSIONS = (("before", "antes"), ("after", "depois"))


def _prose(*texts: str) -> str:
    """Frases dos analisadores para gente: com acento, vírgula nos números e ponto no fim."""
    done = [accents(re.sub(r"(?<=\d)\.(?=\d)", ",", text)) for text in texts if text]
    return escape(" ".join(t if t.endswith(".") else t + "." for t in done))


def _changed(limits: list[str]) -> str:
    """Régua trocada: vem no alto da página, porque muda o que cada nota e cada "nenhum alerta" quer dizer."""
    lines = "".join(f"<li>{TRIANGLE}<div><p>{_prose(text)}</p></div></li>" for text in limits)
    return f'<div class="alertas"><h3>Limites trocados nesta medida: {len(limits)}</h3><ul>{lines}</ul></div>' if limits else ""


def _count(n: int, word: str = "alerta") -> str:
    return f"nenhum {word}" if n == 0 else f"{n} {word}{'s' if n > 1 else ''}"


def _line(points, color: str, dots: float, width: float) -> str:
    flat = " ".join(f"{x:.0f},{y:.0f}" for x, y in points)
    marks = "".join(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{dots:g}"/>' for x, y in points) if dots else ""
    return f'<polyline points="{flat}" fill="none" stroke="var(--{color})" stroke-width="{width:g}"/><g fill="var(--{color})">{marks}</g>'


def _tile(name: str, entry: dict[str, Any], shape: dict[str, Any], box: str) -> str:
    """Miniatura das duas rotas na mesma escala em todos os gestos: pontos afastados são passos grandes."""
    slots = "".join(f'<polygon points="{" ".join(f"{x:.0f},{y:.0f}" for x, y in rim)}" fill="none" stroke="var(--line)" '
                    f'stroke-width="7"/>' for rim in shape["slots"])
    lines = _line(shape["finger"], "dedo", 0, 9) if shape["finger"] else ""
    if shape["before"]:
        lines += _line(shape["before"], "antes", 12, 6)
    lines += _line(shape["after"], "depois", 12, 6)
    x, y = shape["release"]
    lines += f'<circle cx="{x:.0f}" cy="{y:.0f}" r="26" fill="none" stroke="var(--ink)" stroke-width="7"/>'
    now = _count(len(entry["after"]["alerts"]))
    text = f'{_count(len(entry["before"]["alerts"]))} antes, {now} depois' if "before" in entry else now
    return (
        f'<a href="#{escape(name)}"><svg class="rota" viewBox="{box}" aria-hidden="true">{slots}{lines}</svg>'
        f'<span class="nome">{escape(entry["label"])}</span><small>{escape(text)}</small></a>'
    )


def _numbers_table(entry: dict[str, Any]) -> str:
    keys = [(key, word) for key, word in VERSIONS if key in entry]
    head = "".join(f'<th scope="col" class="par" style="--c:var(--{word})"><i></i>{word if len(keys) > 1 else "valor"}</th>' for _key, word in keys)
    columns = [passage_rows(entry[key]["numbers"]) for key, _word in keys]
    body = "".join(
        f'<tr><th scope="row">{escape(rows[0][0])}</th>{"".join(f"<td>{escape(text)}</td>" for _label, text in rows)}</tr>' for rows in zip(*columns)
    )
    scores = " e ".join(
        ("NAO_AVALIADO" if entry[key]["score"] is None else number(entry[key]["score"], 0)) + (f" {word}" if len(keys) > 1
                                                                                               else "") for key, word in keys
    )
    return (
        f'<div><table class="um"><thead><tr><th class="nomes">Passagem e voo</th>{head}</tr></thead><tbody>{body}</tbody></table></div>'
        f'<p>Nota da ferramenta, de 0 a 100: {escape(scores)}. É medida, não julgamento.</p>'
    )


# ---------------------------------------------------------------------- alertas

def _title(item: dict[str, Any], place: bool) -> str:
    """Do conjunto, só o nome: o número dele é uma diferença entre gestos, e só se entende na frase."""
    return _place(item) + escape(alert_text(item)) if place else f"<b>{escape(alert_name(item))}</b>"


def _place(item: dict[str, Any]) -> str:
    """O quadro, com o número das imagens; se a gravação tem outra taxa, também o dela, que é o que `analyze` e as frases dizem."""
    drawn, real = item["metadata"]["drawn_frame"], item["metadata"]["flight_frame"]
    return f"<b>{escape(frame_name(drawn))}</b> " + (f"({escape(frame_name(real))} na gravação) " if drawn != real else "")


def _long(item: dict[str, Any], place: bool = True) -> str:
    """O alerta inteiro: o que é, onde e por que costuma acontecer."""
    return f'<li>{TRIANGLE}<div>{_title(item, place)}<p>{_prose(item["detail"], item["metadata"]["cause"])}</p></div></li>'


def _changes(items: list[dict[str, Any]], place: bool = True) -> str:
    """O que mudar na animação. Traz fórmulas: fica recolhido, para quem for mexer nela."""
    lines = "".join(f'<li><span></span><div>{_place(i) if place else ""}{_prose(i["metadata"]["change"])}</div></li>' for i in items if i["metadata"]["change"])
    return f'<details><summary>O que mudar, para quem for mexer na animação</summary><ul class="curtos">{lines}</ul></details>' if lines else ""


def _short(item: dict[str, Any]) -> str:
    return f"<li><span></span><div>{_place(item)}{escape(alert_text(item))}</div></li>"


def _alerts(entry: dict[str, Any]) -> str:
    """Os alertas da versão de agora inteiros; os de antes, que já passaram, e os avisos, em uma linha cada."""
    now, old = entry["after"], entry.get("before")
    word = " depois" if old else ""
    body = f'<ul>{"".join(map(_long, now["alerts"]))}</ul>' if now["alerts"] else "<p>Nenhum limite foi estourado.</p>"
    parts = [f'<div><h3>Alertas{word}: {len(now["alerts"])}</h3>{body}</div>', _changes(now["alerts"])]
    if now["notices"]:
        parts.append(_folded(f'Avisos{word}, sem peso na nota: {len(now["notices"])}', now["notices"]))
    if old:
        parts.append(_folded(f'Alertas antes: {len(old["alerts"])}', old["alerts"]) if old["alerts"] else "<h3>Alertas antes: 0</h3>")
    return f'<div class="alertas">{"".join(parts)}</div>'


def _notes(entry: dict[str, Any]) -> str:
    """O que ficou sem medir. O que vale só para a gravação de antes diz isso: a de agora foi medida."""
    now = entry["after"]["notes"]
    old = [note for note in entry.get("before", {}).get("notes", []) if note not in now]
    lines = ([f"<p>{_prose(*now)}</p>"] if now else []) + ([f"<p>Só na gravação de antes. {_prose(*old)}</p>"] if old else [])
    return f'<div class="texto">{"".join(lines)}</div>' if lines else ""


def _folded(title: str, items: list[dict[str, Any]]) -> str:
    return f'<details><summary>{title}</summary><ul class="curtos">{"".join(map(_short, items))}</ul></details>'


# ---------------------------------------------------------------------- imagens

def _figure(item: dict[str, Any]) -> str:
    path = escape(item["path"])
    return (
        f'<figure><a href="{path}" target="_blank"><img src="{path}" width="{item["width"]}" height="{item["height"]}" loading="lazy" '
        f'alt="{escape(item["shows"])}"></a><figcaption>{escape(item["how_to_read"])}.</figcaption></figure>'
    )


def _movie(item: dict[str, Any]) -> str:
    path = escape(item["path"])
    if item["path"].endswith(".png"):
        media = f'<img src="{path}" width="{item["width"]}" height="{item["height"]}" loading="lazy" alt="{escape(item["shows"])}">'
    else:
        # O #t faz o celular mostrar um quadro parado antes de tocar
        media = f'<video src="{path}#t=0.4" width="{item["width"]}" height="{item["height"]}" controls loop muted playsinline preload="metadata"></video>'
    return f'<figure class="filme">{media}<figcaption>{escape(item["shows"])}. Fantasmas: os três quadros anteriores. Pontos: um por quadro.</figcaption></figure>'


# ---------------------------------------------------------------------- o conjunto

SUMMARY = (
    ("Mudança de direção", "direction_change_deg", 0, "°"),
    ("Carta na mão ao soltar, px/s", "reference_speed_px_s", 0, ""),
    ("Primeiro quadro, vezes ela na mão", "speed_ratio", 2, "x"),
    ("Pico, px/s", "peak_speed_px_s", 0, ""),
    ("Maior passo, larguras", "biggest_step_widths", 2, ""),
)


def _summary(entries: dict[str, Any], paired: bool) -> str:
    keys = VERSIONS if paired else VERSIONS[1:]
    span = f' colspan="{len(keys)}"'
    head = "".join(f'<th class="grupo" scope="colgroup"{span}>{escape(label)}</th>' for label in [row[0] for row in SUMMARY] + ["Alertas"])
    sub = "".join(
        f'<th scope="col" class="par{" grupo" if word == keys[0][1] else ""}" style="--c:var(--{word})"><i></i>{word}</th>'
        for _ in range(len(SUMMARY) + 1) for _key, word in keys
    ) if paired else ""
    body = []
    for name, entry in entries.items():
        cells = []
        for _label, field, digits, unit in (*SUMMARY, ("", "alerts", 0, "")):
            for key, _word in keys:
                value = None
                if key in entry:
                    value = len(entry[key]["alerts"]) if field == "alerts" else entry[key]["numbers"][field]
                text = "sem dados" if key not in entry else ("parada" if value is None else number(value, digits) + unit)
                cells.append(f'<td{" class=grupo" if key == keys[0][0] else ""}>{text}</td>')
        body.append(f'<tr><th scope="row"><a href="#{escape(name)}">{escape(entry["label"])}</a></th>{"".join(cells)}</tr>')
    second = f'<tr><th class="nomes"></th>{sub}</tr>' if paired else ""
    return (
        '<section id="numeros"><div class="titulo"><h2>A passagem em números</h2></div>'
        "<p>Valores tirados das gravações. Mudança de direção: a maior nos primeiros 50 ms depois de soltar. "
        "Passo: quanto a carta anda na tela de um quadro para o outro, em larguras dela. Parada: a carta quase não andava "
        "na mão, então não há rumo nem velocidade a continuar.</p>"
        f'<div class="rolar" tabindex="0"><table class="todos"><thead><tr><th '
        f'class="nomes">Gesto</th>{head}</tr>{second}</thead><tbody>{"".join(body)}</tbody></table></div></section>'
    )


def _set(manifest: dict[str, Any], paired: bool) -> str:
    """O que uma gravação sozinha não mostra: se a força e o lado do gesto mudam o voo."""
    pictures = [f for f in manifest["files"] if f["kind"] == "family"]
    if not pictures:
        return ""
    names = {name: f'"{entry["label"]}"' for name, entry in manifest["tracks"].items()}
    names |= {f'slot {entry["slot"]}': entry["slot_name"] for entry in manifest["tracks"].values() if entry["slot"] is not None}
    known = re.compile("|".join(rf"\b{re.escape(name)}\b" for name in sorted(names, key=len, reverse=True)))

    def named(html: str) -> str:
        """Os nomes das gravações e os números dos slots, como o resto da página os chama."""
        return known.sub(lambda match: names[match.group()], html)

    parts = []
    for key, word in VERSIONS:
        if key not in manifest["set"]:
            continue
        found = manifest["set"][key]
        lines = "".join(f"<p>{_prose(note)}</p>" for note in found["notes"])
        lines = f'<details><summary>O que foi medido</summary><div class="texto">{lines}</div></details>' if lines else f'<p>{_prose(found["reason"])}</p>'
        alerts = "".join(_long(item, place=False) for item in found["alerts"])
        title = f'<h3 style="--c:var(--{word})"><i></i>{word.capitalize()}: {_count(len(found["alerts"]))} no conjunto</h3>' if paired else ""
        parts.append(named(f'<div class="alertas">{title}{f"<ul>{alerts}</ul>" if alerts else ""}{lines}{_changes(found["alerts"], place=False)}</div>'))
    return (
        '<section id="conjunto"><div class="titulo"><h2>A força e o lado do gesto mudam o voo?</h2></div>'
        f'{"".join(map(_figure, pictures))}<div class="texto pares">{"".join(parts)}</div></section>'
    )


def build_page(manifest: dict[str, Any], shapes: dict[str, Any], box: str, columns: int) -> str:
    """HTML completo. `shapes`: pontos das rotas de cada gesto, em pixels do jogo; `box`: a janela comum a todas."""
    entries = manifest["tracks"]
    paired = any("before" in e for e in entries.values())
    title = escape(manifest["title"])
    count = f"{len(entries)} gestos gravados" if len(entries) > 1 else "Um gesto gravado"
    versions = ", cada um com o mesmo movimento de dedo nas duas versões do voo" if paired else ""
    keys = [("antes", "antes"), ("depois", "depois")] if paired else [("depois", "carta")]
    legend = "".join(f'<li style="--c:var(--{color})"><i></i>{word}</li>' for color, word in keys + [("dedo", "dedo")])
    tiles = "".join(_tile(name, entry, shapes[name], box) for name, entry in entries.items())
    sections = []
    for name, entry in entries.items():
        mine = [f for f in manifest["files"] if f["track"] == name]
        kinds = {kind: [f for f in mine if f["kind"] == kind] for kind in ("video", "route", "graphs", "compare", "sheet")}
        sections.append(
            f'<section id="{escape(name)}"><div class="titulo"><h2>{escape(entry["label"])}</h2><code>{escape(name)}</code><a '
            f'href="#gestos">Todos os gestos</a></div>'
            f'<div class="lado">{"".join(_movie(f) for f in kinds["video"])}{_alerts(entry)}</div>'
            f'{"".join(_figure(f) for f in kinds["route"])}'
            + _notes(entry)
            + "".join(_figure(f) for f in kinds["graphs"] + kinds["compare"])
            + f'<details><summary>Folhas quadro a quadro ({len(kinds["sheet"])} imagens)</summary><div '
              f'class="folhas">{"".join(_figure(f) for f in kinds["sheet"])}</div></details>'
            f"<details><summary>Os números da passagem e do voo</summary>{_numbers_table(entry)}</details></section>"
        )
    return (
        f'<!doctype html>\n<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
        f"<title>{title}</title><style>{CSS}</style></head><body>"
        f'<header><h1>{title}</h1><p class="abre">{count} do dedo ao pouso{versions}. Cada desenho abaixo é a rota na tela, '
        f'com um ponto por quadro: pontos afastados são saltos que o olho não acompanha.</p><p '
        f'class="juiz">{escape(manifest["judge"])}</p>{_changed(manifest["limits_changed"])}<ul class="cores">{legend}</ul></header>'
        f'<main><nav class="gestos" id="gestos" aria-label="Gestos" '
        f'style="--colunas:{columns}">{tiles}</nav>{_set(manifest, paired)}{_summary(entries, paired)}{"".join(sections)}'
        f'<footer><p>{escape(manifest["judge"])}</p><p>Gerada em {escape(manifest["created"])}. A lista das imagens, com o que cada uma '
        f'mostra, está em <a href="manifest.json">manifest.json</a>.</p></footer></main></body></html>\n'
    )
