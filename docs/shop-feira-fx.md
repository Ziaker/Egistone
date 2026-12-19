# Loja — Feira do Nilo: camada de apresentação (FX, sons, halftone) — 2026-12-19

Pedido do criador: trabalhar no "resto" da HUD da loja (modo Infinito, opção a cada 5 fases) depois que a
direção **B — Feira do Nilo** foi escolhida e enquanto o outro agente corrige as colisões de layout em
`scripts/ui/shop_ui.gd`: animação de entrada, sons, animação de saída, animação de escolha, animação de
compra, animação de saldo insuficiente de moedas, escurecimento, estética do jogo e halftone. Só visual por
ora (as cartas compradas ainda não alteram o tabuleiro; o saldo é o do protótipo).

Página de revisão (vídeo com som + stills + sons individuais): `docs/art-previews/loja-feira-fx-2026-12-19/index.html`.

## O que entra sem tocar no `shop_ui.gd`

Tudo vive em `scripts/ui/shop_feira_fx.gd` (`class_name ShopFeiraFx`, `extends Control`) e é desenhado como
uma camada acima do `ShopUi` (estilo 2, Feira do Nilo), com quatro filhos internos em ordem:

1. `_bg` — vida de fundo (céu e Nilo): pássaros, halo do sol, bandeirinhas, sementes, ondulações, barco, peixes e juncos/lótus.
2. `_focus` — `ColorRect` 720×1280 com `assets/shaders/ui/feira_focus.gdshader`: véu de foco em halftone.
3. `_ink` (`InkLayer`) — todo o desenho vetorial do FX (molduras, selos, recibos, moedas, explosões).
4. `_veil` — `ColorRect` 720×1280 com `assets/shaders/ui/halftone_dissolve.gdshader` (cortina de tinta/carmim).

Anexar (depois do `ShopUi` estar na árvore):

```gdscript
var fx := ShopFeiraFx.new()
fx.shop = shop          # instância de ShopUi com setup(2, ...)
shop.add_child(fx)      # fx.position = (0,0), fx.size = 720x1280 em _ready()
```

O FX se auto-inicia no primeiro `_process` (cortina de entrada do portão + som `open`). Intercepta cliques em
`SAIR` / `Continuar sem entrar` via `_input` + `get_viewport().set_input_as_handled()` para tocar a cortina de
saída antes de chamar `shop._close_shop()`; o sinal `closed` do `ShopUi` só é emitido quando a cortina está
sólida (o `_exit_done` do FX fecha em ~0,70 s). Se o host chamar `_close_shop()` direto (sem clique), o FX
abre a cortina a partir de um véu sólido.

## O que cada pedido virou

| Pedido | Implementação | Tempo no vídeo |
|---|---|---|
| Entrada | Portão "imprime" através da cortina de halftone (carmim + tinta, pontos 45°, 0,72 s) com `shop_open`; ENTER joga a cortina sólida sobre a troca de tela e ela recua em 0,46 s (`shop_enter`); as 3 ofertas aterram com explosão de pontos na cor da categoria e escada D4–A4–D5 (`shop_card`, 0,44/0,58/0,72 s) | 0,0–0,7 s; 1,8–2,4 s |
| Escolha / seleção | Véu de foco em halftone: pontos crescem com a distância da carta escolhida (pigmento da categoria perto → tinta escura longe); o caixa e a carta ficam legíveis; moldura a pincel (linha dupla + 4 selos de canto que estouram) percorre o interior da carta em 0,26 s; `shop_select` | 3,5 s; 7,0 s |
| Compra | Explosão de pontos + anel sobre o selo "COMPRADO"; moedas voam em arco do selo de preço (centro da carta +226) até o caixa (262,252) com rastro; um recibo de papel aparece sobre o saldo e rola 155 → 65 enquanto as moedas pousam, com um tick subindo de tom por moeda (1,00 → 1,30); `shop_buy` + `shop_tick` | 4,6–5,5 s |
| Saldo insuficiente | Selo de preço repintado de carmim com anéis e pontos expansivos; recibo vermelho com o saldo tremendo + anel vermelho no caixa; `shop_deny`. No re-sorteio sem saldo: anéis no custo 40, botão já tremendo, recibo vermelho no saldo | 7,1 s; 11,8 s; 14,0 s |
| Saída | Cortina de tinta fecha em 0,28 s, a loja fecha sob ela (`closed`), cortina recua em 0,42 s revelando o tabuleiro; `shop_exit` | 16,0–16,7 s |
| Escurecimento | O véu de foco escurece tudo ao redor da carta em trama de pontos (não é scrim liso); a cortina de tinta escurece a tela nas transições de entrada/saída | ao longo do vídeo |
| Halftone / estética | Tudo em papiro/tinta da Feira do Nilo: cortina 45° carmim+tinta (shader existente `halftone_dissolve`), véu de foco em pontos (shader novo `feira_focus`), explosões/estouros em pontos, losangos e traços de tinta, recibo de papel com borda de tinta | — |
| Animações no fundo | Camada `_bg`: no céu (faixa livre y 64..114, entre o toldo e o topo do papiro) halo de halftone piscando e raios curtos no sol, duas revoadas de pássaros em sentidos opostos, 7 bandeirinhas de papel oscilando entre os amuletos e sementes flutuando; no Nilo (y 1128..1280) ondulações/brilhos rolando nas faixas sem texto (y 1160..1184 e 1244..1274) e colunas laterais, um barco de vela latina atravessando com balanço/rastro, 2 peixes pulando com respingo e anel, e juncos com flor de lótus nos dois cantos. Tudo preso às faixas livres (nunca cruza papiro, aviso fixo, toast ou cartas) e para quando `shop.state == "closed"` | contínuo |

O que o vídeo usa: `captures/loja_fx/board_bg.png` (frame real do tabuleiro capturado por `tests/probe_nilo.gd`)
como fundo para mostrar a cortina chegando sobre a partida e voltando ao tabuleiro na saída. É um stand-in do
probe; na integração real o tabuleiro verdadeiro fica atrás.

## Sons

Síntese própria em `tools/audio/shop_feira_sfx.py` → `assets/audio/shop/*.wav` (44,1 kHz mono 16-bit):
papiro (ruído em banda deslizante + estalos de fibra), brush/tek, doum, pluck Karplus-Strong (oud), sinos
aditivos, moeda metálica inarmônica e um sopro de ney. Todos os canais estão em `scripts/sound_mix.gd` no grupo
**Loja** (Settings → Opções avançadas de som → Loja, 9 sliders; `Settings.DEFAULTS` = 1,0), tocados no bus
`SFX` com `volume_db = LEVEL_DB[ cue ] + SoundMix.db("shop_" + cue)`, então Master / Efeitos / Silenciar tudo
e os sliders individuais valem por cima.

| Cue | Canal | WAV | Uso |
|---|---|---|---|
| open | `shop_open` | `shop_open.wav` | portão chegando (papiro abrindo + doum + sino D–A) |
| enter | `shop_enter` | `shop_enter.wav` | ENTER na feira (whoosh + doum + D–A–D) |
| card | `shop_card` | `shop_card.wav` | oferta aterrando; pitch 1,0 / 1,5 / 2,0 = D4/A4/D5 |
| select | `shop_select` | `shop_select.wav` | hover/seleção de carta (tick curto de tinta) |
| buy | `shop_buy` | `shop_buy.wav` | compra (carimbo + moedas + D–A–D) |
| tick | `shop_tick` | `shop_tick.wav` | moeda pousando no caixa (pitch sobe por moeda) |
| reroll | `shop_reroll` | `shop_reroll.wav` | re-sortear (redemoinho de pincel + papiro + sino) |
| deny | `shop_deny` | `shop_deny.wav` | saldo insuficiente (duas batidas surdas + terça menor descendo) |
| exit | `shop_exit` | `shop_exit.wav` | saída (papiro dobrando + doum + ney soprado caindo) |

O teste `tests/test_shop_feira_fx.gd` cobre o catálogo (9 canais no SoundMix + WAVs), ganho de 50% via
Settings, e o ciclo de vida (entrada, revelação, seleção, compra/rolagem, recusa de carta, re-sorteio, recusa
de re-sorteio, saída com `closed` único).

## Âncoras de layout do `ShopUi` estilo 2 (sincronizar se o layout mudar)

Constantes no topo de `shop_feira_fx.gd` (hoje iguais às do `shop_ui.gd` de 17:13):

- caixa: ícone `TALLY_COIN = (262, 252)`; número `x=282, y_topo=235, fonte YoungSerif 25`; rótulo em `x=346`.
  O recibo do FX cobre `Rect2(276, 229, 66, 43)`.
- selo de preço: centro da carta + `(0, 226)`, círculo r=39, número `BigShoulders 31` centralizado numa caixa
  de 62 px começando em `pc2.x - 31`, `y_topo = pc2.y - 17`.
- selo "COMPRADO": centro da carta + `(0, 56)`.
- botão re-sortear: `REROLL_RECT = Rect2(136, 936, 448, 88)`, moeda do custo em `(462, 971)` r=15.
- `CLOSE_RECT = Rect2(258, 1048, 204, 58)`, `CONTINUE_RECT = Rect2(240, 906, 240, 56)`,
  `ENTER_RECT = Rect2(196, 790, 328, 92)` (interceptação de clique).

## Rodada 2 — 15 melhorias (pedido do criador: "faz mais umas 15 melhorias")

Fundo (camada `_bg`, todas dentro das faixas livres — céu y 64..114 e Nilo y 1128..1280, sem tocar papiro,
aviso fixo, toast ou cartas):
1. Nuvens de papel em halftone (3) derivando no céu com sombra de pontos.
2. Lanternas de vidro âmbar (2) nas pontas do toldo, com balanço, chama, continha e halo pulsante.
3. Franja de ~40 contas coloridas balançando na borda y=64 do toldo.
4. Libélulas (2) com asas translúcidas vibrando e corpo teal.
5. Coluna de reflexo do sol na água (riscos dourados + brilhos) só nas faixas sem texto.
6. Folhas de lótus (3) com entalhe, nervuras e brilho, boiando.
7. Lamparinas de papel flutuantes (2) com chama, halo e reflexo.

FX (camada `_ink` + shader `feira_focus`):
8. Rolagem de papiro no re-sortear: 3 rolos com trama de pontos e barra enrolada sobem em 0,30–0,37 s,
   escondendo a troca instantânea do ShopUi (`_reroll_t0`).
9. Brilho de luz na carta vendida (0,42 s) + 8 lascas de papel girando no estouro do selo COMPRADO.
10. Recibo com "pop" a cada moeda (`_slip_bump`) + 5 faíscas douradas no caixa por tick.
11. Moldura a pincel carmim (dupla, trêmula) desenhada em volta do toast de recusa (y 1185..1243).
12. Véu de foco respirando (0,86–1,00) e pontos cintilando (uniform `phase` no shader).
13. Estouro de 16 pontos/losangos ao completar a varredura da moldura de seleção (`_sel_fired`).
14. Selo dourado de assentamento: o recibo fica 0,16 s com borda/número em ouro ao terminar a rolagem.
15. Estouro no selo de preço ao pagar: anel na cor da carta + 8 pontos dourados quando as moedas saem.

`tests/test_shop_feira_fx.gd`: 67 ok. Página de revisão atualizada (vídeo regravado + seção "Rodada 2 — 15 melhorias").

## Observações para a integração

- O `shop_ui.gd` **não foi editado** por esta camada; para ativar no protótipo/partida basta anexar o FX
  (3 linhas acima) quando o outro agente terminar o arquivo.
- `_roll_offers()` recria as ofertas já assentadas (`reveal` pula para ~1 no primeiro frame porque usa
  `shop_t` acumulado): o FX detecta a troca de `reveal_epoch` e não dispara os 3 `shop_card` nesse caso (o
  `shop_reroll` cobre); se o `ShopUi` passar a animar a revelação no re-sorteio, os `shop_card` voltam a tocar
  sozinhos quando `reveal` subir de 0.
- O cartão do meio, ao levantar 15 px no hover, encosta 3 px no fundo do ícone do caixa no `ShopUi` base (a
  moldura do FX agora fica dentro da carta e não colide); se o outro agente ajustar o lift/altura do cabeçalho,
  o FX segue pelas âncoras acima.
- O FX só age no estilo 2 (`shop.style == 2`); estilos 1/3 ficam ignorados.

## Arquivos

- `scripts/ui/shop_feira_fx.gd` (+ `.uid`)
- `assets/shaders/ui/feira_focus.gdshader` (+ `.uid`)
- `assets/audio/shop/*.wav` (9) + `tools/audio/shop_feira_sfx.py`
- `scripts/sound_mix.gd`, `scripts/settings.gd`, `locale/strings.csv`: grupo Loja (9 canais + rótulos EN/PT)
- `tests/test_shop_feira_fx.gd` (61 checks), `tests/probe_shop_feira_fx.gd` (vídeo + stills)
- `docs/art-previews/loja-feira-fx-2026-12-19/` (página de revisão)
