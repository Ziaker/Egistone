# Receitas visuais

Como foram feitos os três avisos de pilha alta de 2026-12-24, para usar as mesmas técnicas em outros visuais. Pedido do criador: "guarde em
documentos a forma como criou eles para implementação em outras questões futuras".

| Receita | O que ensina | Onde está |
|---|---|---|
| [Apep](apep.md) | Bicho vivo feito de uma pintura: corpo que se dobra, cabeça recortada, boca que abre | **No jogo** (`scripts/fx/apep_alarm.gd`) |
| [Os olhos](olhos.md) | Mexer na pedra que já está na tela: pálpebras, brasa, areia escorrendo de uma marca | Aqui, com o código; o protótipo saiu da pasta |
| [Simum](simum.md) | Tempestade: bolas de poeira que rolam, céu trocado, parede que passa por trás das montanhas | Aqui, com o código; o protótipo saiu da pasta |

As fichas dos Olhos e do Simum trazem o código completo. As imagens prontas e o encaixe que o protótipo usava continuam no histórico do Git:
`git show 4f54430:prototypes/pilha-alta/mount.gd` (a lista sai com `git ls-tree -r --name-only 4f54430 prototypes/pilha-alta`).

## O método, na ordem

1. **Partir da história do jogo.** A pergunta foi "o que a pilha alta significa no Egistone?". Respostas do GDD §1: Apep empurra as pedras; os deuses
   dormem em cabeças de pedra; a areia avança sobre o templo. Cada resposta virou uma opção.
2. **Achar uma obra real, em domínio público**, no tamanho de impressão, no site do museu. A textura, a cor e o traço vêm dela. O que a obra não tem
   (o interior da boca, a pálpebra) é desenhado por cima com a tinta dela.
3. **Preparar a arte por programa** (Python, OpenCV, SciPy). Assim qualquer ajuste refaz tudo, sem retoque à mão.
4. **Montar dentro da partida real**, nunca numa cena solta. Os defeitos só aparecem com o HUD, os pilares e os mapas de verdade.
5. **Um estado por passo.** O efeito recebe só o número do passo (0 a 3) e chega nele com movimento próprio. Nada no efeito conhece a regra.
6. **Filmar com roteiro** (`tools/debug/film.py`), olhar quadro a quadro e só então fotografar os nove pilares, os seis mapas, a noite, o celular
   20:9 e o modo de menos movimento.

## Técnicas que servem para qualquer efeito

**Camadas da partida.** O Nilo pintado fica na camada −10. As pedras e os pilares são 3D. A camada −6 desenha atrás das pedras; a 3 desenha sobre os
pilares e por baixo do HUD, que é a 5. A camada da frente acompanha a câmera da partida no balanço, na aproximação e na inclinação dos impactos:
`_follow()` em `scripts/fx/apep_alarm.gd`. Só com o balanço, o desenho escorrega sobre o pilar a cada corrente grande.

**Mapas em 3D.** Deserto é só pintura. Nilo é pintura no alto, com rio, cais e barcos em 3D que tapam a camada −6 de uns 530 px para baixo. Pirâmide,
vila, templo e oásis são construídos em 3D e tapam a camada inteira. Neles o efeito é desenhado
num `SubViewport` e mostrado numa folha em `z = -0,75`, entre o mapa e as pedras. A câmera olha de fora do eixo, então a folha precisa ser maior e
descer: `longe = (CAM_D + Z_MAP - z) / CAM_D`, tamanho × `longe`, meio em `EYE_Y + (meio - EYE_Y) * longe`. Sem isso o desenho fica alguns pixels
fora do lugar. A imagem do `SubViewport` já vem multiplicada pelo alfa: dividir antes de usar. E o 3D mistura as cores em luz linear: uma tinta escura a 80% sobre um céu claro fica bem mais lavada ali do que num mapa
pintado. O sombreador da folha refaz a conta da mistura em 2D (`behind` é o brilho médio do mapa). Código em `scripts/fx/apep_sheet.gdshader`.

**Opacidade de um conjunto.** Baixar o alfa de cada peça deixa uma aparecer através da outra. Tudo entra num `CanvasGroup` e só o `self_modulate.a`
dele muda (o `modulate` passa para os filhos e estraga o resultado). Dentro do grupo o sombreador não enxerga a tela já pintada e a mistura
`blend_mul` só alcança o próprio grupo: efeito que lê ou multiplica a tela fica fora dele.

**Retícula do jogo.** Pontos a 45°, célula de 9 px, raio `0,8 * sqrt(g)`. Qualquer coisa que nasce do escuro do alto usa a mesma grade, senão os
pontos não casam com os da faixa do HUD. Código em `scripts/fx/apep_dusk.gdshaderinc`.

**Traço de gravura.** Sombra em dois degraus, como aguada, e por cima riscos cuja largura cresce com a sombra:
`risco = abs(fract(u) - 0,5) * 2` comparado com a espessura. O `u` segue a forma (o corpo, o globo do olho), e um grão quebra a borda.

**Movimento com peso.** Mola amortecida em vez de curva pronta: `v += ((alvo - x) * k - v * d) * dt; x += v * dt`, em passos de no máximo 8 ms.
Pesado e lento: `k` 14 a 26, `d` 5,6 a 7,5. Bote ou susto: `k` 260, `d` 22.

**Noite.** Multiplicar a tinta por um lilás (`0,60 0,60 0,86`), nunca o que é luz (brasa, olho que brilha).

**Nada na frente das pedras.** O efeito recebe a altura da pedra mais alta de cada coluna e recua quando há pedra ao lado.

**Menos movimento e efeitos de ambiente.** Com menos movimento os passos continuam, sem balanço, piscada nem vento. Sem efeitos de ambiente, sai a
areia solta.

**Primeira vez que aparece.** Sombreador novo trava o jogo na estreia. Se o arquivo estiver em `scripts/fx/`, o loading já o prepara; quando ele
desenha algo além de retângulos, acrescentar as formas em `SHAPES` de `scripts/transitions/warmup.gd`. O que fica dentro de um `CanvasGroup` é preparado
à parte: o nome entra também em `IN_GROUP`. Para conferir, ler `Performance.PIPELINE_COMPILATIONS_CANVAS` depois do loading e a cada passo do efeito: o
número não pode subir.

**Conferir sempre:** a areia sobre a seta de subir (mesma cor), cortes retos onde o desenho acaba, o Djed (topo mais baixo, anéis mais largos que o
pilar), foto tirada no meio de uma piscada.

## Custo medido

Placa RTX 2050, tela de 720×1280, no topo da torre, só a parte da placa de vídeo, por quadro. Sem aviso novo: 1,7 ms. Olhos: 1,8. Apep: 2,2 (medida
no protótipo, sem o grupo de opacidade). Simum: 2,7. Nada disso foi medido em celular.

## Areia solta

Usada pelas três. No jogo está em `scripts/fx/loose_sand.gd`: `puff(quantos, retângulo, velocidade, espalhamento, vida, tamanho, cor)` solta grãos e
`tick(dt)` os move. Cada grão é um risco na direção em que voa.
