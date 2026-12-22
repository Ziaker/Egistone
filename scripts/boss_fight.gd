class_name BossFight
extends Node
## Boss fight (GDD §8.4, creator 2026-12-21): another god curses the board every CURSE_EVERY s while the player scores the
## points of the fight. This node owns the curse clock, the boss's portrait on the HUD and its reactions; the curses
## themselves are board rules (scripts/board.gd), their look is scripts/fx/boss_fx.gd and the end is
## scripts/ui/boss_defeat.gd. Created by game_3d (Journey Trials, and every ENDLESS_EVERY phases in Endless).

const BossFx = preload("res://scripts/fx/boss_fx.gd")
const BossDefeat = preload("res://scripts/ui/boss_defeat.gd")

const CURSE_EVERY := 10.0
const CAST_ICON := 1.5           # s the boss stays on the magic icon
const LAST_STAND := 0.9          # share of the points from which the boss is in danger and shakes
const SCARE_SEQUENCE := 4        # "more than 3" consecutive matches put the boss in danger
const SCARE_TIME := 2.0          # s, the same as the player's advantage icon
const ENDLESS_EVERY := 10        # a boss on phases 10, 20, 30...
const SCORCH_COUNT := 2
const BLUE_COUNT := 2
const BLUE := Color("2f66e0")

# feel (seconds, px): anticipation -> cast -> comet -> impact
const CHARGE := 0.6
const RELEASE := 0.30
const FLIGHT := 0.40
const ENTER := 0.95
const ENTER_HIT := 0.62
const SMALL := 0.84              # both portraits share the space of one
const PLAYER_OFF := Vector2(-77, 0)
const BOSS_POS := Vector2(334, 4)

var game
var id := ""
var from_score := 0
var target := 1
var win_time := 0.0
var fx                           # scripts/fx/boss_fx.gd
var player_off := Vector2.ZERO
var player_scale := 1.0

var enter_t := 0.0
var cast_left := 0.0
var release_t := -1.0
var casting := ""
var scared_left := 0.0
var defeated := false
var slot: Control
var veil: ColorRect
var line: Control
var _tex := {}                   # icon -> {tex, shadow, halos}
var _icon := ""
var _pop := 0.0
var _flash := 0.0
var _knock := 0.0                # px, spring pushed by the player's hits
var _knock_v := 0.0
var _veil := 0.0
var _hit_done := false


static func can_fight(god: String) -> bool:
	return Journey.CURSES.has(god)


func setup(p_game, p_id: String, p_from: int, p_target: int) -> void:
	game = p_game
	id = p_id
	from_score = p_from
	target = p_target
	fx = BossFx.new()
	game.world.add_child(fx)
	fx.setup(game)
	_load_icons()
	_build_hud()
	game.board.scorch_done.connect(_on_scorch_done)
	game.board.bind_refused.connect(_on_bind_refused)
	game.board.bind_ended.connect(_on_bind_ended)
	game.board.doom_triggered.connect(_on_doom_triggered)
	game.board.doom_dropped.connect(_on_doom_dropped)


func progress() -> float:
	return clampf(float(game.score - from_score) / float(maxi(1, target)), 0.0, 1.0)


# =====================================================================================================
# Rules (called by game_3d only while the run is live)
# =====================================================================================================

## Advances the fight; true once the points were made and the board came to rest.
func update(delta: float) -> bool:
	if enter_t < ENTER:
		return false
	if game.score - from_score >= target:
		if game.board.chain > 1 or game.board.any_clearing():
			return false
		win_time = game.time
		return true
	cast_left = maxf(0.0, cast_left - delta)
	if game.seq_level >= SCARE_SEQUENCE:
		scared_left = SCARE_TIME
	else:
		scared_left = maxf(0.0, scared_left - delta)
	if release_t >= 0.0:
		release_t -= delta
		if release_t < 0.0:
			_release()
	game.boss_curse_t -= delta
	if game.boss_curse_t <= 0.0:
		game.boss_curse_t = CURSE_EVERY
		cast(next_curse())
	return false


## A random curse, never the one cast before it.
func next_curse() -> String:
	var pool: Array = (Journey.CURSES[id] as Array).duplicate()
	pool.erase(game.boss_last_curse)
	return pool[game.board.rng.randi_range(0, pool.size() - 1)]


## The boss changes to the magic icon, winds up, and RELEASE s later the curse leaves its hands.
func cast(curse: String) -> void:
	game.boss_last_curse = curse
	casting = curse
	cast_left = CAST_ICON
	release_t = RELEASE
	_veil = 1.0
	game._sfx("anubis_linen_cast" if curse == "bind" else "anubis_duat_cast", 1.0, -3.0)
	game._shake(0.14)
	Settings.haptic(18, 0.35)


func _release() -> void:
	var b = game.board
	var from: Vector3 = game._coin_fx_world(_portrait_px() + Vector2(0, 24))
	game._shake(0.12)
	match casting:
		"scorch":
			var cells: Array = b.pick_scorch(SCORCH_COUNT)
			for i in cells.size():
				var cell: Vector2i = cells[i]
				var block = b.grid[cell.y][cell.x]
				fx.shoot(from, block, FLIGHT, "blue", 1.0, _land_scorch.bind(block), 0.09 * i)
		"bind":
			var row: int = b.pick_bind_row()
			if row >= 0:
				var anchor = null
				for c in Board.COLS:
					if b.grid[row][c] != null:
						anchor = b.grid[row][c]
				var y: float = game._cell_xy(Vector2i(0, row)).y
				for i in 2:
					fx.shoot(from, Vector3(6.1, y + (0.28 if i == 0 else -0.28), 0.7), FLIGHT, "linen", 1.0,
						_land_bind.bind(anchor) if i == 1 else func() -> void: pass, 0.05 * i)
		"doom":
			for i in 5:
				fx.shoot(from, Vector3(0.6 + 1.2 * i, 0.1, 0.7), FLIGHT + 0.05 * i, "red", 0.9,
					_land_doom if i == 4 else func() -> void: pass)
		"blue":
			for i in BLUE_COUNT:
				fx.shoot(from, Vector3(1.6 + 2.8 * i, 0.9, 0.7), FLIGHT, "blue", 1.25,
					_land_blue if i == BLUE_COUNT - 1 else func() -> void: pass)


func _cell_of(block) -> Vector2i:
	for r in Board.ROWS:
		for c in Board.COLS:
			if game.board.grid[r][c] != null and is_same(game.board.grid[r][c], block):
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _land_scorch(block) -> void:
	var cell := _cell_of(block)
	if not game.board.scorch(cell):
		# the player cleared the block while the comet flew: it lands on another one
		var again: Array = game.board.pick_scorch(1)
		if again.is_empty():
			return
		cell = again[0]
		game.board.scorch(cell)
	var at: Vector3 = fx.block_pos(game.board.grid[cell.y][cell.x])
	fx.ring(at, fx.BLUE_GRAD, 2.4)
	fx.sparks(at, Color(0.25, 0.58, 1.0), 16, 1.0)
	_hurt_player(0.26)
	game._sfx("shatter", 1.35, -8.0)


func _land_bind(anchor) -> void:
	var row := _cell_of(anchor).y
	if row < 0:
		row = game.board.pick_bind_row()
	if game.board.bind_row(row).is_empty():
		return
	game._sfx("anubis_mummy_wrap", 1.0, -2.0)
	_hurt_player(0.20)


func _land_doom() -> void:
	game.board.doom_armed = true
	for c in Board.COLS:
		fx.sparks(Vector3(0.5 + c, 0.1, 0.5), Color(1.0, 0.24, 0.12), 5, 0.8)
	game._sfx("heart", 0.8, 0.0)
	_hurt_player(0.20)


func _land_blue() -> void:
	if game.board.drop_mummies(BLUE_COUNT, true) <= 0:
		return
	game._banner(tr("BANNER_BLUE_MUMMY_ATTACK"), "mummyblue")
	game._sfx("shatter", 0.62, -2.0)
	_hurt_player(0.34)


func _hurt_player(shake: float) -> void:
	game._shake(shake)
	game._hitstop(0.05)
	Settings.haptic(26, 0.5)
	game._portrait_trigger_emotion("danger", 2.0)


func _on_scorch_done(cell: Vector2i) -> void:
	fx.forged(cell)
	game._shake(0.24)
	game._hitstop(0.04)
	game._sfx("slam", 1.25, -4.0, 0.05)
	Settings.haptic(24, 0.5)


func _on_bind_refused(cell: Vector2i) -> void:
	fx.tug_row(cell)
	game._sfx("anubis_linen_tick", 0.8, -4.0, 0.08)
	Settings.haptic(10, 0.25)


func _on_bind_ended(_cells: Array) -> void:
	game._sfx("anubis_linen_end", 1.0, -5.0)


func _on_doom_triggered(count: int, center: Vector2) -> void:
	var at: Vector3 = game._coin_fx_world(game.BOARD_POS + center + Vector2(0, game.layout_y))
	fx.ring(at, fx.RED_GRAD, 3.4, 0.4)
	for i in count:
		fx.shoot(at, Vector3(randf_range(0.4, 5.6), 1.0, 0.7), 0.42 + 0.03 * i, "red", 1.0, func() -> void: pass)
	game._sfx("anubis_duat_detonate", 0.9, -4.0)


func _on_doom_dropped(count: int) -> void:
	game._banner(tr("BANNER_RED_MUMMY_ATTACK"), "mummy")
	game._sfx("shatter", 0.62, -2.0)
	_hurt_player(0.24 + 0.03 * count)


## Every score of the player flies to the boss's portrait and knocks it back, harder with more points.
func on_player_hit(pts: int, at: Vector2) -> void:
	if defeated or enter_t < ENTER:
		return
	var power := clampf(0.35 + log(maxf(1.0, float(pts) / 30.0)) * 0.22, 0.35, 1.5)
	var from: Vector3 = game._coin_fx_world(at + Vector2(0, game.layout_y))
	fx.shoot(from, game._coin_fx_world(_portrait_px()), 0.36, "hit", 0.7 + 0.5 * power, _land_hit.bind(power))


func _land_hit(power: float) -> void:
	_knock_v += 330.0 * power
	_flash = minf(1.0, 0.45 + 0.4 * power)
	game._shake(0.05 * power)


## The points were made: the run waits while the defeat scene plays, then `done` gives the victory.
func defeat(done: Callable) -> void:
	defeated = true
	game.choosing_upgrade = true   # no input, no pause, no save while the scene plays
	game.board.running = false
	game._end_sequence()
	game._end_aim_ui()
	Engine.time_scale = 1.0
	fx.clear()
	clear_curses()
	slot.visible = false
	var scene = BossDefeat.new()
	scene.finished.connect(func() -> void:
		game.choosing_upgrade = false
		done.call(), CONNECT_ONE_SHOT)
	scene.play(game, id, _tex, _portrait_px())


func clear_curses() -> void:
	game.board.doom_armed = false
	game.board.doom_left = 0
	for row in game.board.grid:
		for b in row:
			if b != null:
				b.bound = 0.0
				b.scorch = 0.0


## Endless: the run goes on without the boss.
func leave() -> void:
	game.seq_widget.position = Vector2.ZERO
	game.hudb_phase.position.x -= 6.0
	for n in [slot, veil, line, fx]:
		n.queue_free()
	queue_free()


# =====================================================================================================
# HUD: the boss's portrait
# =====================================================================================================

func _load_icons() -> void:
	var base := "res://assets/ui/hud_b/portrait_%s" % id
	_tex[""] = _icon_set(base + ".png")
	for e in game.PORTRAIT_REACTIONS[id]:
		_tex[e] = _icon_set(String(game.PORTRAIT_REACTIONS[id][e]))


func _icon_set(path: String) -> Dictionary:
	var base := path.get_basename()
	var out := {"tex": load(path), "shadow": load(base + "_shadow.png"), "halos": []}
	for i in 3:
		out.halos.append(load("%s_halo_%d.png" % [base, i]))
	return out


func _build_hud() -> void:
	veil = ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = Shader.new()
	vm.shader.code = """shader_type canvas_item;
uniform float k = 0.0;
uniform vec3 col : source_color = vec3(0.02, 0.06, 0.30);
void fragment() {
	float d = length((UV - vec2(0.57, 0.08)) * vec2(0.75, 1.0));
	COLOR = vec4(col, k * mix(0.62, 0.30, smoothstep(0.0, 0.9, d)));
}"""
	veil.material = vm
	game.hud.add_child(veil)
	game.hud.move_child(veil, game.hud_top.get_index())   # over the scene, under the cards
	slot = Control.new()
	slot.position = BOSS_POS
	slot.size = Vector2(152, 196)
	slot.pivot_offset = Vector2(76, 110)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.visible = false
	game.hud_top.add_child(slot)
	slot.add_child(game.DrawBox.new(_draw_portrait, Vector2(152, 196)))
	var hot = game.DrawBox.new(func(ci: Control) -> void:
		if _flash > 0.01:
			_portrait_quad(ci, _tex[_icon].tex, Color(1.0, 0.86, 0.62, _flash * maxf(0.25, Settings.flash_scale()))), Vector2(152, 196))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	hot.material = add
	slot.add_child(hot)
	line = game.DrawBox.new(_draw_line, Vector2(720, 240))
	line.visible = false
	game.hud_top.add_child(line)


func _portrait_px() -> Vector2:
	return game.hud_top.get_global_transform_with_canvas() * (BOSS_POS + Vector2(76, 110))


## Which icon the boss shows: defeat > magic (casting) > danger (90 %, or the player's sequence) > advantage (the player is
## in danger) > neutral. Once the player lost, victory.
func icon() -> String:
	if defeated:
		return "defeat"
	if game.game_over:
		return "victory"
	if cast_left > 0.0:
		return "spell"
	if progress() >= LAST_STAND or scared_left > 0.0:
		return "danger"
	if game.portrait_emotion == "danger" or game.board.in_danger():
		return "advantage"
	return ""


func _process(delta: float) -> void:
	if game == null or game.paused:
		return
	var real := delta / maxf(0.05, Engine.time_scale)
	if not game.intro_active and enter_t < ENTER:
		_enter(real)
	var want := icon()
	if want != _icon:
		_icon = want
		_pop = 1.0
	_pop = maxf(0.0, _pop - real / 0.42)
	_flash = maxf(0.0, _flash - real * 5.0)
	_veil = maxf(0.0, _veil - real / 0.75)
	(veil.material as ShaderMaterial).set_shader_parameter("k", _veil * _veil * (0.4 + 0.6 * Settings.flash_scale()))
	# damped spring: the hits push the portrait away and it comes back
	_knock_v += (-620.0 * _knock - 22.0 * _knock_v) * minf(real, 0.033)
	_knock = clampf(_knock + _knock_v * minf(real, 0.033), -16.0, 22.0)
	if enter_t >= ENTER:
		_pose_portrait()
	for ch in slot.get_children():
		ch.queue_redraw()
	line.visible = enter_t >= ENTER and not defeated and not game.game_over
	line.queue_redraw()


func _pose_portrait() -> void:
	var t: float = game.time / maxf(0.05, Engine.time_scale)
	var calm := 0.0 if Settings.reduce_motion() else 1.0
	var off := Vector2(_knock, 1.5 - 1.5 * cos(TAU * fmod(t, 2.9) / 2.9))
	var rot := _knock * 0.006
	var sc := SMALL
	if progress() >= LAST_STAND and not defeated:
		# last stand: it cannot hide the fear any more
		off += Vector2(sin(t * 71.0), cos(t * 83.0) * 0.7) * 3.2 * calm
		rot += sin(t * 57.0) * 0.028 * calm
	var charge := clampf(1.0 - game.boss_curse_t / CHARGE, 0.0, 1.0) if release_t < 0.0 else 0.0
	if charge > 0.0:
		sc *= 1.0 - 0.09 * charge
		off += Vector2(sin(t * 60.0), cos(t * 49.0)) * 1.6 * charge * calm
	if cast_left > 0.0:
		var u := CAST_ICON - cast_left
		sc *= 1.0 + 0.24 * exp(-u * 6.0) * cos(u * 16.0) * (0.4 + 0.6 * calm)
	elif _pop > 0.0:
		var k := 1.0 - _pop
		sc *= 1.0 + 0.13 * sin(PI * clampf(k / 0.55, 0.0, 1.0)) * (0.4 + 0.6 * calm)
	slot.position = BOSS_POS + off
	slot.rotation = rot
	slot.scale = Vector2.ONE * sc


## The player's portrait gives way and the boss slams in from the right.
func _enter(real: float) -> void:
	enter_t = minf(ENTER, enter_t + real)
	var a := clampf(enter_t / 0.40, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - a, 3.0)
	player_off = PLAYER_OFF * e
	player_scale = lerpf(1.0, SMALL, e)
	slot.visible = enter_t > 0.22
	var u := clampf((enter_t - 0.22) / (ENTER_HIT - 0.22), 0.0, 1.0)
	var fall := u * u * u
	slot.position = BOSS_POS + Vector2(430, -60) * (1.0 - fall)
	slot.rotation = 0.5 * (1.0 - fall)
	slot.scale = Vector2.ONE * lerpf(1.7, SMALL, fall)
	if enter_t >= ENTER_HIT and not _hit_done:
		_hit_done = true
		game.hudb_phase.position.x += 6.0
		game.board.rise_pause = maxf(game.board.rise_pause, 1.0)
		game._impact(2, 0.42, _portrait_px() - Vector2(0, game.layout_y))
		game._sfx("slam", 0.95, -1.0)
		_flash = 0.8
		_knock_v = -260.0
	if _hit_done:
		var v := (enter_t - ENTER_HIT) / (ENTER - ENTER_HIT)
		player_off = PLAYER_OFF + Vector2(-9.0 * sin(PI * clampf(v * 1.4, 0.0, 1.0)), 0)
		slot.position = BOSS_POS + Vector2(_knock, 0)
		slot.scale = Vector2.ONE * SMALL * (1.0 + 0.10 * exp(-v * 4.0) * cos(v * 9.0))


## The boss looks at the player: its art is mirrored.
func _portrait_quad(ci: Control, t: Texture2D, col := Color.WHITE, off := Vector2.ZERO) -> void:
	var w := 184.0
	var h := w * float(t.get_height()) / float(t.get_width())
	ci.draw_set_transform(Vector2(152, 0) + off, 0.0, Vector2(-1, 1))
	ci.draw_texture_rect(t, Rect2(-16, -16, w, h), false, col)
	ci.draw_set_transform(Vector2.ZERO)


func _draw_portrait(ci: Control) -> void:
	var s: Dictionary = _tex[_icon]
	_portrait_quad(ci, s.shadow, Color.WHITE, Vector2(7, 9))
	_portrait_quad(ci, s.tex)
	_portrait_quad(ci, s.halos[game._hudb_boil()], Color.WHITE)


## The time to the next curse: a pencil line under the boss, the twin of the sequence line under the player. It drains
## towards the boss's outer side and blinks in the last 3 s.
func _draw_line(ci: Control) -> void:
	var frac := clampf(game.boss_curse_t / CURSE_EVERY, 0.0, 1.0)
	var pts := PackedVector2Array()
	for k in 25:
		var u := float(k) / 24.0
		if u > frac:
			break
		pts.append(Vector2(464.0 - 108.0 * u, 203.0 + 0.8 * sin(u * 17.0 + float(game._hudb_boil()) * 2.1)))
	if pts.size() < 2:
		return
	var col: Color = game.HUDB_CREAM
	if game.boss_curse_t <= 3.0:
		col = col.lerp(Color("4f8dff"), 0.5 + 0.5 * sin(game.time * 14.0))
	ci.draw_polyline(pts, Color(game.HUDB_SEPIA, 0.85), 8.0, true)
	ci.draw_polyline(pts, col, 4.0, true)
