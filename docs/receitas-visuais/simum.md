# Simum: uma tempestade de areia

![O Simum no topo da torre](simum.jpg)

**Não escolhido; o protótipo foi apagado em 2026-12-24.** O código completo está no fim desta página; as imagens prontas continuam no Git
(`4f54430:prototypes/pilha-alta/art/`). Vídeos: [dia](../art-previews/pilha-alta-3-opcoes-2026-12-24/video/3_dia.mp4) e
[noite](../art-previews/pilha-alta-3-opcoes-2026-12-24/video/3_noite.mp4).

**Obra:** [Approach of the Simoon](https://www.clevelandart.org/art/2012.263), David Roberts e Louis Haghe, 1849 (Cleveland 2012.263, CC0). A forma da
parede segue uma [haboob](https://glossary.ametsoc.org/wiki/Haboob) de verdade: lóbulos sobre lóbulos que sobem e rolam.

**Serve para:** poderes de Set, chegada de um chefe, fumaça, nuvens, espuma, troca de clima e qualquer massa que engole o cenário.

## Bola de poeira que rola de verdade

1. Em Python, somar esferas sobre uma esfera de raio 1 em três tamanhos: 30 grandes (raio 0,30 a 0,46), 170 médias (0,095 a 0,185) e 700 pequenas
   (0,035 a 0,075). Guardar a direção da superfície e a altura num quadrado de
   512 px que se dobra em esfera (octaedro), com borda repetida para não aparecer costura.
2. No sombreador, cada bola é um quadrado. Para cada pixel, três passos encontram a superfície, a rotação gira a textura e a luz é calculada de novo.
   A bola **rola**, em vez de a imagem girar.
3. A luz vira seis tons tirados da litografia, com o grão do lápis na divisa, riscos na sombra e contorno mais grosso do lado escuro.
4. Para nascer e morrer, ela se desfaz em grãos, primeiro nos buracos. Nunca some por transparência.

## A parede

Um `MultiMesh` com 104 bolas; as mais velhas são desenhadas atrás. Cada uma nasce no pé, sobe rolando e se desfaz no alto. Um corpo escuro no fundo
fecha as frestas. Posições espalhadas pela proporção áurea (`fposmod(n * 0,61803, 1)`), sem buraco nem repetição visível.

| | Calmo | 3ª fileira | 2ª fileira | Topo |
|---|---|---|---|---|
| Alto da parede (px) | 372 | 256 | 172 | 20 |
| Pé da parede (px) | 392 | 384 | 424 | 760 |
| Tamanho da bola (px) | 15 | 27 | 46 | 80 |
| Vento (px/s) | 6 | 12 | 26 | 44 |

Chega andando e sai numa rajada para a direita.

## Passar por trás das montanhas

A linha das montanhas e das pirâmides foi lida da própria pintura do Nilo (`skyline()`): dois números por coluna. O sombreador corta a tempestade nessa
linha e depois a deixa transbordar: primeiro os morros, depois as pirâmides, que se afogam em manchas a partir do alto, e só então o rio.

## Resto da cena

- **Céu:** a litografia entra sobre o céu do jogo, emendada nos lados com mistura larga para as aguadas e estreita para o grão.
- **Rio:** perde a luz e reflete a parede em riscos horizontais.
- **Vento:** linhas claras e escuras, finas nas pontas, sempre atrás das pedras.
- **Pilares:** escurecem de cima para baixo e recebem bolas próprias, que nunca entram no campo das pedras.
- **Mapas em 3D:** um véu de poeira e uma segunda parede, com 118 bolas, na folha entre o mapa e as pedras.

## Erros que apareceram

- Pé da nuvem duro sobre a água: as bolas passaram a se juntar a partir de grãos soltos, e o corpo termina numa faixa arrastada pelo vento.
- Buraco no alto à esquerda: o vento levava as bolas embora. Elas nascem mais à esquerda, e as que saem voltam pelo outro lado.
- No templo a tempestade só aparecia por uma fresta: daí a segunda parede.
- É a mais pesada das três (2,7 ms no computador). Para celular, começar cortando o número de bolas.

## Código

As imagens saem da litografia
([2012.263_print.jpg](https://openaccess-cdn.clevelandart.org/2012.263/2012.263_print.jpg), salva como `simoon.jpg`) com o programa do fim da
página: `python PROGRAMA.py PASTA_DA_FOTO`. Ele grava em `art/`, ao lado do programa. `skyline()` lê também a pintura do Nilo do jogo,
`assets/ui/nilo/bg_game.webp`, dois níveis acima do programa: salvá-lo em `tools/art/`, ou acertar esse caminho.

O encaixe no jogo é o da ficha dos [Olhos](olhos.md), também sem `_group()`: `simum_luz` multiplica o que já está na tela para escurecer os pilares, e
dentro de um grupo não alcançaria nada. O campo `flash` não é usado aqui. O que muda:

- **Mapas em 3D:** `mid` é o `SubViewport` da folha entre o mapa e as pedras (`_build_sheet` e `_fit_sheet` em `scripts/fx/apep_alarm.gd`); nos outros
  fica vazio. Preencher `mid` **antes** de chamar `setup()`, que cria nele o véu e a segunda parede.
- **Quando a folha aparece:** trocar `out > 0.0` por `gone < 1.0`, e a `opacity` da folha por 1,0.
- **Loading:** as bolas são um `MultiMeshInstance2D`, e `_draw_shape` de `scripts/transitions/warmup.gd` não tem essa forma. Criar uma, com um
  `MultiMesh` pequeno e dados próprios, e ligá-la a `simum_poeira` em `SHAPES`; sem isso a tempestade pode travar o jogo na estreia.

### `simum.gd`

```gdscript
extends Node
## Option 3, the simoom. "The rising stack is the sand advancing over the temple" (GDD, section 1): as the tower grows, the storm of David
## Roberts's "Approach of the Simoon" (1849) comes from the horizon. First behind the hills, then over the pyramids, then into the temple.

const Mount := preload("res://prototypes/pilha-alta/mount.gd")
const Grains := preload("res://prototypes/pilha-alta/graos.gd")
const SAND := Color("f2c88a")


## A crowd of rolling balls of dust, oldest behind.
class Dust extends MultiMeshInstance2D:
	const N_AGE := 0
	var list: Array = []               # [age, life, x, y, r, seed, roll, spin, shade, worn]
	var left := 60.0                   # where the first ones are born
	var mat: ShaderMaterial

	func start(n: int, ball: Texture2D, grain: Texture2D, ridge: Texture2D) -> void:
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_2D
		multimesh.use_custom_data = true
		multimesh.mesh = q
		multimesh.instance_count = n
		multimesh.visible_instance_count = 0
		mat = ShaderMaterial.new()
		mat.shader = load("res://prototypes/pilha-alta/simum_poeira.gdshader")
		mat.set_shader_parameter("ball", ball)
		mat.set_shader_parameter("grain", grain)
		mat.set_shader_parameter("ridge", ridge)
		material = mat

	func show_all() -> void:
		list.sort_custom(func(a, b): return a[0] > b[0])
		var i := 0
		for p in list:
			if p[9] >= 1.0 or p[4] < 1.0:
				continue
			multimesh.set_instance_transform_2d(i, Transform2D(0.0, Vector2.ONE * p[4], 0.0, Vector2(p[2], p[3])))
			multimesh.set_instance_custom_data(i, Color(p[6], p[5], p[8], p[9]))
			i += 1
		multimesh.visible_instance_count = i


# one value for each step: calm, third row, second row, brim
const TOP := [372.0, 256.0, 172.0, 20.0]
const BASE := [392.0, 384.0, 424.0, 760.0]
const SIZE := [15.0, 27.0, 46.0, 80.0]
const LIFE := [3.2, 3.6, 4.4, 5.2]
const DRIFT := [6.0, 12.0, 26.0, 44.0]
# the second wall, between a 3D map and the stones: it only comes with the second row
const NEAR_TOP := [470.0, 440.0, 236.0, 20.0]
const NEAR_BASE := [500.0, 500.0, 520.0, 760.0]
const VEIL := [0.0, 0.42, 0.61, 1.0]          # how much of the 3D map the dust in the air hides

var game
var mid: SubViewport                       # between a 3D map and the stones, if the map needs it
var veil: ColorRect
var close: Dust
var wall: Dust
var pillars: Dust
var air: ColorRect
var shade: ColorRect
var lines: ColorRect
var sand: Node2D
var air_mat: ShaderMaterial
var t := 0.0
var lv := 0.0                          # how near the storm is, 0..3, in small steps
var over := 0.0
var gone := 1.0                        # the wind carries it away
var gust := 0.0
var front_k := 0.0
var born := 0
var rng := RandomNumberGenerator.new()


func setup(back: CanvasLayer, front: CanvasLayer, g) -> void:
	game = g
	rng.seed = 8
	var ball := Mount.art("simum_bolha.png")
	var grain := Mount.art("simum_grao.png")
	var raw := FileAccess.get_file_as_bytes("res://prototypes/pilha-alta/art/nilo_linha.bin")
	var ridge := ImageTexture.create_from_image(Image.create_from_data(raw.size() / 8, 1, false, Image.FORMAT_RGF, raw))
	air = ColorRect.new()
	air.mouse_filter = Control.MOUSE_FILTER_IGNORE
	air_mat = ShaderMaterial.new()
	air_mat.shader = load("res://prototypes/pilha-alta/simum_ceu.gdshader")
	air_mat.set_shader_parameter("litho", Mount.art("simum_ceu.png"))
	air_mat.set_shader_parameter("grain", grain)
	air_mat.set_shader_parameter("ridge", ridge)
	air.material = air_mat
	back.add_child(air)
	wall = Dust.new()
	back.add_child(wall)
	wall.start(104, ball, grain, ridge)
	for i in 104:
		wall.list.append(_new(wall, rng.randf()))
	lines = ColorRect.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.material = ShaderMaterial.new()
	lines.material.shader = load("res://prototypes/pilha-alta/simum_vento.gdshader")
	lines.material.set_shader_parameter("grain", grain)
	if mid != null:
		veil = ColorRect.new()
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		veil.material = ShaderMaterial.new()
		veil.material.shader = load("res://prototypes/pilha-alta/simum_veu.gdshader")
		veil.material.set_shader_parameter("litho", Mount.art("simum_ceu.png"))
		veil.material.set_shader_parameter("grain", grain)
		mid.add_child(veil)
		close = Dust.new()
		mid.add_child(close)
		close.left = -30.0
		close.start(118, ball, grain, ridge)
		close.mat.set_shader_parameter("over", 3.0)
		for i in 118:
			close.list.append(_new(close, rng.randf()))
	(back if mid == null else mid).add_child(lines)
	# the light of the storm on the pillars, and the dust that rolls over their tops
	shade = ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://prototypes/pilha-alta/simum_luz.gdshader")
	m.set_shader_parameter("grain", grain)
	shade.material = m
	front.add_child(shade)
	pillars = Dust.new()
	front.add_child(pillars)
	pillars.start(64, ball, grain, ridge)
	pillars.mat.set_shader_parameter("over", 3.0)
	for i in 64:
		pillars.list.append([rng.randf(), rng.randf_range(2.6, 4.2), 0.0, 0.0, 0.0, rng.randf(), rng.randf() * TAU, 0.0, 0.0, 1.0, i % 2, rng.randf(), rng.randf_range(0.75, 1.25)])
	sand = Grains.new()
	sand.pull = Vector2(420, 20)
	sand.cap = 110
	front.add_child(sand)


func _of(a: Array) -> float:
	var i := clampi(int(lv), 0, 2)
	return lerpf(a[i], a[i + 1], lv - i)


func _new(w: Dust, age: float) -> Array:
	var r := rng.randf_range(0.76, 1.28)
	born += 1                                # spread evenly from side to side, and to the left of where they will be seen: the wind carries them
	var x := lerpf(w.left, 660.0, fposmod(born * 0.61803, 1.0)) - _of(DRIFT) * _of(LIFE) * 0.55
	return [age, _of(LIFE) * rng.randf_range(0.8, 1.25), x, 0.0, 0.0, rng.randf(), rng.randf() * TAU, rng.randf_range(0.8, 1.7), 0.0, 0.0, r, rng.randf_range(-1, 1)]


func tick(dt: float, s) -> void:
	var step: int = 0 if s.lost else s.step
	var calm: bool = s.still
	var run := 0.0 if calm else dt
	t += run
	var was := lv
	# it comes at a walk and leaves in one gust
	lv = lerpf(lv, float(step), 1.0 - exp(-dt * (2.1 if step > lv else 2.6)))
	if absf(lv - step) < 0.004:
		lv = float(step)
	gust = lerpf(gust, 1.0 if step < lv - 0.05 else 0.0, 1.0 - exp(-dt * 4.0))
	gone = move_toward(gone, 1.0 if step == 0 else 0.0, dt * (0.85 if step == 0 else 2.2))
	over = move_toward(over, clampf(lv, 1.0, 2.0) * 2.0 - 2.0, dt * 1.6)
	var desert: bool = game._map_style() == "deserto"
	var grow := exp((log(_of(SIZE)) - log(lerpf(SIZE[clampi(int(was), 0, 2)], SIZE[clampi(int(was), 0, 2) + 1], was - clampi(int(was), 0, 2)))))
	# where the painting lies (game_3d.gd: keeps its proportion and covers its box)
	var k: float = maxf(game.nile_bg.size.x / 941.0, game.nile_bg.size.y / 1672.0)
	var size := Vector2(941, 1672) * k
	var paint := Vector4((game.nile_bg.size.x - size.x) * 0.5, (game.nile_bg.size.y - size.y) * 0.5, size.x, size.y)
	var sun := Vector2(paint.x + 0.4985 * size.x, paint.y + 0.1453 * size.y)
	var low := paint.y + 0.302 * size.y - 386.0             # on taller phones the horizon is lower
	var top := _of(TOP) + low
	var base := _of(BASE) + low
	var tint := Color(1, 1, 1).lerp(Color(0.40, 0.36, 0.62), s.night)
	air.visible = gone < 1.0
	wall.visible = air.visible
	lines.visible = air.visible and not calm
	if air.visible:
		air.size = Vector2(720, s.vis.y)
		var show := clampf(lv, 0.0, 1.0)
		for q in [["box", air.size], ["paint", paint], ["over", over if desert else 3.0], ["sky", [0.0, 0.55, 0.92, 1.0][int(lv)] if lv == int(lv) else lerpf([0.0, 0.55, 0.92, 1.0][int(lv)], [0.0, 0.55, 0.92, 1.0][int(lv) + 1], lv - int(lv))],
				["body", show * clampf(1.0 - gone * 2.4, 0.0, 1.0)], ["top", top], ["base", base], ["river", clampf(lv - 1.0, 0.0, 1.0) * 0.8 + show * 0.12 if desert else 0.0], ["near", clampf(lv - 2.0, 0.0, 1.0)],
				["clear", gone], ["t", t], ["sun", sun], ["sun_r", 0.1015 * size.x], ["tint", tint]]:
			air_mat.set_shader_parameter(q[0], q[1])
		_roll(wall, run, grow, top, base, smoothstep(0.0, 0.7, lv), step)
		wall.show_all()
		for q in [["paint", paint], ["over", over if desert else 3.0], ["sun", sun], ["tint", tint], ["haze", 0.20 * (1.0 - clampf(lv - 1.0, 0.0, 1.0))], ["near", clampf(lv - 1.7, 0.0, 1.3) / 1.3]]:
			wall.mat.set_shader_parameter(q[0], q[1])
		if mid != null:
			_close_in(run, grow, low, step, tint, sun)
		lines.size = air.size
		for q in [["box", air.size], ["from", top - 40.0], ["to", base + 40.0], ["wind", clampf(lv - 1.3, 0.0, 1.0) * (1.0 - gone)], ["t", t], ["tint", tint]]:
			lines.material.set_shader_parameter(q[0], q[1])
	# over the pillars
	front_k = lerpf(front_k, clampf(lv - 1.35, 0.0, 1.65) / 1.65, 1.0 - exp(-dt * 3.0))
	pillars.visible = front_k > 0.01
	shade.visible = lv > 0.02
	shade.size = Vector2(720, s.brim + 260.0)
	shade.material.set_shader_parameter("box", shade.size)
	shade.material.set_shader_parameter("amount", clampf(lv / 3.0, 0.0, 1.0) * lerpf(1.0, 0.6, s.night))
	shade.material.set_shader_parameter("brim", s.brim)
	shade.material.set_shader_parameter("tops", Vector2(s.tops[0], s.tops[5]) - Vector2(2, 2))
	if pillars.visible:
		for p in pillars.list:
			p[0] += run / p[1] * (1.0 + gust)
			if p[0] >= 1.0:
				p[0] = 0.0
				p[5] = rng.randf()
				p[6] = rng.randf() * TAU
				p[11] = rng.randf()
			var a: float = p[0]
			var left: bool = p[10] == 0
			var deep: float = p[11]                   # 0 at the top of the pillar, 1 lower, where only the outer edge is reached
			var x := lerpf(-46.0, lerpf(104.0, 30.0, deep * deep), 1.0 - pow(1.0 - a, 1.6))
			x -= (1.0 - front_k) * 96.0
			p[2] = x if left else 720.0 - x
			p[2] += gust * 160.0 * a
			p[3] = s.brim - 104.0 + deep * 170.0 + a * a * 34.0
			p[4] = lerpf(46.0, 34.0, deep) * p[12] * 1.30 * lerpf(0.7, 1.0, front_k) * (0.55 + 0.45 * smoothstep(0.0, 0.5, a))
			p[6] += 1.2 * run
			p[8] = lerpf(0.06, -0.20, deep)
			p[9] = maxf(smoothstep(0.70, 1.0, a), gone)
		pillars.show_all()
		pillars.mat.set_shader_parameter("near", clampf(lv - 1.7, 0.0, 1.3) / 1.3)
		pillars.mat.set_shader_parameter("sun", sun)
		pillars.mat.set_shader_parameter("tint", tint)
		pillars.mat.set_shader_parameter("well", Vector4(116.0, 604.0, s.brim - 4.0, 0.0))
	if step >= 2 and not calm and s.ambient and run > 0.0:
		var n := 0.6 if step == 3 else 0.2
		while n > 0.0:
			if rng.randf() < n:
				sand.puff(1, Rect2(-20, s.brim - 110.0, 10, 100.0), Vector2(680, -10), Vector2(190, 20), 1.0, 1.5, Color("d99a63") * tint)
			n -= 1.0
	sand.tick(run)


## The balls of one wall: they are born at its foot, roll up its face and wear out at the top.
func _roll(w: Dust, run: float, grow: float, top: float, base: float, seen: float, step: int) -> void:
	for p in w.list:
		p[0] += run / p[1] * (1.0 + gust * 0.8)
		if p[0] >= 1.0:
			var n := _new(w, 0.0)
			for i in n.size():
				p[i] = n[i]
		var a: float = p[0]
		var rise := 1.0 - pow(1.0 - a, 1.35)
		p[2] += (_of(DRIFT) + gust * 460.0) * run
		if grow != 1.0:
			p[2] = 360.0 + (p[2] - 360.0) * lerpf(1.0, grow, 0.5)
		if p[2] > 800.0 and step > 0:             # the wind brings the next ones from the other side
			p[2] -= 880.0
		p[3] = lerpf(base, top + _of(SIZE) * 0.55 + p[11] * _of(SIZE) * 0.6 + sin(p[2] * 0.011 + t * 0.12) * _of(SIZE) * 0.5, rise)
		p[4] = _of(SIZE) * p[10] * 1.30 * (0.52 + 0.48 * smoothstep(0.0, 0.34, a)) * seen
		p[6] += p[7] * run * (1.0 - 0.5 * a)
		p[8] = lerpf(-0.30, 0.04, smoothstep(0.05, 0.95, rise)) - clampf(lv - 1.0, 0.0, 2.0) * lerpf(0.12, -0.02, rise)
		var blown := smoothstep(-0.1, 0.35, gone * 1.35 - p[2] / 720.0)
		p[9] = maxf(maxf(smoothstep(0.90, 1.0, a), 1.0 - smoothstep(0.02, 0.22, a)) * 0.95, blown)     # it gathers out of loose dust and crumbles again at the top


## In front of the buildings of a 3D map: dust in the air first, then a second wall that swallows them.
func _close_in(run: float, grow: float, low: float, step: int, tint: Color, sun: Vector2) -> void:
	veil.visible = air.visible
	veil.size = air.size
	for q in [["box", veil.size], ["amount", _of(VEIL)], ["near", clampf(lv - 1.0, 0.0, 2.0) * 0.5], ["clear", gone], ["t", t], ["tint", tint]]:
		veil.material.set_shader_parameter(q[0], q[1])
	close.visible = air.visible and lv > 1.05
	_roll(close, run, grow, _of(NEAR_TOP) + low, _of(NEAR_BASE) + low, smoothstep(1.05, 1.9, lv), step)
	close.show_all()
	for q in [["sun", sun], ["tint", tint], ["near", clampf(lv - 1.7, 0.0, 1.3) / 1.3]]:
		close.mat.set_shader_parameter(q[0], q[1])
```

### `simum_poeira.gdshader`

```glsl
shader_type canvas_item;
// A ball of dust of the storm: a real round body with lobes on lobes, that rolls. Tones and grain of the lithograph by Roberts and Haghe (1849),
// contour in ink like the painted Nile. One instance per ball: INSTANCE_CUSTOM = roll, seed, light of its place in the wall, how worn.
uniform sampler2D ball : repeat_disable, filter_linear_mipmap;      // rgb normal, a height; the square folds into a sphere
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D ridge : repeat_disable, filter_linear;            // r the hills, g the pyramids (y / height of the painting)
uniform vec4 paint = vec4(0.0, 0.0, 720.0, 1280.0);                 // where the painting lies on the screen
uniform float over = 0.0;                                           // 0 behind the hills, 1 they are gone, 2 the pyramids too
uniform float foot = 0.302;
uniform vec2 sun = vec2(359.0, 186.0);
uniform vec4 well = vec4(0.0);                                      // x0, x1, y0 of the field of stones: no dust there (front layer only)
uniform vec3 tint : source_color = vec3(1.0);
uniform float haze = 0.0;                                           // far away the dust takes the colour of the sky
uniform float near = 0.0;                                           // near, it hides the sun: wine and soot
varying vec4 life;
varying vec2 at;
varying vec2 q;
varying float px;

void vertex() {
	life = INSTANCE_CUSTOM;
	q = VERTEX * 1.30;
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	px = length(MODEL_MATRIX[0].xy) / 1.30;
}

mat3 about(vec3 a, float t) {
	float c = cos(t), s = sin(t), k = 1.0 - c;
	return mat3(vec3(a.x * a.x * k + c, a.y * a.x * k + a.z * s, a.z * a.x * k - a.y * s),
		vec3(a.x * a.y * k - a.z * s, a.y * a.y * k + c, a.z * a.y * k + a.x * s),
		vec3(a.x * a.z * k + a.y * s, a.y * a.z * k - a.x * s, a.z * a.z * k + c));
}

vec4 look(vec3 d, float lod) {
	d /= abs(d.x) + abs(d.y) + abs(d.z);
	vec2 u = d.z >= 0.0 ? d.xy : (1.0 - abs(d.yx)) * vec2(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0);
	return textureLod(ball, ((u * 0.5 + 0.5) * 496.0 + 8.0) / 512.0, lod);
}

float st(float a, float x) {
	return smoothstep(a - 0.022, a + 0.022, x);
}

// how much of the storm is seen at a point: it stands behind the hills, pours over them (over 0..1), then over the pyramids (1..2), and only
// then crosses the river
float seen(vec2 p) {
	if (over >= 2.0)
		return 1.0;
	vec2 y = paint.y + texture(ridge, vec2((p.x - paint.x) / paint.z, 0.5)).rg * paint.w;
	float lump = (sin(p.x * 0.047 + 0.6) + sin(p.x * 0.021 + 2.1) * 1.4 + sin(p.x * 0.103) * 0.5) * 9.0;
	float f = paint.y + foot * paint.w;
	if (p.y > f - 0.5) {
		float flood = f + lump + 2100.0 * max(0.0, over - 1.55);
		return over <= 1.55 ? 0.0 : 1.0 - smoothstep(flood - 0.8, flood + 0.8, p.y);
	}
	if (p.y > y.g) {                          // a pyramid drowns in patches, from the top
		float n = 0.5 + 0.22 * sin(p.x * 0.083 + p.y * 0.11) + 0.16 * sin(p.x * 0.047 - p.y * 0.17 + 2.0) + 0.12 * sin(p.x * 0.21 + p.y * 0.05);
		float thr = 0.10 + 0.45 * n + 0.32 * (p.y - y.g) / max(1.0, f - y.g);
		return smoothstep(thr - 0.03, thr + 0.03, (over - 1.0) * 1.05);
	}
	float hill = min(mix(y.r, f, clamp(over, 0.0, 1.0)) + lump * sin(PI * clamp(over, 0.0, 1.0)), f);
	return 1.0 - smoothstep(hill - 0.8, hill + 0.8, p.y);
}

void fragment() {
	float r = length(q);
	mat3 m = about(normalize(vec3(sin(life.y * 40.0), cos(life.y * 71.0), 0.4)), life.y * 25.0) * about(vec3(1.0, 0.0, 0.0), -life.x);
	float lod = clamp(log2(300.0 / (2.0 * px)), 0.0, 4.0);
	float h = 1.08;
	vec4 s;
	vec3 v;
	for (int i = 0; i < 3; i++) {
		v = vec3(q, sqrt(max(0.0, h * h - r * r)));
		s = look(m * normalize(v), lod);
		h = 0.80 + 0.50 * s.a;
	}
	float rim = (h - r) * px;
	float a = smoothstep(-0.6, 0.6, rim);
	vec3 n = normalize((s.rgb * 2.0 - 1.0) * m);
	vec3 l = normalize(vec3((sun.x - at.x) / 420.0, -0.85, 0.42));
	float big = dot(normalize(v), l);
	float light = 0.5 + 0.5 * (0.46 * dot(n, l) + 0.54 * big);
	light *= mix(0.60, 1.05, smoothstep(0.05, 0.55, s.a));
	light += life.z;
	float g = texture(grain, at / 150.0).g - 0.5;
	float tone = light + g * 0.34 - near * 0.11;
	vec3 c = vec3(0.165, 0.075, 0.115);
	c = mix(c, vec3(0.335, 0.165, 0.215), st(0.20, tone));
	c = mix(c, vec3(0.545, 0.275, 0.300), st(0.36, tone));
	c = mix(c, vec3(0.765, 0.400, 0.310), st(0.53, tone));
	c = mix(c, vec3(0.910, 0.610, 0.390), st(0.70, tone));
	c = mix(c, vec3(0.985, 0.815, 0.560), st(0.86, tone));
	// shade in strokes, contour in ink: thin on the side of the sun, thick in the shade
	float w = abs(fract((at.x * 0.72 + at.y) / 4.4) - 0.5) * 2.0;
	float dark = clamp((0.42 - light) / 0.30, 0.0, 1.0);
	c = mix(c, vec3(0.12, 0.05, 0.09), (1.0 - smoothstep(dark * 0.62 - 0.3, dark * 0.62 + 0.3, w)) * step(0.02, dark) * 0.42);
	float pen = mix(0.35, 1.7, smoothstep(0.75, 0.15, 0.5 + 0.5 * big)) * clamp(px / 34.0, 0.55, 1.25);
	c = mix(c, vec3(0.13, 0.055, 0.09), (1.0 - smoothstep(pen - 0.5, pen + 0.6, rim)) * 0.80);
	c = mix(c, vec3(0.93, 0.62, 0.44), haze);
	c *= mix(vec3(1.0), vec3(0.86, 0.57, 0.55), near);
	// worn out: it crumbles into grains, the hollows first
	float keep = s.a * 0.62 + (texture(grain, at / 71.0).r) * 0.55;
	float lost = life.w * 1.25 - 0.08;
	a *= smoothstep(lost - 0.05, lost + 0.05, keep);
	// behind the hills, until it pours over them
	a *= seen(at);
	// never over the field of the stones
	if (well.y > well.x) {
		float d = min(min(at.x - well.x, well.y - at.x), at.y - well.z);
		a *= smoothstep(0.0, -16.0, d + (keep - 0.5) * 18.0);
	}
	COLOR = vec4(c * tint, a);
}
```

### `simum_ceu.gdshader`

```glsl
shader_type canvas_item;
// Behind the balls of dust: the sky of the lithograph comes in over the sky of the game, the body of the wall closes the gaps between the balls,
// the river loses its light.
uniform sampler2D litho : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D ridge : repeat_disable, filter_linear;
uniform vec4 paint = vec4(0.0, 0.0, 720.0, 1280.0);
uniform vec2 box = vec2(720.0, 1280.0);
uniform float over = 0.0;
uniform float foot = 0.302;
uniform float sky = 0.0;
uniform float body = 0.0;
uniform float top = 300.0;                 // top of the wall
uniform float base = 380.0;                // its foot
uniform float river = 0.0;
uniform float near = 0.0;
uniform float clear = 0.0;                 // the wind turns: the sky opens from the left
uniform float t = 0.0;
uniform vec2 sun = vec2(359.0, 186.0);
uniform float sun_r = 73.0;
uniform vec3 tint : source_color = vec3(1.0);

// how much of the storm is seen at a point: it stands behind the hills, pours over them (over 0..1), then over the pyramids (1..2), and only
// then crosses the river
float seen(vec2 p) {
	if (over >= 2.0)
		return 1.0;
	vec2 y = paint.y + texture(ridge, vec2((p.x - paint.x) / paint.z, 0.5)).rg * paint.w;
	float lump = (sin(p.x * 0.047 + 0.6) + sin(p.x * 0.021 + 2.1) * 1.4 + sin(p.x * 0.103) * 0.5) * 9.0;
	float f = paint.y + foot * paint.w;
	if (p.y > f - 0.5) {
		float flood = f + lump + 2100.0 * max(0.0, over - 1.55);
		return over <= 1.55 ? 0.0 : 1.0 - smoothstep(flood - 0.8, flood + 0.8, p.y);
	}
	if (p.y > y.g) {                          // a pyramid drowns in patches, from the top
		float n = 0.5 + 0.22 * sin(p.x * 0.083 + p.y * 0.11) + 0.16 * sin(p.x * 0.047 - p.y * 0.17 + 2.0) + 0.12 * sin(p.x * 0.21 + p.y * 0.05);
		float thr = 0.10 + 0.45 * n + 0.32 * (p.y - y.g) / max(1.0, f - y.g);
		return smoothstep(thr - 0.03, thr + 0.03, (over - 1.0) * 1.05);
	}
	float hill = min(mix(y.r, f, clamp(over, 0.0, 1.0)) + lump * sin(PI * clamp(over, 0.0, 1.0)), f);
	return 1.0 - smoothstep(hill - 0.8, hill + 0.8, p.y);
}

void fragment() {
	vec2 p = UV * box;
	float g = texture(grain, p / 150.0).g - 0.5;
	float open = seen(p);
	float bank = paint.y + 0.318 * paint.w;

	// the sky of 1849: ochre above, wine at the horizon
	vec2 u = vec2((p.x + t * 9.0) / 880.0, clamp((p.y - bank + 560.0) / 560.0, 0.0, 0.995));
	vec3 c = texture(litho, u).rgb;
	c = mix(c, c * vec3(0.80, 0.52, 0.52), smoothstep(0.45, 1.0, sky) * 0.75);
	float d = length(p - sun);
	float bands = smoothstep(0.35, 0.65, texture(litho, vec2((p.x - p.y * 0.6 + t * 14.0) / 420.0, 0.62 + p.y / 2600.0)).g);
	vec3 disc = mix(vec3(0.52, 0.12, 0.11), vec3(0.94, 0.33, 0.16), bands);
	c = mix(c, vec3(0.90, 0.46, 0.28), 0.55 * (1.0 - smoothstep(sun_r, sun_r * 1.9, d)));
	c = mix(c, disc, 1.0 - smoothstep(sun_r - 0.7, sun_r + 0.7, d));
	float a = smoothstep(0.0, 0.34, sky * 1.34 - (1.0 - clamp((p.y - 40.0) / max(1.0, bank - 40.0), 0.0, 1.0)) * 0.9 * (1.0 - sky) - (g + 0.5) * 0.34) * open * (1.0 - smoothstep(bank - 10.0, bank, p.y + g * 8.0));

	// the body of the wall
	float lump = texture(litho, vec2(p.x / 260.0, 0.55)).g * 26.0;
	float in_wall = smoothstep(top + 6.0, top + 34.0, p.y + lump) * body * open;
	float depth = clamp((p.y - top) / max(1.0, base - top), 0.0, 1.0);
	vec3 w = mix(vec3(0.62, 0.32, 0.30), vec3(0.25, 0.115, 0.165), smoothstep(0.0, 0.9, depth + g * 0.5));
	w *= mix(vec3(1.0), vec3(0.80, 0.56, 0.60), near);
	c = mix(c, w, in_wall);
	float drag = texture(grain, vec2((p.x - t * 46.0) / 420.0, p.y / 30.0)).r - 0.5;          // its foot is dust dragged by the wind
	a = max(a, in_wall * (1.0 - smoothstep(base - 20.0, base + 16.0, p.y + drag * 60.0)));

	// the river goes dark: the wall is mirrored in it, in horizontal strokes
	float wet = smoothstep(bank - 2.0, bank + 2.0, p.y) * river;
	float fy = p.y + sin(p.x * 0.021 + t * 0.7) * 3.0 + sin(p.x * 0.007 - t * 0.5) * 5.0;
	float hatch = abs(fract(fy / 6.0) - 0.5) * 2.0;
	float deep = clamp((p.y - bank) / 300.0, 0.0, 1.0);
	float mirror = texture(litho, vec2((p.x + sin(p.y * 0.35 + t * 1.6) * 5.0) / 300.0, 0.62)).g;
	vec3 rc = mix(vec3(0.50, 0.22, 0.24) * (0.65 + mirror * 0.7), vec3(0.17, 0.10, 0.18), deep);
	float ra = wet * mix(0.70, 0.50, deep) * (0.80 + 0.45 * (1.0 - smoothstep(0.35 - g * 0.4, 0.75 - g * 0.4, hatch))) * (1.0 - a);
	c = mix(rc, c, step(0.001, a) * clamp(a / max(0.001, a + ra), 0.0, 1.0));
	a = min(1.0, a + ra);

	a *= smoothstep(clear * 1.5 - 0.35, clear * 1.5, UV.x + (g + 0.5) * 0.35 + 0.0001) * step(clear, 0.999);
	COLOR = vec4(c * tint, a);
}
```

### `simum_vento.gdshader`

```glsl
shader_type canvas_item;
// The lines of the wind, in ink and in light, as engravers draw it: they run along the wall of dust, behind the stones.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 box = vec2(720.0, 1280.0);
uniform float from = 60.0;
uniform float to = 700.0;
uniform float wind = 0.0;
uniform float t = 0.0;
uniform vec3 tint : source_color = vec3(1.0);

vec4 lines(vec2 p, float gap, float speed, float seed) {
	float y = p.y + sin(p.x * 0.011 + t * 1.1 + seed) * 7.0 + sin(p.x * 0.027 - t * 0.8) * 2.5;
	float lane = floor(y / gap);
	float r = fract(sin(lane * 91.7 + seed * 13.1) * 4375.5);
	float r2 = fract(r * 57.3);
	float far = 620.0 + 420.0 * r2;
	float s = fract((p.x - t * speed * (0.75 + 0.6 * r)) / far + r * 7.0);
	float len = 0.16 + 0.26 * r2;
	float body = smoothstep(0.0, len * 0.75, s) * (1.0 - smoothstep(len * 0.86, len, s)) * step(0.45, fract(r * 23.0));
	float d = abs(fract(y / gap) - 0.5) * gap;
	float w = body * mix(0.5, 1.15, r);
	float a = (1.0 - smoothstep(w, w + 0.8, d)) * step(0.05, body);
	return vec4(r2 > 0.36 ? vec3(0.99, 0.83, 0.58) : vec3(0.16, 0.06, 0.10), a);
}

void fragment() {
	vec2 p = UV * box;
	vec4 a = lines(p, 13.0, 640.0, 1.0);
	vec4 b = lines(p, 21.0, 980.0, 4.0);
	vec3 c = mix(a.rgb, b.rgb, b.a);
	float al = max(a.a, b.a) * wind * smoothstep(from, from + 60.0, p.y) * (1.0 - smoothstep(to - 120.0, to, p.y));
	COLOR = vec4(c * tint, al * 0.9);
}
```

### `simum_luz.gdshader`

```glsl
shader_type canvas_item;
render_mode blend_mul;
// The storm dims the tops of the two pillars, from above, through the grain of the crayon. The field of the stones keeps its light.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 box = vec2(720.0, 530.0);
uniform float brim = 270.0;
uniform float amount = 0.0;
uniform vec2 tops = vec2(0.0);

void fragment() {
	vec2 p = UV * box;
	// the pillars, and the sides of the well down to the first stone of the column
	float side = max(1.0 - step(p.y < tops.x ? 137.0 : 116.0, p.x), step(p.y < tops.y ? 583.0 : 604.0, p.x));
	float g = texture(grain, p / 150.0).g - 0.5;
	float k = (1.0 - smoothstep(brim - 60.0, brim + 230.0, p.y)) * amount * side;
	float strokes = abs(fract((p.x * 0.72 + p.y) / 4.4) - 0.5) * 2.0;
	vec3 c = mix(vec3(1.0), vec3(0.58, 0.36, 0.40), clamp(k + g * 0.5 * k, 0.0, 1.0));
	c *= 1.0 - 0.28 * (1.0 - smoothstep(k * 0.8 - 0.3, k * 0.8 + 0.3, strokes)) * step(0.02, k);
	COLOR = vec4(c, 1.0);
}
```

### `simum_veu.gdshader`

```glsl
shader_type canvas_item;
// On the maps built in 3D the storm also comes between the buildings and the stones: first the dust in the air, in the colours of the lithograph.
uniform sampler2D litho : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 box = vec2(720.0, 1280.0);
uniform float amount = 0.0;
uniform float near = 0.0;                  // 0 ochre, far away; 1 coal red, here
uniform float clear = 0.0;
uniform float t = 0.0;
uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	vec2 p = UV * box;
	float g = texture(grain, p / 150.0).g - 0.5;
	float cloud = texture(litho, vec2((p.x - t * 26.0 - p.y * 0.35) / 640.0, 0.30 + p.y / 2600.0)).g;
	float k = clamp(amount * (0.62 + 0.75 * cloud) + g * 0.45 * amount, 0.0, 0.95);
	float hatch = abs(fract((p.x * 0.72 + p.y) / 4.4) - 0.5) * 2.0;
	vec3 c = mix(vec3(0.80, 0.47, 0.32), vec3(0.34, 0.135, 0.165), near) * (0.74 + 0.55 * cloud);
	c *= 1.0 - 0.20 * (1.0 - smoothstep(k * 0.8 - 0.3, k * 0.8 + 0.3, hatch));
	k *= smoothstep(clear * 1.5 - 0.35, clear * 1.5, UV.x + (g + 0.5) * 0.35 + 0.0001) * step(clear, 0.999);
	COLOR = vec4(c * tint, k);
}
```

### Preparo da arte (Python)

```python
import sys
from pathlib import Path

import cv2
import numpy as np
from scipy.interpolate import splev, splprep
from scipy.ndimage import gaussian_filter1d, median_filter, minimum_filter1d

SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parent / "art"
OUT.mkdir(parents=True, exist_ok=True)
LUM = np.array([.114, .587, .299], np.float32)


def load(name):
    return cv2.imdecode(np.fromfile(SRC / name, np.uint8), cv2.IMREAD_COLOR).astype(np.float32)


def save(name, a):
    ok, b = cv2.imencode(".png", np.clip(a, 0, 255).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])
    b.tofile(OUT / name)
    print(name, a.shape)


def curve(P, n=400, s=0.0):
    P = np.array(P, float)
    tck, _ = splprep(P.T, s=s, k=min(3, len(P) - 1))
    return np.array(splev(np.linspace(0, 1, n), tck)).T


def fill(poly, box, ss=4):
    x0, y0, x1, y1 = box
    m = np.zeros(((y1 - y0) * ss, (x1 - x0) * ss), np.uint8)
    cv2.fillPoly(m, [np.round((np.array(poly) - [x0, y0] + .5) * ss).astype(np.int32)], 255, cv2.LINE_AA)
    return cv2.resize(m, (x1 - x0, y1 - y0), interpolation=cv2.INTER_AREA).astype(np.float32) / 255


def grade(a, sat=1.28, lo=.03, span=.80):
    x = a / 255.
    g = (x @ LUM)[..., None]
    return np.clip((g + (x - g) * sat - lo) / span, 0, 1) * 255


def ink(a, k=.75):
    """the painter's carbon black, without the stains of the photograph"""
    g = (a @ LUM)[..., None] / 255
    d = np.clip((.36 - g) / .16, 0, 1) * k
    return a * (1 - d) + d * (np.array([26, 31, 42], np.float32) * (.55 + g * 1.9))


def seamless(a, ov):
    """the same picture, whose right side goes on into its left side: wide blend for the large washes, narrow for the grain"""
    w = a.shape[1] - ov
    L, R = a[:, w:].copy(), a[:, :ov].copy()          # the end of the picture melts into its beginning
    out, x = 0, np.arange(ov) + .5
    gl, gr = L, R
    for sg, wide in ((2, 10), (6, 24), (18, 60), (50, 130), (None, ov * .5)):
        l2, r2 = (cv2.GaussianBlur(gl, (0, 0), sg), cv2.GaussianBlur(gr, (0, 0), sg)) if sg else (0, 0)
        m = np.clip((x - ov / 2) / min(wide, ov * .5) + .5, 0, 1)
        m = (m * m * (3 - 2 * m))[None, :, None]
        out = out + (gl - l2) * (1 - m) + (gr - r2) * m
        gl, gr = l2, r2
    return np.concatenate([out, a[:, ov:w]], 1)


def oct_dirs(n):
    """the direction of each texel of a square that folds into a sphere (octahedron)"""
    g = (np.arange(n) + .5) / n * 2 - 1
    x, y = np.meshgrid(g, g)
    z = 1 - abs(x) - abs(y)
    k = np.clip(-z, 0, 1)
    x, y = x - np.sign(x) * k, y - np.sign(y) * k
    d = np.stack([x, y, z], -1)
    return d / np.linalg.norm(d, axis=-1, keepdims=True)


def billow(n=512, pad=8):
    """a ball of dust: lobes on lobes, as the front of a sandstorm is made (AMS glossary, "haboob"). RGB normal, A height."""
    rng = np.random.default_rng(11)

    def spread(m):                      # points spread over a sphere
        i = np.arange(m) + .5
        ph, th = np.arccos(1 - 2 * i / m), np.pi * (1 + 5 ** .5) * i
        d = np.stack([np.cos(th) * np.sin(ph), np.sin(th) * np.sin(ph), np.cos(ph)], 1) + rng.normal(0, .5 / m ** .5, (m, 3))
        return d / np.linalg.norm(d, axis=1, keepdims=True)
    D = oct_dirs(n - 2 * pad).reshape(-1, 3).astype(np.float32)
    H, N = np.full(len(D), .80, np.float32), D.copy()

    def add(C, S):
        for c, s in zip(C.astype(np.float32), S):
            m = D @ c
            q = s * s - (c @ c) + m * m
            hit = np.where((q > 0) & (m > 0))[0]
            t = m[hit] + np.sqrt(q[hit])
            up = t > H[hit]
            i = hit[up]
            H[i] = t[up]
            N[i] = (D[i] * t[up, None] - c) / s

    def height(P):
        return np.array([H[np.argmax(D @ p)] for p in P.astype(np.float32)])
    P = spread(30)
    add(P * rng.uniform(.62, .72, (30, 1)), rng.uniform(.30, .46, 30))
    P = spread(170)
    add(P * (height(P) * .93)[:, None], rng.uniform(.095, .185, 170))
    P = spread(700)
    add(P * (height(P) * .975)[:, None], rng.uniform(.035, .075, 700))
    n0 = n - 2 * pad
    a = np.concatenate([N * .5 + .5, ((H - .80) / .50)[:, None]], 1).reshape(n0, n0, 4)
    # the border repeats what lies across the fold, so the filter of the texture finds no seam
    g = np.arange(n) - pad
    y, x = np.meshgrid(g, g, indexing="ij")
    ox, oy = (x < 0) | (x >= n0), (y < 0) | (y >= n0)
    x2 = np.where(x < 0, -1 - x, np.where(x >= n0, 2 * n0 - 1 - x, x))
    y2 = np.where(y < 0, -1 - y, np.where(y >= n0, 2 * n0 - 1 - y, y))
    x3, y3 = np.where(oy, n0 - 1 - x2, x2), np.where(ox, n0 - 1 - y2, y2)
    a = a[np.clip(y3, 0, n0 - 1), np.clip(x3, 0, n0 - 1)] * 255
    save("simum_bolha.png", a[..., [2, 1, 0, 3]])


def storm(im):
    # 1. the sky of the lithograph over the horizon, without the sun and the riders, seamless from side to side
    a = im[250:1250, 42:1800].copy()
    a = seamless(a, 560)
    a = cv2.resize(a, None, fx=.72, fy=.72, interpolation=cv2.INTER_AREA)
    save("simum_ceu.png", grade(a, 1.42, .16, .66))
    # 2. the grain of the lithographer's crayon
    g = im[1090:1390, 300:640].copy()
    g -= cv2.GaussianBlur(g, (0, 0), 14)
    g = seamless(g, 40)
    g = seamless(np.rot90(g).copy(), 40)
    g = g[:256, :256] if min(g.shape[:2]) >= 256 else cv2.resize(g, (256, 256))
    save("simum_grao.png", 128 + g * 2.6)
    # 3. a ball of dust
    billow()


def skyline():
    """the line of the mountains and of the pyramids in the painted Nile of the game: y / height for each column. The storm rises behind them."""
    a = cv2.imdecode(np.fromfile(OUT.parents[2] / "assets/ui/nilo/bg_game.webp", np.uint8), cv2.IMREAD_COLOR).astype(np.float32)
    h, w = a.shape[:2]
    k = w / 720
    pyr = np.full(w, 1.0)
    for ax, ay, l, r, b in ((362, 302, 282, 447, 378), (248, 340, 204, 286, 379), (484, 353, 453, 522, 380)):
        x = (np.arange(w) + .5) / k
        y = np.where(x < ax, b + (ay - b) * (x - l) / (ax - l), b + (ay - b) * (r - x) / (r - ax))
        pyr = np.minimum(pyr, np.where((x > l) & (x < r), y * k / h, 1.0))
    hills = np.zeros(w)
    lab = cv2.cvtColor(a.astype(np.uint8), cv2.COLOR_BGR2LAB).astype(np.float32)
    for x in range(w):                  # going up from the foot of the hills, the first long stretch of the yellow of the sky
        c = lab[int(270 * k):int(372 * k), x]
        sky = (c[:, 2] > 158) & (c[:, 0] > 178)
        run = 0
        y = 0
        for j in range(len(sky) - 1, -1, -1):
            run = run + 1 if sky[j] else 0
            if run >= int(7 * k):
                y = j + run
                break
        hills[x] = (270 * k + y) / h
    x, ok = np.arange(w), (hills * h / k > 284) & (hills * h / k < 342)            # a few columns see the lit side of a pyramid as sky
    hills = median_filter(np.interp(x, x[ok], hills[ok]), 9)
    l, r = int(78 * k), int(640 * k)          # the painted columns at the sides stay behind the pillars
    hills[:l], hills[r:] = hills[l], hills[r]
    np.stack([hills, pyr], 1).astype("<f4").tofile(OUT / "nilo_linha.bin")
    v = a.copy()
    for x in range(w):
        v[int(hills[x] * h), x] = (255, 255, 0)
        if pyr[x] < 1:
            v[int(pyr[x] * h), x] = (0, 255, 0)
    return v


storm(load("simoon.jpg"))
skyline()
```
