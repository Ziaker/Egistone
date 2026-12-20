extends SceneTree
## In-game audition of the negative sand block SFX (wear on swap, crumble on the third swap, wave drop).
## Runs the real sand wave (burnt-yellow card + banner + drop), waits for the blocks to settle, then swaps one
## sand block three times through the board's own input path.
## Without --wav_* the game's current fallback plays (shatter 1.3x -11 dB on crumble, 1.35x -6 dB on the wave;
## wear is silent). With --wav_wear=<path> --wav_crumble=<path> the built-in shatter is silenced and the candidate
## WAVs are played on the SFX bus: wear on every sand_worn, crumble on sand_crumbled and (0.86x, -4 dB) on the wave.
##
## Record (PNG frames + WAV):
##   godot --path . --write-movie captures/sand_sfx/A/f.png --fixed-fps 30 -s res://tests/probe_sand_sfx.gd -- \
##     --wav_wear=res://docs/art-previews/areia-som-3-opcoes-2026-12-19/audio/a_wear.wav \
##     --wav_crumble=res://docs/art-previews/areia-som-3-opcoes-2026-12-19/audio/a_crumble.wav

const BoardScript = preload("res://scripts/board.gd")

var game
var frames := 0
var wav_wear := ""
var wav_crumble := ""
var out_dir := "user://probe/"
var stills := false
var p_wear: AudioStreamPlayer
var p_crumble: AudioStreamPlayer
var p_old: AudioStreamPlayer
var wave_played := false
var wave_f := -1
var swap_f: Array = []
var crumble_f := -1
var crumble_reason := ""
var prev_sand := 0
var prev_swaps := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wav_wear="):
			wav_wear = a.trim_prefix("--wav_wear=")
		elif a.begins_with("--wav_crumble="):
			wav_crumble = a.trim_prefix("--wav_crumble=")
		elif a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
		elif a == "--stills":
			stills = true
	if stills:
		DirAccess.make_dir_recursive_absolute(out_dir)
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	_run.call_deferred()


func _process(_d: float) -> bool:
	frames += 1
	if frames > 600:
		print("TIMEOUT probe_sand_sfx")
		quit(2)
		return true
	if game == null or game.board == null:
		return false
	# wave drop: sand_count jumps from 0 to 3
	var sc: int = game.board.sand_count()
	if sc > prev_sand and not wave_played:
		wave_played = true
		wave_f = frames
		if p_crumble != null:
			_play(p_crumble, 0.86, -4.0)
		elif p_old != null:
			_play(p_old, 1.35, -6.0)   # old fallback on the wave: shatter 1.35x -6 dB
	prev_sand = sc
	# wear events (sand_moves increment)
	var moves := 0
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var b = game.board.grid[r][c]
			if b != null and b.sp == "sand":
				moves += int(b.get("sand_moves", 0))
	if moves > prev_swaps:
		swap_f.append(frames)
		if p_wear != null:
			_play(p_wear, 1.0, -3.0)
	prev_swaps = moves
	return false


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(shot_name: String) -> void:
	if not stills:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("shot ", shot_name)


func _play(p: AudioStreamPlayer, pitch: float, db: float) -> void:
	if p == null:
		return
	p.pitch_scale = pitch
	p.volume_db = db
	p.play()


func _load_wav_direct(path_res: String) -> AudioStreamWAV:
	var bytes := FileAccess.get_file_as_bytes(path_res)
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var pos := 12
	var fmt_ok := false
	var mix := 44100
	var channels := 1
	var bits := 16
	var payload := PackedByteArray()
	while pos + 8 <= bytes.size():
		var cid := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var csize := bytes.decode_u32(pos + 4)
		if cid == "fmt ":
			var fmt_tag := bytes.decode_u16(pos + 8)
			channels = bytes.decode_u16(pos + 10)
			mix = bytes.decode_u32(pos + 12)
			bits = bytes.decode_u16(pos + 22)
			fmt_ok = fmt_tag == 1 and bits == 16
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


func _write_cues() -> void:
	var mp := Engine.get_write_movie_path()
	if mp == "":
		return
	var d := mp.get_base_dir()
	if d == "":
		return
	var f := FileAccess.open(d.path_join("cues.txt"), FileAccess.WRITE)
	if f != null:
		f.store_line("wear=%s" % (wav_wear if wav_wear != "" else "(silencioso no jogo atual)"))
		f.store_line("crumble=%s" % (wav_crumble if wav_crumble != "" else "(shatter 1.3x -11 dB atual)"))
		f.store_line("wave=%d" % wave_f)
		f.store_line("swaps=%s" % str(swap_f))
		f.store_line("crumble_frame=%d" % crumble_f)
		f.store_line("crumble_reason=%s" % crumble_reason)
		f.store_line("end=%d" % frames)
		f.close()


func _on_sand_crumbled(_cells: Array, reason: String) -> void:
	crumble_f = frames
	crumble_reason = reason
	if p_crumble != null:
		_play(p_crumble, 1.0, -1.0)
	elif p_old != null:
		_play(p_old, 1.3, -11.0)   # old fallback on crumble: shatter 1.3x -11 dB


func _run() -> void:
	root.gui_disable_input = true
	await _wait(2.0 if Engine.get_write_movie_path() != "" else 1.2)
	game.probe_lock = true
	game.skip_intro()
	await _wait(0.4)
	game.demo_reset(11, 8)
	game.board.rise_pause = 1e9
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.board.sand_crumbled.connect(_on_sand_crumbled)
	# the game now ships the integrated sand SFX (option B): silence them here so only the take's sounds play.
	game.sfx.erase("sand_wear")
	game.sfx.erase("sand_crumble")
	if wav_wear != "" or wav_crumble != "":
		game.sfx.erase("shatter")   # candidate takes: no built-in fallback either
		if wav_wear != "":
			var sw := _load_wav_direct(wav_wear)
			if sw == null:
				print("BAD WAV ", wav_wear)
				quit(4)
				return
			p_wear = AudioStreamPlayer.new()
			p_wear.stream = sw
			if AudioServer.get_bus_index("SFX") >= 0:
				p_wear.bus = "SFX"
			root.add_child(p_wear)
		if wav_crumble != "":
			var scw := _load_wav_direct(wav_crumble)
			if scw == null:
				print("BAD WAV ", wav_crumble)
				quit(4)
				return
			p_crumble = AudioStreamPlayer.new()
			p_crumble.stream = scw
			if AudioServer.get_bus_index("SFX") >= 0:
				p_crumble.bus = "SFX"
			root.add_child(p_crumble)
	else:
		# "atual" reference take: the pre-integration fallback (wear silent, shatter on crumble and wave)
		var sh := _load_wav_direct("res://assets/audio/duat/shatter.wav")
		if sh != null:
			p_old = AudioStreamPlayer.new()
			p_old.stream = sh
			if AudioServer.get_bus_index("SFX") >= 0:
				p_old.bus = "SFX"
			root.add_child(p_old)
	await _wait(0.45)
	await _shot("0_antes")
	# trigger the real sand wave: burnt-yellow card + banner + drop (3 blocks)
	game.time = 31.0
	game.sand_interval = 40.0
	game.sand_next_count = 3
	game.sand_timer = 1.6
	await _wait(0.80)
	await _shot("0_card_areia")
	await _wait(1.25)
	await _shot("1_onda_banner")
	await _wait(1.55)
	await _shot("2_blocos_assentados")
	# pick a settled sand block whose neighbour swap does not create a match
	var cell := Vector2i(-1, -1)
	var sc_col := 0
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var b = game.board.grid[r][c]
			if b == null or b.sp != "sand" or b.s != BoardScript.S.IDLE or b.fy < 0.0:
				continue
			for cc in [c - 1, c]:
				if cc < 0 or cc + 1 >= BoardScript.COLS:
					continue
				var a0 = game.board.grid[r][cc]
				var b0 = game.board.grid[r][cc + 1]
				if a0 == null and b0 == null:
					continue
				game.board.grid[r][cc] = b0
				game.board.grid[r][cc + 1] = a0
				var ok: bool = game.board.find_matches().is_empty()
				game.board.grid[r][cc] = a0
				game.board.grid[r][cc + 1] = b0
				if ok:
					cell = Vector2i(c, r)
					sc_col = cc
					break
			if cell.x >= 0:
				break
		if cell.x >= 0:
			break
	if cell.x < 0:
		print("NO SAND BLOCK FOUND")
		quit(5)
		return
	# swap 1 (wear), swap 2 (wear), swap 3 (wear + crumble when the swap settles)
	game.board.try_swap(cell.y, sc_col)
	await _wait(0.60)
	await _shot("3_troca1")
	game.board.try_swap(cell.y, sc_col)
	await _wait(0.60)
	await _shot("4_troca2")
	game.board.try_swap(cell.y, sc_col)
	await _wait(0.22)
	await _shot("5_desfaz")
	await _wait(1.15)
	await _shot("6_fim")
	_write_cues()
	print("EVENT wave=%d swaps=%s crumble=%d(%s) end=%d" % [wave_f, str(swap_f), crumble_f, crumble_reason, frames])
	await _wait(0.2)
	quit(0)
