extends "res://scripts/ui/intro_base.gd"
## Entrance of Egistone -- "Vento do Nilo" (creator's pick, 2026-12-18; approved with more halftone). This is
## the game's default entrance: every new run opens with it; tap anywhere skips it.
## A warm sand gust climbs diagonally from the bottom-left (the river) to the top-right:
##  * the three layered dune fronts are rendered by a full-screen canvas shader that draws them in HALFTONE:
##    rotated 45-degree dot screens (same grid angle as the HUD band) whose dots grow with the shadow tone (fold
##    under the crest, diagonal strata running parallel to the gust, deeper lower screen) and shrink to paper at the
##    lit crest; a finer second dot screen adds mid-tone grain;
##  * the halftone band itself is dissolved dot by dot along the same diagonal front (shader reveal, reveal_dot=1);
##  * a vector overlay on top adds curling crests, wind-vector streaks and grains; the cards fly in on arcs from
##    below-left and kick dust puffs (CanvasLayer 6) when they land.
## Camera stays settled; the 3D scene is only covered and revealed. 0 new 3D models; nothing persists after the intro.

const K_SLOPE := 0.72
const T_SWEEP := 0.95
const F0 := -150.0
const FSPAN := 1920.0
const UX := 0.812
const UY := -0.584

# sheets (front, mid, back): offsets from the shared front, wave amplitude / frequency / phase (must match the shader)
const SHEETS := [
	{"off": -50.0, "amp": 44.0, "f": 0.0150, "ph": 0.6},
	{"off": 30.0, "amp": 48.0, "f": 0.0120, "ph": 2.4},
	{"off": 110.0, "amp": 50.0, "f": 0.0095, "ph": 4.1},
]

const COVER_SHADER := """shader_type canvas_item;
uniform vec2 res = vec2(720.0, 1280.0);
uniform float t = 0.0;
uniform float front_f = -190.0;
const float K = 0.72;

float wave(float y, float amp, float fw, float ph) {
	return amp * (sin(y * fw + ph + t * 1.7) + 0.34 * sin(y * fw * 2.7 + ph * 1.9 - t * 2.1) + 0.15 * sin(y * fw * 5.0 + ph * 0.7 + t * 2.8));
}

float bd(float y, float off, float amp, float fw, float ph) {
	return front_f + off + wave(y, amp, fw, ph);
}

// halftone tone (0 = light paper, 1 = full shadow): fold under the crest, strata parallel to the gust, depth
float tone(float behind, float y, float seed) {
	float fold = smoothstep(6.0, 32.0, behind) * (1.0 - smoothstep(64.0, 240.0, behind));
	float stripe = sin(behind * 0.027 + seed * 2.3 + t * 0.35);
	float strata = smoothstep(-0.15, 0.72, stripe) * 0.50;
	float depth = clamp((y - 140.0) / 1140.0, 0.0, 1.0) * 0.26;
	float wobble = 0.045 * sin(y * 0.061 + behind * 0.033 + t * 2.1 + seed);
	return clamp(fold * 0.86 + strata * (0.55 + 0.45 * smoothstep(30.0, 200.0, behind)) + depth + wobble, 0.0, 1.0);
}

// one paper bank shaded by AM halftone: 45-degree dot screen (same angle as the HUD band) + finer grain dots
vec3 bank(vec3 base, vec3 ink, vec3 hi, vec2 px, float behind, float tonev, float cell) {
	mat2 rot = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071));
	vec2 q = rot * px / cell;
	vec2 fq = fract(q) - 0.5;
	float dist = length(fq);
	float r = 0.60 * sqrt(clamp(tonev, 0.0, 1.0));
	float aa = fwidth(dist) * 1.15;
	float dot_a = 1.0 - smoothstep(r - aa, r + aa, dist);
	vec2 q2 = rot * (px + vec2(6.0, 4.0)) / (cell * 0.5);
	vec2 fq2 = fract(q2) - 0.5;
	float d2 = length(fq2);
	float r2 = 0.44 * sqrt(clamp(tonev * 0.55, 0.0, 1.0));
	float aa2 = fwidth(d2) * 1.2;
	float dot2 = 1.0 - smoothstep(r2 - aa2, r2 + aa2, d2);
	vec3 col = mix(base, ink, clamp(dot_a + dot2 * 0.30, 0.0, 1.0));
	// lit crest (paper highlight) and a hairline ink edge at the very front
	float crest = 1.0 - smoothstep(2.0, 16.0, behind);
	col = mix(col, hi, crest * 0.95);
	col = mix(col, ink, (1.0 - smoothstep(0.0, 3.2, behind)) * 0.7);
	return col;
}

void fragment() {
	vec2 px = UV * res;
	float d = px.x + K * (res.y - px.y);
	float b0 = bd(px.y, -50.0, 44.0, 0.0150, 0.6);
	float b1 = bd(px.y, 30.0, 48.0, 0.0120, 2.4);
	float b2 = bd(px.y, 110.0, 50.0, 0.0095, 4.1);
	float a0 = smoothstep(b0 - 1.3, b0 + 1.3, d);
	if (a0 <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		float a1 = smoothstep(b1 - 1.3, b1 + 1.3, d);
		float a2 = smoothstep(b2 - 1.3, b2 + 1.3, d);
		vec3 cf = bank(vec3(0.776, 0.431, 0.243), vec3(0.410, 0.169, 0.090), vec3(1.0, 0.835, 0.635), px, d - b0, tone(d - b0, px.y, 0.6), 13.0);
		vec3 cm = bank(vec3(0.875, 0.620, 0.416), vec3(0.569, 0.278, 0.149), vec3(1.0, 0.918, 0.769), px, d - b1, tone(d - b1, px.y, 2.4), 14.0);
		vec3 cb = bank(vec3(0.961, 0.827, 0.639), vec3(0.722, 0.478, 0.290), vec3(1.0, 0.988, 0.929), px, d - b2, tone(d - b2, px.y, 4.1), 15.0);
		vec3 col = mix(mix(cf, cm, a1), cb, a2);
		COLOR = vec4(col, a0);
	}
}"""

var puffs: Array = []
var H := 1280.0        # real screen height: the gust crosses all of it on tall phones
var layer: CanvasLayer
var overlay: Control
var cover_mat: ShaderMaterial
var puff_layer: CanvasLayer
var puff_overlay: Control


func _start() -> void:
	total = 1.42
	H = maxf(1280.0, game.get_viewport().get_visible_rect().size.y)
	layer = CanvasLayer.new()
	layer.layer = 4        # over the 3D scene / board, under the HUD B (layer 5)
	game.add_child(layer)
	var rect := ColorRect.new()
	rect.position = Vector2.ZERO
	rect.size = Vector2(720, H)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = COVER_SHADER
	cover_mat.shader = sh
	cover_mat.set_shader_parameter("res", Vector2(720, H))
	cover_mat.set_shader_parameter("t", 0.0)
	cover_mat.set_shader_parameter("front_f", -190.0)
	rect.material = cover_mat
	layer.add_child(rect)
	overlay = DrawBoxScript.new(_draw_overlay, Vector2(720, H))
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(overlay)
	puff_layer = CanvasLayer.new()
	puff_layer.layer = 6        # landing puffs above the HUD B (layer 5): dust kicked at each card's foot
	game.add_child(puff_layer)
	puff_overlay = DrawBoxScript.new(_draw_puffs, Vector2(720, H))
	puff_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	puff_layer.add_child(puff_overlay)
	puffs = []
	# left cards: bottom (i=3) first, then up; puffs just outside the footprints
	for j in 4:
		var i := 3 - j
		puffs.append([132.0, 422.0 + 168.0 * i + game.layout_y, 0.632 + j * 0.055])
	puffs.append([60.0, 132.0 + game.safe_top, 0.824])
	puffs.append([318.0, 212.0 + game.HUDB_DROP + game.safe_top, 0.926])
	puffs.append([520.0, 128.0 + game.safe_top, 1.002])
	puffs.append([700.0, 92.0 + game.safe_top, 1.008])
	puffs.append([582.0, 834.0 + game.layout_y, 0.944])


func _stop() -> void:
	if layer != null:
		layer.queue_free()
		layer = null
		overlay = null
		cover_mat = null
	if puff_layer != null:
		puff_layer.queue_free()
		puff_layer = null
		puff_overlay = null
	puffs.clear()


func _front() -> float:
	# fast launch, gentle settle: the gust is already entering at the bottom-left corner on frame 0
	var u := clampf(t / T_SWEEP, 0.0, 1.0)
	return F0 + (FSPAN + K_SLOPE * (H - 1280.0)) * (1.0 - pow(1.0 - u, 1.8))


func _apply(tt: float) -> void:
	var f := _front()
	# diagonal halftone band reveal: the same front line x = fs_front - K_SLOPE*(1280 - y) maps into the band
	# (screen y 0..230) as edge(u) = (fs_front - K_SLOPE*1165) + K_SLOPE*230*(u - 0.5)
	var fs_front := f + float(SHEETS[0].off)
	set_band_reveal(fs_front - K_SLOPE * (H - 115.0 - game.safe_top), -K_SLOPE * 230.0, 18.0, 16.0, 1.0)
	if cover_mat != null:
		cover_mat.set_shader_parameter("t", t)
		cover_mat.set_shader_parameter("front_f", f)

	# left pillar cards lifted bottom-to-top by the rising gust (offsets keep each card off-screen at its start)
	for j in 4:
		var i := 3 - j
		var card: Control = game.hudb_left_cards[i]
		var rots := [0.55, -0.45, 0.50, -0.40]     # for i = 0..3 (top .. bottom)
		var dxs := [-185.0, -190.0, -180.0, -185.0]
		_fly(card, h_left_cards[i], 0.0, 0.28 + j * 0.055, 0.44, float(dxs[i]), 240.0, float(rots[i]), 24.0, i * 1.3)

	# top HUD lifted from below-left in the order the diagonal front reaches them
	_fly(game.hudb_score_slot, h_score, 0.0, 0.44, 0.48, -360.0, 190.0, 0.44, 46.0, 0.4)
	_fly(game.coin_card, h_coin, r_coin, 0.47, 0.46, -420.0, 190.0, 0.42, 34.0, 0.9)
	_fly(game.hudb_portrait_slot, h_portrait, 0.0, 0.51, 0.52, -540.0, 180.0, -0.40, 50.0, 1.7)
	_fly(game.hudb_phase, h_phase, r_phase, 0.57, 0.54, -740.0, 200.0, 0.36, 44.0, 2.6)
	_fly(game.hudb_pause, h_pause, 0.0, 0.64, 0.46, -800.0, 160.0, 0.46, 28.0, 3.2)
	# the four threat cards stay out of the entrance: each one only appears in the last 10 s before its wave drops

	# raise pillar slides up with the last of the diagonal gust
	var rk := span(0.56, 1.04)
	var re := back(rk, 1.12)
	game.right_pillar.position = h_right + Vector2(0.0, 130.0 * (1.0 - re))
	game.right_pillar.modulate.a = clampf(rk * 4.0, 0.0, 1.0)

	if overlay != null:
		overlay.queue_redraw()
	if puff_overlay != null:
		puff_overlay.queue_redraw()


## Card lifted by a diagonal gust: comes from (dx, dy) below-left of home, climbs on an arc, banks and flutters,
## and drops into its slot with a small overshoot.
func _fly(ctrl: Control, home: Vector2, home_rot: float, at: float, dur: float, dx: float, dy: float, erot: float, lift: float, ph: float) -> void:
	var k := clampf((t - at) / dur, 0.0, 1.0)
	if k <= 0.0:
		ctrl.position = home + Vector2(dx, dy)
		ctrl.rotation = home_rot + erot
		ctrl.scale = Vector2.ONE * 0.86
		ctrl.modulate.a = 0.0
		return
	var e := back(k, 1.16)
	var lin := ease_out_cubic(k)
	var damp := pow(maxf(0.0, 1.0 - k), 1.25)
	ctrl.position = home + Vector2(dx, dy) * (1.0 - e) + Vector2(0.0, -lift * sin(PI * k) * (1.0 - 0.30 * k))
	ctrl.rotation = home_rot + erot * (1.0 - lin) + 0.12 * sin(k * PI * 3.0 + ph) * damp
	var br := 0.06 * sin(k * PI * 4.0 + ph) * damp
	var base := lerpf(0.86, 1.0, lin)
	ctrl.scale = Vector2(base * (1.0 + br), base * (1.0 - 0.75 * br))
	ctrl.modulate.a = clampf(k * 7.0, 0.0, 1.0)


static func _h(i: float) -> float:
	return fposmod(sin(i * 12.9898 + 4.1414) * 43758.5453, 1.0)


## Boundary x at screen row y for a sheet (same formula as the cover shader's bd()).
func _bx(sh: Dictionary, y: float, f: float) -> float:
	var amp: float = sh.amp
	var fw: float = sh.f
	var ph: float = sh.ph
	var fs: float = f + float(sh.off)
	return fs - K_SLOPE * (H - y) + amp * (sin(y * fw + ph + t * 1.7) + 0.34 * sin(y * fw * 2.7 + ph * 1.9 - t * 2.1) + 0.15 * sin(y * fw * 5.0 + ph * 0.7 + t * 2.8))


func _draw_overlay(ci: Control) -> void:
	var f := _front()
	# curling crests with tails and blown-off half-tone dots riding the diagonal gust
	var hi := Color(1.0, 0.93, 0.79)
	for sh in SHEETS:
		for q in 3:
			var cy := 240.0 + q * 370.0 * H / 1280.0 + 54.0 * sin(float(sh.ph) + q * 2.1) + 60.0 * float(sh.off) / 50.0
			var cx := _bx(sh, cy, f) + 42.0 + 12.0 * sin(t * 7.0 + q)
			if cx > -50.0 and cx < 765.0:
				var a0 := 0.7 + t * 4.0 + q * 1.9
				ci.draw_arc(Vector2(cx, cy), 17.0, a0, a0 + 4.3, 16, Color(hi, 0.95), 4.6, true)
				ci.draw_arc(Vector2(cx + 28.0, cy + 16.0), 9.0, a0 + 2.6, a0 + 6.2, 12, Color(hi, 0.70), 3.0, true)
				for d in 4:
					var pa := Vector2(cx + 16.0 + d * 9.0, cy + 14.0 + d * 5.0)
					ci.draw_circle(pa, 4.2 - 0.6 * d, Color(hi, 0.75 - 0.12 * d))
	# diagonal wind streaks and grains streaming along the wind vector, fading as the gust leaves
	var fade := clampf(t / 0.08, 0.0, 1.0) * clampf((1.16 - t) / 0.28, 0.0, 1.0)
	if fade > 0.0:
		for i in 28:
			var lat := -560.0 + _h(i * 1.7) * 1280.0
			var spd := 1050.0 + _h(i * 2.9) * 780.0
			var trav := fposmod(_h(i * 4.3) * 2400.0 + t * spd, 2400.0) - 500.0
			var px := -160.0 + lat * 0.584 + trav * UX
			var py := H + 140.0 + lat * 0.812 + trav * UY
			if px < -160.0 or px > 860.0 or py < -120.0 or py > H + 140.0:
				continue
			var sl := 64.0 + _h(i * 6.1) * 100.0
			ci.draw_line(Vector2(px - sl * UX, py - sl * UY), Vector2(px, py), Color(CREAM, 0.46 * fade), 2.4, true)
			ci.draw_line(Vector2(px - sl * 0.45 * UX, py - sl * 0.45 * UY), Vector2(px, py), Color(PAPER, 0.66 * fade), 3.6, true)
		for i in 34:
			var lat2 := -520.0 + _h(i * 8.3) * 1200.0
			var trav2 := fposmod(_h(i * 9.1) * 2300.0 + t * (640.0 + _h(i * 2.2) * 420.0), 2300.0) - 460.0
			var gx4 := -140.0 + lat2 * 0.584 + trav2 * UX
			var gy4 := H + 120.0 + lat2 * 0.812 + trav2 * UY
			if gx4 < -30.0 or gx4 > 750.0 or gy4 < -30.0 or gy4 > H + 30.0:
				continue
			ci.draw_circle(Vector2(gx4, gy4), 1.6 + 2.6 * _h(i * 5.5), Color(GOLD, 0.68 * fade))


## Landing dust puffs, drawn ABOVE the HUD B (layer 6) so the dust kicked at each card's foot is seen.
func _draw_puffs(ci: Control) -> void:
	for pu in puffs:
		var tk: float = t - float(pu[2])
		if tk <= 0.0 or tk >= 0.28:
			continue
		var u := tk / 0.28
		var a := pow(1.0 - u, 1.35)
		var c := Vector2(float(pu[0]), float(pu[1]))
		var rr0 := 10.0 + 34.0 * ease_out_cubic(u)
		ci.draw_arc(c, rr0, 0.0, PI, 18, Color(CREAM, 0.92 * a), 5.6, true)
		ci.draw_arc(c, rr0 * 0.60, PI * 0.14, PI * 0.86, 14, Color(GOLD, 0.95 * a), 3.8, true)
		for q in 6:
			var qa := PI * (0.05 + 0.18 * q)
			var dirv := Vector2(cos(qa), sin(qa))
			var rr := 8.0 + (36.0 + 10.0 * _h(q + pu[0])) * ease_out_cubic(u)
			ci.draw_circle(c + dirv * (rr * 0.62) + Vector2(0.0, 6.0), 4.2 * (1.0 - 0.5 * u), Color(CREAM, 0.42 * a))
			ci.draw_circle(c + dirv * rr, 2.4 * (1.0 - 0.45 * u), Color(GOLD, 0.95 * a))
