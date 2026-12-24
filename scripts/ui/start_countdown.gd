extends CanvasLayer
## 3-second countdown (3 · 2 · 1) at the start of a run and when the board comes back after a choice (creator, 2026-12-23), with the creator-chosen
## stone-bell audio (assets/audio/transitions/largada.wav, docs/decisions.md §23).

signal finished

const AUDIO_PATH := "res://assets/audio/transitions/largada.wav"
const TOTAL_S := 3.0

var gain_db := 0.0                 # over the "snd_countdown" slider; set before it enters the tree
var disc := true                   # the dark disc under the number; off after a choice, so that it covers no stone (creator, 2026-12-23)
var _held := false
var _elapsed := 0.0
var _last_num := 0
var _lbl: Label
var _ring: Control
var _player: AudioStreamPlayer
var _done := false


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	var vp := get_viewport().get_visible_rect().size
	var blocker := Control.new()
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blocker)

	_ring = Control.new()
	_ring.position = Vector2(vp.x * 0.5 - 110.0, vp.y * 0.5 - 110.0)
	_ring.size = Vector2(220.0, 220.0)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	blocker.add_child(_ring)

	_lbl = Label.new()
	_lbl.text = "3"
	_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl.position = Vector2(vp.x * 0.5 - 100.0, vp.y * 0.5 - 100.0)
	_lbl.size = Vector2(200.0, 200.0)
	_lbl.add_theme_font_size_override("font_size", 112)
	_lbl.add_theme_color_override("font_color", Color("fff2cf"))
	_lbl.add_theme_color_override("font_shadow_color", Color("331c22"))
	_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_lbl.add_theme_constant_override("shadow_offset_y", 5)
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blocker.add_child(_lbl)

	if ResourceLoader.exists(AUDIO_PATH):
		var s := load(AUDIO_PATH)
		if s is AudioStream:
			_player = AudioStreamPlayer.new()
			_player.stream = s
			_player.bus = "SFX"
			var gain := float(Settings.get_value("snd_countdown")) if get_node_or_null("/root/Settings") != null else 1.0
			_player.volume_db = linear_to_db(maxf(gain, 0.001)) + gain_db
			add_child(_player)
			_player.play()
	_pulse_num(3)


## Under the pause menu it waits out of sight, and starts again from 3 when the player is back.
func hold(on: bool) -> void:
	if on == _held:
		return
	_held = on
	if _done:
		if _player != null:
			_player.stop()
		if on:
			queue_free()
		return
	visible = not on
	if on:
		if _player != null:
			_player.stop()
		return
	_elapsed = 0.0
	if _player != null:
		_player.play()
	_pulse_num(3)


func _process(delta: float) -> void:
	if _done or _held:
		return
	_elapsed += delta
	var left := TOTAL_S - _elapsed
	if left <= 0.0:
		_done = true
		visible = false
		if _player != null and _player.playing:
			_player.finished.connect(queue_free)   # the launch of the board (last 0.55 s of the clip) sounds over the first moment of the run
		else:
			queue_free()
		finished.emit()
		return
	var num := int(ceil(left))
	if num != _last_num and num >= 1 and num <= 3:
		_pulse_num(num)
	_ring.queue_redraw()


func _pulse_num(num: int) -> void:
	_last_num = num
	_lbl.text = str(num)
	_lbl.pivot_offset = _lbl.size * 0.5
	var reduce := get_node_or_null("/root/Settings") != null and Settings.reduce_motion()
	if reduce:
		_lbl.scale = Vector2.ONE
		_lbl.modulate.a = 1.0
		return
	_lbl.scale = Vector2(1.28, 1.28)
	_lbl.modulate.a = 0.0
	var tw := create_tween().set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(_lbl, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_lbl, "modulate:a", 1.0, 0.14)


func _draw_ring() -> void:
	var c := _ring.size * 0.5
	var r := 92.0
	if disc:
		_ring.draw_circle(c, r, Color(0.16, 0.09, 0.11, 0.62))
	_ring.draw_arc(c, r, 0.0, TAU, 48, Color(0.95, 0.78, 0.45, 0.35), 4.0, true)
	var frac := fmod(_elapsed, 1.0)
	_ring.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - frac), 48, Color("e64b24"), 7.0, true)
