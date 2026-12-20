# Decisões de criação de blocos (Egistone)

> Regra do criador (2026-12-19): **toda entrega de bloco novo precisa ter ícone e anúncio na cor do bloco.**
> Este arquivo é a referência obrigatória para qualquer bloco novo (negativo ou especial). Ler antes de começar.

## 1. Checklist obrigatório de entrega de bloco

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
   `assets/ui/hud_b/<id>_paper.png`, `<id>_shadow.png`, `<id>_halo_0..2.png`, card em `_hudb_node` com
   `_threat_tag(ci, "<id>", count, COR, glyph_id, urgente, frac, recoil)`, recuo em `_threat_recoil_step` e
   `queue_redraw()` no `_process`.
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

| Bloco | `sp` | Card do HUD (cor) | Glifo (`_hudb_glyph`) | Banner (`kind`) | Texto do banner |
|---|---|---|---|---|---|
| Múmia vermelha | `mummy` | `#a9433a` (vermelho) | 11 (múmia enrolada) | `mummy` (carnelian) | `BANNER_RED_MUMMY_ATTACK` — "RED MUMMIES!" / "MÚMIAS VERMELHAS!" |
| Rocha de Apep | `scale` | `#8a8a86` (cinza) | 12 (pedra rachada) | `apep` (sand × cinza 0.6,0.58,0.56) | `BANNER_APEP_ATTACK` — "STONES FALLING!" / "PEDRAS CAINDO!" |
| **Bloco de areia** | `sand` | **`#c48e2b` (amarelo queimado)** | **16 (duna + grãos caindo)** | **`sandwave` (sand × 1.0,0.72,0.26)** | **`BANNER_SAND_ATTACK` — "SAND FALLING!" / "AREIA CAINDO!"** |

Texturas do card de areia: `sand_paper.png`, `sand_shadow.png`, `sand_halo_0..2.png` em `assets/ui/hud_b/`
(copiadas do conjunto `apep_*`; o tom vem do `col` passado ao `_hudb_paper`). Posições: areia `(482,126) -4.5°`,
apep `(560,122) -3°`, múmia `(638,128) 4°` (68×68).

## 3. Bloco de areia — decisões do criador (2026-12-19)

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
- **Regras:** não combina (nunca entra em match; quebra linhas); **é arrastável/trocável pelo jogador**; **não se move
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

Texto do criador (guardar; cada um terá sua própria entrega seguindo o checklist):

1. **Bloco de areia** — *em implementação/entregue*: ver §3.
2. **Bloco de selo** — *visual escolhido: opção C "Bulla de Argila", aguardando aprovação visual*: "Este bloco pode ser
   destruido tocando 6 vezes, ele proíbe o jogador de realizar qualquer magia, além de ter um efeito visual encima dos
   icones de magias que indica que estão seladas." Correções do criador: "é um bloco universal que não compartilha
   figura ou cor" (bloco de pedra cinza neutro, sem glifo); "opção C, mas o bloco deve se rachar"; e "É PRA SER
   PERCEPTÍVEL O BLOCO SE RACHANDO" (regra de perceptibilidade acima). Aplicado no protótipo: o bloco de pedra é
   construído em **3 peças grandes e irregulares** (topo, baixo-esquerda, baixo-direita) com rachaduras reais
   atravessando o bloco; a cada toque as peças se afastam e inclinam (3 toques = fendas abertas; 5 toques = fendas
   largas + lasca no chão); no 6º toque as peças e a argila se partem e caem. Protótipos:
   `tools/art/seal_block_blender.py`, `docs/art-previews/bloco-selo-3-opcoes-2026-12-19/index.html`.
   - Pendências: aprovação visual; cor do card/banner + ícone do HUD + texto do banner (amarelo? cinza/pedra?);
     onda própria (como entra no tabuleiro); efeito de selo sobre os ícones das magias; regras (6 toques, trava de
     magias, universal = não combina, não arrasta; magias?); partículas; testes.
3. **Bloco de tinta** — "Este bloco pinta todos os outros blocos adjacentes (horizontal vertical e diagonal) ao seu
   redor, trocando seus tipos, ele também pode transformar blocos especiais em blocos normais, mas n cria blocos
   especiais a cada 5 segundos. Este bloco é do tipo universal, podendo ser match com qualquer outros."
   - Pendências: cor/ícone/anúncio, visual do filtro de tinta, onda, partículas, testes.
4. **Bloco camaleão** — "Ao realizar um match com este bloco, ele se transforma em outro. isso pode ocorrer mais duas
   vezes antes de se destruir por completo. ELe pode ter qualquer cor, e tem um filtro de escamas animado. além de que
   clicar nele faz com que ele se transforme em outro bloco de outro tipo não-especial."
   - Pendências: cor/ícone/anúncio, visual do filtro de escamas animado, onda, partículas, testes.

## 5. Como testar/entregar (comandos)

- Testes headless: `Godot_v4.7.2-stable_win64.exe --headless --path . -s res://tests/test_sand_block.gd -- --fresh`
- Probe visual: `Godot_v4.7.2-stable_win64.exe --path . --resolution 720x1280 -s res://tests/probe3d.gd -- --out captures/<nome> --scenario <cenario>`
- Vídeo: `Godot_v4.7.2-stable_win64.exe --path . --write-movie captures/<nome>_video/f.png --fixed-fps 30 -s res://tests/probe3d.gd -- --out captures/<nome> --scenario <cenario>`
  (para sair 720×1280 de verdade, trocar temporariamente `window/size/window_width_override`/`height_override` do
  `project.godot` para 720/1280 e restaurar byte a byte depois — `git diff project.godot` vazio).
- Montar `docs/art-previews/<nome>-<data>/index.html` com vídeo + stills e abrir no Browser
  (`tools.browser.tabs.open({path})`), embutindo toda a evidência; aguardar o julgamento do criador.
