extends SceneTree
## In-game audition of the Linen Bindings (Anubis spell 2) prototype sound kit — set A, B or C, or `--set=ref`
## (only the current game sounds: cutin on aim, land 0.72x on cast, grade callout, nothing during/after the wrap).
## Plays the real spell on the real game_3d, Anubis Lv.1 (wrap 5 s), drawing the 3-loop coil stroke:
##   aim (slow-mo) -> 3-loop draw -> cast at release (linen strip ties the top) -> 5 s wrap with red pips going
##   out each second -> wrap ends at 5 s.
## With --set=A|B|C the placeholders `cutin` and `land` are silenced only around aim/cast and the prototype WAVs
## play on the SFX bus with the intended gains (aim -4, cast -3, loop -10, tick -7, end -5 dB; loop bed follows
## the strip's fade-in 0.2 s / fade-out 0.35 s; the 4th tick is the last second at pitch 1.16).
## Record (PNG + WAV, Movie Maker):
##   godot --path . --resolution 720x1280 --write-movie captures/anubis_linen_sfx/A/f.png --fixed-fps 30 \
##     -s res://tests/probe_anubis_linen_sfx.gd -- --fresh --set=A
## Stills: add `--stills --out=DIR`

const AUDIO_DIR := "res://docs/art-previews/anubis-amarras-linho-som-2026-12-19/audio/"
const BEATS := ["aim", "cast", "loop", "tick", "end"]
const GAIN_DB := {"aim": -4.0, "cast": -3.0, "loop": -10.0, "tick": -7.0, "end": -5.0}
const LAST_SEC_PITCH := 1.16
const MID := Vector2(360, 690)

var game
var frames := 0
var set_key := "A"
var stills := false
var out_dir := "user://probe/"
var streams := {}
var _players: Array = []
var _pi := 0
var _loop_player: AudioStreamPlayer
var _orig_cutin
var _orig_land
var _wrap_prev_secs := 0
var _tick_frames: Array = []
var _f_aim := 0
var _f_cast := 0
var _f_end := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--set="):
			set_key = a.trim_prefix("--set=").to_upper()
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
	if frames > 900:
		print("TIMEOUT probe_anubis_linen_sfx")
		quit(2)
		return false
	if game != null and game.spells != null:
		_poll_wrap()
	return false


func _poll_wrap() -> void:
	var left: float = float(game.spells.wrap_left)
	if left > 0.0:
		var total: float = maxf(0.01, float(game.spells.wrap_total))
		var appear := clampf((total - left) / 0.2, 0.0, 1.0)
		var fade := clampf(left / 0.35, 0.0, 1.0)
		if _loop_player != null:
			if not _loop_player.playing:
				_loop_player.play()
			_loop_player.volume_db = linear_to_db(maxf(appear * fade, 0.0001)) + float(GAIN_DB["loop"])
		var secs := int(ceil(left))
		if secs < _wrap_prev_secs and secs >= 1:
			_tick_frames.append(frames)
			var pitch := LAST_SEC_PITCH if secs == 1 else 1.0
			if set_key != "REF":
				_play("tick", pitch, GAIN_DB["tick"])
			print("EVENT tick=%d left=%.2f secs=%d pitch=%.2f" % [frames, left, secs, pitch])
		_wrap_prev_secs = maxi(_wrap_prev_secs, 0)
		if _wrap_prev_secs == 0:
			_wrap_prev_secs = secs
		else:
			_wrap_prev_secs = secs
	elif _wrap_prev_secs > 0 and _f_end < 0:
		_wrap_prev_secs = 0
		_f_end = frames
		if _loop_player != null:
			_loop_player.stop()
		if set_key != "REF":
			_play("end", 1.0, GAIN_DB["end"])
		print("EVENT end=%d" % frames)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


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


func _silent_stream(sec := 0.03) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 44100
	s.stereo = false
	var data := PackedByteArray()
	data.resize(int(44100 * sec) * 2)
	s.data = data
	return s


func _load_wav_direct(path_res: String, as_loop := false) -> AudioStreamWAV:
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
	if as_loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = payload.size() / 2 / channels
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


## Draws one stroke over `dur` seconds of real time through the game's own aim handler.
func _stroke(points: Array, dur: float = 0.62) -> void:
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
	# no wait here: the release handler casts synchronously, so the caller can play the cast beat in the same frame


## The 3-loop coil gesture: one continuous stroke on the prolate-cycloid stencil (same formula as the controller),
## drawn accurately so the game grades it PERFECT/GOOD instead of TRY_AGAIN.
func _spring() -> Array:
	var pts := []
	var a := 11.5
	var b := 94.0
	var turns := 3.0
	var x_shift := a * turns * TAU * 0.5
	for i in 61:
		var u := turns * TAU * float(i) / 60.0
		pts.append(MID + Vector2(a * u - b * sin(u) - x_shift, -b * cos(u)))
	return pts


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
		f.store_line("aim=%d" % _f_aim)
		f.store_line("cast=%d" % _f_cast)
		f.store_line("ticks=%s" % ",".join(_tick_frames.map(func(x): return str(x))))
		f.store_line("end=%d" % _f_end)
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
	_fill_latin()
	print("PROBE set=%s pre-matches=%d" % [set_key, game.board.find_matches().size()])
	await _wait(0.55)
	_orig_cutin = game.sfx.get("cutin")
	_orig_land = game.sfx.get("land")
	if set_key != "REF":
		for beat in BEATS:
			var st := _load_wav_direct(AUDIO_DIR + set_key + "_" + beat + ".wav", beat == "loop")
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
		_loop_player = AudioStreamPlayer.new()
		_loop_player.stream = streams["loop"]
		if AudioServer.get_bus_index("SFX") >= 0:
			_loop_player.bus = "SFX"
		_loop_player.volume_db = -80.0
		root.add_child(_loop_player)
		game.sfx["cutin"] = _silent_stream()
		game.sfx["land"] = _silent_stream()
	game.spells.spells["linen_wrap"].charge = 100.0
	game.spells.spells["linen_wrap"].cooldown = 0.0
	game.spells.spells["linen_wrap"].level = 1
	# --- aim ---
	_f_aim = frames
	game._begin_spell_aim("linen_wrap")
	if set_key != "REF":
		_play("aim", 1.0, GAIN_DB["aim"])
	print("EVENT aim=%d overlay=%s" % [frames, str(game.aim_overlay.visible)])
	await _shot("1_aim")
	await _wait(0.25)
	# --- draw the 3-loop coil stroke; releasing casts the spell ---
	await _stroke(_spring(), 0.62)
	var cast_ok: bool = game.spells.wrap_left > 0.0
	_f_cast = frames
	if cast_ok:
		if set_key != "REF":
			_play("cast", 1.0, GAIN_DB["cast"])
			if _loop_player != null and not _loop_player.playing:
				_loop_player.volume_db = -80.0
				_loop_player.play()
			# placeholders are only silenced around aim/cast; the grade sound and later block sounds stay real
			game.sfx["cutin"] = _orig_cutin
			game.sfx["land"] = _orig_land
		print("EVENT cast=%d wrap_total=%.1f wrap_left=%.2f" % [frames, game.spells.wrap_total, game.spells.wrap_left])
	else:
		print("EVENT cast FAILED")
	await _shot("2_cast")
	await _wait(1.1)
	await _shot("3_wrap_1s")
	await _wait(2.1)
	await _shot("4_wrap_3s")
	var guard := 0
	while _f_end < 0 and guard < 240:
		await process_frame
		guard += 1
	await _shot("5_wrap_end")
	await _wait(0.25)
	await _shot("6_end_ring")
	await _wait(0.95)
	await _shot("7_after")
	var f_end := frames
	print("EVENT done=%d end=%d wrap_left=%.2f ticks=%d overlay_draw=%s" % [frames, _f_end, game.spells.wrap_left, _tick_frames.size(), str(game.wrap_overlay.visible)])
	_write_cues(f_end)
	quit(0)
