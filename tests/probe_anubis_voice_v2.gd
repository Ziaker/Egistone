extends SceneTree
## In-game audition of Anubis's combo call (god voice on consecutive chains >= 4, scripts/game_3d.gd `_god_voice`).
## Today only Ra has a signature vocalization (SoundMix.CHARACTER_VOICES["ra"]), so an Anubis run is silent on chain 4+.
## Plays the real deterministic chain of 5 (4 types, seed 20, height 8, swap row 8 col 0) on the real game:
##   --set=ref : Anubis with no injection (current silence)
##   --set=A|B|C: Anubis; loads the prototype WAV from docs/art-previews/anubis-voz-combo-v2-2026-12-20/audio and hands it to
##                the game's own god voice stream/player, so `_god_voice(chain_level)` triggers it naturally (pitch 1.0)
##   --set=ra  : Ra with the approved Ra-Ancestral-Falcon.wav (reference of the ritual)
## Record (Movie Maker, PNG + WAV, 30 fps):
##   godot --path . --write-movie captures/anubis_voice/A/f.png --fixed-fps 30 -s res://tests/probe_anubis_voice.gd -- --set=A
## Writes cues.txt beside the frames: set, swap, voice_start, voice_end, end.

const VOICE_DIR := "res://docs/art-previews/anubis-voz-combo-v2-2026-12-20/audio/"
const FILES := {"A": "option_a_uivo_lobo.wav", "B": "option_b_uivo_guardiao.wav", "C": "option_c_alcateia_duat.wav"}
const LEAD_NOTE := "audio leads frames by 23 ms (compensated in the builder)"

var game
var frames := 0
var set_key := "REF"
var swap_f := -1
var voice_start_f := -1
var voice_end_f := -1
var end_f := -1
var _was_playing := false
var _loop_done := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--set="):
			set_key = a.trim_prefix("--set=").to_upper()
	if not (set_key in ["REF", "A", "B", "C", "RA"]):
		print("BAD SET ", set_key)
		quit(4)
		return
	game = load("res://scripts/game_3d.gd").new("ra" if set_key == "RA" else "anubis")
	root.add_child(game)
	_run.call_deferred()


func _process(_d: float) -> bool:
	frames += 1
	if frames > 1200:
		print("TIMEOUT probe_anubis_voice")
		quit(2)
		return true
	# END of the voice is detected here (the player stops between steps, during the frame)
	if game != null and game.god_voice_player != null:
		var pl: bool = game.god_voice_player.playing
		if _was_playing and not pl and voice_start_f > 0 and voice_end_f < 0:
			voice_end_f = frames
		_was_playing = pl
	return false


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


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


func _write_cues() -> void:
	var mp := Engine.get_write_movie_path()
	if mp == "":
		return
	var d := mp.get_base_dir()
	if d == "":
		return
	var f := FileAccess.open(d.path_join("cues.txt"), FileAccess.WRITE)
	if f != null:
		f.store_line("set=%s" % set_key)
		f.store_line("swap=%d" % swap_f)
		f.store_line("voice_start=%d" % voice_start_f)
		f.store_line("voice_end=%d" % voice_end_f)
		f.store_line("end=%d" % end_f)
		f.close()


func _run() -> void:
	root.gui_disable_input = true
	await _wait(2.0 if Engine.get_write_movie_path() != "" else 1.2)
	game.probe_lock = true
	game.board.types = 4
	game.demo_reset(20, 8)
	game.board.running = false
	# keep the chain showcase clean: no relic / spell-upgrade chooser opens in the middle of the voice
	game.relic_offers_pending = -100
	game.spells.next_upgrade_score = 100000000
	if set_key in ["A", "B", "C"]:
		var st := _load_wav_direct(VOICE_DIR + String(FILES[set_key]))
		if st == null:
			print("BAD WAV ", FILES[set_key])
			quit(4)
			return
		# same knobs the game would set from SoundMix.CHARACTER_VOICES["anubis"]: stream + god-voice player
		game.god_voice_stream = st
		game.god_voice_streams = [st]
		game.god_voice_player.stream = st
		game.god_voice_player.volume_db = game.GOD_VOICE_DB + 0.0
	game._showcase_caption(("RA VOICE: CHAIN >= 4" if set_key == "RA" else "ANUBIS VOICE: CHAIN >= 4")
		+ ("  (SEM VOZ)" if set_key == "REF" else "  (" + set_key + ")"))
	game.board.chain_finished.connect(func(l: int) -> void: print("chain finished lvl ", l))
	game.board.blocks_cleared.connect(func(n: int, lvl: int, fp: bool, _c: Vector2, _s: int) -> void:
		print("t=%.2f cleared n=%d chain=%d voice_playing=%s" % [game.time, n, lvl, game.god_voice_player.playing]))
	# cues are recorded in _run right where the board step / swap runs, matching the frame number of the play call
	await _wait(1.5)
	swap_f = frames
	print("swap ok: ", game.board.try_swap(8, 0))
	for i in 600:
		await process_frame
		var was_playing: bool = game.god_voice_player.playing
		game.board.step(1.0 / 30.0)
		var now_playing: bool = game.god_voice_player.playing
		if now_playing and not was_playing:
			if voice_start_f < 0:
				voice_start_f = frames
			print("t=%.2f voice START" % game.time)
		if voice_end_f > 0 and frames > voice_end_f + 28:
			_loop_done = true
			break
		if voice_start_f < 0 and i > 300:
			_loop_done = true
			break
	await _wait(0.5)
	end_f = frames
	_write_cues()
	print("VOICE set=%s swap=%d start=%d end=%d chain_peak=%d total=%d %s" % [set_key, swap_f, voice_start_f,
		voice_end_f, game.chain_peak, frames, LEAD_NOTE])
	quit(0)
