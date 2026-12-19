extends SceneTree
## Anubis 4-spell showcase, recorded with Movie Maker (creator, 2026-12-19): walking mummies (Lv.3 with negatives),
## Linen Bindings (3 loops), Ankh of Return (ankh glyph + 3s picker + replacement) and Duat Flames (scales glyph,
## burned blocks, detonation).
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


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e


func _circle(center: Vector2, rx: float, ry: float, n := 18) -> Array:
	var pts := []
	for k in n + 1:
		var a := TAU * float(k) / float(n)
		pts.append(Mid + center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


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
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.relic_offers_pending = 0
	# ---------- scene 1: Wandering Mummy Lv.3 ----------
	game.demo_reset(11, 8)
	game.spells.next_upgrade_score = 100000000
	game.score = 0
	game.board.rise_pause = 1e9
	# deterministic bottom rows: green (2) mummy at (0,11) walks to the pair at (3,11),(4,11)
	game.board.grid[10][0].t = 0; game.board.grid[10][1].t = 4; game.board.grid[10][2].t = 1
	game.board.grid[10][3].t = 0; game.board.grid[10][4].t = 1; game.board.grid[10][5].t = 4
	game.board.grid[11][0].t = 2; game.board.grid[11][1].t = 0; game.board.grid[11][2].t = 4
	game.board.grid[11][3].t = 2; game.board.grid[11][4].t = 2; game.board.grid[11][5].t = 1
	game.board.grid[8][0].sp = "mummy"   # red mummy -> white universal mummy at Lv.3
	game.board.grid[8][5].sp = "scale"   # Apep rock -> white universal mummy at Lv.3
	await _wait(0.45)
	_charge("mummy_path", 3)
	game._begin_spell_aim("mummy_path")
	await _wait(0.35)
	_tap_cell(Vector2i(0, 11))
	await _wait(0.32)
	_tap_cell(Vector2i(3, 10))
	await _wait(0.32)
	_tap_cell(Vector2i(1, 11))
	await _wait(2.9)

	# ---------- scene 2: Linen Bindings (3 loops) ----------
	game.demo_reset(11, 8)
	game.spells.next_upgrade_score = 100000000
	game.score = 0
	game.board.rise_pause = 1e9
	await _wait(0.5)
	_charge("linen_wrap", 1)
	game._begin_spell_aim("linen_wrap")
	await _wait(0.3)
	await _stroke(_circle(Vector2(-78, 0), 46, 46), 0.26)
	await _stroke(_circle(Vector2(0, 0), 46, 46), 0.26)
	await _stroke(_circle(Vector2(78, 0), 46, 46), 0.26)
	await _wait(4.6)

	# ---------- scene 3: Ankh of Return ----------
	game.demo_reset(11, 8)
	game.spells.next_upgrade_score = 100000000
	game.score = 0
	game.board.rise_pause = 1e9
	await _wait(0.5)
	# destroy 5 blocks (bottom row) to feed the history
	var dead := []
	for c in 6:
		var p := Vector2i(c, 11)
		if game.board.grid[p.y][p.x] != null:
			dead.append(p)
	game.board.destroy_cells(dead.slice(0, 5), false, "")
	await _wait(1.2)
	_charge("ankh_return", 2)
	game._begin_spell_aim("ankh_return")
	await _wait(0.3)
	await _stroke(_circle(Vector2(0, -70), 30, 46), 0.34)
	var body := [Mid + Vector2(-64, -6), Mid + Vector2(64, -6), Mid + Vector2(0, -6), Mid + Vector2(0, -24), Mid + Vector2(0, 116)]
	await _stroke(body, 0.40)
	await _wait(1.15)
	if game.ankh_rects.size() >= 3:
		var chip: Rect2 = game.ankh_rects[1]
		game._on_ankh_input(_btn(chip.get_center(), true))
		await _wait(0.75)
		game._on_ankh_input(_btn(_cell_screen(Vector2i(2, 9)), true))
		await _wait(0.9)

	# ---------- scene 4: Duat Flames ----------
	game.demo_reset(11, 8)
	game.spells.next_upgrade_score = 100000000
	game.score = 0
	game.board.rise_pause = 1e9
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
	await _wait(1.25)
	# force a match on the burned block so the detonation is visible
	if game.board.burn_count() > 0:
		for r in range(11, -1, -1):
			for c in 6:
				var bb = game.board.grid[r][c]
				if bb == null or not bool(bb.get("burn", false)):
					continue
				var t: int = int(bb.t)
				var c0 := c - 1 if c >= 2 else c
				for dc in [-1, 0, 1]:
					var cc := clampi(c + dc, 0, 5)
					var nb = game.board.grid[r][cc]
					if nb != null and cc != c and not bool(nb.get("burn", false)) and nb.sp == "":
						nb.t = t
				if r < 11:
					var below = game.board.grid[r + 1][c]
					if below != null and below.sp == "":
						below.t = t
				# also make neighbours orthogonal to force a line whatever the column
				if c > 0 and game.board.grid[r][c - 1] != null and game.board.grid[r][c - 1].sp == "":
					game.board.grid[r][c - 1].t = t
				if c < 5 and game.board.grid[r][c + 1] != null and game.board.grid[r][c + 1].sp == "":
					game.board.grid[r][c + 1].t = t
		await _wait(2.6)
	await _wait(0.6)
	print("ANUBIS PROBE END t=", game.time)
	quit(0)
