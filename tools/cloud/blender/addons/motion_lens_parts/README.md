# Motion Lens 2.0

Mede, cria, edita e empacota animação: de personagens, dentro do Blender, e de arremessos (o gesto do jogador e o voo do objeto como um movimento
só), com ou sem o Blender aberto. Desenha o smear rasgado de uma animação que já existe e lê o ritmo de um vídeo de referência.

**É uma IA lendo isto?** Comece por aqui, sem abrir nada:
```
python -X utf8 motion_lens_parts/ml.py describe     o que ela mede, os comandos, os limites e quem decidiu cada um
python -X utf8 motion_lens_parts/ml.py guide        como trabalhar com ela, do jogo gravado à página para o criador
blender --background --factory-startup --python motion_lens_parts/cli.py -- v2-describe
```
Leia também [docs/AGENTES_MOTION_LENS.md](docs/AGENTES_MOTION_LENS.md) (guia completo de todos os módulos e comandos 2.0 para agentes).

| Onde | O que é |
|---|---|
| `ml.py` | arremessos pela linha de comando: gravar o jogo, medir, comparar, varrer, buscar |
| `cli.py` | o que precisa do Blender: personagens, objetos de uma cena, gestos e receitas em Actions |
| painel Motion Lens, na barra lateral do View3D | o mesmo, com interface |
| `docs/GUIA_IA.md` | o ciclo de trabalho da IA para arremessos |
| `docs/IA_2_0.md` | resumo rápido do fluxo 100% IA-first (2.0) |
| `docs/AGENTES_MOTION_LENS.md` | **manual completo para agentes**: para que serve cada módulo/comando 2.0, quando usar, flags e playbooks |
| `docs/SQUASH_STRETCH.md` | reconhecer e criar squash & stretch |
| `docs/PRINCIPIOS.md` | medir antecipação, continuidade, pausas, arcos, linha de ação, silhueta e ação secundária |
| `docs/GRAVAR.md` | gravar qualquer objeto de um jogo Godot |
| `docs/RECEITA.md` | o lançamento em curvas, que o jogo toca |
| `docs/CONTRATO_ARREMESSO.md` | janelas, limites e pose final de um lançamento |
| `docs/SMEAR.md` | o smear rasgado: a parte rápida vira lascas por um instante, com as medidas do vídeo de referência |
| `docs/VIDEO.md` | ler o ritmo de um vídeo de referência e conferir o seu contra ele |
| `godot/` | gravador, roteiro do Magispelll e leitor de receitas |
| `tests/run_all.py` | todas as suítes |

## Qual comando usar

A nota de um arremesso é uma só: `ml.py analyze`, `cli.py prop-audit` e o painel usam o mesmo julgamento (`throw/`). Muda o
que cada um precisa e o que ele devolve. `BL` = `blender --background --factory-startup [cena.blend] --python motion_lens_parts/cli.py --`.

| Quero | Comando | Blender |
|---|---|---|
| medir uma gravação | `ml.py analyze G.json --details` | não |
| gravar o jogo; ver muitos gestos; buscar ajustes; diário | `ml.py record`, `sweep`, `search`, `journal` | não |
| o ritmo de um vídeo, desenho por desenho; o seu vídeo contra a referência | `ml.py video REF.mp4 [--with MEU.mp4] --out PASTA` | não |
| comparar antes e depois, alerta por alerta | `ml.py compare A.json B.json` | não |
| as medidas por fase, os seis defeitos do criador numerados e um portão (`--min-score`, `--max-defects`) | `BL prop-audit --json G.json --out M.json` | sim |
| medir um objeto ou osso de uma cena | `BL prop-audit --object NOME [--bone OSSO]` | sim |
| comparar antes e depois, medida por medida | `BL prop-compare --before A.json --after B.json` | sim |
| a página para o criador, com vídeo e imagens | `ml.py analyze G.json --out PASTA --evidence` | não |
| folha, caminhos, curvas e vídeo em arquivos soltos, com a arte da carta | `BL evidence --json G.json --out PASTA --front F.png` | sim |
| a gravação em cena: uma cena por lançamento | `BL import-gesture G.json --save-blend S.blend` | sim |
| a gravação em cena: todas as cartas juntas, soltas no mesmo quadro | `BL import-gesture --json G.json --save-blend S.blend` | sim |
| saber se o medidor enxerga | `ml.py selftest`, ou `BL self-test --rate 30` para outra taxa | não / sim |
| auditar um personagem | `BL audit` | sim |
| reconhecer squash & stretch; criar a partir do movimento; tirar | `BL squash-audit`, `squash-create`, `squash-clear` | sim |
| medir os outros princípios de animação, em uma ou em todas as Actions | `BL principles-audit [--all-actions]`, `principles-describe` | sim |
| smear rasgado, com fotos e contornos | `BL torn-smear --target RIG --bones OSSO --out PASTA --save-blend S.blend` | sim |

O código de saída não é igual nos dois: em `ml.py`, 1 quer dizer que há alertas; em `cli.py`, 1 só sai quando a nota ou os
defeitos passam do que foi pedido. Nos dois, 2 é contrato violado e 3 é erro.

Em personagem, os limiares valem para um corpo de 1,72 m a 24 q/s, e a análise os ajusta ao tamanho do rig e ao FPS da cena. Um
ciclo no lugar é julgado, no perfil Locomoção, como se o chão passasse sob os pés. Se os pés nunca chegam ao Chao Z, Contatos fica sem nota.

O botão Analisar mede sempre do zero; o Auto-Live reaproveita o que não mudou. Em Edit Mode ou Rest Position a análise é
recusada. Sem `--profile`, `audit` e `save-baseline` usam o perfil da cena, como o painel. O `min_overall_score` do contrato vale
para a nota do movimento, sem o pilar Contrato, e chave que o contrato não conhece vira nota no relatório.

Folhas, fantasmas e sobreposição usam os quadros do campo Frames que a animação tem; se nenhum cai nela, até 11 espalhados. A pose de
um vídeo sai de `tools/extract_video_pose.py` (Python com `opencv-python` e `mediapipe`; o modelo de 30 MB desce na primeira vez).
Na comparação, o osso que só uma das duas Actions anima fica em repouso na outra.

A ferramenta mede, alerta e desenha o smear. Quem julga o visual é o criador.
