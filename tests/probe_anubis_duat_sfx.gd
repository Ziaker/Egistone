extends SceneTree
## In-game audition of the Duat Flames (Anubis spell 4) prototype sound kit — set A, B or C, or `--set=ref`
## (only the current placeholders: cutin on aim, phase 0.8x on cast, generic combo impact/notes on the detonation,
## nothing for the fire field or when it dies).
## Plays the real spell on the real game_3d, Anubis Lv.1 (1 burned bottom block), drawing the scales glyph
## (pole+base, beam, pan curve) with the real stencil, frame-paced so the stroke is visible in slow-mo:
##   aim -> 3 strokes -> cast marks a bottom block burned & ignites the blue flame field (flame_amt fade)
##   -> ~1 s of burn (loop bed) -> force a real match on the burned block (row of 3) -> symbol detonation
##   (Board clears every normal block of that symbol) -> burned block is gone, flames die (out + loop fade out).
## With --set=A|B|C the placeholders `cutin`, `phase` and `impact` are silenced around the spell beats and the
## prototype WAVs play on the SFX bus with the intended gains (aim -4, cast -4, loop -11, detonate -2, out -6 dB);
## the drawing-grade sound, notes and break sounds stay real. The loop bed follows `game.flame_amt` (same envelope
## as the flame field). Loaded straight from disk (no import step needed).
## Record (PNG + WAV, Movie Maker):
##   godot --path . --resolution 720x1280 --write-movie captures/anubis_duat_sfx/A/f.png --fixed-fps 30 \
##     -s res://tests/probe_anubis_duat_sfx.gd -- --fresh --set=A
## Stills: add `--stills --out=DIR`

const AUDIO_DIR := "res://docs/art-previews/anubis-chamas-duat-som-2026-12-19/audio/"
const BEATS := ["aim", "cast", "loop", "detonate", "out"]
const GAIN_DB := {"aim": -4.0, "cast": -4.0, "loop": -11.0, "detonate": -2.0, "out": -6.0}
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
var _orig_phase
var _orig_impact
var _f_aim := 0
var _f_cast := 0
var _f_detonate := -1
var _f_out := -1
var _det_seen := false
var _burn_prev := 0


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
	if frames > 1000:
		print("TIMEOUT probe_anubis_duat_sfx")
		quit(2)
		return false
	if game == null or game.board == null:
		return false
	# loop bed follows the visual flame field envelope (flame_amt chases 0/1 at 1.6/s = 0.625 s)
	if _loop_player != null:
		var amt: float = float(game.flame_amt)
		if amt > 0.001:
			if not _loop_player.playing:
				_loop_player.play()
			_loop_player.volume_db = linear_to_db(maxf(amt, 0.0001)) + float(GAIN_DB["loop"])
		elif _loop_player.playing:
			_loop_player.stop()
	# out: the last burned block left the board -> the flame field starts dying
	var bc: int = game.board.burn_count()
	if _burn_prev > 0 and bc == 0 and _f_out < 0:
		_f_out = frames
		if set_key != "REF":
			_play("out", 1.0, GAIN_DB["out"])
		print("EVENT out=%d" % frames)
	_burn_prev = bc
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


func _on_cleared_probe(count: int, _chain_level: int, _from_power: bool, _center: Vector2, symbol: int = 0) -> void:
	if _det_seen:
		return
	_det_seen = true
	_f_detonate = frames
	if set_key != "REF":
		_play("detonate", 1.0, GAIN_DB["detonate"])
		# restore placeholders right after the detonation beat (the following cascade stays real)
		game.sfx["cutin"] = _orig_cutin
		game.sfx["phase"] = _orig_phase
		game.sfx["impact"] = _orig_impact
	print("EVENT detonate=%d count=%d symbol=%d" % [frames, count, symbol])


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
		f.store_line("detonate=%d" % _f_detonate)
		f.store_line("out=%d" % _f_out)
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
	game.choosing_upgrade = false
	Engine.time_scale = 1.0
	_fill_latin()
	await _wait(0.55)
	print("PROBE set=%s pre-matches=%d" % [set_key, game.board.find_matches().size()])

	_orig_cutin = game.sfx.get("cutin")
	_orig_phase = game.sfx.get("phase")
	_orig_impact = game.sfx.get("impact")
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
		game.sfx["phase"] = _silent_stream()
		game.sfx["impact"] = _silent_stream()
	game.board.blocks_cleared.connect(_on_cleared_probe)
	game.spells.spells["duat_flames"].charge = 100.0
	game.spells.spells["duat_flames"].cooldown = 0.0
	game.spells.spells["duat_flames"].level = 1

	# --- aim + real scales stencil: 1) pole + base, 2) beam, 3) chains + both pans (travels between them) ---
	_f_aim = frames
	game._begin_spell_aim("duat_flames")
	if set_key != "REF":
		_play("aim", 1.0, GAIN_DB["aim"])
	print("EVENT aim=%d slowmo=%.2f" % [frames, Engine.time_scale])
	await _frames(3)
	await _shot("1_aim")
	await _stroke_anim([MID + Vector2(0, -220), MID + Vector2(0, 200), MID + Vector2(-92, 200), MID + Vector2(92, 200)], 8)
	await process_frame
	await _stroke_anim([MID + Vector2(-160, -158), MID + Vector2(160, -158)], 5)
	await process_frame
	var scales3 := [MID + Vector2(-150, -158), MID + Vector2(-150, -60), MID + Vector2(-224, -60)]
	for k in range(1, 9):
		var a1 := PI * float(k) / 8.0
		scales3.append(MID + Vector2(-150.0 - cos(a1) * 74.0, -60.0 + sin(a1) * 70.0))
	scales3.append(MID + Vector2(76, -60))
	for k in range(1, 9):
		var a2 := PI * float(k) / 8.0
		scales3.append(MID + Vector2(150.0 - cos(a2) * 74.0, -60.0 + sin(a2) * 70.0))
	scales3.append_array([MID + Vector2(150, -60), MID + Vector2(150, -158)])
	await _stroke_anim(scales3, 12)
	# release of the 3rd stroke casts synchronously -> flames ignite the bottom block
	_f_cast = frames
	var marked: Array = []
	for r in game.board.ROWS:
		for c in game.board.COLS:
			var bb = game.board.grid[r][c]
			if bb != null and bool(bb.get("burn", false)):
				marked.append(Vector2i(c, r))
	var cast_ok: bool = marked.size() >= 1 and game.spells.aiming_spell == ""
	if cast_ok and set_key != "REF":
		_play("cast", 1.0, GAIN_DB["cast"])
	_burn_prev = game.board.burn_count()
	print("EVENT cast=%d ok=%s marked=%s" % [frames, str(cast_ok), str(marked)])
	if not cast_ok:
		await _shot("X_no_cast")
		quit(3)
		return
	await _frames(2)
	await _shot("2_cast")
	await _frames(30)
	await _shot("3_burn")
	# --- force a real match on the burned block (horizontal line of 3 through it) ---
	var burn_cell: Vector2i = marked[0]
	var bt: int = int(game.board.grid[burn_cell.y][burn_cell.x].t)
	var br: int = burn_cell.y
	var bc: int = burn_cell.x
	var c1: int = bc + 1 if bc <= 3 else bc - 1
	var c2: int = bc + 2 if bc <= 3 else bc - 2
	game.board.grid[br][c1].t = bt
	game.board.grid[br][c2].t = bt
	print("EVENT force_match row=%d cols=%s burn_t=%d" % [br, str([bc, c1, c2]), bt])
	var guard := 0
	while not _det_seen and guard < 40:
		await process_frame
		guard += 1
	if not _det_seen:
		print("NO DETONATION")
		quit(5)
		return
	await _frames(2)
	await _shot("4_detonate")
	guard = 0
	while _f_out < 0 and guard < 90:
		await process_frame
		guard += 1
	await _frames(2)
	await _shot("5_out")
	await _frames(30)
	await _shot("6_after")
	var f_end := frames
	print("EVENT done=%d burns=%d flame=%.2f det=%d out=%d" % [frames, game.board.burn_count(), game.flame_amt, _f_detonate, _f_out])
	_write_cues(f_end)
	quit(0)
