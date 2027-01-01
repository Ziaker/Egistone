# Decisões de criação de blocos (Egistone)

> Regra do criador (2026-12-19): **toda entrega de bloco novo precisa ter ícone e anúncio na cor do bloco.**
> Este arquivo é a referência obrigatória para qualquer bloco novo (negativo ou especial). Ler antes de começar.

> **REGRA OBRIGATÓRIA — PERGUNTE TODA E QUALQUER AMBIGUIDADE (criador, 2026-12-20):** se não souber ou
> houver dúvida sobre QUALQUER coisa (valor, nome, cor, forma, movimento, escopo, alvo, custo, default,
> "recomendação", texto, arte, som, regra), **PERGUNTE ao criador antes de decidir, implementar ou entregar**.
> **Uma pergunta por decisão**; nunca presuma nada e nunca decida pelo criador. Vale para cada linha deste
> arquivo, do `AGENTS.md`, do GDD, do código, dos docs e de toda resposta.

## 1. Checklist obrigatório de entrega de bloco

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

1. **Ideias visuais no Blender (MCP):** 3 opções de visual do filtro/efeito sobre os blocos reais do jogo
   (`assets/art/stones/stone_*.obj` + texturas), com stills e vídeo; o **criador escolhe** uma. Só depois implementar.
2. **Efeito no bloco:** o efeito transforma o próprio bloco (`docs/tile-effects-rule.md`); sem adesivos/overlays em cima.
   **PERCEPTIBILIDADE DO DESGASTE/RACHA (regra do criador, 2026-12-19 — obrigatória):** o desgaste por toque/uso tem
   que ser **óbvio à primeira vista NO PRÓPRIO BLOCO**, no tamanho do tile (80 px): rachaduras **grossas e reais que
   atravessam o bloco** (pedaços de pedra se separando, lascas faltando, silhueta quebrada), não linhas finas
   discretas nas bordas nem só um overlay por cima. **Cada toque/estágio tem que ser distinguível de relance.** Se o
   criador precisa perguntar "cadê o bloco se rachando?", está errado. (Criador: "É PRA SER PERCEPTÍVEL O BLOCO SE
   RACHANDO... TEM QUE ESFREGAR ISSO NA SUA CARA".)
3. **Lógica no tabuleiro (`scripts/board.gd`):** regras de match, troca, gravidade, magias/Anubis, sinais e save
   (`scripts/run_state.gd`). Cobertura em teste dedicado + regressão.
4. **Filtro visual no shader (`prototypes/egistone/stone_common.gdshaderinc`):** instance uniforms próprios
   (índices 13/14 para peças; 11–14 são dos GHOST; 15 é `shine`), guardados por `#ifndef GHOST` quando forem de peça.
5. **Partículas na tela (`scripts/game_3d.gd`):** grãos/faíscas sólidas saindo do bloco (MultiMesh próprio, não aditivo),
   contínuas + em leque nas ações + nuvem ao desfazer.
6. **Ícone no HUD:** glifo de lápis em `_hudb_glyph` (caixa 40 unidades, `strokes` + `dots`), texturas
   `assets/ui/hud_b/<id>_paper.png`, `<id>_shadow.png`, `<id>_halo_0..2.png`, card em `_hudb_node` desenhado
   por `_draw_{apep,mummy,sand,seal}_forecast` e `_threat_tag(ci, "<id>", count, COR, glyph_id, urgente, recoil, secs)`.
   **O card só aparece nos últimos 10 s antes da onda cair** (regra do criador, 2026-12-20; ver §6):
   `THREAT_LEAD_TIME`, `_threat_wave_live`, dicionários `_threat_on/_secs/_count/_pop/_linger`, recuo em
   `_threat_recoil_step` e `queue_redraw()` no `_process`.
7. **Anúncio (banner) na cor do bloco:** `_banner(tr("BANNER_<NOME>"), "<kind>")` com slab e `self_modulate` na cor
   do bloco (ver §3), texto em `locale/strings.csv` (EN + pt_BR).
8. **Onda própria:** timer/intervalo/quantidade em `scripts/data.gd` (`*_wave_active`, `*_interval_for_phase`,
   `*_count_for_phase`, `*_FIRST_TIMER/INTERVAL/COUNT`, `*_ACTIVE_LEVEL/TIME`), relógio no `_process` do `game_3d.gd`,
   reset no `demo_reset`.
9. **Evidência visual:** gravar vídeo real in-game (Godot Movie Maker, 30 fps, 720×1280) + stills, montar página de
   revisão em `docs/art-previews/<nome>-<data>/index.html` e **abrir no Browser** embutindo vídeo e stills.
   O criador valida o visual; nunca declarar validado/aprovado.
10. **Referências:** registrar as fontes reais em `docs/art-references.md` (nova seção).

## 2. Cores e ícones dos blocos (registro)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

| Bloco | `sp` | Card do HUD (cor) | Glifo (`_hudb_glyph`) | Banner (`kind`) | Texto do banner |
|---|---|---|---|---|---|
| Múmia vermelha | `mummy` | `#a9433a` (vermelho) | 11 (múmia enrolada) | `mummy` (carnelian) | `BANNER_RED_MUMMY_ATTACK` — "RED MUMMIES!" / "MÚMIAS VERMELHAS!" |
| Pedra | `scale` | `#8a8a86` (cinza) | 12 (pedra rachada) | `apep` (sand × cinza 0.6,0.58,0.56) | `BANNER_APEP_ATTACK` — "STONES FALLING!" / "PEDRAS CAINDO!" |
| **Bloco de areia** | `sand` | **`#be8226` no card (amarelo queimado fosco; bloco/badge `#c48e2b`)** | **16 (duna + grãos caindo)** | **`sandwave` (sand × 1.0,0.72,0.26)** | **`BANNER_SAND_ATTACK` — "SAND FALLING!" / "AREIA CAINDO!"** |
| **Bloco de selo** | `seal` | **`#8a8a86` (pedra cinza — escolha C, 2026-12-20)** | **17 (lacre de argila — escolha A)** | **`sealwave` (pedra cinza × 0.56,0.55,0.53)** | **`BANNER_SEAL_ATTACK` — "SEALS FALLING!" / "SELOS CAINDO!"** |
| **Bloco de metal** | `metal` | **`#6b7684` (aço frio)** | **23 (bigorna — escolha A, 2026-12-21)** | **`metalwave` (chapa martelada — escolha A)** | **`BANNER_METAL_ATTACK` — "METAL FALLING!" / "METAL CAINDO!"** |

Texturas do card de areia: `sand_paper.png`, `sand_shadow.png`, `sand_halo_0..2.png` em `assets/ui/hud_b/`
(copiadas do conjunto `apep_*`; o tom vem do `col` passado ao `_hudb_paper`). Ver §6 para o layout/regra atual dos
cards de ameaça (2026-12-20): eles só aparecem nos 10 s antes da onda cair, com contador, lado a lado a partir da
direita (68×68, rotações areia −4.5°, Apep −3°, múmia 4°, selo 3.5°).

## 3. Bloco de areia — decisões do criador (2026-12-19)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

Ideia original do criador:
> "bloco de areia (substitui o que já existe e se torna um bloco negativo, tira essa bobagem de certas cartas invocar
> blocos, não afete as que ficam na loja), Estes blocos são blocos com um filtro visual de areia nos blocos e suas
> cores e fica se desgastando quanto mais se move, se autodestruíndo depois de se mover 3 vezes, além de também se
> destruir quando um bloco cai encima dele."
> "inclusive eu quero que tenha particulas de areia saindo delas na tela"
> "alem disso eles precisam ter o ícone e o anuncio em amarelo queimado"

Decisões fechadas:
- **Visual escolhido:** opção **A "Véu de Areia"** (de 3 protótipos no Blender MCP: A véu de areia ondulado sobre a
  face; B clepsidra/moldura-canaleta; C crosta de arenito em lascas). Véu erode de cima para baixo em 3 estágios
  (`sand_wear` 0 → 0.36 → 0.72 → 1.0); cor e glifo continuam legíveis; areia mais densa nas bordas e no pé.
- **Partículas:** grãos sólidos de areia (MultiMesh `sand_mm`, até 200) caindo continuamente da face; taxa sobe com
  desgaste e na troca; leque na troca; nuvem (~50 grãos) ao desfazer. Sem estilhaços de pedra no desfazer.
- **Regras:** **combina como bloco normal do seu símbolo** — correção do criador em 2026-12-20 ("OBVIAMENTE AREIA DEVIA COMBINAR EU NEM SEI PQ VC CONSIDEROU QUE AREIA N DEVIA COMBINAR"): entra em linhas de 3+ (`_idle_type`/`find_matches`), o curinga completa par com areia (`_resolve_wildcards`, `_wildcard_ready`, simulação da Múmia Viajante), conta no tally do símbolo e no `destroy_cells`, sai com `sand_crumbled("match")` quando limpa por match e aparece em `find_matchable_cells`; **é arrastável/trocável pelo jogador**; **não se move
  sozinho**; cai pela gravidade normal (regra antiga de "grudar" removida). Cada troca soma 1 em `sand_moves`; na 3ª
  troca, ao terminar a animação, desfaz em areia, abre a célula e blocos acima caem marcados para chain. Bloco em
  queda (`S.FALL`) que cai em cima esmaga o bloco de areia e continua para ocupar a célula. Magias destrutivas
  removem (`sand_crumbled` "power"). Múmia Viajante não escolhe; no Lv.3 converte negativos incluindo areia
  (`negative_cells`). Múmia vermelha não troca com areia; múmia viajante não atravessa.
- **Cartas:** removido `spawn` de **Ampulheta de Areia** (sand), **Rolo de Papiro** (wild) e **Escaravelho de Ouro**
  (gold); bônus mantidos; textos EN/PT sem a cláusula de invocar blocos. Cartas da loja (`ShopCatalog`: Arco-Íris,
  Eclipse, Vaso da Magia, Tinta Viva) **intocadas**.
- **Onda:** onda própria de areia (`Data.sand_*`), separada da onda de Apep (que voltou a cair só rochas, cinza).
  Card e banner em amarelo queimado; total anunciado = total que cai.
- **Save:** `sand_moves` em `run_state.gd` (`INT_BLOCK`).
- **Testes:** `tests/test_sand_block.gd`; `tests/test_board.gd` atualizado (teste antigo de areia "grudada" trocado).
- **SFX:** o criador escolheu a **opção B "Ampulheta"** (de 3 opções em audiência: A "Areia Seca", B "Ampulheta",
  C "Pedra Esfarelando"; cada uma com `wear` e `crumble`). Integrada: `assets/audio/duat/sand_wear.wav`
  (= `b_wear.wav`) e `assets/audio/duat/sand_crumble.wav` (= `b_crumble.wav`); `_on_sand_worn()` toca
  `_sfx("sand_wear", 1.0, -3.0)`, `_on_sand_crumbled()` toca `_sfx("sand_crumble", 1.0, -1.0)` e a onda de areia toca
  `_sfx("sand_crumble", 0.86, -4.0)` (no lugar do `shatter`); `scripts/sound_mix.gd`: `sand_wear -> swap`,
  `sand_crumble -> shatter`. Página: `docs/art-previews/areia-som-3-opcoes-2026-12-19/index.html`, gerador
  `tools/audio/sand_sfx.py`, probe `tests/probe_sand_sfx.gd`.
- **Correção do card e do banner (criador, 2026-12-19):** "eu NÃO pedi pra ser dourado, eu pedi pra ser amarelo
  queimado, isso n parece efeito de areia caindo, corrige, sem brilho, é pra ter filtro de areia". Feito:
  - Card do HUD: papel `assets/ui/hud_b/sand_paper.png` re-assado com filtro de areia (ondulações + grãos) por
    `tools/art/sand_hud_paper.py`; cor `Color("be8226")` (amarelo queimado fosco, não dourado).
  - Banner `sandwave`: `slab.self_modulate = Color(0.72, 0.50, 0.15)` (amarelo queimado fosco), **sem sheen**
    (`StoneUi.sheen` pulado no `sandwave`), e overlay `_draw_sand_banner`: ondulações de vento, grãos, faixa de
    areia acumulada na borda de baixo e grãos caindo para fora da fita (animado, sem brilho).
  - **Aprovado pelo criador (2026-12-19):** "aprovo" — visual corrigido (card/banner em amarelo queimado fosco com
    filtro de areia) e SFX opção B "Ampulheta" aprovados.
- **Evidência:** `docs/art-previews/bloco-areia-3-opcoes-2026-12-19/index.html` (vídeo Movie Maker + stills +
  opções do Blender) e `tools/art/sand_block_blender.py`.

## 4. Fila de blocos negativos do criador (2026-12-19)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

Texto do criador (guardar; cada um terá sua própria entrega seguindo o checklist):

1. **Bloco de areia** — *em implementação/entregue*: ver §3.
2. **Bloco de selo** — *visual aprovado pelo criador (2026-12-19: "aprovo"), escolhas visuais/regras de 2026-12-20
   aplicadas, implementado no jogo; SFX opção A "Barro Seco" integrada (2026-12-20)*: "Este bloco pode ser destruido
   tocando 6 vezes, ele proíbe o jogador de realizar qualquer magia, além de ter um efeito visual encima dos icones de
   magias que indica que estão seladas." Correções do criador: "é um bloco universal que não compartilha figura ou cor"
   (bloco de pedra cinza neutro, sem glifo); "opção C, mas o bloco deve se rachar"; "É PRA SER PERCEPTÍVEL O BLOCO SE
   RACHANDO". (Terminologia: o selo é **sem figura e sem cor** e não combina; "universal" no GDD significa curinga
   que combina com qualquer bloco — ver §11.)
   - **Escolhas do criador (2026-12-20, sobre a página de opções):** cor **C "Pedra cinza"** (card `#8a8a86`, banner
     `0.56,0.55,0.53`, lascas cinza); ícone do HUD **A "Lacre de argila"** (glifo 17: anéis + barra de Shen + boss);
     efeito nas magias seladas **C "Ícone petrificado"** (placa de argila rachada com carimbo cobrindo a carta);
     regras: **arrastável** ("troca, não combina") e **magia/poder destrutivo destrói** o bloco. Padrões no jogo:
     `seal_opt_color := 2`, `seal_opt_glyph := 0`, `seal_opt_spellfx := 2` (overrides `--seal-color/--seal-glyph/--seal-spellfx`). No jogo, o bloco é o mesh próprio
   `assets/art/stones/seal.glb` (3 peças de pedra cinza + bulla de argila + cordas de cânhamo cruzadas + carimbo de anéis
   de Shen/barra/boss; ids nas cores dos vértices) desenhado pelo ramo do selo em `stone_common.gdshaderinc`
   (`wrap_anim = -1` marca o selo; `wrap_white = hits / 6`): sem figura e sem cor de símbolo; a cada toque as 3 peças
   deslizam/inclinam (fendas reais; 3 toques = abertas, 5 = largas) e rachaduras serrilhadas crescem na argila; no 6º
   toque o bloco se parte em estilhaços cinza + nuvem de lascas.
   - **Regras implementadas:** 6 toques (`Board.SEAL_HITS = 6`, `tap_seal`); **arrastável/trocável** como bloco normal
     (horizontal e vertical com `allow_vertical_swap`), mas nunca combina e quebra linhas; toque sem arrastar (≤14 px de
     tremor) = 1 toque, arrastar ao vizinho = troca sem tocar (`press`/`drag`/`release`, `_seal_tap_cell`); sem figura
     e sem cor: não é alvo de Múmia Viajante, múmia vermelha não troca com ele, listado em `negative_cells` (Lv.3
     converte); **destrutível por magias e poderes**: `destroy_cells` inclui o selo (Corte Solar, Raio Solar, Luz
     Divina, chamas, `power_clear_top` do revive), `_update_clears` emite `seal_broken(cells, "power")`, fora do tally
     de símbolos; `idle_counts`/`_cells_of_type` o ignoram; cai pela gravidade normal; sinais `seal_hit(cell, hits,
     broken)` e `seal_broken(cells, reason)`; save usa `hits` (já em `INT_BLOCK`).
   - **Magias seladas:** `seal_blocking()` (há bloco de selo no tabuleiro) → `_begin_spell_aim` recusa qualquer magia
     (as 4 cartas do pilar esquerdo, Ra e Anúbis); se um selo cair durante a mira, a mira é cancelada; as 4 cartas
     recebem o overlay do selo (`_draw_spell_seal`, 3 opções: A lacre no centro / B cordas cruzadas + lacre / C ícone
     petrificado).
   - **HUD:** o card do selo é um card de ameaça como os outros — só aparece nos últimos 10 s antes da onda (§6),
     lado a lado a partir da direita, 68×68, rotação 3.5°, glifo 17 (escolha A); texturas `seal_paper/shadow/halo_0..2.png`
     (cópias de `apep_*`); banner `sealwave` (slab `sand` tingido, sem sheen) + overlay `_draw_seal_banner` (lascas,
     carimbos de bulla na base, rachaduras, lascas caindo).
   - **Partículas:** `seal_mm` MultiMesh (≤140 cubos sólidos não aditivos) de lascas de argila/pedra; queda contínua
     (taxa cresce com os toques), leque em cada toque (`_on_seal_hit`) e nuvem ao quebrar (`_on_seal_broken`).
   - **Onda própria:** `Data.SEAL_*`: ativa na fase ≥ 6 (sem atalho de tempo); 1º timer 38 s; intervalo
     `46 + 4·(fase−6)` s (46 s na fase 6 → 102 s na fase 20); quantidade quase sempre 1 — chance de 2 =
     `clamp(2% + 1%·(fase−6), 2%, 10%)` (nunca 3); card anuncia a quantidade exata; `drop_seal(count)` (ver §10).
   - **Opções visuais (página `bloco-selo-opcoes-2026-12-19`, escolhas feitas em 2026-12-20):** cor C / ícone A / selo nas
     magias C (ver acima). **Entrega final:** `docs/art-previews/bloco-selo-final-2026-12-20/index.html` (vídeo Movie
     Maker 720×1280 30 fps 13,0 s `video/seal_block_final.mp4` + stills + zooms dos 6 toques + prova de troca e de magia
     destrutiva; cenário `seal_block_final`). **SFX (escolhido em 2026-12-20: opção A "Barro Seco"):**
     `docs/art-previews/bloco-selo-som-3-opcoes-2026-12-20/index.html` — 3 kits (A "Barro Seco" / B "Sino de Argila" /
     C "Pedra e Lacre"), cada um com tap/break/wave (9 WAVs 44,1 kHz, gerador `tools/audio/seal_sfx.py`), vídeos
     in-game 450×800 (Movie Maker + WAV), espectrogramas; probe `tests/probe_seal_sfx.gd`; página
     `tools/art/make_seal_sfx_review.py`. **Integrada a opção A:** `assets/audio/duat/seal_{tap,break,wave}.wav` (cópia
     exata de `a_*.wav`); `scripts/sound_mix.gd`: `seal_tap`/`seal_break`/`seal_wave` → canal `shatter` (como a areia faz
     com `swap`/`shatter`); `scripts/game_3d.gd`: `_on_seal_hit` → `_sfx("seal_tap", 1.0 + 0.03*(hits-1), -3.0)` nos
     toques 1–5 e `_on_seal_broken(..., "tap")` → `_sfx("seal_break", 1.0, -1.0)` no 6º toque (sumiu o `shatter` 0,8× −2 dB);
     onda de selo → `_sfx("seal_wave", 1.0, -3.0)` (antes `shatter` 0,74× −4 dB); selo destruído por magia/poder
     (motivo "power") não toca `seal_break`. Teste `tests/test_seal_audio.gd` (45 ok).
   - **Testes:** `tests/test_seal_block.gd` (111 ok) + regressão (board 85, areia 85, múmia 111, spells 73,
     Anúbis 109/56, journey_3d 810, sound_mix 45, meta 45, coin 35, resume 11, relics 22, hud_digits 4, intro 22,
     sequence 63, wave0 9, wave1 12 — 0 falhas; após a purga 2D de 2026-12-20). Protótipos:
     `tools/art/seal_block_blender.py`, `docs/art-previews/bloco-selo-3-opcoes-2026-12-19/index.html`.
3. **Bloco de tinta** — "Este bloco pinta todos os outros blocos adjacentes (horizontal vertical e diagonal) ao seu
   redor, trocando seus tipos, ele também pode transformar blocos especiais em blocos normais, mas n cria blocos
   especiais a cada 5 segundos. Este bloco é do tipo universal, podendo ser match com qualquer outros."
   - **Esclarecido pelo criador (2026-12-21):** pinta a cada **8 s**; **não cria** blocos especiais; transforma blocos
     **especiais** vizinhos em blocos **normais genéricos de qualquer tipo**; tudo **aleatório** (tipo dos vizinhos e
     tipo dos normais); **especiais ≠ negativos** (negativos não contam como especiais); **universal = faz match com
     qualquer um**. Os blocos negativos (múmia, pedra, areia, selo) **não são afetados** pela tinta: ficam como
     estão, sem pintar nem transformar. O sorteio do tipo é totalmente aleatório e **pode repetir o mesmo tipo**. Ao entrar num match, o bloco de tinta **some como um bloco normal**.
   - **Protótipo visual (2026-12-21, aguardando escolha do criador):** 3 opções no Blender — A "Nanquim Escorrendo",
     B "Pigmentos em Mancha", C "Marmorizado Vivo" — com vídeo do pulso de 8 s, stills e leitura a 80 px em
     `docs/art-previews/bloco-tinta-3-opcoes-2026-12-21/index.html` (gerador `tools/art/ink_block_blender.py`,
     página `tools/art/make_ink_block_review.py`).
   - **Escolha do criador (2026-12-21): opção B "Pigmentos em Mancha"**, com estes pedidos: **12 pigmentos** (carmim,
     lazuli, malaquita, ocre, azul-egito, laranja, roxo, branco-cal, rosa, amarelo, terracota, carvão); **movimento
     aleatório** das cores no bloco (Voronoi 4D no shader do Blender, não é loop); pigmentos **no mínimo 40 % maiores**,
     **alguns cobrindo grande parte do branco**; "de resto aprovo". Depois pediu "ainda maiores" e escolheu **+40 % sobre
     o atual** (≈2× a primeira versão). Versão com os tamanhos novos reapresentada na página (aguardando o julgamento
     do criador). O Motion Lens (addon) analisou o osso `InkRig` (Score 98,9, 1 alerta BAIXO
     irrelevante: só mede ossos humanoides); o movimento das cores é de shader e ele não o enxerga.
   - **Visual APROVADO pelo criador (2026-12-21): "Aprovo, seguir"** — opção B, 12 pigmentos, movimento aleatório,
     pigmentos ≈2× a primeira versão (escala das manchas 1,57 e das grandes 0,64 em `tools/art/ink_block_blender.py`).
   - **Entrada (criador, 2026-12-21):** **onda própria, como areia e selo** (cai do alto, card nos últimos 10 s + banner).
   - **Fase inicial da onda (criador, 2026-12-21): fase 8.**
   - **Tempo da onda (criador, 2026-12-21):** 1º timer **40 s**; intervalo **50 s + 4 s por fase depois da 8**
     (`50 + 4·(fase−8)`, como o selo faz com 46).
   - **Quantidade (criador, 2026-12-21):** **1, com chance de 2** (como o selo: `2% + 1%·(fase−8)`, teto 10%; nunca 3).
   - **Troca (criador, 2026-12-21):** o bloco de tinta é **arrastável/trocável** como um bloco normal.
   - **Pulso (criador, 2026-12-21):** **um relógio global de 8 s**: todos os blocos de tinta no tabuleiro pintam juntos a
     cada 8 s, contados desde o 1º que pousou.
   - **Animação do pulso (criador, 2026-12-21): como no vídeo aprovado** — carrega ~0,4 s, lança 8 gotas, os 4
     vizinhos laterais viram no mesmo instante e os 4 diagonais 3 quadros (24 fps) depois, com a tinta escorrendo da
     peça nova.
   - **Match criado pela tinta (criador, 2026-12-21):** se pintar formar linha de 3+ iguais, **limpa sozinho e vira
     chain** (resolve na hora, pontua e pode encadear).
   - **Magias/poderes (criador, 2026-12-21):** magias e poderes destrutivos **destroem** o bloco de tinta (como um
     bloco normal, sem pontuar como símbolo).
   - **Implementado no jogo (2026-12-21):** `Board` (`sp = "ink"`): `find_matches` com curinga universal
     (`_line_key`/`_mark_line_runs`), `drop_ink`, relógio global `_update_ink` (`INK_PULSE = 8`, `INK_CHARGE = 0,4`,
     `INK_DIAG_DELAY = 0,125`), sinais `ink_charging/ink_fired/ink_painted/ink_cleared`, pintura em `_ink_apply`
     (símbolo aleatório que pode repetir, vira bloco normal, `chain = true`); `Data.INK_*` (fase 8, 1º timer 40 s,
     intervalo `50 + 4·(fase−8)`, 1 bloco ou 2 com chance 2 % + 1 %/fase, teto 10 %); shader `stone_common.gdshaderinc`
     (`wrap_anim = -2` = tinta, `wrap_white` = carga; 12 pigmentos em Voronoi ponderado animado, hash inteiro); jogo
     `game_3d.gd` (material `ink`, onda, card, banner `inkwave`, gotas/partículas em `seal_mm`, tiros de tinta,
     cenários de probe `ink_block` e `ink_options`); `run_state.gd` salva `ink_timer/ink_interval/ink_next_count/
     ink_clock`; `locale/strings.csv` `BANNER_INK_ATTACK`; testes `tests/test_ink_block.gd` (39 ok).
   - **Opções provisórias aguardando o criador** (página de revisão `docs/art-previews/bloco-tinta-hud-opcoes-2026-12-21`):
     cor do card/banner (A magenta pigmento `#a23a6b`, B azul-egito `#2f8a94`, C índigo-carvão `#3b3f66`), ícone do HUD
     (glifos 20 gota, 21 pincel, 22 mancha com respingos), texto do anúncio (A "TINTA CAINDO!", B "TINTAS CAINDO!",
     C "PIGMENTOS CAINDO!"); flags `--ink-color= --ink-glyph= --ink-text=`. Som: nenhum SFX de tinta escolhido ainda
     (a onda toca provisoriamente `seal_wave`).
   - **Escolhas do criador (2026-12-21) sobre a página de opções:** cor do card **C "Índigo-carvão"** (`#3b3f66`);
     ícone **C "Mancha com respingos" mas "sem parecer um olho"** (o glifo 22 foi redesenhado: mancha irregular +
     respingos, sem anel nem ponto central); **banner reprovado por completo** ("quero um artefato de design
     melhor") — o ribbon com bolinhas foi removido e o anúncio ganha 3 novos desenhos para o criador escolher.
   - **Novo anúncio (2026-12-21):** `Game3D._ink_banner` com 3 desenhos (A "Estampa de mancha", B "Pincelada", C "Papiro e
     pigmentos"; flag `--ink-banner=A|B|C`, padrão A provisório) em `docs/art-previews/bloco-tinta-banner-2026-12-21/index.html`
     (vídeos Movie Maker 720×1280 + stills); o card já usa a cor C e o glifo 22 redesenhado.
   - **Banner escolhido (2026-12-21): C "Papiro e pigmentos"**, pedido "pigmentos muito maiores e mais aleatórios,
     preenchendo grande parte do papiro" + "mais melhorias": v2 aplicada (padrão `ink_opt_banner = 2`): 15 manchas grandes
     de tamanho/posição/cor/ordem sorteados (`ink_banner_seed`, novo layout a cada onda) + 16 menores + 26 respingos,
     manchas que respiram, brilho úmido e borda escura, papiro com bordas irregulares e fibras, pontas enroladas maiores,
     escorridos com brilho, texto índigo com halo creme grosso e sombra. A e B continuam como opções (`--ink-banner=A|B`).
   - **Banner C aprovado com ajuste (criador, 2026-12-21):** "aprovo mas tem pigmentos demais, exagerou" → escolheu
     **"só as grandes (8 + 0 + 6)"**: 8 manchas grandes, nenhuma pequena e 6 respingos (a v2 tinha 15 + 16 + 26).
   - **Splashes de tinta no papiro (criador, 2026-12-21):** "eu não pedi pra refazer do zero, eu só mandei mudar os
     splashes de tinta" → o banner C (papiro) é **mantido inteiro**; só as manchas redondas ("coisas estranhas") viraram
     **splashes de tinta** (8 por onda, sorteados), com 4 opções A "Splash radial", B "Ligamentos longos", C "Splash
     escorrido", D "Estouro duplo" (`--ink-splash=A|B|C|D`, padrão A provisório; helpers `_ink_splat`/`_ink_draw_splat`/
     `_ink_droplets`; passada de motion design: antecipação, overshoot, squash & stretch, gotas balísticas, ligamentos)
     em `docs/art-previews/bloco-tinta-papiro-splashes-2026-12-21/index.html`. As 4 propostas de banner novo (D–G)
     foram descartadas e removidas do código.
   - **Reprovado (criador, 2026-12-21): "todos lixo"** aos splashes A–D, e depois **"refaz do zero esse banner por completo"**.
     Papiro, manchas, splashes, estampa e pincelada foram removidos do código.
   - **Anúncio refeito do zero; APROVADO (criador, 2026-12-22): A "Enxurrada"** — onda de tinta grossa, com as letras boiando
     nela. Fluido simulado e gravado em `assets/fx/ink_surge.webp` por `tools/art/ink_banner_sim.py`; `scripts/fx/ink_banner.gd`.
     B "Tinta na água" e C "Letras de tinta" saíram do código; ficam só na página
     `docs/art-previews/bloco-tinta-banner-do-zero-2026-12-21/index.html`.
   - **Sons do bloco e do anúncio: APROVADO o kit A "Tinta Líquida" (criador, 2026-12-22).** No jogo:
     `assets/audio/duat/ink_{wave,charge,paint,clear}.wav` (anúncio, carga, pintura, saída), canal `shatter`; gerador
     `tools/audio/ink_sfx.py`. B e C ficam só na página `docs/art-previews/escolhas-2026-12-22/index.html`.
   - **Texto do anúncio, APROVADO (criador, 2026-12-22): "TINTA CAINDO!"** ("INK FALLING!" em inglês, `BANNER_INK_ATTACK`). As
     alternativas saíram do jogo. O bloco de tinta não tem mais pendências.
4. **Bloco camaleão** — "Ao realizar um match com este bloco, ele se transforma em outro. isso pode ocorrer mais duas
   vezes antes de se destruir por completo. ELe pode ter qualquer cor, e tem um filtro de escamas animado. além de que
   clicar nele faz com que ele se transforme em outro bloco de outro tipo não-especial."
   - Pendências: cor/ícone/anúncio, visual do filtro de escamas animado, onda, partículas, testes.

## 5. Como testar/entregar (comandos)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- Testes headless: `Godot_v4.7.2-stable_win64.exe --headless --path . -s res://tests/test_sand_block.gd -- --fresh`
- Probe visual: `Godot_v4.7.2-stable_win64.exe --path . --resolution 720x1280 -s res://tests/probe3d.gd -- --out captures/<nome> --scenario <cenario>`
- Vídeo: `Godot_v4.7.2-stable_win64.exe --path . --write-movie captures/<nome>_video/f.png --fixed-fps 30 -s res://tests/probe3d.gd -- --out captures/<nome> --scenario <cenario>`
  (para sair 720×1280 de verdade, trocar temporariamente `window/size/window_width_override`/`height_override` do
  `project.godot` para 720/1280 e restaurar byte a byte depois — `git diff project.godot` vazio).
- Montar `docs/art-previews/<nome>-<data>/index.html` com vídeo + stills e abrir no Browser
  (`tools.browser.tabs.open({path})`), embutindo toda a evidência; aguardar o julgamento do criador.

## 6. Anúncio de ondas negativas: cards só 10 s antes, com contador (regra do criador, 2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

Criador: "eu n quero esse spam de cards de blocos negativos todos amontoados assim, é pra aparecer 10 segundos antes de
realmente chegarem como anuncio apenass os que realmente vão cair do céu, não mostrar todos ao mesmo tempo, até pq vai
ter mt mais blocos negativos posteriormente" + "inclusive coloca um contador que diz o tempo que vai levar até caírem".

- **Sem cards parados:** nenhum card de ameaça fica no HUD. Cada onda (areia, Apep, múmia, selo e as futuras) tem seu
  card que aparece **somente nos últimos 10 s antes da queda** (`THREAT_LEAD_TIME := 10.0`), quando a onda está viva
  (`_threat_wave_live(key)`) e `0 < timer <= 10`.
- **Só o que vai cair:** o card mostra o glifo do bloco, a quantidade que vai cair naquela onda (`*_next_count`) e o
  **contador em segundos** `Ns` (`ceil(timer)`: 10s → 1s), desenhado por `_threat_tag(..., secs)` com contorno sépia;
  fica dourado e o card treme nos últimos 3 s (`secs <= 3`).
- **Sem amontoar:** os cards visíveis são posicionados lado a lado a partir da direita (`px = 674 - 66*(n-1-j)`),
  na ordem fixa areia, Apep, múmia, selo; com 1 onda visível o card fica na direita; 2 ondas próximas = 2 cards
  lado a lado. Card aparece com pop-in (0.72→1, alpha) e, quando a onda cai, fica ~0.46 s para o anel de disparo
  (recoil) e some.
- **Entrada:** `intro_base.gd`/`intro_wind.gd` não capturam, não voam e não resetam mais os cards de ameaça (ficam
  ocultos durante `intro_active`).
- **Implementação:** `scripts/game_3d.gd` (`THREAT_LEAD_TIME`, `_threat_wave_live`, `_threat_recoil`, `_threat_set_recoil`,
  `_threat_recoil_step`, `_threat_tag`, `_draw_{apep,mummy,sand,seal}_forecast`, dicionários `_threat_on/_secs/_pop/_linger`);
  cenário de probe `threat_10s`; `tests/test_threat_announce.gd` (30 ok); `tests/test_intro.gd` atualizado (22 ok).
- **Evidência:** `docs/art-previews/hud-anuncios-10s-2026-12-20/index.html` (vídeo Movie Maker 720×1280 30 fps, 26,6 s,
  `video/anuncios_10s.mp4` + stills + recortes do topo direito quadro a quadro; `tools/art/make_threat_review.py`),
  aberta no Browser; aguardando julgamento visual do criador.

## 7. Decisões de áudio (2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Voz de combo do Anúbis (aprovada em 2026-12-20: A + B, 50/50):** `SoundMix.CHARACTER_VOICES` agora tem
  `"ra"` (`Ra-Ancestral-Falcon.wav`) e `"anubis"` = [`Anubis-Uivo-do-Lobo.wav`, `Anubis-Uivo-do-Guardiao.wav`]; no
  chain ≥ 4 (`GOD_VOICE_MIN_CHAIN = 4`, `_god_voice`) o Anúbis sorteia um dos dois com 50% de chance a cada disparo
  (`randi() % n`), no player dedicado do barramento SFX, pitch 1.0, `GOD_VOICE_DB` 0 dB + canal `voice_anubis`
  (“Voz - Anúbis” em Opções > Som avançado; `snd_voice_anubis` = 1.0). **Histórico:** rodada 1 (síntese, 0,70–0,86 s)
  rejeitada — “nenhum é bom, eu preciso de um uivo mais impactante”; rodada 2 (uivos reais de 2,60–3,05 s)
  rejeitada — “isso é inaceitável, n pode ter duração maior que .8 segundos”; rodada 3 (uivos reais ≤ 0,8 s,
  RMS 0,300): **A “Uivo do Lobo” 0,770 s e B “Uivo do Guardião” 0,791 s aprovados**; C “Alcateia do Duat” não usado.
  Integrados em `assets/audio/gods/anubis/` (cópia exata de `option_a_uivo_lobo.wav` / `option_b_uivo_guardiao.wav`),
  gerador `tools/audio/anubis_voice_v3_sfx.py`, páginas `docs/art-previews/anubis-voz-combo-{v3,v2,2026-12-19}/`
(v3 = rodada 3; `anubis-voz-combo-2026-12-20` = rodada 1; `anubis-voz-combo-v2-2026-12-20` = rodada 2). Teste
  `tests/test_anubis_voice.gd` (20 ok: 2 WAVs ≤ 0,8 s, canal/padrão, chain ≥ 4 sem sobreposição, 200 disparos
  ~50/50, slider) e `test_sound_mix` 45 ok. Sem vídeo novo (pedido do criador). Créditos em `docs/audio-credits.md`
  (11wolf.wav, Data Clock, CC BY 4.0).
- **Chamas do Duat (4ª magia do Anúbis) — som:** kit A "Brasa Azul" aprovado pelo criador e integrado: 5 WAVs
  `assets/audio/duat/anubis_duat_{aim,cast,loop,detonate,out}.wav`, 5 canais próprios `anubis_duat_*`; aim −4 dB, cast −4 dB
  (nota do desenho continua por cima), loop próprio seguindo `flame_amt` × −11 dB, detonate −2 dB no lugar do impacto
  genérico do combo quando `board.last_duat_blast`, out −6 dB quando o último queimado sai; teste `tests/test_duat_audio.gd`
  (81 ok); página `docs/art-previews/anubis-chamas-duat-som-2026-12-19/index.html`.
- **Escolha de carta — `_pick_upgrade`:** o criador confirmou ("sim", 2026-12-20) aplicar também a opção B "Pedra Rachando"
  na melhoria de magia; `_pick_upgrade()` agora toca `_sfx("card_pick", 1.0, 0.0)` (antes `sun_full` 1,15× −4 dB), no
  mesmo canal `sun_full`; probes `probe_card_select_sfx.gd`/`probe_relic_pick_sfx.gd` silenciam `card_pick` nas audições.
  Desde 2026-12-23 as escolhas tocam os sons próprios do cartaz (§28), que o criador ainda não ouviu.


## 8. Banner das Múmias Vermelhas: múltiplas faixas não-simétricas (regra do criador, 2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

Criador (sobre o banner "MÚMIAS VERMELHAS!"): "isso devia ter um visual próprio também, não só uma faixa vermelha mas
sim múltiplas faixas não-simétricas".

- **Visual próprio:** o banner `kind == "mummy"` não usa mais o slab único carmesim. Em `_banner()` ele cria um DrawBox
  `_draw_mummy_banner` (900×200 em (-90, -10)) com **11 faixas de bandagem sobrepostas e não-simétricas** (3 faixas de
  fundo que fecham as aberturas entre as caudas e as duas faixas largas — correção do criador: "preenche essa parte
  aberta" — + 8 faixas na frente) desenhadas por
  `_mummy_strip()`: comprimentos, larguras (16–78 px), inclinações e alturas diferentes; pontas rasgadas em V com fios
  soltos; trama de tiras (nervuras inclinadas alternando claro/escuro); dobras de comprimento; mancha mais escura perto
  de uma das pontas; contorno escuro + fio de luz na borda de cima; sombra deslocada (6, 9) como nos cards de papel.
  Cores: `#8e2a22` (vinho-carmesim), `#b23a2a` (carnelian), `#6e1f1b` (vinho), `#d0583a` (ferrugem), `#a23a2c`
  (tijolo), `#7d241e` (vinho escuro), `#c4472f` (carnelian-claro, faixa diagonal), `#8e2a22` (fragmento).
  Faixa 7 (diagonal 66,16 → 164,170) cruza só o lado esquerdo; caudas assimétricas de cada lado (esquerda: fina em cima,
  média embaixo, diagonal; direita: fina curta em cima, larga descendo, fina embaixo, fragmento no topo).
- **Texto:** creme, agora com contorno vinho `Color("45130f")` (outline 8) e sombra `Color(0.13, 0.03, 0.025, 0.8)`
  deslocada (0, 3) para ler sobre as emendas; sem brilho (sheen pulado para `"mummy"` também).
- **Implementação:** `scripts/game_3d.gd` (`_draw_mummy_banner`, `_mummy_strip`, `_mummy_pt`, ramo `kind == "mummy"` em
  `_banner`); cenário de probe `mummy_banner` (onda real de 2 múmias); `tests/test_seal_block.gd` ajustado (checagem da
  condição de sheen; 111 ok) e regressão sem falhas (areia 85, intro 22, threat_announce 30, board 85, múmia 111).
- **Evidência:** o criador pediu só um print ("me da um print só, n precisa de video"); página final de print
  `docs/art-previews/banner-mumias-faixas-2026-12-20/print.html` (still único `img/print_banner_mumias.png`,
  aberta no Browser). A versão anterior com vídeo Movie Maker (`index.html`, `video/banner_mumias.mp4` +
  stills, `tools/art/make_mummy_banner_review.py`) também está na pasta. Aguardando julgamento visual do criador.

## 9. Ankh do Retorno: opção A (Virada) e opção B (HUD) aprovadas, half tone fora dos blocos e HUD B completo (2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Efeito de transformação:** o criador aprovou a **opção A "Virada do Ankh"**; `ankh_fx_style` inicia em `1` e
  `_parse_ankh_fx_style()` devolve `1` sem flag (padrão do jogo). `--ankh-fx=0` mantém o caminho antigo (estilhaço + pop);
  `--ankh-fx=2|3` seguem como protótipos do efeito de transformação (Retorno das Areias / Cunhagem do Ankh). Página da
  aprovação: `docs/art-previews/anubis-ankh-transform-2026-12-20/index.html`.
- **Half tone dos blocos (regra do criador):** durante a escolha do bloco destruído **não existe halftone sobre o campo de
  blocos**. Em `scripts/fx/halftone_dim.gdshader`: `block_opacity = 0.0` e `block_rect = vec4(116.0, 207.0, 488.0, 966.0)`
  (cobre as células em Z_PIECE). O véu de halftone escuro continua só no ambiente ao redor do quadro (abaixo do HUD,
  layer 4) e some ao entrar em `place`. Vale para qualquer HUD (inclusive `--ankh-hud=0`).
- **HUD do Ankh — Opção B "Estandarte de Faiência" aprovada e agora PADRÃO:** `ankh_hud_style` inicia em `2` e
  `_parse_ankh_hud_style()` devolve `2` sem flag; `--ankh-hud=2` continua aceito, `--ankh-hud=1` mantém o Papiro do
  Escriba como alternativa animada, `--ankh-hud=0` mantém o painel sépia anterior e o valor 3 (opção C "Lintel Pintado")
  ou qualquer valor desconhecido é ignorado caindo no padrão 2. A opção C continua apagada e ignorada (não existem
  `_draw_ankh_hud_3`, `_ankh_hud3_frieze`, `_ankh_arch_pts`, captura nem página dela).
- **Roxo do fundo do personagem (pedido do criador):** o pano do Estandarte trocou o azul pelo roxo do retrato do Anúbis
  (`HUDB_GODS["anubis"].bg = #8a4d65`) um pouco mais escuro: `ANKH_HUD2_CLOTH = #6a3a4e` (externo, ~24% mais escuro),
  `ANKH_HUD2_CLOTH_HI = #7c445a` (interno, ~12% mais escuro), `ANKH_HUD2_BADGE_BG = #3b2131` e
  `ANKH_HUD2_TRACK = #2c1623`. Dourado da haste/frisos/medalhão, placas de faiança, esmalte turquesa (coral no aviso) e
  texto creme ficaram iguais.
- **Versão completa — todas as opções + especiais (Lv.1/Lv.2/Lv.3):** o HUD B cobre as **3 escolhas** do Lv.1 (placas
  68/12, y0 304, placa 66, V 392/356, trilho 301) e as **5 escolhas** do Lv.2/3 (placas 62/8, y0 302, placa 62, V 398/360,
  trilho 297, balanço ×0,8 para não colidirem). Todo bloco especial (`sp != ""`, incluído no Lv.3) recebe:
  1. **aura dourada** atrás da placa (brilho pulsante + 4 faíscas orbitando) e **anel dourado pulsante** por cima da
     sombra da placa (desenhado depois das placas para não sumir);
  2. **medalhão de gema** no canto superior direito com emblema por tipo: `wild` estrela de 4 pontas em gema creme,
     `gold` losango em gema dourada, `coin` aro + ponto, `radiant` sol de 4 raios, `light_burst` estrela de 6 raios,
     `mummy` faixas de linho em gema carmim, `sand` 3 grãos em ocre, `seal` selo quadrado em cinza, `scale` rachadura
     em cinza. A placa escolhida leva medalhão, aura e anel para a bandeirola de colocação.
  - **Código:** `scripts/game_3d.gd` — `ankh_hud_style = 2`, `_parse_ankh_hud_style`, `ankh_hud_hover_k` (5 slots),
    `_ankh_hud_tick` (5 chips), hover por `InputEventMouseMotion` com margem 4 px, constantes `ANKH_HUD2_*`,
    `_ankh_hud2_sp_col/_sp_badge/_sp_aura/_sp_ring`, `_ankh_hud2_plaque` (medalhão), `_ankh_hud2_rod` (miolo ameixa) e
    `_draw_ankh_hud_2` (layout dinâmico 3/5; duas passadas: fios/halos/auras atrás, placas/anéis na frente).
- **Evidência (B completa):** `docs/art-previews/anubis-ankh-hud-b-completo-2026-12-20/index.html` — dois vídeos gravados
  **sem flag de HUD** (padrão B): Lv.1 com 3 escolhas (5,77 s, 173 quadros, `tests/probe_ankh_hud.gd`,
  `captures/anubis/ankh_hud_b3.avi`) e Lv.3 com 5 escolhas + especiais `wild`/`mummy`/`gold` (5,63 s, 169 quadros,
  `tests/probe_ankh_hud_full.gd`, `captures/anubis/ankh_hud_b5.avi`), + vídeo de referência do HUD 0; stills, close 2×3
  (3 escolhas × 5 escolhas + especiais), close ampliado das 5 placas com anéis/medalhões, contatos de abertura, hover
  nos 5 chips + aviso, colocação, fluxo de 6 quadros, antes × depois do halftone e legenda dos 9 especiais; montagem
  `tools/art/make_ankh_hud_review.py`; aberta no Browser; aguardando julgamento visual do criador.
- **Correção (2026-12-20, bloco especial na Virada do Ankh):** o criador estranhou o bloco dourado devolvido pelo Ankh
  no vídeo de Lv.3 ("esse bloco assim tá certo? quando troca parece bug nos ultimos segundos"). Diagnóstico: o bloco
  final é o bloco dourado normal do jogo (`sp = "gold"`: face em folha de ouro + glifo creme, idêntico a um bloco
  dourado natural); o bug real era que `_pose_ankh_fx` trocava malha/material sem aplicar os uniforms especiais do
  bloco mostrado — o ankh dourado ficava teal durante todo o giro e só virava dourado quando o FX terminava.
  Correção: `_ankh_fx_apply_visual(mi, b)` (gilded, wild, wrap_anim/wrap_white, sand_film/sand_wear, shine) aplicado
  no estilo 1 (antigo enquanto gira, novo a partir da meia-volta), no estilo 2 (fase viva) e no estilo 3 (preparo =
  antigo, cunhagem = novo). Vídeo de Lv.3, stills, contatos e `img/correcao_bloco_dourado.jpg` (antes × depois +
  natural × devolvido) refeitos. Se o criador quiser mais contraste no glifo do bloco dourado, é ajuste à parte no
  shader `gilded` (vale para todos os blocos dourados).
- **Bloco dourado com glifo visível + todos os blocos na variação dourada (2026-12-20):** o criador pediu "corrige o
  visual do bloco dourado então, o ankh deve estar notavelmente visivel nele" e "me dê todos blocos com essa variação
  dourada, eu tbm tenho que ver se precisam de correção também". Em `prototypes/egistone/stone_common.gdshaderinc`
  (`if (gilded > 0.0)`): a face pintada vira folha de ouro mais rica (`base * 0.24 + gold * vec3(0.95, 0.72, 0.32) *
  (0.66 + fx.g * 0.34)`) e o glifo passa a ser **bronze escuro** (`vec3(0.050, 0.022, 0.009)`) com um lábio dourado
  claro na borda (`gold * vec3(1.0, 0.90, 0.62) * clamp(glyph*(1-glyph)*4,0,1) * 0.55`). Vale para todo bloco `sp =
  "gold"` (inclusive devolvidos pelo Ankh e o bônus dourado de Ra); face segue metálica e glifo fosco. Evidência:
  `docs/art-previews/bloco-dourado-todos-os-blocos-2026-12-20/index.html` — vídeo Movie Maker 450×800 30 fps 3,1 s
  (93 quadros) da vitrine com os 5 símbolos dourados (sol, pirâmide, escaravelho, ankh, olho) na fileira de cima e os 5
  normais embaixo, contatos antigo × novo × normal, closes de cada símbolo; probe `tests/probe_gold_blocks.gd`,
  montagem `tools/art/make_gold_blocks_review.py`, gravações `captures/anubis/gold_{old,new}.avi`; aberta no Browser;
  aguardando julgamento do criador (se algum símbolo ainda precisar de ajuste). A página do HUD B foi atualizada com o
  vídeo de Lv.3 regravado com este bloco dourado e a folha `img/correcao_bloco_dourado.jpg` refeita.
- **Bloco dourado v2 — sparkles, brilho e o 6º bloco (lótus) (2026-12-20):** o criador perguntou por partículas de sparkles/brilho
  e pela variação dourada do "bloco branco e azul" (lótus, símbolo 5, ativo com `board.types = 6` a partir da fase III).
  Em `scripts/game_3d.gd` (`_pose_piece`, ramo `b.sp == "gold"`): `_spark` dourado ~3,2/s (motas subindo, vida 0,5–0,9 s,
  tamanho 0,09–0,15, grow 0,45), estrela de brilho de 4 pontas via `coin_fx.coin_twinkle(pos + off, false)` a cada ~0,62 s
  e glint deslizante `shine` (`gk = fmod(time + P.phase * 0.47, 2.4) / 0.52`). No shader (`if (shine > 0.0)`):
  `e += vec3(1.0, 0.88, 0.56) * band * gilded * (0.25 + 0.48 * fx.g)`. O probe `tests/probe_gold_blocks.gd` agora usa
  `board.types = 6` e mostra os 6 dourados (sol, pirâmide, escaravelho, ankh, olho, lótus) sobre os 6 normais;
  `captures/anubis/gold_old.avi` (fórmula antiga, sem partículas/brilho) × `gold_new.avi`; página
  `docs/art-previews/bloco-dourado-todos-os-blocos-2026-12-20/index.html` reaberta no Browser com vídeo, contato de
  sparkles (16 quadros), contatos antigo × novo × normal e closes dos 6; vídeo de Lv.3 do HUD B regravado (`_v4`) e
  folha `img/correcao_bloco_dourado.jpg` refeita com o bloco dourado novo.
- **Testes:** `test_ankh_audio` 67 ok, `test_anubis_run` 56 ok, `test_anubis_spells` 109 ok. Nada commitado por esta sessão.


## 10. Ajuste das ondas negativas (criador, 2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

Criador: "quero que faça com que Selo e mumia sejam mais raros por numero de fase; ja areia seja mais constante e
normal e surge desde a fase 2, as pedras devem surgir apartir da fase 5 e o selo só começa a surgir apartir da fase 6,
muito mas muito raramente vir mais do que 1. quanto as areias, elas podem chegar em um numero aleatorio de 1 a 5, com
5 tendo chance de 10% + 2% por fase. de resto os outros valores você define".

- **Sem atalho por tempo para areia/pedras/selo:** a ativação dessas ondas agora é só por fase (`*_wave_active(phase,
  _time)` ignora `time`). Múmia mantém fase ≥ 2 ou tempo > 20 s.
- **Areia (constante, fase ≥ 2):** `SAND_ACTIVE_LEVEL = 2`; 1º timer 30 s; intervalo **constante 32 s**
  (`SAND_INTERVAL`); quantidade aleatória de **1 a 5** por onda (`sand_roll_count(phase, rng)`), com 5 tendo chance
  `10% + 2% × fase` (cap 60%: 14% na fase 2, 20% na 5, 30% na 10, 60% na 25+); o resto divide entre 1–4 com pesos
  `[max(18, 44−1,4·fase), 30, 14+0,6·fase, 12+0,6·fase]` (1 sempre o mais provável, 3–4 sobem devagar com a fase).
  `sand_next_count` da 1ª onda é sorteado no primeiro frame em que a onda fica viva (`sand_armed`); depois de cada onda
  `sand_count_for_phase(phase)` sorteia a próxima. O card de 10 s anuncia exatamente o número sorteado.
- **Pedras (fase ≥ 5):** `APEP_FIRST_LEVEL = 5` (run livre só por fase; jornada continua só nos estágios com
  `apep`). Run livre: 1º timer 30 s; intervalo `max(20, 36 − 2·(fase−5))` (36 s na fase 5, 30 s na 8, piso 20 s);
  quantidade `clamp(1 + (fase−5)/2, 1, 4)` (1 nas fases 5–6, 2 em 7–8, 3 em 9–10, 4 a partir da 11), sorteada/armada
  no primeiro frame vivo (`apep_armed`).
- **Múmia vermelha (mais rara por fase):** intervalo `30 + 3·(fase−2)` s (30 s na fase 2, 39 s na 5, 54 s na 10,
  84 s na 20); quantidade 1 até a fase 7, 2 a partir da fase 8 (máx. 2).
- **Selo (fase ≥ 6, muito raro > 1):** `SEAL_ACTIVE_LEVEL = 6` (sem atalho de tempo); intervalo
  `46 + 4·(fase−6)` s (46 s na fase 6, 62 s na 10, 102 s na 20); quantidade quase sempre 1 — chance de 2 =
  `clamp(2% + 1%·(fase−6), 2%, 10%)` (`seal_roll_count(phase, rng)`; nunca 3).
- **Implementação:** `scripts/data.gd` (`apep_interval_for_phase`, `apep_count_for_phase`, `sand_five_chance`,
  `sand_roll_count`, `seal_two_chance`, `seal_roll_count`, `_wave_rng` + `_ready().randomize()`, constantes
  `SAND_INTERVAL`, `SAND_FIVE_*`, `SEAL_TWO_*`); `scripts/game_3d.gd` (`apep_armed`/`sand_armed`, arming no primeiro
  frame vivo, fórmulas da onda de Apep via Data, `_threat_wave_live("apep")` só fase ≥ 5; cenários de probe
  `sand_block`/`seal_*`/`threat_10s` agora setam `phase`).
- **Testes:** `test_sand_block` (85 ok; intervalo constante 32 s, ativa só fase ≥ 2, distribuição de 5 verificada com
  6000 sorteios por fase: 14% na fase 2, 20% na 5, 30% na 10), `test_seal_block` (111 ok; fase ≥ 6, intervalo
  crescente, chance de 2 = 2% na fase 6 / 6% na 10 / cap 10%, nunca > 2), `test_mummy` (111 ok; intervalo 30→84 s,
  count 1 até 7 e 2 da 8), `test_threat_announce` (30 ok), `test_journey_3d` (810), `test_anubis_run` (56),
  `test_anubis_spells` (109), `test_board` (85), `test_intro` (22), `test_wave0` (9), `test_wave1` (12), `test_meta`
  (45) — 0 falhas.

## 11. Purga da versão 2D e decisões de GDD (criador, 2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

O criador ordenou: "oblitera literalmente TUDO relacionado a versão antiga 2D do jogo eu não quero absolutamente
NADA remanescente daquilo" e respondeu às perguntas de ambiguidade do GDD. Decisões registradas:

- **GDD em inglês** (`docs/GDD.md` reescrito do zero, v3, 2026-12-20).
- **Deuses com arte:** só existem **Ra, Isis, Anúbis, Set e Sobek** (`Data.GOD_IDS`); Horus, Thoth, Sekhmet e
  Bastet foram **removidos do jogo** (dados, strings, conquistas, backgrounds de região). Jogáveis hoje: **só Ra e
  Anúbis** (`Data.ACTIVE_GOD_IDS`); Isis, Set e Sobek ficam na galeria como "em breve" (`GODS_SOON`).
- **Purga 2D (tudo, inclusive dados antigos):** apagados `scripts/game.gd`, `scripts/sky_item.gd`,
  `scripts/tile_fx.gd`, o desenho 2D de `board.gd` (powers/itens do 2D, partículas e `_draw*`), o hook `--capture`
  e `tests/capture.gd`, `assets/art/regions` + `tools/art/regions.py`, as famílias de conquistas de item, poder
  e segredos (só o `game.gd` 2D escrevia `secret_*`), os dados de poderes/passivas/itens do 2D e os docs 2D
  (`README` antigo, `docs/tetris-attack-study.md`, `docs/tetris-decisoes.md`, `docs/direcao-de-design.md`).
  `docs/tile-effects-rule.md` foi atualizado para o 3D. Nenhum código da versão 2D permanece.
- **Conquistas:** **551 implementadas hoje** (saíram 4 deuses × famílias + itens + poderes + segredos; 870 → 551).
  A meta oficial continua **888 até o 1.0** — o que falta volta junto com conteúdo que ainda não está no jogo.
  Alvos de relíquias distintas revistos para 26 no máximo (24 normais + 2 malditas).
- **Relíquias:** removidas **Eye of Ra Amulet** e **Coil of Apep** (só afetavam itens do céu do 2D; não faziam
  nada no 3D): 24 normais + 2 malditas + 3 sinergias; Altar só sorteia relíquias utilizáveis.
- **Ascensão:** no jogo desde então, só no Infinito (GDD §8.1).
- **Fases:** as fases **continuam além da 8** no GDD (conquistas até 32 e curvas de onda até 20+); o código hoje
  para na fase 8 — pendência registrada no GDD §13.
- **Jornada:** o correto é **só Ra + Anúbis + Duat** (9 estágios: 4 + 4 + 1 final); por ordem do criador isso
  ficou **só registrado no GDD** por enquanto — o código ainda roda o mapa legado de 33 estágios (8 regiões + Duat).
- **Feira do Nilo:** loja oficial do Infinito (11 cartas, `shop_coins`, reroll 40); entrada no menu a definir.
- **Tutorial, Codex e estatísticas/histórico:** no jogo desde então (GDD §9).
- **Anúncios recompensados:** os 3 (continuar 1×, reroll extra, dobrar ouro) ficam como planejados; hoje só
  "continuar 1×" está ligado (anúncio simulado em `scripts/ads.gd`).
- **Onda de múmia:** mantém o atalho de tempo (fase ≥ 2 ou tempo > 20 s) — única onda com atalho.
- **Pedra:** mantém os dois comportamentos (10 toques / 6 com Cinzel de Obsidiana quebram e removem;
  match ao lado racha e vira bloco normal).
- **"Universal" = curinga** (combina com qualquer bloco: bloco wild, múmia universal branca, Arco-Íris da loja).
  O bloco de selo é "sem figura e sem cor" e não combina (não é universal).
- **Sobek:** título `GOD_SOBEK_TITLE` = "Lord of the Nile" / "Senhor do Nilo".
- **Título do GDD:** `docs/GDD.md`; decisões de bloco continuam aqui, separadas do GDD.

## 12. Anúbis: visual da Múmia Viajante (1ª magia) — reprovado e depois aprovado após correção (criador, 2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- O criador esclareceu: "eu não me lembro de ter aprovado absolutamente NADA sobre o visual da mumia da primeira
  magia". **Não existe aprovação do visual da Múmia Viajante (`mummy_path`)**: o enfaixamento de 1,5 s e a múmia
  andando na cor do bloco / branca universal são a implementação base da v3 (`docs/art-previews/anubis-2026-12-19/`),
  que ficou aguardando julgamento e nunca foi aprovada. Apenas o **som kit C "Sopro do Duat"** foi aprovado e integrado.
  O visual da Múmia Viajante fica registrado como **em aberto / não aprovado** até o criador julgar (rodada de
  3 protótipos visuais feita em 2026-12-20; ver abaixo).
- Pelo mesmo critério, o visual das **Chamas do Duat** também não tem aprovação registrada; só o som kit A "Brasa Azul"
  foi aprovado.
- **Rodada de 3 protótipos visuais da Múmia Viajante (2026-12-20, aguardando julgamento do criador):** pedida pelo
  criador ("sim" à rodada de 3 protótipos de enfaixamento + múmia andando). Flags `--mummy-fx=1|2|3`:
  1 "Casulo do Duat" (faixas diagonais em hélice + cambaleio pesado), 2 "Vórtice de Linho" (faixas cruzadas em X
  descendo do topo + pulinho saltitante com torção), 3 "Marcha do Guardião" (faixas largas em 4 pulsos + marcha
  solene com pulo reto e queda pesada). Página `docs/art-previews/anubis-mumia-viajante-visual-2026-12-20/`
  (4 vídeos: base v3 de referência + 3 opções). O padrão do jogo continua a **base v3** (`--mummy-fx=0`, não
  aprovada). Os protótipos seguem a regra dos efeitos em blocos: só shader + animação da própria peça, sem
  partículas de linho no bloco (a base v3 mantém as suas). Código: `scripts/game_3d.gd` (`mummy_fx_style`,
  `_wrap_anim_val`, ramos em `_pose_piece`), `prototypes/egistone/stone_common.gdshaderinc` (padrões em
  `wrap_anim > 1`), probe `tests/probe_mummy_visual.gd`, builder `tools/art/make_mummy_visual_review.py`.
  Testes: test_mummy 111, test_anubis_run 56, test_anubis_spells 109, test_ankh_audio 67, test_anubis_voice 20 —
  0 falhas. Nada commitado.
- **Escolha do criador e correção da Opção C (2026-12-20):** o criador escolheu a **opção C "Marcha do Guardião"**,
  com duas correções: "não é pras faixas serem claras" e "eles só se movem durante o meio tempo de um match".
  Aplicado: (1) `mummy_fx_style` agora inicia em **3** e `_parse_mummy_fx_style()` devolve 3 sem flag (padrão
  `--mummy-fx=3`; 0/1/2 continuam como referência/alternativas); (2) shader do enfaixamento em
  `stone_common.gdshaderinc`: linho = `own_color * 0.88` (era `* 1.35 + 0.10`), costuras/sombras escuras, fio dourado
  discreto (0,12), glifo pulsante da Marcha reduzido (0,55 → 0,32); só a múmia branca universal mantém linho claro
  (0,84/0,80/0,72); (3) `game_3d.gd`: balanço entre passos/bob/brilho só com `board.rise_pause > 0`; removidos
  pop/estica/balanço de entrada nas opções 1–3 (`b.pop` pulado para múmias andarilhas em IDLE; `_on_walker_ready`
  sem faíscas nem shake); `rot.x/rot.y` genérico das peças pulado nas múmias andarilhas; `_find_hint_pair` ignora
  blocos em enfaixamento e múmias andarilhas (para o hint nunca empurrá-las fora do stop); (4) probe
  `tests/probe_mummy_visual.gd` agora faz um arrasto real do jogador (`board.press/drag/release`: fileira 7, col 2 →
  col 3), que fecha o 5+4 match e abre o rise stop; 256 quadros (8,53 s), 720×1280. Evidência:
  `docs/art-previews/anubis-mumia-viajante-visual-v2-2026-12-20/index.html` (vídeo corrigido × anterior rejeitada,
  contatos de enfaixamento, paradas antes do match, arrasto+match, passo a passo, andar no stop; diffs médios da
  face: anterior 4,4–7,4 × corrigida 0,000). Testes: test_mummy 111, test_anubis_run 56, test_anubis_spells 109,
  test_board 85 — 0 falhas. Nada commitado; aguardando julgamento do visual corrigido.
- **Correção do criador sobre o andar das múmias (2026-12-20):** "PQW A MERDA DAS MUMIAS DO ANUBIS FICAM PARADOS
  99% DO TEMPO É PRA SE MOVEREM PRA AJUDAR A FAZER COMBOS QUANDO TÁ NO TIME STOP DE UM MATCH PQ ELES FICAM
  APRADOS OU SÓ SE MOVEM 1 VEZ EU NUCNA PEDI PRA ELES SÓ SE MOVEREM A MERDA DE UMA VEZ". Causa: cadência
  `WALK_FIRST 0.10 / WALK_ANIM 0.30 / WALK_STEP 0.46` e o relógio `walk_t` só corria ocioso — período real de 0,76 s
  por célula, então uma parada de 4-match (0,4 s) só cabia 1 passo. Corrigido em `scripts/board.gd`:
  `WALK_FIRST = 0.05`, `WALK_ANIM = 0.12`, `WALK_STEP = 0.15` e `walk_t` desconta também durante a animação do
  passo (passos contínuos): 3 passos numa parada de 0,4 s (4-match), 6–7 numa de 1,0 s; a múmia continua andando
  até fechar o match/combo ou a parada acabar (continua só andando com `rise_pause > 0`). **Segundo bloqueio
  encontrado (2026-12-20, "AINDA N SE MEXEM ... ELES NÃO FUNCIONAM"):** o relógio de `rise_pause` descontava
  durante o CLEAR/FALL do próprio match (CLEAR_TIME 0,45 s > parada de 0,4 s), então a parada inteira era consumida
  com o tabuleiro em animação e `walk_next_cell` não achava caminho em células CLEAR/FALL (ou acabava antes de
  os blocos assentarem). Corrigido em `scripts/board.gd`: novo `_board_settling()` (qualquer peça SWAP/CLEAR/FALL ou
  `fy < 0`); `_update_rise` só desconta `rise_pause` quando o tabuleiro está assentado e `_update_walk_mummies`
  espera esse momento — a parada inteira (0,4 s / 1,0 s / até 4,0 s) fica disponível nas células estáveis.
  Testes: test_anubis_spells **116 ok** (parada de 0,4 s faz a múmia andar 2 células e limpar o match; novo
  `test_mummy_walk_real_match_stop`: 5-match real mantém a parada congelada durante o CLEAR e depois a múmia anda
  2+ células e fecha o match verde), test_mummy_audio 55, test_mummy 111, test_board 86, test_relics_new 22,
  test_wave1 12, test_sequence 63.
- **Aprovado pelo criador (2026-12-20): "aprovado" ao visual corrigido da Opção C "Marcha do Guardião"** —
  agora é o visual aprovado da Múmia Viajante (`mummy_fx_style = 3`, padrão do jogo; `--mummy-fx=0|1|2` ficam como
  referência/alternativas). Aprovado como entregue: faixas escuras na cor do próprio bloco (`own_color * 0.88`,
  costuras escuras, fio dourado discreto), glifo pulsando contido em 0,32 por baixo do linho, múmias
  completamente imóveis fora do meio tempo do match (andam só com `board.rise_pause > 0`), linho claro mantido nas
  múmias brancas universais (0,84/0,80/0,72), regra dos efeitos em blocos (sem partículas no bloco). Evidência:
  `docs/art-previews/anubis-mumia-viajante-visual-v2-2026-12-20/index.html`. Nada commitado.

## 13. Temas dos deuses na seleção (criador, 2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- Pedido do criador: "quanto aos outros personagens apenas deixe planejado, implemente as musicas temas do anubis
  e do ra", com o pacote `egistone-themes-selecao-volume-igualado.zip` (5 MP3 + README). **Dúvidas perguntadas
  antes de implementar:** fim da faixa = **"Fica em silêncio"** (não reinicia); Isis, Set e Sobek = **"Só registro
  em docs"** (os MP3 deles não entram no projeto).
- **Integrados (cópia byte-idêntica do pacote, sem edição/reprocessamento):**
  `assets/audio/themes/theme_ra.mp3` (1:17, 104 BPM) e `assets/audio/themes/theme_anubis.mp3` (1:21, 108 BPM) —
  MP3 192 kbps, estéreo, 48 kHz, instrumentais, volumes já igualados no pacote (~−11,3 a −11,7 LUFS).
- **Regra na tela Deuses (`scripts/menu.gd`):** a theme do deus em destaque (`gods_view`: Ra ou Anúbis) toca no
  barramento **Music** (o volume de Música das Configurações vale; sem canal novo em Som avançado), pitch 1.0,
  ganho próprio 0 dB, **uma vez** (`loop = false`): ao terminar fica em silêncio até o deus em destaque mudar.
  Trocar o deus em destaque faz **crossfade de 0,4 s** (`THEME_CROSSFADE`, 2 players); deus sem theme
  (Isis/Set/Sobek) faz fade para silêncio; reconstruir a tela (idioma) ou re-selecionar o mesmo deus não reinicia;
  voltar (`THEME_LEAVE_FADE` 0,35 s) e confirmar o deus (`THEME_CONFIRM_FADE` 0,2 s, antes do wipe de 0,24 s) fazem
  fade-out e param. Na tela de título não toca.
- **Planejado (só docs, sem arquivos/código):** Isis (`theme_isis.mp3`, 120 BPM) e Sobek (`theme_sobek.mp3`, 82 BPM)
  quando forem jogáveis; basta copiar o MP3 e adicionar em `THEMES`. O de Set (`theme_set.mp3`, 115 BPM) entrou em 2026-12-25 (§44).
- **Testes:** `tests/test_theme_music.gd` 61 ok (headless e janela real com áudio; MD5 idêntico ao pacote, durações
  76,85/80,80 s, loop off, mapa só Ra/Anúbis, 2 players no Music, fade-in 0 dB, volume de Música 50% → −6,02 dB no
  bus, crossfade 0,4 s, Isis em silêncio, fim da faixa fica em silêncio, rebuild não reinicia, voltar/confirmar com
  fade-out, sem canal novo em Som avançado). Regressão completa: 0 falhas (test_ui_motion 80, test_sound_mix 45,
  test_journey_3d 810, test_meta 45, etc.).
- **Créditos:** `docs/audio-credits.md`, seção "Character-selection themes" (pacote fornecido pelo criador; sem
  artista/licença externa listada). GDD §11 atualizado.

## 14. Amarras de Linho: visual aprovado agora é o padrão (criador, 2026-12-20)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- O criador cobrou: "CADE A MERDAA DO LAÇO APROVADO MEU DEUS OQ VC FEZ ATÉ AGORA CADE AS MERDA QUE EU APROVEI QUE JÁ
  ERAM PRA TA NA PORRA DO JOGOOOO". O visual aprovado das Amarras de Linho é a **Opção C refinada "Talismã em
  Linhas"** (Opção B "Pilares Enfaixados" em 3D + tiras de linho com 5 selos em fogo azul cada, 1/2/3 tiras por
  nível), já desenhada em `game_3d.gd` como estilo 7 — mas `wrap_fx_style` continuava com **padrão 0** (faixa
  discreta antiga), só acessível com `--wrap-fx=7`.
- **Corrigido:** `wrap_fx_style = 7` e `_parse_wrap_fx_style()` devolve **7 sem flag** (padrão do jogo é o visual
  aprovado); `--wrap-fx=0` mantém a faixa discreta antiga de referência e `--wrap-fx=1..6` os protótipos.
  Conferido em janela real (estilo 7, GLB carregado, faixas 3D + tira central com selos e fogo azul; página de
  origem `docs/art-previews/anubis-talisma-linhas-2026-12-19/`).
- **Teste:** `tests/test_anubis_run.gd` passa a exigir `wrap_fx_style == 7`, `mummy_fx_style == 3`,
  `ankh_hud_style == 2` e `ankh_fx_style == 1` como padrões (59 ok).

## 15. Fases além da 8 (criador, 2026-12-21)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

Decisões fechadas em conversa (uma pergunta por decisão; as de valor foram propostas por mim e aprovadas com "sim", exceto onde indicado). **Implementado em 2026-12-21** (`Data.phase_start_points`, `Data.roman`, `Data.sky_hour_for_phase`, `Data.weights_for_level` travado na 8, `rise_spr_for_phase` em `game_3d.gd`; teste novo `tests/test_phases_above_8.gd` 67 ok; `test_wave1` atualizado para a nova regra de subida, 12 ok; regressão: meta 45, board 86, pack_part2 20, wave0 9, sequence 63, relics_new 22, anubis_run 59, anubis_spells 116, mummy 111, sand 90, seal 111, threat_announce 30, resume 11, journey_3d 810, hud_digits 4 — 0 falhas; `test_text_layout` já falhava antes da mudança, 778 violações no baseline). **O ciclo de céu aguarda o julgamento visual do criador:** `docs/art-previews/ceu-ciclo-fases-2026-12-21/index.html` (vídeo Movie Maker 720×1280 30 fps 33 s + stills das fases VI–XV + quadros da transição VII → VIII; cenário `sky_cycle`). Ponto a julgar: a volta noite → amanhecer reaproveita o tween de 2,5 s, então o céu percorre o dia ao contrário.

- **Pontos por fase:** +15.000 por fase acima da 8 (fase 9 = 70.000, 10 = 85.000, 11 = 100.000, 20 = 235.000, 32 = 415.000). Fórmula linear aprovada ("sim").
- **Subida da pilha:** continua acelerando. Criador pediu "um pouco menos" que a proposta ×0,92 / piso 1,0 s; aprovado **×0,94 por fase e piso de 1,3 s por linha** (2,50 s na fase 8, 2,35 na 9, 1,95 na 12, 1,62 na 15, piso na fase 19).
- **Céu (substituído em 2026-12-28 pela §64: quem manda no céu é a música):** cicla. Ciclo de **6 fases** depois da fase 7 (volta ao amanhecer na fase 8). É mudança visual: exige protótipo com vídeo + stills e página aberta no Browser antes de entrar (a transição noite → amanhecer deve aparecer no vídeo).
- **Fase máxima:** infinito, sem teto.
- **Numeração:** romano completo (XI, XII, XX, XXXII…) no banner, na escolha de relíquia, no game over e no HUD (hoje `_roman` para no X).
- **Raridade das relíquias:** trava na fase 8 (os pesos param nos valores da fase 8).
- **Ondas negativas acima da fase 8:** seguem exatamente a tabela do GDD §5, tetos incluídos (areia: máx. 5 por onda, teto de 60 % para a chance de 5, sem limite de blocos no tabuleiro; Apep máx. 4; múmia máx. 2; selo chance de 2 até 10 %). Múmia e selo continuam ficando mais raros por fase (intervalos crescentes), decisão confirmada pelo criador.
- **Pontos de código afetados (levantamento):** `PHASE_POINTS` e `_check_phase` (game_3d.gd), `_hudb_phase_target` e `_hud_phase_value`, `_apply_rise` / `RISE_SPR_P8` / `RISE_FAST_PHASE`, o `tween` de `hour` em `_check_phase`, `_roman`, `Data.weights_for_level`, `Data.ascension_unlocked`, conquistas de fase (`PHASES` até 32, `ASC_PHASES`), testes `test_meta`, `test_wave1`, `test_pack_part2`, `probe_bg_fx_video`.

## 16. Jornada Ra + Anúbis + Duat (criador, 2026-12-21)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

Decisões fechadas em conversa (valores propostos por mim a partir das fórmulas do mapa legado e aprovados com "sim"; as outras escolhidas pelo criador). **Implementado em 2026-12-21** em `scripts/journey.gd`, `scripts/save.gd` (versão 3) e `scripts/achievements.gd`.

- **Tabela das 9 fases:** ver GDD §8.3 (Ra 1500 pts / 15 sóis / 3 correntes / provação 60 s; Anúbis 2200 pts / 18 pirâmides / 3 correntes / provação 70 s; Duat 150 s). Níveis 1,1,2,2 / 2,2,3,3 / 10; Apep a cada 12 s nas provações e 9 s no Duat.
- **Duat:** abre com 1 estrela na Provação de Anúbis. O deus é **escolhido na hora de entrar** (Ra ou Anúbis). A tela de escolha está no jogo (`scripts/ui/duat_choice.gd`).
- **Saves antigos (versão < 3):** estrelas da Jornada zeradas; desbloqueio de deuses refeito só pelas regras novas (Provação de Ra ou fase 3 no Infinito); conquistas de estrelas/fases da Jornada recalculadas (o ouro já pago fica). Ao recalcular, quem já tinha conquistas de Jornada pode receber o ouro delas de novo ao reganhá-las.
- **Ouro da vitória:** índice da fase de 1 a 4 por região (Duat = 1), como já era.
- **Conquistas da Jornada:** estrelas Ra 6 níveis (2–12), Anúbis 6 níveis (2–12), Duat 3 níveis (1, 2, 3) = 15; fases concluídas 1–9 = 9. Total geral: **488** (eram 551). `Achievements.TOTAL` e os testes `test_meta` e `test_relics_new` atualizados.
- **Testes:** `tests/test_journey_v3.gd` (34 ok: estrutura, valores de cada fase, desbloqueios, conquistas, migração de save v2 → v3); `test_journey_3d` (228 ok, 9 fases); `test_meta` 45; `test_relics_new` 22.
- **Pendente em 2026-12-21** (a tela de escolha do Duat já está no jogo): conferir visualmente o mapa da Jornada com 2 regiões + Duat (protótipo com vídeo + stills); textos de região dos deuses removidos continuam em `locale/strings.csv` sem uso.

## 17. Pausa, retomada e salvamento (criador, 2026-12-21)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Fase da Jornada interrompida:** volta pela **tela-título**, no mesmo botão Retomar do Infinito; com as duas guardadas, abre a mais recente.
- **"Sair para o menu" na pausa:** **guarda** a partida (Infinito, Diário e Jornada). Ouro, recorde e contagem só entram quando ela termina de verdade (antes, sair e retomar pagava ouro repetido).
- **Começar outra partida com uma guardada:** o jogo **pergunta antes** ("Continuar a guardada" / "Começar outra"). Tela e textos aprovados no protótipo em 2026-12-21. "Começar outra" encerra a guardada e paga uma única vez; fase da Jornada encerra sem prêmio.
- **Implementado:** som no jogo exportado (`ResourceLoader.list_directory`), pausa ao perder o foco, reinício na Jornada recomeça a própria fase, cópia `.bak` dos saves e leitura dela quando o arquivo está corrompido. Teste: `tests/test_interruption.gd`.
- **Consertado (2026-12-22):** as ondas esperam a entrada da partida (numa partida retomada, blocos negativos caíam antes de a
  carta de aviso aparecer); a mira continua em câmera lenta depois de uma pausa ou de uma escolha de relíquia ou magia; mirar
  outra magia até 0,3 s depois de lançar o Raio Solar ou o Corte Solar não trava mais o jogo (a primeira, ao cair, apagava
  a mira nova e deixava a tela sem responder). Testes: `tests/test_resume.gd`, `tests/test_interruption.gd`.

## 18. Tela 20:9 e área segura (criador, 2026-12-21)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Tabuleiro em telas altas:** opção **B, no meio**. Ele desce metade do espaço extra; o tamanho dos blocos não muda. A e C foram descartadas.
- **Menus e janelas em telas altas:** aprovados. Botões e rodapé do título na borda de baixo, listas na altura toda, pausa, resultado e relíquia centralizados.
- **Faixa de conquista em telas altas:** fica logo abaixo dos cartões do topo, à mesma distância do 16:9; não desce com o tabuleiro (correção pedida pelo criador).
- **Aviso de conquista na partida, APROVADO (criador, 2026-12-22): opção B "Talhada no paredão"**, no lugar da faixa, levando em conta
  outros pilares e **"visualmente diferente pra cada tipo de pilar"**. `scripts/ui/wall_carving.gd` (`LOOKS`): rocha talhada com
  ouro (a B escolhida), papiro pintado a pincel, pilone com porta que se abre, djed com colar de contas que gira. **Os quatro
  APROVADOS pelo criador (2026-12-22).** **Pilar novo precisa de uma entrada em `LOOKS`** (lugar, shader, tempos
  e pó); `tests/test_wall_carving.gd` cobra isso. Página: `docs/art-previews/escolhas-2026-12-22/index.html`.
- **Protótipo julgado:** `docs/art-previews/tela-20x9-partida-guardada-2026-12-21/`.
- **Implementado:** a área segura vem do próprio celular (`scripts/ui/screen_fit.gd`), só no celular. Cartões, retrato e botão voltar ficam abaixo do furo da câmera; paredões, areia e véus vão até a borda. Teste: `tests/test_tall_screen.gd`.

## 19. Bloco de metal (criador, 2026-12-21)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Visual aprovado no Blender: Mix D** — face martelada com símbolo e cor legíveis e moldura grossa de aço escuro, sem rebites.
  **A versão no jogo foi APROVADA pelo criador (2026-12-22).**
- **Regras:** negativo, não universal, símbolo sorteado; combina só com o próprio símbolo. Ao cair sobre um bloco, esmaga só
  esse bloco e para (areia, selo, Apep e múmia vermelha também); não esmaga outro metal. O esmagado some sem pontos, fora do
  tally e fora do histórico do Ankh. Se os dois caem juntos, o metal esmaga o de baixo ao pousar. Linha formada depois de
  esmagar conta como **chain**. Anda para uma casa vazia ao lado (§56, substitui "só sem vizinhos laterais"). Sai em 1 match ou com magia.
- **Queda:** espera de 0,10 s, com riscos brancos **em pé** (no sentido da queda).
- **Onda:** fase ≥ 9, sem atalho de tempo; 1º timer 60 s; intervalo `max(40, 60 − 3·(fase−9))` s; 1 bloco nas fases 9–12 e
  1 a 3 a partir da 13. Também cai no Duat (nível 10).
- **Carta e banner:** ícone A "Bigorna", banner A "Chapa Martelada".
- **APROVADOS (criador, 2026-12-22):** esmagamento **C "Moído a Pó"** e som **B "Prensa de Ferro"**
  (`assets/audio/duat/metal_{wave,crush}.wav`). `--metal-crush=A|B|C` continua para comparação.
- **Código:** `scripts/board.gd`, `scripts/data.gd`, `scripts/game_3d.gd`, `scripts/run_state.gd`, `scripts/fx/metal_fx.gd`,
  `scripts/fx/metal_streak.gdshader`, `stone_common.gdshaderinc` (`steel`), `tools/audio/metal_sfx.py`.
- **Teste:** `tests/test_metal_block.gd` (116 ok). **Página:** `docs/art-previews/bloco-metal-final-2026-12-21/index.html`.

## 20. Fundo vivo da tela de título (criador, 2026-12-22)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Rá, APROVADO: calor A "Onda de calor".** `scripts/ui/title_alive.gd`, `scripts/ui/title_ambience.gd`,
  `scripts/fx/title_*`, arte em `assets/ui/nilo/alive/`, sons em `assets/audio/title/`. Créditos CC BY dos pássaros em
  Ajustes > Créditos (`CREDITS_SOUNDS`).
- **O calor do sol também passa pelas faixas do Rá (criador, 2026-12-22).** A mesma onda do céu aquece o pano, acende o fio de
  ouro e faz o ar tremer só dentro das faixas (`title_heat.gdshader`, `title_haze.gdshader`). **APROVADO pelo
  criador (2026-12-22).**
- **Anúbis, APROVADO: faixas queimadas em volta do fogo (E).** Elas mantêm o tamanho original e só andam para a direita; a
  lanterna fica à mostra. **Correções do criador (2026-12-22):** depois de queimar, a borda **continua queimando e se movendo
  com brasa, sem queimar o resto**, e **o fogo das faixas é azul**, como o da lanterna. `scripts/ui/title_ribbons.gd`,
  `title_burn.gdshader`, `title_lamp.gdshader`. **APROVADO pelo criador (2026-12-22).**
- **Teste:** `tests/test_title_alive.gd`. **Página:** `docs/art-previews/escolhas-2026-12-22/index.html`.

## 21. Categorias de bloco, desafio do dia e boss fights (criador, 2026-12-21)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Categorias de bloco (texto do criador):** normal = "blocos de cores genéricos de sempre"; especial = "bloco com efeito
  unico positivo ao dar match ou interagir"; interação = "blocos onde o jogador pode clicar, isso inclui alguns negativos
  como as rochas"; negativo = "blocos com efeitos que dificultam o jogo"; universal = "bloco que pode dar match com
  qualquer trio de qualquer cor". Tabela em GDD §4.2.
- **Desafio do dia (GDD §8.2):** abre ao meio-dia e fecha ao **meio-dia seguinte**, na **hora local do jogador**; igual para
  todos; fase 4 / 8 / 12 = 1 / 2 / 3 estrelas; **uma conquista por estrela**; **3 tentativas, +1 por anúncio assistido**;
  sorteio diário de 1 a 3 modificadores, 1 o mais comum; nunca repete o modificador do dia anterior. 15 modificadores do
  criador na tabela do GDD. No jogo desde 2026-12-22 (§29).
- **Dia de boss no desafio do dia (criador, 2026-12-22):** "boss fights também podem estar em eventos do dia com os
  modificadores, fazendo questão de que não sejam selecionados modificadores que deixem a luta impossível". Escolhas: a luta
  **é o evento inteiro**; **1 vez por semana**; estrelas **por tempo**; pontos **4.000 + 2.000 por modificador**. A lista de
  modificadores bloqueados sai da simulação (`tools/sim_boss_modifiers.py`, `tests/sim_boss_modifiers.gd`) e espera o
  criador.
  - **Simulação com magia a cada 8 s (2026-12-22, `tools/sim_boss_modifiers.py`; o robô joga pior que uma pessoa, serve para
    comparar):** 6.000 pontos: 20 % sem modificador, 6 % com "matches criam múmia vermelha", 10 % com "matches criam múmia de
    Anúbis", 16 a 22 % com os outros, 35 % e 54 % com mover para cima e na diagonal. 8.000: 16 % sem nada e nos pares sem
    múmias, 0 a 12 % nos pares com elas. 10.000: 4 % sem nada, 0 a 8 % com qualquer trio, também com movimento extra.
    Continua aguardando o criador, item por item.
- **Boss fights (GDD §8.4):** nas **Provações da Jornada** e no Infinito **a cada 10 fases, depois da loja** (entrando ou
  pulando); a loja abre **a cada 5 fases**. Provação de Ra = boss Anúbis; Provação de Anúbis = boss Ra (espera as
  maldições de Ra). Pontos: **4.000 + 2.000 por ordem do boss na Jornada**; no Infinito, os 15.000 da própria fase. Só se
  perde com a pilha no topo. Estrelas por tempo (tempos a definir). Sem ondas normais durante a luta.
- **Maldições:** uma a cada **8 s** (eram 10; criador, 2026-12-22), sorteio **sem repetir a anterior**. Queimar: match antes dos 2 s **salva** o bloco.
  Fileira enfaixada: não move nem toca, mas **combina normalmente**. Múmia azul: destruída **igual à vermelha**.
- **Ícones:** boss no ícone de magia por **1,5 s** ao conjurar; perigo com mais de 3 matches seguidos do jogador e a partir
  de 90 % dos pontos (treme); vantagem quando o jogador está em perigo.
- **Lugar dos retratos e timer (criador, 2026-12-22):** "deixa o icone/arte dos personagens uns 30px mais pra baixo, em
  batalha, ainda mais uns 20px pra baixo, deixe eles distantes um do outro, além de mostrar o timer da próxima magia que o
  inimigo vai conjurar"; depois "distancia eles mais no VS", com uma seta por retrato num print e a ponta em vermelho.
  - **Partida normal:** retrato 30 px abaixo (`HUDB_DROP`).
  - **Luta:** cada retrato andou o comprimento da sua seta (uns 45 e 65 px para fora, uns 60 px para baixo), igualado dos
    dois lados: centros em x 240 e 480, y 174 (`PLAYER_OFF`, `BOSS_POS`). A distância entre eles foi de 127 para 240 px.
  - **Mais perto (criador, 2026-12-22):** "pode aproximar os icones um pouco, a ideia qé que n fiquem encima das outras huds".
    Centros em x 258 e 428, só o que falta para nenhum ícone cobrir os cartões de pontos, moedas e meta: a distância foi de 240
    para 170 px. O timer anda junto, e o "+pontos" sobe um pouco mais alto, no vão entre os dois. **Visual aguardando o criador.**
  - **Tabuleiro mais baixo (criador, 2026-12-22):** "tem uma alternativa melhor, puxar o tabuleiro mais pra baixo e reduzir a
    areia mais embaixo, a ideia é que de espaço pros 2 icones". Em 16:9 o tabuleiro desce 60 px (`BOARD_DROP`), o que falta
    para o ícone mais alto da luta terminar acima da 1ª fileira, e a areia visível diminui o mesmo tanto. Paredões, cartas de
    magia, medidor, faixas e avisos descem junto. Vale na luta e na partida normal, para o tabuleiro não pular quando o boss
    chega no Infinito. Em 20:9 nada muda (§18). **Aprovado (criador, 2026-12-22: "aprovo tudo").**
  - **Consertado junto:** com papiro, pilone ou djed, um pedaço do paredão de rocha cobria o capitel dos pilares em tela alta (e
    cobriria em 16:9 com o tabuleiro mais baixo). Teste: `tests/test_tall_screen.gd`.
  - **Timer:** carimbo do lado de fora do boss, com os segundos e um anel que esvazia no sentido do relógio, dourado nos 3
    últimos. Troca a linha que ficava embaixo dele. No lado de dentro, junto do carimbo "×N" do jogador, uma IA que só viu
    o quadro leu "×1 por 10 segundos". **Aprovado (criador, 2026-12-22: "aprovo tudo").**
    O timer mostra **só quando** a magia vem, não qual ("só quando ela vem", criador, 2026-12-22), e conta de 8 a 1.
- **Banner das múmias azuis em chamas (criador, 2026-12-22):** "quero que trabalhe no banner das mumias azuis pra ter o efeito
  de fogo do titulo do personagem anubis também, além de queimar as faixas por completo no fim do tempo do banner".
  Escolhas: o fogo entra **pelos dois lados** enquanto se lê; na queima final as palavras **queimam junto**; dura **1,5 s + a
  queima final**; som **já aprovado** (Chamas do Duat).
  - **Feito:** `scripts/fx/burn_banner.gd` e `.gdshader`; o fogo do título virou `scripts/fx/title_burn.gdshaderinc`, usado
    pelos dois, e o título não mudou. As faixas são as mesmas da vermelha (`MUMMY_STRIPS`), que não queima. 1,5 s de leitura,
    1 s de queima, 0,4 s de fagulhas. Com movimento reduzido o fogo fica parado e o banner some sem a queima.
  - **Aguardando o criador:** o visual, a duração da queima (1 s) e a versão de movimento reduzido. Página:
    `docs/art-previews/banner-mumias-azuis-fogo-2026-12-22/index.html` (`tests/probe_burn_banner.gd`,
    `tools/art/make_burn_banner_review.py`).
- **Aviso junto com faixa (criador, 2026-12-22: "aprovo tudo", sobre a sugestão):** o aviso de CHAIN, SEQUÊNCIA, COMBO ou nota
  abre **logo abaixo da faixa** que estiver na tela. Se o aviso chegou antes, ele escorrega para baixo dela. Vale em toda
  partida (`_callout_y`, `_callouts_give_way`).
- **Branco nas orelhas de Anúbis (criador, 2026-12-22: "remova ele"):** eram restos do papel do desenho no recorte. Saíram dos
  cinco retratos que os tinham (normal, vantagem, perigo, magia, derrota); o de vitória já era limpo. O resto da arte não
  mudou (`tools/art/clean_anubis_ears.py`).
- **Voz do boss (criador, 2026-12-22):** "quando o inimigo lança uma magia, ele toca o som de sequencia 4x". A cada maldição
  Anúbis solta o uivo que é dele a partir de 4 matches seguidos (um dos dois, 50 % cada), junto com o som da magia, num
  tocador próprio: não corta a voz do deus do jogador (`BossFight._call_out`).
- **Magia das múmias azuis (criador, 2026-12-22):** "quase imperceptível": os dois cometas voavam atrás do HUD. Das três propostas,
  escolheu **"Cometas"** ("opção A, aprovada, coloque no jogo e oblitere as outras"): dois cometas de fogo azul saem das mãos do
  boss na frente do HUD e explodem no poço, cada um na coluna em que a múmia vai cair; ela sai da explosão. A tela fica
  escurecida até lá e o banner abre **junto com a explosão**, atrás das chamas (criador, 2026-12-22). A coluna é sorteada na saída do cometa (se encher no caminho, sorteia outra).
  Código: `scripts/fx/blue_comets.gd`, `blue_comet.gdshader`, `blue_burst.gdshader`, `ink_fire.gdshaderinc`,
  `Board.pick_mummy_cols`. Página: `docs/art-previews/magia-mumias-azuis-2026-12-22/index.html`
  (`tools/art/make_blue_magic_review.py`). As propostas "Céu rasgado" e "Cortina de fogo" foram apagadas.
- **Som do disparo dos cometas (criador, 2026-12-22):** escolhida a **A "Labareda"** ("opção A, coloque no jogo e apague as
  outras"). Toca quando os cometas saem das mãos (`anubis_comet_throw.wav`, 0 dB, mesmo controle de volume da magia das Chamas do
  Duat). Gerador: `tools/audio/blue_comet_sfx.py`. Vídeo na página dos cometas.
- **Som do golpe final (criador, 2026-12-22):** o som da magia que o jogador junta na cena da derrota acaba no golpe. Antes
  tocava o arquivo inteiro (3,7 s), por cima da vitória.
- **Implementado (2026-12-22) e ligado** (`Journey.boss_trials`; `-- --boss` abre a luta): regras em
  `scripts/board.gd` ("Boss curses"), `scripts/boss_fight.gd`, `scripts/fx/boss_fx.gd`, `boss_flame.gdshader`,
  `boss_linen.gdshader`, `scripts/ui/boss_defeat.gd`, ramo -3 e `blaze` em `stone_common.gdshaderinc`, save em
  `run_state.gd`.
- **Provisório, aguardando o criador:** visual da múmia azul e das 4 maldições; texto "MÚMIAS AZUIS!"; sons (reaproveitados
  dos já aprovados); a fileira enfaixada é sorteada entre as completas; o metal da queima mantém o símbolo do bloco.
- **Teste:** `tests/test_boss_fight.gd` (133 ok). **Páginas:** `docs/art-previews/boss-fight-anubis-2026-12-21/index.html`
  (`tests/probe_boss.gd`, `tools/art/make_boss_fight_review.py`); retratos e timer em
  `docs/art-previews/boss-fight-vs-2026-12-22/index.html` (`tests/probe_vs_hud.gd`, `tools/art/make_vs_hud_review.py`); orelhas, uivo e
  avisos em `docs/art-previews/boss-orelhas-uivo-2026-12-22/index.html` (`tools/art/make_boss_voice_review.py`); ícones mais perto em
  `docs/art-previews/boss-icones-mais-perto-2026-12-22/index.html` (`tools/art/make_boss_closer_review.py`).

## 22. Consertos de regra (criador, 2026-12-22: "sim" aos cinco)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Relógio da fase:** sobreviver e as estrelas por tempo contam `run_time`, que para na pausa, na escolha de relíquia/magia e
  no Ankh. Antes, pausar vencia a Provação e tirava estrelas. O tempo da luta contra o boss usa o mesmo relógio.
- **Meta de símbolo:** quando dois símbolos quebram juntos, cada pedra conta para o seu (vale também para as conquistas).
- **Dica:** só a troca do jogador reinicia a espera de 5,5 s; a múmia vermelha andando sozinha não a esconde mais.
- **Tinteiro e Lente Solar:** só são oferecidos ao deus que tem a magia (hoje, Rá).
- **Textos:** as duas relíquias usam os nomes atuais, "Corte Solar" e "Raio Solar".
- **Corte Solar com um traço só** (criador, 2026-12-22: "sim, deve cortar com um traço só"): nos níveis 2 e 3, se o tempo da
  mira acaba com um traço feito, ele corta. Antes a magia falhava e descansava 10 s. O segundo traço continua possível.
  Com um traço só, o corte **continua esperando o fim da mira** (criador, 2026-12-22: "deixa como esta").
- **Relógio da sequência na mira** (criador, 2026-12-22: "sim"): o tempo da sequência para enquanto uma magia está sendo
  mirada e volta a correr de onde estava. Vale para as magias de todos os deuses.
- **Teste:** `tests/test_fair_play.gd`. `tests/test_journey_3d.gd` atualizado para o relógio novo.

## 23. Transições entre painéis e carregamento (criador, 2026-12-22)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Pedido:** refazer do zero o loading e a transição entre painéis, com pesquisa antes, na estética de "rashuras, psicodelia, areia, particulas, halftone". Vale para o T7 da auditoria (a abertura da partida não pode travar).
- **Quantas opções:** quatro. "É o bastante já, não precisa de mais outros."
- **Fotos reais e curiosidades:** durante as transições aparecem fotos de objetos ou cenários egípcios reais em domínio público junto de curiosidades com fontes conferidas, trazidas por cada transição do seu próprio jeito.
- **Quatro protótipos:** 1 "Canto da areia" (partículas), 2 "Travessia" (rashura), 3 "Pente de tinta" (psicodelia), 4 "Mil sóis" (halftone). Cada um tem troca curta entre painéis (0,8 a 1,2 s, sem foto) e espera longa na abertura do app e na entrada da partida. A entrada aprovada "Vento do Nilo" continua igual e é ela que varre a espera e mostra o tabuleiro.
- **Decisão do criador (2026-12-22): TODAS as quatro entram no jogo.**
  - **Base/principal (padrão desde o início):** **2 "Travessia"** (rashura).
  - **Desbloqueáveis com ouro (recompensas de late game):** **1 "Canto da areia"**, **3 "Pente de tinta"** e **4 "Mil sóis"**.
    - **Moeda (criador, 2026-12-22):** o mesmo ouro que aparece nas telas e no Altar (**`Save.coins`**, giro do Altar = `40`).
    - **Preço (criador, 2026-12-22):** **todos custam 20.000** `Save.coins`.
    - **Onde comprar e trocar (criador, 2026-12-22):** no **Altar** (`scripts/menu.gd`, `_build_altar()`).
    - **O Pente de tinta traz também a pausa de tinta (criador, 2026-12-24):** §42.
  - **Duração do loading:** **mínimo de 8 segundos** (pode passar de 8 s se a compilação de shaders ainda estiver rodando, para não travar nada in-game).
  - **Largada de 3 segundos (criador, 2026-12-22):** acontece **só ao iniciar a partida** (depois do loading), com contagem visual **`3 · 2 · 1`** na tela e um **som característico**, para a partida não começar de imediato sem o jogador perceber.
  - **Onde vale o loading de 8 s, as curiosidades e a pré-compilação silenciosa (criador, 2026-12-22 — corrigido):**
    - **SÓ na transição que entra no tabuleiro** (`start_game`, `start_stage`, `continue_game` em `scripts/main.gd`): usa as animações reais (`fx_desert`, `fx_grains`, `fx_marble`, `fx_suns` ou `fx_calm` com movimento reduzido), traz as curiosidades e os controles aprovados (`∞`, `Outra →`, `Pular »`), segura no mínimo **8 s** (e aquece os shaders silenciosamente em segundo plano na primeira entrada da sessão, estendendo só se ainda estiver compilando).
    - **Abertura do app:** vai **direto para o menu**, sem espera mínima, sem curiosidade e sem controles de loading.
    - **Volta do tabuleiro para o menu:** usa a **troca curta animada** da transição equipada, sem espera mínima e sem curiosidade.
  - **Sem texto técnico no loading (criador, 2026-12-22):** o jogador **nunca** deve saber que está compilando shaders; o loading existe para distrair disso. Sem contador "shaders · X/8 s", sem barra/faixa moderna colada fora da estética.
  - **Modo "loading infinito" + controles no próprio loading (criador, 2026-12-22):** começa **desligado** por padrão. A chave aparece **no próprio loading (`∞`) e também nos Ajustes**. Com ele desligado, **sai sozinho** após os 8 s mínimos e tudo carregado. Com ele ligado, fica parado esperando o jogador escolher entre **prosseguir para a próxima** (`Outra →`) ou **pular** (`Pular »`). Visual e rótulos integrados na linha da duna **aprovados** pelo criador (`∞`, `Outra →`, `Pular »`). Cada uma das quatro transições adapta essa mesma linha ao seu próprio traço (areia na 1, pena na 2, etiqueta de livro na 3, cartucho na 4).
- **Botões do loading refeitos (criador, 2026-12-24):** "o problema é o icone do infinito que nem da pra entender direito que é pra significar, o texto do outra também. é pra refazer os 2 pra deixar mais claro para que servem". **Substitui** `∞`, `Outra →` e `Pular »` em toda esta seção.
  - **Escolha:** botões **"B. Ampulheta"** e faixa **"tinta cheia só que um pouco mais pra cima pra não ter vazamento dos icones"**.
  - **Ampulheta em pé:** "Entra sozinho" ("Starts by itself"). **Deitada:** "Espera por você" ("Waits for you"). Tocar troca `Settings.infinite_loading`. **Folhas escritas:** "Outra curiosidade" ("Another curiosity").
  - **Faixa:** peça do próprio desenho em tinta escura sem transparência. Travessia = duna com hachura; Canto da areia = monte com grãos; Pente de tinta = ondas penteadas; Mil sóis = raios; movimento reduzido = pontos de meio-tom. Cores por loading e por deus.
  - **Medidas:** os ícones chegam a 47 px do fim da tela e a borda da faixa nunca desce de 62; o texto da curiosidade termina a 80 px ou mais. As duas fileiras de pontos continuam; quando a do desenho cairia na borda, ela é desenhada dentro da faixa. Com `Pular »` na tela as duas somem, porque "Outra curiosidade" ocupa o lugar.
  - **Entrada da faixa:** sobe junto com o desenho em 0,5 s (fade com movimento reduzido), para não aparecer de repente sobre o menu. Feito pelo agente, sem pedido do criador.
  - **Código:** `scripts/transitions/loading_controls.gd`, `loading_band.gdshader`, `fx_base.gd` (`WORDS_FOOT`, `row_up`). **Teste:** `tests/test_loading_foot.gd`. **Imagens sem jogar:** `tests/probe_loading_foot.gd`.
  - **Visual no jogo:** aprovado pelo criador em 2026-12-24 ("excelente, comita / caso nao deixei claro, aprovei"). Página: `docs/art-previews/loading-botoes-2026-12-24/index.html`.
  - **Ícone do `Pular` (criador, 2026-12-24):** "pq não fez um icone pro pular? ele parece sem muita logica visual comparado com os outros". Entre porta do templo, avançar e tabuleiro, escolheu **"opção C"**: o tabuleiro com as pedras e a próxima caindo, na mesma letra e no mesmo traço dos outros dois. O » e a linha embaixo da palavra saíram.
- **Base de curiosidades (criador, 2026-12-22: "mantem estas e adicione as novas"):**
  - Mantém as **12 curiosidades com foto** de domínio público do protótipo **e adiciona os 45 itens** de `docs/curiosidades-egito.md` (total: **57**, com rótulos *Mito*, *Conto antigo*, *História*, *Curiosidade* e *Cotidiano*, EN + PT, leitura em até 10 s, 130 links HTTP 200 verificados).
  - **Fotos dos 45 itens novos (criador, 2026-12-22):** caçar fotos reais de domínio público para os que tiverem; caso não tenham, **não** usar alternativas — deixar apenas o texto + fontes.
  - **Mais 20 (criador, 2026-12-26: "já da pra colocar mais umas 20 novas curiosidades no loading"):** itens 46 a 65 de `docs/curiosidades-egito.md`, no mesmo formato e na Travessia como os outros 45. Total: **77** (**29** com foto exata em domínio público, **48** só texto + fontes). Temas e textos escolhidos pelo agente. **Aprovadas pelo criador em 2026-12-26** ("estas estão aprovadas, adicione mais 10 curiosidades").
  - **Mais 10 (criador, 2026-12-26):** itens 66 a 75, no mesmo formato e na Travessia. Total: **87** (**32** com foto exata em domínio público, **55** só texto + fontes). Temas e textos escolhidos pelo agente. **Aprovadas pelo criador em 2026-12-27.**
  - **Mais 15 (criador, 2026-12-28: "mais 15 novas curiosidades seguindo as guidelines"):** itens 76 a 90, no mesmo formato e na Travessia. Total: **102** (**44** com foto exata em domínio público, **58** só texto + fontes). Temas e textos escolhidos pelo agente. **Aguardando a aprovação do criador.** Página: `docs/art-previews/curiosidades-15-2026-12-28/index.html`.
  - **Recorte de todas (criador, 2026-12-28: "recorte de todas que podem ser recortadas"):** toda foto de objeto entra sem o fundo (`cut: true`, PNG). 28 recortadas nesse dia, **35** no total. Ficam retangulares só as 9 que são cena ou detalhe sem contorno próprio: `dunas`, `abu_fachada`, `nauny`, eg_38, eg_48, eg_64, eg_72, eg_78 e eg_84. Objeto baixo leva margem transparente no PNG, para não sumir atrás do papel da Travessia. **Visual aguardando a aprovação do criador.**
  - **Conquista de leitura (criador, 2026-12-27: "muda a última conquista para 87"):** a última passa de 57 para **87** curiosidades (5, 12, 22, 34, 48, 87). O total de conquistas não muda, e quem já ganhou a de 57 continua com ela.
  - **Sempre igual ao total (criador, 2026-12-28: "é obrigação aumentar sempre que tem novas"):** a última conquista de leitura sobe junto toda vez que entram curiosidades novas, na mesma entrega e **sem perguntar**. Agora **102** (5, 12, 22, 34, 48, 102). O teste `test_achievements_888` falha se ela ficar diferente do total.
- **Histórico de curiosidades (criador, 2026-12-22):** novo botão **"Curiosidades"** na tela de título para reler as já vistas no loading. Ao selecionar uma, ela aparece **usando a transição equipada**, com os **links de fonte clicáveis** abrindo no navegador do celular (`OS.shell_open`). Curiosidades ligadas a **transições ainda bloqueadas não podem ser vistas**.
- **Som (criador, 2026-12-22: escolhas fechadas sobre as 15 opções de `docs/art-previews/transicoes-sons-2026-12-22/index.html`):**
  - **Travessia (base):** **B** (*Vento do Deserto*)
  - **Canto da areia:** **B** (*Duna que Canta*)
  - **Pente de tinta:** **C** (*Gotas em Flor*)
  - **Mil sóis:** **C** (*Pulso Solar*)
  - **Largada `3 · 2 · 1`:** **C** (*Sino de Pedra*)
- **Integrado no jogo (2026-12-22):**
  - **Transições e dados:** `scripts/transitions/{trans_data,facts,facts_data,fx_base,fx_calm,fx_desert,fx_grains,fx_marble,fx_suns,inks,loading_controls,curiosity_overlay,transition_host}.gd` + shaders portados de `prototypes/transicoes/`.
  - **Áudio escolhido (`assets/audio/transitions/`):** `travessia.wav` (`B`), `areia.wav` (`B`), `tinta.wav` (`C`), `sois.wav` (`C`), `largada.wav` (`C`).
  - **Curiosidades e fotos (`assets/art/curiosidades/`):** **57** entradas (**23** com foto exata em domínio público: 12 do protótipo + 11 novas verificadas; **34** só texto + fontes).
  - **Save e Settings:** `Save.unlocked_transitions` (`["desert"]`), `Save.active_transition` (`"desert"`), `Save.seen_curiosities`, `Save.buy_transition(id, 20000)` em `scripts/save.gd`; `Settings.infinite_loading = false`, `snd_transition`, `snd_countdown` em `scripts/settings.gd`.
  - **UI e fluxo:** abertura do app vai direto ao menu; entrada no tabuleiro roda a transição real animada (`fx_desert` / `fx_grains` / `fx_marble` / `fx_suns` / `fx_calm`) com curiosidades, loading mínimo de 8 s, aquecimento silencioso de shaders (1ª entrada da sessão) e controles aprovados (`∞`, `Outra →`, `Pular »`); volta ao menu roda a troca curta animada (sem curiosidade); compras/troca por `20.000` `Save.coins` no Altar, chave nos Ajustes, botão **"Curiosidades"** mantido na tela de título e tela com links clicáveis (`OS.shell_open`) em `scripts/menu.gd`; largada **`3 · 2 · 1`** com `largada.wav` ao iniciar partida em `scripts/ui/start_countdown.gd` e `scripts/game_3d.gd` (desde 2026-12-23 também na volta das escolhas, §28).
  - **Testes:** `tests/test_transitions_spec.gd` (**41 ok, 0 falhas**) e `tests/test_meta.gd` (**45 ok, 0 falhas**).
  - **Em aberto (perguntar):** se a paleta `#43` (Met `16.10.298a–c`) fica junto com a paleta do protótipo (Met `544518`).
- **Fim do loading → tabuleiro (criador, 2026-12-23):** "veja um problema inaceitável que acontece durante o fim do loading pro gameplay, basicamente não tem nenhuma transição, parece um snap bugado".
  - **Causa:** a partida inteira era montada num quadro só, na saída (a imagem congelava cerca de 3,5 s no PC); o painel que surgia era o menu antigo; e a entrada "Vento do Nilo" tocava escondida atrás do loading.
  - **Conserto, como já decidido acima ("é ela que varre a espera e mostra o tabuleiro"):** a partida é montada aos poucos atrás do loading, parada e sem música; na saída a imagem do loading dá lugar ao tabuleiro sem corte (hoje pela passagem própria de cada loading, abaixo; antes, pelas dunas do "Vento do Nilo"), e só então vem o `3 · 2 · 1`. O loading passa dos 8 s se a partida ainda não estiver montada.
  - **Movimento reduzido:** a imagem do loading some em fade sobre o tabuleiro já no lugar. **Partida fechada na oferta de continuar** (não tem entrada): surge como o próximo painel da transição equipada.
  - **Código:** `scripts/transitions/transition_host.gd`, `scripts/game_3d.gd` (`staged`, `_breathe`, `_fetch`, `enter_play`). **Teste:** `tests/test_loading_exit.gd`. **Quadros da saída sem esperar o loading:** `tests/probe_loading_exit.gd`.
  - **Visual:** aprovado pelo criador em 2026-12-23 ("tudo aprovado"). Página: `docs/art-previews/fim-do-loading-2026-12-23/index.html`.
  - **Em aberto (perguntar):** a volta do tabuleiro ao menu tem a mesma falha (a duna passa e mostra o mesmo tabuleiro, depois o menu entra num corte).
- **Paleta de loading por personagem (criador, 2026-12-23):** "cada personagem tem suas próprias paletas e cores de loading". Todo deus jogável novo precisa ganhar a sua. Hoje, em `scripts/transitions/inks.gd`: Rá = sol (padrão dos shaders); Anúbis = noite e luar (azuis, lilases, roxos), com cores extras na Travessia e no Canto da areia. Deus sem paleta própria cai na de Rá.
- **Paletas de Set, Ísis e Sobek (criador, 2026-12-23):** "baseado nas cores das artes deles, não invente coisa". Cores lidas em `assets/ui/nilo/full_{set,isis,sobek}.webp` (mediana de um trecho de cada peça):
  - **Set:** pele `#f1946b`, calção `#6f6795`, faixa `#6fa698`, zigue-zague do tambor `#d35b3b`, cinto `#c8795a`, couro do tambor `#fadab0`, baqueta `#fde3be`, lateral do tambor `#723d33`, sandália `#845551`, ponta da orelha `#593d37`.
  - **Ísis:** disco solar `#f35330`, faixa `#ed7459`, túnica `#84728c`, manto `#fdecd6`, asa `#fae9d3`, chifres `#ffd392`, bracelete `#fad8a2`, pele `#ac5c37`, cabelo `#775557`.
  - **Sobek:** capa `#956a64`, escamas `#8b8880`, focinho `#86877e`, barriga `#c6b593`, túnica `#cabf9f`, barra da túnica `#b9925c`, broche `#c4a66f`, faixa da cabeça `#bf886d`, jarro `#b78b69`, listra do jarro `#9caa95`, sapato `#8e7460`. **Filtro verde baixo por cima (criador, 2026-12-23):** "não mude todas pra verde só adicione um filtro baixo verde encima"; depois "Verde mais forte" (era 18%); são 35% de `#6c9379`, o verde do fundo do retrato em `head_sobek.webp`, que também entra na paleta. Força aprovada pelo criador em 2026-12-23: "Fica com 35%".
  - **Hórus (2026-12-25, já em `scripts/transitions/inks.gd`, aguardando julgamento visual):** cores medidas em `assets/ui/hud_b/portrait_horus.png` (fundo coral `#fe684c`, coroa vermelho `#f74b2b` / sombra `#a22a1d` / creme interno `#fee8cc` / bola `#feead0`, pena marfim `#fee7c9` / sombra `#f0ad88`, bico `#855464`, marca do olho `#3c2725`, manto luz `#744482` / médio `#4a274f` / sombra `#411e38` / mais escuro `#482549`, debrum dourado `#fda842`, boneco vermelho `#f95630` / orelha `#f5502c` / madeira `#fd9b41`, garra `#6a404b`) e `assets/ui/nilo/full_horus.webp` (forro `#eb5d43` / escuro `#c84b38`, manto `#5c3763` / escuro `#3f1d44`, estrela `#feeaca`, barra `#fde9c8`, borla `#fcc26e`, pernas `#ffce81`, banquinho `#d58758`, cruzeta `#e6ac71`, boneco vermelho `#e86348`). Aplicada nos 4 loadings (`desert`, `marble`, `suns`, `grains`), com contraste mínimo calculado de 4,96. Capturas em `docs/art-previews/horus-basico-2026-12-25/`.
  - **Em aberto (perguntar):** qual cor vai para céu, areia, traço e astro de cada loading de Set, Ísis e Sobek (ainda não estão em `scripts/transitions/inks.gd`).
- **Passagem própria de cada loading (criador, 2026-12-23):** "eu acho que cada um podia ter uma transição diferente baseado no tipo e nas cores". Cada um dos quatro loadings passa para o tabuleiro no seu tipo de traço e nas cores do personagem, em vez das mesmas dunas em todos. **Substitui**, na saída do loading, a regra acima de que o "Vento do Nilo" varre a espera: ele não aparece mais ali.
  - **Travessia (1,4 s):** a areia engole o texto e o tabuleiro é desenterrado das dunas riscadas. **Pente de tinta (1,4 s):** o tabuleiro sai penteado das tintas. **Mil sóis (0,85 s):** o sol vira uma janela para o tabuleiro e cresce até sair da tela. **Canto da areia (1,05 s):** os grãos voam e assentam no tabuleiro. São as saídas dos protótipos já existentes, com os mesmos tempos. **Movimento reduzido:** fade.
  - **Código:** `scripts/transitions/transition_host.gd` (`_step_wake`, `_step_panel`). **Teste:** `tests/test_loading_exit.gd`.
  - **Visual:** aprovado pelo criador em 2026-12-23 ("tudo aprovado"). Página, só com imagens ("não precisa de vídeos"): `docs/art-previews/fim-do-loading-2026-12-23/index.html`.
  - **Consertado junto (2026-12-23):** em tela 16:9, textos longos passavam por cima dos controles (Mil sóis, Pente de tinta e Canto da areia), e a corda do Mil sóis cortava `∞` e `Outra →`. O bloco de texto sobe só o necessário, sem diminuir a letra, e o cartucho do Mil sóis contorna a linha dos controles. O teste confere os 57 textos em português e inglês.
  - **Em aberto (perguntar):** na Travessia, no Pente de tinta e no Canto da areia aparecem duas fileiras de pontos de progresso, a do desenho e a da linha dos controles. O criador aprovou o conjunto sem escolher uma; as duas continuam.
- **A compilação de shaders do loading funciona? (pergunta do criador, 2026-12-23):** funcionava pela metade. Ela traduzia os shaders, mas não preparava o desenho deles: em 2D os quadradinhos ficavam fora da tela e o motor os ignorava; em 3D a malha de teste não era a dos efeitos; e as pastas dos poderes e da interface nem entravam na lista. O primeiro uso de um efeito na partida ainda travava.
  - **Medido no PC (RTX 2050, cache do jogo apagado, todos os efeitos em sequência):** quadros acima de 25 ms no primeiro uso, com Rá: 16 sem aquecimento nenhum, 9 com o antigo (pior: 99 ms, a quebra de pedra). Com o novo, nenhum efeito compila mais desenho durante a partida, e quebra de pedra e Raio Solar ficam em 9 a 18 ms. Sobra, em parte das medições, um pico isolado (48 a 644 ms), cada vez num efeito diferente (metal, tinta, falcão, resultados), que não voltou ao repetir a medição do mesmo efeito; a causa não foi identificada. O cache do driver da placa não foi apagado, então num aparelho novo a diferença tende a ser maior. **Não medido em celular.**
  - **Conserto:** `scripts/transitions/warmup.gd` desenha, escondido atrás da imagem, cada shader na forma em que a partida o usa, com a câmera, as luzes e o antisserrilhado da própria partida. O primeiro loading da sessão no PC leva de 11 a 13 s (cerca de 11 s antes; uma das medições deu 18 s e não se repetiu) e segue sem nenhum texto técnico.
  - **Efeito novo:** shader em `scripts/fx` ou `assets/shaders/fx` entra sozinho; em outra pasta, ou desenhado numa malha ou forma nova, precisa ser acrescentado em `warmup.gd`.
- **Refilmagem encerrada (criador, 2026-12-22):** "BASTA de refilmagens". A página de revisão foi montada com o conjunto completo já gravado (`film_f`), sem novas gravações.
- **Páginas:** `docs/art-previews/transicoes-2026-12-22/index.html` e `docs/art-previews/transicoes-sons-2026-12-22/index.html`.

## 24. Telas de resultado: o cartaz (criador, 2026-12-22)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Pedido:** "a questão agora é refazer essa parte do hud de resultados, não me apetece". Escolhas: **as três telas** (vitória e
  derrota da Jornada, fim do Infinito); **os botões não mudam de desenho**, só de lugar; **o deus aparece grande** com a arte de
  vitória ou derrota; a vitória mostra também os pontos, como ganhar cada estrela, o resultado e o objetivo.
- **Direção escolhida (criador, sobre um print): o cartaz de papel rasgado e meio-tom do HUD B.** A rocha talhada e o teto de
  estrelas, feitos junto, foram descartados.
- **Vitória:** retrato, título, objetivo, três estrelas de ouro com o que cada uma pede, e o rodapé com o resultado, os pontos e o
  ouro. Na Provação vencida pela primeira vez, o deus libertado entra ao lado.
- **Derrota:** noite cor de vinho, barra de progresso e a areia se amontoando atrás dos botões.
- **Fim do Infinito:** com recorde, o número para no antigo, passa por ele, e só então o deus troca a arte de derrota pela de
  vitória e aparece "Novo recorde!". Mesmos dados de antes.
- **Comum:** um toque pula a animação; com movimento reduzido tudo já aparece no lugar.
- **APROVADO (criador, 2026-12-22: "criaremos sons novos, de resto eu aprovo tudo"):** o visual das três telas no jogo; os textos
  "Vencer", "Até 1:30", "4 rochas", "Rochas quebradas", "Tempo" e "Anúbis está livre!"; a troca de retrato no recorde.
- **Sons novos (criador, 2026-12-22):** "um dos sons que eu queria era dos pontos aumentando, inclusive mudando de cor apartir do
  momento que passasse do recorde atual". Escolhas dele: ao passar do recorde mudam **o número e o som**; o som da contagem toca
  **só no Infinito**; ganham som novo **todos** os momentos (deus e título, estrelas, recorde e deus livre, ouro e areia); o
  tempo da subida acima do recorde **depende da diferença**, até 2 s.
- **Já no jogo:** o número fica dourado no instante em que passa do recorde, e a subida leva de 0,36 s (batido por pouco) a 2 s
  (recorde dobrado ou mais). `ResultsBoard.rise_time`.
- **Som APROVADO: kit C "Harpa do Nilo" (criador, 2026-12-22).** A "Ouro e Papel" e B "Tambor e Sistro" ficam só na página
  `docs/art-previews/resultados-sons-2026-12-22/index.html` (`tools/art/make_results_sfx_review.py`). No jogo: 16 sons em
  `assets/audio/duat/res_*.wav`, em lá menor pentatônico como os matches, volume no canal "Fim de jogo" do Som avançado. Os sons
  reaproveitados saíram dessas telas. Gerador `tools/audio/results_sfx.py`.
- **Primeira partida, sem recorde anterior (criador, 2026-12-22: "sim" a "fica assim"):** o número só fica dourado no fim.
- **Em aberto (perguntar):** a luta de boss na Jornada ainda não tem tempos para 2 e 3 estrelas, então só a primeira estrela traz texto.
- **Código:** `scripts/ui/results_board.gd`, `scripts/fx/results_back.gdshader`, `results_star.gdshader`, `torn_paper.gdshader`,
  `Journey.star_texts`. **Teste:** `tests/test_results.gd` (67 ok). **Página:**
  `docs/art-previews/resultados-cartaz-2026-12-22/index.html` (`tests/probe_results.gd`, `tools/art/make_results_review.py`).

## 25. O tempo da sequência na tela: outras opções (criador, 2026-12-22)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Pedido:** "quanto a linha que marca o tempo eu quero outras opções mais diferentes" (além das três de
  `docs/art-previews/linha-combo-3-opcoes-2026-12-19`).
- **Escolhido: "Reflexo"** (criador, 2026-12-22: "opção A de reflexo"). O ×N é escrito pela luz do sol no rio, atrás das pedras; a
  luz recua para a outra margem com o tempo e volta inteira a cada combinação. Descartados: "Pavio", "Tinta" e "Contorno de ouro".
- **No jogo:** a linha e o carimbo ×N do retrato saíram, também na luta de boss. A pilha alta empurra o número para cima e o
  diminui; pedra que ainda cai não empurra. Com "reduzir movimento" só a luz recua, sem balanço nem pulso.
- **Aguardando o criador:** o visual no jogo.
- **Código:** `scripts/ui/seq_reflection.gd`, `scripts/fx/seq_reflection.gdshader`. **Teste:** `tests/test_sequence.gd`. Protótipos em
  `prototypes/linha-tempo/`. **Página:** `docs/art-previews/linha-tempo-2026-12-22/index.html` (`tools/art/make_sequence_clock_review.py`).

## 26. Bases 3D abaixo dos pilares (criador, 2026-12-22)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Aprovadas para implementação:** **01 Nilo espelhado**, **02 Lótus e juncos**, **03 Areia basáltica**, **04 Terra Vermelha**,
  **05 Cais de pedra** e **06 Obsidiana do Duat**. Para 04 e 06, o criador aprovou as [versões revisadas](art-previews/base-pilares-3d-2026-12-22/revisao-04-06/index.html)
  de `revisao-04-06/revisao.blend`, com os dois funis de formiga-leão e as dobras orgânicas em ritmos desencontrados.
  As seis estão no jogo.
- **Desbloqueio e ativação (criador, 2026-12-22):**
  - Base original gratuita: **`sand_front.glb` atual** (areia do deserto, id `"desert"`).
  - Moeda: **`Save.coins`** (o mesmo ouro das telas e do Altar).
  - Onde comprar e configurar: **no Altar** (`scripts/menu.gd`, `_build_altar()`).
  - Por ora é **aleatório** (`base_mode = "all_random"`), sorteando entre todas as 5 bases (inclusive as ainda bloqueadas).
  - O jogador pode **desbloquear a que quiser** (exceto a original gratuita) por **`5.000` `Save.coins` cada**.
  - Após desbloquear, o jogador escolhe entre 3 modos: **ela ativa sempre** (`fixed`), **aleatória entre as ligadas** (`enabled_random`) ou **aleatória no geral** (`all_random`).
  - **Eventos com modificadores (criador, 2026-12-22):** as bases também aparecem normalmente nos eventos diários/com modificadores (`daily = true`).
- **Partículas equivalentes por base (criador, 2026-12-22):** em vez de desligar `spindrifts` sobre as bases novas, cada uma
  ganha partículas equivalentes ao seu material (névoa/respingos no Nilo e no Cais, pólen/gotículas em Lótus e juncos, pó
  prateado/mica na Areia basáltica).
- **Conferência visual das Chamas do Duat (criador, 2026-12-22: "sim"):** capturas com chamas azuis e fuligem acesas nas
  quatro bases (`nilo`, `lotus`, `basalto`, `cais`) atrás da borda opaca (`Z = −11,50`, `z_g = 0,78`).
- **Efeitos dinâmicos secundários (Blender 5.2.2 LTS MCP + Motion Lens 1.0.0, 2026-12-22):** criados e salvos em
  `docs/art-previews/base-pilares-fx-dinamicos-2026-12-22/bases-fx.blend` (preservando `pilares.blend` e `base-pilares.blend`)
  e exportados isoladamente em `assets/art/well/bases/{nilo,lotus,basalto,cais}_fx.glb` (`scripts/fx/base_fx_soft.gdshader`,
  sincronizados em 4,0 s com `base_surface_clock` e marcados com `no_extend = true`):
  - `nilo_fx.glb` (76 verts, 68 tris; total 1.810 tris): colares de espuma e faixas de névoa com bordas difusas (`feather_mode = 1`).
  - `lotus_fx.glb` (114 verts, 112 tris; total 2.106 tris): flores de lótus e anéis em expansão nas laterais.
  - `basalto_fx.glb` (60 verts, 56 tris; total 1.798 tris): duas rajadas de pó prateado com pontas afiladas (`feather_mode = 2`).
  - `cais_fx.glb` (132 verts, 120 tris; total 1.834 tris): espumas suaves contidas nos canais de água entre as lajes (`Z_g = 1,34 / 2,02 / 2,58`).
- **Costura mais baixa (criador, 2026-12-28: "aprovo a opção B") — no jogo, visual no jogo aprovado ("aprovado, faz o commit"):** "em algumas versões de "areia" [...]
  fica dificil de ver os blocos quando já estão presentes para serem alterados/dar match". As seis bases cobriam metade da fileira ativa de baixo. A costura
  desce de −11,50 para −11,89, como na areia do deserto, e o chão encolhe na direção dela (altura 0,65, profundidade 0,54) para a formiga-leão, as lajes e
  as dobras caberem em 720×1280. A areia do deserto não mudou.
  - **Consequência corrigida:** com o chão mais baixo aparecia uma faixa preta ao pé do Nilômetro, Naos, Canopos, Anúbis e Rá, porque a pintura deles acaba
    em −11,88. O shader agora repete a pintura espelhada abaixo dessa linha; os modelos não mudaram.
  - **Código:** `placement()` em `scripts/fx/base_surface_loader.gd`, shaders `base_*` e `pillar_{hud,anubis,ra}`, `_extend_sand` em `scripts/game_3d.gd` (agente);
    `test_base_surfaces` e cena `bases_costura` (DeepSeek). Revisão: `docs/art-previews/bases-costura-baixa-2026-12-28/index.html`.

## 27. Pilares novos precisam nascer em volta do HUD (criador, 2026-12-22)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Rejeitados:** Hator, Assuã e Uadjet (`docs/art-previews/pilares-3d-2026-12-22/`). Criador: "nenhum dos 3 leva em conta as huds do
  jogo como o slider de fila, as conquistas e as magias, refaça os 3 do zero".
- **Regra para todo pilar novo:** a peça da esquerda é modelada para as 4 cartas de magia e os pontos de nível; a da direita, para a
  conquista, a placa e o trilho do slider, a alça e a legenda SUBIR. As medidas estão em
  `docs/art-previews/pilares-hud-2026-12-22/src/kit.py` (contrato do HUD).
- **Aprovados para implementação (criador, 2026-12-23: "aprovo"):** **01 Nilômetro** (com a rã Heqet refeita à mão),
  **02 Naos** (com o chacal Anúbis) e **03 Canopos** (com o leão deitado refeito à mão).
  - Páginas: [geral dos 3 pares](art-previews/pilares-hud-2026-12-22/index.html) ·
    [esculturas refeitas (leão e sapo)](art-previews/pilares-hud-2026-12-22/esculturas/index.html).
  - Arquivos: `docs/art-previews/pilares-hud-2026-12-22/pilares-hud.blend`, `esculturas/bichos.blend` e protótipo isolado em
    `prototypes/pilares-hud/` (`nilometro.glb` e `canopos.glb` com 9.894 tris/pilar; `naos.glb` ≤ 9.900 tris/pilar).
  - **Implementados em produção (2026-12-23):** assets em `assets/art/pillars/{nilometro,naos,canopos}*`, shaders em
    `scripts/fx/{pillar_hud,wall_flood,wall_repousse,wall_lamp}.gdshader`, registrados em `PILLAR_STYLES` / `HUD_PILLARS`
    (`scripts/game_3d.gd`), em `LOOKS` (`scripts/ui/wall_carving.gd`), no seletor `SET_PILLAR_STYLE`
    (`scripts/menu.gd`) e em `locale/strings.csv` (PT/EN).
  - **Testes:** `test_wall_carving.gd` (30 ok, 0 falhas) e `test_tall_screen.gd` (53 ok, 0 falhas).
  - **Imagens reais de produção (sem vídeo):** `docs/art-previews/pilares-hud-jogo-2026-12-23/`.
  - **Preço e desbloqueio no Altar (criador, 2026-12-23):** `rock` (pilares clássicos) é a base gratuita. Todos os outros
    (`papiro`, `pilone`, `djed`, `nilometro`, `naos`, `canopos`) custam **2.000 ouros** (`Save.PILLAR_UNLOCK_COST := 2000`,
    `Save.unlocked_pillars`, `Save.buy_pillar()`) na seção **Pilares 3D** do Altar; Configurações só lista pilares já liberados.
- **Proibição de figuras/bustos 3D na base dos pilares (criador, 2026-12-23):**
  "reprovo as figuras 3D no inicio dos pilares, não faça mais nenhuma apartir de agora, remova elas e troque por algum objeto que representa o personagem".
  Os próximos pilares (e a revisão dos pilares **Anúbis** e **Rá** em `docs/art-previews/pilares-deuses-2026-12-23/`)
  não usam bustos/animais/personagens 3D no nicho da base — apenas **objetos icônicos** que representam o deus/tema.
- **Aprovados para implementação (criador, 2026-12-23: "aprovo"):** **Anúbis** (lanterna do Duat com fogo azul, rolos de
  linho e selo Ankh na base; 9.900 / 9.899 tris) e **Rá** (braseiro solar dourado com disco/raios, penas em leque e colar
  na base; 9.899 / 9.900 tris). Referências: `docs/art-previews/pilares-deuses-2026-12-23/index.html` e
  `prototypes/pilares-deuses/`. Regra de preço (§27): **2.000 ouros** no Altar.
  - **Implementados em produção (2026-12-23):** `anubis` e `ra` em `assets/art/pillars/`, shaders
    `scripts/fx/{pillar_anubis,pillar_ra,wall_duat,wall_sunrise}.gdshader`, `PILLAR_STYLES` / `HUD_PILLARS`, `LOOKS`,
    `Save.PILLAR_IDS`, seção **Pilares 3D** do Altar, seletor de Configurações e `locale/strings.csv` (nomes "Anúbis" e "Rá").
    Texturas importadas com mipmaps, como no protótipo aprovado.
  - **Testes:** `test_wall_carving.gd` (66 ok, 0 falhas; todas as 936 conquistas em EN e PT-BR) e `test_tall_screen.gd`
    (53 ok, 0 falhas).
  - **Imagens reais de produção (sem vídeo):** `docs/art-previews/pilares-deuses-jogo-2026-12-23/`. O julgamento visual é do criador.

## 28. Escolha de carta: o cartaz (criador, 2026-12-22 e 23)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Pedido:** "quero um rework completo dessa parte da hud de escolher opções de carta, no mesmo molde da de resultados (...) animadas e
  com audio criado específico para elas".
- **APROVADO (criador, 2026-12-22, sobre a imagem da tela parada da escolha de magia do Anúbis): "é o bastante, aprovo esta".** As três
  opções pedidas no começo foram encerradas por essa escolha.
- **Regra (criador, 2026-12-23): a escolha não pode cortar nem assustar no meio da partida.** "o jogo não devia dar um snap direto pras
  escolhas, antes não tinha esse problema"; "não devia assustar o jogador durante o jogo". Vale para tudo que interrompe a partida.
- **Como ficou no jogo:** a pilha escurece à vista (0,45 s), a folha desce devagar (0,75 s), o deus aparece e as cartas são postas uma a
  uma. Antes da escolha nada treme, pisca ou vibra. Toque de quem ainda está jogando não faz nada; depois que a folha desceu, um toque
  só apressa. A carta pode ser pega quando a tinta dos emblemas termina, e o dedo pode sair dela para desistir. Na volta, a folha sobe
  e mostra a partida antes de ela continuar. Com movimento reduzido, a tela inteira aparece e some em 0,3 s.
- **3 segundos na volta (criador, 2026-12-23): "faz ter um timer de 3 segundos após a escolha pro jogador se situar com o tabuleiro
  novamente".** Quando a última escolha fecha, o tabuleiro aparece parado com o `3 · 2 · 1` da largada (§23) e só depois a partida segue.
  Nesses 3 s nada anda: pilha, ondas, sequência, magias, mira e relógio. Com escolhas seguidas, ou relíquia e Feira, conta só no fim.
  Pausa, botão voltar e ligação funcionam no meio, e ao voltar a contagem recomeça do 3; a carta escolhida já fica salva. Fase da
  Jornada já vencida não conta. O Sino de Pedra toca 6 dB mais baixo que na largada, para não passar do som da carta escolhida.
  **Sem o disco escuro (criador, 2026-12-23: "Tirar o disco"):** na volta da escolha ficam só o número e o aro, sem escurecer as pedras;
  a largada da partida continua com o disco. Código: `_back_to_board` e `_count_in` em
  `scripts/game_3d.gd`. Teste: `tests/test_count_back.gd`.
- **A mesma tela serve** para melhoria de magia, relíquia, relíquia amaldiçoada e a carta "Nível de magia" da Feira (4 cartas).
- **Aguardando o criador:** o movimento; os 13 sons próprios; o desenho da relíquia, da amaldiçoada e das 4 cartas; o texto
  "Relíquia adquirida". Os sons ficam no canal "Cartas" do Som avançado e substituem nessas telas o "Pedra Rachando" (§7), e a entrada
  substitui a "Revelação Solar"; os arquivos antigos continuam no projeto até o criador julgar.
- **Sem arte final do criador:** os ícones de Areias Inquietas, Água Parada, Sistrum do Eco e Cinzel do Pedreiro são desenhados por código.
- **Código:** `scripts/ui/choice_board.gd`, `scripts/ui/poster.gd` (base comum com os resultados), `scripts/fx/choice_back.gdshader`,
  `choice_medal.gdshader`; sons `assets/audio/duat/choice_*.wav` (`tools/audio/card_choice_sfx.py`). **Teste:**
  `tests/test_choice_board.gd`. **Página:** `docs/art-previews/escolha-carta-2026-12-22/index.html` (`tests/probe_card_choice.gd`,
  `tools/art/make_card_choice_review.py`).
- **Sem vídeos novos (criador, 2026-12-23: "finalize, nao precisa mais de videos").** Os vídeos da página são de antes do último ajuste: os
  picotes de papel agora saem para longe da faixa dourada e não passam mais por cima de "Relíquia adquirida". As imagens já mostram o ajuste.
- **Tremor dos resultados:** as telas de resultado passaram a obedecer ao ajuste "Tremor da tela", porque a base é a mesma.

## 29. Evento diário no jogo (2026-12-22 e 23)

> Regra (criador, 2026-12-20): **toda ambiguidade → PERGUNTE ao criador (uma pergunta por decisão); nada é presumido.**

- **Pedido (criador, 2026-12-23):** "quero que continue o trabalho de implementação do modo de eventos diarios".
- **Decidido por delegação (criador, 2026-12-22: "corrige tudo, de resto sigo suas recomendações"):** 1 / 2 / 3 modificadores em
  60 / 30 / 10 % dos dias; a luta da semana é no **sábado**; ela pede **6.000 / 7.000 / 8.000** pontos com 1 / 2 / 3 modificadores.
- **Regras:** GDD §8.2, agora com os pontos que a tabela deixava em aberto (aviso de 0,6 s, material, última jogada, pares que não
  caem juntos).
- **Regras ditas antes de jogar:** na tela do evento, em papéis rasgados por cima do 3-2-1 da largada, e na pausa.
- **Matéria trocada (12):** a fileira inteira vira um material só, também os blocos especiais, como no texto do criador ("todos os
  blocos de uma fileira"). Antes só os comuns viravam.
- **Igual para todos:** as fileiras que sobem, as ondas, o valor das moedas, as maldições e a sorte de cada modificador saem da data. O que
  o jogador faz não muda a sorte de ninguém.
- **Meio-dia:** a partida é do evento em que começou, mesmo que o meio-dia passe no carregamento. Depois dele ela pode terminar, mas não
  recomeçar. Um anúncio assistido sempre paga a tentativa, no evento que estiver aberto.
- **Nenhuma luta impossível:** simulado em 2026-12-23 com uma jogada a cada 1,2 s. Os pares mais pesados vencem 100 % com 7.000
  pontos; dos dez trios mais pesados, nove vencem 100 % com 8.000 e o pior (4 + 5 + 12) vence 66 %.
- **Dia comum, simulado (2026-12-23, jogador mediano, 12 partidas por linha, pontos em 9 min contra um dia sem regra):** Cheia do Nilo
  189 %; Símbolos inquietos, Escada, Diagonal, Múmias ligeiras e em fúria, Emprestadas, Eco, Matéria e Dádiva 102 a 112 %; Céu carregado
  95 %; Passos de Anúbis 89 %; Faixas vermelhas 79 %; Toque de ferro 76 %; Fileira de ferro 64 %. Pior trio (5 + 6 + 7): 48 %, e 41 % das
  partidas chegam à fase 4. Nenhum valor foi mudado.
- **Revisão de 2026-12-23 (telas, som, código), já no jogo:** toque duplo não pula a tela nem começa um evento que o jogador não viu; a
  pausa da luta mostra meta, estrelas e tentativas; as três regras sempre trazem a explicação na largada; a sorte de todas as regras não
  depende do tabuleiro de cada um; a dica não aponta bloco enfaixado nem par que deixou de combinar; a busca de jogadas é de 4 a 7 vezes
  mais rápida, com o mesmo resultado em 1.000 tabuleiros; dois controles novos nos Ajustes de som (Contagem 3-2-1, Transição de tela).
- **O evento não libera o deus gratuito** (fase 3 do Infinito) e a luta não conta como fase.
- **Aguardando o criador:** o visual inteiro (tela do evento, papéis da largada, os 15 efeitos, dia de boss). Página:
  `docs/art-previews/evento-diario-2026-12-23/index.html` (`tests/probe_daily_event.gd`, `tests/probe_modifiers.gd`).

## 30. Limpeza de 2026-12-23

- **Pedido (criador, 2026-12-23):** apagar "todos arquivos temporarios não aprovados que nao estão no jogo".
- **Saíram:** as páginas de opções já decididas em `docs/art-previews/`, os protótipos `transicoes` e `linha-tempo`, sondas e geradores de uso
  único. Links antigos deste arquivo para essas páginas não abrem mais. O que estava no git volta com `git show 84bc779:<caminho>`.
- **Guardados:** `tools/art/prep_photos.py` (fotos das transições) e `tools/art/title_alive/parts2.py`, `parts3.py` (imagens da tela de título).

## 31. Hórus, o Marionetista, entra na lista (criador, 2026-12-23)

- **Pedido:** "novo personagem para colocar na lista", com a arte `Horus-Marionetista-HUD.zip`. Hórus volta ao jogo (tinha saído na purga
  de 2026-12-20, §11) como **"em breve"**, depois de Sobek, na tela Deuses e no Códice.
- **Título (criador):** "O Marionetista" / "The Puppeteer".
- **Conquistas (criador):** "Subir para 936". As 48 dele ficam fora da lista até ele ser jogável; dá para ganhar 744 hoje.
- **Códice (criador):** "Trono do egito mas seth? não é set?". Texto: "Filho de Ísis e Osíris, disputou com Set o trono do Egito e venceu."
- **Cor de assinatura (criador):** "uma cor não presente ainda em maior abundancia, que encaixe com o personagem". Entrou o marfim das
  penas, `#fce4c6`, lido em `horus-hud-vantagem.png`: nenhum outro deus usa marfim como cor de assinatura.
- **Arte:** figura, retrato e as cinco reações do HUD (vantagem, perigo, vitória, derrota, magia), com versões corrigidas de
  `docs/art-previews/horus-correcoes-2026-12-23/corrigidas/` (backups em `antes/`) instaladas em `assets/ui/` e recortes RGBA limpos nos
  6 retratos de `assets/ui/hud_b/`. As reações estão em `assets/ui/hud_b/reactions/`, sem uso até ele ter partida.
- **Retrato / ícone principal (criador, 2026-12-23; reafirmado em 2026-12-24):** usar o `horus_vantagem` antigo (`vantagem-v6.png`, dedo no
  bico com o boneco de Set) como retrato base em `assets/ui/hud_b/portrait_horus.png` e `assets/ui/nilo/head_horus.webp`. **Não** usar o
  retrato separado da arte (`retrato.jpg` / recorte do corpo inteiro): o criador rejeitou esse uso ("eu já tinha definido que o vantagem
  antigo é o portrait base, pq você ainda tá insistindo no portrait da arte? eu já falei que NÃO quero ele"). **Já aplicado** e reimportado
  no Godot (`IMPORT EXIT=0`). **Remover este registro após a implementação do personagem Hórus ser finalizada.**
- **Reação de vantagem (criador, 2026-12-23):** "vou fazer outra então". A arte do dedo no bico fica só como ícone principal; a de vantagem
  será uma nova, feita pelo criador. Enquanto a nova arte não entra, `assets/ui/hud_b/reactions/horus_vantagem.png` segue com `vantagem-v6.png`.
- **Tela Deuses:** o espaço entre os retratos caiu de 12 para 7 px, para os seis caberem inteiros.
- **Em aberto (perguntar):** música, voz, efeitos visuais das magias/maldições, desbloqueio e a nova arte de vantagem (as 4 magias e 4 maldições foram aprovadas em 2026-12-25, §51); trocar "Seth" por "Set" nos outros textos em português.

## 32. Conquistas em cores e modo noite (criador, 2026-12-23)

- **Pedido:** "o espaçamento disso me distrai negativamente, inclusive eu queria mais diversidade de cores" e "eu quero que adicione um modo
  noite nestas huds claras com um icone de meia lua".
- **Cores (criador):** "Opção B das cores". A cor sobe com o nível da conquista: ouro, coral, vermelho, ameixa, índigo e petróleo. A linha
  ganha é inteira da cor; a bloqueada mostra a cor só na ponta rasgada. Filtros em papel, o escolhido em petróleo.
- **Modo noite (criador):** "permita o jogador escolher nas opções qual cor é a melhor pra usar no modo noite, mas no geral, a base do modo
  noite é a roxa". Começa desligado. A cor (Roxo, Azul, Marrom) fica em Ajustes, "Cor do modo noite", junto do tamanho do texto.
- **Meia-lua (criador):** "Ao lado da seta", no cabeçalho.
- **Telas:** Conquistas, Códice, Estatísticas, Deuses, Altar, Desafio diário, Ajustes, som avançado, Créditos, licenças, Curiosidades e os
  avisos por cima delas. Na Jornada, só cabeçalho e faixas. Título, Duat, mapa da Jornada e as telas de dentro da partida não mudam.
- **Arquivos:** `scripts/ui/night.gd`, `scripts/ui/ach_page.gd`, `scripts/ui/ach_rows.gd`. Arte da noite: `tools/art/night_assets.py`; rodar
  `gods` de novo quando a arte de um deus mudar (inclusive o ícone novo de Hórus). Teste: `tests/test_night_mode.gd`.

## 33. Desenho mal feito perde 250 pontos (criador, 2026-12-24)

- **Pedido:** "eu volto atrás com esta ideia, mude as decisões, um desenho mal feito PERDE 250 pontos ao invés de negar a magia e botar um
  cooldown". **Substitui** a regra antiga, em que o desenho incompleto no fim da mira era negado e a magia descansava 10 s.
- **Mal feito:** menos de 25% certo (a nota que já mostrava "better drawings, more points!"). A magia sai mesmo assim, sem espera. Vale para
  Luz Divina, Explosão de Luz, Amarras de Linho, Ankh do Retorno e Chamas do Duat.
- **Fim da mira com algo desenhado,** mesmo com o dedo na tela: a magia sai e o desenho recebe a nota dele.
- **Desenho pronto sai na hora (criador):** "eu já finalizei diversos desenhos e ainda tive que esperar o tempo acabar pq não computava". O
  jogo só avaliava ao soltar o dedo. Agora, com a forma completa (90%, a mesma medida do PERFECT), a magia sai com o dedo ainda na tela.
- **Muitos traços (criador):** "Não conta como desenho mal feito caso o jogador tenha feito muitos traços." Mais traços do que o guia pede (2
  ou mais no triângulo e no infinito; 3 ou mais no X, no ankh e na balança) nunca perde os 250.
- **Corte Solar está certo, não mexer nem perguntar de novo (criador):** "NÃO TEM PROBLEMA NENHUM, O JOGO FUNCIONA DO JEITO QUE DEVIA QUANTO A
  ESSA MAGIA". Nos níveis 2 e 3, com um traço só, ele espera o fim da mira (§22, 2026-12-22). A regra dos 250 não vale para ele.
- **Sem desenho nem alvo (criador):** "Mantém os 10 s de espera", com a carga guardada.
- **Piso (criador):** "Para em zero". A fase já alcançada não volta.
- **Aviso (criador):** "Só a frase atual". Nenhum "−250" na tela.
- **Teste:** `tests/test_drawing.gd`.

## 34. Match natural conta na sequência; debug obrigatório (criador, 2026-12-24)

- **Pedido:** "certos combos de sequencias NÃO contam para a sequencia mesmo devendo, como fazer um match de 3 e imediatamente depois fazer um
  match de 3 natural (no caso de um bloco cair no meio ou no lado de outros 2 iguais e equivalentes com blocos negativos)".
- **Regra nova, substitui "cascatas nunca avançam a sequência":** com a sequência aberta, todo match natural conta como o próximo: sobe um nível,
  renova o tempo e leva o multiplicador. Quem abre a sequência continua sendo o match da jogada. Magias não contam.
- **Jogada que fecha linha com um bloco recém-caído** conta como acerto; antes era dada como falha e apagava a sequência.
- **Debug obrigatório (criador):** "registre a OBRIGAÇÃO de sempre usar o debug para agilizar entregas". Regra em `AGENTS.md`.
- **Testes:** `tests/test_sequence_natural.gd` e a cena `sequencia` de `tools/debug/checks/`.

## 35. Bloco que ainda cai do céu não ocupa a casa (criador, 2026-12-24)

- **Pedido:** "corrija isso de blocos negativos estarem impedindo o movimento de blocos ANTES MESMO de chegarem (no caso de virem caindo) até o
  local onde bloqueariam".
- **Regra:** a casa de destino fica livre até o desenho do bloco chegar nela. Se uma pedra entrar ali antes, o bloco cai em cima da pedra, sem
  pulo no desenho; o metal esmaga essa pedra. O bloco no céu não pode ser trocado, arrastado nem tocado. Sem espaço acima, a troca é negada.
- **Vale para** as sete ondas: pedra, múmia, areia, selo, tinta, metal e camaleão. Depois de chegar, cada um bloqueia como antes.
- **Arquivos:** `scripts/board.gd` (`_arriving`, `_player_swap`). Teste: `tests/test_arriving_blocks.gd` e a cena `bloqueio` de `tools/debug/checks/`.

## 36. Sistrum do Eco: segunda chance (criador, 2026-12-24)

- **Pedido:** o efeito antigo ("uma chain mantém a janela da Sequência aberta") ficou sem função com a §34. Entre cinco opções, o criador
  escolheu "Segunda chance".
- **Regra:** com a relíquia, uma troca errada não apaga a sequência, uma vez por sequência. O nível fica e o tempo continua correndo; a segunda
  troca errada apaga. Sequência nova, chance nova. O fim do tempo sempre encerra.
- **Teste:** `tests/test_relics_new.gd` e a cena `sistrum` de `tools/debug/checks/`.

## 37. Topo da torre: 2 s de reflexo, relíquia que aumenta e Apep como aviso (criador, 2026-12-24)

- **Pedido:** timer invisível de 2 s no limite máximo da torre, relíquia rara que leva o limite a 3, 4 e 5 s, e um aviso visual quando a pilha
  está muito alta.
- **Regra:** `Board.GRACE_TIME` = 2,0 s (era 1,6). Nada na tela mostra esse tempo. Ele zera assim que a fileira do topo fica vazia, também
  durante a pausa de um combo e na subida manual (antes o tempo gasto ficava guardado).
- **Relíquia:** `shen_ring` (Shen Ring / Anel Shen), rara, até 3 cópias, +1 s cada. **Id, nome, texto e ícone aguardam o criador.**
- **Aviso, primeira versão REPROVADA (criador, 2026-12-24):** fissuras a traço nos pilares com tinta carmim em pontos. Criador: "Não aprovo o
  visual, quero que você sozinho refaça do zero com 3 opções bem feitas". O desenho saiu do jogo; ficou só a medida da altura
  (`scripts/fx/tower_alarm.gd`: 3ª fileira, 2ª fileira, topo) e o brilho e o tremor vermelhos que já existiam antes.
- **Aviso, escolha do criador (2026-12-24): Apep.** "escolho apep com 20% menos opacidade, quanto ao restante, guarde em documentos a forma como criou
  eles para implementação em outras questões futuras, atualize o gdd, apep aprovado, o resto descarte depois de documentar como fez eles".
  - Está no jogo em `scripts/fx/apep_alarm.gd` (`OPACITY` = 0,8), no lugar da vinheta, do brilho e do tremor vermelhos. O som de coração ficou.
  - Os 20% valem para tudo o que ela traz: o corpo, a cabeça, o escuro que desce com ela e a areia solta. Valem igual nos seis mapas: nos quatro
    construídos em 3D a mistura de cores é outra, e a folha (`apep_sheet.gdshader`) corrige a diferença.
  - No loading, os desenhos dela são preparados também dentro do grupo de opacidade (`IN_GROUP` em `scripts/transitions/warmup.gd`).
  - Ao continuar com o anúncio, ela não desce de novo enquanto as fileiras salvas estouram (`hold` em `scripts/fx/tower_alarm.gd`).
  - Como as três foram feitas: `docs/receitas-visuais/`. O código dos Olhos e do Simum está ali; os protótipos saíram da
    pasta e continuam no histórico do Git (`809cd23`).
- **Apep no jogo, aprovada (criador, 2026-12-24):** "de resto aprovo", sobre a página `docs/art-previews/aviso-apep-2026-12-24/index.html`.
- **Retrato em perigo (criador, 2026-12-24):** "o personagem devia trocar pro icone de perigo durante esses momentos". Enquanto o aviso está ligado (3ª
  fileira, 2ª fileira, topo), o rosto de repouso do deus no HUD é o de perigo. As reações curtas (magia, vantagem, vitória) aparecem pelo tempo
  delas e o perigo volta. Torre salva ou topo preso pelas faixas de Anúbis: rosto normal. Contra um chefe, ele mostra vantagem ao mesmo tempo, pela regra
  que já existia. Código: `scripts/game_3d.gd`, logo depois de `tower_alarm.update`. Cena: `retrato_perigo`.
- **Número da Sequência (xN) com a torre alta (criador, 2026-12-25):** ele subia para trás do friso (§47) e de Apep: cortado na 2ª fileira, sumia no topo.
  "opção B aprovada mas como vai ficar contra boss fights?": a partir da 2ª fileira ele vai para o lado do retrato do deus, na frente do friso e de Apep.
  - **Contra um chefe:** "deixar na esquerda faz mais sentido": à esquerda do retrato do jogador. 18% menor é proposta do agente, mostrada na montagem: no tamanho normal encosta no ouro e
    cobre a ponta do friso.
  - **Relógio da maldição do chefe:** "opção 2": no canto de cima do retrato dele. Antes ficava no canto de baixo.
  - "bobagem só commita": sem vídeo antes. Código: `scripts/ui/seq_reflection.gd` e `TIMER_AT` em `scripts/boss_fight.gd`. Entrou sem vídeo; os
    testes `test_sequence` e `test_boss_fight` cobrem os dois lugares e passaram.
- **Defeito à parte, não corrigido:** nos mapas construídos em 3D a construção cobre o xN mesmo com a torre baixa.
- **Placa de conquista com Apep (criador, 2026-12-25):** "placa espera até apep ir embora e vai embora mais rápido quando ele volta". Enquanto Apep está na tela
  (da 3ª fileira até ela sumir por completo) a placa fica na fila; se ela volta com uma placa no pilar, a placa sai em 0,25 s (`HURRY`, valor do agente; o normal é
  0,7 a 0,9 s). Código: `scripts/ui/wall_carving.gd`. Teste: `test_wall_carving`. Montagem das opções: `img/placa_opcoes_montagem.jpg` da mesma página.
- **Aviso, as três opções apresentadas:** cada uma sai de uma obra real, em domínio público, e cresce a cada fileira
  (3ª, 2ª, topo). Página: `docs/art-previews/pilha-alta-3-opcoes-2026-12-24/index.html`.
  1. **Apep:** a serpente que empurra as pedras (GDD §1) desce do escuro do alto, em laços atrás da torre; depois a cabeça num pilar; no topo,
     as mandíbulas. Pele e cabeça da tumba de Inherkhau.
  2. **Os olhos:** os olhos pintados no caixão de Khnumnakht se abrem na pedra dos dois pilares e olham para a pedra mais alta; no topo ardem e
     choram areia.
  3. **Simum:** a tempestade de David Roberts nasce atrás das montanhas, engole as pirâmides e entra no templo.
- **Regra das três:** nenhuma mostra quanto do tempo de reflexo resta; nada passa por cima das pedras do poço; somem com as faixas de linho de
  Anúbis; com "menos movimento" os passos continuam, sem balanço.
- **Teste:** `tests/test_top_out_grace.gd`, as cenas `topo`, `aviso_apep`, `continuar_topo` e `retrato_perigo` de `tools/debug/checks/` e as cenas `apep_*` de `tools/debug/pillars.txt`.

## 38. Um Godot por vez para os agentes (criador, 2026-12-24)

- **Pedido:** "Mesmo que demore mais tem como fazer os agentes não gastarem tanto da memória ram fazendo milhões de godots pra tarefas
  constantes? A obrigação de usarem o debug nao parece suficiente, atualize o gdd e mate as outras aplicações do Godot agora pra forçar eles a ler".
- **Regra:** no topo do `docs/GDD.md`. Nenhum agente chama o executável do Godot direto; tudo passa por `tools/debug/dbg.py`.
- **Trava:** `tools/debug/turn.py`, uma fila só para o computador inteiro, um jogo aberto por vez. `DEBUG.bat` e `JOGAR.bat` do criador ficam fora.

## 39. Missões diárias e semanais (criador, 2026-12-23 e 24)

- **Pedido:** missões diárias "simples e rápidas de fazer no modo infinito" e semanais "que duram a semana inteira de domingo a domingo", grandes, para a
  semana toda "ou 2 ou 3 dias para os mais aptos". Ícone abaixo do ouro no título, "com uma faixa bem animada", e um quadro de "papiro antigo e
  murais/fóruns, algo mais verde e branco".
- **Números (criador):** 3 diárias trocadas à meia-noite, "entre 150 a 300" de ouro cada conforme a dificuldade, só no Infinito. 8 semanais cujo total é
  1.000 + (1 a 5) × 100, de domingo a domingo, em todos os modos. O jogador recebe com um toque.
- **Metas semanais:** calibradas com jogadores simulados para umas duas horas de jogo comum (tabela `TEMPLATES`). Missão concluída e não recebida é paga
  na virada, com aviso. O sorteio sai da data: iguais para todos.
- **Faixa (criador):** "aprovo a bandeira verde, delete as outras 2".
- **Cores (criador):** "voce deixou o verde e branco abundante demais a ponto de machucar a vista, ter mais tonalidades de verde escuro ajudaria,
  inclusive implemente a versão noite". A noite segue a meia-lua do jogo (§32).
- **"Receber" (criador, 2026-12-24):** "eu mudaria o design desses laços nesta hud"; entre cartucho, selo de lótus e placa: "escolho a opção do losango
  dourado descarte as outras 2" (`scripts/ui/missions_claim.gd`).
- **Arquivos:** `scripts/modes/missions.gd`, `scripts/ui/missions_board.gd`, `missions_ribbon.gd`, `missions_claim.gd`, `tools/art/missions_board.py`.
  Debug: `go missions`, `missions fill|claim|new`, `date`. Testes: `test_missions`, `test_missions_menu`, cena `missoes`.
- **Recebidas (criador, 2026-12-24):** "deixe 20% mais escuro os que foram concluídos". Vale para a linha com o selo de lótus, papiro incluído.
- **Aprovado (criador, 2026-12-24):** "de resto aprovo a implementação e commit". Página: `docs/art-previews/missoes-2026-12-23/index.html`.

## 40. Auditoria de bugs pelo DeepSeek Flash (criador, 2026-12-23 e 24)

- **Pedido:** "use o deepseek flash como agentes", "auditoria completa em busca de bugs no sistema". O jogo foi lido em 40 partes: 69 suspeitas, cada
  uma contestada por outro agente. As confirmadas foram corrigidas por ele, menos as quatro abaixo.
- **Prova:** cenas `auditoria_*` em `tools/debug/checks/` e testes `tests/test_audit_*.gd`; falham no código antigo e passam no novo.
- **Áreas:** pausa e interrupções, sequência na retomada, subida durante o Eclipse, blocos ainda no ar, salvamento, Altar e Feira (cobrança dupla, sorteio
  pago sem carta), menus, evento diário, estrelas da Jornada, maldições de Rá e tela de resultado.
- **Esperam o criador, nada mudou:** as múmias andam uns 0,4 s a mais depois da parada de um match de 4 ou mais; "CHAIN" e "COMBO" em inglês no jogo em
  português; a frase "better drawings, more points!" também; e o tema do deus na tela de título (a §13 dizia que ali não toca).

## 41. Trabalho na nuvem (criador, 2026-12-24)

- **Decisão:** "se prepare para trabalhar apenas em nuvem para questões que não envolvam assets e animações usando o blender MCP". Assets e animações
  com o Blender MCP continuam no computador do criador; o resto passa para a nuvem, a partir do GitHub.
- **Preparação:** `bash tools/cloud/setup.sh` põe o Godot e importa o projeto; as ferramentas de `tools/debug/` também funcionam em Linux
  (`docs/debug-tools.md`).
- **Blender também na nuvem (criador, 2026-12-28):** "sim" para preparar o Blender, o Blender MCP e o Motion Lens. `bash tools/cloud/setup_blender.sh` instala o Blender 5.2.2 (o
  mesmo do computador do criador), o add-on do MCP, o Motion Lens e a skill dele. `.mcp.json` liga o servidor `blender-nuvem` por `tools/cloud/blender/mcp.sh`, que abre o Blender numa tela virtual.
  - **Motion Lens:** "Egistone público, com ele dentro". A cópia fica em `tools/cloud/blender/addons/`, sem as revisões e sem caminhos do computador do criador. O original continua no computador
    dele: mudou lá, copiar de novo para cá.
  - **Prova:** `python3 tools/cloud/blender/check.py --out foto.png` testa a cadeia inteira; o GitHub roda isso a cada mudança em `tools/cloud/` (`.github/workflows/nuvem.yml`).
  - Os `.blend` e modelos de `docs/art-previews/` não estão no GitHub (§65): para mexer num deles na nuvem, o criador precisa mandar o arquivo.
- **DeepSeek também na nuvem (criador, 2026-12-28):** "sim". `bash tools/cloud/setup_deepseek.sh` instala o Command Code e o `ds-watch.mjs`; a regra do trabalho não visual vale lá também. A chave
  fica só nas variáveis do ambiente da nuvem (`COMMAND_CODE_API_KEY`), nunca no GitHub.

## 42. Tela de pausa: Gravura, e Tinta com o Pente de tinta (criador, 2026-12-24)

- **Pedido:** "agora eu quero que você trabalhe com um overhaul visual da tela de pause do jogo, tem opções bem diferentes e animadas."
- **Escolha, entre cinco protótipos filmados:** "escolho a opção de gravura, guarde as ideias da cheia para outra implementação futura sobre algo
  futuro, eu aprovo a de tinta também específicamente para o loading visual equivalente a ela, como um extra, delete as outras".
- **Gravura é a pausa do jogo.** O jogo parado vira uma prancha da *Description de l'Égypte*: uma máquina de riscar troca as cores por linhas, o rio
  ondula e íbis cruzam o céu. Ao continuar, a cor volta a partir do dedo.
- **Tinta vem com o loading Pente de tinta** (20.000 de ouro no Altar): com ele equipado, a pausa é a de tinta. Com qualquer outro loading, é a
  Gravura. Ela não se compra nem se liga em separado.
- **Cheia** fica guardada, sem destino ainda: ideias e código em `prototypes/cheia/` (ler o `LEIA.md`), vídeos e fotos em
  `docs/art-previews/pausa-2026-12-24/cheia/`. **Relógio de sol** e **Lacre** foram apagados.
- **Poderes e Ajustes** abrem dentro da mesma tela, com os textos e os ajustes de antes. Na Gravura, a imagem encolhe até virar uma faixa e os volumes
  são réguas de côvado. Na Tinta, a gota cresce e os volumes são fios de tinta.
- **O friso do topo da torre** (`scripts/fx/brim_frieze.gd`) entra na gravura inteiro ou fica todo fora: a moldura nunca o corta, em nenhuma altura de
  tela.
- **O que cada partida já dizia continua:** objetivo e estrelas, tentativas, regras do dia e Ascensão. Nos cantos da Gravura ficam os pontos e a fase
  ("Fase III", "PL. III"); numa fase da Jornada, o canto da fase repete o cartão do objetivo.
- **O jogo volta a andar quando a saída termina:** 0,74 s na Gravura, 0,98 s na Tinta, 0,16 s com menos movimento.
- **Toque durante a abertura:** em Continuar, fica guardado e vale quando a palavra aparece. Nos outros botões não conta.
- **Botão voltar do celular:** de Poderes ou Ajustes vai para as escolhas; das escolhas, volta para a partida.
- **Sair do aplicativo no meio da volta:** a partida continua pausada.
- **Menos movimento:** a tela só esmaece e fica parada. **Sons:** os que já existiam.
- **Código:** `scripts/ui/pause_base.gd` (o que as duas têm em comum), `pause_plate.gd` (Gravura), `pause_ink.gd` (Tinta), `pause_pages.gd` (Poderes e
  Ajustes) e `scripts/fx/pause_*.gdshader`. Um loading traz a sua pausa pela chave `pause` em `scripts/transitions/trans_data.gd`.
- **Testes:** `tests/test_pause.gd`, `tests/test_pause_text.gd` e `tools/debug/checks/pausa.txt`. No console: `open pause`, `open powers`,
  `open settings`, `equip marble`.
- **Falta o criador ver no jogo:** as duas telas prontas, com Poderes e Ajustes, que não estavam nos protótipos.
  **Página:** `docs/art-previews/pausa-2026-12-24/index.html`.

## 43. O GDD acompanha o jogo (criador, 2026-12-24)

- **Pedido:** "Devia já ser regra atualizar o gdd quando algo que ele diz não estar feito está feito já".
- **Regra:** no topo do `docs/GDD.md` e no `AGENTS.md`. Quem conclui algo que o GDD dá como pendente atualiza o GDD na mesma entrega (a seção e a
  §13). Quem encontra uma linha desatualizada confere no código e corrige na hora.
- **Feito junto:** a §13 passou a listar só o que falta de verdade.

## 44. Set, o deus do tambor (criador, 2026-12-24)

- **Pedido:** quatro magias, tabela no GDD §6.2. "Trabalhe local"; efeitos visuais por um subagente Opus em high; o que não é visual nem musical pelo DeepSeek.
- **Símbolos:** "você decide": 1 Pirâmide, 2 Lótus, 3 Escaravelho, 4 Olho.
- **Magia 1:** no nível 3 o X "detona na hora". Negativos na diagonal viram cópia; um negativo não pode ser a origem.
- **Magia 2:** o 1 s extra vale a cada match.
- **Magia 3:** blocos por sorteio; o tambor mantém o símbolo e a cor ("Sim mantém"); a batida pega os 8 vizinhos; o tambor rasgado ainda dá os pontos extras no match.
- **Magia 4:** errar só perde aquele bloco.
- **Desbloqueio:** "é pra ele ser desbloqueado na campanha, mas por ora deixa isso pra depois". A fase 7 do Infinito que está no código não vale.
- **Boss:** "teoricamente é para enfrentar horus, mas as batalhas de boss SEMPRE deven ser aleatórias no infinito".
- **Bloco de tambor (criador, 2026-12-24):** "Tambor C aprovado, delete os outros": **Barril de Guerra**. A e B foram apagados. Página:
  `docs/art-previews/bloco-tambor-3-opcoes-2026-12-24/index.html`.
- **Efeitos das magias 1, 2 e 4 (criador, 2026-12-24):** "opção A na primeira magia / Quebra pele / opção A salto / aprovados". Magia 1: **A, Pele e areia**. Magia 2:
  **quebra Pele**, e depois "deixa o efeito diferente em cada preservado": ficam as cinco (Pele, Areia, Onda, Eco, Cintura), sorteadas, nunca a mesma duas vezes
  seguidas. Magia 4: **A, Salto** (o bloco musical vira um pandeiro). Página: `docs/art-previews/magias-set-2026-12-24/index.html`.
- **Barril no jogo, quatro maldições e Vaso Mágico (criador, 2026-12-25):** "aprovo todos". Página: `docs/art-previews/tambor-e-maldicoes-set-2026-12-24/index.html`.
  Aprovado sabendo dos defeitos em correção: símbolo cortado no barril, baqueta que cobre o bloco, anéis cortados pela parede, duas figuras do Vaso pouco claras.
- **Entregas (criador, 2026-12-25):** "ENTREGAS ASSIM DEVIAM LEVAR NO MÁXIMO 30 MINUTOS".
- **Magia 1 e bloco musical (criador, 2026-12-24):** as cópias de um bloco musical também ficam musicais ("sim").
  Em 2026-12-25, "se você escolhe um bloco encantado, as copias diagonais também vão ser encantados": o pandeiro das cópias sumia por quase 2 s e agora
  aparece assim que a tinta assenta. Cena `copia_encantada` de `tools/debug/checks/`.
- **Magia 2, brilho da batida (criador, 2026-12-25):** o clarão que sobe pelos blocos distraía. Entre metade, um quarto e sem brilho: "B aprovado", **um quarto**
  (`shine` em `scripts/fx/set_drum_fx.gd`). Página: `docs/art-previews/batucada-brilho-2026-12-25/index.html`.
- **Moldura da escolha de bloco (criador, 2026-12-25):** na câmera lenta, a moldura dourada fica no bloco escolhido enquanto a pilha sobe, em todas as magias de
  escolha; a Múmia Viajante guarda o bloco, não a casa. Cena `marca_escolha`.
- **Set como boss, quatro maldições (criador, 2026-12-24):** tabela no GDD §8.4. "Visualmente eles aparecem mais rachados pelo som".
  - **Respostas (criador):** 1: um toque no tambor o rasga e impede as outras batidas; alcance de 8 vizinhos. 2: um sinal depois do outro, 3 s cada; vira
    **pedra**. 3: sobe só "aquela coluna", "sempre busca subir a mais baixa, aleatória caso tenha mais" de uma. 4: 6 s.
- **Pedra é só pedra (criador, 2026-12-24):** "são PEDRAS, APENAS PEDRAS". O bloco cinza não se chama "de Apep" em nenhum texto do jogo nem documento;
  `apep` e `scale` ficam só como ids no código.
- **Sons (criador, 2026-12-24):** "Mantenha estes guardados para quando outro agente tiver todos efeitos prontos para eu ver qual escolher in-game". Os três ficam
  guardados, nenhum se apaga, e a escolha é dentro do jogo, com os efeitos visuais prontos e troca de kit na hora. São três kits com os mesmos 29 momentos em `docs/art-previews/sons-set-2026-12-24/index.html`: A "Couro e Madeira", B "Trovão do
  Deserto", C "Festa do Tambor". Gerador `tools/audio/set_sfx.py`. **Tema:** `theme_set.mp3` do pacote do criador de 2026-12-20, sem mudança. **Voz:** a definir.
- **Sons de Set (criador, 2026-12-25):** "aprovo a opção B": kit B "Trovão do Deserto". Página com os sons nos vídeos: `docs/art-previews/sons-set-nos-videos-2026-12-25/index.html`.
  O silêncio no começo das maldições é a voz que falta: "não definimos o som de grito de magia / combo de sequencias". O boss solta a voz ao lançar, e Set ainda não tem voz.
  Também havia atraso de verdade: a pancada da Baqueta (0,24 s) e a do Tambor (0,36 s) vinham depois da imagem.
- **Voz de Set (criador, 2026-12-25):** "o grito de magia / combo de sequencias deve ser um Hehe! seguido de um som de batida". Três opções com riso real (CC0) e a batida
  do kit B, 0,8 s cada, à espera da escolha: `docs/art-previews/voz-set-2026-12-25/index.html`, gerador `tools/audio/set_voice_sfx.py` (fontes e licenças no topo).
  Depois de ouvir: "deixa só o hehe". A batida saiu das três. Escolha: "opção A aprovada" (A "Deboche aberto", 0,35 s), para o combo e para as magias dele como boss.
- **Set no jogo principal (criador, 2026-12-25: "sim"):** entraram as quatro magias, as quatro maldições, as figuras do Vaso Mágico, os 29 sons do kit B, a voz e o
  tema. Desde então ele pode sair como boss no Infinito, a cada 10 fases, no sorteio entre os deuses com maldições. Para jogar com ele falta o desbloqueio na Jornada.
  Continuam guardados os kits de som A e C e as aparências B das magias 1 e 4 (desligadas no código).
- **Defeitos achados na entrada e corrigidos (2026-12-25):** a cena `fim_da_luta_set` refaz os quatro primeiros. Se ele caía durante a Ordem, os três couros ficavam no tabuleiro; a
  baqueta e o escurecido paravam na tela da queda; o bloco do Sinal seguia pulando e tocando com uma escolha aberta; a partida reaberta voltava sem as rachaduras. A
  chegada dele no meio da partida parava o jogo por 0,87 s: agora tudo dele fica pronto no carregamento, e a chegada leva 0,10 s, como a de Anúbis e a de Rá.
- **Códice (criador, 2026-12-25):** "a questão da campanha ainda não está definida então ignore por ora". Mesmo depois de enfrentado, a página de Set segue dizendo
  "Ainda não chegou a esta história." até a campanha dele ser definida. Não perguntar antes disso.
- **Para depois (criador, 2026-12-25: "depois"):** o resto dos testes no jogo principal e um vídeo da luta gravado nele.

## 45. Curiosidades: título em cima (criador, 2026-12-24)

- **Escolha:** "Título em cima" (versão B do protótipo).
- **Regra:** o título que não cabe em uma linha fica na primeira, e o objeto ou lugar vai para a segunda. Nos contos em capítulos, o nome do conto
  fica em cima e o capítulo embaixo. O que cabe em uma linha continua como era.
- **Código:** `_curiosity_button` em `scripts/menu.gd`. **Página:** `docs/art-previews/curiosidades-2026-12-24/index.html`.

## 46. Verificador de pilares (criador, 2026-12-24)

- **Pedido:** "como pilares novos vão ser feitos e outros efeitos relacionados a eles ou com eles presentes vão vir posteriormente, tem como criar um módulo que
  checa se não dá erros visuais ou problemas quanto aos pilares? para não ter que SEMPRE testar com todos".
- **Comando:** `python tools/debug/dbg.py pillars`, cerca de um minuto e meio, um jogo só. Pilar novo entra sozinho; efeito novo perto dos pilares ganha uma linha em
  `tools/debug/pillars.txt`. Guia em `docs/debug-tools.md`, seção "Pillars".
- **O que ele não faz:** julgar beleza. Isso é do criador, com as folhas que ele deixa em `captures/debug/pillars`.
- **Prova:** pilar dentro do poço, na frente das pedras, estreito, sem modelo, sem textura, com triângulos demais ou fora da loja, das placas e dos textos; efeito
  escondido ou em cima das pedras; HUD apagado. Cada defeito foi posto de propósito e apontado; os nove pilares de hoje passam nas dez cenas.

## 47. Marca sempre visível do topo da torre (criador, 2026-12-24)

- Criador: "inclusive deixe uma marcação sempre visivel de onde é o topo pq é mt confuso de saber sempre".
- **Escolha, entre corda, friso e céu:** "aprovo a opção B, delete todo o resto". B é a segunda, **o friso**. A corda e o céu foram apagados. **Aprovado no jogo** em 2026-12-24 ("aprovado commita").
- **No jogo:** a borda de baixo do friso é o limite, a borda de cima da primeira fileira. Fica atrás das pedras, de parede a parede, a partida inteira, e o
  escuro de Apep para acima dele. Desenho: `tools/art/brim_frieze.py`; código: `scripts/fx/brim_frieze.gd`; teste: cena `marca_topo`.
  Página: `docs/art-previews/marca-topo-2026-12-24/index.html`.

## 48. Limpeza de 2026-12-24

- **Pedido (criador, 2026-12-24):** "limpe os arquivos temporarios do projeto no geral, tudo que não foi aprovado".
- **Saíram:** a corda e o céu (§47), as fissuras nos pilares reprovadas (§37, página `topo-da-torre-2026-12-24`), a versão A e o protótipo das
  Curiosidades (§45), e as capturas velhas de `captures/debug`. O que estava no git volta com `git show deec5fe:<caminho>`.
- **Ficaram:** o aprovado, o guardado a pedido (Cheia, os três kits de sons de Set, as receitas dos Olhos e do Simum) e o que ainda espera o criador.

## 49. Friso que quebra nos 2 segundos (criador, 2026-12-24)

- **Pedido:** "bem que poderia ter uma animação do friso quebrando pra indicar o intervalo de 2 segundos". Muda a regra da §37 de que nada mostra esse tempo.
- **Escolha, entre das paredes para o meio, a partir da pedra e racha inteiro:** "A partir da pedra". Página: `docs/art-previews/friso-quebra-2026-12-24/index.html`.
- **No jogo:** `scripts/fx/brim_break.gd`. Os pedaços caem um por vez, do mais perto da pedra que encostou ao mais longe, no ritmo do tempo de reflexo (2 s, ou 3, 4 e
  5 s com o Anel Shen), sempre atrás das pedras. Se a torre é salva, voltam para o lugar. Teste: cena `friso_quebra` de `tools/debug/checks/`.

## 50. Batida no topo da torre (aprovada pelo criador, 2026-12-24)

- **Pedido:** "faz ter um feedback quando o bloco colide no topo, um shaking e até um som caracteristico".
- **No jogo:** no instante da batida a tela treme, o friso salta, a pedra amassa, lascas de reboco voam para os lados e o celular
  vibra. Com "menos movimento" nada treme. Código: `_hit` em `scripts/fx/brim_break.gd`.
- **Subida manual:** agora para no instante em que a primeira pedra encosta no topo. Antes a pedra atravessava o limite e voltava, e o tempo de reflexo só começava cerca
  de 0,1 s depois do toque; os 2 s continuam os mesmos. Código: `_update_push` em `scripts/board.gd`; teste: `tests/test_top_out_grace.gd`.
- **Som, entre A "Lintel", B "Laje que Ressoa" e C "Tambor da Serpente":** o criador escolheu "opção B": a pedra bate e fica soando, com duas notas próximas. No jogo:
  `assets/audio/duat/brim_hit.wav`, no volume "Impacto" das opções de som. Página `docs/art-previews/batida-topo-2026-12-24/index.html`, gerador
  `tools/audio/brim_hit_sfx.py`.

## 51. Hórus, o Marionetista: 4 magias, 4 maldições e base do personagem (criador, 2026-12-25)

- **Aprovação:** "aprovo as 4, de resto você decide" (magias), "aprovo tudo" (maldições), execução sequencial e base visual (cores dos loadings, modo noite do retrato novo, cores de UI/pausa/cartazes e figuras do Vaso Mágico). **Efeitos visuais das magias e maldições em combate ficam para outra hora.**
- **Símbolos:** 1 Ankh (`pull_strings`), 2 Pirâmide (`free_strings`), 3 Sol (`set_puppet`), 4 Olho (`taut_string`). Escaravelho e Lótus carregam todas (universais).
- **4 magias aprovadas:**
  1. `pull_strings` (**Puxar os Fios** / *Pull the Strings*, Ankh, tocar 2 blocos): Nv.1 = 1 troca à distância entre quaisquer 2 blocos não-negativos; Nv.2 = 2 trocas, inclui blocos negativos; Nv.3 = 3 trocas (inclui negativos) e o primeiro match fechado com bloco puxado dá +50% pontos.
  2. `free_strings` (**Fios Livres** / *Free Strings*, Pirâmide, desenhar cruzeta `+` em 2 traços): Nv.1 = 5 s liberando movimento vertical (`allow_vertical_swap`), sem recarregar enquanto ativo; Nv.2 = 7 s e +25% pontos em combinações; Nv.3 = 10 s, +25% pontos e movimento diagonal (`allow_diagonal_swap`).
  3. `set_puppet` (**Boneco de Set** / *Set Puppet*, Sol, desenhar contorno do boneco em 2 traços): Nv.1 = 1 bloco aleatório vira bloco-boneco (mantém símbolo) com 3 imitações (cada match feito em outro lugar faz o boneco quebrar 1 vizinho ortogonal, priorizando negativos); Nv.2 = 2 bonecos, 4 imitações; Nv.3 = 2 bonecos, 5 imitações, e combinar o próprio boneco quebra os 4 vizinhos ortogonais + 150 pontos extras.
  4. `taut_string` (**Fio Esticado** / *Taut String*, Olho, tocar 2 blocos não-negativos): Nv.1 = 1 fio ligando 2 blocos; combinar qualquer ponta estala o fio e limpa todos os blocos na linha entre eles (inclui negativos/racha pedras, conta como corrente); Nv.2 = 2 fios; Nv.3 = 2 fios e estalar um dispara o outro em cascata.
- **4 maldições de boss aprovadas** (`Journey.CURSES["horus"] = ["cross_bar", "string_yank", "set_doll", "snare_string"]`, mas Hórus fica fora do sorteio aleatório de boss no Infinito até receber seus efeitos visuais):
  1. `cross_bar` (**Na Mesma Cruzeta**): amarra 2 blocos distantes por 5 s; mover um move o outro junto na mesma direção; combinar qualquer um corta o fio.
  2. `string_yank` (**Puxão de Fios**): suspende 2 pares de blocos por 2 s; se não combinar nenhum bloco do par antes dos 2 s, troca o par à distância quebrando jogadas prontas (sem fechar match).
  3. `set_doll` (**Boneco de Set**): desce preso por 3 fios sobre 1 bloco; a cada 3 s embaralha os símbolos dos 4 vizinhos ortogonais (sem fechar match); 3 toques cortam os 3 fios (1 por toque) ou 1 combinação adjacente derruba na hora.
  4. `snare_string` (**Fio da Armadilha**): estica 1 fio entre 2 pontas atravessando 2–3 blocos por 4 s; se acabar o tempo os blocos no caminho viram pedra (`scale`); combinar uma ponta antes dos 4 s corta o fio, salva os blocos e dá +200 pontos.
- **Disponibilidade atual:** segue fora de `Data.ACTIVE_GOD_IDS` (em breve na tela Deuses) e fora de `LIVE_BOSSES` (sorteio do Infinito) até os efeitos visuais, música, voz e desbloqueio ficarem prontos; testável via debug (`--god=horus` / `--boss=horus`).
- **Entrega base (2026-12-25, sem commit/push e sem vídeo):**
  - **Núcleo não visual (DeepSeek Flash):** `scripts/data.gd`, `scripts/spells/spell_controller.gd`, `scripts/board.gd`, `scripts/journey.gd`, `scripts/boss_fight.gd`, `scripts/game_3d.gd`, `scripts/run_state.gd`, `scripts/ui/archive.gd`, `scripts/ui/boss_defeat.gd`, `scripts/ui/pause_pages.gd`, `scripts/fx/shop_blocks.gd`, `locale/strings.csv`, `tools/debug/kit.gd`. Testes: `test_horus_spells` (79 ok), `test_horus_curses` (62 ok), `test_boss_fight` (182 ok), `test_boss_random` (14 ok), `test_meta` (52 ok) — 0 falhas.
  - **Identidade visual básica (Claude Bws team — Opus 5.6 High Ultracode):** paleta dos 4 loadings (`scripts/transitions/{inks,fx_base,fx_desert,fx_marble,fx_grains,loading_controls}.gd`; hexes em §23), `HUDB_GODS` / `PORTRAIT_REACTIONS` em `scripts/game_3d.gd`, `RIBBON` em `scripts/ui/poster.gd`, `scripts/ui/pause_base.gd`, `scripts/ui/pause_ink.gd`, modo noite regerado (`assets/ui/nilo/night/{full,head}_horus.webp` via `tools/art/night_assets.py`), halos/sombras atualizados de `portrait_horus`, `horus_vantagem` e `horus_vitoria`, e as 4 pedras do Vaso Mágico (`tools/art/vessel_stones.py` → `assets/art/stones/vessel_{pull_strings,free_strings,set_puppet,taut_string}_{albedo,normal,fx}.png`). Testes: `transitions_spec` (41 ok), `night_mode` (100 ok), `meta` (52 ok), `metal_block` (116 ok), `portrait_emotions` (227 ok), `loading_foot` (159 ok), 5 testes de pausa (192, 120, 8, 6, 4 ok) — 0 falhas.
  - **Capturas (só imagens PNG):** `docs/art-previews/horus-basico-2026-12-25/` (aguardam julgamento visual do criador).
  - **Ainda pendente para Hórus:** efeitos visuais de magias e maldições, arte/animação/ambiente da tela de título (`nilo.gd`, `title_alive.gd`, `title_ambience.gd`, `title_ribbons.gd`), tema musical (`menu.gd`), voz (`sound_mix.gd`), sons das magias/maldições, emblemas próprios nas cartas (`free_strings`, `set_puppet`, `taut_string`), nova arte de reação `horus_vantagem`, pilar próprio (`GOD_PILLARS`), fiapos claros em `horus_vitoria` e desbloqueio.

## 52. Ícone de loja (criador, 2026-12-25)

- **Escolhido pelo criador:** Rá fazendo joinha (o "meh, tá ok"), de chapéu de palha, com o sol vermelho atrás.
- **Prova que existe:** folha de teste de máscara do criador, `egistone-icones-mascara-real.zip` (2026-12-21, baixada do muse.ai, fora do repositório), com 300 px por ícone e os cantos já cortados.
- **Falta:** o arquivo original quadrado, sem corte (o Google Play pede 512×512). Só depois dele entram o ícone em `project.godot` e no pacote Android.

## 53. Sobek: kit do criador, 4 magias e 4 maldições (criador, 2026-12-25)

- **Ordem (criador):** "todos os personagens precisam estar finalizados antes de fazer o rework da campanha".
- **Ísis:** as oito propostas do agente foram reprovadas: "desaprovo todos da isis, eu estou com uma ideia em mente". Esperar a ideia do criador, sem propor de novo.
- **Estado do Sobek:** regras das 4 magias e das 4 maldições no código (`scripts/spells/sobek_rules.gd`), sem visual nem som; ele ainda não é jogável.
- **Símbolos (criador: "Ok"):** 1 Lótus, 2 Ankh, 3 Escaravelho, 4 Sol. Pirâmide e Olho carregam todas.
- **Nomes (criador: "Ok"):** os em português. Os em inglês são tradução do agente.
- **4 magias (texto do criador e respostas dele):**
  1. `high_tide` (**Maré Alta** / *High Tide*, Lótus): "desenhe 2 ondas - uma maré invade o tabuleiro, levando com sigo nas ultimas 2/3/4 fileiras todos blocos negativos, recebendo 100/200/300 pontos por cada."
     São as fileiras **de baixo**, escolha feita depois do aviso de que os negativos caem em cima das colunas. O desenho são dois traços ondulados, um embaixo do outro.
     Sem nenhum negativo nas fileiras dela, **a carta recusa** e guarda a carga (criador, 2026-12-25).
  2. `hungry_wave` (**Onda Faminta** / *Hungry Wave*, Ankh): "surge uma onda abaixo de uma lacuna escolhida, tocar na onda faz com que ela devore o bloco mais fundo, derrubando a fileira. O jogador pode fazer isso 2/3/4 vezes durante um intervalo de 10 segundos."
     "Lacuna" é **coluna**; todas as mordidas são **na coluna escolhida**.
  3. `scaly_block` (**Bloco Escamoso** / *Scaly Block*, Escaravelho): "desenhe um crocodilo simples - Transforma um bloco em um bloco escamoso vivo (universal especial), fazer um match com ele faz com que ele se mova dirigindo até outro bloco do mesmo tipo que fez match com ele, destruindo todos blocos no processo, recebendo 100/250/350 pontos por cada bloco destruído. Quando o jogador faz um match com este bloco, o tempo para até ele encontrar o bloco equivalente, o jogador ainda pode mover blocos."
     Depois do desenho, **o jogador toca no bloco**: tem **3 segundos**, com o jogo parado, como no Ankh do Retorno; se o tempo acaba, a carga se perde. Um **negativo não pode** virar Bloco Escamoso (criador, 2026-12-25).
     O alvo é o igual mais próximo, e o crocodilo come ele também. O alvo pode fugir, **sem limite**: "se o alvo for destruído antes dele chegar, ele imediatamente procura outro continuando suas destruições".
  4. `open_jaws` (**Boca Aberta** / *Open Jaws*, Sol): "uma boca aberta de crocodilo surge no topo do tabuleiro, devorando todos blocos que subirem até o limite durante 7/11/15 segundos, blocos negativos devorados assim dão 100/200/300 pontos extras."
     O desenho é um **V deitado**, como boca aberta.
- **4 maldições (texto do criador e respostas dele):**
  1. `tide_trade` (**Troca da Maré** / *Tide Trade*): "uma maré surge lançando 2 blocos negativos aleatórios ao topo do tabuleiro, levando consigo 2 blocos aleatórios, priorizando blocos de mesma cor juntos (isso significa que leva 2 blocos juntos, 2 blocos cujo um terceiro daria um match)".
     Os negativos saem de pedra, múmia vermelha, areia, selo e metal.
  2. `riptide` (**Correnteza** / *Riptide*): "uma maré passa em uma fileira embaralhando todos blocos (esta magia tem mais chances de ocorrer comparada com as outras)".
     Sai **o dobro das outras**: 4 em cada 10, sem repetir em seguida (§21). Embaralhar **pode** fechar combinação, por sorte.
  3. `ambush` (**Tocaia** / *Ambush*): "um crocodilo surge em um dos lados dos pilares buscando um bloco especial. após 2 segundos marcando os blocos especiais, ele pula e devora eles".
     Devora todos os marcados, inclusive moeda, ouro e os criados pelas magias do jogador, como tambor e múmia.
  4. `underwater` (**Debaixo d'Água** / *Underwater*): "uma maré surge nas ultimas 3 fileiras durante 8 segundos, trocas demoram 1 segundo extra para serem realizadas ( a animação demora) embaixo da água."
     São as 3 fileiras de baixo.
- **Já existe no código e serve aqui:** tempo parado com o jogador livre é o da pedra do eclipse (`Board.time_stop`); a duração da troca é de cada bloco (`sw_dur`).
- **Detalhes pequenos das regras (criador, 2026-12-25: "Você decide e mostra"):** velocidade do crocodilo, caminho, empates e parecidos são do agente, que entrega a lista escrita e os mostra no vídeo; o criador muda o que quiser.
- **As regras não esperam as reações do HUD (criador, 2026-12-25):** "elas nao precisam, comece".
- **Efeito da Boca Aberta (criador, 2026-12-29): A, O Friso Morde:** "absurdamente perfeitos os 3, mas opção A aprovada". O friso pintado do topo vira a boca; só o pedaço da coluna que comeu cai sobre o
  bloco; os 12 dentes caem um por um e marcam o tempo. Vídeo e sons em `docs/art-previews/boca-aberta-2026-12-29/index.html`; ainda não está no jogo. B A Boca d'Água e C Os Dois Guardiões foram elogiadas e ficam
  guardadas. **Apep (criador, 2026-12-29: "sim"):** ele some
  enquanto a boca está aberta: recolhe-se quando o friso abre e, se a torre ainda estiver alta no fim, volta a descer, como já faz com o linho do Anúbis.
- **Troca da Maré, visual e sons (2026-12-29):** o criador escolheu a **B, O Friso Cospe** (2026-12-30), entre três ideias filmadas com som: A O Bote, B O Friso Cospe, C O Giro da Morte (`docs/art-previews/troca-da-mare-2026-12-29/`). Ainda não está no jogo.
- **Correnteza, visual e sons (2026-12-30):** entre três ideias filmadas com som (A A Rabanada, B Os Seixos, C O Canal; `docs/art-previews/correnteza-2026-12-30/`), o criador escolheu a **B, Os Seixos**, com um pedido: "queria que fosse lançado uma bola de água até a fila pra deixar mais claro o que faz". Caminho da bola escolhido pelo criador (2026-12-30): **pela frente do tabuleiro**. O filme com a bola está em `docs/art-previews/correnteza-bola-2026-12-30/` e foi **aprovado pelo criador em 2026-12-30** ("aprovo a água"), com os sons. Ainda não está no jogo.
- **Tocaia, visual (2026-12-30):** entre três ideias filmadas com som (A O Relevo do Pilar, B Olhos na Fresta, C A Sombra; `docs/art-previews/tocaia-2026-12-30/`), o criador escolheu a **C, A Sombra**: a sombra do crocodilo entra pelo pilar, passa sobre os blocos especiais, nasce uma roda de dentes de pedra em volta de cada um, e as rodas se fecham como mandíbulas uma depois da outra. Motivo dele: "as outras exigiriam fazer um equivalente para cada pilar do jogo". Os sons são os do vídeo; ele não os comentou. Ainda não está no jogo.
- **Debaixo d'Água, visual (2026-12-31):** entre três ideias filmadas com som (A O Aquário, B O Dorso na Superfície, C O Lodo do Nilo; `docs/art-previews/debaixo-dagua-2026-12-30/`), o criador escolheu a **A, O Aquário**: a água clara sobe até a terceira fileira, com a superfície balançando e a luz do sol dançando nas pedras; na troca lenta os dois blocos flutuam, dão a volta um no outro e soltam bolhas; no fim a água escorre para baixo. Ele também elogiou a C ("a A e a C são absurdas de boas"), que não foi escolhida. Os sons são os do vídeo; ele não os comentou. Com ela, as 4 maldições do Sobek têm visual escolhido. Ainda não está no jogo; ao pôr, o movimento deve seguir a posição real dos dois blocos, em qualquer lugar da água e em mais de uma troca ao mesmo tempo.
- **As 4 maldições no jogo (criador, 2026-12-31):** ele mandou colocar as quatro no jogo. **Correnteza:** o embaralho espera a bola de água chegar (0,32 s, como no vídeo aprovado); durante o voo a fileira fica livre ("Pode mexer") e, quando a bola bate, embaralha o que estiver nela. **Sorteio dos chefes:** com os efeitos prontos, o Sobek já entra, mesmo sem voz e sem as cinco reações ("Sim, já entra"). **Blender e Motion Lens:** a regra de só animar com os dois respondendo vale também para esta parte; a animação começa quando ele liberar o PC. **2027-01-01 ("aprovo, sim"):** a água da Troca da Maré no jogo está aprovada como ficou, e o quadro do HUD do Sobek como chefe usa o retrato aprovado dele. Correnteza, Tocaia e Debaixo d'Água no jogo também aprovadas ("aprovo", 2027-01-01), pela página `docs/art-previews/maldicoes-sobek-jogo-2027-01-01`. O Sobek entrou no sorteio dos chefes do Infinito nesse dia. Sem escolha dele ainda: cores do cartaz de abertura (usa as de Rá), aparência dos anúncios das maldições, tema da luta, voz e cinco reações.
- **Sobek jogável só no Diário (criador, 2027-01-01):** "depois que finalizar tudo, coloca o sobek como jogável mas só nos diários por ora afinal ele n tem tela de título nem gestos ainda". Pedido registrado, **ainda não feito**: fica fora do título e do Infinito. **Ordem ("Siga a ordem, sim"):** 1. conferência das maldições na pasta verdadeira e medição de desempenho, quando o Altar novo compilar; (**feito em 2027-01-01**, números em `docs/auditoria-desempenho-2027-01-01.md` §0) 2. visual e sons já aprovados das 4 magias no jogo, uma por vez, com vídeo; 3. abrir o Sobek no Diário. Em aberto: pedras das magias, cores do HUD e rival no dia de chefe.
- **Em aberto (perguntar):** voz; cores dos loadings (§23); as cinco reações do HUD (abaixo); desbloqueio.
- **Efeito da Maré Alta (criador, 2026-12-29): B, O Dorso:** "ambas opções A e B são excelentes, iremos com a B". Um crocodilo feito de água nada dentro das fileiras, arranca os negativos e fecha com
  a batida da cauda. Protótipo no Blender; no jogo desde 2027-01-01 (abaixo). A O Jarro também foi elogiada e fica guardada; C O Cardume não foi escolhida. Água escolhida em 2026-12-27: cristalina,
  translúcida e estilizada, com os blocos aparecendo por trás; a onda da versão 3 foi recusada: "esta onda não parece ter alta qualidade, além de não ter água transparente e cristalina".
  Página: `docs/art-previews/efeitos-sobek-2026-12-28/index.html`; ideias das outras três magias em `ideias.md` e cenas do Blender em `cenas/`, na mesma pasta.
- **Sons da Maré Alta (criador, 2026-12-29): A, Água de Cristal:** "aprovo a opção A, delete as outras". Nove sons: a água sobe, o bote, um para cada negativo (areia, pedra, múmia, selo, metal), a cauda e
  o escoamento. Gravações reais CC0 do Freesound mais síntese; gerador, autores e links em `docs/art-previews/sons-mare-alta-2026-12-29/gerador/`. As outras duas foram apagadas. Entraram no jogo em 2027-01-01.
- **Maré Alta no jogo (2027-01-01), aprovada pelo criador no vídeo do jogo ("tudo aprovado"):** efeito B e sons A em `scripts/fx/sobek_spell_fx.gd` e `sobek_tide_fx.gd`. A regra espera 0,27 s antes de tirar a primeira coluna (`TIDE_WAIT`, 16 quadros), como no filme. Com 2 ou 4 fileiras o crocodilo muda de tamanho junto. O selo impede lançar magias, então a Maré Alta só o leva se ele cair depois do lançamento, e aí ele quebra do jeito comum. Página: `docs/art-previews/mare-alta-jogo-2027-01-01/`.
- **Efeito e sons da Onda Faminta (criador, 2026-12-29): A, Olhos na Água:** "opção A". A própria água é o crocodilo: os olhos ficam de fora e, no toque, ela vira a mandíbula. As placas das costas contam as
  mordidas que restam; a poça que baixa e as pálpebras contam o tempo. Escolhida no vídeo com os sons dela, na linha da Água de Cristal. Protótipo no Blender; ainda não está no jogo. Não escolhidas: B A Tigela, C A Ninhada.
  **Correção pedida (criador, 2026-12-29: "Sim, corrigir"):** o bloco que será comido fica visível durante a espera, e o resto continua igual. Feita no protótipo.
  **Largura (criador, 2026-12-29):** "não há lógica na magia anterior do sobek cobrir 3 blocos quando é um efeito que come apenas 1". A água e o crocodilo passam a ocupar só a coluna escolhida, a largura de 1 bloco. Feita no protótipo e **aprovada pelo criador em 2026-12-29**: "aprovado os olhos na Agua, da opção A". Ainda não está no jogo.
  Defeitos conhecidos do protótipo: as placas que contam as mordidas ficaram pequenas; no fechar da boca o bloco quase some; por poucos quadros só as sobrancelhas aparecem, como dois palitos.
  Página: `docs/art-previews/onda-faminta-2026-12-29/index.html`; cenas em `cenas/` e sons em `gerador/`, na mesma pasta.
- **Bloco Escamoso, três ideias recusadas (criador, 2026-12-29):** "eu desaprovo todas ideias, o bloco não faz sentido além de ser completamente estilizado 2D assim, não encaixa no jogo, tente uma abordagem diferente".
  Eram A O Ovo, B O Enrolado e C A Bocarra: bonecos desenhados no lugar da pedra, contra `docs/tile-effects-rule.md` (o próprio bloco se transforma). O criador escolheu na segunda rodada (abaixo).
  Página das recusadas: `docs/art-previews/bloco-escamoso-2026-12-29/index.html`; cenas em `cenas/` e sons em `gerador/`, na mesma pasta.
- **Efeito e sons do Bloco Escamoso (criador, 2026-12-29): B, O Relevo Vivo:** "todas opções são boas mas eu vou com a B". O crocodilo é o desenho da pedra, em relevo, como o escaravelho; no match ele sai nadando pela face das
  outras pedras, que estouram em pedaços. Feito com a pedra 3D do jogo. Escolhido no vídeo com os sons dele. Protótipo no Blender; ainda não está no jogo. Não escolhidas, elogiadas e guardadas: A Couro de Pedra, C A Estátua.
  Defeitos conhecidos do protótipo: a boca não abre (quebra com o focinho); olhos minúsculos no tamanho do jogo; a figura cresce cerca de 18% ao sair da pedra; Motion Lens 24,7 de 100.
  Página: `docs/art-previews/bloco-escamoso-pedra-2026-12-29/index.html`; cenas em `cenas/` e sons em `gerador/`, na mesma pasta.
- **Reações do HUD (criador, 2026-12-25):** "quero que use o antigravity no nivel mais alto possível do neon pra criar 3 opções para cada uma dos gestos do personagem", começando por perigo.
  Primeira rodada reprovada: "todos péssimos, todos usam a exata mesma pose ,eu pedi 3 opções DIFERENTES, nao iguais". A cota de imagem do Antigravity acabou e volta em 2026-12-30, 07:45.
  O criador mandou esperar ("QUE ESPERE ATÉ QUE ELA CONSIGA"), guardar os três esboços de pose do agente ("nao descarte") e usá-los "de referencia para as gerações". Os esboços não são arte aprovada.
  Referências e pedido de pintura: `docs/art-previews/sobek-gestos-2026-12-25/perigo-esbocos/`. **Fundo do quadrado nas reações (criador, 2026-12-26):** "o vermelho escuro rasgado" (igual ao de Rá, Anúbis e Set em `4-perigo-dos-outros-deuses.png`). Cota reconferida em 2026-12-26 (`generate_image` aceita no máximo 3 imagens de referência por chamada): `RESOURCE_EXHAUSTED` até 2026-12-30, 07:45 (-03:00).
  **Tom do vermelho e poses (criador, 2026-12-28):** em `perigo` e `derrota` do Sobek, o vermelho é o do Rá. As poses de `vantagem`, `magia`, `vitoria` e `derrota` ficam livres para quem desenhar: 3 opções de cada, e o criador escolhe. As 3 de perigo seguem os esboços guardados.

## 54. Checklist de personagem novo, tela de título obrigatória e ícones de Hórus aprovados (criador, 2026-12-25)

- **Tela de título obrigatória por personagem (criador):** "set ainda não tem a arte de tela de título, você não me mencionou isso e precisa urgentemente ter escrito no gdd que todo personagem novo tem que ter a arte de tela de título".
  Todo personagem novo/jogável exige arte de tela de título própria (`bg_title_<deus>`, `Nilo.TITLE_BG`, `title_alive.gd`, `title_ambience.gd`, `title_ribbons.gd`). Hoje apenas **Rá** e **Anúbis** têm; **Set**, **Hórus**, **Sobek** e **Ísis** ainda não têm.
- **Checklist completa de personagem novo (criador):** "crie uma checklist para futuros personagens também, que contenha tudo que é específico para personagens, loadings de cores diferentes, telas de cores diferentes, a arte de título, os icones, a musica tema, o tema de boss fight, os sons das magias, o som da sequencia 4x e etc".
  Checklist consolidada em `docs/GDD.md §6.3` e referenciada em `AGENTS.md` (`# Character deliveries`).
- **Ícones padronizados de Hórus:** retrato principal `portrait_horus.png` (`368×454`, quadrado `298 px`, `sq_y=122..411`, zoom `1.15×`), as 5 reações (`368×490`, base `y=441..445`, zoom `1.07–1.15×`) e os 18 halos (`_halo_0..2`) com margens positivas aprovados anteriormente (`docs/art-previews/horus-icones-padronizados-2026-12-25/`). Na sequência, o criador apontou que o ícone da galeria ainda parecia pequeno e aprovou o **`A1 1.25× (sem boneco)`** em `assets/ui/nilo/head_horus.webp` (`340×442` RGB, `43.176 B`) e `assets/ui/nilo/night/head_horus.webp` (`340×442` RGBA, `44.372 B`): `zoom=1.25×` absoluto, `eye_dst_x=156`, quadrado coral contínuo em `y=115..409`, ponta da coroa e espiral inteiras (`0 px` cortados acima de `y=115`) e boneco de Set removido (`0 px` residuais). Backups em `docs/art-previews/horus-icones-padronizados-2026-12-25/antes-125x/`. Verificado via `dbg.py import` (0 erros), `test_night_mode` (100 ok, 0 falhas) e capturas reais dia/noite em `docs/art-previews/horus-icones-padronizados-2026-12-25/deuses-{dia,noite}-125x.png` (0 falhas, 0 problemas). `portrait_horus.png` e as 5 reações do HUD foram mantidos intactos aguardando confirmação do criador.
- **Corpo inteiro de Hórus (`full_horus`, criador: "aprovo"):** Opção 1 harmonizada ("O Mestre de Cerimônias", `opcao-1-harmonizada.jpg`, `sat_med=0.364`, nanquim sépia quente `G−B=+7`) aprovada e instalada em produção em `assets/ui/nilo/full_horus.webp` (`700×1068` RGB, figura em `y=12..1045`, margem inferior `22 px`) e `assets/ui/nilo/night/full_horus.webp` (`700×1068` RGBA). Backups em `docs/art-previews/horus-corpo-novo-2026-12-25/antes/`.
- **Recorte do modo noite refinado (2026-12-25):** corrigidos os defeitos em `assets/ui/nilo/night/full_horus.webp` (`156.132 B`) e `assets/ui/nilo/night/head_horus.webp` (`44.286 B`, junto com `head_horus.webp` `43.160 B`): removido o triângulo branco entre manga e cintura, removida a mancha bege/branca do chão entre/sob os banquinhos (restam só hachuras escuras sutis em sépia; madeira e barra 100% preservadas), removidos halo claro/fiapos externos (protegendo os 4 fios e o creme das penas/estrelas/coroa), fechado o furo na estrela direita da barra e limpo o micro-degrau de 2 px no topo direito de `night/head_horus.webp`. Verificado via `dbg.py import` (0 erros), `test_night_mode` (100 ok, 0 falhas), auditoria nas 3 cores noturnas (roxo/azul/marrom) e capturas reais em `docs/art-previews/horus-corpo-novo-2026-12-25/{comparacao-noite-antes-depois,deuses-noite-fix,deuses-dia-fix}.png`.

## 55. Set liberado para jogar (criador, 2026-12-25)

- **Pedido:** "pq o set tá bloqueado? eu quero testar ele" e depois "Libera o Set": aberto na tela de Deuses desde o começo, até a Jornada existir.
- **Evento Diário:** "Sim, entra no sorteio". Nos sábados de boss ele não sai, porque ainda não tem rival na Jornada.
- **Modificador 3 (magias de todos os deuses):** "Sim, inclui o Set": o sorteio passa de 8 para 12 magias, para qualquer deus da partida.
- **Códice sem mudança** (§44): a página de Set segue dizendo "Ainda não chegou a esta história.", e as magias listadas são as de Rá e Anúbis.
- **Conquistas:** continuam 936; as 48 de Set, que já existiam, passam a aparecer (792 ao alcance).
- **Exceção à lista do GDD §6.3:** ele foi liberado antes de ter arte de título, cores próprias nos loadings e na pausa, pilar e tema de luta. Até lá o título
  mostra a pintura de Rá. A lista segue valendo para dar o personagem por completo.
- **Lição:** jogador novo que escolhe Set faz a primeira lição com Rá e depois joga com Set (não há lição nem texto dele).

## 56. Pedra, metal e múmia andam para a casa vazia ao lado (criador, 2026-12-25)

- **Pedido, com um print de um metal travado entre uma casa vazia e outro metal:** "isso é bug, blocos como rochas e blocos de metal é pra serem
  capazes de ser movidos quando não há nada ao lado deles".
- **Regra:** "Basta o lado para onde vai": o jogador arrasta pedra, metal ou múmia para a casa vazia ao lado, mesmo com um bloco do outro lado.
  Nenhum dos três troca de lugar com outro bloco. Substitui a regra do metal de 2026-12-21 (os dois lados vazios).
- **Múmia:** "Sim, a múmia também", vermelha e azul.
- **Toques:** pedra e múmia passam a contar o toque ao soltar o dedo sem arrastar, como o selo já fazia; arrastar não gasta toque.
- **Sem mudança:** na vertical e na diagonal (modificadores 10 e 11) os três continuam parados; bloco enfaixado e o que ainda cai do céu não se movem.
- **Testes:** `tests/test_metal_block.gd`, `tests/test_mummy.gd`, `tests/test_board.gd` e a cena `pedra_metal_andam` de `tools/debug/checks/`.

## 57. Bloco de Ouro, carta de ganho de ouro e Bolsa de Ouro (criador, 2026-12-25) — só registrado

- **Estado:** nada no código. "só deixe tudo registrado no gdd por ora". Lista em `docs/GDD.md` §13.
- **Bloco de Ouro:** "completamente interagivel e n faz match com nada"; "pode clicar 3 vezes até ele ser destruído". Cada toque paga um valor sorteado.
- **Vem de uma carta lendária:** "ao invés dele vir naturalmente, é uma carta lendária e aumente a media pra entre 50 a 200". Substitui só a origem (subia sozinho) e o
  valor (era de 10 a 50). **A chance definida continua: 20% por fileira**, com a carta ("MAS EU JÁ NÃO DEFINI?").
- **Onde entra o ouro:** "Mesmo contador das moedas". **Destruído por magia:** "Paga os toques que faltam".
- **Pedra dourada:** "Ficam as duas".
- **Carta nova de ganho de ouro:** "aumenta os ganhos de ouro em 10/20/30%".
- **Bolsa de Ouro (Nub):** "15 par 13 pra 10 pra 8 apartir de agora", no lugar de 15, 12, 8 e 5. Com a base em 15 fileiras, o aumento da moeda para 20% por
  fileira, pedido antes na mesma conversa, deixa de valer.
- **Em aberto (perguntar):** se a carta do Bloco de Ouro acumula; nome das duas cartas; raridade da carta de ganho; se o bônus dela
  vale também para os blocos de moeda e o Bloco de Ouro; visual, sons e ícones.

## 58. Três modificadores novos do Evento Diário (criador, 2026-12-25) — só registrado

- **Estado:** nada no código. "adicione no gdd o pedido pra 3 novos modificadores do desafio diario". No GDD §8.2 são o 16, o 17 e o 18.
- **16:** "Você recebe 50% mais ouro ao concluir este desafio".
- **17:** "blocos de ouro tem 20% mais chance de surgirem mas tocar neles tem 50% de chance de avançar a fila". Depende do Bloco de Ouro (§57).
- **18:** "uma vez a cada 10 segundos, o proximo match que você realiza detona a fileira inteira".
- **Respostas (criador, 2026-12-25):** 16: "o ouro de desbloquear coisas no altar" (o do perfil, não as moedas da Feira); concluir é ganhar "a primeira" estrela (12.000 pontos), e a partida "continua até perder". 17: "os 20% somam a chance base, é
  como se o desafio ja comecasse com esta carta ligada": 20% + 20% = 40% por fileira. 18: "ela dá pontos, eu digo a linha inteira detona": saem todos os blocos da fileira, negativos também. Match em pé: "Só a linha do meio"; com 4 blocos, "A de cima" das duas do meio.
- **Regras dos três fechadas.**

## 59. Auto-play da live do TikTok joga a live inteira (criador, 2026-12-25)

- **Pedido:** "então ele n faz nada e nem funciona". O robô parava na primeira escolha de carta, não usava magias e não recomeçava.
- **Cartas:** "Sorteia uma carta". **Feira:** "Compra o que der".
- **Fim da partida:** "Troca de deus a cada partida" (Rá, Anúbis, Set, na ordem de `Data.ACTIVE_GOD_IDS`). O anúncio para continuar é recusado.
- **Perfil:** "Não, nada é salvo". `Save.read_only` liga com `--live`, `--autoplay` ou `--live-ws=`: perfil, partida guardada e ajustes não são escritos.
- **Sem combinação pronta**, o robô planeja a jogada seguinte e nunca fica trocando as mesmas duas pedras de um lado para o outro.
- **Ponte:** `tiktok-live-connector@2.6.0` (camada `/legacy`), Node 20 ou mais novo. Regras em `docs/GDD.md` §8.6.
- **Testes:** `test_live_autoplay` e `test_live_mvp`.

## 60. Múmias de metal/areia, timeout da Múmia Viajante, reversão do modificador 5 e modificador 19 (criador, 2026-12-27)

- **Implementação não visual:** feita pelo DeepSeek Flash (`deepseek/deepseek-v4.1-flash`, effort `high`, via `commandcode`); HUD visual do modificador 19 feito pelo agente coordenador em `scripts/fx/modifier_fx.gd` (`draw_seq_goal`) + `scripts/game_3d.gd` (`seq_goal_hud`).
- **1. Timeout de `mummy_path`:** com ≥ 1 bloco vivo em `mummy_pick`, o tempo esgotado agora conjura com os blocos já escolhidos (`"mummy_path_timeout"`, igual a `copy_beat_timeout`); com 0 blocos válidos, mantém 100% da carga e cooldown de 10 s.
- **2. `mummy_path` aceita `metal` e `sand`:** vira múmia andante **colorida** do símbolo dela (`walk = 1`), retendo `sp`. **Múmia de metal** só esmaga o bloco abaixo quando cai (`S.FALL`, nunca ao andar). **Múmia de areia** se destrói após 3 movimentos (trocas do jogador **e** passos dela andando) ou quando um bloco cai em cima dela.
- **3. Múmias virando `sand`/`metal` por modificadores (1, 4, 5 e 12):** múmia andante (`walk != 0`) mantém `walk`/`walk_t` (vira múmia de areia/metal, zerando `sand_moves`/`metal_spent`); múmia vermelha (`sp == "mummy"`) é substituída por bloco comum de `sand`/`metal`.
- **4. Pares proibidos, repetição e reversão de 15 s do modificador 5:** adicionados `[6, 19]` e `[5, 12]` em `Modifiers.NEVER`. O modificador 5 agora reverte cada bloco ainda vivo ao estado anterior (`uid`, `sp`, `walk`, símbolo, contadores) após **15 s** (blocos destruídos não voltam; novo toque não sobrescreve o snapshot original; salvo em `to_dict`/`from_dict`). Auditoria de 480 dias confirmou **0 repetições consecutivas de ID** em `daily_event.gd`: o `5` apareceu em 25/12 e 27/12 (com boss `[15]` em 26/12), e houve 14 ocorrências de `5`/`12` em dias vizinhos.
- **5. Novo modificador ID 19 (preservando 16–18 no GDD §8.2):** pilha sempre parada (`board.freeze_rise`, sem mexer em `rise_pause`/`walk_active()`); o jogador precisa atingir sequência `≥ X` (`X = min(10, 1 + fase)`) antes de `T` segundos (`T = max(5, 21 - fase)`), mostrado em placa rasgada no estilo HUD B no topo do tabuleiro (`MOD_19_HUD`); cumprir `≥ X` reinicia `T` e zerar `T` dispara derrota pelo fluxo normal (`_on_topped_out()`).
- **Testes e cena:** `test_mummy` (148), `test_mummy_audio` (55), `test_modifiers` (238 em 4 partes), `test_daily_event` (233), `test_metal_block` (157), `test_sand_block` (91), `test_anubis_spells` (124), `test_modifier_look` (9), `test_board` (6 suítes), e cena `tools/debug/checks/mumia_metal_mod19.txt`.

## 60. Faixas de recompensa e tela única de escolhas (criador, 2026-12-26) — faixas e as 15 cartas no jogo; visual no jogo ainda não julgado

- **Pedido:** "trabalhe em uma solução pra tela n ficar indo pra tela de escolha de cartas/loja em forma de jumpscare pro jogador, talvez surgir uma faixa animada no topo direito onde você pode clicar pra pausar o jogo e ir para a tela".
- **Uma tela só:** "a ideia é que o jogador consiga pegar todos acumulos de recompensa em uma tela só".
- **Faixa de recompensa:** 8 segundos; "ao terminar sem o jogador clicar nela, ela escolhe uma recompensa aleatória das 3 presentes".
- **Faixa da Feira:** "um faixa diferente que fica por 15 segundos ao invés de 8 e não fica junto com a outra faixa".
- **Depois:** código com o DeepSeek, visual com o agente; "criar mais cartas para selecionar, no mínimo 10, com 3 delas relacionado a ganho de ouro, não precisa serem todas de acumulos".
- **Protótipo:** `docs/art-previews/faixa-recompensas-2026-12-26/index.html` (clicável, 2 vídeos, 6 imagens). **Aprovado pelo criador em 2026-12-26:** "faixas aprovadas".
- **Raridade nova (criador, 2026-12-26):** "raridade Exótica (acima de rara, abaixo de lendária)".
- **As 15 cartas novas (criador, 2026-12-26; "Vou dizer todos que quero mudanças"), no jogo desde 2026-12-26:** os valores 1/2/3 são por cópia; sem três valores, a carta não acumula.
  1. **Balança do Mercador**, Exótica: "1/2/3 a cada fase nova, transforma um bloco aleatório seja genérico ou negativo em uma moeda. Se for um bloco sem cor, se torna uma moeda universal."
  2. **Dízimo da Sequência**, Rara: "Sequência de 8x/6x/4x ou mais paga 15 de ouro".
  3. **Cofre de Ptah**, Rara: "Consumível - Na próxima vez que perder uma partida, pode pagar 100 ouro para reviver, destruindo as 3 fileiras no topo."
  4. **Estandarte de Wepwawet**, Comum: ondas negativas demoram 15/30/45% mais (proposta do agente, o criador não pediu mudança).
  5. **Incenso Kyphi**, Exótica: "ao finalizar uma sequência de 3 ou mais adiciona mais 2/3/5 segundos extras no timer do bloco negativo mais próximo de chegar".
  6. **Pedra Angular**, Rara: "Subir uma linha é tratado como uma sequência extra."
  7. **Escudo de Neith**, Exótica: "Após usar uma magia, o próximo bloco negativo interagivel que tocar encima o destruirá de imediato."
  8. **Pincel do Escriba**, Exótica: "Desenho perfeito concede 50 ouro".
  9. **Rede de Pesca**, Exótica: "Combinar 4 ou mais transforma um bloco negativo aleatório em uma moeda".
  10. **Máscara Mortuária**, Amaldiçoada: "Há uma chance de 20% da próxima fase ser uma boss fight, porém, derrotar um boss recompensa 150 ouro".
  11. **Barca Noturna**, Exótica: "O primeiro match a cada fase detona todos blocos do mesmo tipo."
  12. **Serpente Uraeus**, Amaldiçoada: magias carregam 2× mais rápido, ondas negativas 25% mais cedo (proposta do agente, o criador não pediu mudança).
  13. **Ankh Reversa**, Amaldiçoada: "Derrotar um boss ganha um reviver gratuíto. A fila anda 15% mais rápido."
  14. **Pirâmide da Prosperidade**, Rara: "Sequências podem chegar até 24/36/48x."
  15. **Chapéu do Nilo**, Comum: "Conjurar uma magia inicia uma sequência de 1/2/3x".
- **Regras fechadas (criador, 2026-12-26):**
  - Feira: os 15 s acabam sem toque e o jogador perde a visita ("sim").
  - Faixa de recompensa: uma recompensa nova **reinicia** os 8 s ("reinicia"; o protótipo gravado mostra sem reiniciar).
  - "sigo suas recomendações": Dízimo (8/6/4), Incenso (3 ou mais) e Chapéu (1/2/3) contam **matches seguidos**, não o número da tela; o Dízimo paga **uma vez por Sequência**; o ouro
    do Dízimo, do Cofre, do Pincel e da Máscara é a **moeda da Feira** (o contador abaixo dos pontos); a Pedra Angular **só aumenta uma Sequência já aberta**; a chance das
    raridades na fase 1 passa a 45% comum, 30% rara, 15% exótica e 10% lendária.
- **No código (2026-12-26):** regras em `scripts/modes/reward_queue.gd` (DeepSeek), faixas em `scripts/ui/reward_ribbon.gd` e tela única em `scripts/ui/reward_board.gd` (agente).
  Escolhas do agente, sem pedido do criador: o relógio da faixa para enquanto o jogador não pode tocar nela (mira, Ankh, ritmo, pausa, 3-2-1); mais linhas do que cabem rolam com o dedo;
  os avisos de onda descem para baixo da faixa; o chefe da fase 10 espera as faixas e a fase não passa enquanto ele não vem; os sons são os das cartas atuais.
- **Testes (DeepSeek, 2026-12-26):** `test_reward_ribbon` 39, `test_reward_fair` 30, `test_reward_views` 69 (agente); atualizados para as faixas: `test_phase_hold` 54, `test_shop_effects` 127,
  `test_boss_fight` 185, `test_count_back` 35, `test_interruption` 63, `test_live_autoplay` 72, `test_pack_part2` 20, `test_audit_shop1` 11. Cena `faixas` em `tools/debug/checks/`; comandos novos
  `reward`, `fair`, `rewardtime`, `tapribbon` e `confirm`. Testes que abriam o evento diário de hoje (`test_rewards`, `test_boss_fight`, `test_shop_effects`) quebravam aos sábados, dia de chefe: agora usam data fixa.
- **Vídeo no jogo:** ainda não gravado. O criador liberou "Só os testes" (memória, 2026-12-26).
- **Escolhas do criador (2026-12-26, depois de ver as 15 cartas e as três cores):** Exótica **verde jade** `#2c9a62` ("A"); a chance dela **sobe 2 por fase**.
  "nao precisa gravar nada, só coloca as coisas no jogo": esta entrega vai para o jogo sem vídeo.
- **Nenhuma carta trancada (criador, 2026-12-26):** "como assim tem cartas trancadas? isso nem devia existir, n devia existir cartas trancadas no altar." O sorteio de 40 de ouro sai do Altar de Thoth;
  a grade de cartas dele fica, com todas abertas ("Manter, todas abertas"); as 10 conquistas de girar o Altar saem ("Tirar as 10"). O Altar continua vendendo transições, bases e pilares.
- **Moeda universal:** a moeda com a figura brilhando em arco-íris, o mesmo sinal que o curinga já usa no jogo (agente; não precisou de arte nova).
- **Ícones e textos das cartas:** desenhados e escritos pelo agente; fontes em `docs/art-previews/cartas-novas-2026-12-26/`.
- **Cartas no código (2026-12-26):** regras em `scripts/modes/card_effects.gd` e `scripts/board.gd`, ligadas em `scripts/game_3d.gd` (DeepSeek); ícones, cores, textos, tela do Altar, moeda universal,
  ouro voando para o contador e brilhos (agente). Testes: `test_card_board`, `test_card_effects`, `test_card_revives` (DeepSeek); cena `cartas` em `tools/debug/checks/`, seis casos. As conquistas passam de 936 para 926.
- **Leituras e escolhas do agente nas cartas, sem pedido do criador:** Chapéu do Nilo só age sem Sequência aberta; Escudo de Neith guarda uma carga só; Estandarte e Uraeus também mexem na onda que já
  está contando; Tinta e Camaleão não são ondas negativas e ficam de fora; Barca Noturna começa a valer na fase seguinte; Máscara, Ankh Reversa e Cofre não aparecem no Evento Diário (sem chefe
  de fase e sem continuar), e o Pincel não aparece para um deus sem desenho; o Cofre fica ao lado do anúncio, que continua disponível, e só aparece com 100 moedas ou mais; a carta amaldiçoada
  mostra "Amaldiçoada" no lugar da raridade.

## 61. Magias do Lótus: emblema azul sobre o branco (criador, 2026-12-26) — no jogo, visual aprovado

- **Pedido:** "set tem uma de suas magias com a cor branca no fundo, fica impossivel de saber quando tá pronta ou não e também raramente da pra ver o ícone, corrija."
- **Escolha:** "A" (flor azul, fundo branco mantido), entre A e B (fundo roxo). Nas Faixas de Linho do Anúbis também: "sim".
- **Regra:** emblema creme sobre a cor do Lótus vira azul `#2c57a0`, como a flor do bloco. Na carta que carrega, só a parte sobre o branco fica azul; a onda da carga também.
- **Flor da Batucada:** desenho a lápis de cinco pétalas, igual à do bloco, na carta e na escolha de melhoria. A página de Poderes da pausa mantém o desenho dela.
- **Código:** `_spell_ink`, `_draw_spell_emblem` e o desenho 25 de `_hudb_glyph` em `scripts/game_3d.gd`. Revisão: `docs/art-previews/carta-batucada-2026-12-26/index.html`.

## 62. Aviso de carta na pilha (criador, 2026-12-27) — opção A, Meteoros do match: no jogo, visual no jogo à espera do julgamento

- **Pedido:** "uma notificação notável de quanto o jogador recebe cartas para selecionar, a ideia é que cada protótipo seja bem diferente e bem perceptível, talvez um deles tenha a notificação diretamente no match".
- **Problema (criador):** "o jogador NÃO VÊ, ele está distraido olhando para baixo nos blocos e NÃO oolhando pra cima". O aviso nasce na pilha, nunca no topo.
- **A faixa da §60:** "Vem antes da faixa": o aviso termina virando a faixa; toque, 8 segundos e sorteio não mudam.
- **Reprovados e apagados (criador, 2026-12-27):**
  - 1ª leva (5 opções: match vira cartas grandes, onda, cartas de luz, o deus entrega, pontos viram a faixa — "absolutamente TODOS atrapalham o gameplay").
  - 2ª leva (3 opções: face das pedras do match, na areia, no fundo do poço — "refaça as opções, delete elas").
  - 3ª leva (`margem`, `paredes`, `meta` apagadas; `cometas`: "a primeira opção de cometas de match quase", "mas ainda assim, todas são imperceptíveis exceto se vc tiver prestando mt atenção").
- **Regras da 4ª leva (criador, 2026-12-27):**
  - Dura **~1,5 a 2 s** no momento da conquista (não 0,4 s) e depois fica só a faixa de 8 s lá no topo.
  - **Proibido mexer nas dunas de areia** ("eu não quero que mexa em nada nas dunas").
  - Impacto global no momento em que libera (**câmera lenta curta ~0,20 s** sem travar arraste + ondas/moldura) e **cara clara de cartas** carregadas por meteoros largos.
- **Quarta leva:** `docs/art-previews/aviso-cartas-2026-12-27/index.html` (`meteoros`, `moldura`, `crista` e `hoje`). Auditada em 120 quadros (`0 px` nas dunas, `0` quadros opacos em pedras vivas, `0` bloqueio em magias/`SUBIR`/retrato/letreiro de sequência, presença ativa de `1,37 s` a `1,77 s` e limpeza total do poço após `2,2 s`).
- **Escolha (criador, 2026-12-27):** "aprovo a opção A" = `meteoros`. Sem vídeo do jogo: "não precisa gravar nenhum video."
- **No jogo:** câmera lenta de 0,20 s a 0,15× e volta em 0,14 s; as pedras que já estão estourando mostram as três cartas até 0,66 s; dois anéis vazados, cortados acima das dunas; três
  meteoros saem a partir de 0,54 s; a faixa entra aos 0,84 s e as cartas pousam nela até 1,44 s; tudo limpo aos 2,2 s. Sobre pedra em jogo só passa brilho fino, nunca carta sólida.
- **Escolhas do agente, sem pedido do criador:** a recompensa que não nasce de um match não tem aviso, só a faixa; na fase nova a faixa já entra durante o letreiro da fase e os 8 s só contam
  depois dele; mirar, pausar ou abrir a escolha encerra a câmera lenta; com "reduzir movimento" ficam só as cartas nas pedras, sem câmera lenta nem meteoros.
- **Código:** `scripts/ui/reward_meteors.gd` e `scripts/ui/reward_ribbon.gd` (agente); `scripts/modes/reward_queue.gd` (DeepSeek); ligação em `scripts/game_3d.gd`. Teste
  `test_reward_meteors` e cena `aviso_cartas` em `tools/debug/checks/` (DeepSeek).
- **Som, escuro e voo mais rápido (criador, 2026-12-28), no jogo:** "eu acho que devia ter um som característico, prototipa com videos"; "a câmera lenta é imperceptível, talvez a tela devia
  escurecer uns 20% (exceto nos blocos quer levaram o match, só como teste, adicione nos videos". Escolha entre quatro sons: "Opção D" ("Trombeta do Faraó"); "o trajeto das cartas devia ser mais
  rápido até a faixa. de resto aprovo, não precisa mais de video, pode já implementar".
  - **Som:** `assets/audio/duat/choice_notice.wav`, -3 dB, no controle de volume das cartas; as três últimas notas caem no pouso das cartas no jogo. `python tools/audio/reward_notice_sfx.py game`.
  - **Escuro:** 20% na tela inteira, dunas incluídas, menos em todas as pedras do match; fica por baixo da faixa e das cartas. Entra em 0,06 s com a câmera lenta e sai em 0,18 s quando a primeira carta voa (0,54 s).
  - **Voo:** 0,42 s em vez de 0,74 s; a faixa entra aos 0,52 s; as cartas pousam entre 0,96 e 1,12 s; tudo limpo em 1,7 s (valem no lugar dos tempos acima).
  - **Escolhas do agente:** o valor 0,42 s; mirar apaga o escuro; com "reduzir movimento" o som toca, mas a tela não escurece.
  - Página dos protótipos: `docs/art-previews/aviso-cartas-som-2026-12-28/index.html` (com o voo antigo).

## 63. Luta de chefe: música própria, tabuleiro novo e cutscene (criador, 2026-12-28) — no jogo, com o aviso de 5 s

- **Pedido:** "implemente essas musicas temas de boss fights para os seguintes personagens mencionados"; "quando inicia uma boss fight, o tabuleiro reinicia, isso significa que deve haver uma
  cutscene pra esconder o tabuleiro sendo reiniciado, quero que prototipe isso".
- **Música, no jogo:** toca a do chefe enfrentado. `boss_ra.mp3` (Solar Falcon), `boss_anubis.mp3` (Lantern's Vigil), `boss_set.mp3` (Desert Duel) e `boss_isis.mp3` (Winged Ascendance, espera ela
  virar chefe) em `assets/audio/themes/`, sem alteração. Khepri não existe no jogo: "Guardar para depois" (`boss_khepri.mp3`, Desert Mirage, sem tocar em lugar nenhum).
  - Entra em 0,8 s no lugar da música da partida, repete sem o silêncio das pontas e devolve a música da partida quando o chefe cai. -9 dB, na altura da música calma. Controle próprio nas opções de
    som, "Música das lutas de chefe" (tempos, volume e controle: escolhas do agente).
  - Código e testes do DeepSeek: `scripts/boss_music.gd`, ligação em `scripts/game_3d.gd`, `sound_mix.gd`, `settings.gd`; `tests/test_boss_music.gd`.
- **Tabuleiro (respostas do criador), no jogo:** reinicia "Só as pedras" (pontos, cartas, moedas e carga das magias continuam). Depois da vitória no Infinito, "Continua o da luta".
- **Cutscene, 3 opções mostradas:** A "Cartazes rasgados" (chefe em cima, jogador embaixo, o papel rasga na emenda); B "A lanterna" (a noite fecha, a luz do chefe traz o tabuleiro novo; cada
  chefe teria a sua luz); C "A cheia do Nilo" (o rio leva as pedras dentro do poço, o chefe sai da água e salta para o placar). Cerca de 4 s cada, com a música do chefe desde o começo.
  Página `docs/art-previews/boss-cutscene-2026-12-28/index.html`.
- **Escolha (criador, 2026-12-28):** "opção A". Um toque pula: sim. Depois dela a luta começa com o 3-2-1. Toca também na Jornada e no dia de chefe do evento diário; lá o tabuleiro já é novo e não muda.
- **No jogo:** 4,35 s; com o toque, os cartazes ainda fecham (o tabuleiro muda atrás deles) e abrem logo em seguida. Só começa com todas as pedras paradas. Luta salva no meio volta com o tabuleiro
  dela, sem cutscene. `scripts/ui/boss_intro.gd` e `scripts/fx/boss_poster.gdshader` (agente); `_open_boss` em `game_3d.gd`, `restart_stack` em `board.gd`, `BossFight.waiting`, comando
  `bossintro`, `tests/test_boss_opening.gd` e cena `abertura_chefe` (DeepSeek).
- **Escolhas do agente:** as cores do cartaz do Set (roxo e verde-água) e o lugar de cada figura; com "reduzir movimento" os cartazes só aparecem e somem.
- **Aviso 5 s antes da luta (criador, 2026-12-28), no jogo:** "deve haver uma notificação 5 segundos antes da boss fight iniciar". Vale para o chefe a cada 10 fases e o da Máscara Mortuária;
  no diário, "Não, só no Infinito". Três opções mostradas: A "Atrás da pilha", B "O pavio", C "O desafio". Página `docs/art-previews/aviso-chefe-2026-12-28/index.html`.
  - **Escolha:** "aprovo opção C mas durante estes 5 segundos a subida das fileiras deve parar". A subida automática e o SUBIR param; o jogador continua trocando pedras.
  - **Escolhas do agente:** as ondas de blocos também esperam; o relógio para na pausa e na escolha de cartas; aos 5 s a pedra na mão é solta e a cutscene abre quando tudo parar; prêmio ganho nesses
    segundos volta na faixa depois da cutscene; o chefe sorteado fica salvo; com pedra na fileira do topo a faixa sobe um pouco para não cobri-la; com "reduzir movimento", o poço clareia de leve
    a cada batida em vez da onda.
  - `scripts/ui/boss_notice.gd`, `scripts/fx/boss_wave.gdshader`, `tools/audio/boss_notice_sfx.py` (agente); regras, `tests/test_boss_notice.gd`, comando `bossnotice` e cena `aviso_chefe` (DeepSeek).

## 64. Músicas da partida, dia e noite (criador, 2026-12-28) — no jogo, som e passagem aprovados ("aprovo")

- **Pedido:** "adicione estas músicas ambience no jogo (sem tomar lugar da antiga) para darem play"; "o jogo deve ir pra versão noite 3 segundos depois que a versão dia acaba, isso inclui com
  o jogo ficando de noite como já ocorre"; "a seleção de músicas é aleatória".
- **Respostas do criador:** Submerged Trial "pode ser ambos dia ou noite"; a antiga entra no sorteio, "Só de dia"; no céu, "Só a música manda"; depois da noite, "Amanhece, novo sorteio"; na passagem
  para a noite, "Sorteia outra noite" (não é o par fixo); depois do chefe, "Recomeça depois" (outra do mesmo horário, o céu não muda na luta).
- **Perigo:** "a musica fica .35x mais rápida", "só mais rápido, mesmo tom" (as versões mais lentas foram ouvidas e descartadas). A antiga "Acelera como as novas". A camada de tensão saiu.
- **Escolhas do agente:** a antiga toca 160 s (7 voltas); volume −9 dB, como o tema de chefe; "Músicas da partida" no lugar de "Música tensa" nas opções de som; partida continuada volta no horário
  em que foi salva; a música que acabou de tocar não é sorteada em seguida.
- **Arquivos:** `assets/audio/ambience/` (originais sem alteração e cópias `_fast` a 1,35x), `music_calm_fast.wav`. Código e testes do DeepSeek: `scripts/run_music.gd`, `tests/test_run_music.gd`, cena
  `musica_dia_noite`, comando `music` do debug.

## 65. Revisões ficam fora do GitHub (criador, 2026-12-28)

- **Pedido:** "deletar as paginas imagens e videos de revisão, eles não devem ir pro github, é só pra ir o jogo com todas features que já existem".
- `docs/art-previews/` está no `.gitignore`. As páginas, imagens, vídeos e áudios de revisão foram apagados; os caminhos citados neste arquivo e no GDD são só histórico. Os originais (Blender,
  modelos, scripts e as imagens de entrada) ficam só no computador do criador. Protótipos novos continuam nessa pasta, sem ir para o GitHub.
- **Histórico (criador, 2026-12-28):** "sim" para apagar as revisões também dos commits antigos. As quatro branches foram reescritas sem `docs/art-previews/`; os outros arquivos e os 58 commits são
  os mesmos, com números novos. Toda cópia baixada antes disso precisa ser baixada de novo; nunca enviar uma cópia antiga, que traria tudo de volta.

## 66. Quadrado de perigo e de derrota: sempre vermelho escuro rasgado (criador, 2026-12-28)

- **Decisão:** "SEMPRE vermelho escuro rasgado para todos". Vale para `perigo` e `derrota` de todo deus, os prontos e os futuros. `vantagem`, `magia` e `vitoria` seguem com a cor do personagem.
- **Hórus corrigido (criador, 2026-12-28):** `horus_perigo` e `horus_derrota` tinham fundo coral vivo e borda sem rasgo. Entre os vermelhos de Rá, Anúbis e Set, o criador escolheu o "vermelho de rá"
  (`#962f2b`). Só o fundo e a borda mudaram; a pintura é a mesma. Gerador: `tools/art/horus_red_ground.py --game --red ra`. Nenhuma arte pronta está fora da regra.
- `set_derrota` já cumpre: o fundo é vermelho rasgado (`#ca3d37`), quase todo coberto pelo corpo.

## 69. Tela de título do Set: pintura e posição das fitas (criador, 2026-12-29)

- **Pintura:** a versão limpa enviada pelo criador em 2026-12-29 (`docs/art-previews/titulo-set-2026-12-28/v2_original.png`). A limpeza por remendo da primeira versão está descartada.
- **Posição (criador: "acho que as huds inferiores poderiam ficar mais pra esquerda não cobrindo o pandeiro"; escolheu a opção "3"):** pintura 96 px de arte mais baixa (`v2_abaixada.png`),
  para o nome do deus e o botão Curiosidades não taparem a baqueta; fitas do menu encostadas à esquerda e 20% mais curtas (386 px, Jornada 438 px), com o texto do mesmo tamanho. Só no Set.
- **Logo:** no Set, a palavra EGISTONE recortada da primeira arte (`logo_title_set.png`); o nome e o título do deus continuam desenhados pelo jogo.
- **Animação (criador: "faz o pandeiro tremer as fitas"):** a cada 5,5 a 8,5 s ele bate duas vezes com a mão. A pele vibra em anéis, salta areia e o tranco chega às fitas uma depois da outra.
  Nuvens, calor do sol e areia ao vento também se movem. "Reduzir movimento" desliga as batidas. Feita com efeitos do próprio Godot, como Rá e Anúbis.
- **Versão 2 (criador: "mais tempestades de areia e correções na mão e na batida dela"):** a cada 5,5 a 8,5 s (antes 12 a 20 s) uma parede de areia entra pela direita, passa atrás e na frente dele e some;
  a mão descola da pele, cresce, deixa sombra, afunda no golpe e volta; anéis e riscos a tinta correm pela pele. A tempestade fica desligada na qualidade baixa e em "Reduzir movimento".
- **Visual aprovado pelo criador em 2026-12-29 ("eu aprovo", sobre a versão 4: tempestade nas faixas). No jogo:** `title_alive.gd`, `title_ribbons.gd`, `title_set.gdshader`, `title_drum.gdshader`, `menu.gd`; arte por `tools/art/title_alive/set_layers.py`.
  Página: `docs/art-previews/titulo-set-2026-12-28/index.html`. Testes: `test_title_alive`, `test_title_bg_by_god`, cena `titulo_set`.
- **Som da batida (criador: "pode usar a batida de tambor do kit B"):** `assets/audio/set/tambor_batida.wav`, no instante de cada golpe, pelo volume dos efeitos. "Reduzir movimento" não tem golpe nem som.
- **A tempestade nas faixas (criador: "eu queria que as faixas fossem afetadas pela tempestade de areia"; escolheu "Vento e areia" e "Só as do menu"):** Jornada, Infinito, Desafio diário e Retomar partida ondulam no vento;
  a poeira passa na frente, a areia junta na borda de cima e escorre no fim. Missões e Curiosidades não mudam. "Reduzir movimento" desliga tudo; a qualidade baixa tira só a poeira da frente (`title_drum.gdshader`, `title_storm.gdshaderinc`).
- **Recorte na tempestade (criador: "veja como ainda há erros de recorte no desenho enquanto a areia passa"):** a máscara do Set tem borda gradual na linha de tinta, e o céu original é tirado desses pixels (`set_layers.py`, `title_set.gdshader`). Aprovado pelo criador em 2026-12-29.
- **Som ambiente (criador: "Vento de deserto"; entre três, escolheu a "Opção B", "Uivo do deserto"):** `set_uivo.ogg` sempre, gemendo baixo, e `set_tempestade.ogg` só enquanto a tempestade sopra.
  Feitos por `tools/audio/set_title_ambience.py`; página das três opções: `docs/art-previews/som-ambiente-set-2026-12-29/index.html`.

## 70. Mais 15 músicas da partida (criador, 2026-12-30)

- **Pedido:** "adicione as músicas novas na pasta de downloads ao jogo, as que tem Night no nome são as com variação de noite, o resto pode tocar entre noite e dia".
- **Só de noite:** Cosmic Phantasmagoria night, Nile Underworld night.
- **De dia ou de noite:** Ancient Reed, Bamboo Grove, Cosmic Phantasmagoria, Hallucinogenic Nile, Layali El Hawa, Nile Underworld, Pharaoh's Cadence, Pharaonic Fury, Primal Rite,
  Rainforest Rites, Ritual Chamber, Sands of Strife, Tropic Trance. As antigas continuam no sorteio: 17 músicas de dia e 18 de noite.
- **Mesmas regras da §64:** originais sem alteração, cópia `_fast` a 1,35x no mesmo tom para a torre alta, 3 s de silêncio entre uma e outra, −9 dB.
- **Arquivos:** `assets/audio/ambience/`. Código e testes do DeepSeek: `scripts/run_music.gd`, `tests/test_run_music.gd`.
- **Downloads:** a pedido do criador, as músicas que já estão no jogo foram apagadas da pasta de downloads, depois de conferir que a cópia do jogo é idêntica.

## 72. Expansão do Khepri (criador, 2026-12-31) — só planejado, nada no código

- **Pedido:** "uma expansão que ao custo de 10 dolares, adiciona khepri como jogável (ainda é compravel gratuitamente com 20 mil ouros), seu pilar (10 mil ouros) e sua areia (10 mil ouro), além de
  também adicionar um desafio diário extra (exclusivo da compra) para o jogador. Você ainda pode eventualmente jogar com ele de graça nos desafios diarios quando ele for sorteado. Também adiciona 10 cartas
  novas (exclusivas da compra)". "No momento só estamos planejando".
- **Símbolos ("sim"):** 1 Escaravelho, 2 Sol, 3 Olho, 4 Ankh. Pirâmide e Lótus carregam todas.
- **Magia 1, Bloco Escaravelho (sem níveis):**
  - "só pode ser posto nas extremidades esquerdas ou direitas com seu desenho virado pra direita/esquerda substituindo o bloco selecionado".
  - Clicar "faz com que ele empurre a fileira", destruindo o bloco da ponta, "caso não de match com uma combinação na extrema esquerda/direita". **3 empurrões.**
  - "ao chegar perto da linha de perigo ele se vira para cima e não permite mais ser usado nas direitas e esquerdas".
  - No topo, "começa a se chacoalhar durante 2 segundos, estendendo o tempo máximo até o jogador perder"; vários escaravelhos somam. "fica cansado, só segura o topo uma vez".
  - Combina "só depois de cansado, aí vira coringa"; arrastar, "só depois de cansado".
- **Magia 2, Bloco de Sol (4 níveis):** desenho de "dois circulos um dentro do outro". "um círculo vermelho escaldante como um sol de verdade mesmo que pulsa que cai do céu".
  - Clique: 1,5 s de câmera lenta para o swipe; vira bola de fogo e destrói 3/4/5/6 blocos. No último nível, também explode em 3x3.
  - Sem clique em 8 s, ou ao chegar ao topo, detona sozinho em 3x3 em qualquer nível. Os 8 s aparecem "pela animação dos pulsos e da expansão".
  - Clicou e não fez o swipe: "detona ali mesmo em 3x3". A explosão pode render mais que a bola de fogo nos níveis baixos: "deixa como está".
- **Magia 3, Enxame (3 níveis = 1, 2 e 3 usos):** o enxame toma o lugar do ícone por 10 s, com a contagem no meio. Clicar nele liga a câmera lenta, e o swipe define a diagonal inteira a destruir.
  Usos que sobram no fim dos 10 s se perdem, e a magia volta sem energia. O toque num bloco foi descartado ("trás de volta o desenho").
- **Magia 4, Carapaça (4 níveis; proposta do agente, "sim, a Carapaça fica desse jeito"):** a casca fecha o topo do poço e barra 2/3/4/5 blocos negativos que caem do céu; no nível 4, cada um cai como coringa.
  Sem tempo; racha a cada batida. O Bloco de Sol atravessa. Contra chefe, anula a próxima maldição e quebra, em qualquer nível.
- **4 maldições como chefe ("aprovo"); regras no GDD §8.4:**
  1. **Khepri no tabuleiro (ideia do criador):** "se move pelo tabuleiro por cima das peças e fica empurrando os blocos infinitamente, O jogador deve clicar nele pra deixar ele atordoado e depois clicar e
     arrastar pra trás (como um estilingue) e soltar pra tirar ele do ambiente". Não lança outra maldição enquanto está ali. "Ele sempre busca desvirar os blocos que você já virou", e o jogador vira
     "blocos distantes para que faça com que ele canse". **Visual:** em vez do chibi, um besouro 3D pequeno com o lenço vermelho e os olhos amarelos, patas movidas por código; atordoado, de barriga para cima.
     Do agente, aprovado junto: troca que fechou match não tem volta; sem trocas a desfazer, empurra um bloco qualquer; cansa após umas 14 casas, descansa 3 s, atordoado 2,5 s.
  2. **Sol Faminto**, 3. **Enxame Cego** e 4. **Carapaça do Chefe:** propostas do agente.
- **As 10 cartas da compra: "diferentes, não mais fortes".** Uma primeira lista só de números caiu: "a maioria dessas não vale 10 dolares". Cada carta põe algo novo na tela. As 10 definidas:
  - **Aprovadas como propostas:** **Tempo que Volta** (Lendária: "Uma vez por partida, volte o tabuleiro 10 segundos no tempo."), **Besouro de Estimação** (Lendária: "Um besouro mora no seu tabuleiro. A cada
    20 s, ele carrega um bloco até fechar um match."), **Alma Emprestada** (Lendária: "A cada fase, receba uma magia de outro deus para usar uma vez."), **Mundo Invertido** (Amaldiçoada: "De noite, o
    tabuleiro fica de cabeça para baixo, mas você ganha +80% de pontos.").
  - **Estilingue (Rara), regra do criador:** "puxe um bloco negativo para uma direção e solte para que ele seja disparado na direção oposta, destruindo 3 blocos e se destruíndo no processo (não funciona com
    metal), efeito visual de mira encima dos blocos negativos quando o efeito estiver usável (15s de cooldown)".
  - **Chacal (Exótica; sem nome), regra do criador:** "Um jackal surge no topo do tabuleiro, realizar sequências que ele pensa (balão de pensamento com um número X) o impressiona, fazendo com que destrua todos
    blocos negativos e os transforme em múmias positivas de anúbis". Entra no lugar do Ladrão de Tumbas.
  - **Curingas no fundo (Rara; sem nome), regra do criador:** "o tabuleiro agora passa a gerar blocos curingas no fundo". Entra no lugar do Casulo. Parecida com o Arco-Íris da Feira: a diferença está em aberto.
  - **Furacão (Exótica; sem nome), do criador:** "um bloco especial com efeito de furacao surge no fundo do tabuleiro de vez em quando, match com nele destroi todos blocos acima dele em sua coluna".
  - **Cinco toques (Lendária; sem nome), do criador:** eram 3 e passou a "5 toques, ssem recarga". Pedido original: "Clicar 3 vezes em um bloco genérico faz com que ele pule na tela girando e se transforme em outro bloco especial positivo aleatório".
  - **Noite de sono (Lendária; sem nome), do criador:** "A fila dorme durante a noite, ficando parada pelos primeiros 15 segundos toda vez que fica de noite".
  - **Números (criador, 2026-12-31):** Furacão, "um a cada 10 mas tem mais chance de aparecer caso o jogador esteja passando sufoco em uma fileira muito alta, isso é mecanica escondida" (10 fileiras; a ajuda
    não vai no texto da carta nem no Codex); tem a cor de um símbolo e combina com ela. Chacal, uma vez por fase, número de 4 a 8, vai embora depois de 30 s ("ok"). Curingas no fundo, a cada "15 segundos" um
    bloco da fileira mais baixa vira coringa.
  - **Nomes sugeridos pelo agente, sem resposta:** Vir a Ser (cinco toques), Sopro de Shu (furacão), Sono do Nilo (noite), Enigma do Chacal, Raízes de Lótus (curingas).
  - **Recusadas:** Espelho do Nilo e Metamorfose ("isso atrapalha o jogo"); Punho do Colosso, Gafanhotos e Obelisco ("desaprovo todas").
  - **Guardada para um futuro deus ("guarde esta para um futuro deus"):** **Grande Bola**: "Uma bola sobe com a pilha e cresce a cada match encostado nela. Deslize para rolá-la pela fileira, esmagando tudo."
- **Desafio diário extra ("Opção A"): Desafio do Amanhecer.** Só da compra. Abre à meia-noite, 12 horas depois do comum; o deus é sorteado e as cartas da expansão aparecem mais. Recorde e sequência de dias
  separados do desafio comum.
  - **Recompensas (criador, 2027-01-01):** o ouro da partida, igual ao desafio comum, mais uma contagem de **estrelas** no lugar da sequência de dias: "na verdade é uma sequência de estrelas, ele diz quantas estrelas você conseguiu ao total com diárias dos dois tipos".
  - **9 conquistas novas** pelo total de estrelas dos dois desafios: 10, 20, 30, 40, 50, 100, 150, 200 e 300. Pagam ouro, 100 a mais por conquista (100, 200, ... 900). A série Relógio Estelar fica ("deixa a antiga"). Nome da série (criador): **Colheita de Estrelas**.
- **Moedas de modificador (pedido do criador, 2027-01-01; nada no código):** item consumível novo no Altar, "as moedas de troca de poderes"; também se compram direto na aba do desafio diário, sem limite de compra. O efeito delas fica até o fim do dia.
  - **1.000 de ouro:** troca um modificador selecionado por outro aleatório.
  - **5.000 de ouro:** troca um modificador por qualquer um que o jogador escolher.
  - **2.000 de ouro:** adiciona um modificador novo, "tendo até um limite de 5 por diário".
  - **Respostas (criador, 2027-01-01):** valem nos dois desafios; as combinações proibidas de modificadores não saem no sorteio nem aparecem para escolher; nomes pela função: **Moeda da Troca** (1.000), **Moeda da Escolha** (5.000) e **Moeda do Acréscimo** (2.000). "todas moedas tem suas cores próprias, você poderá prototipar isso".
  - **Desenho escolhido (criador, 2027-01-01): opção C, Pedras em ouro** (`docs/art-previews/khepri-moedas-2027-01-01/`).
  - **Sem a expansão (criador, 2027-01-01):** "como é um sistema novo específico da expansão, ficam com um cadeado encima que ao clicar mostra um tooltip que pede pra comprar a expansão". O tooltip diz "Compre a Expansão do Khepri para usar as moedas." e tem um botão que leva à compra; os preços em ouro ficam, apagados, e tocar neles mostra o mesmo tooltip. Vale no Altar e no desafio diário. Ajuste do criador no mesmo dia: "deixe escurecido as moedas embaixo, com mais destaque aos cadeados" (moeda bem escura, cadeado maior e mais claro; aguarda o julgamento dele). No desafio diário os preços "+1" **não aparecem** com as moedas bloqueadas (criador: "isso não precisa aparecer com eles bloqueados"); só aparecem para quem tem a expansão.
  - **Lugar das moedas bloqueadas no desafio (criador, 2027-01-01):** "quanto estão bloqueadas, ocupam muito espaço da tela e podem assustar os jogadores que irão jogar o desafio diario, tem uma solução melhor?". Três opções filmadas; **escolhida (criador, 2027-01-01): "opção C"**, um botão só ao lado do Jogar, com as três moedas e um cadeado pequeno; o toque abre um aviso com as três explicadas. O tooltip passa a dizer o que a moeda faz, com o "Comprar expansão" intacto embaixo.
  - **Presente da compra (criador, 2027-01-01):** "quando comprar a expansão, ganha 1 unidade das 3 moedas gratuitamente de imediato além de 1000 gold". **No código:** `Save.grant_expansion()` (uma vez por perfil), com `Save.expansion` e `Save.modifier_coins` no salvamento. Falta a compra que a chama; gastar as moedas também não existe ainda.
- **17 modificadores novos da expansão (criador, 2027-01-01; nada no código):** pedido: "vamos criar 10 novos modificadores para a expansão, 5 positivos, 2 negativos, 3 que melhoram uma coisa e pioram outra"; depois, "adiciona mais 4 positivos". Nomes sugeridos pelo agente, sem veto. (c) = regra ditada ou mudada pelo criador; as outras são propostas do agente em que ele não mexeu.
  - **Positivos (10):**
    - **Raio do Deserto:** Cada sequência de 5 derruba um raio que destrói a coluna mais alta.
    - **Semente de Lótus (c):** Match de 4 ou mais transforma um bloco aleatório em curinga.
    - **Hora Dourada (c):** Nos primeiros 10 s de cada fase, os blocos normais viram moedas. O rendimento precisa de simulação.
    - **Oferenda:** Match de 5 ou mais enche uma magia na hora.
    - **Tributo (c):** A cada 10 fases, ganhe uma moeda aleatória: Troca, Escolha ou Acréscimo.
    - **Mão Invisível (c):** Cada match feito pelo jogador ("sem influencia das mumias ou efeitos") faz outro bloco andar sozinho até um match, "mesmo sistema das mumias".
    - **Purificação (c):** Cada magia usada detona um bloco negativo aleatório.
    - **Cruz de Ankh:** Match em L, T ou cruz explode os blocos em volta.
    - **Magia Generosa (c):** A primeira magia usada em cada fase não descarrega. Na luta de sábado, uma vez na luta inteira.
    - **Último Fôlego (c):** Uma vez por fase, quando a pilha chega ao topo, a fileira do topo é destruída. Na luta de sábado, uma vez na luta inteira.
  - **Negativos (3):**
    - **Destino Cego (c):** As cartas são sorteadas, o jogador não escolhe: relíquias de cada fase e melhorias de magia ("ambos"). A pausa (Poderes) já lista as relíquias da partida.
    - **Névoa do Nilo (c):** Ao anoitecer, uma névoa cobre uma fileira por 5 s, "sem counterplay"; ainda dá para fazer matches nela.
    - **Símbolo Maldito:** A cada 20 s, um símbolo fica maldito: match com ele sobe a pilha.
  - **Melhoram uma coisa e pioram outra (4):**
    - **Três Faces (c):** Ao anoitecer, todos os blocos viram cópias de 3 blocos sorteados ("pode causar matches sem querer").
    - **Pacto de Apófis (c no segundo extra):** Pontos em dobro e 1 s a mais antes da derrota, mas a linha de perigo fica 2 fileiras mais baixa.
    - **Magia Faminta:** Magias carregam 2 vezes mais rápido, mas cada uma usada sobe a pilha.
    - **Um a Menos (c nos 30%):** Um símbolo a menos no tabuleiro, mas a pilha sobe 30% mais rápido.
  - **Anoitecer (criador):** "todos modificadores com relação com anoitecer mudam o timer pra 3 minutos, a musica termina com um fade out (sem terminar de verdade) e inicia a musica da noite".
  - **Pendente:** duração da noite com esses modificadores; músicas de dia com menos de 3 minutos; Névoa e Três Faces na luta de sábado; em quais desafios os 17 saem; pares proibidos (propostos, sem resposta: Um a Menos com Pilha Parada, Símbolo Maldito com Cheia do Nilo).
- **Ouro com dinheiro real no Altar (pedido do criador, 2027-01-01; nada no código):** "permita que no altar o jogador possa comprar ouro com dinheiro real, com bônus de 500 ouros para cada 10 dolares gastos (10 reais aqui no brasil, localizado), 1 dolar equivale a 100 ouro".
- **Estrela de Nut (pedido do criador, 2027-01-01; nada no código):** estrela nova, roxa, ganha ao chegar na fase 20, "onde ocorre uma boss fight contra um personagem aleatório mas ele ativa duas magias a cada 12 segundos ao invés de uma só".
  - **Respostas (criador, 2027-01-01):** vale nos dois desafios; vem ao **vencer** o chefe da fase 20, não ao chegar nela. As duas maldições a cada 12 s valem só nessa luta dos desafios; no Infinito o chefe da fase 20 não muda.
  - **Sábado, no desafio comum:** "ao vencer o do dia, surge a versão da estrela de nut dele para derrotar logo após".
  - Soma 1 na Colheita de Estrelas e tem **11 conquistas próprias, Filhas de Nut:** 1, 3, 6, 9, 15, 30, 50, 75, 100, 150 e 200 estrelas roxas. Pagam 500 a mais por conquista (500, 1.000, ... 5.500).
- **Protótipos (criador, 2026-12-31):** "comece os trabalhos, eu não quero acordar sem todos protótipos de opções prontos".
  - **Página:** `docs/art-previews/khepri-expansao-2026-12-31/index.html`, com 21 itens e 3 opções cada (4 magias, 4 maldições, 10 cartas, pilar, areia e Desafio do Amanhecer), em vídeo e imagens.
    Julgados em 2026-12-31 (vereditos abaixo); nada entrou no jogo. Os sons dos vídeos são emprestados do jogo, só para marcar a hora de cada coisa.
- **Vereditos do criador sobre os protótipos (2026-12-31); valem sobre as regras de cima.** Escolhas de visual; nada entrou no jogo, e as correções ainda não foram filmadas:
  - **Bloco Escaravelho:** "Opção B mas o bloco não se move, ele sempre fica na extrema esquerda ou direita exceto se o jogador trocar o lugar dele". O empurrão move só os outros blocos da fileira.
  - **Bloco de Sol:** "desaprovo todos, a ideia é que seja um design simples, está mt detalhado e a forma como a bola de fogo se dispara é mt mal feita".
  - **Enxame:** opção C "com correções notáveis": o rastro roxo "devia ficar embaixo servindo como sombra não só do número como também das criaturas", e "provavelmente" são "criaturas demais" (o filme usou 64).
  - **Carapaça:** "Aprovo opção B" (placas de joia).
  - **Maldição 1, Khepri no tabuleiro:** opção A, "mas o efeito visual de estilingue seria um smear e não cordas".
  - **Maldição 2, Sol Faminto:** opção A, "quase que o que almejo com a ideia do visual do sol vermelho", mas "os efeitos visuais não encaixam com o visual do jogo no geral, principalmente os shaders".
  - **Maldição 3, Enxame Cego:** opção A "com o visual aprovado da magia equivalente" (Enxame C corrigido). **Regra mudada:** "vc precisa clicar nos bichos pra eles sairem pra vc conseguir mover o bloco, eles ainda atrapalham a visão". Antes o bloco coberto podia ser movido.
  - **Maldição 4, Carapaça do Chefe:** opção A.
  - **Tempo que Volta:** opção A, com "um ícone acima dos desenhos que é onde ficaria o icone da "magia" que seria esta carta".
  - **Besouro de Estimação:** "as 3 opções são incriveis e eu quero escolher a B". Ele fica numa região própria, "tipo embaixo da scroll de subir ou abaixo do último desenho de magia".
    Carrega só do topo de uma coluna para o topo de outra ("pode mas reduz o cooldown dele pra 8 segundos e remove a parte da carta nova"): **recarga de 8 s**, e a carta que reduzia a recarga **não existe mais**.
  - **Alma Emprestada:** opção C, acima ou abaixo das magias se o espaço estiver limpo; "caso tenha 2 ou mais ocupando aqueles espaços, ele vai pra direita abaixo do scroll de subir".
  - **Cinco toques:** opção B. **Noite de sono:** opção A.
  - **Chacal:** opção A, "mas ele fica virado pra esquerda acima das magias, alem de ser 40% menor. sem cobrir o tabuleiro".
  - **Furacão:** opção B "mas efeito visual de furacao giratorio de C, mas com 50% menos opacidade e exagero".
  - **Estilingue:** opção C (quatro setas) "MAS sem explosão, só destruição de blocos, não quero que atrapalhe a visão".
  - **Ícone de recarga (regra para todo efeito com recarga):** ícone "na região inferior direita abaixo do subir pra indicar o tempo de recarga e a prontidão do efeito"; "deve ser prototipado uma forma que
    apareçam sem que deixa a tela convoluted. Talvez uma opção de ícones abaixo da arte do personagem também".
  - **Curingas no fundo:** "desaprovo todos, precisa de uma abordagem melhor".
  - **Mundo Invertido:** opção C (os símbolos viram junto com a paisagem).
  - **Pilar e areia: REPROVADOS, os seis** ("q pilares são esses? Que areias lixos são essas?"; "tão mal posicionadas, mal planejadas, mal feitas"). Causa: foram desenhados sem ler o §27. O pilar repetiu a mesma coluna dos dois
    lados, com enfeites cortados pelas cartas, pelo trilho e pela placa SUBIR; a areia era a do deserto recolorida, com besouros de brinquedo, e não uma base própria como as seis do §26. Refazer do zero pelos §26 e §27.
  - **Desafio do Amanhecer:** "Opção A, dois cartazes".
  - **Respostas do criador (2026-12-31, depois dos vereditos):**
    - Bloco de Sol: o Sol Faminto A, "só que vermelho, como o ícone que fica encima do rá na arte dele".
    - Enxame Cego: bloco coberto **não** combina. Tempo que Volta: os pontos ganhos nesses 10 s **não** voltam.
    - Chacal: "no lado esquerdo", olhando para o tabuleiro. Carta Estilingue: as cordas ficam (não viram smear).
    - Curingas no fundo: "dois a cada 15 segundos apartir de agora, o visual é problema também".
    - Lugar do ícone do Tempo, do Chacal e da Alma quando houver mais de um: "é pra vc prototipar ideias".
    - Trabalho: "não faça tudo ao mesmo tempo, vamos por fasees", com os sons das magias e maldições do Khepri junto. Blender liberado.
  - **Fase 1 (2026-12-31), aprovada pelo criador:** `docs/art-previews/khepri-fase1-2026-12-31/index.html`. Enxame com sombra única e 26 ou 14 insetos (a escolher), Carapaça B com sons, Khepri no
    tabuleiro com smear no lugar das cordas. 28 sons próprios (gravações CC0 mais síntese; gerador e fontes em `gerador/`). Nada entrou no jogo.
    - **Criador:** "com smear eu digo esticar o modelo do boneco, squash stretch, aprovo os sons". Os 28 sons estão aprovados. No Khepri, o borrão pintado saiu: o próprio modelo estica
      com o dedo, estica mais ao soltar, achata e volta (gaiola de deformação em `fbesouro.py`).
    - **Criador, depois do vídeo novo:** "tudo aprovado". Vale para Enxame, Carapaça e Khepri no tabuleiro. **Enxame: 20 insetos** (resposta do criador: "20").
    - **Marcador de usos do Enxame, a refazer (criador):** "não gosto desse visual, adicione 1 /2 /3 insetos pra indicar a quantidade de vezes que pode usar (sem remover o numero) e refaça esse visual"
      (a bolha roxa com o número, que fica no lugar do ícone quando o enxame sai). **Escolha do criador: "opção A papel da magia, só centraliza melhor, não precisa mais de video"** (B insetos de verdade e C guias dourados ficaram de fora). Página: `docs/art-previews/khepri-marcador-coringa-2026-12-31/index.html`.
  - **Bloco Escaravelho:** o jogador pode arrastá-lo desde o começo ("pode"). Isso substitui o "só depois de cansado" para arrastar; combinar continua só depois de cansado.
  - **Bloco coringa, desenho novo (criador, 2026-12-31):** "faça uma mudança no design do bloco coringa pra ter todas as cores de blocos ao mesmo tempo pra ser menos confuso". Hoje ele é a pedra de um símbolo
    qualquer com o desenho brilhando em arco-íris (`wild` em `stone_common.gdshaderinc`). Três opções filmadas na mesma página (`docs/art-previews/khepri-marcador-coringa-2026-12-31/index.html`), **escolha do criador: C, "seis simbolos"** (A fatias e B mosaico ficaram de fora). Nada mudou no jogo.
  - **Fase 2 (2026-12-31):** `docs/art-previews/khepri-fase2-2026-12-31/index.html`. Bloco Escaravelho B com o bloco parado (o braço joga o sol contra a fileira; só os outros
    blocos andam), arrastado pelo jogador, no topo e virando o coringa de seis símbolos; Bloco de Sol chapado em vermelho, disparo refeito, explosão em anel sem fumaça; marcador do Enxame centralizado.
    24 sons próprios (`gerador/sons.py`, fontes em `gerador/fontes.txt`). Nada entrou no jogo.
    - **Criador: "está tudo menos o sol aprovado, o sol precisa ser um círculo vermelho flat, sem efeitos ao redor, no máximo dentro".** Aprovados: Bloco Escaravelho, seus sons e o marcador do Enxame.
      Bloco de Sol a refazer: só o círculo vermelho chapado, sem chamas, aro, contorno, sombra, faíscas nem tingimento dos vizinhos.
    - **Disparo do sol (criador, depois do vídeo do círculo chapado):** "podia deixar um rastro de fogo flat vermelho que se dissipa com opacidade". Vale para o disparo; parado, o sol segue sem nada em volta.
    - **Disparo como tiro (criador):** "eu queria que o disparo fosse mais como um de tiro". Escolheu **coice e clarão** (clarão vermelho chapado na saída e tranco para trás) e **som de tiro** (estampido seco no lugar do som de fogo). Velocidade e forma de bala não foram escolhidas: ficam como estavam. **Vídeo aprovado pelo criador em 2026-12-31 ("aprovado, pode ir pra próxima fase"): a fase 2 está fechada.**
  - **Fase 3 (2026-12-31), aprovada pelo criador ("aprovo todos"; vídeos e sons):** `docs/art-previews/khepri-fase3-2026-12-31/index.html`. As três maldições que faltavam, com 20 sons próprios (`gerador/sons.py`, só gravações CC0 já usadas). Nada entrou no jogo.
    - **Sol Faminto:** opção A no estilo chapado do Bloco de Sol aprovado (proposta do agente): disco preto, aro roxo fino, círculo roxo por dentro que marca os 6 s. Gotas chapadas saem das quatro magias e o sol se fecha num anel fino.
    - **Enxame Cego:** visual aprovado do Enxame (20 insetos, sombra única que cobre símbolo e cor). O filme mostra a regra do criador: bloco coberto não se move nem combina até o toque.
    - **Carapaça do Chefe:** o mesmo filme da opção A, só com sons novos.
  - **Escaravelho fora da ponta (criador, 2026-12-31):** "Empurra mesmo assim": clicado fora da ponta, empurra os blocos à frente dele, do lugar onde estiver.
  - **Fase 4 (escolha do criador):** cartas com recarga (Tempo que Volta, Besouro de Estimação, Alma Emprestada, Chacal, Estilingue), com sons, mais as ideias de onde ficam os ícones de recarga.
    - **Lugar dos ícones (criador, 2027-01-01): opção A, "cada um no seu canto"** (`docs/art-previews/khepri-icones-recarga-2026-12-31/index.html`): Tempo que Volta acima das magias; Alma Emprestada abaixo delas; Estilingue e Besouro,
      pequenos, abaixo do SUBIR. Quando o Chacal aparece acima das magias, o Tempo passa para baixo do SUBIR e volta depois. Cinza = recarregando, enche de baixo para cima; cheio, pula uma vez. Ícone em cima dos blocos do topo da torre é
      "inaceitável". As outras ideias (sob o retrato, ao lado dele, dentro do friso e pilar da direita) foram descartadas e apagadas.
    - **Filmes das cinco cartas (2027-01-01), aprovados pelo criador com duas mudanças:** `docs/art-previews/khepri-fase4-2027-01-01/index.html`, com as correções dos vereditos, os ícones nos lugares da opção A e 37 sons próprios
      (gravações CC0 mais síntese; gerador e fontes em `gerador/`). Nada entrou no jogo.
      - **Besouro de Estimação:** "o tempo que o besouro leva até levar o bloco no respectivo lugar é meio distrativo, ele poderia ser 60% mais rápido".
      - **Alma Emprestada:** quando o jarro está prestes a sair, o jogo pausa por uns 3 segundos e o chacal da tampa mostra, num balão de pensamento com letras tremidas, o que a magia do aliado faz; depois o jarro vai embora e o jogo continua.
      - As duas versões novas foram aprovadas pelo criador em 2027-01-01 ("perfeito"). **Fase 4 concluída;** o balão usa só a primeira frase da descrição da magia e tem sons próprios ao abrir e fechar.
- **Dito pelo agente e ainda sem resposta (confirmar antes de fazer):** "linha de perigo" = as 3 fileiras de cima; se a torre baixar, o escaravelho volta a empurrar com o que restava, mesmo cansado; no
  Enxame, o bloco onde o dedo começa escolhe a diagonal, swipe torto vai para a mais próxima, a diagonal acende antes de soltar e os 10 s param na câmera lenta; o desenho da carapaça é um arco com um risco no meio.
- **Em aberto (perguntar):**
  - Das cartas, os nomes e quanto a chance do furacão aumenta com a torre alta.
  - Nomes finais, efeitos, sons e o restante da checklist do GDD §6.3. O tema de chefe `boss_khepri.mp3` já está no projeto.

## 73. Toques na pedra e na múmia: Mosaico Radial, chamas azuis e impacto do cinzel (criador, 2026-12-30/31) — no jogo, aprovado ("aprovo, coloque no jogo e commita")

- **Escolha:** entre as 3 opções em `docs/art-previews/toques-pedra-mumia-2026-12-29/index.html` (A Cunha de Pedreira, B Lascamento de Borda, C Mosaico Radial), o criador escolheu a **Opção C** ("Mosaico Radial" + "Percussão de Rocha e Tambor Oco" + micro-tremor radial crescente).
- **Decisões do criador:**
  - **Múmia azul (`mummy_fire`):** mesmos toques e sons da vermelha, mas no último toque **se desintegra em chamas azuis 3D** (`mummy_blue_break.wav`).
  - **Tremor e vibração:** tremor de tela passa ao tremor radial crescente da Opção C (mais tranco em 2 tempos na quebra), ajustado para **"Leve"** (~25% do protótipo inicial, sem empilhar toques rápidos: ~0,4 px no 1º toque → ~2,2 px perto da quebra → ~4,5 px na quebra final); **vibração do celular desligada por padrão** (`settings.gd`: `"haptics": false`, mantendo a opção nos Ajustes).
  - **Combinação ao lado:** rachadura da pedra (`b.crack_t`) e limpeza da múmia **permanecem iguais** (visual e som).
  - **Impacto do cinzel:** mesmo efeito visual (corte cruzado dourado/obsidiana + estilhaços) e som (`chisel_hit_0..3.wav`) para Cinzel do Pedreiro e Cinzel de Obsidiana, disparado em pedra, múmia vermelha, múmia azul e selo sempre que o número de toques for reduzido.
- **Visual e som (agente):** `assets/art/stones/rock_radial.glb` e `assets/art/stones/mummy_radial.glb` (`tools/art/export_radial_stones.py`), `prototypes/egistone/radial_fracture.gdshaderinc`, `stone_common.gdshaderinc` (0 novos instance uniforms: reusa `wrap_anim = -4.0`, `wrap_white` e `sand_wear`), `ink_outline.gdshader`, `scripts/fx/tap_fracture_fx.gd`, ligação mínima em `scripts/game_3d.gd` e 23 WAVs sintetizados em `assets/audio/duat/` (`tools/audio/toques_pedra_mumia_game_sfx.py`).
- **Regras, som e testes (DeepSeek Flash):** `scripts/settings.gd` (`"haptics": false`), `scripts/board.gd` (`chisel_active_for`), `scripts/sound_mix.gd` (mapeados para `"shatter"`), `tests/test_tap_fracture.gd` (75 asserções) e `tools/debug/checks/toques_pedra_mumia.txt`.
- **Desempenho (`perf 3`, 12 pedras/múmias na tela):**
  - Antes (intacto): 180 quadros, média 16.7 ms, 95% até 16.7, 99% até 16.8, pior 16.8; 0 acima de 20 ms, 0 acima de 33 ms; até 349 desenhos e 137602 triângulos; vídeo 313 MB.
  - Depois (intacto): 180 quadros, média 16.7 ms, 95% até 17.1, 99% até 17.2, pior 17.9; 0 acima de 20 ms, 0 acima de 33 ms; até 349 desenhos e 137602 triângulos; vídeo 313 MB.
  - Depois (6 blocos rachados + FX ativos): 180 quadros, média 16.7 ms, 95% até 17.1, 99% até 17.2, pior 17.2; 0 acima de 20 ms, 0 acima de 33 ms; até 350 desenhos e 172650 triângulos; vídeo 313 MB.
- **Verificação:** 12 suítes de teste passando (`test_board`, `test_board_input`, `test_mummy`, `test_seal_block`, `test_tap_fracture`, `test_sound_mix`, `test_seal_audio`, `test_mummy_audio`, `test_relics_new`, `test_shop_effects`, `test_pause`, `test_pause_text`) e cenas `cinzel_pedreiro` e `toques_pedra_mumia`. Página de revisão no jogo: `docs/art-previews/toques-pedra-mumia-2026-12-29/ingame.html` (`ingame.mp4`, `ingame_01..05.png`). Aguardando julgamento do criador (sem commit).

## 74. Missões iniciais "Primeiros passos" (criador, 2026-12-31) — no jogo, visual aguardando julgamento

- **Pedido:** "10 quests iniciais para jogadores novos de conclusão única, cada uma da 1000 Gold, sigo todas suas recomendações, mas n devem ser tão fáceis, em 3 horas de jogo já deve
  ser possível ter concluído metade".
- **Mudou no mesmo dia:** as dez de hoje e a faixa própria estão na §75.
- **As dez:** sequência ×6; Desafio de Rá; fase 6 no Infinito; 1.000 matches; 20 múmias (as cinco das primeiras 3 horas); Desafio de Anúbis; chain ×5; 20 desenhos perfeitos; 6 estrelas no
  Desafio Diário; um chefe vencido no Infinito.
- **Metas:** matches, múmias e desenhos vêm do perfil do criador (13 h 27 de jogo: 8.427 matches, 165 múmias, 63 perfeitos), supondo que um novato renda 70% desse ritmo. As outras são estimativa,
  ainda sem medida com jogador novo.
- **Regras:** todas abertas desde o início, sem prazo; o progresso sai dos números do perfil, então o que já foi feito conta; só o recebimento é gravado (`Save.missions.first`), pago uma vez.
- **Visual:** página própria no quadro de Missões, trocada por duas placas ("Primeiros passos" e "Dia e semana") com a conta do que há a receber. Abre onde há prêmio esperando; sem prêmio, na última
  página vista. As placas somem depois da décima recebida.
- **Quem fez:** regras, salvamento, debug e testes, DeepSeek Flash; tela, textos, vídeo e página, Claude.
- **Arquivos:** `scripts/modes/missions.gd`, `scripts/save.gd`, `scripts/ui/missions_board.gd`. Debug: `missions fill first`, `missions claim first N`. Teste `test_missions_first`, cena
  `missoes_iniciais`. Página: `docs/art-previews/missoes-iniciais-2026-12-31/index.html`.

## 75. Campanha "em breve", Anúbis e Set compráveis, missões iniciais mais leves com faixa própria (criador, 2026-12-31)

- **Pedido:** "algumas tão dificeis demais"; "to pensando em deixar a campanha como um EM BREVE, com o modo infinito e os diarios sendo os principais agora"; "Set por 5 mil ouros, Anubis por
  1000"; "elas são diferentes das missões normais então tem uma faixa própria de outra cor na tela de titulo".
- **Título:** Infinito é a faixa principal, Diário em seguida, e a Jornada por último, apagada, com "Em breve".
- **Cor das missões iniciais:** "faixa azul e layout azul das 10 missões": faixa, tecido da passagem e quadro inteiro em lápis-lazúli, de dia e de noite (`day_blue` e `night_blue` em
  `tools/art/missions_board.py`). As missões do dia e da semana seguem verdes.
- **Deuses:** Anúbis 1.000 e Set 5.000 de ouro, na tela Deuses; a fase 3 e o Desafio de Rá não abrem mais ninguém. Quem já tinha os dois fica com eles, "o mesmo para quando a campanha vir e mudar
  a lógica de desbloqueio dos dois que vão ser da campanha". Vale no lugar da regra da §6.1 de antes ("Libera o Set").
- **As dez missões:** sequência ×6; libere Anúbis; fase 6 no Infinito; 1.000 matches; 20 múmias; chain ×4; 12 desenhos perfeitos; 3 estrelas no Desafio Diário; 800 magias; 50 múmias.
- **Conquistas da Jornada (24):** escondidas até a campanha voltar; a que já foi ganha continua. A missão semanal da Jornada dá lugar a outra. Uma fase suspensa fica guardada no disco.
- **Para reabrir a campanha:** `Data.JOURNEY_OPEN`.
- **Quem fez:** regras, salvamento (versão 4), debug e testes, DeepSeek Flash; telas, textos, vídeo e página, Claude.
- **Testes:** `test_gods_price`, `test_missions_first`, `test_missions_menu`; cena `deuses_compraveis`; comando `gods unlock|lock`. Página: `docs/art-previews/campanha-em-breve-2026-12-31/index.html`.
