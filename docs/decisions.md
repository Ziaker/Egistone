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
| Rocha de Apep | `scale` | `#8a8a86` (cinza) | 12 (pedra rachada) | `apep` (sand × cinza 0.6,0.58,0.56) | `BANNER_APEP_ATTACK` — "STONES FALLING!" / "PEDRAS CAINDO!" |
| **Bloco de areia** | `sand` | **`#be8226` no card (amarelo queimado fosco; bloco/badge `#c48e2b`)** | **16 (duna + grãos caindo)** | **`sandwave` (sand × 1.0,0.72,0.26)** | **`BANNER_SAND_ATTACK` — "SAND FALLING!" / "AREIA CAINDO!"** |
| **Bloco de selo** | `seal` | **`#8a8a86` (pedra cinza — escolha C, 2026-12-20)** | **17 (lacre de argila — escolha A)** | **`sealwave` (pedra cinza × 0.56,0.55,0.53)** | **`BANNER_SEAL_ATTACK` — "SEALS FALLING!" / "SELOS CAINDO!"** |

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
   - Pendências: cor/ícone/anúncio, visual do filtro de tinta, onda, partículas, testes.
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
- **Pedras de Apep (fase ≥ 5):** `APEP_FIRST_LEVEL = 5` (run livre só por fase; jornada continua só nos estágios com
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
- **Ascensão:** **planejada, não implementada** no run 3D (campos de save e 12 conquistas continuam).
- **Fases:** as fases **continuam além da 8** no GDD (conquistas até 32 e curvas de onda até 20+); o código hoje
  para na fase 8 — pendência registrada no GDD §13.
- **Jornada:** o correto é **só Ra + Anúbis + Duat** (9 estágios: 4 + 4 + 1 final); por ordem do criador isso
  ficou **só registrado no GDD** por enquanto — o código ainda roda o mapa legado de 33 estágios (8 regiões + Duat).
- **Feira do Nilo:** loja oficial do Infinito (11 cartas, `shop_coins`, reroll 40); entrada no menu a definir.
- **Tutorial, Codex e estatísticas/histórico:** continuam como **planejados** (não implementados).
- **Anúncios recompensados:** os 3 (continuar 1×, reroll extra, dobrar ouro) ficam como planejados; hoje só
  "continuar 1×" está ligado (anúncio simulado em `scripts/ads.gd`).
- **Onda de múmia:** mantém o atalho de tempo (fase ≥ 2 ou tempo > 20 s) — única onda com atalho.
- **Rocha de Apep:** mantém os dois comportamentos (10 toques / 6 com Cinzel de Obsidiana quebram e removem;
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
- **Planejado (só docs, sem arquivos/código):** Isis (`theme_isis.mp3`, 120 BPM), Set (`theme_set.mp3`, 115 BPM)
  e Sobek (`theme_sobek.mp3`, 82 BPM) quando forem jogáveis; basta copiar o MP3 e adicionar em `THEMES`.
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
