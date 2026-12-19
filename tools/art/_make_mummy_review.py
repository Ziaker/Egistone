import json
import os

BASE = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\docs\art-previews\mummy-block-2026-12-16"

OPTIONS = {
    1: {"nome": "Abrigo", "sub": "O enfaixado clássico",
        "conceito": "Um bloco-pacote limpo em faixas largas de linho carmesim cruzadas na diagonal. Duas faixas vivas dão a volta no bloco e saem como pontas livres (uma de cada lado), mais uma ponta no topo. Os olhos de brasa aparecem numa fenda escura entre as faixas. Leitura: o bloco negativo 'básico' da família, silhueta mais próxima de um quadrado enfaixado.",
        "forca": "Leitura mais imediata como bloco e como múmia; poucos elementos, silhueta limpa."},
    2: {"nome": "Sarcófago", "sub": "Máscara dourada + capuz nemes",
        "conceito": "Um bloco com máscara funerária de cartonnage em ouro batido (rosto, nariz, boca, olhos de kohl com íris de brasa, sobrancelhas), lápis dourados no lugar das orelhas, gola usekh dourada e um capuz vermelho com três listras douradas/oxblood. Duas faixas vivas saem dos lados como braços e chegam a cruzar na frente da máscara; uma ponta sobe atrás do capuz.",
        "forca": "Maior presença de personagem e o detalhe mais rico (ouro sobre vermelho); mais distinto do bloco comum."},
    3: {"nome": "Casulo", "sub": "Casulo vivo e caótico",
        "conceito": "O bloco quase submerso em faixas: uma faixa vertical de 'pacote' cruza o topo, as faixas de base são mais inclinadas e irregulares, três faixas rastejantes contornam o corpo em diagonais diferentes e quatro antenas/pontas de faixa saem em direções variadas (laterais, topo e fundo das costas). Os olhos espreitam numa fenda deslocada.",
        "forca": "O mais 'vivo' e ameaçador; mais pontas se mexendo ao mesmo tempo."},
}

PILLARS = [("timing", "Timing & Spacing"), ("arcs_overlap", "Arcos & Overlap"),
           ("contacts_weight", "Contatos & Peso"), ("rig_hygiene", "Higiene do Rig")]


def esc(s):
    return str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def option_section(n):
    s = json.load(open(os.path.join(BASE, "ml_option%d" % n, "summary.json"), encoding="utf-8"))
    a = json.load(open(os.path.join(BASE, "audit_option%d.json" % n), encoding="utf-8"))
    o = OPTIONS[n]
    base, pol = s["base"], s["polished"]
    log = s.get("optimizer_log", {})
    steps = log.get("steps", [])
    accepted = [x for x in steps if x.get("accepted")]
    rejected = [x for x in steps if not x.get("accepted")]
    fixes_html = ""
    for x in accepted:
        fr = x.get("frame_range", [0, 0])
        ft = "f%d" % fr[0] if fr[0] == fr[1] else "f%d-%d" % (fr[0], fr[1])
        fixes_html += ("<li><code>%s</code> em <b>%s</b> (%s): Score %.2f → %.2f (%+.2f pts) — passo %d</li>"
                       % (esc(x.get("fix_id")), esc(x.get("bone")), ft, x.get("score_before", 0), x.get("score_after", 0),
                          x.get("score_after", 0) - x.get("score_before", 0), x.get("step", 0)))
    pillars_html = ""
    for key, label in PILLARS:
        b = base["categories"].get(key, {}).get("score", 0)
        p = pol["categories"].get(key, {}).get("score", 0)
        pillars_html += "<tr><td>%s</td><td>%.1f</td><td>%.1f</td><td>%d</td></tr>" % (
            label, float(b), float(p), pol["categories"].get(key, {}).get("issues", 0))
    kinds_txt = " · ".join("%s %d" % (k, v) for k, v in sorted(base.get("kinds", {}).items(), key=lambda kv: -kv[1]))
    checks = a["checks"]
    def ck(v):
        return '<span class="ok">✔</span>' if v else '<span class="bad">✘</span>'
    st = s["stats"]
    return f"""
<section id="opt{n}">
  <h2>Opção {n} — {o['nome']} <small>{o['sub']}</small></h2>
  <p class="lead">{o['conceito']}</p>
  <p class="note"><b>Por que escolher:</b> {o['forca']}</p>
  <div class="duo">
    <figure>
      <video src="opt{n}_final_loop.mp4" controls autoplay loop muted playsinline></video>
      <figcaption><b>Animação final</b> (4 s em loop, 2 voltas) — Action <code>{esc(s.get('final_action'))}</code> (resultado do Motion Lens), 720×720, 30 fps.</figcaption>
    </figure>
    <figure>
      <video src="opt{n}_process.mp4" controls playsinline preload="metadata"></video>
      <figcaption><b>Vídeo do processo de animação:</b> base procedural → análise Motion Lens ({base['score']:.1f}/100, {base['issue_count']} alertas) → otimização em loop fechado ({len(accepted)} fixes aceitos) → Score {pol['score']:.1f}/100 → animação final.</figcaption>
    </figure>
  </div>
  <div class="grid3">
    <figure><img src="contact_opt{n}.png" alt="Contact sheet opção {n}"><figcaption>Frames da animação final (f001–f120): 0–2 s calmo, 2–4 s alerta (chacoalha e recolhe).</figcaption></figure>
    <figure><img src="ml_option{n}/motion_lens_graphs.png" alt="Gráficos Motion Lens opção {n}"><figcaption>Motion Lens — curvas de velocidade, altura e energia (o salto no meio é a virada para o alerta).</figcaption></figure>
    <figure><img src="ml_option{n}/motion_lens_contact_sheet.png" alt="Contact sheet Motion Lens opção {n}"><figcaption>Motion Lens — contact sheet de vistas (frente, lado, topo) gerada pelo addon.</figcaption></figure>
  </div>
  <div class="stats">
    <table>
      <tr><th>Motion Lens</th><td>perfil STYLIZED_CARTOON · rig {esc(base['rig_type'])} · chão {s['ground_z']:.3f} m</td></tr>
      <tr><th>Score</th><td><b>{base['score']:.1f}</b> → <b class="gold">{pol['score']:.1f}</b> / 100 &nbsp; ({base['issue_count']} → {pol['issue_count']} alertas)</td></tr>
      <tr><th>Fixes aceitos</th><td><ul>{fixes_html or '<li>nenhum</li>'}</ul><small>{len(steps)} tentativas; {len(rejected)} rejeitados pelo gate.</small></td></tr>
      <tr><th>Alertas base</th><td>{esc(kinds_txt)}</td></tr>
      <tr><th>Modelo</th><td>{st['tris']} tris (teto 4.000 {ck(checks['total_tris_under_4000'])}) · {st['meshes']} malhas · {st['bones']} ossos · bounds {st['bounds_min']} → {st['bounds_max']}</td></tr>
      <tr><th>Auditoria</th><td>rotação zero {ck(checks['all_rot_zero'])} · escala 1 {ck(checks['all_scale_one'])} · partes conectadas ao bloco {ck(checks['all_attached_to_block'])} · armature identidade {ck(checks['armature_identity'])}</td></tr>
      <tr><th>Pilares</th><td><table class="mini"><tr><th>Pilar</th><th>Base</th><th>Final</th><th>Alertas finais</th></tr>{pillars_html}</table></td></tr>
      <tr><th>Evidências</th><td><a href="ml_option{n}/motion_lens_report.html">dashboard HTML Motion Lens</a> · <a href="ml_option{n}/report_base.txt">relatório base</a> · <a href="ml_option{n}/report_final.txt">relatório final</a> · <a href="ml_option{n}/optimizer_log.json">log do otimizador</a> · <a href="ml_option{n}/motion_lens_silhouette_sheet.png">silhuetas</a> · <a href="ml_option{n}/motion_lens_skeleton_sheet.png">esqueleto</a> · <a href="audit_option{n}.json">auditoria JSON</a></td></tr>
      <tr><th>Arquivos</th><td><code>option{n}.blend</code> · <code>option{n}_base.blend</code> · <code>opt{n}_final.mp4</code> · <code>opt{n}_final_loop.mp4</code> · <code>opt{n}_process.mp4</code> · <code>opt{n}_calm.png</code> · <code>opt{n}_warn.png</code> · <code>opt{n}_alert.png</code> · <code>audit_option{n}.json</code></td></tr>
    </table>
  </div>
</section>
"""


def main():
    sections = "\n".join(option_section(n) for n in (1, 2, 3))
    hud_section = """
<h2>Previsão HUD e anúncios — cores dos blocos</h2>
<p class="note">Widgets no topo direito: <code>apep_widget</code> agora em <b>pedra</b> (slab <code>granite</code>, ponto de rocha <code>8a8a86</code>, texto creme, borda clara pulsante no urgente) e <code>mummy_widget</code> logo abaixo nas <b>cores do bloco vermelho</b> (slab <code>crimson</code>, círculo vermelho <code>c8372b</code>, barra âmbar e borda dourada pulsante ≤ 3 s), com <code>MÚMIA ×N</code> / <code>MUMMY ×N</code> mostrando a quantidade exata da próxima onda. Ondas: ×1 na primeira, depois 1 + fase/2 limitado a 3; intervalo 38 − 2×fase (piso 20 s); primeira após 22 s de timer, ativo a partir da fase 2 ou 20 s de run (valores ajustáveis em <code>Data</code>). Os <b>anúncios</b> (<code>_banner</code>) agora usam as cores do bloco — <code>MÚMIAS VERMELHAS!</code> em <code>crimson</code> e <code>APEP ATACA! ESCAMAS CAINDO</code> em <code>granite</code> — e foram reposicionados para cima, logo abaixo do HUD (y=228), fora do meio do tabuleiro (veja o gameplay real abaixo). Capturas via <code>tests/probe_mummy_hud.gd</code> — aguardando julgamento do criador.</p>
<div class="grid3">
  <figure><img src="hud/mummy_hud_normal_widgets.png" alt="Widgets HUD em contagem normal"><figcaption>Contagem normal (fase 2): APEP ×2 em pedra (granite) e <b>MÚMIA ×1</b> em vermelho carmesim.</figcaption></figure>
  <figure><img src="hud/mummy_hud_urgent_widgets.png" alt="Widgets HUD no aviso urgente"><figcaption>Aviso urgente (≤ 3 s, fase 4): <b>MÚMIA ×3</b> com borda dourada pulsante e APEP ×3 com borda clara; ambos nas cores dos seus blocos.</figcaption></figure>
  <figure><img src="hud/mummy_hud_normal_full.png" alt="HUD completo do jogo"><figcaption>HUD completo no probe: posição dos dois widgets no topo direito.</figcaption></figure>
</div>
"""
    ingame_section = """
<h2>No jogo — bloco da múmia esculpido no Blender + gameplay real (Godot 4.7)</h2>
<p class="note"><b>Mesmo pipeline dos outros blocos:</b> as versões em GLB foram recusadas porque o cubo 3D não encaixava no visual do tabuleiro. O bloco em jogo agora é um Egistone feito no Blender 5.2.2 pelo mesmo caminho de <code>tools/art/stones_blender.py</code>: bloco de pedra calcária com o mesmo corte (1 × 0,46 × 1, chanfro 0,028, remesh voxel 0,0045, lascas nos cantos), <b>~90% da face coberta por 8 faixas de linho carmesim sobrepostas e cruzadas em direções variadas</b> (rasas, íngremes e quase verticais, larguras e bordas orgânicas) — alternando vermelho vivo e oxblood profundo, com lábio enrolado, sombra projetada sobre a camada de baixo, pregas, fios de linho, vincos de tinta e pontos de bainha —, fenda escura afundada e <b>olhos de brasa</b> com pupila em fenda → <b>malha baixa de 3.400 tris (1.702 vértices) decimada do alto polimento de 381.900 tris</b> — as camadas de faixa, lábios, vincos, fenda e olhos ficam na geometria exportada, não só no normal map; bounds no footprint dos blocos irmãos (x −0,502..0,502 · altura −0,506..0,506, como sun/scale ±0,507) e o pano avança só +0,022 na profundidade à frente do bloco → <b>bake Cycles 512²</b> (albedo, normal, fx) → OBJ <code>assets/art/stones/stone_mummy.obj</code> (287 KB). Em jogo usa exatamente o mesmo <code>stone_piece</code> shader, contorno e FX (flash, heat, glow, alarm, estilhaços) de todos os blocos — mesmo tamanho, mesmo alinhamento, mesma luz. As faixas “vivas” ficam no próprio bloco: leve respiração/balanço, tremor 2–4 s antes da troca automática, e os olhos brasam pelo canal R do fx (pulsando devagar e acesos no alerta). A carta <b>Clepsidra</b> teve o texto encurtado para <i>“Janela da Sequência +1 s por cópia (máx. 5 s).”</i> e não vaza mais da carta; banners carmesim (múmia) e pedra (Apep) acima do tabuleiro. Aguardando seu julgamento.</p>
<div class="duo">
  <figure><img src="ingame/mummy_tile_blender_row.png" alt="Render Blender: sun, scarab, mummy, eye e scale lado a lado"><figcaption><b>Render Blender (Cycles)</b> — a múmia entre os blocos irmãos (sol, escaravelho, olho e a pedra do Apep): mesmo corte de pedra, mesmas lascas, mesma pintura e mesmo relevo. O bloco da múmia é o terceiro.</figcaption></figure>
  <figure><img src="ingame/mummy_tile_blender_closeup.png" alt="Close-up Blender do bloco da múmia"><figcaption><b>Close-up 3/4 no Blender:</b> faixas carmesim em relevo com dobras e lábios, vincos de tinta e pontos de bainha esculpidos, fenda afundada e olhos de brasa incrustados; bordas de calcário lascado.</figcaption></figure>
</div>
<div class="duo">
  <figure><img src="ingame/mummy_tile_geometry_clay.png" alt="Clay render da geometria exportada"><figcaption><b>Clay render só da geometria exportada (3.400 tris, sem albedo/normal):</b> as camadas de faixa, lábios, vincos, fenda e olhos são malha modelada de verdade, dentro do bloco.</figcaption></figure>
  <figure><img src="ingame/mummy_tile_masks_preview.png" alt="Prévia das máscaras do tile"><figcaption><b>Máscaras 1024²</b> que dirigem escultura e pintura: pano, tons das faixas, tinta, olhos de brasa e perfil de relevo.</figcaption></figure>
</div>
<div class="duo">
  <figure><img src="ingame/mummy_in_game_zoom.png" alt="Zoom do bloco da múmia em jogo"><figcaption><b>O mesmo bloco em jogo</b> (zoom do frame 250 do vídeo): ao lado dos blocos de olho, escaravelho, sol e pirâmide, com o mesmo tamanho, borda, luz e contorno — faixas de linho carmesim cruzadas em várias direções cobrindo ~90% da face, vincos e olhos de brasa na fenda escura.</figcaption></figure>
  <figure><img src="ingame/mummy_in_game_block.png" alt="Múmia no tabuleiro"><figcaption><b>No tabuleiro (Fase 2):</b> a múmia vermelha ocupa a célula exatamente como qualquer pedra; HUD mostra MÚMIA ×2 em carmesim e APEP ×2 em pedra.</figcaption></figure>
</div>
<div class="stats">
  <table>
    <tr><th>Modelo em jogo</th><td>3.400 tris · 1.702 vértices · 3.349 faces (alto polimento 381.900 tris decimado; faixas em relevo na malha) · bloco 1 × 0,46 × 1 · bounds x −0,502..0,502 · altura −0,506..0,506 · pano +0,022 à frente (sem vazar da célula) · <code>assets/art/stones/stone_mummy.obj</code> (287 KB) · mapas 512² <code>stone_mummy_albedo/normal/fx.png</code></td></tr>
    <tr><th>Pintura / relevo</th><td>faixas 0,02→1 em <code>#6f1814</code> → <code>#cf4b2e</code> (8 faixas cruzadas em direções variadas, tons 0,84 / 0,16 / 0,90 / 0,22 / 0,80 / 0,28 / 0,88 / 0,20 + gradiente, lábio +0,36, sombra −0,44, pregas/fios/trama; cobertura medida 89,6%) · face <code>#4c100e</code> · tinta <code>#1b0908</code> (vincos, fenda, pupilas, pontos) · brasa <code>#d9822a</code> → <code>#ffdf85</code> · 5 máscaras 1024²: <code>glyph_mummy.png</code> (pano), <code>_tone</code> (tom/listras), <code>_ink</code>, <code>_detail</code> (brasa), <code>_relief</code> (altura esculpida) — geradas por <code>tools/art/mummy_glyph_masks.py</code>; prévia em <code>ingame/mummy_tile_masks_preview.png</code></td></tr>
    <tr><th>Fx map</th><td>R = máscara dos olhos de brasa (brilham em <code>glow</code>/<code>heat</code>) · G = cobertura de pintura (gilded/heat) · B = AO; mesma leitura do shader dos outros blocos</td></tr>
    <tr><th>Vida em jogo</th><td>respiração/balanço suave (rotação ±0,014 rad, escala ±0,9%) · tremor 2–4 s antes da troca automática · olhos de brasa pulsando pelo <code>glow</code> e acesos no alerta · UI de chacoalho/queda/quebra/FX do tabuleiro</td></tr>
    <tr><th>Blender</th><td><code>tools/art/mummy_stone_blender.py</code> (escultura de alto polimento + bake Cycles + export OBJ + renders de estúdio) · <code>tools/art/mummy_glyph_masks.py</code> (máscaras)</td></tr>
  </table>
</div>
<div class="duo">
  <figure class="tall"><video src="ingame/ingame_red_mummy.mp4" controls autoplay loop muted playsinline></video><figcaption><b>Red mummy no jogo (20 s):</b> HUD MÚMIA ×1 → banner carmesim MÚMIAS VERMELHAS! (mais acima) → bloco da múmia cai do céu → 2 s chacoalha → 4 s troca sozinho → 5 cliques quebra em estilhaços carmesim → onda ×2 → match encostado remove → magia destrói → onda do Apep com banner de pedra e HUD granite.</figcaption></figure>
  <figure class="tall"><video src="ingame/ingame_clepsidra.mp4" controls autoplay loop muted playsinline></video><figcaption><b>Clepsidra no jogo (24 s):</b> carta com o texto curto (sem vazamento) oferecida na Fase II → escolhida 3 vezes → barra SEQUÊNCIA com janela 3 s, 4 s e 5 s → com 3 cópias ela deixa de ser oferecida.</figcaption></figure>
</div>
<div class="grid4">
  <figure><img src="ingame/mummy_in_game_hud.png" alt="HUD no jogo"><figcaption>HUD real do jogo: APEP ×2 em pedra e MÚMIA ×1 vermelha no topo direito, urgentes.</figcaption></figure>
  <figure><img src="ingame/mummy_in_game_banner.png" alt="Banner e mummy caindo"><figcaption>Onda chegando: banner carmesim MÚMIAS VERMELHAS! mais acima e o bloco da múmia caindo do céu.</figcaption></figure>
  <figure><img src="ingame/mummy_in_game_block.png" alt="Mummy no tabuleiro"><figcaption>Múmia vermelha no tabuleiro: bloco esculpido no Blender, idêntico em tamanho e acabamento às pedras vizinhas.</figcaption></figure>
  <figure><img src="ingame/mummy_in_game_zoom.png" alt="Zoom no bloco múmia"><figcaption>Zoom no bloco em jogo: faixas de linho carmesim cruzadas em várias direções cobrindo ~90% da face, vincos, fenda escura e olhos de brasa (3.400 tris na geometria: faixas em relevo de verdade).</figcaption></figure>
  <figure><img src="ingame/mummy_in_game_two.png" alt="Duas múmias caindo"><figcaption>Onda MÚMIA ×2 caindo (banner + dois blocos vermelhos no topo).</figcaption></figure>
  <figure><img src="ingame/apep_in_game_banner.png" alt="Banner do Apep em pedra"><figcaption>Apep: banner APEP ATACA! ESCAMAS CAINDO em pedra (granite), mais acima, com HUD APEP em pedra e as rochas caindo.</figcaption></figure>
  <figure><img src="ingame/clep_cards.png" alt="Carta Clepsidra"><figcaption>Fase II: uma relíquia — Clepsidra com o texto curto, sem vazar da carta.</figcaption></figure>
  <figure><img src="ingame/clep_seq3.png" alt="Sequência 3 s no jogo"><figcaption>Clepsidra 1/3: barra SEQUÊNCIA ×1 com janela efetiva de 3 s.</figcaption></figure>
  <figure><img src="ingame/clep_seq5.png" alt="Sequência 5 s no jogo"><figcaption>Clepsidra 3/3: janela efetiva de 5 s; depois das 3 cópias não é mais oferecida.</figcaption></figure>
</div>
<h3>Vídeo dedicado: 2 múmias vermelhas funcionando juntas no jogo (25,4 s)</h3>
<p class="note">Gravação real (Movie Maker do Godot, 30 fps, 450×800) do cenário de probe <code>ingame_two_mummies</code> em <code>game_3d.probe_scenario</code>. As duas múmias caem juntas na mesma onda MÚMIA ×2 e mostram o ciclo completo em jogo: HUD MÚMIA ×2 → banner carmesim MÚMIAS VERMELHAS! → as duas caem do céu → as duas chacoalham a partir do 2º s → cada uma troca sozinha com um vizinho ortogonal no 4º s (a da esquerda desce; a da direita anda para o lado) → 5 cliques na da esquerda quebram em estilhaços → a outra continua, chacoalha e troca sozinha de novo → match de 3 encostado (linha vizinha) remove a segunda (+30) → nova onda MÚMIA ×2 cai com as duas juntas → uma magia destrói as duas de uma vez. <b>Arquivo:</b> <code>ingame/ingame_two_mummies.mp4</code> (763 quadros). O vídeo anterior do red mummy foi regravado com a legenda corrigida (sem “arte-placeholder”). Aguardando seu julgamento.</p>
<div class="duo">
  <figure class="tall"><video src="ingame/ingame_two_mummies.mp4" controls autoplay loop muted playsinline></video><figcaption><b>2 múmias no jogo (25,4 s):</b> as duas caem juntas, chacoalham, trocam sozinhas em direções ortogonais, uma quebra em 5 cliques, a outra continua e é removida por match encostado; a segunda onda ×2 cai e uma magia destrói as duas.</figcaption></figure>
</div>
<div class="grid4">
  <figure><img src="ingame/two_hud.png" alt="HUD MÚMIA ×2"><figcaption><b>1.</b> HUD: MÚMIA ×2 — duas múmias vermelhas vão cair.</figcaption></figure>
  <figure><img src="ingame/two_fall.png" alt="Banner e duas múmias caindo"><figcaption><b>2.</b> Onda MÚMIA ×2: banner carmesim MÚMIAS VERMELHAS! e as duas caindo do céu.</figcaption></figure>
  <figure><img src="ingame/two_board.png" alt="Duas múmias no tabuleiro"><figcaption><b>3.</b> 2 múmias no tabuleiro; as duas vão chacoalhar a partir do 2º s.</figcaption></figure>
  <figure><img src="ingame/two_shake.png" alt="As duas chacoalham"><figcaption><b>4.</b> 2º s: as duas chacoalham juntas.</figcaption></figure>
  <figure><img src="ingame/two_swap.png" alt="Cada múmia troca sozinha"><figcaption><b>5.</b> 4º s: cada múmia troca sozinha com um vizinho ortogonal (a da esquerda desce; a da direita anda para o lado).</figcaption></figure>
  <figure><img src="ingame/two_tap_break.png" alt="5 cliques quebram a múmia da esquerda"><figcaption><b>6.</b> 5 cliques na múmia da esquerda: ela quebra em estilhaços carmesim.</figcaption></figure>
  <figure><img src="ingame/two_other_cycle.png" alt="A outra múmia continua"><figcaption><b>7.</b> A outra múmia continua: 2º s chacoalha e no 4º s troca sozinha de novo.</figcaption></figure>
  <figure><img src="ingame/two_match.png" alt="Match de 3 remove a outra múmia"><figcaption><b>8.</b> Match de 3 encostado (linha vizinha) remove a outra múmia (+30).</figcaption></figure>
  <figure><img src="ingame/two_wave2.png" alt="Segunda onda MÚMIA ×2"><figcaption><b>9.</b> Nova onda MÚMIA ×2: banner e as duas caem juntas de novo.</figcaption></figure>
  <figure><img src="ingame/two_spell.png" alt="Magia destrói as duas múmias"><figcaption><b>10.</b> Magia: as duas múmias são destruídas de uma vez (pop-ups +5).</figcaption></figure>
</div>
<h3>Auditoria dos vídeos — quadros ao longo de cada vídeo</h3>
<p class="note">Quadros extraídos ao longo de todo o vídeo do red mummy (0–20 s), da Clepsidra (0–24 s) e do vídeo das 2 múmias (0–25 s) para conferir cada etapa em jogo.</p>
<div class="duo">
  <figure><img src="ingame/audit_mummy.png" alt="Auditoria do vídeo do red mummy"><figcaption><b>Vídeo do red mummy</b> — 16 quadros de 0 a 18,8 s.</figcaption></figure>
  <figure><img src="ingame/audit_clep.png" alt="Auditoria do vídeo da Clepsidra"><figcaption><b>Vídeo da Clepsidra</b> — 16 quadros de 0 a 24 s.</figcaption></figure>
  <figure><img src="ingame/audit_two_mummies.png" alt="Auditoria do vídeo das 2 múmias"><figcaption><b>Vídeo das 2 múmias</b> — 16 quadros de 0 a 25,2 s.</figcaption></figure>
</div>
"""
    html = f"""<!DOCTYPE html>
<html lang="pt-BR"><head><meta charset="utf-8"><title>Egistone — bloco da múmia vermelha: 3 protótipos + animação (Motion Lens)</title>
<style>
body{{background:#17130f;color:#f3ead6;font-family:system-ui,Segoe UI,sans-serif;margin:0 auto;max-width:1280px;padding:28px 26px 60px}}
h1{{color:#e6b14e;font-size:26px;margin:0 0 6px}} h2{{color:#e6b14e;font-size:21px;margin:38px 0 8px;border-bottom:1px solid #4a3a2a;padding-bottom:6px}}
h2 small{{color:#b9ad94;font-size:14px;font-weight:400}} h3{{color:#e6b14e;font-size:17px;margin:22px 0 6px}}
p,li{{line-height:1.55}} code{{color:#ffd678;font-size:.92em}} .note{{color:#c9b89a;font-size:14px}} .lead{{max-width:1000px}}
video{{width:100%;max-width:600px;border:2px solid #4a3a2a;border-radius:6px;background:#000;display:block;aspect-ratio:1/1}}
figure{{margin:0}} figure img{{width:100%;border:2px solid #4a3a2a;border-radius:6px;background:#000;display:block}}
figcaption{{color:#c9b89a;font-size:13px;line-height:1.45;margin-top:6px}}
.duo{{display:grid;grid-template-columns:repeat(auto-fit,minmax(330px,1fr));gap:18px;margin-top:12px}}
.grid3{{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:14px;margin-top:16px}}
.grid4{{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:12px;margin-top:14px}}
.tall video{{max-width:300px;aspect-ratio:9/16}}
.stats{{margin-top:16px;background:#1d1813;border:1px solid #3a2f24;border-radius:8px;padding:10px 14px}}
.stats>table{{width:100%;border-collapse:collapse}} .stats>table th{{text-align:left;color:#e6b14e;width:118px;vertical-align:top;padding:5px 8px 5px 0;font-size:13px}}
.stats>table td{{padding:5px 0;font-size:14px;vertical-align:top}}
.mini{{border-collapse:collapse;font-size:13px;margin:0}} .mini th,.mini td{{padding:2px 12px 2px 0;border:0;text-align:left;color:#d8ccb4}}
.ok{{color:#7fd08a;font-weight:700}} .bad{{color:#f26b5e;font-weight:700}} .gold{{color:#e6b14e}}
.cards{{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:14px;margin-top:10px}}
.card{{background:#1d1813;border:1px solid #3a2f24;border-radius:8px;padding:12px 14px;font-size:14px}}
.pill{{display:inline-block;background:#2a2118;border:1px solid #4a3a2a;color:#e6b14e;border-radius:20px;padding:3px 10px;font-size:12px;margin:2px 4px 2px 0}}
.warn{{background:#231a12;border-left:4px solid #e6b14e;padding:10px 14px;border-radius:4px;color:#e2d5bd;font-size:14px;margin-top:12px}}
a{{color:#ffd678}}
</style></head><body>
<h1>Bloco da Múmia Vermelha — 3 protótipos visuais + animação com Motion Lens</h1>
<p class="note">Aguardando o julgamento do criador. Três opções do novo bloco negativo (todo enfaixado em faixas vermelhas) foram modeladas no Blender 5.2.2, receberam uma animação-base procedural de 4 s em 30 fps (0–2 s calmo, 2–4 s alerta/chacoalhando — o mesmo ritmo do aviso em jogo) e foram <b>analisadas e otimizadas pelo addon Motion Lens 1.0.0</b>; a animação renderizada em cada vídeo é a Action polida criada pelo Motion Lens (<code>*_ML_Polida</code>). O criador escolheu a <b>Opção 1 — Abrigo</b>, pediu menos exagero e todos os detalhes <b>dentro do bloco</b>, e depois recusou as versões em GLB (simplificada e depois a de pano) porque o cubo 3D não encaixava no visual do tabuleiro. O bloco em jogo agora é um <b>Egistone esculpido e pintado no Blender 5.2.2</b>, feito pelo mesmo pipeline dos outros blocos: <code>assets/art/stones/stone_mummy.obj</code> + <code>stone_mummy_albedo/normal/fx.png</code> — bloco de pedra calcária com o mesmo corte, chanfros, lascas e dimensões (1 × 0,46 × 1) — alto polimento de 381.900 tris reduzido a <b>3.400 tris que carregam as faixas como geometria modelada de verdade</b> (não só textura), dentro do footprint dos blocos irmãos —, <b>~90% da face coberta por 8 faixas de linho carmesim sobrepostas e cruzadas em direções variadas</b> (rasas, íngremes e quase verticais — sem listras paralelas), com larguras e bordas orgânicas, alternando vermelho vivo e oxblood profundo, cada faixa com lábio enrolado, sombra projetada sobre a camada de baixo, pregas, fios de linho e pontos de bainha, além dos vincos de tinta — fenda escura afundada e olhos de brasa com pupila em fenda; mapas 512² de albedo/normal/fx assados no Cycles, usados pelo mesmo shader <code>stone_piece</code> + contorno + FX de todos os blocos. As faixas “vivas” ficam no próprio bloco: leve respiração/balanço, tremor 2–4 s antes da troca automática e olhos que brasam (máscara de brasa no canal R do fx, pulsando e acesos no alerta). Máscaras em <code>tools/art/mummy_glyph_masks.py</code> (<code>glyph_mummy*.png</code>), escultura/assado/export em <code>tools/art/mummy_stone_blender.py</code>. A carta Clepsidra teve o texto encurtado para caber na carta sem vazamento; banners e HUD seguem nas cores dos blocos.</p>
<div>
<span class="pill">Blender 5.2.2 LTS · Eevee</span><span class="pill">Motion Lens 1.0.0 (Arenamon)</span><span class="pill">blender-assembly</span><span class="pill">agent-skill-discovery</span><span class="pill">loop 4 s @ 30 fps</span><span class="pill">≤ 4.000 tris por opção</span>
</div>
<h2>Resumo rápido das 3 opções</h2>
<p class="note"><b>Decisão do criador (2026-12-16):</b> em jogo o bloco da múmia é um <b>Egistone esculpido e pintado no Blender</b> — mesmo corte de pedra, mesmas dimensões e mesma linguagem visual dos outros blocos; a textura é <b>~90% faixas</b>: 8 faixas de linho carmesim sobrepostas e cruzadas em direções diferentes (rasas, íngremes e quase verticais, sem simetria de listras paralelas), com lábios enrolados, sombra entre camadas, pregas, fios, vincos e pontos, mais a fenda escura com olhos de brasa — as camadas de faixa são geometria modelada na própria malha exportada (3.400 tris, sem vazar da célula), com dobras/fios/vincos micro no normal map 512² assado no Cycles; shader de pedra + contorno + FX iguais aos demais. A carta Clepsidra teve o texto encurtado para caber na carta.</p>
<div class="cards">
  <div class="card"><b>Opção 1 — Abrigo</b><br>Quadrado enfaixado clássico, duas faixas cruzadas na diagonal + 2 pontas vivas laterais + 1 no topo, olhos de brasa. Score Motion Lens 66,5 → 68,4 · 3.160 tris.</div>
  <div class="card"><b>Opção 2 — Sarcófago</b><br>Máscara dourada de cartonnage com olhos de kohl, capuz nemes listrado, gola usekh e braços de faixa que cruzam na frente. Score 73,4 → 75,7 · 3.956 tris.</div>
  <div class="card"><b>Opção 3 — Casulo</b><br>Casulo caótico com faixa vertical de pacote, 3 faixas rastejantes e 4 antenas de faixa; mais pontas vivas ao mesmo tempo. Score 71,8 → 74,0 · 3.840 tris.</div>
</div>
{sections}
{hud_section}
{ingame_section}
<h2>Como o Motion Lens foi usado em cada opção</h2>
<ul>
<li><b>Análise:</b> <code>motionlens.analyze</code> no rig <code>MummyRig</code> (ossos Hips/Spine/Chest/Head + cadeias <code>LiveA/LiveB/LooseL/LooseT</code> etc.), perfil <code>STYLIZED_CARTOON</code> e <code>motion_lens_ground_z = -0.482</code> (piso do estúdio; o default 0,0 acusava penetração falsa do bloco inteiro). O relatório base de cada opção está em <code>ml_optionN/report_base.txt</code>.</li>
<li><b>Otimização (a parte que anima):</b> <code>motionlens.optimize_closed_loop</code> clona a Action base, aplica correções automáticas reversíveis que aumentam o Score sem criar alertas graves e gera a Action final <code>*_ML_Polida</code> — é essa Action que foi salva em <code>optionN.blend</code> e renderizada nos vídeos finais. Em todas as opções o otimizador aceitou 2 correções (suavização de pop/curvatura em <code>Head</code>); os passos aceitos e rejeitados estão em <code>ml_optionN/optimizer_log.json</code>.</li>
<li><b>Evidências:</b> <code>motionlens.report</code>, <code>graphs</code>, <code>contact_sheet</code>, <code>silhouette_sheet</code>, <code>html_report</code> e <code>analyze_exaggeration</code> geraram os textos, gráficos, folhas e dashboard linkados em cada seção.</li>
<li><b>Limite conhecido do addon:</b> os operadores de variantes de exagero/smear (<code>motionlens.ai_improve_animation</code> / <code>motionlens.create_exaggeration_variants</code>) falham no Blender 5.2 com erro interno do addon <code>'Quaternion' object has no attribute 'length'</code>; não foram usados na entrega (o addon é de terceiros e não foi alterado). O <code>motionlens.analyze_exaggeration</code> funciona e mediu 4 candidatos por opção.</li>
</ul>
<h2>Pesquisa de referências (antes do visual)</h2>
<p class="note">Registrada em <a href="references.md">references.md</a> e no <code>docs/art-references.md</code> §16. Resumo: múmias egípcias de shroud vermelho do período romano (linho carmesim pintado com chumbo vermelho em cera de abelha, detalhes dourados — Fitzwilliam E.63.1903, Manchester, Getty Herakleides 91.AP.6) dão a paleta carmesim + cartonnage dourado; The Wisp (ribbons como braços com overlap) e Raya (wrapped clothing) guiam as pontas vivas com atraso por osso; o tropo da múmia totalmente enfaixada com olhos à mostra define o foco visual das opções 1 e 3.</p>
<h2>Auditoria Blender (skill blender-assembly)</h2>
<p class="note">Regras aplicadas em <code>tools/art/mummy_block_blender.py</code>: cubos com <code>size=2</code> (meias-extensões diretas), <code>transform_apply</code> imediato após escala/rotação, dimensões derivadas dos limites verificados, verificação de bounds/overlap e auditoria final executada por <code>tools/art/mummy_audit.py</code> em cada <code>optionN.blend</code> (resultados em <code>audit_optionN.json</code>): todas as malhas com rotação zero, escala 1, conectadas/sobrepostas ao bloco, armature na identidade e orçamento de triângulos abaixo de 4.000 (3.160 / 3.956 / 3.840). O piso/estúdio fica na coleção <code>Studio</code> (fora da contagem do modelo).</p>
<h2>Descoberta de recursos (skill agent-skill-discovery)</h2>
<p class="note">Catálogo gerado em <a href="discovery-catalog.md">discovery-catalog.md</a>: plataforma OpenCode; MCPs configurados; 57 skills em <code>~/.config/opencode/skills</code> (incluindo <code>blender-assembly</code>), 14 em <code>~/.agents/skills</code> (incluindo <code>agent-skill-discovery</code> e <code>tripo-studio-mcp</code>) e 29 skills locais do repositório; addons do Blender 5.2 relevantes (<code>motion_lens.py</code>, <code>blender_mcp.py</code>, <code>Tripo3d_Blender_Bridge</code>). O Tripo Studio MCP estava conectado (1 asset da conta listado), mas nenhum crédito do Tripo foi gasto nesta entrega: os 3 protótipos foram modelados e animados proceduralmente no Blender + Motion Lens, sem assets externos.</p>
<h2>Arquivos desta revisão</h2>
<p class="note">Pasta <code>docs/art-previews/mummy-block-2026-12-16/</code>. Por opção N (1–3): <code>optionN.blend</code> (final, Action polida + textos ML), <code>optionN_base.blend</code> (base antes do Motion Lens), <code>optN_final.mp4</code>, <code>optN_final_loop.mp4</code>, <code>optN_process.mp4</code>, <code>contact_optN.png</code>, <code>optN_calm/warn/alert.png</code>, <code>audit_optionN.json</code> e a pasta <code>ml_optionN/</code>. Scripts reproduzíveis em <code>tools/art/mummy_block_blender.py</code>, <code>mummy_ml_process.py</code>, <code>mummy_render.py</code>, <code>mummy_audit.py</code>, <code>make_mummy_videos.py</code>. Bloco em jogo (Egistone esculpido no Blender): <code>assets/art/stones/stone_mummy.obj</code> + <code>stone_mummy_albedo/normal/fx.png</code>, máscaras <code>tools/art/stones/glyph_mummy*.png</code>, scripts <code>tools/art/mummy_glyph_masks.py</code> e <code>tools/art/mummy_stone_blender.py</code>, renders <code>ingame/mummy_tile_blender_row.png</code>, <code>ingame/mummy_tile_blender_closeup.png</code>, <code>ingame/mummy_tile_geometry_clay.png</code> e <code>ingame/mummy_tile_masks_preview.png</code>; gameplay real em <code>ingame/ingame_red_mummy.mp4</code>, <code>ingame/ingame_clepsidra.mp4</code>, <code>ingame/ingame_two_mummies.mp4</code>, stills <code>ingame/*.png</code> (incluindo <code>two_*.png</code>) e auditoria <code>ingame/audit_mummy.png</code>, <code>ingame/audit_clep.png</code>, <code>ingame/audit_two_mummies.png</code>.</p>
</body></html>"""
    out = os.path.join(BASE, "index.html")
    with open(out, "w", encoding="utf-8") as fh:
        fh.write(html)
    print("WROTE", out)


if __name__ == "__main__":
    main()
