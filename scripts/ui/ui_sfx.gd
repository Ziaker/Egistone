class_name UiSfx
extends RefCounted
## The nine creator-selected spell/UI sounds (assets/audio/ui). Plays them unmodified (pitch 1.0, no editing of the
## WAVs) on the "SFX" bus, so Master/SFX volume and mute apply. Every player lives under a host node that keeps
## running while the tree or the game is paused and is independent of Engine.time_scale (real-time clock).
##
## Static on purpose: the main menu and the 3D run both need these sounds and neither owns an audio system the
## other can reach.

const SoundMix = preload("res://scripts/sound_mix.gd")
const DIR := "res://assets/audio/ui/"
const FILES := {
	"charge": "Charge-B",         # spell reaches 100%
	"stroke": "Stroke-D",         # drawing gesture (looped while the finger moves)
	"ready": "Ready-B",           # spell leaves its failure cooldown
	"chain_end": "ChainEnd-D",    # a chain of 2+ is over
	"cards": "Cards-A",           # upgrade cards: three stone knocks, 180 ms apart
	"pause": "Pause-C",
	"resume": "Resume-C",
	"settings": "Settings-C",
	"control": "Control-A",       # settings slider step / control press (single version, never the -Repeat preview)
}
const LEVEL_DB := 0.0             # creator: 0 dB for all nine (files as delivered)

# Stroke-D is 0.81 s: attack, a steady 0.1-0.5 s body, then a tail. The body loops (playback loop points only, the
# WAV is untouched). Points chosen where the waveform meets itself (seam jump 27 of 6,579 RMS).
const STROKE_LOOP_BEGIN := 5085
const STROKE_LOOP_END := 21184
const STROKE_GAIN := 0.6           # creator: gesture sound 40% quieter (linear amplitude, about -4.4 dB)
const STROKE_IDLE_MS := 100        # finger still for this long = the sound ducks out
const STROKE_FADE_IN := 0.02
const STROKE_FADE_OUT := 0.07
const STROKE_FAST_STOP := 0.04     # interruption / failure

# Cards-A: knocks at 0.09 / 0.27 / 0.45 s, synced to Option C "Revelação Solar" (scripts/ui/card_choice_fx.gd):
# the sunlight blade begins sweeping at C_SWEEP_T0 (0.36 s) and ignites the three cards at ~0.46 / 0.64 / 0.82 s.
const CARDS_FIRST_KNOCK := 0.09
const CARDS_KNOCK_GAP := 0.18
const CARDS_FLIP_START := 0.46
const CARDS_CUT_FADE := 0.045

const CONTROL_MIN_GAP_MS := 45     # rapid slider dragging: at most one knock per 45 ms
const CONTROL_VOICES := 3

## name -> number of times played (verification / tests).
static var plays := {}
static var _host: Node
static var _players := {}
static var _control: Array = []
static var _control_i := 0
static var _control_last_ms := -1000000
static var _stroke: AudioStreamPlayer
static var _stroke_stream: AudioStreamWAV
static var _cards_token := 0


class Host extends Node:
	var level := 0.0
	var target := 0.0
	var fade_time := STROKE_FADE_OUT
	var active := false
	var releasing := false
	var last_move_ms := 0
	var clock_ms := 0.0   # real-time clock: frame delta with Engine.time_scale undone (also steady in Movie Maker)

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(delta: float) -> void:
		var dt := delta / maxf(Engine.time_scale, 0.05)
		clock_ms += dt * 1000.0
		UiSfx._stroke_tick(self, int(clock_ms), dt)


static func _ensure() -> bool:
	if is_instance_valid(_host):
		return true
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	_host = Host.new()
	_host.name = "UiSfxHost"
	tree.root.add_child(_host)
	_players.clear()
	_control.clear()
	_stroke = null
	return true


static func _stream(key: String) -> AudioStream:
	return load(DIR + String(FILES[key]) + ".wav") as AudioStream


static func _gain_db(key: String) -> float:
	return SoundMix.db(SoundMix.ui_channel(key))


static func _make_player(key: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _stream(key)
	p.volume_db = LEVEL_DB + _gain_db(key)
	if AudioServer.get_bus_index("SFX") >= 0:
		p.bus = "SFX"
	_host.add_child(p)
	return p


## One-shot (restarts if the same sound is still ringing, so a sound never doubles itself).
static func play(key: String) -> void:
	if not FILES.has(key) or not _ensure():
		return
	if not _players.has(key):
		_players[key] = _make_player(key)
	var p: AudioStreamPlayer = _players[key]
	p.volume_db = LEVEL_DB + _gain_db(key)
	p.play()
	plays[key] = int(plays.get(key, 0)) + 1


## Settings control knock: small round-robin pool, rate-limited so fast dragging cannot pile up or clip.
static func control() -> void:
	if not _ensure():
		return
	var now := int((_host as Host).clock_ms)
	if now - _control_last_ms < CONTROL_MIN_GAP_MS:
		return
	_control_last_ms = now
	if _control.is_empty():
		for i in CONTROL_VOICES:
			_control.append(_make_player("control"))
	var p: AudioStreamPlayer = _control[_control_i % CONTROL_VOICES]
	_control_i += 1
	p.volume_db = LEVEL_DB + _gain_db("control")
	p.play()
	plays["control"] = int(plays.get("control", 0)) + 1


## The whole three-card sequence is one WAV started so its first knock lands at 0.5 s (legacy flip timing; pending
## re-time for the Option C light sweep). With fewer than three cards the sound is faded out just before the first
## knock that has no card.
static func cards(card_count: int) -> void:
	if not _ensure():
		return
	_cards_token += 1
	var token := _cards_token
	var tree := _host.get_tree()
	await tree.create_timer(maxf(0.0, CARDS_FLIP_START - CARDS_FIRST_KNOCK), true, false, true).timeout
	if token != _cards_token:
		return
	play("cards")
	if card_count >= 3 or card_count < 1:
		return
	var p: AudioStreamPlayer = _players["cards"]
	var next_knock := CARDS_FIRST_KNOCK + CARDS_KNOCK_GAP * card_count   # onset of the first knock without a card
	await tree.create_timer(next_knock - CARDS_CUT_FADE - 0.005, true, false, true).timeout
	if token != _cards_token or not is_instance_valid(p) or not p.playing:
		return
	var tw := p.create_tween().set_ignore_time_scale(true)
	tw.tween_property(p, "volume_db", -60.0, CARDS_CUT_FADE)
	tw.tween_callback(func():
		p.stop()
		p.volume_db = LEVEL_DB + _gain_db("cards"))


# ------------------------------------------------------------------------------------------------------------
# Drawing gesture
# ------------------------------------------------------------------------------------------------------------

## Call on every accepted finger movement of a drawn gesture. Starts the sound, or un-ducks it.
static func stroke_move() -> void:
	if not _ensure():
		return
	var h: Host = _host
	h.last_move_ms = int(h.clock_ms)
	if _stroke == null:
		_stroke_stream = (_stream("stroke") as AudioStreamWAV).duplicate()
		_stroke_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_stroke_stream.loop_begin = STROKE_LOOP_BEGIN
		_stroke_stream.loop_end = STROKE_LOOP_END
		_stroke = AudioStreamPlayer.new()
		_stroke.stream = _stroke_stream
		if AudioServer.get_bus_index("SFX") >= 0:
			_stroke.bus = "SFX"
		_host.add_child(_stroke)
	if h.releasing or not _stroke.playing:
		_stroke_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_stroke.stream_paused = false
		h.level = 1.0
		_stroke.volume_db = LEVEL_DB + _gain_db("stroke") + linear_to_db(STROKE_GAIN)
		_stroke.play()
		plays["stroke"] = int(plays.get("stroke", 0)) + 1
		h.releasing = false
	h.active = true
	h.target = 1.0
	h.fade_time = STROKE_FADE_IN
	_stroke.stream_paused = false


## The stroke ended normally (finger lifted): leave the loop and let the tail ring out.
static func stroke_end() -> void:
	if _stroke == null or not is_instance_valid(_host):
		return
	var h: Host = _host
	if not h.active or h.releasing:
		return
	if not _stroke.playing or _stroke.stream_paused or h.level < 0.5:
		stroke_stop(true)
		return
	_stroke_stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	h.releasing = true


## Failure / interruption: short fade, then silence. A tail already ringing out after a normal end is left alone
## unless `force`.
static func stroke_stop(force := false) -> void:
	if _stroke == null or not is_instance_valid(_host):
		return
	var h: Host = _host
	if not h.active or (h.releasing and not force):
		return
	h.releasing = false
	h.target = 0.0
	h.fade_time = STROKE_FAST_STOP
	_stroke.stream_paused = false


static func stroke_active() -> bool:
	return is_instance_valid(_host) and (_host as Host).active


static func stroke_releasing() -> bool:
	return is_instance_valid(_host) and (_host as Host).releasing


static func _stroke_tick(h: Host, now: int, dt: float) -> void:
	if not h.active or _stroke == null:
		return
	if h.releasing:
		_stroke.volume_db = LEVEL_DB + _gain_db("stroke") + linear_to_db(STROKE_GAIN)
		if not _stroke.playing:
			h.active = false
			h.releasing = false
		return
	var tgt := h.target
	if tgt > 0.0 and now - h.last_move_ms > STROKE_IDLE_MS:
		tgt = 0.0      # finger held still: duck out, resume on the next movement
		h.fade_time = STROKE_FADE_OUT
	h.level = move_toward(h.level, tgt, dt / maxf(0.001, h.fade_time))
	_stroke.volume_db = LEVEL_DB + _gain_db("stroke") + linear_to_db(maxf(h.level * STROKE_GAIN, 0.0001))
	if h.level <= 0.001 and tgt <= 0.0:
		if h.target <= 0.0:
			_stroke.stop()          # interruption: done
			h.active = false
		else:
			_stroke.stream_paused = true   # only still: hold the position
