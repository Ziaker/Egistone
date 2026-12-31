extends SceneTree
## Films the Option C ("Mosaico Radial") tap-fracture system, blue-mummy 3D flame break, and chisel impact FX
## directly in the real game (Portuguese). Also saves crisp in-game stills for visual audit and ingame.html.
## Run: python tools/debug/dbg.py script res://tests/probe_toques_ingame.gd --show --godot "--write-movie <out.avi> --fixed-fps 30" -- --fresh --no-countdown

const OUT_DIR := "res://docs/art-previews/toques-pedra-mumia-2026-12-29"

var game
var B


func _initialize() -> void:
	seed(7)
	game = load("res://scripts/game_3d.gd").new("ra")
	game.probe_lock = true
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var p := ProjectSettings.globalize_path(OUT_DIR + "/" + name)
	img.save_png(p)
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())


func _setup_board(rows_from_bottom: Array) -> void:
	for r in B.ROWS:
		for c in B.COLS:
			B.grid[r][c] = null
	for i in rows_from_bottom.size():
		var r: int = B.ROWS - 1 - i
		var row: Array = rows_from_bottom[i]
		for c in row.size():
			var spec: String = row[c]
			if spec == ".":
				continue
			var b = B.new_block(int(spec.substr(spec.length() - 1, 1)))
			if spec.begins_with("r"):
				b.sp = "scale"
			elif spec.begins_with("m"):
				b.sp = "mummy"
			elif spec.begins_with("b"):
				b.sp = "mummy"
				b.fire = true
			elif spec.begins_with("l"):
				b.sp = "seal"
			B.grid[r][c] = b
	B.rise_speed = 0.0
	B.rise_pause = 1e9
	B.rise_offset = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.seal_timer = 1e9
	game.ink_timer = 1e9
	game.metal_timer = 1e9
	game.chameleon_timer = 1e9
	game.spells.next_upgrade_score = 100000000
	game.last_move = game.time + 1e6


func _tap(c: int, r: int) -> void:
	var b = B.grid[r][c]
	if b == null:
		return
	if b.sp == "scale":
		B.tap_rock(Vector2i(c, r))
	elif b.sp == "mummy":
		B.tap_mummy(Vector2i(c, r))
	elif b.sp == "seal":
		B.tap_seal(Vector2i(c, r))


func _keep_mummies_still() -> void:
	for r in B.ROWS:
		for c in B.COLS:
			var b = B.grid[r][c]
			if b != null and b.sp == "mummy":
				b.mummy_t = 0.0


func _run() -> void:
	await process_frame
	root.get_node("Locale").apply("pt_BR")
	root.get_node("Settings").values["reduce_motion"] = "off"
	root.gui_disable_input = true
	game.skip_intro()
	game.run_music.muted = false
	await _wait(0.25)
	B = game.board
	game.demo_reset(11, 5)
	B.rock_hits = B.ROCK_HITS
	B.mummy_hits = B.MUMMY_HITS
	B.seal_hits = B.SEAL_HITS

	# Scene 1: Normal thresholds (stone 10, red mummy 5, blue mummy 5)
	_setup_board([
		["r0", "0", "m1", "4", "b2", "5"],
		["1", "2", "3", "0", "1", "4"],
		["4", "5", "0", "2", "3", "0"],
		["0", "1", "2", "4", "5", "2"],
	])
	await _wait(0.35)
	await _shot("ingame_01_intact.png")

	# Mid damage (reset mummy_t so idle swaps do not move the filmed blocks!)
	_keep_mummies_still()
	for i in 5:
		_tap(0, 11)
		await _wait(0.12)
	for i in 2:
		_tap(2, 11)
		await _wait(0.14)
	for i in 2:
		_tap(4, 11)
		await _wait(0.14)
	_keep_mummies_still()
	await _wait(0.20)
	await _shot("ingame_02_mid.png")

	# Near break
	_keep_mummies_still()
	for i in 4:
		_tap(0, 11)
		await _wait(0.12)
	for i in 2:
		_tap(2, 11)
		await _wait(0.14)
	for i in 2:
		_tap(4, 11)
		await _wait(0.14)
	_keep_mummies_still()
	await _wait(0.18)
	await _shot("ingame_03_near_break.png")

	# Final break: blue mummy -> rising 3D blue flames!
	_keep_mummies_still()
	_tap(4, 11)
	await _wait(0.16)
	await _shot("ingame_04_blue_flames.png")
	await _wait(0.50)
	# Final break: stone & red mummy
	_tap(0, 11)
	await _wait(0.30)
	_tap(2, 11)
	await _wait(1.00)
	if game.tap_fx != null:
		game.tap_fx.clear()

	# Scene 2: Mason's Chisel equipped (stone 6, mummy 3, seal 4) — shows chisel slash + strike sound
	B.rock_hits = 6
	B.mummy_hits = 3
	B.seal_hits = 4
	_setup_board([
		["r0", "0", "m1", "4", "l2", "5"],
		["1", "2", "3", "0", "1", "4"],
		["4", "5", "0", "2", "3", "0"],
		["0", "1", "2", "4", "5", "2"],
	])
	await _wait(0.45)
	_keep_mummies_still()
	_tap(0, 11)
	_tap(2, 11)
	_tap(4, 11)
	await _wait(0.05)
	await _shot("ingame_05_chisel.png")
	await _wait(0.35)
	_keep_mummies_still()
	_tap(0, 11); _tap(0, 11); _tap(0, 11)
	_tap(2, 11)
	_tap(4, 11); _tap(4, 11)
	await _wait(0.30)
	_tap(0, 11); await _wait(0.18)
	_tap(0, 11); await _wait(0.22)
	_tap(2, 11); await _wait(0.22)
	_tap(4, 11); await _wait(0.55)
	print("PROBE_TOQUES_DONE")
	quit(0)
