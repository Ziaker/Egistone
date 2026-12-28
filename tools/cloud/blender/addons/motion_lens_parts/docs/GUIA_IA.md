# Motion Lens para a IA: como trabalhar com arremessos

Este guia é para você, IA, que vai mexer na animação de um objeto lançado por um jogador (hoje, a carta do Magispelll).
O criador não precisa abrir nada nem ficar por perto: você grava, mede, olha, muda, compara e só o chama para julgar.

`ML` = `python -X utf8 "<pasta de add-ons>/motion_lens_parts/ml.py"`. Não precisa do Blender. Sem NumPy no sistema, use o
Python de dentro do Blender (`.../Blender 5.2/5.2/python/bin/python.exe`).

## Comece por aqui
```
ML describe                       comandos, pilares, alertas, limites (e quem decidiu cada um), formatos e convenções
ML selftest                       dá para confiar na ferramenta agora? menor defeito visível por canal e alarmes falsos
ML journal show DIARIO.jsonl      o que já foi feito e a última coisa que o criador disse
```
O texto é para ler; `--json` é para processar, e pode ser grande: mande para um arquivo. `--help` em qualquer comando.
Código de saída: 0 nada a relatar, 1 há alertas (em `compare`, algo piorou, apareceu ou ficou sem dados de um dos lados), 2 contrato violado, 3 erro. INFO não
conta, a menos que se peça `--fail-on INFO`.

## O ciclo
1. **Grave o jogo de verdade.** `ML record --gestures padrao --out antes.json`. São 9 gestos: calmo, médio e rápido nos 3
   slots. O jogo é só lido, e ninguém precisa jogar. O caminho dele e o do Godot estão em `ml_maquina.json`.
2. **Meça.** `ML analyze antes.json --details --out pasta --evidence`.
3. **Olhe as imagens.** Nota alta não basta: abra a folha de quadros e a rota, e procure tranco, quina, pulo e mudança de
   forma. A folha existe porque você não assiste a vídeo.
4. **Mude uma coisa só**, a que o pior alerta aponta (`mude:` diz qual, com número).
5. **Grave de novo e compare com os mesmos gestos.** `ML compare antes.json depois.json --out pasta --evidence`. Se algo
   piorou ou apareceu, volte ao passo 4.
6. **Teste muitos gestos.** `ML record --gestures completo --out muitos.json` e `ML sweep --recording muitos.json`. Aqui
   manda o pior caso, não a média. Um gesto que o jogador faz pouco também conta.
7. **Anote.** `ML journal change DIARIO.jsonl "o que mudou e por quê"`. Os outros comandos anotam sozinhos com `--journal`.
8. **Mostre ao criador** a página do `--evidence`, com vídeo e imagens, dizendo o que você conferiu. Se o projeto tem um
   lugar para revisões (no Magispelll, `docs/art-previews/<nome>-<data>/`), use-o como `--out` e abra a página para ele: um
   caminho de arquivo não é revisão. Quando ele responder, guarde as palavras dele: `ML journal verdict DIARIO.jsonl "..."`.

## O que você não pode fazer
- Dizer que ficou aprovado, validado ou bom. A ferramenta mede; quem julga o visual é o criador.
- Trocar um limite calado. `--limit nome=valor` vale só para aquela execução, e a primeira linha do relatório, o JSON
  (`limits_changed`), a página e o diário mostram a troca. Os limites de origem "criador" são os valores iniciais que ele deu;
  os de origem "ferramenta" foram medidos nas gravações. Nenhum foi confirmado por ele ainda (`confirmed`).
- Mudar a duração do voo, o estilo ou o número de voltas por conta própria.
- Escrever por cima da receita ou da Action original: toda correção sai em cópia.

## Como ler um alerta
`ALTO  tranco_para_tras [direcao] voo+1: Direcao muda 124 graus ...`

- **voo+1** é o primeiro quadro depois de soltar; "ao soltar" é a última pose na mão; "arraste-1" é antes disso.
- O **canal** entre colchetes diz qual curva mexer.
- `causa` diz por que isso costuma acontecer e `mude`, o que mudar. Vêm no `--details` e no JSON (`cause`, `change`).
- **INFO** é aviso: vale ler, não pesa na nota. "Reflexo de X" quer dizer que o alerta some quando você resolver X. Um
  acontecimento pesa uma vez só, pela leitura mais grave dele. `own_score` guarda a gravidade que o próprio alerta teria.
- **NAO_AVALIADO** quer dizer que faltou dado, e o motivo vem junto. Não é nota 100 nem zero. Sem nenhum pilar do movimento
  medido, não há nota geral.
- **Quadro estragado** (repetido ou sem tamanho, até 50 ms) é contado na higiene. Os outros pilares medem o movimento com ele
  refeito entre os vizinhos; parada ou sumiço mais longo fica como está, porque o jogador vê.
- **Sem câmera nem `px`**, a passagem é medida no mundo, e a profundidade muda o rumo e a velocidade sem ninguém ver: por isso
  `quebra_de_direcao`, `velocidade_solta_do_gesto` e `tranco_de_aceleracao` viram aviso. O recuo e os pulos continuam pesando.
  Ritmo e trajetória saem em metros, e a leitura na tela fica sem dados.
- **A 30 FPS** falta informação entre dois quadros: um recuo curto pode sumir ou mudar a nota em até uns 8 pontos. O relatório
  avisa. Para julgar a passagem, grave a 60.
- **"nota:"** diz o que não deu para medir, ou o que há de estranho na gravação: mira forçada, tempo parado, pose sem alvo.

## Mudar o movimento sem mexer no código do jogo
A **receita** é o lançamento em forma de curvas, separado de onde a carta sai e de onde chega (`docs/RECEITA.md`). A do
Giro de 22/12/2026 está em `docs/giro_do_jogo.json`. Tudo aqui roda sem abrir o jogo, em segundos; só a busca demora, até 5 minutos
(mude com `--seconds`, e não a deixe em um comando que é encerrado antes disso):
```
ML fit gravacao.json --out receita.json                    tira a receita de gravações do jogo e diz o erro dela
ML sweep --recipe receita.json                             lança com 75 gestos (completo: 503) e mostra os piores
ML play --recipe receita.json --gestures padrao --out voos.json      vira gravação, para analyze, compare e evidence
ML search --recipe receita.json --out candidata.json       procura ajustes pequenos que diminuem os alertas
```
O `fit` conhece o Giro, cujo voo dura 0,3467 s e cuja queda até a mesa dura 0,0423 s. Para outro lançamento, diga as duas durações, com
`--flight-s` e `--fall-s`. O arquivo de `--out` nunca pode ser um dos de entrada.

A busca nunca muda o original, fica perto dele e não mexe na duração, nas voltas, no lado nem no pouso. O que sai dela é
uma candidata, e o texto diz em quantos gestos ela melhorou e em quantos piorou, também nos que a busca não usou. Compare com o
original, olhe as imagens e só então mostre ao criador. O jogo lê a mesma receita com
`godot/ml_lancamento.gd`.

**A receita guardada é a do Giro de 22/12/2026**, com a carta colada no dedo. Em 23/12 o Giro do jogo foi refeito e a carta passou a
ficar presa na mão, cedendo só um pouco ao puxão. `play`, `search` e `sweep --recipe` ainda imitam o de 22/12. Para saber
como está o Giro de hoje, grave o jogo: `ML record` e depois `ML sweep --recording`.

## Quando o criador manda um vídeo de referência
```
ML video referencia.mp4 --out pasta                      quanto dura cada desenho, o ciclo, os rasgos, as pausas e a página
ML video referencia.mp4 --with meu.mp4 --out pasta       depois de animar: o seu ritmo contra o dela
```
Leia a ficha antes de animar: ela diz em que desenho cai o rasgo e quantos quadros dura cada pose. O que cada palavra quer dizer está em
`docs/VIDEO.md`. Ritmo igual não é pose igual: olhe os desenhos na página.

## Outro jogo, outro objeto
`godot/ml_gravador.gd` grava qualquer Node3D de qualquer projeto Godot 4.4 ou mais novo (`docs/GRAVAR.md`). O que ele grava entra direto em
`analyze`, `compare`, `evidence` e `sweep`. Regras próprias de um lançamento (janelas, limites, pose final) vão em um
contrato: `docs/CONTRATO_ARREMESSO.md`.

## Quando abrir o Blender
Só para editar curvas à mão, medir um objeto que já está em uma cena ou ver a gravação em 3D:
`blender --background --factory-startup [cena.blend] --python motion_lens_parts/cli.py -- <comando>`
```
prop-audit --json gravacao.json --out medidas.json         a mesma nota do analyze, com as medidas por fase e os seis defeitos
prop-audit --object NOME                                   mede um objeto da cena, com a mesma régua
import-gesture gravacao.json --save-blend cena.blend       a gravação vira cena: carta, dedo, câmera e slots
export-gesture --target NOME --out gravacao.json           a animação da cena vira gravação, para analyze e compare
recipe-to-blend receita.json --save-blend curvas.blend     a receita vira Actions editáveis, com uma prévia por slot
recipe-from-blend --out receita.json                       as Actions editadas viram receita de novo
torn-smear --target NOME --bones OSSO --out pasta          a parte rápida vira lascas rasgadas por 1/30 s (docs/SMEAR.md)
```
A lista inteira, com qual comando usar para quê, está em `README.md`; o formato do `prop-audit`, em `docs/PROP_THROW.md`.
Personagens continuam como na 1.0.
