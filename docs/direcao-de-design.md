# Direção de design do Egistone

2026-12-17. O criador: "eu sigo com suas recomendações para todas ideias". Os números são valores iniciais, a ajustar jogando.
Base: skills `puzzle`, `roguelike`, `game-feel`, `ethical-monetization-patterns` e `docs/tetris-attack-study.md`.

## Pilares
1. **Ler, planejar, encadear.** O prazer vem da corrente que o jogador montou. Nada que esconda informação.
2. **Um pico claro.** Tensão que sobe, explosão, respiro.
3. **A pedra conta tudo.** O retorno acontece no mundo (pedra, sol, areia), não em adesivos.
4. **Profundidade antes de quantidade.** Poucos modos, bem feitos.
5. **Sem armadilha.** Sorte só com moeda do jogo, chances à vista, sem relógio de pressão.

## Diagnóstico
A limpeza de 3 dura 0,55 s contra ≈ 1,5 s no original e a parada é invisível. O jogador não tem tempo nem informação para montar correntes, que são a fonte da dopamina. Isso vem antes de qualquer modo novo.

## Ordem de construção (D-80)
- **Onda 0, defeitos:** textos; "Retomar" não salva; recorde diário sobrescreve o do Infinito; subida manual não pontua; pedra de areia sem visual; pedra dourada sem prêmio.
- **Onda 1, o coração:** D-03, 30, 31, 32, 33, 34, 36, 82, 83, 84, 85, 71, 72, 73, 77 e o crescendo de corrente.
- **Onda 2, o pico:** Fúria de Rá, barra de recorde, bloco dourado, baú, D-81.
- **Onda 3, aprender:** Primeiro Pergaminho e Lições do Escriba.
- **Onda 4, modos:** Hora do Sol, Linha de Areia na Jornada, Duelo contra Apep com lajes em espiral.
- **Onda 5:** Enigmas da Tumba, Tumbas Seladas, Ascensão, cartas novas, segredo.

## Ideias de dopamina
- **Fúria de Rá:** medidor enche com corrente x2 (20%), x3 (35%), x4+ (50%) e combo 4+ (15%). Cheio: 8 s com a pilha parada e pontos x3. Não enche durante a Fúria; fora de enigmas e lições.
- **Crescendo:** som sobe de tom, câmera dá soco, luz esquenta, número voa para o placar.
- **Barra de recorde:** aparece a menos de 20% do recorde; bater o recorde tem momento próprio.
- **Bloco dourado:** usa a pedra dourada que já existe; limpar dá 10 de ouro.
- **Baú:** ao fim de corrida que chegou à fase 2; ouro ou relíquia da coleção, chances visíveis, sem anúncio obrigatório nem contagem.

## As 87 decisões

### Modos
| ID | Decisão |
|---|---|
| D-01 | Sim: começar em qualquer fase já alcançada |
| D-02 | Sim: Fácil, Normal e Difícil, com recorde separado; a Ascensão fica acima do Difícil |
| D-03 | Sim, contagem de parada visível |
| D-04 | 2:00 |
| D-05 | Não. A parada segura a pilha, o relógio segue |
| D-06 | Não |
| D-07 | Sim |
| D-08 | Não. Modo de pontuação pura |
| D-09 | 16 fases, duas por região, no lugar de duas das três fases (seguem 33) |
| D-10 | De 14 s por linha (região 1) a 6 s (região 8) |
| D-11 | 1 estrela: limpar; 2: dentro do tempo-alvo; 3: com corrente x3 |
| D-12 | Tipo de objetivo da Jornada |
| D-13 | Sim: só correntes e combos 4+ causam dano |
| D-14 | Provações das regiões 2, 4, 6, 8 e o Duat |
| D-15 | Sim, sem limite, e botão de recomeçar |
| D-16 | Não |
| D-17 | 40 (8 tumbas de 5) |
| D-18 | Sim, sem custo |
| D-19 | Resolver 30 dos 40 |
| D-20 | Sim: Djed e cartucho selado |
| D-21 | Trocar, combinar, corrente, subir, parada, magia, rocha |
| D-22 | Abre sozinho na primeira vez, com "Pular" |
| D-23 | Sim, na Onda 3, reaproveitando as demonstrações |
| D-24 | Corrente x2, x3, x4, corrente com habilidade, combo 5+, parada no topo |
| D-25 | Sim, ouro uma única vez |
| D-26 | Só o Infinito |
| D-27 | Não como regra separada; vira o topo da Ascensão |
| D-28 | Sim, uma, na Onda 5 |
| D-29 | Continuam 888; objetivos novos substituem entradas |

### Melhorias
| ID | Decisão |
|---|---|
| D-30 | Não (revogado em 19/12: parada original, sem 1,5× perto do topo) |
| D-31 | Sim, 1 ponto por linha |
| D-32 | Sim, 3-2-1 curto (1,5 s) |
| D-33 | Sim |
| D-34 | Sim, por coluna |
| D-35 | Sim, na Onda 3: uma dica curta por região, na voz de Rá, sem arte nova |
| D-36 | Sim: superfície granulada com areia escorrendo, mesmo bloco |
| D-81 | Sim |
| D-82 | Não (revogado em 19/12: limpeza original de 0,45 s + 0,05 s por pedra) |
| D-83 | Não (revogado em 19/12: flutuar original de 0,25 s) |
| D-84 | Sim: 14 s por linha na fase 1, 2,5 s no fim |
| D-85 | Não (revogado em 19/12: o pilar sobe só por swipe; segurar não sobe) |
| D-86 | Sim, jogáveis |
| D-87 | Sim, nos últimos 10 s |

### Blocos
| Sim | Não |
|---|---|
| D-37 Shen (parada), D-41 Djed (só enigmas), D-43 Ampulheta (só Hora do Sol), D-44 Laje em espiral, D-46 Cartucho selado | D-38, D-39, D-40, D-42, D-45, D-47, D-48, D-49, D-50 |

A laje em espiral é a novidade mais importante: traz a ideia do "lixo" do original para um inimigo de um jogador.
Recusadas: escondem informação (47, 48, 50), repetem magia ou relíquia (38, 39) ou pesam na leitura (40, 42, 45, 49).

### Cartas
| Sim | Não |
|---|---|
| D-51 Água Parada (+25% de parada), D-53 Cinzel (rocha com 6 toques), D-55 Tigela do Vidente, D-56 Sistrum, D-57 Gancho, D-58 Areias Inquietas (corrente vale o dobro, sem parada) | D-52, D-54 (fracas), D-59, D-60 (tiram informação ou o verbo principal) |

### Mecânicas, modos novos e visuais
| ID | Decisão |
|---|---|
| D-61, 62 | Não |
| D-63 | Sim |
| D-64, 65 | Não por ora |
| D-66 a 70 | Não por ora; revisitar depois da Onda 4 |
| D-71, 72, 73, 74, 76, 77 | Sim |
| D-75, 78 | Não por ora |
| D-79 | Infinito, Hora do Sol, Linha de Areia, Duelo contra Apep, Enigmas da Tumba, Tumbas Seladas, Primeiro Pergaminho, Lições do Escriba |
| D-80 | As ondas acima |

## Revisão após ler o estudo inteiro
Mudaram D-01, D-02, D-09, D-23 e D-35: o original oferece velocidade inicial e dificuldade, trata o Stage Clear como campanha, ensina com uma dica por rodada e roda demonstrações no título. Somam-se:
- **Som (D-73, D-34):** um estalo por pedra, cada um mais agudo, mais agudo ainda na corrente; percussão dobra perto do topo.
- **Hora do Sol:** um bipe por segundo no fim e tabela dos 5 melhores.
- **Lições (D-24):** três trilhas, como no original: combos, correntes e corrente com habilidade.

## Cancelado pelo criador (2026-12-17)
D-03 (contagem da parada), D-32 (3-2-1), D-33 (linha que chega), D-71 e D-72 (marcadores de corrente e parada): nenhuma opção aprovável, itens considerados inúteis. Não construir nem propor de novo.

Em 19/12 o criador revogou também D-30 (parada mais longa perto do topo), D-82/D-83 (limpeza longa e flutuar curto) e D-85 (segurar o pilar): a limpeza e a parada voltam à fórmula original (sem 1,5× perto do topo; 0,45 s + 0,05 s por pedra; flutuar 0,25 s) e o pilar direito sobe só por swipe, sem segurar.

Em 19/12 o criador mandou zerar o Anúbis (poder, passiva e 3 itens removidos; refazer do zero): as conquistas fixas caíram de 888 para 870 (−12 de itens, −6 de poder) até decidir se repõem.
No mesmo dia o criador definiu as 4 magias do Anúbis (sistema igual ao de Rá, sem desenhar-para-destruir): Múmia Viajante, Amarras de Linho, Ankh do Retorno e Chamas do Duat; Anúbis voltou a ser jogável.
