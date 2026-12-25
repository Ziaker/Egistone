# Os olhos: mexer na pedra que já está na tela

![Os olhos no topo da torre](olhos.jpg)

**Não escolhido; o protótipo foi apagado em 2026-12-24.** O código completo está no fim desta página; as imagens prontas continuam no Git
(`4f54430:prototypes/pilha-alta/art/`). Vídeos: [dia](../art-previews/pilha-alta-3-opcoes-2026-12-24/video/2_dia.mp4) e
[noite](../art-previews/pilha-alta-3-opcoes-2026-12-24/video/2_noite.mp4).

**Obra:** olhos do [caixão de Khnumnakht](https://www.metmuseum.org/art/collection/search/544326) (MET 15.2.2a, b, c. 1850–1750 a.C., domínio
público), feitos para o morto enxergar para fora.

**Serve para:** estátua, porta ou pedra que acorda; pilares que reagem a um deus; marcas que escorrem areia, sangue ou luz; íris em brasa.

## A ideia central

Nenhuma pálpebra foi desenhada. O sombreador lê a tela já pintada (`hint_screen_texture`) e **dobra a pedra do próprio pilar**: acima do olho, os
pixels são puxados para cima e comprimidos conforme ele abre. Por isso funciona em qualquer um dos nove pilares sem arte nova.

## Preparo da arte

1. Marcar três curvas em cada olho: borda de cima do branco, borda de baixo e topo do kohl. Elas viram uma textura de 1 px de altura com quatro
   números por coluna (`olho_*_curvas.bin`): borda de cima, borda de baixo, topo do kohl e se a coluna está dentro do olho.
2. Separar quatro imagens: tinta parada (marcas do falcão, linha de baixo), sobrancelha, linha de cima do kohl (viaja com a pálpebra) e branco.
3. Tapar a rachadura da madeira do caixão copiando 11 px de cima.
4. O branco perde a íris: o buraco é preenchido com a cor dos dois lados. A íris vira uma imagem à parte, completada por espelho.

## O sombreador, em ordem

1. Pedra do pilar puxada pela pálpebra, com ondas em volta quando o olho arregala.
2. Volume: luz em cima do globo, sombra embaixo, riscos de gravura e o vinco da pálpebra.
3. Branco com o pontilhado vermelho do original e sombra da pálpebra em retícula.
4. Íris que se move; pupila que fecha no susto (0,46 para 0,13).
5. Brasa: calor somando anéis que caem para a pupila, fibras e a luz da própria íris, colorido de vinho a amarelo.
6. Tinta que aparece através do grão da pedra.
7. Areia: a marca do falcão se enche de cima para baixo e o fio continua caindo pelo pilar.

## Passos

| | 3ª fileira | 2ª fileira | Topo |
|---|---|---|---|
| Abertura | 0,46 (sono) | 1,0 (como na pintura) | 1,32 (susto) |
| Mola | lenta, com atrito de pedra | rápida | salto: +5 de velocidade |
| Marcas e sobrancelha | não | sim | sobrancelha franzida |
| Íris | castanha | castanha | brasa e lágrimas de areia |

O olhar segue a pedra mais alta com saltos pequenos e irregulares, como um olho vivo. Piscada de 0,30 s, a cada 2,2 a 4,6 s (1,4 a 2,6 no topo).

## Erros que apareceram

- Areia da mesma cor da seta de subir passava por cima dela: o fio da direita foi encurtado (58 px; 17 no Djed).
- No Djed os anéis são mais largos que a caixa do efeito e a borda ficava cortada reta: a tinta passou a se gastar em grão antes do limite (`worn`).
- O Djed começa mais baixo: olho 62 px abaixo, e a ponta de dentro da sobrancelha 15 px abaixo.
- Limite da ideia: o aviso mora só nos lados. Quem olha para o meio demora a notar.

## Código

As imagens saem da foto do museu
([DP354911.jpg](https://images.metmuseum.org/CRDImages/eg/original/DP354911.jpg), salva como `khnumnakht.jpg`) com o programa do fim da página: `python PROGRAMA.py PASTA_DA_FOTO`. Ele grava em
`art/`, ao lado do programa.

Para montar no jogo, usar como modelo `scripts/fx/apep_alarm.gd`, com estas diferenças:

- **Sem `_group()`.** Criar as duas `CanvasLayer` (−6 atrás das pedras, 3 sobre os pilares) e passar as próprias camadas: `setup(back, front, game)`.
  O sombreador do olho lê a tela já pintada, e dentro de um `CanvasGroup` não haveria pedra para dobrar.
- **Todo quadro:** `tick(0.0 if game.paused or game.choosing_upgrade else dt, s)`. Com 0 o olho para junto com a partida.
- **`s`** é a classe `State` de `apep_alarm.gd`, preenchida como em `_read()`, mais o campo `flash` (clarões: 1 normal, 0,45 reduzidos, 0 desligados).
- **Imagens:** os caminhos `prototypes/pilha-alta/` não existem mais, trocar pelos novos. `Mount.art(nome)` carregava uma imagem de `art/` e criava os
  mipmaps; no jogo, importar os PNG com `mipmaps/generate=true` e usar `load()`. Sem mipmaps a imagem reduzida cintila.
- **Arquivos `.bin`:** o Godot não os leva para o jogo exportado. Incluí-los em `include_filter` nos três perfis de `export_presets.cfg`, ou guardar
  as curvas como recurso.
- `Grains` é `scripts/fx/loose_sand.gd`.

### `olhos.gd`

```gdscript
extends Node
## Option 2, the eyes. The gods sleep inside heads of stone (GDD, section 1): the two pillars become the face of one of them. The eyes are those
## painted on the coffin of Khnumnakht (MET 15.2.2), put there so that the dead could look out. They open as the tower grows, look at the highest
## stone, and at the brim they weep sand along the falcon marks.

const Mount := preload("res://prototypes/pilha-alta/mount.gd")
const Grains := preload("res://prototypes/pilha-alta/graos.gd")
const SAND := Color("f0c27c")
const K := 0.47                          # px of the screen for each px of the picture (half the photograph)
const UP := 50.0                         # the brow starts this far above the brim
const TEX := Vector2(434, 388)
const SIDES := {
	"e": {"x0": 0.0, "w": 116.0, "beak": 428.0, "at": 117.0, "rest": Vector2(282.0, 136.0), "corner": Vector2(136.0, 375.0), "inner": 1.0, "bar": 291.0, "fall": 110.0, "life": 1.3},
	"d": {"x0": 604.0, "w": 116.0, "beak": 15.0, "at": -1.0, "rest": Vector2(157.0, 139.0), "corner": Vector2(69.0, 298.0), "inner": -1.0, "bar": 146.0, "fall": 58.0, "life": 0.28},     # it stops above the arrow that pushes the tower
}

var game
var eyes := {}
var sand: Node2D
var t := 0.0
var clock := 0.0
var open := 0.0
var speed := 0.0
var drawn := 0.0
var marks := 0.0
var fire := 0.0
var tears := 0.0
var pupil := 0.42
var brow := Vector2.ZERO
var gaze := {"e": Vector2.ZERO, "d": Vector2.ZERO}
var look := Vector2(360, 300)
var blink := -1.0
var next_blink := 2.6
var jump := 0.0
var off := Vector2.ZERO
var old_step := 0
var rng := RandomNumberGenerator.new()


func setup(_back: CanvasLayer, front: CanvasLayer, g) -> void:
	game = g
	rng.seed = 5
	var grain: Texture2D = load("res://assets/art/vfx/vfx_erosion.png")
	var iris := Mount.art("olho_iris.png")
	for id in SIDES:
		var s: Dictionary = SIDES[id]
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size = Vector2(s.w, 290.0)
		var m := ShaderMaterial.new()
		m.shader = load("res://prototypes/pilha-alta/olhos.gdshader")
		var raw := FileAccess.get_file_as_bytes("res://prototypes/pilha-alta/art/olho_%s_curvas.bin" % id)
		m.set_shader_parameter("curves", ImageTexture.create_from_image(Image.create_from_data(raw.size() / 16, 1, false, Image.FORMAT_RGBAF, raw)))
		for q in [["paint_t", "tinta"], ["brow_t", "testa"], ["kohl_t", "kohl"], ["white_t", "branco"]]:
			m.set_shader_parameter(q[0], Mount.art("olho_%s_%s.png" % [id, q[1]]))
		m.set_shader_parameter("iris_t", iris)
		m.set_shader_parameter("grain", grain)
		m.set_shader_parameter("box", r.size)
		m.set_shader_parameter("org", Vector2(s.at - s.beak * K, 0.0))
		m.set_shader_parameter("k", K)
		m.set_shader_parameter("tex", TEX)
		m.set_shader_parameter("rest", s.rest)
		m.set_shader_parameter("corner", s.corner)
		m.set_shader_parameter("inner", s.inner)
		m.set_shader_parameter("bar_x", s.at + (s.bar - s.beak) * K)
		m.set_shader_parameter("fall_len", s.fall)
		r.material = m
		r.visible = false
		front.add_child(r)
		eyes[id] = r
	sand = Grains.new()
	front.add_child(sand)


func tick(dt: float, s) -> void:
	var step: int = 0 if s.lost else s.step
	var calm: bool = s.still
	if not calm:
		t += dt
	clock += dt
	# the lids are stone: they start with a grind and arrive slowly; in fright they jump
	var want: float = [0.0, 0.46, 1.0, 1.32][step]
	if step > old_step:
		_dust(step, s)
	if step != old_step and step == 3:
		speed += 5.0
	old_step = step
	var stiff := 46.0 if step >= 2 else (18.0 if step == 1 else 30.0)
	for i in 3:
		speed += ((want - open) * stiff - speed * (9.0 if step != 1 else 7.4)) * dt / 3.0
		open += speed * dt / 3.0
	var rub := 0.0 if calm else sin(t * 47.0) * 0.012 * clampf(absf(speed) * 1.6, 0.0, 1.0)
	drawn = move_toward(drawn, 1.0 if step > 0 or open > 0.10 else 0.0, dt * (2.6 if step > 0 else 2.0))
	marks = move_toward(marks, 1.0 if step >= 2 else 0.0, dt * (1.5 if step >= 2 else 1.9))
	fire = move_toward(fire, 1.0 if step == 3 else 0.0, dt * 2.6)
	tears = move_toward(tears, 1.0 if step == 3 else 0.0, dt * (1.5 if step == 3 else 2.4))
	pupil = lerpf(pupil, [0.46, 0.44, 0.34, 0.13][step], 1.0 - exp(-dt * 9.0))
	brow = brow.lerp([Vector2(-3, -2), Vector2(-3, -2), Vector2(2, 1), Vector2(11, 2)][step], 1.0 - exp(-dt * 8.0))
	# the look: the highest stone, with small jumps of a living eye
	jump -= dt
	if jump <= 0.0:
		jump = rng.randf_range(0.25, 0.7) if step == 3 else rng.randf_range(0.7, 1.9)
		off = Vector2(rng.randf_range(-34, 34), rng.randf_range(-26, 26)) * (1.0 if step < 3 else 0.6)
		if step == 1 and rng.randf() < 0.3:
			off += Vector2(rng.randf_range(-150, 150), 120)
	look = s.focus + (Vector2.ZERO if calm else off)
	if blink >= 0.0:
		blink += dt / 0.30
		if blink >= 1.0:
			blink = -1.0
	else:
		next_blink -= dt
		if next_blink <= 0.0 and step > 0 and not calm:
			blink = 0.0
			next_blink = rng.randf_range(2.2, 4.6) if step < 3 else rng.randf_range(1.4, 2.6)
	var shut := 0.0 if blink < 0.0 else smoothstep(0.0, 0.36, blink) * (1.0 - smoothstep(0.46, 1.0, blink))
	var djed: bool = game._pillar_style() == "djed"                   # it only starts lower, and its top is narrow: the brow rests on the first ring
	var top: float = s.brim - UP + (62.0 if djed else 0.0)
	var tint := Color(1, 1, 1).lerp(Color(0.62, 0.60, 0.86), s.night)
	for id in eyes:
		var d: Dictionary = SIDES[id]
		var r: ColorRect = eyes[id]
		r.visible = drawn > 0.001 or open > 0.02
		if not r.visible:
			continue
		r.position = Vector2(d.x0, top)
		var c := Vector2(d.x0 + d.at + (d.rest.x - d.beak) * K, top + d.rest.y * K)
		var to: Vector2 = look - c
		var g := Vector2(clampf(to.x / 260.0, -1.0, 1.0) * 15.0, clampf(to.y / 200.0, -0.8, 1.0) * 7.0)
		gaze[id] = (gaze[id] as Vector2).lerp(g, 1.0 - exp(-dt * 26.0))
		var shake := Vector2.ZERO if calm or step < 3 else Vector2(sin(t * 61.0), cos(t * 53.0)) * 0.7
		var m: ShaderMaterial = r.material
		m.set_shader_parameter("open", maxf(0.0, (open + rub) * (1.0 - shut * 0.96)))
		m.set_shader_parameter("drawn", drawn)
		m.set_shader_parameter("marks", marks)
		m.set_shader_parameter("brow", brow + (Vector2(-15, 0) if djed else Vector2.ZERO) + (Vector2.ZERO if calm else Vector2(sin(t * 3.1), 0.0) * fire * 1.4))
		m.set_shader_parameter("gaze", (gaze[id] as Vector2) + shake)
		m.set_shader_parameter("pupil", pupil)
		m.set_shader_parameter("fire", fire * lerpf(0.55, 1.0, s.flash))
		m.set_shader_parameter("shine", s.night * 0.8)
		m.set_shader_parameter("tears", tears)
		var short: bool = djed and id == "d"                          # lower eye: the arrow is right under the mark
		m.set_shader_parameter("fall_len", 17.0 if short else d.fall)
		m.set_shader_parameter("worn", 1.0 if djed else 0.0)
		m.set_shader_parameter("wave", 0.0 if calm else fire)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("tint", tint)
		if tears > 0.85 and not short and not calm and s.ambient:
			var x: float = d.x0 + d.at + (d.bar - d.beak) * K
			for i in 3:
				if rng.randf() < dt * 30.0:
					sand.puff(1, Rect2(x - 9.0, top + 376.0 * K, 18.0, 30.0), Vector2(0, 90), Vector2(12, 40), d.life, 2.4, SAND * Color(1, 1, 1).lerp(tint, 0.45))
	sand.tick(dt)


## The stone cracks open: dust from the lids of both eyes.
func _dust(step: int, s) -> void:
	if s.still or not s.ambient:
		return
	for id in SIDES:
		var d: Dictionary = SIDES[id]
		var x: float = d.x0 + d.at + (d.rest.x - d.beak) * K
		sand.puff([0, 16, 12, 20][step], Rect2(x - 46.0, s.brim + 14.0, 92.0, 6.0), Vector2(0, 26), Vector2(22, 24), 0.85, 2.8, SAND * Color(1, 1, 1).lerp(Color(0.62, 0.60, 0.86), s.night * 0.45))
```

### `olhos.gdshader`

```glsl
shader_type canvas_item;
// One eye of the coffin of Khnumnakht (MET 15.2.2) opening in the stone of a pillar. The stone is the pillar's own, read from the screen and
// folded back by the lids, so it works on any pillar. All lengths in px of the 720-wide screen; the pictures hold half the photograph.
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D curves : repeat_disable, filter_linear;          // r edge of the white above, g below, b top of the kohl, a inside
uniform sampler2D paint_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D brow_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D kohl_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D white_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D iris_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 box = vec2(116.0, 260.0);
uniform vec2 org = vec2(0.0);              // where the picture starts, in the box
uniform float k = 0.45;                    // px of the screen for each px of the picture
uniform vec2 tex = vec2(434.0, 388.0);
uniform vec2 rest = vec2(282.0, 136.0);    // centre of the iris in the picture
uniform vec2 corner = vec2(136.0, 375.0);  // the two corners of the eye in the picture
uniform float iris_r = 46.0;
uniform float bar_x = 60.0;                // middle of the falcon mark, where the sand falls
uniform float inner = 1.0;                 // the side of the tower: 1 right, -1 left
uniform float open = 0.0;                  // 0 shut, 1 as painted, 1.3 in fright
uniform float drawn = 0.0;                 // the line of kohl appears
uniform float marks = 0.0;                 // brow and falcon marks appear
uniform vec2 brow = vec2(0.0);             // how much the brow lifts at the inner and at the outer end
uniform vec2 gaze = vec2(0.0);
uniform float pupil = 0.4;
uniform float fire = 0.0;
uniform float shine = 0.0;                 // eyes that shine in the dark
uniform float fall_len = 110.0;             // how far the sand falls below the mark
uniform float worn = 0.0;                  // the rings of the Djed go past the box: there the paint wears off before its edge
uniform float tears = 0.0;                 // 0 dry, 1 the sand has reached the end of the marks
uniform float wave = 0.0;                  // the stone around ripples
uniform float t = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 sand : source_color = vec3(0.96, 0.78, 0.50);
const vec3 INK = vec3(0.075, 0.066, 0.075);

float shown(float amount, float g) {       // paint that comes through the grain of the stone
	return smoothstep(0.0, 0.16, amount * 1.16 - g);
}

vec3 ember(float x) {
	vec3 c = mix(vec3(0.10, 0.03, 0.02), vec3(0.72, 0.16, 0.05), smoothstep(0.0, 0.38, x));
	c = mix(c, vec3(1.0, 0.55, 0.12), smoothstep(0.32, 0.68, x));
	return mix(c, vec3(1.0, 0.93, 0.62), smoothstep(0.66, 1.0, x));
}

void fragment() {
	vec2 p = UV * box;
	vec2 size = tex * k;
	vec2 uv = (p - org) / size;
	vec4 cv = texture(curves, vec2(uv.x, 0.5));
	float in_x = smoothstep(corner.x, corner.x + 6.0, uv.x * tex.x) * (1.0 - smoothstep(corner.y - 6.0, corner.y, uv.x * tex.x));
	float up = org.y + cv.r * size.y;
	float low = org.y + cv.g * size.y;
	float top = org.y + cv.b * size.y;
	float o = open * in_x;
	float lid = low - (low - up) * open;                              // edge of the moving lid
	float band = max(0.0, up - top);
	float lid_top = lid - band;
	vec2 eye = org + rest * k;
	float g = texture(grain, p / 170.0).r;
	float g2 = texture(grain, p / 61.0 + 0.37).r;

	// the pillar's own stone: pushed up by the lid, and rippling around the eye when it is wide open
	float hold = min(top, lid_top) - 30.0;
	float src = p.y;
	if (p.y > hold && p.y < lid_top)
		src = hold + (p.y - hold) * (low - band - hold) / max(1.0, lid_top - hold);
	vec2 from = vec2(p.x, mix(p.y, src, in_x));
	vec2 d0 = p - eye;
	float rr = length(d0 * vec2(1.0, 1.35));
	float ring = sin(rr * 0.42 - t * 9.0);
	from += normalize(d0 + 0.001) * ring * wave * 2.6 * smoothstep(24.0, 50.0, rr) * (1.0 - smoothstep(70.0, 150.0, rr));
	vec2 step_uv = SCREEN_PIXEL_SIZE / vec2(max(1e-4, abs(dFdx(p.x))), max(1e-4, abs(dFdy(p.y))));
	vec3 c = texture(scr, SCREEN_UV + (from - p) * step_uv).rgb;
	float stone = clamp(dot(c, vec3(0.3, 0.55, 0.15)) * 1.9, 0.45, 1.25);

	// carved form: the ball of the eye swells under the lids, light from above, shade in engraver's strokes that thin out and break up
	float xk = clamp((uv.x * tex.x - corner.x) / (corner.y - corner.x), 0.0, 1.0);
	float arch = pow(max(0.0, sin(PI * xk)), 0.6);
	float form = smoothstep(0.0, 0.25, drawn);
	float a = lid_top - p.y;                                           // height above the lid
	float crease = 3.5 + 8.0 * arch * clamp(open, 0.25, 1.1);
	vec2 e = d0 / vec2(66.0, 36.0);
	float dome = clamp(1.0 - dot(e, e), 0.0, 1.0);
	c *= 1.0 + form * dome * (0.34 * smoothstep(8.0, -22.0, d0.y) - 0.30 * smoothstep(0.0, 26.0, d0.y));
	float bent = p.x * 0.9 - (p.y + 0.012 * d0.x * d0.x) * 0.62 * inner;
	float strokes = abs(fract(bent / 3.7) - 0.5) * 2.0;
	float aa = 0.55;
	float broken = 0.55 + 0.75 * g2;
	float sh = arch * smoothstep(crease, crease + 1.5, a) * (1.0 - smoothstep(crease + 1.0, crease + 12.0 * broken, a));
	float below = p.y - (low + band * 0.9);
	sh = max(sh, arch * 0.62 * smoothstep(0.0, 2.0, below) * (1.0 - smoothstep(1.0, 11.0 * broken, below)));
	sh *= form;
	c = mix(c, c * vec3(0.52, 0.36, 0.44), sh * 0.62);
	c = mix(c, vec3(0.17, 0.07, 0.11), (1.0 - smoothstep(sh * 0.70 - aa, sh * 0.70 + aa, strokes)) * smoothstep(0.04, 0.2, sh) * 0.66);
	float line = 0.35 + 1.2 * g2 * arch;
	c = mix(c, INK, form * arch * (1.0 - smoothstep(line, line + 1.0, abs(a - crease))) * 0.85);

	// the ball of the eye, a little under the paint on both sides
	float shut = smoothstep(0.02, 0.05, open) * step(0.5, cv.a);
	float ball = smoothstep(lid - 1.9, lid - 0.9, p.y) * (1.0 - smoothstep(low + 0.9, low + 1.9, p.y)) * shut;
	float glow = 0.0;
	if (ball > 0.0) {
		float wide = max(1.0, open);
		vec2 wuv = vec2(uv.x, (low - (low - p.y) / wide - org.y) / size.y);
		vec3 w = texture(white_t, wuv).rgb * (0.94 + 0.12 * g2);
		vec2 q = (p - eye - gaze) / (iris_r * k);
		float dq = length(q);
		float aq = fwidth(dq);
		vec3 ir = texture(iris_t, q * 0.47 + 0.5).rgb;
		float il = dot(ir, vec3(0.4, 0.45, 0.15));
		ir = mix(ir * 1.15, INK, smoothstep(0.80, 0.98, dq) * 0.75);
		float ang = atan(q.y, q.x);
		float ray = texture(grain, vec2(ang * 0.955, dq * 0.22 - t * 0.10)).r;
		float rings = 0.5 + 0.5 * sin(dq * 17.0 + ray * 2.2 + t * 8.0);              // rings that fall into the pupil
		float fibre = abs(fract(ang * 7.0 + ray * 1.4) - 0.5) * 2.0;
		float heat = (0.20 + il * 0.9 + rings * 0.62 + fibre * 0.16) * (1.18 - 0.62 * dq);
		vec3 em = ember(clamp(heat, 0.0, 1.0));
		em = mix(em, vec3(0.20, 0.03, 0.03), smoothstep(0.84, 0.97, dq));
		vec3 cat = mix(ir, mix(vec3(0.62, 0.20, 0.05), vec3(1.0, 0.72, 0.30), smoothstep(0.35, 0.95, il * 1.6 + fibre * 0.22)) * (1.12 - 0.5 * dq), 0.85);
		ir = mix(ir, cat, shine * (1.0 - smoothstep(0.80, 0.98, dq)));
		ir = mix(ir, em, fire);
		glow = max(fire, shine * 0.9) * (1.0 - smoothstep(0.9, 1.0, dq));
		ir = mix(INK * 0.6, ir, smoothstep(pupil - aq, pupil + aq, dq));
		// a glint, as on the obsidian of the inlaid eyes
		vec2 gl = q - vec2(-0.34, -0.36);
		ir = mix(ir, vec3(1.0, 0.95, 0.86), (1.0 - smoothstep(0.10, 0.10 + aq * 1.5, length(gl * vec2(1.0, 1.35)))) * 0.92);
		w = mix(w, INK, (1.0 - smoothstep(0.0, 0.16, dq - 1.0)) * 0.30);
		w = mix(w, w * vec3(1.0, 0.72, 0.52), fire * 0.55 * (1.0 - smoothstep(1.0, 2.1, dq)));
		w = mix(w, ir, 1.0 - smoothstep(1.0 - aq, 1.0 + aq, dq));
		// shade of the lid, in dots like the red ones of the painter
		float under = clamp(1.0 - (p.y - lid) / (7.0 + 5.0 * arch), 0.0, 1.0);
		vec2 h = fract(mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p / 3.1) - 0.5;
		float dots = 1.0 - smoothstep(under * 0.72 - 0.10, under * 0.72 + 0.10, length(h));
		w = mix(w, w * vec3(0.50, 0.36, 0.42), under * 0.55);
		w = mix(w, INK, dots * under * 0.55);
		c = mix(c, w, ball);
	}

	// paint on the stone: brow, tail and falcon marks, and the lower line of kohl
	float lift = mix(brow.y, brow.x, inner > 0.0 ? smoothstep(0.35, 1.0, uv.x) : smoothstep(0.65, 0.0, uv.x));
	vec4 bw = texture(brow_t, (p + vec2(0.0, lift) - org) / size);
	float far = clamp(abs(p.x - eye.x) / 110.0 + (p.y - eye.y) / 260.0, 0.0, 1.0);
	float show_m = shown(marks * 1.7 - far * 0.7, g2);
	bw.a *= show_m * step(uv.x, 1.0) * step(0.0, uv.x);
	c = mix(c, bw.rgb * mix(1.0, stone, 0.35), bw.a);
	vec4 pt = texture(paint_t, uv) * step(uv.x, 1.0) * step(0.0, uv.x) * step(uv.y, 1.0) * step(0.0, uv.y);
	float thick = mix(44.0 * k, band, step(0.5, cv.a));                  // past the corners the line is the beak and the tail
	float is_line = 1.0 - smoothstep(low + thick * 0.9, low + thick * 1.2, p.y);
	float show_l = shown(drawn * 1.6 - abs(p.x - eye.x) / 95.0 * 0.6, g);
	pt.a *= mix(show_m, show_l, is_line);
	vec3 mark = pt.rgb * mix(1.0, stone, 0.35);
	// tears: the marks fill with running sand, from the lid down, and it goes on falling along the pillar
	float strand = texture(grain, vec2(p.x / 58.0 + 0.11, p.y / 900.0 - t * 0.14)).r;
	float speck = texture(grain, vec2(p.x / 40.0 + 0.2, p.y / 90.0 - t * 1.25)).r;
	float body = smoothstep(0.15, 0.24, dot(pt.rgb, vec3(0.3, 0.55, 0.15))) * (1.0 - is_line) * step(0.5, cv.a);
	float front = low + 6.0 + tears * (org.y + size.y - low);
	float wet = body * step(0.01, tears) * smoothstep(front + 14.0 * strand, front - 4.0 + 14.0 * strand, p.y);
	float v = strand * 0.62 + speck * 0.68;
	vec3 flow = mix(vec3(0.74, 0.43, 0.20), sand, smoothstep(0.30, 0.62, v));
	flow = mix(flow, vec3(1.0, 0.92, 0.70), smoothstep(0.72, 0.95, v));
	flow *= mix(vec3(1.0), tint, 0.45) / max(tint, vec3(0.05));            // the sand keeps some of the light of the fire at night
	mark = mix(mark, flow, wet);
	c = mix(c, mark, pt.a);
	float fall = p.y - (org.y + size.y * 0.965);
	float half_w = 9.5 + fall * 0.05;
	float in_fall = (1.0 - smoothstep(half_w * 0.55, half_w, abs(p.x - bar_x) + (strand - 0.5) * 7.0)) * smoothstep(0.0, 3.0, fall);
	in_fall *= smoothstep(0.30, 0.42, v - fall / 260.0) * smoothstep(0.86, 1.0, tears) * (1.0 - smoothstep(fall_len * 0.55, fall_len, fall));
	c = mix(c, flow, in_fall);
	// the upper line of kohl, carried by the lid
	vec4 kh = texture(kohl_t, vec2(uv.x, (p.y + up - lid - org.y) / size.y));
	kh.a *= step(0.5, cv.a);
	kh.a *= show_l;
	c = mix(c, kh.rgb, kh.a);
	// the night falls on the paint as it does on the stone, but not on the fire
	float mine = max(max(ball * (1.0 - glow), kh.a), max(max(pt.a, bw.a), in_fall));
	c = mix(c, c * tint, mine * (1.0 - glow * (1.0 - kh.a)));
	c += vec3(1.0, 0.42, 0.12) * fire * 0.17 * (1.0 - smoothstep(20.0, 82.0, rr)) * (1.0 - ball) * (0.8 + 0.2 * ring);
	float rim = inner > 0.0 ? box.x - p.x : p.x;                         // from the edge on the side of the tower
	COLOR = vec4(c, mix(1.0, smoothstep(0.0, 2.0, rim - 1.0 - 11.0 * g2), worn));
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


# Points in the pixels of the photograph. "in" is the edge of the white, "out" the outer edge of the kohl; both from the left corner to the right.
EYES = {
    "e": dict(box=(960, 1490, 1828, 2266), iris=(1524, 1762, 93), beak=(1700, 1828),
              up=[(1232, 1774), (1250, 1762), (1275, 1751), (1300, 1741), (1330, 1731), (1360, 1722), (1400, 1713), (1440, 1706), (1475, 1700), (1520, 1697), (1560, 1698), (1592, 1702), (1610, 1710), (1630, 1725), (1650, 1745), (1665, 1768), (1680, 1795), (1695, 1822), (1710, 1840)],
              low=[(1232, 1774), (1245, 1785), (1262, 1796), (1290, 1812), (1320, 1825), (1360, 1835), (1400, 1841), (1440, 1844), (1480, 1846), (1520, 1844), (1560, 1842), (1600, 1840), (1630, 1839), (1660, 1838), (1690, 1838), (1710, 1840)],
              top=[(1196, 1768), (1215, 1754), (1232, 1743), (1260, 1728), (1300, 1710), (1350, 1695), (1400, 1684), (1450, 1674), (1500, 1669), (1540, 1667), (1580, 1669), (1620, 1677), (1650, 1693), (1672, 1718), (1690, 1748), (1710, 1779), (1730, 1804), (1760, 1831)]),
    "d": dict(box=(1902, 1490, 2770, 2266), iris=(2216, 1768, 91), beak=(1902, 2050),
              up=[(2040, 1842), (2050, 1822), (2065, 1800), (2085, 1770), (2105, 1740), (2125, 1720), (2145, 1706), (2170, 1700), (2200, 1697), (2240, 1699), (2270, 1705), (2300, 1710), (2340, 1716), (2380, 1726), (2420, 1738), (2450, 1748), (2480, 1760), (2498, 1772)],
              low=[(2040, 1842), (2080, 1843), (2120, 1845), (2160, 1848), (2200, 1850), (2240, 1850), (2280, 1848), (2320, 1842), (2360, 1835), (2400, 1825), (2440, 1810), (2470, 1795), (2490, 1782), (2498, 1772)],
              top=[(1990, 1824), (2010, 1804), (2030, 1778), (2050, 1746), (2070, 1716), (2090, 1694), (2115, 1680), (2150, 1672), (2200, 1669), (2250, 1671), (2300, 1677), (2350, 1687), (2400, 1699), (2450, 1716), (2490, 1732), (2520, 1748), (2545, 1764)]),
}


def crackless(a, box):
    """the long split of the coffin's boards, closed with the wood and paint beside it"""
    x0, y0, x1, y1 = box
    g = cv2.GaussianBlur(a @ LUM, (0, 0), 1.2)
    X = np.arange(x1 - x0)
    base = 1484 + (447 - .0157 * ((X + x0 - 946) * .7547)) / .7547 - y0
    ys = np.zeros(len(X))
    for i in X:
        lo = int(base[i]) - 9
        ys[i] = lo + int(np.argmin(g[lo:lo + 19, i]))
    ys = gaussian_filter1d(median_filter(ys, 31), 4)
    m = np.zeros(a.shape[:2], np.uint8)
    cv2.polylines(m, [np.stack([X, ys], 1).round().astype(np.int32)], False, 255, 9)
    # copied from the rows above: the bars and the wood run downwards there
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]].astype(np.float32)
    up = cv2.remap(a, xx, yy - 11, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
    k = cv2.GaussianBlur(m.astype(np.float32) / 255, (0, 0), 1.6)[..., None]
    return a * (1 - k) + up * k


def eyes(im):
    half = lambda a: cv2.resize(a, None, fx=.5, fy=.5, interpolation=cv2.INTER_AREA)
    for side, E in EYES.items():
        x0, y0, x1, y1 = E["box"]
        w, h = x1 - x0, y1 - y0
        a = crackless(im[y0:y1, x0:x1].copy(), E["box"])
        lum = a @ LUM
        xs = np.arange(x0, x1) + .5
        line = lambda P: (lambda q: np.interp(xs, q[:, 0], q[:, 1]))(curve(sorted(P), 600, 10))
        up, low, top = line(E["up"]), line(E["low"]), line(E["top"])
        cl, cr = E["up"][0][0], E["up"][-1][0]
        inside = (xs > cl) & (xs < cr)
        # 1. the paint on the wood: brow, tail, marks and the lower line of kohl
        A = np.clip((102 - cv2.GaussianBlur(lum, (0, 0), .8)) / 22, 0, 1).astype(np.float32)
        yy = (np.arange(h) + y0 + .5)[:, None]
        frame = (yy > 1511) & (yy < 2244) & (xs[None] > 971) & (xs[None] < 2742)          # the panel inside its painted border
        A *= frame
        white = (yy > up[None] - 4) & (yy < low[None] + 3) & inside[None]
        A[white] = 0
        n, lab, st, _ = cv2.connectedComponentsWithStats((A > .5).astype(np.uint8), connectivity=8)
        keep = np.isin(lab, [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] > 900])
        A *= cv2.dilate(keep.astype(np.uint8), np.ones((5, 5))).astype(np.float32)
        A = cv2.morphologyEx(A, cv2.MORPH_CLOSE, np.ones((9, 9))) * frame       # flakes the size of a grain
        solid = np.zeros_like(A, np.uint8)
        for c in cv2.findContours((A > .5).astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0]:
            cv2.drawContours(solid, [c], -1, 1, -1)
        holes = (solid > 0) & (A < .5)
        n, lab, st, _ = cv2.connectedComponentsWithStats(holes.astype(np.uint8), connectivity=4)
        A[np.isin(lab, [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] < 2600])] = 1     # not the wood between the bar and the curl
        A[white] = 0
        A[(yy > low[None] - 1) & (yy < low[None] + 17) & inside[None]] = 1
        ink_ = np.array([24, 27, 30], np.float32)
        paint = a.copy()
        bare = np.clip((lum - 88) / 30, 0, 1)[..., None]
        paint = paint * (1 - bare) + ink_ * bare                               # what the wood still lent to the edge
        lid = (yy < up[None] + 2) & (yy > top[None] - 6) & (xs[None] > min(cl, E["top"][0][0]) - 2) & (xs[None] < E["top"][-1][0] + 2)
        n, lab, st, cen = cv2.connectedComponentsWithStats((A > .35).astype(np.uint8), connectivity=8)
        big = [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] > 9000]
        brow = min(big, key=lambda i: cen[i][1])
        nbrow = A * cv2.dilate((lab == brow).astype(np.uint8), np.ones((7, 7))).astype(np.float32)
        rest = A * (1 - (nbrow > 0))

        def clean(M, thin=13):              # edges without the nicks of the split and of the border, with the black contour whole again
            M = np.clip((cv2.GaussianBlur(cv2.morphologyEx(M, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (thin, thin))), (0, 0), 3.5) - .5) / .30 + .5, 0, 1)
            n, lab, st, _ = cv2.connectedComponentsWithStats((M > .5).astype(np.uint8), connectivity=8)
            M = M * cv2.dilate(np.isin(lab, [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] > 4000]).astype(np.uint8), np.ones((5, 5)))
            d = cv2.distanceTransform((M > .5).astype(np.uint8), cv2.DIST_L2, 5)
            return M, np.clip((8.5 - d) / 2.5, 0, 1)[..., None]
        nbrow, eb = clean(nbrow, 37)
        rest2, er = clean(rest)
        rest = np.where((yy > low[None] + 26) | ~inside[None], rest2, np.maximum(rest, rest2))
        pbrow = paint * (1 - eb) + ink_ * eb
        paint = np.where((yy > low[None] + 18)[..., None], paint * (1 - er) + ink_ * er, paint)
        # the upper line of kohl travels with the lid, so it has its own picture
        band = np.clip(np.minimum(yy - top[None] + 1.5, up[None] - yy + 2.5) / 3, 0, 1) * (inside[None]).astype(np.float32)
        ends = np.clip(np.minimum(xs - cl, cr - xs) / 14, 0, 1)[None]
        lidp = paint * (1 - np.clip((lum - 60) / 40, 0, 1)[..., None] * .75) + ink_ * np.clip((lum - 60) / 40, 0, 1)[..., None] * .75
        stat = rest * (1 - lid * ((xs > cl + 16) & (xs < cr - 16))[None])       # a little under the lid at both corners, so no seam shows
        save(f"olho_{side}_tinta.png", half(np.dstack([grade(paint, 1.7, .0, .80), stat * 255])))
        save(f"olho_{side}_testa.png", half(np.dstack([grade(pbrow, 1.7, .0, .80), nbrow * 255])))
        save(f"olho_{side}_kohl.png", half(np.dstack([lidp, band * 255])))
        # 2. the white with its red stipple, where the iris was the colours of both sides meet
        cx, cy, r = E["iris"]
        out = np.hypot(xs[None] - cx, yy - cy)
        ok = ((yy > up[None] + 6) & (yy < low[None] - 6) & (xs[None] > cl + 6) & (xs[None] < cr - 6) & (out > r + 8)).astype(np.float32)
        near = np.zeros_like(a)
        got = np.zeros((h, w), np.float32)
        for sg in (6, 14, 34, 80):              # the closest good white first, further ones only where nothing is near
            k = cv2.GaussianBlur(ok, (0, 0), sg)
            v = cv2.GaussianBlur(a * ok[..., None], (0, 0), sg) / (k[..., None] + 1e-6)
            m = np.clip(k * 12, 0, 1) * (1 - got)
            near += v * m[..., None]
            got += m
        near /= np.maximum(got, 1e-3)[..., None]
        k = cv2.GaussianBlur(ok, (0, 0), 1.5)[..., None] * ok[..., None]
        W = a * k + (near + np.random.default_rng(5).normal(0, 3.0, (h, w))[..., None]) * (1 - k)
        save(f"olho_{side}_branco.png", half(grade(W, 1.22, .02, .90)))
        # 3. the edges, one column of numbers for each column of the picture (y / height; 16 bits in two bytes would be spare: 8 bits of 776 px = 3 px, so floats)
        ub, lb, tb = [np.where(inside, v, np.interp(xs, [cl, cr], [E["up"][0][1], E["up"][-1][1]])) for v in (up, low, top)]
        tb = np.where(inside, top, ub)
        (np.stack([ub - y0, lb - y0, tb - y0, inside.astype(float)], 1) / [h, h, h, 1]).astype("<f4").tofile(OUT / f"olho_{side}_curvas.bin")
    # 4. the iris: the right one, with the caps that the kohl hides folded back from its own texture
    cx, cy, r = EYES["d"]["iris"]
    R = r + 6
    a = im[cy - R:cy + R, cx - R:cx + R].copy()
    t0, t1 = 1704 - (cy - R), 1842 - (cy - R)
    for j in range(2 * R):
        if j < t0:
            a[j] = a[min(2 * R - 1, 2 * t0 - j)]
        elif j > t1:
            a[j] = a[max(0, 2 * t1 - j)]
    yy, xx = np.mgrid[0:2 * R, 0:2 * R] + .5
    d = np.hypot(xx - R, yy - R)
    light = np.clip(((a @ LUM) - 70) / 30, 0, 1)[..., None]
    a = a * (1 - light) + np.array([30, 28, 40], np.float32) * light
    save("olho_iris.png", np.dstack([grade(a, 1.3, .02, .62), np.clip((r - d) / 2.5, 0, 1) * 255]))


eyes(load("khnumnakht.jpg"))
```
