# Guia das artes: tela de título, ícones, reações e tela de seleção

> **Refeito em 2026-12-28**, a pedido do criador, depois da auditoria. Medidas do jogo conferidas no código. Estilo e referências: [estudo-estilo-visual-bof-egistone.md](estudo-estilo-visual-bof-egistone.md). Checklist completo de personagem: [GDD.md §6.3](GDD.md).

**Como ler.** **Criador:** decisão registrada, vale como regra. **Técnico:** o jogo exige ou desenha assim. **Hoje:** como estão as artes prontas; serve de comparação, não de regra. O que não estiver aqui nem no estudo se **pergunta ao criador**, uma decisão por vez.

---

## 1. Vale para todas as artes

**Criador**
- Tinta sépia quente e aquarela empoeirada, combinando com o elenco ([GDD §6.3](GDD.md)).
- Referência egípcia real, registrada em [art-references.md](art-references.md) antes de pintar.
- Em `perigo` e `derrota`, o quadrado é **sempre vermelho escuro rasgado, para todos os deuses** ([decisions.md §66](decisions.md)).
- Todo personagem tem tela de título própria ([decisions.md §54](decisions.md)).
- Toda entrega visual leva vídeo e imagens numa página de revisão aberta no Browser. Só o criador aprova.

**Como fazer parte do elenco** (hoje; detalhes no estudo §6 e §10)
- Linha marrom-avermelhada, fina, tremida e com falhas, com alguns riscos soltos e pontinho por fora do contorno.
- Hachura fina **dentro** da sombra; risco na luz só para desenhar material (palha, madeira, couro, pelo).
- Creme escurece para rosado ou lilás, azul para roxo. Vermelho quase só escurece na mesma peça e vira vinho na peça de trás ou no avesso.
- Uma peça grande quase lisa, para descanso.
- Cores de luz, base e sombra de cada peça do elenco: estudo §6.3.
- Conferir ao lado de duas artes prontas, no mesmo tamanho. **Nenhuma faixa de número aprova ou reprova uma arte.** As da versão anterior foram retiradas: reprovariam Hórus, Rá e Anúbis.

**Geração por IA**
- **Técnico:** `generate_image` aceita no máximo **3 imagens de referência** por chamada ([decisions.md §53](decisions.md)).
- **Sugestão de uso, sem decisão registrada:** o esboço da pose, que manda só na pose e nas mãos; o retrato ou figura do deus, que manda só na identidade e na tinta; e um detalhe crítico (mãos, ou o quadrado de perigo dos outros deuses).
- **Criador:** quando pedir opções, cada uma tem **pose diferente**. Opções com a mesma pose já foram reprovadas.
- Não colocar no pedido nenhuma escolha que o criador não fez.

---

## 2. Tela de título

Têm: **Rá** e **Anúbis**. Faltam: **Set, Hórus, Sobek e Ísis**. Sem arte própria, o jogo mostra a pintura do Rá, parada.

### 2.1 Arquivo (técnico)
| Item | Valor |
|---|---|
| Pasta e registro | `assets/ui/nilo/`, nome registrado em `Nilo.TITLE_BG` (`scripts/ui/nilo.gd`) |
| Nome | `bg_title_<deus>`. Exceção: Rá é `bg_title.webp` |
| Formato | vertical 9:16, sem transparência. Rá 941×1672, Anúbis 1125×2000 |
| Exibição | cobre a tela inteira, ampliada a partir do centro. Em 720×1560 corta cerca de 9% de cada lado e os olhos descem de y 400 para perto de 490, enquanto o topo da interface não desce. Nada importante nos 10% de cada lado |

### 2.2 O que a interface desenha por cima
Base 720 × 1280. **`dy`** é a altura que sobra em tela comprida. Só fitas, contagem e rodapé descem com `dy`; o resto fica no lugar. A área segura do aparelho empurra tudo para baixo.

| y | Elemento | x |
|---|---|---|
| 30 a 190 | logo EGISTONE | largura toda |
| 172 a 218 | subtítulo em maiúsculas, clicável | 40 a 680 |
| 236 a 286 | moeda e saldo | 520 a 692 |
| 240 a 292 | Curiosidades (188×52) | 24 a 212 |
| 270 a 386 | fita de Missões | 454 a 720 |
| 690 | fita Retomar, só com partida salva | 118 a 602 |
| 800 a 903 | fita Jornada (547×103) | 86 a 634 |
| 917 e 1012 | duas fitas (483×87); a sombra da última vai até cerca de 1141 | 118 a 602 |
| 1106 a 1140 | contagem do desafio diário | 100 a 620 |
| 1154 a 1280 | rodapé com 4 botões (177×104) | largura toda |

- **Sombra automática** sobre a tela toda: nada até y 627, começa a escurecer, fica forte de y 1203 em diante.
- **Espaço livre para o rosto:** de y 292 à esquerda e 386 à direita até y 690.
- No Anúbis as fitas andam 86,5 px para a direita, por causa do lampião. Está fixo no código para ele. Outro deus que precise disso pede mudança no código.

### 2.3 Composição (hoje, nas duas telas)
- Topo creme quase liso até y 200, astro logo abaixo, olhos perto de y 400.
- Claro no alto, escuro na base. A cabeça contrasta com o que está atrás: a de Anúbis, escura, contra a lua; a de Rá, clara, contra o avesso ocre do chapéu.
- Personagem, adereço e lugar do mito na mesma cena, com luz comum. Poucas massas de valor bem separadas.
- Deus escuro em cena noturna: contorno duplo, linha escura por dentro e fio claro por fora, como no Anúbis.
- Referências do livro para paisagem, água, contraluz e escala: estudo §5.4.

### 2.4 Movimento (`assets/ui/nilo/alive/`, `scripts/ui/title_alive.gd`)
| Arquivo | Regra |
|---|---|
| `<deus>_mask.png` | RGB, **mesmo tamanho** da pintura. **R** = céu. **G** = água, que chega a zero perto de toda borda parada. **B** = brilhos na água e, fora dela, a figura |
| `<deus>_far.webp`, `<deus>_near.webp` | nuvem de trás (sem alfa) e da frente (com alfa) |
| `<deus>_water.webp` | só quando há água com `water_y0`. Largura da pintura; conteúdo sem o que flutua nela |
| Extras do Anúbis | chama, lampião e balanço das plantas |

- **Campos em `GODS`:** `mask`, `far`, `near`, `star`, `star_r`, `far_y`, `near_y`, `cloud_top`, `night`, `water_top`, quatro cores de areia (`sand`) e, quando houver água levada, `water` e `water_y0`. `repaint` e `pad` são opcionais. Posições em pixels da pintura.
- **Nuvens:** no Rá deslizam sem parar; no Anúbis balançam em torno do lugar.
- **Movimento reduzido:** param areia, nuvens, água, anéis, plantas e a chama azul. Continuam o halo fraco, as tochas e o brilho do lampião.
- **Qualidade baixa:** sem nuvens, anéis e balanço das plantas; 150 grãos de areia. Água e chama continuam. A onda de calor do Rá só existe na qualidade alta.
- **Som:** `scripts/ui/title_ambience.gd` e `assets/audio/title/`. A rajada de vento só mexe na brisa e na areia.
- **Fitas:** `scripts/ui/title_ribbons.gd`. No Rá o pano aquece com o sol; no Anúbis a chama queima a fita. O efeito de um deus novo é escolha do criador.

---

## 3. Ícone da seleção: `head_<deus>.webp` e `night/head_<deus>.webp`

**Técnico**
- **340 × 442**. Dia em RGB, noite em RGBA.
- Desenhado em **107 × 130**. De dia, multiplicado sobre o papel: o entorno do quadrado precisa ser branco (os atuais têm 253 a 255).
- À noite o jogo troca pelo arquivo `night/`, **sem** multiplicar: qualquer lasca branca aparece.
- O deus que está na tela fica opaco e ganha a barra vermelha embaixo. Os outros ficam em 68%.
- O deus precisa estar em `Nilo.ART_IDS`; sem isso o ícone não aparece.

**Hoje**
- Quadrado de 82% a 91% da largura, borda ondulada, com o atributo saindo por cima.
- Cores de fundo na tabela do estudo §8.2. Rá, Set e Ísis são quase iguais.

**Aprovado pelo criador no Hórus** ([decisions.md §54](decisions.md)): rosto grande (zoom 1,25), coroa e espiral inteiras, quadrado contínuo e sem o boneco.

**Conferir:** a 107 × 130 e a 64 px de altura; atributo sem corte; recorte da noite sobre roxo, azul e marrom.

---

## 4. HUD da partida: retrato e cinco reações

### 4.1 Arquivos (técnico)
| Arte | Pasta | Tamanho | Junto com |
|---|---|---|---|
| `portrait_<deus>.png` | `assets/ui/hud_b/` | 368×454 | `_shadow`, `_halo_0`, `_halo_1`, `_halo_2` |
| `<deus>_vantagem`, `_perigo`, `_magia`, `_vitoria`, `_derrota` | `assets/ui/hud_b/reactions/` | 368×490 | os mesmos quatro, em cada uma |

- Os cinco arquivos de cada arte têm a **mesma resolução**. Total: 5 do retrato e 25 das reações.
- Medidas antigas: retratos de Anúbis (368×439) e Set (368×433); todas as reações de Rá e quatro de Anúbis (368×491).
- O jogo desenha a **metade** do tamanho (184 px de largura), com a sombra 7 px à direita e 9 abaixo. Ordem: sombra, retrato, halo.
- Na luta contra chefe o retrato do jogador muda de lugar e o do chefe aparece à direita, em (352, 64), **espelhado**: letra, símbolo ou adereço de um lado só sai invertido.
- `_magia` também é o retrato do chefe no Códice, em 158 × 211, com sombra e só `_halo_0`.
- Sem `_shadow`, o jogo desenha a reação deformada, em 152 × 152.
- Halo e sombra **não encostam na borda** (GDD §6.3). Sete reações atuais encostam: ver estudo §13.
- **Quadrado** (GDD §6.3): cerca de 298 px no retrato, base perto de y 411; 300 a 308 px nas reações, base perto de y 445. As artes de Rá, Anúbis e Set são anteriores e variam.

### 4.2 Cor do quadrado
- **`perigo` e `derrota`: SEMPRE vermelho escuro rasgado, em todos os deuses** (criador, 2026-12-28).
- `vantagem`, `magia` e `vitoria`: cor do personagem.
- Todas as artes prontas cumprem a regra.
- Tons de vermelho já usados: Anúbis `#751a18` e `#801e1b`; Rá `#a02a26` e `#a82d29`; Set `#b4322d` e `#c73b36`; Hórus `#962f2b`, o do Rá (escolha do criador, 2026-12-28). O tom de cada deus novo é escolha do criador. Para Sobek já está dito “o vermelho escuro rasgado” dos outros três ([decisions.md §53](decisions.md)); falta saber qual deles.
- **Rasgado** quer dizer laterais com recortes de cerca de 13 a 34 px no arquivo. As outras artes têm borda ondulada, até cerca de 6 px.
- Tingir **só o fundo**. Em `anubis_perigo` e `anubis_derrota` o forro ameixa do capuz foi tingido junto.

### 4.3 Pose
| Reação | O que passa | Exemplos prontos |
|---|---|---|
| vantagem | confiança, provocação | Rá com chá; Set rindo com a palma aberta |
| perigo | susto ou tensão | Set com a baqueta nos dentes; o boneco puxando a coroa de Hórus |
| magia | ação que avança | mãos de Rá e de Anúbis à frente do quadrado |
| vitória | orgulho, alívio | Anúbis e Set de cabeça erguida |
| derrota | a energia cai | cabeça baixa ou coberta |

- Seis das vinte reações prontas repetem a pose de cabeça do retrato (estudo §8.4). O criador já reprovou opções com a mesma pose, no Sobek. Se as seis serão refeitas está em aberto.
- **Conferir:** pôr a reação por cima do retrato e das outras; contar os dedos; ver a 184 px de largura e a 64 px de altura.

### 4.4 Código por deus (técnico)
Deus sem entrada em `HUDB_GODS` e `PORTRAIT_REACTIONS` usa as cores e o retrato do Rá, e não reage. As outras linhas têm a falta indicada.

| Onde | O que registra |
|---|---|
| `scripts/game_3d.gd` `HUDB_GODS` | `acc`: fundo de pontos e moedas. `bg`: cartão de fase e quadrado da pausa |
| `scripts/game_3d.gd` `PORTRAIT_REACTIONS` | chaves em inglês (`advantage`, `danger`, `spell`, `victory`, `defeat`), arquivos em português |
| `scripts/ui/poster.gd` `RIBBON` | fita do cartaz |
| `scripts/ui/pause_base.gd` `accent()`, `scripts/ui/pause_ink.gd` | pausa. Sem entrada, `accent()` usa o `bg` do deus escurecido e a tinta fica a padrão |
| `scripts/transitions/inks.gd` | quatro telas de carregamento |
| `scripts/transitions/loading_controls.gd` `_build_band` | faixa do carregamento |
| `scripts/ui/duat_choice.gd` | escolha da Duat. A tela tem só duas folhas fixas, Rá e Anúbis: outro deus pede mudança na tela, não só uma cor |
| `scripts/menu.gd` `THEMES` | música-tema. Sem entrada, não toca nenhuma |

### 4.5 Pedras das magias e emblemas
- Quatro pedras por deus em `assets/art/stones/vessel_<magia>_{albedo,normal,fx}.png`, 512 × 512, geradas por `tools/art/vessel_stones.py`.
- Acrescentar **no fim** de `SPELLS`, para não mudar as pedras antigas. O emblema próprio precisa de entrada em `GLYPHS` e em `SIZE`; sem `SIZE` o script quebra.
- Emblemas das cartas em creme `#fbe9d2` e sépia `#3a1c18`.

---

## 5. Tela de seleção: `full_<deus>.webp` e `night/full_<deus>.webp`

### 5.1 Arquivo e encaixe (técnico)
- **700 × 1068**. Dia em RGB com fundo branco, noite em RGBA.
- Área em y 140; a figura ocupa 692 × (643 + `dy`), centralizada e sem corte.
- De dia é multiplicada sobre o papel, com um tom quente atrás dos pés. À noite, sem multiplicação e sem o tom quente.
- Com a Ascensão liberada, a figura perde 104 px de altura (138 com texto grande), e setas, nome, título, ícones e magias **sobem** o mesmo tanto. O mostrador entra no espaço que abre.
- No Códice aparece em 204 × 311. Bloqueada, vira sombra castanha que **ainda mostra 30%** da luz interna.

| y (+ `dy`), sem Ascensão | Por cima ou abaixo da figura |
|---|---|
| 700 | setas de 72×72 em x 27 e x 621, sobre os cantos de baixo da figura |
| 790 e 860 | nome e título |
| 900 | fileira de ícones |
| 1050 | nomes das magias, ou a dica de como liberar |
| 1162 | botão de ação, que não sobe |
| 1004 | mostrador, só com a Ascensão liberada |

- Não pôr mão nem adereço importante nos dois cantos das setas.
- **Margem de baixo hoje:** 16 a 22 px em cinco deuses, 68 em Sobek.

### 5.2 Figura
Seguir o passo a passo do estudo §10. Pontos que mais falham:
- O adereço que define o deus precisa aparecer **na silhueta a 120 px**. A lanterna do Anúbis e o focinho do Sobek somem.
- Chão em grupos de riscos sépia, um por apoio. Se flutua, deixar o vão, como em Ísis.
- Contar dedos e anotar unha ou garra na ficha do deus, para as reações saírem iguais.
- Nenhuma parte tocando a borda do arquivo. A asa de Ísis está cortada.

### 5.3 Recorte da noite
- Tirar todo branco preso entre manga, cintura, pernas, alças e fitas, e a mancha clara do chão. Ficam só os riscos.
- Manter linhas finas de fora e creme de dentro (pena, coroa, branco do olho).
- Conferir sobre **roxo, azul e marrom**. Lascas atuais: estudo §13.

---

## 6. O que cada deus já tem

| Entrega | Rá | Anúbis | Set | Hórus | Ísis | Sobek |
|---|---|---|---|---|---|---|
| Figura e ícone, dia e noite | sim | sim | sim | sim | sim | sim |
| Tela de título e movimento | sim | sim | **não** | **não** | **não** | **não** |
| Retrato e 5 reações | sim | sim | sim | sim | **não** | **não** |
| Cores do carregamento | padrão do jogo | sim | **não** | sim | **não** | **não** |
| Cores do HUD e fita do cartaz | sim | sim | sim | sim | **não** | **não** |
| Cor da pausa | sim | sim | **não** | sim | **não** | **não** |
| Música-tema | sim | sim | sim | **não** | **não** | **não** |

Os itens que não são arte (magias, maldições, pilar, sons, voz) estão no checklist do [GDD §6.3](GDD.md).

---

## 7. Ordem de trabalho

1. Pesquisar a referência egípcia e registrar.
2. Perguntar ao criador paleta, pose, adereço, grau de animal, cor do quadrado e tom do vermelho. Uma pergunta por vez.
3. Várias miniaturas em silhueta, lado a lado. O criador escolhe.
4. Figura inteira, depois o recorte da noite.
5. Ícone, depois o recorte da noite.
6. Retrato. Só depois as cinco reações, cada uma com esboço de pose próprio.
7. Sombras e halos, com folga da borda.
8. Tela de título; depois máscara, nuvens, som e fitas.
9. Registrar as cores nos lugares da §4.4.
10. Mostrar cada etapa em página de revisão com vídeo e imagens, **antes** de instalar no jogo.
11. Instalar após o “sim” e conferir pelo debug, um Godot por vez:
    - `python tools/debug/dbg.py import` (0 erros)
    - `python tools/debug/dbg.py test night_mode`
    - `python tools/debug/dbg.py test portrait_emotions` (hoje não cobre Hórus nem deus novo: ampliar o teste)
    - `python tools/debug/dbg.py test transitions_spec` (não confere as cores de `inks.gd`: olhar as quatro telas)
12. Atualizar o [GDD](GDD.md) e o [decisions.md](decisions.md) na mesma entrega.
