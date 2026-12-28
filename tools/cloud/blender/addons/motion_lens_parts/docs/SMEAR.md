# Smear rasgado

No instante mais rápido, a parte some e vira lascas no arco que ela percorreu: tufos com pontas dos dois lados, vazio entre eles e
um fio fino por fora. Nos quadros vizinhos ela está inteira, com uma aba de dentes na borda de trás, do tamanho do que ela ainda anda
ali. O resto do personagem fica intacto.

Cor, largura e caminho não se informam: saem do próprio desenho, visto pela câmera da cena, com o material, o UV, a cor pintada, a cor do
objeto e a luz que a parte tem. Serve para desenho plano, malha 3D e objeto sem ossos.

Os tempos contam em 1/30 s e os comprimentos em tamanhos da parte. Por isso a mesma animação dá um rasgo do mesmo tamanho em qualquer
taxa: a 24 e a 30 quadros por segundo o borrão dura um quadro; a 60, dois.

## Usar
```
BL = blender --background --factory-startup CENA.blend --python motion_lens_parts/cli.py --

BL torn-smear --target Rig --action Golpe --bones Braco --out pasta --save-blend cena_smear.blend
BL torn-smear --target Rig --bones "Braco, Cauda=Cauda1+Cauda2" --out pasta    a cauda é uma parte só, feita de dois ossos
BL torn-smear --target Carta --frames 12,19 --out pasta                        objeto sem ossos: a parte é ele inteiro, com os filhos
BL torn-smear --target Rig --bones Braco --style "long=0.5, slits=3" --out pasta
```
| Opção | O que faz |
|---|---|
| `--bones A,B` | as partes que borram; cada osso leva os filhos, e `Nome=Osso1+Osso2` junta ossos numa parte só |
| `--frames 12,19` | os quadros em que o borrão começa; sem ela, o mais rápido de cada arrancada |
| `--min-sweep 0.4` | quanto a parte precisa andar em 1/30 s, em tamanhos dela, para borrar |
| `--seed 1` | outro número, outro desenho de rasgo; o mesmo número repete o mesmo desenho |
| `--style "nome=valor"` | troca medidas do rasgo (tabela abaixo) |
| `--out PASTA` | uma foto `smear_NNNN.png` de cada quadro em volta do borrão e `smear.json`, com os contornos |
| `--save-blend` | grava uma cena nova com o smear, nunca por cima da que está aberta; sem ela, nada é gravado |

No painel **Golpe, Exagero & Smear**, escolha a forma **Rasgado**; as opções são as mesmas. Os campos Inicio, Fim, Passo e Velocidade minima
são das outras ferramentas da caixa e não valem para o Rasgado. Em Python: `motion_lens.create_torn_smear()` e
`motion_lens.clear_torn_smear()`, que leem as opções da cena.

**Olhe as fotos**, as que o resultado lista em `photos`: na pasta podem ter ficado as de uma vez anterior. O resultado do comando diz em que quadros cada parte borrou (`parts`) e quanto ela andou, mas não se ficou bom. Se o
desenho não agradar, tente outro `--seed` antes de mexer nas medidas. Ele também lista os ossos sem malha (`missing_bones`), os quadros
pedidos em que nada anda (`ignored_frames`), os cortes de câmera (`camera_cuts`) e, em cada parte, os quadros em que ela corre de perfil para
a câmera e por isso fica inteira (`edge_on`) e aqueles em que some atrás de outra sem deixar lasca (`covered`).

## O que entra em cada parte
- As faces que seguem o osso pedido e os filhos dele, mais do que todos os outros ossos juntos.
- Os objetos presos a esses ossos: filhos deles ou ligados por Child Of, Copy Transforms, Copy Location ou Armature. A arma que a mão larga
  no meio do golpe deixa de entrar quando a restrição cai abaixo de meia influência.
- Só o que o render mostra naquele quadro. Se a mão aberta vira punho por visibilidade com chave, o rasgo sai da que está à vista.
- Num objeto que entra inteiro, também o que os modificadores criam: Booleano, Remesh, Geometry Nodes.
- Partes vizinhas que andam como um corpo só no borrão rasgam como uma: num pulo ou numa investida o boneco inteiro vira um rasgo, e não um
  por membro. No resultado e no `smear.json` ela leva os nomes de todas, como `Cabeca+Tronco`.

## Que quadros borram
- Conta toda a animação que leva o alvo: a Action dele, as faixas da NLA, o pai que o carrega e os alvos das restrições. Uma curva que se repete
  sem fim (Cycles) ou sai em linha reta depois da última chave, e um driver que lê o quadro, vão até onde a cena vai.
- A parte encolhida a menos de 2% do tamanho dela, como a carta que nasce de escala zero, conta como se ainda não estivesse ali.
- Sem `--frames`: o instante mais rápido de cada arrancada. Dois borrões da mesma parte ficam a pelo menos 3/30 s um do outro.
- Sem `--frames`, a parte não some na primeira imagem da animação ou da cena nem na última, nem quando acaba de aparecer ou vai desaparecer.
  O que está fora do intervalo da cena, como uma pose T no quadro 0, não entra no caminho.
- Troca de câmera por marcador, ou a câmera que pula com chave sem interpolação, é corte: não conta como movimento, e o rasgo não passa de
  uma tomada para a outra. Cada tomada vale como uma animação à parte.
- A parte que passa pela câmera, ou chega mais perto que o corte dela (Clip Start), conta como fora de vista dali em diante.
- Partes que arrancam com menos de 1/30 s de diferença borram juntas, nos quadros da mais rápida: o corpo não fica pela metade.
- Com `--frames`: a parte que quase não anda no quadro pedido (menos de 0,15) fica inteira nele.
- Onde duas partes se cruzam, a mais perto da câmera sai inteira, e a de trás perde as lascas que cairiam por cima. Se sobrariam só cacos,
  a de trás some naquele quadro sem deixar lasca. Uma parte bem maior que as da frente, como um tronco atrás de um braço, perde linhas mas não some.
- Nos quadros vizinhos, só tem aba a parte que deixou lascas e que ainda corre quase tanto quanto a mais rápida (80%). Num corpo que
  arranca inteiro, todas têm; num corredor, só a perna da frente, como no vídeo.

## A forma do rasgo
- Quem corre de um lado para o outro deixa tufos no caminho e um fio fino do lado que anda mais, da cor da ponta que o deixou. Se anda
  inteiro quase por igual, como uma carta no ar, o fio fica do lado de fora da curva.
- A aba fica atrás do próprio corpo e acaba onde entra por trás dele: a da cabeça não cai por cima do peito.
- Uma ponta de outra cor, como uma luva, colore a ponta dos tufos; se ela é alta o bastante, tem tufos só dela.
- Quem gira no lugar, como um bastão, rasga para os dois lados.
- Quem gira na profundidade, como uma pirueta ou uma porta, rasga de um extremo ao outro a que chega, sem fio.
- Quem cresce ou encolhe no lugar, como um soco que vem de frente, rasga em raios para todos os lados.
- O que é fino de través do movimento, como uma flecha ou uma lança de ponta, dá só lascas, sem fio.

## Quando a parte quase some no meio do golpe
- Braço ou perna que aponta para a câmera: o desenho sai do instante em que ele aparece, e o rasgo abre em leque, da junta à ponta. Os
  tufos correm pelo meio do membro e o fio, pela quina de fora.
- Se a ponta cruza a junta na tela, não há leque: o rasgo é uma faixa reta, da altura do que aparece.
- Carta ou outra parte chata que passa de perfil: borra o caminho todo, com a arte de quando ela aparece.
- O que fica de perfil o tempo todo não tem o que rasgar: continua inteiro, e o comando avisa.

## As medidas
Saíram do vídeo que o criador mandou em 24/12/2026. Um "tique" é 1/30 s; um "tamanho" é o maior lado da parte.

| Nome | Valor | Unidade | O que é |
|---|---|---|---|
| `hold` | 1 | tiques | quanto tempo o borrão fica na tela |
| `span` | 0.8 | tiques | os tufos vão deste tanto antes a este tanto depois do meio do borrão |
| `reach` | 0.95 | tiques | o mesmo para o fio de fora, que passa um pouco dos tufos |
| `tuft` | 0.52 | tamanhos | um tufo a cada tanto de caminho; caminho curto dá faixas empilhadas em vez de tufos |
| `gap` | 0.42 | fração | parte do caminho que fica vazia entre os tufos |
| `pitch` | 0.085 | tamanhos | de uma ponta a outra, nas pontas curtas |
| `long` | 0.34 | tamanhos | comprimento das pontas longas |
| `short` | 0.1 | tamanhos | comprimento das pontas curtas |
| `slits` | 2.4 | por tamanho | fendas que cortam o tufo de lado |
| `crescent` | 0.05 | tamanhos | grossura do fio de fora; 0 tira o fio |
| `flare` | 0.06 | tamanhos | quanto as pontas do fio abrem para fora, em média |
| `fringe` | 0.65 | fração | aba dos quadros vizinhos: quanto ela mede do que a borda ainda anda ali |
| `fringe_max` | 0.5 | tamanhos | a aba nunca passa disto |
| `fringe_least` | 0.12 | tamanhos por tique | parte que anda menos que isto no quadro vizinho não tem aba |
| `fringe_pitch` | 0.04 | tamanhos | de um dente a outro, na aba |

## O que ele muda na cena
- As lascas são objetos da coleção `ML_Exaggeration`, visíveis só nos quadros delas.
- A parte some por um modificador Mask, ligado só nos quadros do borrão. As chaves e a malha não mudam.
- Criar de novo troca o que havia no mesmo alvo. Se o comando falha, o smear de antes fica como estava.
- Limpar devolve tudo como estava: `clear_torn_smear("Rig")` limpa um alvo, e sem o nome, todos.
- Cada alvo tem o seu. Renomear o personagem não perde o smear, e a cópia dele não mexe no do original. Um objeto que já está no smear de
  outro alvo é recusado, com o nome do dono: uma espada na mão, por exemplo, ou borra com o personagem ou sozinha.
- Com várias cenas no arquivo, as lascas só aparecem naquelas em que o alvo está. Nas camadas de render, cada lasca entra, recorta (Holdout) ou
  fica de fora como o objeto de onde saiu: a da espada pode aparecer numa camada em que o corpo não está.

## Levar para fora do Blender
`smear.json` tem o que é preciso para desenhar o smear com outro traço:
- `hide`: por parte, os quadros em que ela não aparece.
- `polygons`: cada contorno, com `frames`, `part`, `kind` (`tufo`, `fio` ou `franja`, que é a aba), `material` e `points`, em coordenadas
  do mundo. Em cada quadro, desenhe na ordem da lista, que vai do mais longe para o mais perto da câmera: a lasca de mais de um material vem inteira
  no que cobre mais área e, por cima, os pedaços dos outros.

Um motor que tem o desenho quadro a quadro não precisa do Blender: `motion_lens_parts/smear/` só usa NumPy.
```python
import numpy
from motion_lens_parts.smear.style import Style
from motion_lens_parts.smear.sweep import Path, Silhouette
from motion_lens_parts.smear import tear

# tiques: instantes igualmente espaçados, com 0 no meio do borrão. pontos: na tela, (instantes, pontos, 2), com y PARA CIMA
path = Path(tiques, pontos)
cut = Silhouette(path, profundidade, triangulos, cor_de_cada_triangulo, 0.5, 0.5)
for lasca in tear.burst(numpy.random.default_rng(1), Style(), cut):
    contorno = tear.ring(lasca.points())
```
Se na sua tela y cresce para baixo, como no Godot, troque o sinal dele na entrada e nos contornos que saem. Para a aba, faça o mesmo com 0 no quadro vizinho e o caminho de −1 a +1, e chame `tear.fringe`. Várias partes no mesmo quadro passam
juntas por `tear.settle`, da mais perto para a mais longe. As que andam como um corpo só, que `sweep.as_one` aponta, viram antes uma parte.

## Limites
- O desenho é feito para a câmera da cena. Se a câmera ou a animação mudar, crie de novo. Sem câmera, vale a vista de frente.
- A malha não pode mudar de número de vértices durante a Action.
- Só malha: curva, texto, Grease Pencil e instância de coleção precisam virar malha antes. Instâncias de Geometry Nodes pedem um Realize Instances no
  fim dos nós: num objeto que entra inteiro o comando recusa e avisa; numa parte de ossos, elas ficariam na tela durante o borrão.
- A malha que segue ossos só perde as faces deles: o que um modificador cria sem herdar os grupos de vértices, como um Remesh, não some.
- Textura procedural pelas coordenadas Object ou Generated muda de lugar na lasca, que se espalha pelo arco: use UV ou cor pintada.
- O que aparece no render precisa estar ligado também na vista: o Blender não calcula a pose do que está desligado nela.
- Desenho recortado por transparência, como um sprite num plano: o rasgo segue a borda da malha, não a do recorte. Use uma malha com o
  contorno do desenho.
- Num ciclo, a emenda não é vista: o primeiro e o último quadro não contam como pico. Se o golpe cair ali, repita o ciclo na Action.
- A lasca é plana e olha para a câmera: num corpo 3D, ela pega a luz média da parte, não o sombreado de cada ponto. Um material de um
  lado só, transparente ou com contorno próprio aparece nela como está.
- A ferramenta não diz se o smear ficou bom. Quem julga o visual é o criador.
