# Apep: um bicho vivo tirado de uma pintura

![Apep no topo da torre](apep.jpg)

**Aprovada em 2026-12-24, com 20% menos opacidade.** Está no jogo: `scripts/fx/apep_alarm.gd` (movimento), `apep_head.gd` (cabeça), `apep_body`,
`apep_head`, `apep_dark` e `apep_sheet.gdshader`; arte em `assets/art/apep/`. A arte sai de `tools/art/apep_from_painting.py`.

**Obra:** [Cat Killing a Serpent, tumba de Inherkhau](https://www.metmuseum.org/art/collection/search/548564), cópia de Charles K. Wilkinson (MET
30.4.1, CC0).

**Serve para:** cobras, cordas, caudas, faixas, vinhas, tentáculos e qualquer cabeça pintada que precise abrir a boca.

## Pele que se repete

1. Marcar à mão uns 27 pontos no meio do corpo pintado e passar uma curva por eles.
2. Ler a pintura em linhas perpendiculares à curva. O corpo curvo vira uma tira reta.
3. Achar em cada coluna a borda das costas e a da barriga, suavizar e esticar tudo para 128 px de altura.
4. Tirar as manchas largas da foto (diferença para a mediana, bem borrada), sem tocar nas pintas.
5. Fechar a tira em anel: emendar as pontas pela linha em que elas menos diferem ("quilting"), não por uma mistura, que borraria as pintas.

## Corpo

Uma linha de pontos vira uma fita de triângulos. `UV.x` corre pelo comprimento, então a pele **desliza** e parece rastejar. `UV.y` vai das costas à
barriga, e a cor de cada vértice guarda para que lado fica a barriga. Com isso o sombreador finge um corpo redondo: luz de um lado, sombra em
dois degraus, riscos que contornam a forma e linha de tinta irregular na borda. O corpo incha de leve ao longo do comprimento.

As curvas têm 6 (pescoço), 8 (volta do pilar) ou 13 (laços) pontos de controle, calculados a cada quadro. A emenda da pele fica presa num ponto fixo da linha (`origin`), senão as pintas
correm quando a linha cresce.

## Cabeça

Dois recortes da mesma pintura: cabeça e queixo, separados pela linha do lábio. O queixo gira em torno da junta (`HINGE`). Entre os dois, um
polígono preenche a boca: do lábio até o mesmo lábio já girado. Presas são sabres de marfim que crescem com a abertura. O queixo guarda uma
ponta redonda atrás da junta, escondida pela cabeça, para não abrir fresta. O pescoço some em transparência sobre o corpo.

## Vida

- **Bote:** recua por 0,2 s, avança em 0,06 s, volta devagar; dura 0,62 s. O seguinte começa de 1,0 a 1,9 s depois do início do anterior, sempre
  sorteado.
- **Língua:** uma batida de 0,55 s, a cada 1,6 a 3,4 s (0,8 a 2,0 s no topo).
- **Olhar:** a cabeça inclina para a pedra mais alta e escolhe o pilar do lado dela.
- **Peso:** areia cai quando a volta do corpo bate no pilar.
- **Sombra:** cópia em riscos, deslocada 10 × 14 px na cabeça e no pescoço e 9 × 12 px na volta do pilar.

## Erros que apareceram

- Pescoço com corte seco no alto: ele passou a nascer do escuro pela mesma retícula.
- Laço cortado reto pela parede do poço: a curva inteira, com o balanço, tem de caber entre 137 e 583 px.
- Cabeça sobre uma pedra: com pedra na coluna do canto, ela fica no pilar e a língua encurta.
- No templo os laços sumiam: resolvido com a folha 3D (ver [README](README.md)).
