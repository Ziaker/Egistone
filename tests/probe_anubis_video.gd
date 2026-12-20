extends SceneTree
## Anubis 4-spell showcase v2, recorded with Movie Maker (creator, 2026-12-19):
##  1 Wandering Mummy Lv.3: 1.5 s bandaging on the blocks -> mummies walk ONLY during the rise stop (swap A = 5-match
##    stop, swap B = 4-match stop) until the match; negatives become white universal mummies.
##  2 Linen Bindings: one continuous 3-loop coil stroke; discreet linen strip on the well rim.
##  3 Ankh of Return: ankh glyph, 3 s picker INSIDE the board on the top threshold, then place on a block.
##  4 Duat Flames: scales glyph; low-opacity flame field at the foot of the well (in front of blocks, behind the
##    sand) + low-opacity flame shader on the burned block; forced match shows the symbol detonation.
##   godot --path . --resolution 720x1280 --write-movie captures/anubis/anubis.avi --fixed-fps 30 \
##         -s res://tests/probe_anubis_video.gd -- --fresh

const Mid := Vector2(360, 690)
const DT := 1.0 / 30.0

var game
var t0 := 0.0


func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _btn(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e


func _cell_screen(cell: Vector2i) -> Vector2:
	return Vector2(120.0 + float(cell.x) * 80.0 + 40.0, 210.0 + float(cell.y) * 80.0 + 40.0)


func _tap_cell(cell: Vector2i) -> void:
	game._on_aim_input(_btn(_cell_screen(cell), true))


func _charge(sid: String, lvl: int) -> void:
	game.spells.spells[sid].charge = 100.0
	game.spells.spells[sid].cooldown = 0.0
	game.spells.spells[sid].level = lvl


## Draws one stroke over `dur` seconds of real time through the game's own aim handler.
func _stroke(points: Array, dur: float = 0.22) -> void:
	if points.is_empty():
		return
	game._on_aim_input(_btn(points[0], true))
	await _wait(0.03)
	var total := 0.0
	for i in range(1, points.size()):
		total += (points[i] as Vector2).distance_to(points[i - 1])
	var per_px: float = dur / maxf(1.0, total)
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var n := maxi(1, int(a.distance_to(b) / 14.0))
		for k in range(1, n + 1):
			game._on_aim_input(_motion(a.lerp(b, float(k) / float(n))))
			await _wait(per_px * a.distance_to(b) / float(n))
	game._on_aim_input(_btn(points[points.size() - 1], false))
	await _wait(0.06)


func _circle(center: Vector2, rx: float, ry: float, n := 18) -> Array:
	var pts := []
	for k in n + 1:
		var a := TAU * float(k) / float(n)
		pts.append(Mid + center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## The 3-loop coil gesture (one continuous stroke on the new prolate-cycloid stencil).
func _spring() -> Array:
	var pts := []
	var a := 11.5
	var b := 94.0
	var turns := 3.0
	var x_shift := a * turns * TAU * 0.5
	for i in 61:
		var u := turns * TAU * float(i) / 60.0
		pts.append(Mid + Vector2(a * u - b * sin(u) - x_shift, -b * cos(u)))
	return pts


## Fresh board for a scene: no rising, no stop, no upgrade modals.
func _prep_board() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0


## Deterministic no-match board in rows 4..11 (rows 0..3 empty), colour t = (row + 2*col) mod 5.
func _fill_latin() -> void:
	for r in 12:
		for c in 6:
			game.board.grid[r][c] = null if r < 4 else game.board.new_block((r + c * 2) % 5)


func _run() -> void:
	await _wait(0.35)
	game.probe_lock = true
	var ach = root.get_node("Achievements")
	if ach.unlocked.is_connected(game._on_achievement):
		ach.unlocked.disconnect(game._on_achievement)   # clean showcase: no lifetime-stat toasts
	# the probe feeds the aim / ankh handlers directly; cut the overlays off from the real desktop mouse so a
	# stray cursor motion during recording cannot add points to the gesture
	if game.aim_overlay.gui_input.is_connected(game._on_aim_input):
		game.aim_overlay.gui_input.disconnect(game._on_aim_input)
	if game.ankh_overlay.gui_input.is_connected(game._on_ankh_input):
		game.ankh_overlay.gui_input.disconnect(game._on_ankh_input)
	game.skip_intro()
	await _wait(0.7)

	# ================= scene 1: Wandering Mummy Lv.3 =================
	_prep_board()
	_fill_latin()
	# bottom green pair: mummy at (0,11) walks right to (2,11) and matches (2,11)(3,11)(4,11)
	game.board.grid[11][0].t = 2
	game.board.grid[11][3].t = 2
	game.board.grid[11][4].t = 2
	# swap A (7,2)<->(7,3): closes a vertical 5-match of colour 1 in column 2 (rows 5..9) -> rise stop 0.8 s
	game.board.grid[5][2].t = 1
	game.board.grid[6][2].t = 1
	game.board.grid[7][2].t = 3
	game.board.grid[8][2].t = 1
	game.board.grid[9][2].t = 1
	game.board.grid[7][3].t = 1
	# swap B (8,4)<->(8,3): closes a vertical 4-match of colour 0 in column 4 (rows 6..9) -> rise stop 0.4 s
	game.board.grid[6][4].t = 0
	game.board.grid[7][4].t = 0
	game.board.grid[8][4].t = 2
	game.board.grid[9][4].t = 0
	game.board.grid[8][3].t = 0
	# negatives: red mummy + Apep rock -> white universal mummies at Lv.3
	game.board.grid[6][0].sp = "mummy"
	game.board.grid[6][5].sp = "scale"
	print("PROBE scene1 pre-matches=", game.board.find_matches().size())
	await _wait(0.45)
	_charge("mummy_path", 3)
	game._begin_spell_aim("mummy_path")
	await _wait(0.35)
	_tap_cell(Vector2i(0, 11))
	await _wait(0.30)
	_tap_cell(Vector2i(2, 10))
	await _wait(0.30)
	_tap_cell(Vector2i(5, 9))
	# 1.5 s bandaging animation on the 5 chosen blocks (no stop yet: they do not walk)
	await _wait(2.15)
	print("PROBE after wrap: wrap=", game.board.wrap_count(), " walk=", game.board.walk_count(), " pause=", game.board.rise_pause)
	print("PROBE swapA=", game.board.try_swap(7, 2), " pause=", game.board.rise_pause)
	await _wait(1.05)
	print("PROBE swapB=", game.board.try_swap(8, 4), " pause=", game.board.rise_pause, " walk=", game.board.walk_count())
	await _wait(2.9)

	# ================= scene 2: Linen Bindings =================
	_prep_board()
	_fill_latin()
	await _wait(0.5)
	_charge("linen_wrap", 1)
	game._begin_spell_aim("linen_wrap")
	await _wait(0.3)
	await _stroke(_spring(), 0.62)
	await _wait(4.5)
	await _wait(0.5)

	# ================= scene 3: Ankh of Return =================
	_prep_board()
	_fill_latin()
	await _wait(0.5)
	var dead := []
	for c in 5:
		dead.append(Vector2i(c, 11))
	game.board.destroy_cells(dead, false, "")
	await _wait(1.2)
	_charge("ankh_return", 2)
	game._begin_spell_aim("ankh_return")
	await _wait(0.3)
	await _stroke(_circle(Vector2(0, -150), 66, 96), 0.42)
	var body := [Mid + Vector2(-150, -20), Mid + Vector2(150, -20), Mid + Vector2(0, -20), Mid + Vector2(0, -54), Mid + Vector2(0, 240)]
	await _stroke(body, 0.46)
	await _wait(1.25)
	if game.ankh_rects.size() >= 3:
		print("PROBE ankh chips=", game.ankh_rects)
		var chip: Rect2 = game.ankh_rects[1]
		game._on_ankh_input(_btn(chip.get_center(), true))
		await _wait(0.8)
		game._on_ankh_input(_btn(_cell_screen(Vector2i(2, 9)), true))
		await _wait(0.95)

	# ================= scene 4: Duat Flames =================
	_prep_board()
	_fill_latin()
	await _wait(0.5)
	_charge("duat_flames", 1)
	game._begin_spell_aim("duat_flames")
	await _wait(0.3)
	await _stroke([Mid + Vector2(0, -104), Mid + Vector2(0, 96), Mid + Vector2(-44, 96), Mid + Vector2(44, 96)], 0.30)
	await _stroke([Mid + Vector2(-92, -76), Mid + Vector2(92, -76)], 0.22)
	var pan := []
	for k in 9:
		var a := PI * float(k) / 8.0
		pan.append(Mid + Vector2(-86.0 - cos(a) * 42.0, -28.0 + sin(a) * 34.0))
	await _stroke(pan, 0.24)
	await _wait(1.45)
	# force a horizontal match on the burned block so the detonation is visible
	var burned_cells := []
	for r in 12:
		for c in 6:
			var bb = game.board.grid[r][c]
			if bb != null and bool(bb.get("burn", false)):
				burned_cells.append(Vector2i(c, r))
	print("PROBE burned=", burned_cells)
	for p in burned_cells:
		var t: int = int(game.board.grid[p.y][p.x].t)
		var cols := [p.x + 1, p.x + 2] if p.x <= 3 else [p.x - 1, p.x - 2]
		for cc in cols:
			var nb2 = game.board.grid[p.y][cc]
			if nb2 != null and nb2.sp == "" and not bool(nb2.get("burn", false)):
				nb2.t = t
	await _wait(2.7)
	await _wait(0.6)
	print("ANUBIS PROBE END t=", game.time)
	quit(0)
