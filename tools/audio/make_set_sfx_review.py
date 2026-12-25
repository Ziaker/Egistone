"""Listening page of the three sound kits of Set: docs/art-previews/sons-set-2026-12-24/index.html. Run after set_sfx.py."""
import json
import os

from set_sfx import NAMES, OUT, ROOT

ABOUT = {"a": "Um tambor só, perto do ouvido: couro, madeira e corda. Seco e curto. Ocupa menos espaço nas partidas cheias.",
         "b": "O tambor gigante do deus das tempestades: peles graves, trovão atrás e o ar empurrado pela batida. O mais pesado e o mais longo.",
         "c": "Uma roda de rua: darbuka, palmas, sistro e címbalos de dedo, com repiques entre as batidas. O mais agudo e agitado."}
GROUPS = [("Magia 1: cópia", [("copia_batida", "A baqueta bate no bloco"), ("copia_vira", "Os quatro da diagonal viram cópias")]),
          ("Magia 2: batucada", [("batucada_comeca", "Começa"), ("quebra_pele", "Quebra 1, a pele estoura"), ("quebra_areia", "Quebra 2, a areia pula na pele"), ("quebra_onda", "Quebra 3, a onda sobe e desce"),
                                 ("quebra_eco", "Quebra 4, três batidas que se afastam"), ("quebra_aros", "Quebra 5, os aros giram"), ("batucada_acaba", "Acaba")]),
          ("Magia 3: bloco de tambor", [("tambor_vira", "A pedra vira barril"), ("tambor_batida", "O toque: a batida, e o couro rasga"), ("tambor_match", "Match com o tambor")]),
          ("Magia 4: ritmo", [("ritmo_acende", "O bloco acende")] + [("ritmo_acerto_%d" % i, "Acerto %d" % i) for i in range(1, 6)] + [("ritmo_erro", "Erro"), ("musical_match", "Match com um bloco musical")]),
          ("Maldições do Set como boss", [("boss_batuque", "Cada batida do tambor dele"), ("boss_sinal", "O bloco manda o sinal"), ("boss_pedra", "Virou pedra"), ("boss_baqueta", "A baqueta bate embaixo da coluna"),
                                          ("boss_ordem_1", "Ordem, 1º bloco"), ("boss_ordem_2", "Ordem, 2º bloco"), ("boss_ordem_3", "Ordem, 3º bloco"), ("boss_ordem_certa", "Ordem certa"), ("boss_ordem_errada", "Ordem errada")])]
marks = json.load(open(os.path.join(OUT, "metrics.json"), encoding="utf8"))["marks"]
CSS = """*{box-sizing:border-box}body{margin:0;background:#efe3d3;color:#2c1a16;font:17px/1.55 Georgia,serif}main{max-width:1040px;margin:auto;padding:44px 28px 80px}
h1{font-size:clamp(32px,4.4vw,50px);line-height:1.08;margin:0 0 14px;font-weight:600}h2{font-size:30px;line-height:1.15;margin:56px 0 14px;padding-top:22px;border-top:3px solid #723d33;font-weight:600}
h3{font-size:22px;margin:0 0 6px;font-weight:600}h3 b{color:#fff;background:#723d33;padding:0 11px 2px;margin-right:10px}p{margin:0 0 14px;max-width:70ch}.lead{font-size:20px;line-height:1.5}
.kit{padding:20px 0;border-top:1px solid #cdb59f}.kit:first-of-type{border-top:0}audio{width:100%;display:block;margin:10px 0}
button{font:inherit;color:#2c1a16;background:#fadab0;border:2px solid #723d33;border-radius:4px;min-height:44px;padding:6px 14px;cursor:pointer}button:hover{background:#fde8c8}button:focus-visible{outline:3px solid #d35b3b;outline-offset:2px}
button.on{background:#d35b3b;color:#fff}.jump{display:flex;flex-wrap:wrap;gap:8px}.jump button{font-size:15px}
.row{display:grid;grid-template-columns:minmax(0,1fr) repeat(3,84px);gap:10px;align-items:center;padding:7px 0;border-bottom:1px solid #dcc7b2}.row button{font-weight:600}
@media(max-width:600px){main{padding:28px 16px 60px}.row{grid-template-columns:minmax(0,1fr) repeat(3,52px);gap:6px;font-size:16px}.row button{padding:6px 0}}"""
h = ['<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Sons do Set: três kits</title><style>%s</style></head><body><main>' % CSS,
     '<h1>Sons do Set: três kits</h1><p class="lead">Os sons das quatro magias e das quatro maldições dele. Cada kit tem os mesmos momentos, no mesmo volume, com um tambor diferente. Falta você escolher. Nada disso entrou no jogo.</p>',
     '<h2>Ouça em sequência</h2><p>33 segundos, com a música calma do jogo por baixo. No Ritmo, o quarto toque é um erro de propósito.</p>']
for k in "abc":
    jump = "".join('<button data-seek="%s" data-t="%.1f">%s</button>' % (k, t, n) for n, t in marks)
    h.append('<section class="kit"><h3><b>%s</b>%s</h3><p>%s</p><audio id="s%s" controls preload="metadata" src="audio/%s_cena.wav"></audio><div class="jump">%s</div></section>' % (k.upper(), NAMES[k], ABOUT[k], k, k, jump))
h.append('<h2>Um por um</h2>')
for name, parts in GROUPS:
    h.append('<h3 style="margin-top:30px">%s</h3>' % name)
    for p, label in parts:
        h.append('<div class="row"><span>%s</span>%s</div>' % (label, "".join('<button data-p="%s_%s" aria-label="%s, kit %s">%s</button>' % (k, p, label, k.upper(), k.upper()) for k in "abc")))
h.append('<h2>Tema do Set</h2><p>É o arquivo do seu pacote de 20/12, sem nenhuma mudança: 1:20, 115 BPM. Vai tocar na tela Deuses quando ele estiver em destaque, com as mesmas regras de Rá e Anúbis.</p><audio controls preload="metadata" src="audio/theme_set.mp3"></audio>')
h.append('<h2>Como foram feitos</h2><p>Todos os efeitos são sintetizados do zero, sem gravação de terceiros. Os acertos do Ritmo sobem na mesma escala dos matches. Os graves foram reforçados para não sumirem no alto-falante do celular.</p><p>Gerador: <code>tools/audio/set_sfx.py</code>.</p>')
h.append("""<script>let one=new Audio(),last;const stop=()=>{one.pause();if(last)last.classList.remove('on')};
document.querySelectorAll('[data-p]').forEach(b=>b.onclick=()=>{stop();document.querySelectorAll('audio').forEach(a=>a.pause());one.src='audio/'+b.dataset.p+'.wav';last=b;b.classList.add('on');one.onended=stop;one.play()});
document.querySelectorAll('audio').forEach(a=>a.onplay=()=>{stop();document.querySelectorAll('audio').forEach(o=>o!==a&&o.pause())});
document.querySelectorAll('[data-seek]').forEach(b=>b.onclick=()=>{const a=document.getElementById('s'+b.dataset.seek);a.currentTime=+b.dataset.t;a.play()});</script></main></body></html>""")
open(os.path.join(ROOT, "docs", "art-previews", "sons-set-2026-12-24", "index.html"), "w", encoding="utf8", newline="\n").write("\n".join(h))
