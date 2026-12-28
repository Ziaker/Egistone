# Contrato de arremesso

Um contrato diz o que foi **prometido** para um lançamento: em que janelas de tempo cada fase cabe, quando a carta pode
deformar, que limites valem e em que pose ela termina. A ferramenta compara a gravação com ele e aponta o que não bate. Ela
não diz se a animação é boa: quem julga isso é o criador. Contrato violado sai com código 2 em `analyze`, `compare`, `sweep` e
`search`.

```
python -X utf8 ml.py analyze gravacao.json --contract docs/contrato_giro.json
```

Sem contrato, o pilar Contrato fica NAO_AVALIADO e sai da média. O mesmo acontece se o contrato só troca limites, ou se nada
dele pode ser conferido na gravação (por exemplo, ela acaba antes do pouso).

## Convenções

- **Tempo em segundos, contado do instante de soltar** (a última pose na mão). O arraste tem tempo negativo.
- Toda janela é `[começo, fim]`. A folga é **um quadro da gravação**: a 60 FPS, 17 ms para cada lado; a 30, 33 ms.
- Chave que não existe é **erro**, com a lista das que existem. Um nome digitado errado nunca passa em silêncio.
- Tudo é opcional. O que não está escrito não é conferido.

## Campos

| campo | o que é |
|---|---|
| `formato`, `versao` | `"motion-lens.contrato"` e `1` |
| `nome`, `descricao` | texto livre |
| `eixo_vertical` | `"Y"` para poses copiadas do Godot, `"Z"` para as do Blender. Sem ele, vale `"Z"` |
| `fases` | janela de cada fase; a fase medida tem de caber nela |
| `deformacao` | janelas em que a carta pode deformar |
| `limites` | troca limites da ferramenta pelo nome (a lista está em `throw/limits.py`). O que vier por `--limit` manda mais |
| `pose_final` | uma pose, ou uma lista com a de cada slot, na ordem deles |

### `fases`

| fase | começa | acaba |
|---|---|---|
| `arraste` | na primeira amostra gravada | ao soltar |
| `passagem` | ao soltar | `handoff_direction_window_s` depois |
| `voo` | no fim da passagem | quando a carta passa a só se aproximar do slot, na tela |
| `mergulho` | no fim do voo | no contato |
| `contato` | quando a carta encosta | no mesmo instante |
| `assentamento` | no contato | quando ela para de mudar (lugar, rotação e forma) |

O contato é estimado dentro do quadro, pela altura. A carta encostou quando está a menos de 0,1% da largura dela da mesa.

Alerta: `contrato_janela`. Fase que a gravação não mostra inteira vira nota, e não alerta.

### `deformacao`

Três nomes, cada um com uma janela ou uma lista de janelas: `squash` (achatar), `stretch` (esticar) e `smear` (esticar no
sentido do voo). Os nomes são para quem lê: a conta é a mesma, o quanto a carta foge do tamanho dela em qualquer direção.

- **Prometeu, tem de aparecer.** Dentro de cada janela a carta precisa deformar mais de 3%. Se não: `contrato_deformacao`.
- **Fora das janelas, não pode.** Depois de soltar, passar de 3% onde nenhuma janela permite é `deformacao_fora_da_janela`, no
  pilar Higiene. Na mão não se cobra: ali a carta deforma com o dedo.

Sem `deformacao` no contrato, achatar no pouso e esticar no voo são estilo, e nada é cobrado.

### `pose_final`

`pos` são três números, em metros. `base` são nove: os eixos X (largura), Y (altura) e Z (frente) da carta, um depois do outro,
com o tamanho dentro. Na lista, a posição é o número do slot da gravação.

Alerta: `contrato_pose`, quando o lugar, o ângulo ou a borda passam de `final_position_m` ou `final_rotation_deg`. Se a gravação
também declara a pose do slot, o pilar Pouso confere aquela, e este confere a do contrato: se só um reclama, o slot mudou de
lugar em um dos dois arquivos.

## Exemplo: o Giro

É o arquivo `docs/contrato_giro.json`, pronto para usar. É o Giro de 22/12/2026, e as 9 gravações dele em
`tests/dados/giro_jogo.json` o cumprem. Em 23/12 o Giro do jogo foi refeito, e o de hoje **não** cumpre este contrato: um para ele ainda não foi definido.

```json
{
  "formato": "motion-lens.contrato",
  "versao": 1,
  "nome": "Giro",
  "descricao": "O Giro do Magispelll de 22/12/2026, com a chegada Onda, nos tres slots; o Giro refeito em 23/12 nao o cumpre",
  "eixo_vertical": "Y",
  "fases": {
    "passagem": [0.0, 0.05],
    "voo": [0.05, 0.3467],
    "mergulho": [0.05, 0.389],
    "contato": [0.389, 0.389],
    "assentamento": [0.389, 0.6198]
  },
  "deformacao": {
    "smear": [0.0, 0.3467],
    "squash": [0.389, 0.6198]
  },
  "limites": {
    "handoff_direction_deg": 20,
    "handoff_direction_window_s": 0.05,
    "handoff_speed_min": 0.8,
    "handoff_speed_max": 1.25,
    "handoff_shape_per_frame": 0.03,
    "spin_reverse_window_s": 0.08,
    "final_position_m": 0.001,
    "final_rotation_deg": 0.1
  },
  "pose_final": [
    {"pos": [-1.42, 0.04, 0.94], "base": [-1, 0, 0, 0, 0, -1, 0, -1, 0]},
    {"pos": [0.0, 0.04, 0.94], "base": [-1, 0, 0, 0, 0, -1, 0, -1, 0]},
    {"pos": [1.42, 0.04, 0.94], "base": [-1, 0, 0, 0, 0, -1, 0, -1, 0]}
  ]
}
```

De onde vem cada número (jogo de 22/12/2026):

| número | origem |
|---|---|
| passagem até 0,05 | do criador: a direção é cobrada nos primeiros 50 ms |
| voo até 0,3467 | do jogo: `WHIRL = 0.52 / 1.5`, em `throws.gd`. É a duração que o criador pediu e que não muda sem ele |
| contato em 0,389 | do jogo: os 0,3467 do voo mais 0,0423 da queda (`DROP = 0.055 / 1.3`) |
| mergulho de 0,05 a 0,389 | as duas pontas acima: ele começa em qualquer ponto depois da passagem e acaba no contato |
| assentamento até 0,6198 | do jogo: o contato mais 0,2308 do achatamento (`0.30 / 1.3`) |
| `smear` e `squash` | os mesmos instantes: o esticão dura no máximo o voo, e o achatamento começa no contato |
| limites da passagem e do giro | do criador, na lista de limites iniciais do pedido, que ele ainda vai confirmar |
| `final_position_m` e `final_rotation_deg` | a pose do slot é exata, por pedido do criador; 1 mm e 0,1 grau são a folga de medida |
| pose de cada slot | medida nas gravações do jogo; o `1.42` é o `SLOT_X` de `arena.gd` |

O jogo só mexe a carta uma vez por quadro. Por isso as gravações mostram o contato um pouco depois da conta: aos 392 ms a 60 FPS e
aos 409 a 30. A folga de um quadro cobre isso.
