extends SceneTree
## In-game audition of the Ankh of Return (Anubis spell 3) prototype sound kit — set A, B or C, or `--set=ref`
## (only the current placeholders: cutin on aim/cast, land on pick/place, shatter on expire).
## Plays the real spell on the real game_3d, Anubis Lv.1 (3 destroyed-block chips, 3 s picker), drawing the ankh
## glyph (loop + crossbar/stem) with the real stencil, frame-paced so the stroke is visible in slow-mo:
##   mode win : aim -> ankh strokes -> cast opens picker -> click chip -> click board block (revive) -> settle
##   mode lose: aim -> ankh strokes -> cast opens picker -> 3 s without pick (bar turns red -> warn) -> expire
## With --set=A|B|C the placeholders `cutin`, `land` and `shatter` are silenced around the spell beats and the
## prototype WAVs play on the SFX bus with the intended gains (aim -4, cast -4, pick -5, place -3, warn -7,
## expire -5 dB); the drawing-grade sound stays real. Loaded straight from disk (no import step needed).
## Record (PNG + WAV, Movie Maker):
##   godot --path . --resolution 720x1280 --write-movie captures/anubis_ankh_sfx/win_A/f.png --fixed-fps 30 \
##     -s res://tests/probe_anubis_ankh_sfx.gd -- --fresh --set=A --mode=win
## Stills: add `--stills --out=DIR`

const AUDIO_DIR := "res://docs/art-previews/anubis-ankh-retorno-som-2026-12-19/audio/"
const BEATS := ["aim", "cast", "pick", "place", "warn", "expire"]
const GAIN_DB := {"aim": -4.0, "cast": -4.0, "pick": -5.0, "place": -3.0, "warn": -7.0, "expire": -5.0}
const MID := Vector2(360, 690)
const PICKER_TIME := 3.0
const WARN_FRAC := 0.34

var game
var frames := 0
var set_key := "A"
var mode := "win"
var stills := false
var out_dir := "user://probe/"
var streams := {}
var _players: Array = []
var _pi := 0
var _orig_cutin
var _orig_land
var _orig_shatter
var _f_aim := 0
var _f_cast := 0
var _f_pick := -1
var _f_place := -1
var _f_warn := -1
var _f_expire := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--set="):
			set_key = a.trim_prefix("--set=").to_upper()
		elif a.begins_with("--mode="):
			mode = a.trim_prefix("--mode=").to_lower()
		elif a == "--stills":
			stills = true
		elif a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	if stills:
		DirAccess.make_dir_recursive_absolute(out_dir)
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


func _process(_d: float) -> bool:
	frames += 1
	if frames > 1000:
		print("TIMEOUT probe_anubis_ankh_sfx")
		quit(2)
		return false
	return false


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	if not stills:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("shot ", shot_name)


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


func _silent_stream(sec := 0.03) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 44100
	s.stereo = false
	var data := PackedByteArray()
	data.resize(int(44100 * sec) * 2)
	s.data = data
	return s


func _load_wav_direct(path_res: String) -> AudioStreamWAV:
	var bytes := FileAccess.get_file_as_bytes(path_res)
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var pos := 12
	var fmt_ok := false
	var mix := 44100
	var channels := 1
	var payload := PackedByteArray()
	while pos + 8 <= bytes.size():
		var cid := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var csize := bytes.decode_u32(pos + 4)
		if cid == "fmt ":
			fmt_ok = bytes.decode_u16(pos + 8) == 1 and bytes.decode_u16(pos + 22) == 16
			channels = bytes.decode_u16(pos + 10)
			mix = bytes.decode_u32(pos + 12)
		elif cid == "data":
			payload = bytes.slice(pos + 8, mini(pos + 8 + csize, bytes.size()))
			break
		pos += 8 + csize + (csize & 1)
	if not fmt_ok or payload.is_empty():
		return null
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = mix
	s.stereo = channels == 2
	s.data = payload
	return s


func _play(beat: String, pitch := 1.0, db := 0.0) -> void:
	if not streams.has(beat) or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_pi % _players.size()]
	_pi += 1
	p.stream = streams[beat]
	p.pitch_scale = pitch
	p.volume_db = db
	p.play()


func _fill_latin() -> void:
	for r in 12:
		for c in 6:
			game.board.grid[r][c] = null if r < 4 else game.board.new_block((r + c * 2) % 5)


func _circle(center: Vector2, rx: float, ry: float, n := 14) -> Array:
	var pts := []
	for k in n + 1:
		var a := TAU * float(k) / float(n)
		pts.append(MID + center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Draws a stroke over `frames_total` rendered frames through the game's own aim handler; returns right after
## the release event (so the caller can react to a synchronous cast in the same frame).
func _stroke_anim(points: Array, frames_total: int) -> void:
	var pts := []
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var n := maxi(1, int(ceil(a.distance_to(b) / 10.0)))
		for k in range(1, n + 1):
			pts.append(a.lerp(b, float(k) / float(n)))
	game._on_aim_input(_btn(points[0], true))
	await process_frame
	var per_frame := maxi(1, int(ceil(float(pts.size()) / float(maxi(1, frames_total)))))
	var idx := 0
	while idx < pts.size():
		for k in per_frame:
			if idx < pts.size():
				game._on_aim_input(_motion(pts[idx]))
				idx += 1
		await process_frame
	game._on_aim_input(_btn(points[points.size() - 1], false))


func _restore_placeholders() -> void:
	if set_key == "REF":
		return
	game.sfx["cutin"] = _orig_cutin
	game.sfx["land"] = _orig_land
	game.sfx["shatter"] = _orig_shatter


func _write_cues(f_end: int) -> void:
	var mp := Engine.get_write_movie_path()
	if mp == "":
		return
	var d := mp.get_base_dir()
	if d == "":
		return
	var f := FileAccess.open(d.path_join("cues.txt"), FileAccess.WRITE)
	if f != null:
		f.store_line("set=%s" % set_key)
		f.store_line("mode=%s" % mode)
		f.store_line("aim=%d" % _f_aim)
		f.store_line("cast=%d" % _f_cast)
		f.store_line("pick=%d" % _f_pick)
		f.store_line("place=%d" % _f_place)
		f.store_line("warn=%d" % _f_warn)
		f.store_line("expire=%d" % _f_expire)
		f.store_line("end_total=%d" % f_end)
		f.close()


func _run() -> void:
	root.gui_disable_input = true
	await _wait(2.0 if Engine.get_write_movie_path() != "" else 1.0)
	game.probe_lock = true
	var ach = root.get_node_or_null("Achievements")
	if ach != null and ach.unlocked.is_connected(game._on_achievement):
		ach.unlocked.disconnect(game._on_achievement)
	if game.aim_overlay.gui_input.is_connected(game._on_aim_input):
		game.aim_overlay.gui_input.disconnect(game._on_aim_input)
	if game.ankh_overlay.gui_input.is_connected(game._on_ankh_input):
		game.ankh_overlay.gui_input.disconnect(game._on_ankh_input)
	game.skip_intro()
	await _wait(0.6)
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0
	game.choosing_upgrade = false
	Engine.time_scale = 1.0
	_fill_latin()
	# fill the destroyed-block history with 4 real destructions (bottom rows) and let the column fall settle
	var dead: Array = []
	for rr in range(11, 3, -1):
		for cc in 6:
			var hb = game.board.grid[rr][cc]
			if hb != null and hb.sp == "" and dead.size() < 4:
				dead.append(Vector2i(cc, rr))
	game.board.destroy_cells(dead, false, "")
	await _wait(1.15)
	print("PROBE set=%s mode=%s history=%d offers=%s" % [set_key, mode, game.board.destroyed_history.size(), str(game.board.recent_destroyed(3, false))])
	await _wait(0.35)

	_orig_cutin = game.sfx.get("cutin")
	_orig_land = game.sfx.get("land")
	_orig_shatter = game.sfx.get("shatter")
	if set_key != "REF":
		for beat in BEATS:
			var st := _load_wav_direct(AUDIO_DIR + set_key + "_" + beat + ".wav")
			if st == null:
				print("BAD WAV ", beat)
				quit(4)
				return
			streams[beat] = st
		for i in 6:
			var pl := AudioStreamPlayer.new()
			if AudioServer.get_bus_index("SFX") >= 0:
				pl.bus = "SFX"
			root.add_child(pl)
			_players.append(pl)
		game.sfx["cutin"] = _silent_stream()
		game.sfx["land"] = _silent_stream()
		game.sfx["shatter"] = _silent_stream()
	game.spells.spells["ankh_return"].charge = 100.0
	game.spells.spells["ankh_return"].cooldown = 0.0
	game.spells.spells["ankh_return"].level = 1

	# --- aim + ankh glyph (loop + crossbar/stem) ---
	_f_aim = frames
	game._begin_spell_aim("ankh_return")
	if set_key != "REF":
		_play("aim", 1.0, GAIN_DB["aim"])
	print("EVENT aim=%d slowmo=%.2f" % [frames, Engine.time_scale])
	await _frames(3)
	await _shot("1_aim")
	await _stroke_anim(_circle(Vector2(0, -150), 66, 96, 14), 7)
	await process_frame
	if set_key != "REF":
		# a mid-drawing snapshot for the page (stroke 1 complete, stroke 2 missing)
		pass
	await _shot("2_loop")
	await _stroke_anim([MID + Vector2(-150, -20), MID + Vector2(150, -20), MID + Vector2(0, -20),
		MID + Vector2(0, -54), MID + Vector2(0, 240)], 9)
	# release of the 2nd stroke casts synchronously -> picker opens
	_f_cast = frames
	var choose_ok: bool = game.spells.ankh_phase == "choose"
	if choose_ok and set_key != "REF":
		_play("cast", 1.0, GAIN_DB["cast"])
	print("EVENT cast=%d choose=%s choose_left=%.2f choices=%d aim_overlay=%s" % [frames, str(choose_ok), game.spells.ankh_choose_left, game.spells.ankh_choices.size(), str(game.aim_overlay.visible)])
	if not choose_ok:
		await _shot("X_no_choose")
		quit(3)
		return
	await _frames(8)
	await _shot("3_picker")
	if mode == "win":
		# --- pick chip 1 of 3, then place it on a board block ---
		var guard := 0
		while game.ankh_rects.size() < 2 and guard < 10:
			await process_frame
			guard += 1
		if game.ankh_rects.size() < 2:
			print("NO CHIPS")
			quit(5)
			return
		var chip: Rect2 = game.ankh_rects[1]
		var want_t: int = int(game.spells.ankh_choices[1].get("t", 0))
		_f_pick = frames
		game._on_ankh_input(_btn(chip.get_center(), true))
		var place_phase: bool = game.spells.ankh_phase == "place"
		if place_phase and set_key != "REF":
			_play("pick", 1.0, GAIN_DB["pick"])
		print("EVENT pick=%d place_phase=%s chip_t=%d" % [frames, str(place_phase), want_t])
		await _frames(2)
		await _shot("4_pick")
		await _frames(16)
		var dst := Vector2i(-1, -1)
		for rr in range(5, 11):
			for cc in range(0, 6):
				var bb = game.board.grid[rr][cc]
				if dst.x < 0 and bb != null and bb.s == 0 and bb.fy >= 0.0:
					dst = Vector2i(cc, rr)
		if dst.x < 0:
			print("NO PLACE CELL")
			quit(6)
			return
		_f_place = frames
		game._on_ankh_input(_btn(_cell_screen(dst), true))
		var placed: bool = game.spells.ankh_phase == ""
		if placed and set_key != "REF":
			_play("place", 1.0, GAIN_DB["place"])
		_restore_placeholders()
		print("EVENT place=%d placed=%s cell=%s block_t=%d" % [frames, str(placed), str(dst), int(game.board.grid[dst.y][dst.x].t)])
		await _frames(3)
		await _shot("5_place")
		await _frames(26)
		await _shot("6_after")
		var f_end := frames
		print("EVENT done=%d ankh_phase=%s board_running=%s" % [frames, game.spells.ankh_phase, str(game.board.running)])
		_write_cues(f_end)
		quit(0)
	else:
		# --- lose: let the 3 s picker run out (warn when the bar turns red, expire at 0) ---
		var warned := false
		var prev_phase := "choose"
		var guard := 0
		while game.spells.ankh_phase == "choose" and guard < 200:
			if not warned and game.spells.ankh_choose_left <= PICKER_TIME * WARN_FRAC:
				warned = true
				_f_warn = frames
				if set_key != "REF":
					_play("warn", 1.0, GAIN_DB["warn"])
				print("EVENT warn=%d left=%.2f" % [frames, game.spells.ankh_choose_left])
				await _shot("4_warn")
			await process_frame
			guard += 1
		if game.spells.ankh_phase != "" or warned == false:
			print("UNEXPECTED phase=%s warned=%s" % [game.spells.ankh_phase, str(warned)])
		_f_expire = frames
		if set_key != "REF":
			_play("expire", 1.0, GAIN_DB["expire"])
		_restore_placeholders()
		print("EVENT expire=%d phase=%s charge=%.0f guard=%d" % [frames, game.spells.ankh_phase, game.spells.get_charge("ankh_return"), guard])
		await _frames(3)
		await _shot("5_expire")
		await _frames(24)
		await _shot("6_after")
		var f_end2 := frames
		print("EVENT done=%d ankh_phase=%s board_running=%s" % [frames, game.spells.ankh_phase, str(game.board.running)])
		_write_cues(f_end2)
		quit(0)
