extends SceneTree
## In-game audition of a card-SELECTION (pick/confirm) sound candidate (A/B/C) on the real Option C modal.
## The entrance sound (Cards-A) is left untouched and plays normally; on the click, the built-in pick sound
## (`_sfx("card_pick", 1.0, 0.0)` in _pick_upgrade, option B since 2026-12-20) is silenced by swapping
## game.sfx["card_pick"] for a tiny silent stream, and the candidate WAV is played once on the SFX bus at 0 dB in the same frame as the click.
##
## Record: godot --path . --write-movie captures/card_select_sfx/A/f.png --fixed-fps 30 \
##           -s tests/probe_card_select_sfx.gd -- --option A
## Live:   godot --path . -s tests/probe_card_select_sfx.gd -- --option A   (plays once and quits)

const FILES := {
	"A": "option_a_selo.wav",
	"B": "option_b_pedra.wav",
	"C": "option_c_asa.wav",
}

var game
var frames := 0
var opt := "A"
var _player: AudioStreamPlayer


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--option" and i + 1 < args.size():
			opt = args[i + 1].to_upper()
	if not FILES.has(opt):
		opt = "A"
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()


func _process(_d: float) -> bool:
	frames += 1
	if frames > 420:
		print("TIMEOUT probe_card_select_sfx")
		quit(2)
	return false


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _silent_stream(sec := 0.03) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 44100
	s.stereo = false
	var data := PackedByteArray()
	data.resize(int(44100 * sec) * 2)
	s.data = data
	return s


func _run() -> void:
	await _wait(2.0 if Engine.get_write_movie_path() != "" else 2.5)
	game.probe_lock = true
	game.get_viewport().gui_disable_input = true
	game.demo_reset(11, 8)
	game.board.rise_pause = 1e9
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	await _wait(0.45)

	var f_open := frames
	game._open_upgrade_modal(["line_cut", "sun_beam", "divine_light"])
	print("EVENT open option=%s frame=%d t=%.3f" % [opt, f_open, f_open / 30.0])

	await _wait(2.15)
	var layer: Control = game.upgrade_layer
	var target: Control = null
	if layer != null:
		for c in layer.get_children():
			if c is Control and c.has_meta("choice_card") and int(c.get_meta("choice_index", -1)) == 1:
				target = c
	# Silence the old pick sound and load the candidate
	game.sfx["card_pick"] = _silent_stream()
	game.sfx["sun_full"] = _silent_stream()
	var path := "res://docs/art-previews/card-select-sfx/" + String(FILES[opt])
	var stream: AudioStream = load(path)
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
	if target != null:
		target.gui_input.emit(ev)
	_player.play()
	print("EVENT click option=%s frame=%d t=%.3f card=%s playing=%s len=%.3f path=%s" % [opt, f_click, f_click / 30.0, str(target != null), str(_player.playing), stream.get_length() if stream != null else -1.0, path])

	await _wait(2.2)
	print("EVENT end frame=%d t=%.3f choosing=%s" % [frames, frames / 30.0, str(game.choosing_upgrade)])
	quit(0)
