# Squash & stretch

Reconhece a técnica em uma animação pronta e cria a deformação a partir do movimento. `BL` = `blender --background
--factory-startup cena.blend --python motion_lens_parts/cli.py --`.

```
BL squash-audit  --target NOME [--bone OSSO] [--pose] [--rest Q] [--max-alerts N] [--out A.json]
BL squash-create --target NOME [--strength 0.6] [--accent Q] [--loop] [--out P.json] [--save-blend N.blend]
BL squash-create --target NOME --plan P.json --save-blend N.blend      com as batidas do arquivo editadas
BL squash-clear  [--target NOME] [--save-blend N.blend]
BL squash-describe                                                     papéis, limites, estilo e medidas da referência
```

## O ciclo de trabalho

1. `squash-audit`. Leia `eventos` (o que há), `alertas` (o que está errado) e `falta` (batida, saída ou voo sem deformação).
2. `squash-create` com `--out`. A malha e as chaves não mudam: a deformação é um modificador, e `squash-clear` desfaz tudo.
3. Olhe os quadros. Para mudar um momento só, edite a batida em `P.json` e crie de novo com `--plan`.
4. O criador escolhe a força. A ferramenta mede; não aprova visual.

## O que ela reconhece

| Papel | O que é |
|---|---|
| `preparacao` | amassa antes de sair |
| `esticao` | estica na direção do movimento |
| `impacto` | amassa ao tocar ou parar |
| `rebote`, `assentamento` | passa do repouso e volta, cada vez menor |
| `acento` | deforma sem deslocamento: emoção ou destaque |

`quanto` é a razão no eixo (1,3 estica 30%; 0,6 fica com 60%) e `lado`, a dos outros lados. Vale para escala, osso, shape key ou
malha, porque ela mede os vértices que aparecem. Peça com menos de 15% de espessura é medida como plana.

Alertas: `volume`, `eixo_torto`, `amassa_tarde`, `amassa_cedo`, `nao_volta`, `borracha`. Um personagem articulado dobra mais do que
estica: nesses quadros nada é marcado, e `quadros_de_dobra` diz quantos são. Meça por parte (o nome de uma malha, ou `--bone`) ou a
pose inteira, com `--pose`.

O alerta antigo `escala`, do `audit`, não acusa mais escala de osso com a forma de um squash (um eixo deforma, os lados compensam
por igual, ou um lado só em peça plana), que dura até 0,6 s e volta ao repouso. Eixos desencontrados continuam acusados. Se o
contrato declarar uma janela de `smear` ou `stretch` para o osso, só a janela vale.

## As batidas

```json
{"tipo": "contato", "quadro": 57, "eixo": [0, 0, 1], "amassa": 0.65, "inclina": [0, 0]}
```

- `tipo`: `contato` (bate ou para seco), `chegada` (freia em pouco tempo), `saida` (dispara do repouso) ou `acento`.
- `quadro`: o do toque, da saída ou, no acento, o do salto.
- `eixo`: aponta para longe do apoio. O lado de trás fica parado.
- `amassa`: quanto sobra no eixo. 1 não amassa.
- `inclina`: quanto o topo vai para o lado, com a base plantada. Sai sozinho em quem corre rente ao chão.

O esticão do voo não é batida: segue a velocidade. A soma nunca atravessa o chão, que é achado sozinho ou dado em `--floor`.
`P.json` traz também a matriz 3x4 de cada quadro, em eixos do Blender e do Godot, para tocar no jogo sem o Blender. Ela tem
cisalhamento: use como `Transform3D`, sem separar em rotação e escala.

## De onde vêm os números

Medidos quadro a quadro em "Billy Character Demo - It's Showtime!" (Zenless Zone Zero, 60 fps), de 18,0 a 27,5 s e de 33,0 a 38,5 s.

| Medida | Valor | Onde |
|---|---|---|
| amassa antes de saltar | 0,41 da altura, 1,35 da largura, em 5 quadros, e segura 3 | coração |
| salta | 1,39 da altura por 3 quadros, um rebote só | coração |
| estica na queda | altura por largura de 1,64 | cabelo |
| achata ao parar | 0,80, uns 6 quadros depois da parada | cabelo |
| desloca o corpo | 7 a 9 quadros, passa do ponto e assenta em uns 10 | cabeça |

O corpo do Billy não muda de escala: ele se encolhe e se abre pela pose. Quem deforma de verdade é o coração, e o cabelo pela inércia.
A inclinação rente ao chão, os limites dos alertas e a curva entre velocidade e esticão são ajustes da ferramenta, não do vídeo;
todos aparecem em `squash-describe` e aceitam `--style '{"inclina": 0.5}'`.
