extends SceneTree
## In-game audition of the negative seal block SFX (tap, break, wave). Runs the real seal wave (grey card
## with the clay-seal glyph + banner "SELOS CAINDO!" + 2 blocks), waits for them to settle, then taps one seal
## block 5 times and breaks it on the 6th through the board's own tap_seal().
##
## With --wav_tap=<path> --wav_break=<path> --wav_wave=<path> the built-in shatter is silenced and the candidate
## WAVs play on the SFX bus: tap on every seal_hit (pitch 1.0 + 0.03 per tap, -3 dB), break on seal_broken ("tap",
## 1.0x, -1 dB) and wave when the seal wave drops its blocks (1.0x, -3 dB).
##
## Record (PNG frames + WAV):
##   godot --path . --write-movie captures/seal_sfx/A/f.png --fixed-fps 30 -s res://tests/probe_seal_sfx.gd -- \
##     --wav_tap=res://docs/art-previews/bloco-selo-som-3-opcoes-2026-12-20/audio/a_tap.wav \
##     --wav_break=res://docs/art-previews/bloco-selo-som-3-opcoes-2026-12-20/audio/a_break.wav \
##     --wav_wave=res://docs/art-previews/bloco-selo-som-3-opcoes-2026-12-20/audio/a_wave.wav

const BoardScript = preload("res://scripts/board.gd")

var game
var frames := 0
var wav_tap := ""
var wav_break := ""
var wav_wave := ""
var out_dir := "user://probe/"
var stills := false
var p_tap: AudioStreamPlayer
var p_break: AudioStreamPlayer
var p_wave: AudioStreamPlayer
var wave_played := false
var wave_f := -1
var taps_f: Array = []
var break_f := -1
var prev_seals := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wav_tap="):
			wav_tap = a.trim_prefix("--wav_tap=")
		elif a.begins_with("--wav_break="):
			wav_break = a.trim_prefix("--wav_break=")
		elif a.begins_with("--wav_wave="):
			wav_wave = a.trim_prefix("--wav_wave=")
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
		print("TIMEOUT probe_seal_sfx")
		quit(2)
		return true
	if game == null or game.board == null:
		return false
	var sc: int = game.board.seal_count()
	if sc > prev_seals and not wave_played:
		wave_played = true
		wave_f = frames
		if p_wave != null:
			_play(p_wave, 1.0, -3.0)
	prev_seals = sc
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


func _make_player(path_res: String) -> AudioStreamPlayer:
	var st := _load_wav_direct(path_res)
	if st == null:
		print("BAD WAV ", path_res)
		return null
	var p := AudioStreamPlayer.new()
	p.stream = st
	if AudioServer.get_bus_index("SFX") >= 0:
		p.bus = "SFX"
	root.add_child(p)
	return p


func _write_cues() -> void:
	var mp := Engine.get_write_movie_path()
	if mp == "":
		return
	var d := mp.get_base_dir()
	if d == "":
		return
	var f := FileAccess.open(d.path_join("cues.txt"), FileAccess.WRITE)
	if f != null:
		f.store_line("tap=%s" % wav_tap)
		f.store_line("break=%s" % wav_break)
		f.store_line("wave_wav=%s" % wav_wave)
		f.store_line("wave=%d" % wave_f)
		f.store_line("taps=%s" % str(taps_f))
		f.store_line("break_frame=%d" % break_f)
		f.store_line("end=%d" % frames)
		f.close()


func _on_seal_hit(_cell: Vector2i, hits: int, broken: bool) -> void:
	if broken:
		return
	taps_f.append(frames)
	if p_tap != null:
		_play(p_tap, 1.0 + 0.03 * float(hits - 1), -3.0)


func _on_seal_broken(_cells: Array, reason: String) -> void:
	if reason != "tap":
		return
	break_f = frames
	if p_break != null:
		_play(p_break, 1.0, -1.0)


func _run() -> void:
	root.gui_disable_input = true
	await _wait(2.0 if Engine.get_write_movie_path() != "" else 1.2)
	game.probe_lock = true
	game.skip_intro()
	await _wait(0.4)
	game.demo_reset(11, 8)
	for sid in game.spells.order:
		game.spells.spells[sid].charge = 100.0
	game.board.rise_pause = 1e9
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.board.seal_hit.connect(_on_seal_hit)
	game.board.seal_broken.connect(_on_seal_broken)
	# candidate takes: silence the built-in shatter fallback so only the take's sounds play
	if wav_tap != "" or wav_break != "" or wav_wave != "":
		game.sfx.erase("shatter")
		if wav_tap != "":
			p_tap = _make_player(wav_tap)
			if p_tap == null:
				quit(4)
				return
		if wav_break != "":
			p_break = _make_player(wav_break)
			if p_break == null:
				quit(4)
				return
		if wav_wave != "":
			p_wave = _make_player(wav_wave)
			if p_wave == null:
				quit(4)
				return
	await _wait(0.45)
	await _shot("0_antes")
	# trigger the real seal wave (grey card + banner SELOS CAINDO! + 2 seal blocks); the wave only ticks from phase 6
	game.time = 31.0
	game.phase = 6
	game.seal_interval = 46.0
	game.seal_next_count = 2
	game.seal_timer = 1.6
	await _wait(0.80)
	await _shot("0_card_selo")
	await _wait(1.25)
	await _shot("1_onda_banner")
	await _wait(1.9)
	await _shot("2_blocos_assentados")
	var cell := Vector2i(-1, -1)
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var b = game.board.grid[r][c]
			if b != null and b.sp == "seal" and b.s == BoardScript.S.IDLE and b.fy >= 0.0 and cell.x < 0:
				cell = Vector2i(c, r)
	if cell.x < 0:
		print("NO SEAL BLOCK FOUND")
		quit(5)
		return
	for i in 5:
		game.board.tap_seal(cell)
		await _wait(0.36)
		if i in [0, 2]:
			await _shot("3_toque%d" % (i + 1))
	await _shot("3_toque5")
	await _wait(0.10)
	game.board.tap_seal(cell)
	await _wait(0.14)
	await _shot("4_quebra")
	await _wait(1.15)
	await _shot("5_fim")
	_write_cues()
	print("EVENT wave=%d taps=%s break=%d end=%d" % [wave_f, str(taps_f), break_f, frames])
	await _wait(0.2)
	quit(0)
