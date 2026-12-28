# Motion Lens 1.2: objeto lançado (PROP_THROW)

Mede um movimento que começa na mão e termina no slot, sem Armature e sem ninguém na frente do Blender.
A ferramenta mede; quem julga o visual é o criador. Qual comando usar para quê está em `README.md`.

## Um julgamento só

A nota, os pilares, os alertas e os defeitos de 1 a 6 saem de `throw/`, os mesmos de `ml.py analyze` e do painel. O
`prop-audit` acrescenta as medidas por fase (`handoff`, `flight`, `spin`, `screen`, `landing`) e o conjunto dos gestos
(`influence`, `set_issues`). No JSON:

- `all_issues`: os alertas, com `canal`, `valor`, `limite`, `causa`, `receita` e `defeito`, e os avisos (`severity` INFO, sem
  peso na nota e sem número de defeito). `resumo` conta os dois em separado: `alertas` e `avisos`.
- `fora_da_nota`: o que as medidas por fase apontaram e o julgamento mediu e não acusou, com o motivo. Exemplo: o primeiro
  quadro anda 0,75 vez a velocidade do gesto porque a mão já vinha freando.
- `limites_da_nota`: os limites que valem para a nota. `limits` são os das medidas por fase.
- `medidas_da_nota`: o que o julgamento mediu, com os nomes dele.

## Comandos

```
blender --background [cena.blend] --factory-startup --python motion_lens_parts/cli.py -- COMANDO
```

| Comando | Para quê |
|---|---|
| `describe` | JSON com comandos, pilares, limites, contrato e formato da gravação |
| `self-test [--rate 30]` | planta 8 tipos de defeito e diz o menor que o medidor enxerga, na taxa pedida |
| `prop-audit --json G.json [--take N]` | analisa gravações |
| `prop-audit --object NOME [--bone OSSO]` | analisa MESH, EMPTY ou osso de nome livre do .blend |
| `prop-compare --before A.json --after B.json` | antes e depois, medida por medida |
| `import-gesture --json G.json [--take N] --save-blend S.blend` | uma cena com todas as cartas, dedo, câmera, slots e marcador SOLTOU, na taxa das gravações (com taxas misturadas, a 60) |
| `import-gesture G.json [--only TRECHO] --save-blend S.blend` | uma cena por lançamento, com o que ela precisa para ser medida de volta |
| `evidence --json A.json [--compare B.json] --out PASTA` | folha, caminhos, curvas e vídeo em 100% e 25% |

`prop-audit` também aceita `--contract`, `--min-score`, `--max-defects`, `--out` (JSON completo) e
`--journal arquivo.jsonl --note "o que mudei"`, que guarda cada rodada e a diferença para a anterior.

Saída: 0 ok; 1 nota ou defeitos fora do pedido; 2 contrato violado; 3 erro de uso ou de dados.

## Regras de medição

- A trilha é cortada no instante de soltar. A última pose do arraste é a primeira do voo.
- As medidas por fase são sempre calculadas a 60 amostras por segundo; 30, 60 e 120 FPS aparecem em `screen.por_fps`.
- Com o dedo parado não existe ângulo de direção: mede-se a saída do repouso.
- O giro usa a normal da carta e o giro no plano dela. O esticão não entra na conta; q e -q são iguais.
- Pilar sem dados fica `NAO_AVALIADO` (nota `null`) e sai da média.
- O alvo e o modo como ele foi escolhido aparecem em todo relatório.
- Os limites e quem os definiu estão em `throw/limits.py` (nota) e `prop_limits.py` (medidas por fase). `limits` no contrato
  troca os das medidas e, quando há um igual na nota, o dela também (`describe` lista os pares em `limite_igual_na_nota`).
- O contrato de arremesso (`docs/CONTRATO_ARREMESSO.md`) cabe no mesmo JSON.
- Sem nenhum pilar do voo medido não há nota geral: higiene dos dados sozinha não vira 100.
- A pose final (`final_pose`) é comparada com a última amostra da gravação, mesmo sem pouso.
- Só `duration`, `phases` e `final_pose` dão nota ao pilar Contrato; as outras chaves configuram a medição.
- `release` no contrato é o quadro do .blend ou, com `--json`, a linha da gravação contando de 0.
- Objeto escondido ou fora da cena ativa é recusado: o Blender não atualiza a animação dele.
- O intervalo analisado junta Actions e NLA da peça, dos pais e dos alvos de constraints, sem as curvas desligadas. Uma curva que se
  repete sem fim (Cycles) ou sai em linha reta depois da última chave, e um driver que lê o quadro, vão até onde a cena vai. Um
  intervalo marcado na Action vale mais que isso.
- A proporção que a peça tem parada (na mão ou no lugar final) é o tamanho dela, não esticão. Crescer só em X e Y também é crescer.
- O tempo parado depois do pouso não entra na nota.
- Na comparação, alerta que só existe de um lado porque o outro não tinha dados sai como `nao medido` (em `prop-compare` e no diário, `defeitos_nao_medidos`), nunca como resolvido.
- O atraso entre dedo e carta só sai em segundos quando o dedo muda de velocidade; senão sai a distância.

## Formato da gravação

`{"nome": [quadro, ...]}`. Cada quadro tem `t`, `pos` e `base` (eixo X, eixo Y, eixo Z; Godot, Y para cima) e pode
ter `fase` ("arraste" ou "voo"), `dedo`, `px`, `corpo`, `bend` e `rastro_px`. Com `px`, a câmera é descoberta
pelos próprios dados.

O formato do gravador (`motion-lens.gesto`, com `trilhas`) também entra: a câmera, a tela, as medidas da peça e a pose do slot
que ele declara valem mais que o que seria deduzido.

## Limites da ferramenta

- As evidências do `cli.py` mostram o movimento, sem rastro, faísca nem giz do jogo.
- Câmera que se move ou troca: a leitura na tela fica `NAO_AVALIADO` e o relatório diz por quê. `import-gesture --json` deixa de fora
  a câmera que anda e avisa em `notes`; o jeito do arquivo solto a traz.
- Gravação abaixo de 60 quadros por segundo traz um aviso: a 30, salto de posição sai como direção ou velocidade,
  salto de rotação sai como giro, e forma só é vista a partir de 6% (a 60, 3%).
- Baseline salva pela 1.0 é comparada com a conta de nota da 1.0; para objeto solto, salve de novo.
- Gravação sem rastro: o relatório diz que ele não foi avaliado. Teletransporte só pesa quando as poses se separam; passo
  grande com as poses ainda se tocando é aviso.
- Movimento só na profundidade, direto para a câmera, não anda na tela e fica sem nota.
