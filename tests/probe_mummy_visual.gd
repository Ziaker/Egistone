extends SceneTree
## Wandering Mummy (Anubis spell 1) visual showcase (creator, 2026-12-20): records the SAME in-game flow for
## --mummy-fx=0 (base v3 reference), 1 Casulo do Duat, 2 Vórtice de Linho, 3 Marcha do Guardião (chosen option C,
## the default): 1.5 s bandaging on the tile itself + the mummy standing still until the player's own match opens the
## rise stop, then walking across the board during that stop until it matches.
##   godot --path . --resolution 720x1280 --write-movie captures/anubis/mummy_fx_3.avi --fixed-fps 30 \
##         -s res://tests/probe_mummy_visual.gd -- --fresh --mummy-fx=3
## Flow (Lv.3, 3 picks + negatives -> white universal mummies): taps 3 blocks, 1.5 s bandaging, then a REAL player
## drag (row 7 col 2 -> col 3) closes a vertical 5-match + a vertical 4-match at once (rise stop 1.2 s + chain):
## the green mummy walks (0,11)->(1,11)->(2,11) into the green line at cols 2-4 and matches during the stop; after
## the stop ends the remaining mummies are motionless. Board rows 0..3 empty, 4..11 filled.

const DT := 1.0 / 30.0

var game
var _mon_frames := 0
var _mon_prev_walk := {}
var _mon_prev_pause := false


func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


## Probe monitor: prints the movie frame of every rise-pause start/end and every walker step (grid moves).
func _process(_d: float) -> bool:
	_mon_frames += 1
	if game == null or game.board == null:
		return false
	var rp: float = game.board.rise_pause
	if (rp > 0.0) != _mon_prev_pause:
		_mon_prev_pause = rp > 0.0
		print("MON frame=", _mon_frames, " pause=", snappedf(rp, 0.01), " t_game=", snappedf(game.time, 0.01))
	var cur := {}
	for r in 12:
		for c in 6:
			var b = game.board.grid[r][c]
			if b != null and int(b.get("walk", 0)) != 0:
				cur[Vector2i(c, r)] = int(b.get("walk", 0))
	var ck := cur.keys()
	ck.sort_custom(func(a: Vector2i, b2: Vector2i) -> bool: return a.y < b2.y or (a.y == b2.y and a.x < b2.x))
	if str(cur) != str(_mon_prev_walk):
		print("MON frame=", _mon_frames, " walkers=", ck, " t_game=", snappedf(game.time, 0.01))
	_mon_prev_walk = cur
	return false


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


## Real player drag on the board (board-local coords, same path as the board's pointer handling): press the block at
## (row r, col c), pull it right past half a cell over ~0.33 s and release; the swap settles and closes the match.
func _drag_swap_h(r: int, c: int) -> void:
	var from := Vector2(float(c) * 80.0 + 40.0, float(r) * 80.0 + 40.0)
	game.board.press(from)
	await _wait(0.08)
	for k in 5:
		game.board.drag(from + Vector2(8.0 * float(k + 1), 0.0))
		await _wait(0.05)
	game.board.drag(from + Vector2(50.0, 0.0))
	await _wait(0.05)
	game.board.release()


func _charge(sid: String, lvl: int) -> void:
	game.spells.spells[sid].charge = 100.0
	game.spells.spells[sid].cooldown = 0.0
	game.spells.spells[sid].level = lvl


func _prep_board() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.seal_timer = 1e9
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
	if game.aim_overlay.gui_input.is_connected(game._on_aim_input):
		game.aim_overlay.gui_input.disconnect(game._on_aim_input)
	if game.ankh_overlay.gui_input.is_connected(game._on_ankh_input):
		game.ankh_overlay.gui_input.disconnect(game._on_ankh_input)
	game.skip_intro()
	await _wait(0.7)
	_prep_board()
	_fill_latin()
	# bottom green pair: mummy at (0,11) walks right to (2,11) and matches (2,11)(3,11)(4,11)
	game.board.grid[11][0].t = 2
	game.board.grid[11][3].t = 2
	game.board.grid[11][4].t = 2
	# swap A (row 7, col 2<->3): closes BOTH a vertical 5-match of colour 1 in col 2 (rows 5..9) and a vertical
	# 4-match of colour 3 in col 3 (rows 6..9) -> rise stop 0.8 + 0.4 = 1.2 s (a mummy takes 2 steps in 1.16 s)
	game.board.grid[5][2].t = 1
	game.board.grid[6][2].t = 1
	game.board.grid[7][2].t = 3
	game.board.grid[8][2].t = 1
	game.board.grid[9][2].t = 1
	game.board.grid[7][3].t = 1
	game.board.grid[6][3].t = 3
	game.board.grid[8][3].t = 3
	game.board.grid[9][3].t = 3
	# negatives: red mummy + Apep rock -> white universal mummies at Lv.3
	game.board.grid[6][0].sp = "mummy"
	game.board.grid[6][5].sp = "scale"
	await _wait(0.45)
	print("MUMMY PROBE style=", game.mummy_fx_style, " pre-matches=", game.board.find_matches().size(), " t=", game.time)
	_charge("mummy_path", 3)
	game._begin_spell_aim("mummy_path")
	await _wait(0.35)
	_tap_cell(Vector2i(0, 11))
	await _wait(0.30)
	_tap_cell(Vector2i(2, 10))
	await _wait(0.30)
	_tap_cell(Vector2i(5, 9))
	print("MUMMY PROBE cast t=", game.time, " wrap=", game.board.wrap_count())
	# 1.5 s bandaging animation on the 3 picked blocks + the 2 negatives (white universal), then ~0.65 s idle
	await _wait(2.15)
	print("MUMMY PROBE after wrap t=", game.time, " wrap=", game.board.wrap_count(), " walk=", game.board.walk_count(),
		" pause=", game.board.rise_pause)
	# real player drag (row 7 col 2 -> col 3): closes the 5-match + 4-match and opens the match stop -> mummies walk
	await _drag_swap_h(7, 2)
	print("MUMMY PROBE drag done t=", game.time, " pause=", game.board.rise_pause, " walk=", game.board.walk_count())
	await _wait(3.25)
	print("MUMMY PROBE END t=", game.time, " walk=", game.board.walk_count(), " pause=", game.board.rise_pause)
	quit(0)
