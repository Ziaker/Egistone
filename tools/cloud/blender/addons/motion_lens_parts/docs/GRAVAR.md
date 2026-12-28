# Gravar um arremesso de um jogo Godot

O Motion Lens mede o que o jogador vê. Para isso ele precisa de uma **gravação**: um arquivo JSON com a pose do objeto em
cada quadro, do instante em que o dedo o pega até ele parar no lugar final. Quem grava é `godot/ml_gravador.gd`, um script
só, que serve para qualquer `Node3D` de qualquer jogo feito no Godot 4.4 ou mais novo, com ou sem janela.

- **Magispelll**: já está pronto, é um comando. Veja [Magispelll](#magispelll).
- **Outro jogo, de fora**: um script seu abre o jogo, faz o lançamento e grava. Nada entra na pasta do jogo.
- **Outro jogo, de dentro**: seis chamadas no código que já cuida do dedo.

## De fora do jogo

Copie este script para um arquivo `grava.gd`, em qualquer pasta, e troque as linhas marcadas com `<<<`.

```gdscript
extends SceneTree
## Abre o jogo, faz um lançamento com um dedo de mentira e grava do toque até o pouso.

const Gravador := preload("C:/motion_lens_parts/godot/ml_gravador.gd")   # <<< onde está o Motion Lens


func _initialize() -> void:
	_grava()


func _grava() -> void:
	await process_frame
	root.size = Vector2i(1080, 1920)                        # <<< a tela do jogo: sem janela, o Godot usa uma de 64 x 64
	change_scene_to_file("res://main.tscn")                 # <<< a cena do jogo
	while current_scene == null:
		await process_frame
	var jogo := current_scene
	var carta: Node3D = jogo.get_node("Carta")              # <<< o objeto que voa
	var slot: Node3D = jogo.get_node("Slot")                # <<< onde ele termina
	var rec := Gravador.new(root.get_camera_3d(), Vector2(1.0, 1.43))   # <<< largura e altura do objeto, em metros

	var de := Vector2(360, 1100)                            # <<< de onde o dedo sai, até onde vai e em quanto tempo
	var ate := Vector2(420, 700)
	var dura := 0.15
	rec.finger = de
	jogo.pegar(de)                                          # <<< o que o jogo faz quando o dedo encosta...
	rec.start(carta, "Arremesso_forte_1")
	while rec.time < dura - 0.001:
		await process_frame
		rec.finger = de.lerp(ate, minf(rec.time / dura, 1.0))
		jogo.arrastar(rec.finger)                           # <<< ... quando ele anda...
	jogo.soltar()                                           # <<< ... e quando solta
	rec.release()
	await jogo.pousou                                       # <<< espere o objeto parar
	rec.stop(slot.global_transform)
	rec.save("C:/gravacoes/arremesso.json")                 # <<< o arquivo a criar
	quit()
```

E rode, com os caminhos completos:

```
<godot> --headless --path <pasta do jogo> --fixed-fps 60 --quit-after 3600 --script <pasta>/grava.gd
```

- `--headless`: sem janela e sem som. O movimento é o mesmo.
- `--fixed-fps 60`: cada quadro vale 1/60 s, por mais lento que o computador esteja. O jogo roda o mais depressa que der e o
  mesmo gesto sai sempre igual. Grave também a 30 e a 120 para saber se a animação depende da taxa de quadros.
- `--quit-after 3600`: fecha sozinho depois de 60 s de jogo. Um nome errado para o seu script no meio, e sem isto o Godot
  ficaria aberto para sempre.

O jogo que sorteia coisas precisa de `seed(3)` antes do lançamento, para o mesmo gesto dar sempre o mesmo voo.

## De dentro do jogo

Copie `ml_gravador.gd` para o projeto, ou aponte o `preload` para o caminho completo dele, e guarde o gravador em uma variável
do script (`var rec: Gravador`), não em uma local:

| quando | chame |
|---|---|
| a cena abriu | `rec = Gravador.new(get_viewport().get_camera_3d(), Vector2(1.0, 1.43))` |
| o dedo encostou ou andou | `rec.finger = event.position` |
| o dedo pegou o objeto | `rec.start(carta, "Arremesso_forte_1")`. Um terceiro argumento, opcional, é um dicionário que vai junto com a trilha: `{"slot": 1}` |
| o dedo soltou | `rec.release()` |
| o objeto parou | `rec.stop(slot.global_transform)`. Aceita também um dicionário, com o que só se sabe no fim |
| quando quiser o arquivo | `rec.save("user://arremesso.json")` |

Cada `start()` com um nome novo é uma trilha a mais no mesmo arquivo. Outro `save()` no mesmo arquivo junta as trilhas novas às que
este gravador já pôs nele; em outro arquivo, vão só as novas. Sem trilha nova, `save()` mostra o erro e não toca no arquivo.
`user://` é a pasta `%APPDATA%/Godot/app_userdata/<nome do projeto>`.

## Para a gravação prestar

- **Nome da trilha**: `Grupo_gesto_slot`, com um número no fim, como `Giro_forte_0`. É pelo nome que o Motion Lens sabe quais
  lançamentos comparar entre si. Nome repetido apaga a trilha de antes, e o Godot mostra o erro.
- **O objeto**: o nó que o jogo move na tela. Largura e altura são as dele com escala 1; a escala já vai na pose. Se o jogo
  estica ou enverga um nó de dentro, isso não aparece na pose: conte em `details` (`corpo` e `bend`).
- **Objeto que não é chato** (um vaso, uma pedra): diga isso em `start()`, ou ele será medido como uma folha. O `contorno` são
  pontos nos eixos dele, em metros, com escala 1:

```gdscript
rec.start(vaso, "Vaso_forte_1", {"objeto": {"nome": "vaso", "largura": 0.4, "altura": 0.7, "modo": "volume",
	"contorno": [[-0.2, -0.35, 0], [0.2, -0.35, 0], [0.2, 0.35, 0], [-0.2, 0.35, 0], [0, -0.35, 0.2], [0, 0.35, -0.2]]}})
```

- **Uma trilha de cada vez**: `start()` antes do `stop()` da anterior joga a anterior fora, e o Godot mostra o erro. Dois
  objetos no ar ao mesmo tempo pedem um gravador para cada.
- **O tempo é o do jogo**. Com câmera lenta (`Engine.time_scale`) ou o jogo parado no meio do voo, o jogador viu mais devagar do
  que a gravação conta. O gravador avisa e anota em `tempo_mexido`, e o relatório repete.
- **O dedo**: ponha `finger` antes de `start()`. Faltou em um quadro, a leitura ignora o dedo da trilha inteira. Se não há dedo,
  não mexa em `finger`.
- **Soltar**: chame `release()` junto com o que o jogo faz ao soltar. A última pose do arraste é a de onde o voo parte, e
  errar isso por um quadro inventa um tranco. Se o lançamento não tem arraste, chame `release()` logo depois de `start()`: o
  pilar da passagem fica NAO_AVALIADO.
- **A pose final**: passe em `stop()` a pose exata em que o objeto devia parar, tirada do slot e não do objeto. Sem ela, um
  pouso torto não tem com o que ser comparado.
- **A câmera** pode andar e girar, e tem de ser de perspectiva. A abertura (`fov`) não pode mudar durante a trilha, e a câmera
  dada ao gravador tem de ser a que está na tela do começo ao fim. Se a tela
  treme no impacto, dê a pose sem o tremor, ou ele será medido como movimento do objeto:
  `rec.eye = func() -> Transform3D: return pose_sem_tremor`.
- **Objeto de dois lados**: se o jogo gira o nó meia volta de uma vez para trocar a frente pelo verso, na tela nada girou.
  Diga isso ao gravador no mesmo instante, ou sairá um pulo de 180 graus que ninguém vê:
  `rec.seen = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)`. Pelo verso, a curvatura (`bend`) tem o sinal trocado.
- **O que mais o jogo sabe** de cada quadro entra por uma função do seu script:

```gdscript
rec.details = _detalhes

func _detalhes() -> Dictionary:
	return {"corpo": [corpo.scale.x, corpo.scale.y], "bend": curvatura, "rastro": [rec.line(pontos_do_rastro)]}
```

`rec.line()` recebe os pontos do rastro no mundo e devolve a linha na tela. Sem `rastro`, o Motion Lens não tem como saber se
algo liga duas poses distantes.

## Confira antes de acreditar

`ML` é `python -X utf8 "<pasta de add-ons>/motion_lens_parts/ml.py"`; o resto dos comandos está em `GUIA_IA.md`.

```
ML evidence arremesso.json --out pasta          a folha de quadros e a rota: é este o movimento que o jogo mostra?
ML analyze arremesso.json --details             os alertas; o pilar "Higiene" acusa buraco no tempo e quadro repetido
```

E leia o que o Godot escreveu. As mensagens que começam com `Motion Lens:` dizem o que está errado na gravação: tela de 64 x 64,
câmera sem perspectiva ou que não é a da tela, `start()`, `release()` ou `stop()` fora de ordem, nome repetido, abertura da câmera
que mudou no meio, tempo do jogo parado ou mais lento, `save()` sem trilha nova, arquivo que não deu para salvar (a pasta precisa existir).

## Magispelll

`godot/magispelll_giro.gd` abre o jogo, joga uma lista de gestos com um dedo virtual e grava cada lançamento, com o
puxão que o jogo mediu e o rastro de giz. O jogo só é lido: nada entra na pasta dele nem nas opções salvas.
Os caminhos do jogo e do Godot abaixo são exemplos: troque pelos da sua máquina.

```
ML record --out giro.json --gestures padrao --fps 60 --game "C:/CAMINHO/neo-magispelll" --godot "C:/CAMINHO/Godot_v4.7.2-stable_win64.exe"
```

| `--gestures` | lançamentos | o que traz |
|---|---|---|
| `padrao` | 9 | calmo, médio e rápido nos três slots: os mesmos gestos de `tests/dados/giro_jogo.json` |
| `rapido` | 75 | um pouco de cada família |
| `completo` | 503 | muitos pontos da mão e da mesa, forças de 0 à máxima, todas as direções e os casos difíceis |
| um arquivo | os seus | a lista escrita por `save_gestures` |

Um gesto só seu, em Python:

```python
import sys
sys.path.insert(0, "<pasta de add-ons>")          # a que tem motion_lens_parts dentro
from motion_lens_parts.throw.gestures import Gesture, hand_point, record_game

GAME = "C:/CAMINHO/neo-magispelll"
GODOT = "C:/CAMINHO/Godot_v4.7.2-stable_win64.exe"
g = Gesture("Giro_meu_2", slot=2, start=hand_point(3), end=(700.0, 1300.0), drag_s=0.2)   # o dedo sai da 4ª carta da mão
tracks = record_game([g], "meu.json", GAME, GODOT, fps=60)
```

`Gesture` também tem a pausa antes de soltar (`pause_s`), a mudança de direção no fim (`turn`, `turn_s`), o toque sem arraste
(`tap`) e os outros slots cheios (`full`). A mira é a do jogo: se o gesto não daria no slot pedido, a carta é lançada nele assim
mesmo e a trilha sai com `mira_forcada`. É um voo que o jogador nunca veria: `record` lista os casos e `analyze` avisa em cada um.

Se o jogo der erro de script, faltar um gesto ou um deles não puder ser feito, `record` para com código 3 e mostra o que o Godot
disse. O jogo é gravado sempre com a mesma visão, distância, giro e chegada, para as gravações se compararem; se o criador
tiver salvado outras opções, `record` diz quais, e elas vão em `opcoes_do_criador`.

O comando que ele roda por baixo, para quando for preciso ver o que o Godot diz:

```
<godot> --headless --path <jogo> --fixed-fps 60 --script <motion_lens_parts>/godot/magispelll_giro.gd -- gestos=<lista.json> saida=<gravacao.json>
```

Cada trilha traz ainda `flick` (o puxão que o jogo mediu, de 0 a 1), `drift` e `twirl` (velocidade e giro com que a carta saiu
da mão), `familia` (de que parte da lista o gesto é), `mira_do_jogo` e `pedido` (o próprio gesto).

## O formato `motion-lens.gesto`, versão 2

Quem lê é `throw/track.py`. Metros no mundo e pixels na tela, com o Y da tela crescendo para baixo. Uma `base` são 9 números:
os eixos X, Y e Z, um depois do outro. Campo que não está aqui não atrapalha: o da trilha fica em `track.meta`, o do quadro é
ignorado.

O arquivo:

| campo | o que é |
|---|---|
| `formato`, `versao` | `"motion-lens.gesto"` e `2` |
| `eixo_vertical` | `"Y"` (Godot; é o que vale se faltar) ou `"Z"` (Blender) |
| `tela` | largura e altura em pixels; 1080 x 1920 se faltar |
| `origem` | de que jogo veio |
| `camera` | a câmera parada: `pos`, `base`, `fov` em graus e `fov_eixo`, que diz se o `fov` é da `"largura"` ou da `"altura"` |
| `objeto` | `nome`, `largura` e `altura` com escala 1, e, se ele não for um retângulo, `contorno`: pontos `[x, y, z]` nos eixos dele. `modo` diz como ele estica: `"plano"` (o que vale se faltar) para uma carta, `"volume"` para um objeto que não é chato. Uma trilha pode trazer o seu próprio `objeto` |
| `trilhas` | nome -> trilha |

A trilha:

| campo | o que é |
|---|---|
| `quadros` | a lista de quadros, em ordem |
| `pose_final` | `pos` e `base` exatas em que o objeto devia parar |
| `slot`, `lado_do_slot` | número do slot; e de que lado da tela ele fica: -1, 0 ou 1. Sem eles, saem do nome e da câmera |
| `grupo`, `gesto` | se faltarem, saem do nome |

O quadro:

| campo | obrigatório | o que é |
|---|---|---|
| `t` | sim | segundos, sempre crescendo |
| `pos`, `base` | sim | a pose do objeto no mundo, com o tamanho e o esticão dentro da `base` |
| `fase` | não | `"arraste"` ou `"voo"` (o que vale se faltar). O último `"arraste"` é o instante de soltar |
| `px` | não | o centro na tela; sem ele, sai da câmera |
| `dedo` | não | o dedo na tela |
| `corpo` | não | esticão a mais em X e Y que o jogo aplica por dentro |
| `bend` | não | quanto a carta enverga, em metros: as pontas do lado comprido saem do plano, o meio vai para o outro lado |
| `rastro` | não | linhas na tela, cada uma uma lista de `[x, y]` |
| `camera` | não | a câmera deste quadro, se ela anda |

`px`, `dedo`, `corpo`, `bend` e `camera` só valem se estiverem em todos os quadros da trilha.
