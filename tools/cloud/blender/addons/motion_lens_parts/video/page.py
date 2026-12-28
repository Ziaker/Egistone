"""A página de um vídeo lido: ele tocando sobre a linha do tempo dos desenhos, e cada desenho para clicar. Um arquivo só, sem rede."""
from __future__ import annotations

from html import escape
import json
import os
import re
from typing import Any

from ..throw.evidence_words import accents
from .clip import Clip, _tool, run
from .summary import KINDS, _loose, _n, _pace, _place, compare_text


MOST = 96                                     # quantos desenhos de cada tomada viram imagem
TALL = 720                                    # altura máxima do vídeo na página
COLORS = {"rasgo": "#fab219", "macio": "#c9a3ff", "salto": "#ff7a59", "clarao": "#ffffff", "escuro": "#6d7785", "parada": "#199e70", "tremor": "#e86aa6"}

CSS = """
:root{--bg:#0d1117;--panel:#181d25;--line:#2b323c;--ink:#f0efec;--soft:#b0b6be;--me:#3987e5;color-scheme:dark}
*{box-sizing:border-box;min-width:0}
body{margin:0;background:var(--bg);color:var(--ink);font:1rem/1.5 "Segoe UI",system-ui,-apple-system,Roboto,sans-serif}
main{max-width:84rem;margin:auto;padding:1.6rem max(3vw,1rem) 4rem;display:grid;grid-template-columns:minmax(0,1fr);gap:1.2rem}
h1,h2,h3{font-family:Bahnschrift,"DIN Alternate","Roboto Condensed","Segoe UI",sans-serif;font-weight:600;line-height:1.15;margin:0;overflow-wrap:anywhere}
h1{font-size:clamp(1.7rem,4vw,2.6rem)}h2{font-size:1.5rem;margin-top:1.6rem}h3{font-size:1.1rem}
p,li{max-width:70ch;margin:0;color:var(--soft)}ul{margin:0;padding-left:1.2em}b{color:var(--ink);font-weight:600}
.dois{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,22rem),1fr));gap:1rem}
figure{margin:0;display:grid;gap:.4rem;align-content:start}figcaption{color:var(--soft)}
video{display:block;width:100%;max-height:62vh;background:#000;border-radius:6px}
.tomada{display:grid;grid-template-columns:minmax(0,1fr);gap:.8rem}
.barra{display:flex;flex-wrap:wrap;gap:.5rem;align-items:center}
button{font:inherit;color:var(--ink);background:var(--panel);border:1px solid var(--line);border-radius:6px;min-height:2.75rem;min-width:2.75rem;padding:.3rem .9rem;cursor:pointer}
button[aria-pressed=true]{border-color:var(--me);background:#1c3a5c}
button:focus-visible,.d:focus-visible{outline:3px solid var(--me);outline-offset:2px}
.onde{color:var(--soft);font-variant-numeric:tabular-nums;margin-left:auto}
canvas{display:block;width:100%;height:120px;background:var(--panel);border-radius:6px;cursor:pointer;touch-action:pan-y}
.legenda{display:flex;flex-wrap:wrap;gap:.3rem 1.2rem;color:var(--soft);font-size:.95rem}
.legenda i{display:inline-block;width:.75em;height:.75em;border-radius:2px;margin-right:.4em;background:var(--c)}
.desenhos{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(9.5rem,30vw),1fr));gap:.5rem}
.d{padding:0;border:2px solid var(--c,var(--line));border-radius:6px;overflow:hidden;background:var(--panel);display:grid;text-align:left;min-height:0;align-content:start}
.d img{display:block;width:100%;height:auto}.d span{padding:.2rem .45rem .3rem;font-size:.86rem;line-height:1.3;color:var(--soft)}.d span b{font-size:1rem}
.d.agora{outline:3px solid var(--me);outline-offset:0}
.curvas{height:180px;cursor:default}
"""

JS = """
const D=__DATA__,$=(s,e=document)=>[...e.querySelectorAll(s)],ink='#f0efec',soft='#8a929d';
$('.tomada').forEach((el,k)=>{
 const v=$('video',el)[0],c=$('canvas',el)[0],s=D.shots[k],fps=D.fps,ds=s.drawings,x0=s.frame,n=s.end_frame-s.frame+1,cards=$('.d',el),where=$('.onde',el)[0];
 const lag=s.cycle?s.cycle.drawings:0,top=Math.max(...ds.map(d=>d.changed),.01);
 const kind=ds.map(()=>'');s.events.forEach(e=>{for(let i=e.first;i<=e.last;i++)if(!kind[i]||e.kind!='parada')kind[i]=e.kind});
 const find=f=>{let i=ds.findIndex(d=>d.frame>f);return(i<0?ds.length:i||1)-1};
 let now=-1;
 function draw(){
  const r=devicePixelRatio||1,w=c.clientWidth,h=c.clientHeight;if(!w)return;
  if(c.width!=Math.round(w*r)){c.width=Math.round(w*r);c.height=Math.round(h*r)}
  const g=c.getContext('2d');g.setTransform(r,0,0,r,0,0);g.clearRect(0,0,w,h);
  const X=f=>(f-x0)/n*w,base=h-20;
  ds.forEach((d,i)=>{const a=X(d.frame),b=X(d.frame+d.hold),t=Math.max(3,d.changed/top*(base-10));
   if(i==now){g.fillStyle='#1c3a5c';g.fillRect(a,0,Math.max(b-a,2),base)}
   g.fillStyle=kind[i]?D.colors[kind[i]]:(i==now?'#8cc1ff':'#3987e5');g.fillRect(a,base-t,Math.max(b-a-(b-a>3?1:0),1),t)});
  if(lag){g.strokeStyle='#ffffff55';for(let i=lag;i<ds.length;i+=lag){const a=Math.round(X(ds[i].frame))+.5;g.beginPath();g.moveTo(a,0);g.lineTo(a,base);g.stroke()}}
  g.fillStyle=soft;g.font='12px Segoe UI,system-ui,sans-serif';g.textBaseline='alphabetic';
  const each=[.1,.2,.5,1,2,5,10].find(q=>n/fps/q*56<w)||20;
  for(let q=Math.ceil(x0/fps/each-1e-6)*each;q<(x0+n)/fps-.2*each;q+=each)g.fillText((+q.toFixed(2)+'').replace('.',',')+' s',X(q*fps)+2,h-5);
 }
 function show(){const f=Math.floor(v.currentTime*fps+.01)+x0,i=find(f);if(i==now)return;now=i;const d=ds[i];
  where.textContent='Desenho '+(i+1)+(lag?' ('+(i%lag+1)+' da volta)':'')+' de '+ds.length+', quadro '+d.frame+(d.hold>1?' a '+(d.frame+d.hold-1):'');
  cards.forEach((q,j)=>q.classList.toggle('agora',j==(lag&&cards.length<=lag?i%lag:i)));draw()}
 const go=i=>{v.pause();i=Math.max(0,Math.min(ds.length-1,i));v.currentTime=(ds[i].frame-x0+.5)/fps};
 c.onclick=e=>{const b=c.getBoundingClientRect();go(find(x0+(e.clientX-b.left)/b.width*n))};
 cards.forEach((q,j)=>q.onclick=()=>go(j));
 const play=$('[data-a=toca]',el)[0];play.onclick=()=>v.paused?v.play():v.pause();v.onplay=v.onpause=()=>play.textContent=v.paused?'Tocar':'Pausar';
 $('[data-a=volta]',el)[0].onclick=()=>go(now-1);$('[data-a=vai]',el)[0].onclick=()=>go(now+1);
 $('[data-v]',el).forEach(b=>b.onclick=()=>{v.playbackRate=v.defaultPlaybackRate=+b.dataset.v;$('[data-v]',el).forEach(o=>o.setAttribute('aria-pressed',o==b))});
 (function tick(){show();requestAnimationFrame(tick)})();new ResizeObserver(draw).observe(c);v.onseeked=()=>{now=-1;show()};
});
const C=D.compare,cv=$('.curvas')[0];
if(cv)new ResizeObserver(()=>{const r=devicePixelRatio||1,w=cv.clientWidth,h=cv.clientHeight,g=cv.getContext('2d');cv.width=w*r;cv.height=h*r;g.setTransform(r,0,0,r,0,0);
 const line=(y,col)=>{const m=Math.max(...y,1e-6);g.beginPath();y.forEach((q,i)=>g.lineTo((i+.5)/y.length*w,h-24-q/m*(h-40)));g.strokeStyle=col;g.lineWidth=2.5;g.lineJoin='round';g.stroke()};
 line(C.curves[0],'#f0efec');line(C.curves[1],'#3987e5');g.font='13px Segoe UI,system-ui,sans-serif';g.fillStyle=soft;g.fillText('come\\u00e7o',4,h-6);g.textAlign='right';g.fillText('fim',w-4,h-6);
 C.events.forEach(e=>{g.fillStyle=D.colors[e.kind];g.fillRect(e.at*w-2,2,4,h-26)});
 C.extra.forEach(e=>{g.strokeStyle=D.colors[e.kind];g.lineWidth=2;g.setLineDash([4,4]);g.beginPath();g.moveTo(e.at*w,2);g.lineTo(e.at*w,h-24);g.stroke();g.setLineDash([])});
}).observe(cv);
"""


def _words(text: str) -> str:
    return escape(accents(re.sub(r"(?<=\d)\.(?=\d)", ",", text)))


def _movie(clip: Clip, shot: dict[str, Any], path: str) -> None:
    """A tomada em H.264 com todo quadro inteiro: assim a página para no desenho certo."""
    x, y, w, h = shot["area"]
    first = shot["frame"] / clip.fps
    piece = Clip(clip.path, clip.width, clip.height, clip.fps, first, (shot["end_frame"] - shot["frame"] + 1) / clip.fps)
    scale = min(TALL / h, 1.0) if h >= 240 else min(TALL / h, 960 / w, 2.0)
    size = max(round(w * scale / 2), 1) * 2, max(round(h * scale / 2), 1) * 2
    run([_tool("ffmpeg"), "-v", "error", "-y", *piece.source(), "-vf", f"{piece.filters((x, y, w, h), None)},scale={size[0]}:{size[1]}:flags=lanczos", "-an",
         "-c:v", "libx264", "-g", "1", "-crf", "18", "-preset", "veryfast", "-pix_fmt", "yuv420p", "-movflags", "+faststart", path])


def _pictures(clip: Clip, shot: dict[str, Any], folder: str, stem: str) -> list[str]:
    """Uma imagem por desenho: os da primeira volta, ou os primeiros da tomada."""
    count = min(shot["cycle"]["drawings"] if shot["cycle"] else len(shot["drawings"]), MOST)
    frames = [d["frame"] - shot["frame"] for d in shot["drawings"][:count]]
    piece = Clip(clip.path, clip.width, clip.height, clip.fps, shot["frame"] / clip.fps, (frames[-1] + 1.0) / clip.fps)
    chosen = "+".join(f"eq(n\\,{i})" for i in frames)
    run([_tool("ffmpeg"), "-v", "error", "-y", *piece.source(), "-vf", f"{piece.filters(tuple(shot['area']), None)},select={chosen},scale=360:-2:flags=area",
         "-fps_mode", "passthrough", "-q:v", "4", "-start_number", "1", os.path.join(folder, f"{stem}_%03d.jpg")])
    return [f"{stem}_{i + 1:03d}.jpg" for i in range(count)]


def _card(number: int, drawing: dict[str, Any], kind: str, path: str, fps: float) -> str:
    color = f' style="--c:{COLORS[kind]}"' if kind else ""
    word = f"<br>{_words(KINDS[kind][0])}" if kind else ""
    hold = drawing["hold"]
    return (f'<button class="d"{color}><img src="{escape(path)}" loading="lazy" alt="Desenho {number}"><span><b>{number}</b> '
            f'{hold} quadro{"s" if hold > 1 else ""}, {_n(1000 * hold / fps, 0)} ms{word}</span></button>')


def _shot(number: int, shot: dict[str, Any], movie: str, pictures: list[str], fps: float, alone: bool) -> str:
    kinds = {}
    for event in shot["events"]:
        for i in range(event["first"], event["last"] + 1):
            if event["kind"] != "parada" or i not in kinds:
                kinds[i] = event["kind"]
    lines = []
    for part in shot["sections"]:
        turn = f"; uma volta dura <b>{_words(_n(part['cycle_s']))} s</b>" if part["cycle_s"] else ""
        lines.append(f"<li>A partir de {_words(_n(part['time_s']))} s: {_words(_pace(part))}{turn}</li>")
    if shot["cycle"]:
        lines.append(f"<li>O movimento se repete a cada <b>{shot['cycle']['drawings']} desenhos</b></li>")
    for group in shot["each_cycle"]:
        lines.append(f"<li>Em toda volta: <b>{_words(KINDS[group['kind']][0])}</b>, {_words(_place(group))}</li>")
    loose = _loose(shot)
    lines += [f"<li>{_words(_n(e['time_s']))} s: <b>{_words(KINDS[e['kind']][0])}</b>, {_n(e['lasts_s'] * 1000, 0)} ms</li>" for e in loose[:12]]
    if len(loose) > 12:
        lines.append(f"<li>E mais {len(loose) - 12}, marcados na linha do tempo</li>")
    legend = "".join(f'<span style="--c:{COLORS[k]}"><i></i>{_words(KINDS[k][0].capitalize())}: {_words(KINDS[k][1])}</span>' for k in KINDS if k in set(kinds.values()))
    cards = "".join(_card(i + 1, shot["drawings"][i], kinds.get(i, ""), path, fps) for i, path in enumerate(pictures))
    what = "Os desenhos de uma volta" if shot["cycle"] else "Os desenhos" if len(pictures) == len(shot["drawings"]) else f"Os primeiros {len(pictures)} desenhos, de {len(shot['drawings'])}"
    title = "" if alone else f"<h2>Tomada {number}</h2>"
    speed = "".join(f'<button data-v="{v}" aria-pressed="{str(v == "1").lower()}">{w}</button>' for v, w in (("1", "Normal"), (".5", "Metade"), (".25", "Um quarto")))
    return (
        f'{title}<section class="tomada"><video src="{escape(movie)}" muted loop autoplay playsinline preload="auto"></video><canvas aria-label="Linha do tempo dos desenhos"></canvas>'
        f'<div class="barra"><button data-a="toca">Pausar</button><button data-a="volta" aria-label="Desenho anterior">&#9664;</button>'
        f'<button data-a="vai" aria-label="Próximo desenho">&#9654;</button>{speed}<span class="onde"></span></div>'
        f'<p>Cada barra é um desenho. A largura é o tempo dele na tela, e a altura, quanto a imagem mudou.{" As linhas claras separam as voltas." if shot["cycle"] else ""} Clique para ir até ele.</p>'
        f'<div class="legenda">{legend}</div><ul>{"".join(lines)}</ul><h3>{what}</h3><div class="desenhos">{cards}</div></section>'
    )


def write_page(items: list[tuple[Clip, dict[str, Any]]], folder: str, compared: dict[str, Any] | None = None) -> str:
    """Grava a página e tudo o que ela usa. Com dois vídeos, o primeiro é a referência."""
    os.makedirs(folder, exist_ok=True)
    paths = []
    for side, (clip, data) in enumerate(items):
        parts = []
        for number, shot in enumerate(data["shots"], 1):
            stem = f"{'abcdef'[side]}{number}"
            _movie(clip, shot, os.path.join(folder, f"{stem}.mp4"))
            parts.append(_shot(number, shot, f"{stem}.mp4", _pictures(clip, shot, folder, stem), data["fps"], len(data["shots"]) == 1))
        name = "index.html" if side == 0 else "o_seu.html"
        title = os.path.basename(data["file"])
        head = f"<h1>{escape(title)}</h1><p>{_words(_n(data['fps']))} quadros por segundo, de {_words(_n(data['start_s']))} a {_words(_n(data['start_s'] + data['seconds']))} s.</p>"
        if compared and side == 0:
            lines = "".join(f"<li>{_words(line.strip())}</li>" for line in compare_text(compared).splitlines()[1:])
            head += (f'<h2>Contra {escape(os.path.basename(items[1][1]["file"]))}</h2><ul>{lines}</ul><canvas class="curvas" aria-label="O ritmo dos dois vídeos"></canvas>'
                     f'<p>Quanto a imagem muda ao longo do movimento. Clara: a referência. Azul: o outro vídeo. Barra cheia: acontecimento da referência; tracejada: só do outro.</p>'
                     f'<p><a href="o_seu.html" style="color:inherit">Abrir a leitura do outro vídeo</a></p>')
        script = JS.replace("__DATA__", json.dumps({"fps": data["fps"], "shots": data["shots"], "colors": COLORS, "compare": compared}).replace("</", "<\\/"))
        path = os.path.abspath(os.path.join(folder, name))
        with open(path, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(f'<!doctype html>\n<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
                         f"<title>{escape(title)}</title><style>{CSS}</style></head><body><main>{head}{''.join(parts)}</main><script>{script}</script></body></html>\n")
        paths.append(path)
    return paths[0]
