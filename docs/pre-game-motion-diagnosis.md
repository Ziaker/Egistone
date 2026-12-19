# Diagnóstico de movimento: telas antes da partida (Egistone, 2026-12-18)

Pedido do criador: as telas antes de entrar no jogo "parecem apenas blocos posicionados, sem movimento, sem
animação; isso é inaceitável". Este documento registra o que foi observado nas telas **como elas estão hoje**
(sem nenhuma alteração de movimento), gravadas com o Movie Maker do Godot a 720×1280, 30 fps, sempre com `--fresh`
(save de teste; o save real nunca é tocado), na língua pt_BR. Foram lidos `docs/ui-motion-direction.md`,
`scripts/menu.gd`, `scripts/ui/stone_ui.gd`, `scripts/ui/nilo.gd` e `scripts/ui/ui_sfx.gd`. Página de revisão com todos os vídeos e
stills desta rodada (aberta no Browser): `docs/art-previews/pre-game-motion/index.html`.

## 1. Como o diagnóstico foi gravado

Sonda: `tests/probe_pre_game_motion.gd` (clipes `diag_menu`, `diag_journey`, `diag_gods`, `diag_altar`,
`diag_achievements`, `diag_settings`, `diag_path`). Ela instancia o menu real, força pt_BR em memória e dirige tudo
com eventos de mouse reais (toque, arrasto para fora para mostrar pressão sem navegar, rolagem, arrasto de slider).
O Movie Maker do Godot 4.7.2 grava no tamanho da janela; para sair em 720×1280 de verdade, as duas linhas de
`window/size/window_*_override` do `project.godot` (450×800, só para a janela de desktop) foram trocadas para
720×1280 **apenas durante cada gravação** e restauradas byte a byte em seguida (`git diff project.godot` vazio).
Vídeos brutos e logs em `captures/pre_game_motion/raw/` e `captures/pre_game_motion/logs/`.

## 2. Resumo por tela

Legenda: **parado** = não reage; **fraco** = existe mas não se lê ou destoa; **ok** = já cumpre o mínimo.

| Tela | Entrada | Saída / transição | Toque em botão | Foco / seleção | Números e recompensas | Ocioso |
|---|---|---|---|---|---|---|
| Menu principal (título) | **fraca**: só as 3 fitas caem 0,15–0,31 s; pintura, título, regra, moeda, dica e rodapé aparecem prontos | **parado** (só o wipe de tinta ao abrir uma tela; voltar reconstrói tudo) | **fraco**: fitas só mudam a sombra de pressionado + vibração; **rodapé e regra do deus não têm nenhum estado visual**; sem som de UI | **parado**: sem foco/realce | **parado**: moeda 80 e dica do dia prontos, sem contagem | **parado** (pintura, sol e rodapé congelados) |
| Mapa da Jornada | **parcial**: portais e discos caem em cascata (até ~1,3 s); cabeçalho, pintura e caminho de pontos aparecem prontos; rolagem pula para o estágio focado | wipe de tinta; tocar estágio cai no fade do `main.gd` (fora do menu) | **fraco**: discos não têm estado pressionado nem som; só o disco "próximo" pulsa; botão voltar afunda 2 px sem som | **fraco**: só o "próximo" pulsa (1,07 em loop de 1,2 s, constante); jogar um estágio não tem ênfase | **parado**: "0/99 estrelas" e estrelas por portal são texto final | **quase parado**: só o pulso infinito do próximo estágio; rio, Esfinge e portais congelados |
| Seleção de deus (Deuses) | **parado**: cabeçalho, figura, nome, título, retratos, descrição e ação principal aparecem prontos | **parado**: trocar de deus (seta ou retrato) chama `_show(..., false)` e a tela inteira troca num quadro, sem transição; voltar = wipe | **fraco**: setas redondas afundam 2 px; retratos não reagem; fita principal só tem sombra; **sem som de UI** | **fraco**: retrato escolhido só fica mais opaco com barrinha vermelha, que teleporta na troca; deus bloqueado só mostra "Bloqueado" | **parado**: moeda e medalhas prontas | **parado** (figura, retratos e pintura congelados) |
| Loja (Altar) | **parcial**: santuário cai (0,15 s); abas de raridade e botão girar já estão dentro dele; título e grade aparecem prontos; 24 relíquias caem em cascata (~1,3 s) | **parado**: girar usa o wipe de tinta e reconstrói o altar com moeda, coleção e banner já nos valores finais | **fraco**: girar e relíquias só têm sombra de pressionado + vibração, sem som; tocar relíquia mostra o toast (o único feedback animado: sobe 80 px e some em 2,6 s) | **fraco**: sem realce/estado selecionado; bloqueadas só ficam acinzentadas | **parado**: chances 60/30/10 e moeda 80 prontas; depois do giro a moeda salta 80→55 e a coleção 6/24→7/24 sem contagem; **a relíquia ganha não aparece, só uma linha de texto** | **parado** (sem brilho nas pedras raras, sem convite no botão girar) |
| Conquistas | **parcial**: cabeçalho e títulos prontos; chips caem (0,5 s + 0,04 s cada); 40 linhas deslizam dos dois lados em cascata (começam em 0,6 s, algumas ainda entram depois de 1,2 s) | **parado**: trocar categoria reconstrói a tela e a lista no mesmo quadro, sem transição; o slider de entrada recomeça | **fraco**: chips só têm sombra de pressionado + vibração, sem som; "Mostrar mais" só reanexa linhas | **fraco**: chip ativo só muda para lápis; sem indicador que desliza | **parado**: "0/888", bônus "+15 ouro" e barras de progresso aparecem no valor final | **parado** |
| Ajustes | **parcial**: linhas deslizam dos dois lados em cascata (0,25 + 0,06 s, até ~0,6 s, 1,6× mais rápido); cabeçalho e regras de grupo aparecem prontos | wipe de tinta ao voltar | **fraco**: botões de opção/ligação têm sombra de pressionado + vibração; só os controles que mudam valor tocam `Control-A`; o texto "Ligado/Desligado" troca seco, sem deslizar; sliders só movem o botão; ações e "perigo" não reagem além da sombra; confirmar em 4 s só troca o texto | **fraco**: `OptionButton` sem estado de foco/seleção; confirmar armado só muda o texto | sem números além da moeda no cabeçalho, parada | **parado** |
| Caminho entre telas | — | **o mesmo wipe de tinta** (paralelogramo escuro, 0,16 s de entrada, troca, 0,20 s de saída) para todas as rotas; as duas telas não participam: a antiga congela, a nova começa os próprios drops por baixo; trocas internas (deus→deus, filtro de conquistas, giro do altar) **não têm transição nenhuma** | — | — | — | — |

## 3. Observações por tela (com o que aparece nos vídeos base)

### 3.1 Menu principal (título) — `baseline_diag_menu.avi`
- Aos 0,0–0,5 s a pintura, o wordmark EGISTONE, a regra "RÁ · DEUS DO SOL", a moeda e o rodapé já estão prontos; só
  as três fitas caem (`StoneUi.drop`, atrasos 0,15/0,23/0,31 s, queda de 120 px com fim abrupto) — a fita maior cai
  primeiro, mas sem impacto, sujeira, luz ou reação do resto da tela.
- Em 2,0–6,8 s a sonda pressiona cada um dos oito botões e arrasta para fora antes de soltar: nas fitas vê-se apenas
  o `style_pressed` (o conteúdo desce ~2 px) e, no rodapé e na regra do deus, **nada muda na tela**. Nenhum som de
  UI é disparado (confirmado no log: `control_plays=0`).
- A moeda (80) e a dica "Deus de hoje: Rá" nascem prontas; não há contagem nem carimbo.
- Parado: não há brilho, respiração de luz do sol, nem qualquer movimento de repouso.
- Transição para Jornada: wipe de tinta chapado; a Jornada surge por baixo com os próprios drops.

### 3.2 Mapa da Jornada — `baseline_diag_journey.avi`
- Entrada: cabeçalho (voltar, título, estrelas, moeda) pronto; portais e discos caem em cascata (`drop` com atraso
  `0,2 + min(k,9)*0,06`); o caminho pontilhado aparece de uma vez; a rolagem salta para o estágio focado.
- Em repouso, só o próximo estágio pulsa (escala 1,07 em vaivém de 1,2 s, sem parar) — é o único movimento e é
  constante; a pintura do Nilo, a Esfinge e os portais ficam congelados.
- Rolagem: a sonda desce 700 px em 1 s e volta; não há paralaxe, reação dos portais nem indicação de progresso
  animada.
- Tocar estágio: sem feedback visual (o `TextureButton` só tem `texture_normal`); o botão voltar afunda 2 px, sem som.
- Números: "0 / 99 estrelas" no cabeçalho e "0 / 12 estrelas" em cada portal são texto final; ao voltar de uma fase
  vencida o valor novo simplesmente aparece (não há contagem nem estrela saltando).

### 3.3 Seleção de deus (Deuses) — `baseline_diag_gods.avi`
- Entrada: tudo pronto no mesmo quadro (cabeçalho, figura, nome, título, retratos, descrição, fita "Jogar com Rá").
- Aos ~2,9 s a seta direita troca para Ísis: a figura, o nome, o título, a descrição, o rótulo e o estado do botão
  (**"Bloqueado"**) trocam **de uma vez**, sem transição e sem animação de entrada. O mesmo vale ao tocar o retrato
  de Rá aos ~4,3 s.
- Retratos: o escolhido tem opacidade 1,0 e barrinha vermelha; os outros 0,68. A barrinha teleporta de um para o
  outro. Não há realce ao toque.
- Pressionar a fita principal aos ~5,4 s só mostra a sombra de pressionado + vibração; nenhum som de UI.
- Parado: figura, medalhas e pintura não têm movimento.

### 3.4 Loja (Altar) — `baseline_diag_altar.avi`
- Entrada: santuário cai; as três pedras de raridade (60/30/10%) e o botão "Girar o altar (40 de ouro)" já estão
  dentro; a grade de 24 relíquias cai em cascata.
- Aos ~2,9 s a sonda rola a grade e toca uma relíquia: o toast "Pilar Djed: As magias de Rá carregam 25% mais
  rápido." sobe 80 px e some em ~2,6 s. É o único feedback de toque animado do menu hoje.
- Aos ~7,3 s a sonda toca "Girar o altar": wipe de tinta e o altar é reconstruído. A moeda já aparece em 55 (era
  80; 40 de custo + 15 de reembolso), a coleção em 7/24 e o banner "Nova relíquia: Colar Mênit (Comum)" já está
  no lugar; **a relíquia nova não é mostrada** (só o nome numa faixa), não há giro, contagem, brilho nem som.
- As pedras de raridade e as relíquias não reagem ao toque além da sombra; nenhum som de UI.

### 3.5 Conquistas — `baseline_diag_achievements.avi`
- Entrada: cabeçalho, "Quase lá", o texto de lista vazia e "Registro" prontos; os cinco chips caem; as 40 linhas
  deslizam dos dois lados (`slide`, atraso 0,6 s + 0,05 s por linha até a 6ª, todas as seguintes juntas), então a
  lista ainda se move depois de 1,2 s. Com progresso salvo, os três cartões dourados "quase lá" entram com `drop`.
- Aos ~2,7 s a sonda toca o chip "Chains": a tela é reconstruída (`_show(..., false)`), o chip ativo teleporta para
  lápis, a lista troca de uma vez e recomeça o slide das linhas. Não há transição entre categorias.
- Barras de progresso e percentuais são estáticos; "0 / 888" não conta; o bônus "+15 ouro" não tem movimento.
- Parado: nada se move.

### 3.6 Ajustes — `baseline_diag_settings.avi`
- Entrada: as linhas (slabs, regras de grupo e notas) deslizam alternando lados, 0,25 s + 0,06 s cada, em 1,6× de
  velocidade; o som `Settings-C` toca uma vez para o painel. Cabeçalho e moeda prontos.
- Aos ~2,7 s a sonda toca "Manter música de outros apps": o texto "Ligado" vira "Desligado" seco, com o som
  `Control-A`, sem movimento de polegar/trilho nem pulso na linha.
- Aos ~3,2 s arrasta o slider "Volume geral": o botão só acompanha o dedo; cada passo toca `Control-A`.
- Rolagem até "Jogo e acessibilidade" mostra "Reduzir movimento: Padrão do sistema", "Flashes", "Filtro visual" e
  "Vibração" — a opção de reduzir movimento existe e vive aqui.
- `OptionButton` não tem estado visual de foco; confirmar ação destrutiva (4 s) só troca o rótulo do botão.

### 3.7 Caminho entre as telas — `baseline_diag_path.avi`
- Título → Jornada → título → Deuses → título → Altar → título → Conquistas → título → Ajustes → título.
- Todas as seis travessias usam exatamente o mesmo wipe de tinta chapado (0,16 s + 0,20 s); a tela de destino
  começa os próprios drops por baixo e o título recém-construído refaz o drop das fitas a cada volta.
- As trocas dentro de uma mesma tela (deus→deus, categoria de conquista, giro do altar) não usam nem esse wipe:
  são cortes secos no mesmo quadro.
- Em nenhum botão do rodapé (que abre as telas) há som de UI ou animação de pressão.

## 4. O que já existe e deve ser preservado
- A base visual Nilo (pintura de abertura, papel, fitas de papel rasgado, tipografia Cormorant/Barlow/Lato,
  cabeçalho com botão redondo, paleta papel/petróleo/carmim/ouro) e o rodapé de pictogramas: o problema não é o
  desenho das telas, é a ausência de direção de movimento.
- `StoneUi.drop/slide/flip/sheen` e `Nilo.Tilt`: peças reutilizáveis, todas em `offset_transform` visual (não
  mexem no layout nem no toque) e com caminho de "reduzir movimento" (fade).
- `UiSfx` já tem os nove sons aprovados, no barramento SFX; `control` ("Control-A") é o som existente de pressão de
  controle e já é usado por sliders/ligações de Ajustes. Não é preciso criar nem editar nenhum WAV.
- `Settings.reduce_motion()` (Auto/ligado/desligado), `Settings.flash_scale()` (Normal/reduzido/desligado) e
  `Settings.haptic()` já existem e devem ser respeitados.

## 5. Escopo do piloto (o que esta rodada entrega)
- **Piloto:** menu principal (título) + a transição para a tela seguinte (Jornada) e a volta.
- Três linguagens de movimento diferentes, só por flag `--ui-motion=a|b|c` (nada entra nos Ajustes do jogador),
  cada uma cobrindo: entrada coreografada com um elemento principal e o resto em sequência curta; resposta ao toque
  em **todos** os oito botões do título (pressão, retorno e o som existente `Control-A`); transição entre telas;
  estado ocioso sutil; respeito a "Reduzir movimento"; tweens e desenho leve, sem partículas pesadas.
- **Rodada 2 (substitui a rodada 1):** o criador desaprovou as três linguagens suaves da rodada 1 ("desaprovo
  todos, eu tava esperando mais um uso de halftone, da estética de rashuras também"). As três foram refeitas como
  linguagens de marca, construídas sobre retícula de halftone e rashura/hachura: **A "Trama"** (riso/halftone:
  impressão por pontos, placas fora de registro, toque com anéis de pontos, transição por dissolução de duas placas
  de retícula), **B "Rashura"** (prancha de scratchboard raspada com pente de hachura, sombras e contornos
  hachurados com fervura a 8 fps, toque com contorno de lápis em duas passadas, transição que varre e raspa a
  prancha) e **C "Clichê"** (quadrinhos: faixas e painéis de Ben-Day, explosões de hachura+pontos no toque e no
  impacto, coroa de raios-hachura no sol, transição de duas páginas-painel que batem e abrem com estouro radial
  creme respeitando `Settings.flash_scale()`). Novos shaders canvas em `assets/shaders/ui/` (`halftone_*`,
  `hatch_*`, `scratchboard`, `benday_*`, `sun_halftone`); os shaders e imagens da rodada 1 foram removidos.
  Fontes e o que cada uma trouxe: `docs/art-references.md §23`.
- As outras telas continuam exatamente como neste diagnóstico até o criador escolher uma linguagem. Depois da
  escolha, a vencedora vira o sistema de movimento de todas as telas fora da partida e as outras duas saem do
  código.
