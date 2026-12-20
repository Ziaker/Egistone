extends SceneTree
## In-game audition of a card-PICK sound at the end of a phase: opens the real relic choice modal
## (game_3d._open_relic_modal with 3 relic tablets: common + rare + legendary), waits for the cards to be lit,
## then clicks the middle tablet through the modal's own input path. The entrance knock sequence (Cards-A) plays
## as usual. With `--wav=<path>` the built-in pick sound (_sfx("card_pick", 1.0, 0.0) in _pick_relic, option B since
## 2026-12-19) is silenced and the candidate WAV is played once on the SFX bus at 0 dB in the same frame as the click;
## without `--wav` the game's own pick sound plays (reference).
##
## Record (PNG frames + WAV, Movie Maker keeps the real audio):
##   godot --path . --resolution 720x1280 --write-movie captures/relic_pick_sfx/A/f.png --fixed-fps 30 \
##     -s res://tests/probe_relic_pick_sfx.gd -- --fresh --wav=res://docs/art-previews/.../audio/option_a_selo.wav
## Stills:  add `--stills --out=DIR`

const OFFER := ["hourglass", "was_scepter", "sun_lens"]
const CARD_INDEX := 1

var game
var frames := 0
var wav_res := ""
var stills := false
var out_dir := "user://probe/"
var _player: AudioStreamPlayer


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wav="):
			wav_res = a.trim_prefix("--wav=")
		elif a == "--stills":
			stills = true
		elif a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	if stills:
		DirAccess.make_dir_recursive_absolute(out_dir)
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	_run.call_deferred()


func _process(_d: float) -> bool:
	frames += 1
	if frames > 720:
		print("TIMEOUT probe_relic_pick_sfx")
		quit(2)
	return false


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(shot_name: String) -> void:
	if not stills:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("shot ", shot_name)


func _silent_stream(sec := 0.03) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 44100
	s.stereo = false
	var data := PackedByteArray()
	data.resize(int(44100 * sec) * 2)
	s.data = data
	return s


## Loads a 16-bit PCM WAV straight from disk (no import step needed): returns [AudioStreamWAV, mix_rate, channels].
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


func _find_fx(layer: Node):
	for c in layer.get_children():
		if c.has_method("can_pick") and c.has_method("card_root"):
			return c
	return null


func _write_cues(open_f: int, ready_f: int, click_f: int, end_f: int) -> void:
	var mp := Engine.get_write_movie_path()
	if mp == "":
		return
	var d := mp.get_base_dir()
	if d == "":
		return
	var f := FileAccess.open(d.path_join("cues.txt"), FileAccess.WRITE)
	if f != null:
		f.store_line("wav=%s" % wav_res)
		f.store_line("open=%d" % open_f)
		f.store_line("ready=%d" % ready_f)
		f.store_line("click=%d" % click_f)
		f.store_line("end=%d" % end_f)
		f.close()


func _run() -> void:
	root.gui_disable_input = true
	await _wait(2.0 if Engine.get_write_movie_path() != "" else 1.2)
	game.probe_lock = true
	game.skip_intro()
	await _wait(0.45)
	game.demo_reset(11, 7)
	game.board.rise_pause = 1e9
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.phase = 4
	await _wait(0.55)
	await _shot("0_tabuleiro_antes")
	# --- real phase-end relic modal ---
	var f_open := frames
	game._open_relic_modal(OFFER)
	await _wait(0.35)
	await _shot("1_modal_entrando")
	var layer: Control = null
	for c in game.hud.get_children():
		if c is Control and c.has_method("get_children") and _find_fx(c) != null:
			layer = c
	var fx = _find_fx(layer) if layer != null else null
	if fx == null:
		print("NO FX LAYER")
		quit(3)
		return
	# wait until the cards can be picked, then let the lit cards hold for a beat
	var waited := 0
	while not fx.can_pick() and waited < 150:
		await process_frame
		waited += 1
	await _wait(0.55)
	await _shot("2_cartas_acesas")
	var target: Control = fx.card_root(CARD_INDEX)
	var f_ready := frames
	# silence the built-in pick sound and load the candidate (if any)
	if wav_res != "":
		var stream := _load_wav_direct(wav_res)
		if stream == null:
			print("BAD WAV ", wav_res)
			quit(4)
			return
		game.sfx["card_pick"] = _silent_stream()
		game.sfx["sun_full"] = _silent_stream()
		_player = AudioStreamPlayer.new()
		_player.stream = stream
		if AudioServer.get_bus_index("SFX") >= 0:
			_player.bus = "SFX"
		_player.volume_db = 0.0
		root.add_child(_player)
	var f_click := frames
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	target.gui_input.emit(ev)
	if _player != null:
		_player.play()
	print("EVENT open=%d ready=%d click=%d (t=%.3f) wav=%s playing=%s len=%.3f" % [
		f_open, f_ready, f_click, f_click / 30.0, wav_res if wav_res != "" else "(atual card_pick)",
		str(_player.playing) if _player != null else "n/a", _player.stream.get_length() if _player != null else -1.0])
	await _wait(0.42)
	await _shot("3_escolhida_subindo")
	await _wait(0.68)
	await _shot("4_quebrando")
	await _wait(1.15)
	await _shot("5_depois")
	var f_end := frames
	print("EVENT end=%d choosing=%s relics=%s" % [f_end, str(game.choosing_upgrade), str(game.relics)])
	_write_cues(f_open, f_ready, f_click, f_end)
	quit(0)
