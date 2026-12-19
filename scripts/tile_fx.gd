class_name TileFx
extends RefCounted
## The tile's own animation. One function draws the tile at any instant:
## progress 0 = intact stone; progress 1 = full effect. Nothing is drawn on top of it.

const MODES := [
	["spark", "flame", "erupt", "wildfire"],
	["dust", "glint", "goldrain", "goldstorm"],
	["seed", "sprout", "vines", "bloom"],
	["drop", "wave", "jet", "vortex"],
	["arc", "ring", "bolt", "storm"],
	["ember", "petal", "spiral", "nova"],
]


static func mode_for(symbol: int, count: int) -> String:
	var tier := 0 if count <= 3 else (1 if count == 4 else (2 if count == 5 else 3))
	return MODES[clampi(symbol, 0, MODES.size() - 1)][tier]


static func family(mode: String) -> int:
	for i in MODES.size():
		if mode in MODES[i]:
			return i
	return 0


static func palette(symbol: int) -> Array:
	var p := [
		[Color("6b2a1e"), Color("dd8a7b"), Color("ffd86a")],
		[Color("7a5a24"), Color("e6c79c"), Color("fff2b0")],
		[Color("3c5c3f"), Color("9fc2a1"), Color("d8f0b0")],
		[Color("2f5e6a"), Color("8fc7c0"), Color("d8fbff")],
		[Color("3b436e"), Color("93a9cf"), Color("ffffff")],
		[Color("4c3b66"), Color("a99bc9"), Color("f0d8ff")],
	]
	return p[clampi(symbol, 0, p.size() - 1)]


## Draws the whole tile: 'p' blends between stone and effect.
static func draw(ci: CanvasItem, rect: Rect2, symbol: int, mode: String, p: float, t: float, seed: int) -> void:
	if rect.size.x < 10.0 or rect.size.y < 10.0:
		return
	var pal := palette(family(mode))
	var deep: Color = pal[0]
	var mid: Color = pal[1]
	var bright: Color = pal[2]
	var k := clampf(p, 0.0, 1.0)
	var ease := k * k * (3.0 - 2.0 * k)
	var c := rect.get_center()
	var n := 6 + family(mode)

	# Stone: shrinks smoothly until it disappears near the end.
	if ease < 0.9:
		var stone := rect.grow(-ease * rect.size.x * 0.32)
		ci.draw_rect(stone, deep)
		var face := stone.grow(-4.0)
		ci.draw_rect(face, mid.lightened(0.12))
		var g := rect.size.x * 0.26 * (1.0 - ease)
		if g > 3.0:
			Ui.draw_symbol(ci, c, symbol, g, deep, mid)

	# Shape: grows inside the cell early on, replacing the stone.
	var grow := maxf(0.7, ease)
	var r := rect.size.x * 0.5 * grow
	match family(mode):
		0: # fire: flames rising from the edges
			for i in n:
				var x := rect.position.x + rect.size.x * float(i) / float(n - 1)
				var wave := 0.6 + 0.4 * absf(sin(t * 8.0 + float(i) * 1.3 + float(seed % 100)))
				var top := rect.position.y + rect.size.y * (1.0 - 0.92 * wave * grow)
				ci.draw_colored_polygon(PackedVector2Array([
					Vector2(x - rect.size.x / float(n), rect.end.y),
					Vector2(x + rect.size.x / float(n), rect.end.y),
					Vector2(x + sin(t * 6.0 + float(i)) * 5.0, top)]), mid)
				ci.draw_colored_polygon(PackedVector2Array([
					Vector2(x - rect.size.x / float(n) * 0.5, rect.end.y),
					Vector2(x + rect.size.x / float(n) * 0.5, rect.end.y),
					Vector2(x + sin(t * 6.0 + float(i)) * 5.0, top + rect.size.y * 0.3 * grow)]), bright)
		1: # gold: falling grains and a glint sweeping the tile
			for i in range(9 + int(grow * 9.0)):
				var h := seed + i * 977
				var gx := rect.position.x + 5.0 + float(h % 1000) / 1000.0 * (rect.size.x - 10.0)
				h = (h * 31 + 7) & 0x7fffffff
				var gy := rect.position.y + 5.0 + fmod(float(h % 1000) / 1000.0 * (rect.size.y - 10.0) + t * 60.0, rect.size.y - 10.0)
				ci.draw_circle(Vector2(gx, gy), 2.0 + float(i % 3), bright if i % 2 == 0 else mid)
		2: # green: leaves radiating and growing
			for i in n:
				var a := TAU * float(i) / float(n) - t * 0.4
				var pos := c + Vector2(cos(a), sin(a)) * r * 0.6
				ci.draw_colored_polygon(Ui.ellipse(pos, r * 0.16, r * 0.4, a), bright if i % 2 == 0 else mid)
		3: # turquoise: a pulsing drop and waves
			ci.draw_colored_polygon(Ui.ellipse(c, r * 0.8, r * 0.9), deep)
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, -r * 0.15), r * 0.62, r * 0.65), mid)
			for i in 3:
				ci.draw_arc(c, r * (0.45 + 0.18 * float(i)), t + float(i), t + float(i) + PI * 1.3,
					30, bright, 2.0, true)
		4: # blue: arcs crossing the tile
			for i in n:
				var a := TAU * float(i) / float(n) + t
				var p0 := c + Vector2(cos(a), sin(a)) * r * 0.2
				var p1 := c + Vector2(cos(a + 0.25), sin(a + 0.25)) * r * 0.95
				ci.draw_line(p0, p1, mid, 3.0, true)
				ci.draw_line(p1, c + Vector2(cos(a - 0.15), sin(a - 0.15)) * r * 0.7, bright, 2.0, true)
		5: # purple: spiralling petals
			for i in range(5 + int(grow * 4.0)):
				var q := 5 + int(grow * 4.0)
				var a := TAU * float(i) / float(q) + t * 0.6
				var rr := r * (0.3 + 0.6 * float(i) / float(q))
				ci.draw_colored_polygon(Ui.ellipse(c + Vector2(cos(a), sin(a)) * rr,
					r * 0.16, r * 0.36, a), bright if i % 2 == 0 else mid)
