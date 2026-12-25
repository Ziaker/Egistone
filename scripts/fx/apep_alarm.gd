extends Node
## The warning of a tall tower (creator, 2026-12-24: Apep, 20 % less opaque than the prototype; docs/decisions.md, section 37). The serpent that
## pushes the stones up (GDD, section 1) comes down to see how close it is: at the third row two loops behind the tower, at the second a coil
## over one pillar and the head over the other, at the brim the jaws. The skin and the head are the ones painted in the tomb of Inherkhau
## (MET 30.4.1, CC0). It only knows the row (tower_alarm.gd), never the time left, and it never covers a stone.
## It draws behind the stones (over the painted Nile) and over the pillars (under the cards of the HUD). The maps built in 3D stand in front of
## the first layer: there it draws on a sheet between the map and the stones. Recipe: docs/receitas-visuais/apep.md.

const BrimFrieze = preload("res://scripts/fx/brim_frieze.gd")
const OPACITY := 0.8
const SKIN_PX := Vector2(1493, 128)
const W_BACK := 50.0
const W_FRONT := 62.0
const HEAD_K := 0.385                    # px of the screen for each px of the painting
const NECK_DIR := Vector2(0.60, -0.80)
const Grains := preload("res://scripts/fx/loose_sand.gd")
const Head := preload("res://scripts/fx/apep_head.gd")
const SKIN := preload("res://assets/art/apep/body.png")
const HEAD_UP := preload("res://assets/art/apep/head.png")
const HEAD_JAW := preload("res://assets/art/apep/jaw.png")
const GRAIN := preload("res://assets/art/vfx/vfx_erosion.png")
const BODY_SHADER := preload("res://scripts/fx/apep_body.gdshader")
const HEAD_SHADER := preload("res://scripts/fx/apep_head.gdshader")
const DARK_SHADER := preload("res://scripts/fx/apep_dark.gdshader")
const SHEET_SHADER := preload("res://scripts/fx/apep_sheet.gdshader")
const PAINTED_MAPS := ["deserto", "nilo"]      # the others are built in 3D
const SHEET_Z := -0.75                          # between the map and the stones
const SAND := Color("e39a63")

## What the serpent knows about the run.
class State:
	var step := 0                  # 0 calm, 1 the tower reached the third row, 2 the second, 3 the brim
	var brim := 270.0              # y of the brim on the screen
	var tops: Array[float] = []    # y of the highest stone of each column
	var peak := 0                  # column of the highest stone
	var focus := Vector2(360, 300) # the highest stone
	var night := 0.0
	var still := false             # reduced motion
	var ambient := true            # "ambient effects" of the graphics options
	var lost := false
	var vis := Vector2(720, 1280)


## A length of the serpent: a middle line turned into a ribbon.
class Body extends Node2D:
	var pts := PackedVector2Array()
	var w := 60.0
	var flow := 0.0                    # px the skin has slid towards the end of the line
	var origin := 0.0                  # length of the line that does not move when it grows
	var side := 1.0                    # which side the back is on
	var nape := 0.0                    # px of widening black at the end of the line
	var swell := 0.0
	var ribs := PackedVector2Array()
	var _i := PackedInt32Array()

	func lay(p: PackedVector2Array) -> void:
		pts = p
		queue_redraw()

	func _draw() -> void:
		var n := pts.size()
		if n < 3:
			return
		var v := PackedVector2Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		v.resize(n * 2)
		uv.resize(n * 2)
		col.resize(n * 2)
		var len_all := 0.0
		for i in n - 1:
			len_all += pts[i].distance_to(pts[i + 1])
		var run := 0.0
		var period := SKIN_PX.x / SKIN_PX.y * w
		for i in n:
			if i > 0:
				run += pts[i - 1].distance_to(pts[i])
			var d := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var belly := Vector2(-d.y, d.x) * side
			var hw := w * 0.5 * (1.0 + swell * sin(run * 0.021 - flow * 0.05))
			v[i * 2] = pts[i] - belly * hw
			v[i * 2 + 1] = pts[i] + belly * hw
			var u := (run - origin - flow) / period
			uv[i * 2] = Vector2(u, 0.0)
			uv[i * 2 + 1] = Vector2(u, 1.0)
			var nk := 0.0 if nape <= 0.0 else smoothstep(nape, 0.0, len_all - run)
			var c := Color(belly.x * 0.5 + 0.5, belly.y * 0.5 + 0.5, nk, 1.0)
			col[i * 2] = c
			col[i * 2 + 1] = c
		if _i.size() != (n - 1) * 6:
			_i.resize((n - 1) * 6)
			for i in n - 1:
				var q := i * 2
				var k := i * 6
				_i[k] = q
				_i[k + 1] = q + 1
				_i[k + 2] = q + 2
				_i[k + 3] = q + 1
				_i[k + 4] = q + 3
				_i[k + 5] = q + 2
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _i, v, col, uv)


## A value that arrives like a heavy thing: it overshoots a little and settles.
class Heavy:
	var x := 0.0
	var v := 0.0
	var k := 26.0
	var d := 7.0

	func _init(at := 0.0, stiff := 26.0, damp := 7.0) -> void:
		x = at
		k = stiff
		d = damp

	func go(to: float, dt: float) -> float:
		var n := maxi(1, ceili(dt / 0.008))
		for i in n:
			v += ((to - x) * k - v * d) * dt / n
			x += v * dt / n
		return x


var game
var front_layer: CanvasLayer
var mid: SubViewport                       # the picture of the sheet, when the map is built in 3D
var sheet: MeshInstance3D
var state := State.new()
var bodies := {}
var shades := {}
var head: Node2D
var head_shade: Node2D
var mats: Array[ShaderMaterial] = []
var head_mat: ShaderMaterial
var t := 0.0
var flow := 0.0
var drop_l := Heavy.new(-60.0, 20.0, 6.0)
var drop_r := Heavy.new(-60.0, 17.0, 5.6)
var coil := Heavy.new(-90.0, 24.0, 7.2)
var hx := Heavy.new(0.0, 60.0, 11.0)      # how far the head leans in
var hy := Heavy.new(-150.0, 26.0, 7.4)
var turn := Heavy.new(62.0, 40.0, 9.0)
var gape := Heavy.new(0.0, 260.0, 22.0)
var right := true                          # the pillar the head comes down on
var out := 0.0
var strike := 0.0
var room := 1.0                            # 1: there is no stone beside the head
var wait := 0.9
var lick := -1.0
var lick_wait := 1.2
var rng := RandomNumberGenerator.new()
var edges: Array[Control] = []
var corners: Array[Control] = []           # the pillar beside each end of the frieze of the brim
var night: Array[ColorRect] = []           # the dark it brings down with it, behind the stones and over the pillars
var dusk := Heavy.new(0.0, 14.0, 7.5)
var sand: Node2D
var landed := false


func setup(g) -> void:
	game = g
	process_priority = 100                 # after the run has moved
	rng.seed = 11
	var behind: Node
	if game._map_style() in PAINTED_MAPS:
		var back_layer := CanvasLayer.new()
		back_layer.layer = -6
		add_child(back_layer)
		behind = _group(back_layer)
	else:
		_build_sheet()
		behind = mid
	front_layer = CanvasLayer.new()
	front_layer.layer = 3
	add_child(front_layer)
	var front := _group(front_layer)
	night.append(_dark(behind, 0.0, 720.0))
	night.append(_dark(front, 0.0, 115.0))
	night.append(_dark(front, 605.0, 720.0))
	# the sides of the well: above the brim, below it down to the first stone, the wide tops of some pillars, and the lip beside the stones
	for x in [[115.0, 142.0], [578.0, 605.0], [115.0, 138.0], [582.0, 605.0], [115.0, 153.0], [567.0, 605.0], [115.0, 121.0], [599.0, 605.0]]:
		night.append(_dark(front, x[0], x[1]))
		edges.append(night[-1].get_parent())
	for x in [[115.0, 122.0], [597.0, 605.0]]:
		night.append(_dark(front, x[0], x[1]))
		corners.append(night[-1].get_parent())
	for id in ["left", "right"]:
		bodies[id] = _body(behind, W_BACK, false)
	for id in ["coil", "neck"]:
		shades[id] = _body(front, W_FRONT, true)
	head_shade = _head(front, true)
	for id in ["coil", "neck"]:
		bodies[id] = _body(front, W_FRONT, false)
	head = _head(front, false)
	sand = Grains.new()
	front.add_child(sand)
	_show(false)


## Everything of one layer is painted first and made less opaque as one picture, so no part of the serpent shows through another.
func _group(layer: Node) -> CanvasGroup:
	var c := CanvasGroup.new()
	c.self_modulate.a = OPACITY
	layer.add_child(c)
	return c


func _build_sheet() -> void:
	mid = SubViewport.new()
	mid.transparent_bg = true
	mid.disable_3d = true
	mid.size_2d_override_stretch = true
	mid.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mid)
	sheet = MeshInstance3D.new()
	sheet.mesh = QuadMesh.new()
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.visible = false
	var m := ShaderMaterial.new()
	m.shader = SHEET_SHADER
	m.set_shader_parameter("pic", mid.get_texture())
	m.set_shader_parameter("opacity", OPACITY)
	sheet.material_override = m
	game.world.add_child(sheet)


## The sheet fills the screen from just behind the stones. The camera looks from off the axis: what is further away has its middle lower.
func _fit_sheet() -> void:
	sheet.visible = out > 0.0
	mid.render_target_update_mode = SubViewport.UPDATE_ALWAYS if sheet.visible else SubViewport.UPDATE_DISABLED
	if not sheet.visible:
		return
	var far: float = (game.CAM_D + game.Z_MAP - SHEET_Z) / game.CAM_D
	var middle: float = -((state.vis.y * 0.5) - game.BOARD_POS.y - game.layout_y) / game.PX
	mid.size = get_viewport().size
	mid.size_2d_override = Vector2i(state.vis)
	(sheet.mesh as QuadMesh).size = state.vis / game.PX * far
	sheet.position = Vector3(3.0, game.EYE_Y + (middle - game.EYE_Y) * far, SHEET_Z)
	(sheet.material_override as ShaderMaterial).set_shader_parameter("behind", lerpf(0.66, 0.30, state.night))


func _process(dt: float) -> void:
	_read()
	_follow()
	front_layer.visible = game.hud.visible
	_tick(0.0 if game.paused or game.choosing_upgrade else dt, state)
	if mid != null:
		_fit_sheet()


## The front layer stands on the pillars: it swings, comes closer and rolls with the camera of the run.
func _follow() -> void:
	var cam: Camera3D = game.cam
	var near: float = cam.size * game.CAM_D * game.PX / (cam.near * state.vis.x)
	var centre := state.vis * 0.5
	var eye := Vector2(centre.x, game.BOARD_POS.y + game.layout_y - game.EYE_Y * game.PX)      # the axis of the camera on the screen
	var swing: Vector2 = Vector2(-(cam.position.x - 3.0), cam.position.y - game.EYE_Y) * game.PX
	front_layer.rotation = cam.rotation.z
	front_layer.scale = Vector2.ONE / near
	front_layer.offset = centre + (eye - centre) / near + (swing - eye).rotated(cam.rotation.z) / near


func _read() -> void:
	var s := state
	var b = game.board
	s.brim = b.position.y
	s.vis = get_viewport().get_visible_rect().size
	s.night = smoothstep(0.15, 1.0, game.hour)
	s.still = Settings.reduce_motion()
	s.ambient = Settings.gfx("gfx_ambient")
	s.lost = game.game_over or b.over
	s.tops.clear()
	var best := 1e9
	for c in 6:
		var y: float = s.brim + 960.0
		for r in b.ROWS:
			if b.grid[r][c] != null and not b._arriving(r, c):
				y = s.brim + r * 80.0 - b.rise_offset
				break
		s.tops.append(y)
		if y < best - 0.5:
			best = y
			s.peak = c
	s.focus = Vector2(160.0 + 80.0 * s.peak, best + 30.0)
	s.step = game.tower_alarm.step()


## A strip of the night; the pillars stop at the wall, so the stones are never covered.
func _dark(layer: Node, x0: float, x1: float) -> ColorRect:
	var clip := Control.new()
	clip.position = Vector2(x0, 0)
	clip.size = Vector2(x1 - x0, 700)
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(clip)
	var r := ColorRect.new()
	r.position = Vector2(-x0, 0)
	r.size = Vector2(720, 700)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = DARK_SHADER
	m.set_shader_parameter("ink", Nilo.NIGHT)
	m.set_shader_parameter("box", Vector2(720, 700))
	r.material = m
	clip.add_child(r)
	return r


func _body(layer: Node, w: float, cast: bool) -> Body:
	var b := Body.new()
	b.w = w
	b.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var m := ShaderMaterial.new()
	m.shader = BODY_SHADER
	m.set_shader_parameter("skin", SKIN)
	m.set_shader_parameter("grain", GRAIN)
	m.set_shader_parameter("body_w", w)
	m.set_shader_parameter("period", SKIN_PX.x / SKIN_PX.y * w)
	m.set_shader_parameter("cast", 1.0 if cast else 0.0)
	if w == W_BACK:
		m.set_shader_parameter("light", Vector2(0.0, -0.75))
		m.set_shader_parameter("rim", 0.5)
	b.material = m
	if not cast:
		mats.append(m)
	layer.add_child(b)
	return b


func _head(layer: Node, cast: bool) -> Node2D:
	var n: Node2D = Head.new()
	n.up = HEAD_UP
	n.jaw = HEAD_JAW
	n.cast = cast
	var m := ShaderMaterial.new()
	m.shader = HEAD_SHADER
	m.set_shader_parameter("cast", 1.0 if cast else 0.0)
	n.material = m
	n.scale = Vector2.ONE * HEAD_K
	if not cast:
		head_mat = m
	layer.add_child(n)
	return n


func _tick(dt: float, s: State) -> void:
	var step: int = 0 if s.lost else s.step
	if step == 0 and out <= 0.0:
		_show(false)
		return
	if step > 0 and out <= 0.0:
		right = s.peak >= 3
	out = 2.2 if step > 0 else maxf(0.0, out - dt)
	_show(true)
	var calm: bool = s.still
	if not calm:
		t += dt
		flow += dt * [150.0, 34.0, 52.0, 78.0][step]
	var b: float = s.brim
	# behind the tower: two drops, at both sides of the god; the whole curve fits between the walls of the well (137 to 583), sway included
	var low := [-90.0, b + 88.0, b + 104.0, b + 112.0]
	_drop("left", 222.0, drop_l.go(low[step], dt), 1.0, calm)
	_drop("right", 498.0, drop_r.go(low[step] - 16.0, dt), -1.0, calm)
	# over the pillars
	var c := coil.go([-120.0, -120.0, b + 112.0, b + 122.0][step], dt)
	_coil(c, b, calm)
	_neck(dt, s, step, calm)
	_colours(s)
	var reach := dusk.go([0.0, 70.0, 130.0, 200.0][step], dt)
	for i in edges.size():
		var col := 0 if i % 2 == 0 else 5
		if i < 2 or i in [4, 5]:
			edges[i].size.y = b - (BrimFrieze.TALL * (1.0 - game.brim_frieze.broken.gone[i]) if i < 2 else 54.0)      # the frieze of the brim stays in sight until it falls
		else:
			var free: float = maxf(0.0, s.tops[col] - b + 3.0)
			edges[i].position.y = b + (0.0 if i < 4 else free)
			edges[i].size.y = free if i < 4 else maxf(0.0, 320.0 - free)
			(edges[i].get_child(0) as Control).position.y = -edges[i].position.y
	var wide := 14.0 if game._pillar_style() == "papiro" else 0.0            # its round top stands in front of the ends of the frieze
	for i in 2:
		corners[i].position = Vector2(115.0 if i == 0 else 597.0 - wide, b - BrimFrieze.TALL)
		corners[i].size = Vector2(7.0 if i == 0 else 8.0, BrimFrieze.TALL) + Vector2(wide, 0)
		(corners[i].get_child(0) as Control).position = -corners[i].position
	for m in mats + ([head_mat] as Array[ShaderMaterial]):
		m.set_shader_parameter("night", Nilo.NIGHT)
		m.set_shader_parameter("reach", b + 2.0)
	for n in night:
		n.visible = reach > 1.0
		n.material.set_shader_parameter("reach", 230.0 + (b - 270.0) * smoothstep(0.0, 70.0, reach) + reach)
		n.material.set_shader_parameter("ink", Nilo.NIGHT)
	# sand: a puff when the coil lands on the pillar, crumbs from under it while it squeezes
	var px := 0.0 if right else 620.0
	if c > b + 90.0 and not landed:
		landed = true
		if not calm and s.ambient:
			sand.puff(34, Rect2(px + 10.0, c - 40.0, 90.0, 44.0), Vector2(0, -60), Vector2(130, 90), 0.8, 3.4, SAND)
	elif c < b:
		landed = false
	if landed and step == 3 and not calm and s.ambient and rng.randf() < dt * 16.0:
		sand.puff(1, Rect2(px + 26.0, c - 130.0, 70.0, 110.0), Vector2(0, 20), Vector2(40, 30), 0.9, 3.0, SAND)
	sand.tick(dt)


func _show(on: bool) -> void:
	for d in [bodies, shades]:
		for id in d:
			d[id].visible = on
	head.visible = on
	head_shade.visible = on
	sand.visible = on
	for n in night:
		n.visible = on


## One hanging drop, as in the painting: narrow at the top, the back turned inwards.
func _drop(id: String, cx: float, y: float, turns: float, calm: bool) -> void:
	var b: Body = bodies[id]
	b.visible = y > 60.0
	if not b.visible:
		return
	var sw := 0.0 if calm else sin(t * 0.9 + (0.0 if turns > 0.0 else 1.9)) * 6.0
	var br := 0.0 if calm else sin(t * 1.35 + cx) * 2.0
	var top := y - 330.0
	var p := [Vector2(-27, top - 40), Vector2(-27, top + 30), Vector2(-29, y - 190), Vector2(-40, y - 105), Vector2(-51 - br, y - 52), Vector2(-37, y - 12), Vector2(0, y + 3 + br)]
	var line := PackedVector2Array()
	for q in p:
		line.append(q)
	for i in range(p.size() - 2, -1, -1):
		line.append(Vector2(-p[i].x, p[i].y))
	for i in line.size():
		var k := clampf((line[i].y - (y - 240.0)) / 240.0, 0.0, 1.0)
		line[i] = Vector2(cx + line[i].x * turns + sw * k * k, line[i].y)
	b.side = turns
	b.swell = 0.0 if calm else 0.035
	var pts := smooth(line)
	b.origin = length(pts) * 0.5
	b.flow = flow * turns
	b.lay(pts)


## The coil on the pillar opposite the head: it comes down the front of the stone and goes round behind the edge of the screen.
func _coil(y: float, brim: float, calm: bool) -> void:
	var on := y > -40.0
	for d in [bodies, shades]:
		d.coil.visible = on
	if not on:
		return
	var sw := 0.0 if calm else sin(t * 0.8 + 0.7) * 5.0
	var sq := 0.0 if calm else sin(t * 1.7) * 2.5
	var line := PackedVector2Array([Vector2(88, y - 470), Vector2(86, y - 300), Vector2(74 + sw * 0.4, y - 180), Vector2(80 + sw, y - 84), Vector2(66 + sq, y - 22), Vector2(24, y + 8), Vector2(-34, y + 4), Vector2(-80, y - 18)])
	if not right:
		for i in line.size():
			line[i].x = 720.0 - line[i].x
	var pts := smooth(line)
	for d in [shades, bodies]:
		var b: Body = d.coil
		b.side = 1.0 if right else -1.0
		b.side = -b.side
		b.flow = flow
		b.origin = length(pts)
		b.swell = 0.0 if calm else 0.04
		b.lay(pts)
	shades.coil.position = Vector2(9, 12)


## The neck hangs from the dark at the top; the head leans over the wall, looks at the highest stone, tastes the air and, at the brim, strikes.
func _neck(dt: float, s, step: int, calm: bool) -> void:
	var b: float = s.brim
	var hurt := step == 3
	if hurt and not calm:
		wait -= dt
		if wait <= 0.0:
			strike = 1.0
			if s.ambient:
				sand.puff(12, Rect2(628.0 if right else 20.0, hy.x - 10.0, 72.0, 30.0), Vector2(0, 30), Vector2(60, 40), 0.8, 3.0, SAND)
			wait = rng.randf_range(1.0, 1.9)
	strike = maxf(0.0, strike - dt / 0.62)
	var q := 1.0 - strike
	var draw_back := smoothstep(0.0, 0.30, q) * (1.0 - smoothstep(0.30, 0.40, q)) if strike > 0.0 else 0.0
	var lunge := smoothstep(0.32, 0.42, q) * (1.0 - smoothstep(0.55, 1.0, q)) if strike > 0.0 else 0.0
	# the head never hides a stone: with one beside it, it stays over the pillar and strikes from there
	var tight := 1.0 if s.tops[5 if right else 0] < b + 100.0 else 0.0
	room = move_toward(room, 1.0 - tight, dt * 4.0)
	var x := hx.go(lerpf(-20.0, [0.0, 0.0, 6.0, 14.0][step], room) - 16.0 * draw_back + 26.0 * lunge * room, dt)
	var y := hy.go([-190.0, -190.0, b - 62.0, b - 66.0][step] - 12.0 * draw_back + 8.0 * lunge, dt)
	var r := turn.go([70.0, 66.0, 50.0, 40.0][step] + 8.0 * draw_back - 16.0 * lunge, dt)
	var g := gape.go((0.0 if not hurt else 13.0 + 6.0 * draw_back + 21.0 * lunge), dt)
	var sway := Vector2.ZERO if calm else Vector2(sin(t * 1.25) * 5.0, sin(t * 1.9 + 0.6) * 3.5)
	var tilt := 0.0 if calm else sin(t * 1.05 + 1.0) * 3.5
	# the highest stone pulls the look
	var far := clampf((s.focus.x - 360.0) / 240.0 * (1.0 if right else -1.0), -1.0, 1.0)
	tilt += far * 6.0
	var on := y > -120.0
	for n in [head, head_shade, bodies.neck, shades.neck]:
		n.visible = on
	if not on:
		return
	var ang := deg_to_rad(r + tilt)
	var joint := Vector2(690.0 - x, y) + sway
	var m := 1.0 if right else -1.0
	if not right:
		joint.x = 720.0 - joint.x
	var dir := NECK_DIR.rotated(-ang)
	dir.x *= m
	var line := PackedVector2Array([Vector2(360.0 + 318.0 * m, y - 420.0), Vector2(360.0 + 322.0 * m, y - 250.0), joint + dir * 120.0 + Vector2(6.0 * m, -10.0), joint + dir * 58.0, joint, joint - dir * 26.0])
	var pts := smooth(line)
	for d in [shades, bodies]:
		var n: Body = d.neck
		n.side = -m
		n.nape = 92.0
		n.flow = 0.0
		n.origin = length(pts)
		n.swell = 0.0
		n.lay(pts)
	shades.neck.position = Vector2(10, 14)
	# the tongue: one quick flick, at irregular times
	if not calm:
		lick_wait -= dt
		if lick_wait <= 0.0 and lick < 0.0:
			lick = 0.0
			lick_wait = rng.randf_range(0.8, 2.0) if hurt else rng.randf_range(1.6, 3.4)
		if lick >= 0.0:
			lick += dt / 0.55
			if lick >= 1.0:
				lick = -1.0
	for h in [head_shade, head]:
		h.position = joint + (Vector2(10, 14) if h == head_shade else Vector2.ZERO)
		h.rotation = -ang * m
		h.scale = Vector2(HEAD_K * m, HEAD_K)
		h.gape = deg_to_rad(g)
		h.lick = lick
		h.tongue = lerpf(0.42, 1.0, room)
		h.t = t
		h.queue_redraw()


func _colours(s) -> void:
	var nk: float = s.night
	var day := Color(1, 1, 1).lerp(Color(0.60, 0.60, 0.86), nk)
	for m in mats:
		m.set_shader_parameter("tint", day)
		m.set_shader_parameter("rim_col", Color(1.0, 0.70, 0.42).lerp(Color(0.55, 0.62, 1.0), nk))
	head_mat.set_shader_parameter("tint", day)


static func smooth(ctrl: PackedVector2Array) -> PackedVector2Array:
	var c := Curve2D.new()
	c.bake_interval = 5.0
	var n := ctrl.size()
	for i in n:
		var a := ctrl[maxi(i - 1, 0)]
		var b := ctrl[mini(i + 1, n - 1)]
		var h := (b - a) / 6.0
		var prev := ctrl[i].distance_to(a)
		var next := ctrl[i].distance_to(b)
		var tan := (b - a).normalized()
		c.add_point(ctrl[i], -tan * prev / 3.0 if i > 0 else Vector2.ZERO, tan * next / 3.0 if i < n - 1 else Vector2.ZERO)
	return c.get_baked_points()


static func length(p: PackedVector2Array) -> float:
	var l := 0.0
	for i in p.size() - 1:
		l += p[i].distance_to(p[i + 1])
	return l
