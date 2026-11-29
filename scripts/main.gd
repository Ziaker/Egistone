extends Node
## Troca de telas (menu <-> partida) com transição em fade.

const MenuScript = preload("res://scripts/menu.gd")
const GameScript = preload("res://scripts/game.gd")
const FADE_OUT := 0.15
const FADE_IN := 0.25

var current: Node
var fade: ColorRect


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color(0.03, 0.02, 0.01, 1.0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if "--capture" in OS.get_cmdline_user_args():
		var cap = load("res://tests/capture.gd").new()
		add_child(cap)
		cap.run(self)
	else:
		show_menu()


func _swap(n: Node) -> void:
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	if fade.color.a < 1.0:
		var out := create_tween()
		out.tween_property(fade, "color:a", 1.0, FADE_OUT)
		await out.finished
	if current != null:
		current.queue_free()
	current = n
	add_child(n)
	var tin := create_tween()
	tin.tween_property(fade, "color:a", 0.0, FADE_IN)
	await tin.finished
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_menu() -> void:
	var m = MenuScript.new()
	m.play_pressed.connect(start_game)
	_swap(m)


func start_game(god_id: String) -> void:
	var g = GameScript.new(god_id)
	g.back_to_menu.connect(show_menu)
	g.play_again.connect(start_game)
	_swap(g)
