extends SceneTree
## In-game audition of the Mummy Path (Anubis spell 1) prototype sound kit — set A, B or C, or `--set=ref`
## (only the current in-game placeholders: cutin for aim/cast, land for pick/ready, nothing for wrap/steps).
## Plays the real spell on the real game_3d, Anubis Lv.1, one pick:
##   aim (slow-mo, gold pips) -> tap block (0,11) -> cast: 1.5 s bandaging -> ready -> scripted rise stop
##   (mimics the time stop a player match grants) -> the mummy walks 3 steps (0.46 s apart) to the match at
##   row 11 cols 3-5 -> normal match/clear sounds.
## While the spell beats run, the placeholder streams `cutin` and `land` are swapped for silence and the prototype
## WAVs are played on the SFX bus with the intended gains (aim -4, pick -5, wrap -4, ready -5, step -8 dB).
## Loaded straight from disk (no import step needed).
## Record (PNG + WAV, Movie Maker):
##   godot --path . --resolution 720x1280 --write-movie captures/anubis_mummy_sfx/A/f.png --fixed-fps 30 \
##     -s res://tests/probe_anubis_mummy_sfx.gd -- --fresh --set=A
## Stills: add `--stills --out=DIR`

const AUDIO_DIR := "res://docs/art-previews/anubis-mumia-viajante-som-2026-12-19/audio/"
const BEATS := ["aim", "pick", "wrap", "ready", "step"]
const GAIN_DB := {"aim": -4.0, "pick": -5.0, "wrap": -4.0, "ready": -5.0, "step": -8.0}
const PICK_PITCH := [1.0, 1.08, 1.16]
const STEP_PITCH := [1.0, 0.97, 1.02, 0.99]
const WHITE_READY_PITCH := 0.82
const WALK_CELLS := 3

var game
var frames := 0
var set_key := "A"
var stills := false
var out_dir := "user://probe/"
var streams := {}
var _players: Array = []
var _pi := 0
var _orig_cutin
var _orig_land
var _walk_cells := {}
var _step_i := 0
var _step_frames: Array = []
var _ready_seen := false
var _f_aim := 0
var _f_pick := 0
var _f_ready := -1
var _f_stop := -1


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
	game = load("res://scripts/game_3d.gd").new("anubis", false, {}, "")
	root.add_child(game)
	_run.call_deferred()


func _process(_d: float) -> bool:
	frames += 1
	if frames > 900:
		print("TIMEOUT probe_anubis_mummy_sfx")
		quit(2)
		return false
	if game == null or game.board == null:
		return false
	var B = game.board
	# walking mummies: a step starts when a block with walk != 0 appears in a cell that had none last frame
	# (board._swap_blocks_animated swaps the grid cells at the step start). Blocks are Dictionaries, so track cells.
	var cur := {}
	for r in B.ROWS:
		for c in B.COLS:
			var b = B.grid[r][c]
			if b != null and int(b.get("walk", 0)) != 0:
				cur[Vector2i(c, r)] = int(b.get("walk", 0))
	# a walker that just became ready appears in a cell without any previous walker next to it: not a step
	if not _walk_cells.is_empty():
		for cell in cur.keys():
			if not _walk_cells.has(cell):
				_on_step(cell)
	_walk_cells = cur
	return false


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


## 16-bit PCM WAV loaded straight from disk (no import step needed).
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


func _on_walker_ready(_cell: Vector2i, white: bool) -> void:
	if _ready_seen:
		return
	_ready_seen = true
	_f_ready = frames
	if set_key != "REF":
		_play("ready", WHITE_READY_PITCH if white else 1.0, GAIN_DB["ready"])
		# hand the rest of the run back to the real placeholder streams (match / falling blocks)
		game.sfx["cutin"] = _orig_cutin
		game.sfx["land"] = _orig_land
	print("EVENT ready=%d white=%s walk=%d" % [frames, str(white), game.board.walk_count()])


func _on_step(cell: Vector2i) -> void:
	_step_frames.append(frames)
	if set_key != "REF":
		_play("step", STEP_PITCH[_step_i % STEP_PITCH.size()], GAIN_DB["step"])
	print("EVENT step=%d n=%d cell=%s" % [frames, _step_i + 1, str(cell)])
	_step_i += 1


func _fill_latin() -> void:
	for r in 12:
		for c in 6:
			game.board.grid[r][c] = null if r < 4 else game.board.new_block((r + c * 2) % 5)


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
		f.store_line("pick=%d" % _f_pick)
		f.store_line("ready=%d" % _f_ready)
		f.store_line("stop=%d" % _f_stop)
		f.store_line("steps=%s" % ",".join(_step_frames.map(func(x): return str(x))))
		f.store_line("end=%d" % f_end)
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
	var B = game.board
	# row 11: [mummy 2, 3, 0, 1, 2, 2] -> the mummy at (0,11) walks right to (3,11) and closes the 2-2-2 at cols 3-5
	B.grid[11][0].t = 2
	B.grid[11][3].t = 1
	B.grid[11][4].t = 2
	B.grid[11][5].t = 2
	print("PROBE set=%s pre-matches=%d walk_ok=%s" % [set_key, B.find_matches().size(), str(B.walk_next_cell(Vector2i(0, 11), B.grid[11][0]))])
	await _wait(0.55)

	_orig_cutin = game.sfx.get("cutin")
	_orig_land = game.sfx.get("land")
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

	game.spells.spells["mummy_path"].charge = 100.0
	game.spells.spells["mummy_path"].cooldown = 0.0
	game.spells.spells["mummy_path"].level = 1
	B.walker_ready.connect(_on_walker_ready)
	_f_aim = frames
	game._begin_spell_aim("mummy_path")
	if set_key != "REF":
		_play("aim", 1.0, GAIN_DB["aim"])
	print("EVENT aim=%d overlay=%s" % [frames, str(game.aim_overlay.visible)])
	await _shot("1_aim")
	await _wait(0.55)
	# tap the target block (Lv.1 -> the single tap casts immediately)
	_f_pick = frames
	game._on_aim_input(_btn(_cell_screen(Vector2i(0, 11)), true))
	if set_key != "REF":
		_play("pick", PICK_PITCH[0], GAIN_DB["pick"])
		_play("wrap", 1.0, GAIN_DB["wrap"])
	print("EVENT pick/cast=%d choosing=%s aim_overlay=%s wrap=%d" % [frames, str(game.choosing_upgrade), str(game.aim_overlay.visible), B.wrap_count()])
	await _shot("2_cast")
	var guard := 0
	while not _ready_seen and guard < 120:
		await process_frame
		guard += 1
	await _shot("3_ready")
	await _wait(0.50)
	# scripted rise stop (the time stop a player match would grant) so the walking mummy starts moving
	_f_stop = frames
	B.rise_pause = 2.6
	print("EVENT risestop=%d walk=%d" % [frames, B.walk_count()])
	await _wait(0.45)
	await _shot("4_walk")
	guard = 0
	while _step_frames.size() < WALK_CELLS and guard < 150:
		await process_frame
		guard += 1
	await _shot("5_steps")
	await _wait(1.9)
	await _shot("6_match")
	await _wait(0.45)
	var f_end := frames
	print("EVENT end=%d steps=%d pause_left=%.2f matches=%d" % [frames, _step_frames.size(), B.rise_pause, B.find_matches().size()])
	_write_cues(f_end)
	quit(0)
