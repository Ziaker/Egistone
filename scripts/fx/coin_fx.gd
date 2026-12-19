## Coin block payout (screen space, over the board): the detonation flash with gold sparkles, then one gold
## ribbon per coin that loops once ("laço") on its way up to the coin counter under the score. Each ribbon that
## lands calls `on_land(index)`, so the counter, the slot-machine clink and the count move one coin at a time.
## Additive blending, procedural star glint texture; reduce motion keeps the payout but drops the loop and flash.
class_name CoinFx
extends Control

const RIBBON_DUR := 0.82          # seconds from the coin to the counter
const RIBBON_STAGGER := 0.055     # launch gap between two ribbons (the payout's tempo)
const TRAIL_N := 22               # samples kept per ribbon trail
const GOLD_HOT := Color(1.0, 0.95, 0.72)
const GOLD := Color(1.0, 0.76, 0.26)
const GOLD_DEEP := Color(0.85, 0.45, 0.08)

var ribbons: Array = []
var glints: Array = []
var flashes: Array = []
var reduce := false
var _star: Texture2D
var _soft: Texture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	_star = _make_star(64)
	_soft = _make_soft(64)


## A 4-point glint: soft core plus two thin crossed rays (the sparkle of struck gold).
static func _make_star(n: int) -> Texture2D:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) * 0.5
	for y in n:
		for x in n:
			var dx := (x - c) / c
			var dy := (y - c) / c
			var r := sqrt(dx * dx + dy * dy)
			var core := exp(-r * r * 22.0)
			var rays := exp(-absf(dx) * 26.0) * maxf(0.0, 1.0 - absf(dy)) + exp(-absf(dy) * 26.0) * maxf(0.0, 1.0 - absf(dx))
			var a := clampf(core + rays * 0.85, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


static func _make_soft(n: int) -> Texture2D:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) * 0.5
	for y in n:
		for x in n:
			var r := Vector2(x - c, y - c).length() / c
			img.set_pixel(x, y, Color(1, 1, 1, clampf(exp(-r * r * 4.0) - 0.02, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Starts a payout of `count` ribbons from `from` (screen px) to `target.call()` (re-read every frame, the
## counter can move with the HUD). `on_land.call(i)` fires as ribbon i arrives.
func payout(from: Vector2, target: Callable, count: int, on_land: Callable) -> void:
	if not reduce:
		flashes.append({"p": from, "t": 0.0, "dur": 0.42})
		for i in 26:
			var a := randf() * TAU
			var sp := randf_range(120.0, 420.0)
			glints.append({"p": from + Vector2(cos(a), sin(a)) * randf_range(0.0, 18.0), "v": Vector2(cos(a), sin(a)) * sp,
				"life": randf_range(0.35, 0.7), "max": 0.0, "s": randf_range(10.0, 26.0), "tw": randf() * TAU,
				"c": GOLD_HOT if i % 3 == 0 else GOLD})
			glints[-1].max = glints[-1].life
	var side := -1.0 if from.x > get_viewport_rect().size.x * 0.4 else 1.0
	for i in count:
		var spread := (float(i) / maxf(1.0, float(count - 1)) - 0.5) if count > 1 else 0.0
		ribbons.append({
			"from": from, "target": target, "t": -float(i) * RIBBON_STAGGER, "dur": RIBBON_DUR + randf_range(-0.06, 0.08),
			# first bow: out to the side and up, fanned so the ribbons do not stack into one line
			"bow": Vector2(side * randf_range(90.0, 200.0) + spread * 160.0, randf_range(-260.0, -120.0)),
			"loop_r": 0.0 if reduce else randf_range(34.0, 58.0),
			"loop_dir": side * (1.0 if i % 2 == 0 else -1.0),
			"loop_at": randf_range(0.36, 0.52),
			"trail": [], "i": i, "on_land": on_land, "landed": false,
		})
	set_process(true)


func busy() -> bool:
	return not (ribbons.is_empty() and glints.is_empty() and flashes.is_empty())


func _ribbon_pos(R: Dictionary, k: float) -> Vector2:
	var a: Vector2 = R.from
	var d: Vector2 = (R.target as Callable).call()
	var b: Vector2 = a + R.bow
	var c: Vector2 = d + Vector2(0.0, 150.0)
	var u := 1.0 - k
	var p := a * u * u * u + b * 3.0 * u * u * k + c * 3.0 * u * k * k + d * k * k * k
	# the loop: one full turn around the travelling point, opening and closing smoothly
	var lr: float = R.loop_r
	if lr > 0.0:
		var w := clampf((k - (R.loop_at - 0.2)) / 0.4, 0.0, 1.0)
		var env := sin(w * PI)
		var ang := w * TAU * float(R.loop_dir) - PI * 0.5
		p += (Vector2(cos(ang), sin(ang)) + Vector2(0.0, 1.0)) * lr * env
	return p


func _process(delta: float) -> void:
	for R in ribbons:
		R.t += delta
		if R.t < 0.0:
			continue
		var k := clampf(R.t / R.dur, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		var p := _ribbon_pos(R, e)
		R.trail.push_front(p)
		if R.trail.size() > TRAIL_N:
			R.trail.pop_back()
		if not reduce and randf() < delta * 26.0:
			glints.append({"p": p + Vector2(randf_range(-6, 6), randf_range(-6, 6)), "v": Vector2(randf_range(-30, 30), randf_range(10, 60)),
				"life": randf_range(0.25, 0.45), "max": 0.4, "s": randf_range(7.0, 14.0), "tw": randf() * TAU, "c": GOLD})
		if k >= 1.0 and not R.landed:
			R.landed = true
			R.end_t = 0.0
			(R.on_land as Callable).call(int(R.i))
			if not reduce:
				for j in 6:
					var a := randf() * TAU
					glints.append({"p": p, "v": Vector2(cos(a), sin(a)) * randf_range(60.0, 160.0), "life": 0.3, "max": 0.3,
						"s": randf_range(8.0, 16.0), "tw": randf() * TAU, "c": GOLD_HOT})
		if R.landed:
			R.end_t += delta
			if R.trail.size() > 0:
				R.trail.pop_back()
	ribbons = ribbons.filter(func(R): return not (R.landed and R.trail.is_empty()))
	for g in glints:
		g.life -= delta
		g.p += g.v * delta
		g.v *= exp(-3.2 * delta)
		g.tw += delta * 18.0
	glints = glints.filter(func(g): return g.life > 0.0)
	for f in flashes:
		f.t += delta
	flashes = flashes.filter(func(f): return f.t < f.dur)
	queue_redraw()
	if not busy():
		set_process(false)


func _draw() -> void:
	for f in flashes:
		var k: float = f.t / f.dur
		var a := 1.0 - k
		var r := lerpf(40.0, 150.0, sqrt(k))
		draw_texture_rect(_soft, Rect2(f.p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(GOLD, 0.75 * a))
		var s := lerpf(90.0, 230.0, k)
		draw_set_transform(f.p, k * 0.6, Vector2.ONE)
		draw_texture_rect(_star, Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(GOLD_HOT, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_arc(f.p, r * 0.9, 0.0, TAU, 48, Color(GOLD, 0.5 * a), 5.0 * a + 1.0, true)
	for R in ribbons:
		var tr: Array = R.trail
		var n := tr.size()
		for i in range(n - 1):
			var q := 1.0 - float(i) / float(TRAIL_N)
			var col := GOLD_DEEP.lerp(GOLD, q).lerp(GOLD_HOT, q * q)
			col.a = q * 0.95
			draw_line(tr[i], tr[i + 1], col, lerpf(1.5, 9.0, q), true)
		if n > 0 and not R.landed:
			var hs := 30.0 + 6.0 * sin(R.t * 30.0)
			draw_texture_rect(_soft, Rect2(tr[0] - Vector2(hs, hs) * 0.6, Vector2(hs, hs) * 1.2), false, Color(GOLD, 0.6))
			draw_set_transform(tr[0], R.t * 4.0, Vector2.ONE)
			draw_texture_rect(_star, Rect2(-Vector2(hs, hs) * 0.5, Vector2(hs, hs)), false, GOLD_HOT)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for g in glints:
		var k: float = g.life / maxf(0.001, g.max)
		var tw := 0.55 + 0.45 * sin(g.tw)
		var s: float = g.s * (0.4 + 0.6 * k) * tw
		var c: Color = g.c
		c.a = k
		draw_set_transform(g.p, PI * 0.25 * float(int(g.tw) % 2), Vector2.ONE)
		draw_texture_rect(_star, Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false, c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
