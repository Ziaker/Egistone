# A receita de lançamento

Uma receita é um lançamento **sem começo nem fim fixos**: guarda só a forma do movimento, em curvas curtas, e o jogo a toca
a partir de qualquer mão, com qualquer direção, força e rotação. A carta sai com o que trazia da mão, a receita toma conta aos
poucos, e ela termina exatamente na pose do slot. É um arquivo JSON pequeno, feito para gente e IA mexerem.

| arquivo | para quê |
|---|---|
| `docs/giro_do_jogo.json` | a receita do Giro do Magispelll de 22/12/2026, tirada de 15 gravações dele; o de 23/12 é outro |
| `godot/ml_lancamento.gd` | toca uma receita dentro do jogo; uma classe só, sem depender de mais nada |
| `throw/recipe.py` | faz as mesmas contas em Python, com `check()`, que diz em português o que estiver errado no arquivo |
| `throw/recipe_fit.py` | tira uma receita de gravações do jogo (`ml.py fit`) |
| `throw/recipe_blender.py` | leva a receita para Actions editáveis do Blender e traz de volta |

## Convenções

- **u** é a fração do voo: 0 ao soltar, 1 quando ele acaba. O voo dura `voo_s` segundos: `u = t / voo_s`.
- **Tela** em pixels: x para a direita, y para baixo. O tamanho dela está em `cena.tela`.
- **Mundo** em metros, com o eixo de `cena.eixo_vertical` para cima (`"Y"`, como no Godot).
- **Eixos da carta**: X é a largura, Y a altura e Z sai da frente dela.
- **Lado**: -1 = a volta sai pela esquerda da tela, 1 = pela direita. As curvas são escritas para o lado direito e o esquerdo é
  o espelho.
- Ângulos em graus, menos a velocidade do giro na mão, que vem em radianos por segundo, como no Godot.

## O arquivo, campo a campo

| campo | o que é | no Giro de 22/12/2026 |
|---|---|---|
| `formato`, `versao` | sempre `"motion-lens.lancamento"` e `1`; um leitor recusa versão maior que a dele | |
| `nome` | como o lançamento se chama | `"Giro"` |
| `voo_s` | duração do voo, em segundos, sem a queda | 0,3467 |
| `lado.gesto_minimo` | quanto o puxão tem de ir para o lado (0 a 1) para ele escolher o lado | 0,12 |
| `lado.por_slot` | lado de cada slot quando o puxão não escolhe | -1, 1, 1 |
| `voltas` | faixas `[força mínima, voltas inteiras]`; vale a última que a força alcança | 1 volta; 2 a partir de 0,55 |
| `borda.limite_px` | até onde o centro da carta pode ir, contado do meio da tela | 430 |
| `borda.folga` | um número por slot: por quanto dividir o espaço livre para achar o pico da volta | 1,183, 1,242, 1,159 |
| `borda.minimo_px` | pico que a volta tem mesmo sem espaço nenhum | 42 |
| `borda.trava` | `true` = a volta também encolhe até nenhum ponto da rota passar do limite por causa dela | `false` |
| `ritmo_cheio_px_s` | velocidade na tela, em px/s, a partir da qual o esticão é o da curva inteira | 5000 |
| `inicio.velocidade` | em que fração do voo a velocidade que a carta trazia da mão se desfaz | 1 (o voo todo) |
| `inicio.giro` | o mesmo, para a velocidade do giro | 1 |
| `inicio.inclinacao` | o mesmo, para a velocidade da inclinação (o jogo não a entregava) | 0,3 |
| `inicio.esticao`, `inicio.curvatura` | o mesmo, para a forma que ela tinha na mão | 0,3 |
| `pouso.altura_m` | altura, sobre o slot, em que o voo acaba e a queda começa | 1 |
| `pouso.queda_s` | quanto a queda dura; ela é reta e em velocidade constante | 0,0423 |
| `pouso.assenta_s` | quanto a carta leva para se desachatar depois do contato | 0,2308 |
| `pouso.achata_x`, `pouso.achata_y` | duas curvas: o que somar ao esticão X e Y no assentamento, de u = 0 (contato) a 1 | 0,40 e 0,28 no contato |
| `slots` | a forma do movimento para cada slot: as curvas `calmo` e `forte` | três: esquerda, meio, direita |
| `cena` | onde a receita foi tirada: `tela`, `camera`, `carta` (largura e altura, em metros) e a pose final de cada um dos `slots` | |

Em `cena`, `base` são os três eixos (X, Y e Z) em sequência, nove números, já com a escala. A câmera tem `pos`, `base` (direita,
cima, para trás) e `fov`, a abertura em graus na largura ou na altura, como diz `fov_eixo`. O jogo não precisa da `cena`: ele
usa a câmera e os slots dele, e só lê de lá a tela e a abertura. O Python usa tudo, para tocar a receita sem o jogo.

Os pixels da receita são sempre os de `cena.tela`, com 1080 no lado menor quando ela sai do `fit`. Se o jogo tem outra tela, ela vai em
`cena.tela_do_jogo`: é nos pixels dela que o jogo mede `vel`, e `ml_lancamento.gd` faz a conversão. Sem esse campo, as duas são a mesma.

### As curvas

`slots[i].calmo` traz as onze curvas para a força 0. `slots[i].forte` traz só as que mudam na força 1. No meio, o valor é
`calmo + (forte - calmo) × força`: é o mesmo movimento, sem trocar de animação.

| curva | vai de | o que faz |
|---|---|---|
| `progresso` | 0 a 1 | o caminho da mão ao slot, na tela, e a rotação da mão para a pose do slot |
| `distancia` | 0 a 1 | a distância da câmera, por fora do caminho, e o tamanho que se vê |
| `giro` | 0 a 1 | as voltas inteiras no plano da carta |
| `virada` | 0 a 1 | a meia volta que a deixa de costas |
| `desvio_x` | 0 a 0 | quanto a volta abre para o lado, em px; negativo cruza para o outro |
| `desvio_y` | 0 a 0 | quanto ela sobe (negativo) ou desce, em px |
| `inclina_x`, `inclina_y` | 0 a 0 | inclinação em volta da direita e do alto da câmera, em graus |
| `tamanho` | 0 a 0 | quanto ela cresce para quem olha: 0,28 = 28% maior |
| `esticao` | 0 a 0 | quanto ela se alonga no sentido em que voa: 0,30 = 30%, com o ritmo cheio |
| `curvatura` | 0 a 0 | quanto ela enverga: o topo e a base saem do plano `0,67 × valor` metros, e o meio, `-0,33 × valor` |

Cada curva é uma lista de chaves `[u, valor, inclinação antes, inclinação depois]`, em ordem de `u`, da primeira em 0 à última em
1. A inclinação é quanto o valor muda por voo inteiro. Entre duas chaves `a` e `b`, com `h = b.u - a.u`, `x = (u - a.u) / h` e
`y = 1 - x`, a curva é uma cúbica de Hermite:

    valor = a.valor·(1 + 2x)·y² + a.depois·h·x·y² + b.valor·x²·(3 - 2x) - b.antes·h·x²·y

É a mesma curva de uma F-Curve Bezier do Blender com as alças a 1/3 do intervalo, por isso a ida e a volta não perdem nada.

Regras, todas conferidas por `check()`: toda curva começa em 0, senão a carta pularia ao soltar. As que vão de 0 a 0 terminam em 0;
nas que vão de 0 a 1 só a forma conta, e o fim é sempre levado a 1. `progresso`, `giro`, `virada`, os dois desvios e as duas inclinações
começam com inclinação 0, para não mudar a velocidade que a carta traz da mão. `progresso`, `distancia` e os dois desvios
terminam com inclinação 0, para entregá-la na velocidade da queda.

## O que o jogo entrega no instante de soltar

| o quê | no GDScript | no Python (`Start`) | no Magispelll |
|---|---|---|---|
| lugar, rotação e tamanho | `from`, um Transform3D | `pos`, `rot` (w, x, y, z), `size` | `card.global_transform` |
| velocidade na tela, px/s (no jogo, os pixels dele; no Python, os de `cena.tela`) | `"vel"` | `vel` | `card.drift` |
| velocidade do giro, rad/s, nos eixos da carta | `"spin"` | `spin` | `Vector3(0, 0, card.twirl)` |
| o puxão: direção na tela e força de 0 a 1 | `"flick"` | `flick` | o `flick` de `release()` |
| esticão X e Y que ela tinha na mão | `"corpo"` | `corpo` | `card.body.scale` |
| curvatura que ela tinha na mão | `"bend"` | `bend` | `card.bend()` |

No Python o mundo é o do Blender, com Z para cima, tanto no `Start` quanto nas poses que `recipe.py` devolve: o ponto (x, y, z)
do Godot vira (x, -z, y), ou `camera.Y_TO_Z @ p`. `Start.from_track` já faz isso.

O que faltar vale parado e sem forma. `vel` e `flick` são coisas diferentes: `vel` é da carta, e a saída continua dela; `flick` é do
dedo, e escolhe força, lado e voltas. O Magispelll alisa `drift` e `twirl` por uns quatro quadros (`Card.follow`), e o
`Start.from_track` mede uma gravação do mesmo jeito.

## A conta

Quem usa `ml_lancamento.gd` ou `recipe.py` não precisa disto. É para quem quer conferir ou escrever outro leitor.

**Funções.** `C(nome)` é a curva misturada pela força; nas de 0 a 1, dividida pelo valor misturado do fim.

    liso(x)      = x²·(3 - 2x), com x preso entre 0 e 1
    sai(u, j)    = j·x·(1 - x)², com x = u/j preso em 1      quem sai com velocidade 1 e para em j
    chega(u)     = u²·(u - 1)                                quem chega ao fim com velocidade 1
    resta(u, j)  = 1 - liso(u/j)                             de 1 a 0 em j

**Tela.** Com a abertura na largura, `metade = tan(fov/2)`; na altura, multiplique por largura/altura. Um ponto nos eixos da câmera
(x para a direita, y para cima, z para trás) está à distância `d = -z`, e lá 1 metro vale `k = (largura/2) / (metade·d)` pixels:
`px = (largura/2 + x·k, altura/2 - y·k)`. A volta é a mesma conta ao contrário.

**Pontas.** A carta sai de `p0`, à distância `d0`. O voo a entrega em `E`, que é o slot mais `altura_m` para cima: `p1` e `d1`. A queda
desce a `altura_m / queda_s` metros por segundo; `v1` é essa velocidade em `E` vista na tela, e `afunda`, quanto ela muda a
distância, as duas por voo inteiro (vezes `voo_s`). `v0 = vel·voo_s`, no jogo vezes o lado menor de `tela` sobre o de `tela_do_jogo`. O jogo mede `v1` andando 1 ms de queda, e o leitor também.

**Rota**, na tela, e a distância por fora dela:

    caminho  = p0 + (p1 - p0)·C(progresso) + v0·sai(u, inicio.velocidade) + v1·chega(u)
    rota     = caminho + (lado·sala·C(desvio_x), C(desvio_y))
    distância = d0 + (d1 - d0)·C(distancia) + afunda·chega(u)

**Sala** é quanto da volta cabe na tela, de 0 a 1. Com `pico` = maior valor de `C(desvio_x)` em u = 1/32, 2/32, ... 31/32 (sem pico, a sala
é 1):

    livre  = limite_px - lado·((p0.x + p1.x)/2 - largura/2) - 0,15·inicio.velocidade·max(lado·v0.x, 0)
    sala   = max(livre / folga do slot, minimo_px) / pico, no máximo 1

Com a `trava`, em cada um dos 31 pontos em que `C(desvio_x)` é positivo a sala também fica no máximo em
`(L - lado·(caminho.x - largura/2)) / C(desvio_x)`, onde `L` é o maior entre `limite_px` e `lado·(p0.x - largura/2)`, e nunca é negativa.

**Rotação**, da direita para a esquerda, como quaternions: `R(eixo, graus)`.

    destino = pose do slot · R(Y, -180·lado)                              ela sai com a frente para o jogador
    mão     = pose na mão · exp(spin·(1, 1, 0)·voo_s·sai(u, inicio.inclinacao))
    segue   = mão · [C(progresso) do caminho mais curto da pose na mão até o destino]
    giro    = R(Z, -lado·360·voltas·C(giro) + graus(spin.z)·voo_s·sai(u, inicio.giro))
    virada  = R(Y, 180·lado·C(virada))
    rotação = R(alto da câmera, lado·C(inclina_y)) · R(direita da câmera, C(inclina_x)) · segue · giro · virada

**Tamanho.** O que se vê é a escala dividida pela distância: `v = (v da mão + (v do slot - v da mão)·C(distancia))·(1 + C(tamanho))`,
e a escala no mundo é `v·distância`. Assim o tamanho na tela muda liso, por mais que a carta se afaste.

**Esticão no sentido do voo.** Com a rota em u - 0,01 e u + 0,01 (presos em 0 e 1): `ritmo` é a distância na tela entre os dois dividida por
`0,02·voo_s`, e `sentido`, a direção de um ao outro no mundo. Então `longo = 1 + C(esticao)·min(ritmo / ritmo_cheio_px_s, 1)` e
`fino = 1/√longo`, e cada um dos eixos X e Y da carta vira `eixo·fino + sentido·(sentido·eixo)·(longo - fino)`. O Z não muda.

**Forma por dentro.** `corpo = 1 + (corpo da mão - 1)·resta(u, inicio.esticao)` e `bend = bend da mão·resta(u, inicio.curvatura) + C(curvatura)`.

**Queda e pouso.** Depois de `voo_s`, em linha reta de `E` até o slot durante `queda_s`, já com a rotação e o tamanho finais. Do
contato em diante ela fica no slot, com `corpo = 1 + (achata_x, achata_y)` durante `assenta_s`.

## No jogo

Copie `godot/ml_lancamento.gd` e a receita para o projeto. Em qualquer jogo Godot 4.4 ou mais novo:

```gdscript
extends Node3D

const Lancamento := preload("res://ml_lancamento.gd")

var giro := Lancamento.read("res://giro_do_jogo.json")    # uma vez só, ao abrir o jogo


## "mao": o que a carta trazia do dedo, como na tabela: vel, spin, flick, corpo e bend.
func lancar(carta: Node3D, slot: int, destino: Transform3D, mao: Dictionary) -> void:
	var camera := get_viewport().get_camera_3d().global_transform    # sem o tremor, se houver
	var voo := Lancamento.new(giro, slot, carta.global_transform, destino, camera, mao)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		var p := voo.at(t)
		carta.global_transform = p["xf"]    # lugar, rotação, tamanho e esticão no sentido do voo
		carta.set_meta("corpo", p["corpo"])    # troque por quem estica a carta por dentro
		carta.set_meta("bend", p["bend"]), 0.0, voo.total, voo.total)    # e por quem a enverga
	await tween.finished
```

`voo.flight` é quando o voo acaba, `voo.touch` quando ela encosta na mesa (hora do som, do tremor e da onda) e `voo.total` quando para
de se mexer. Os três contam do instante de soltar.

**Só para o jogo de 22/12/2026.** Em 23/12 o lançamento do jogador passou para `Throws._whirl`, com outra conta, e `_swing` ficou com a
Besta: não cole o que segue no jogo de hoje.

No Magispelll daquele dia eram dois trechos a mais em `Throws._swing` (`throws.gd`), sem apagar nada. Valem para as cartas do jogador na chegada
Onda, que é a do `pouso` desta receita; a Besta e as outras chegadas seguem no código de hoje, e o giz, as faíscas e os sons também.
`giro` é lido uma vez, em `Throws`: `var giro := MLLancamento.read("res://giro_do_jogo.json")`.

```gdscript
	# logo antes de "var run"
	var fly: MLLancamento = null
	if mine and landing == 1:
		fly = MLLancamento.new(giro, slot, from, to, view, {"vel": _push(card), "spin": Vector3(0, 0, card.twirl), "flick": flick,
			"corpo": Vector2(body.x, body.y), "bend": bent})
		pose = func(t: float) -> Transform3D: return fly.at(t * fly.flight)["xf"]
```

```gdscript
		# dentro de "run", logo depois da linha de "bend"
		if fly != null:
			var now := fly.at(t * fly.flight)
			card.stretch(now["corpo"].x, now["corpo"].y)
			card.param("bend", now["bend"])
```

`_slam` continua dali, na mesma velocidade, e cuida da queda e do pouso. Se a receita mudar `voo_s`, o tween tem de durar `fly.flight`
em vez de `WHIRL`.

## Mudar a receita

- **No arquivo.** Mude um número e toque: `python ml.py sweep --recipe receita.json` diz em segundos o que acontece em 75 gestos. Trabalhe em
  uma cópia.
- **No Blender.** `recipe_to_actions(receita)` cria uma Action por slot, com um canal por curva; mexa nas chaves e nas alças e
  `actions_to_recipe(...)` traz de volta. `bake_preview(receita, slot, início)` mostra o lançamento em uma carta. Os três estão no
  painel ("Arremesso: gesto + voo": Abrir receita, Assar previa, Salvar receita) e na linha de comando:
  `cli.py -- recipe-to-blend receita.json --save-blend receita.blend` e `cli.py -- recipe-from-blend --out nova.json`.
- **Por busca.** `python ml.py search --recipe receita.json --out candidata.json` procura ajustes pequenos que diminuem os alertas.

| para mudar | mexa em |
|---|---|
| o tamanho e a forma da volta | `desvio_x` e `desvio_y` do slot |
| a hora em que ela acelera | `progresso`, e `distancia` junto |
| o giro mais cedo ou mais tarde | as chaves de `giro`; o número de voltas é `voltas` |
| a hora em que ela mostra as costas | `virada` |
| quanto o gesto manda na saída | `inicio.velocidade` e `inicio.giro` |
| a diferença entre soltar parada e puxar forte | as curvas de `forte` |
| a volta que empurra a carta para fora da tela | `borda.trava` |

## O quanto ela imita o jogo

**Vale para o Giro de 22/12/2026.** Em 23/12 o Giro do jogo foi refeito, com outra conta, e a receita guardada não é mais a dele. O de hoje se
mede pela gravação do jogo (`docs/GRAVAR.md`).

A receita do Giro foi tirada das 15 gravações de `tests/dados/giro_varios_gestos.json` e conferida contra 503 lançamentos do jogo de
verdade, a 60 quadros por segundo, que ela nunca viu, do primeiro quadro do voo até o contato. A carta tem uns 220 px de largura.

| maior diferença de cada lançamento | mediana | 95% ficam abaixo de | pior |
|---|---|---|---|
| lugar na tela | 1,0 px | 1,2 px | 1,3 px |
| rotação | 0,76 grau | 0,76 grau | 0,76 grau |
| tamanho | 0,3% | 0,3% | 0,3% |
| esticão | 0,5% | 1,0% | 1,5% |
| curvatura | 0,005 | 0,006 | 0,006 |

O que ela não imita é o arredondamento de quadro: o jogo só começa a queda no quadro seguinte ao fim do voo. A 60 por segundo são 3 ms
de atraso e até 10 px de diferença em dois quadros da queda; tirando o atraso, a queda e o pouso são iguais.

O que é do jogo, e a receita repete de propósito: em 82 dos 503 lançamentos o centro da carta passa de 430 px do meio da tela, e parte
dela sai pela borda; em 59 deles é a volta que a empurra para fora. `borda.trava` impede isso, mas ligá-la muda o Giro.
