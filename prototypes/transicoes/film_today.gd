extends "res://prototypes/transicoes/film.gd"
## The same taps on the game as it is today (main.gd untouched), for comparison.
var main_node


func _idle_after(s: float) -> void:
	await _wait(0.75 + s)


func _run() -> void:
	var set_node = root.get_node("Settings")
	set_node.values["reduce_motion"] = "off"
	set_node.values["gfx_quality"] = "high"
	root.get_node("Locale").apply("pt_BR")
	root.get_node("Save").coins = 80
	main_node = load("res://scripts/main.gd").new()
	root.add_child(main_node)
	var top := CanvasLayer.new()
	top.layer = 100
	root.add_child(top)
	finger = Control.new()
	finger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finger.draw.connect(func():
		if finger_k > 0.0:
			var e := 1.0 - finger_k
			finger.draw_circle(finger_at, 24.0 + 10.0 * e, Color(1, 1, 1, 0.42 * finger_k))
			finger.draw_arc(finger_at, 30.0 + 26.0 * e, 0, TAU, 48, Color(1, 1, 1, 0.9 * finger_k), 3.0, true))
	top.add_child(finger)
	await _wait(2.2)
	await _tap(Vector2(360, 851))
	await _idle_after(0.75)
	await _tap(Vector2(66, 65))
	await _idle_after(0.70)
	await _tap(Vector2(94, 1215))
	await _idle_after(0.75)
	await _tap(Vector2(360, 1205))
	await _idle_after(2.8)
	print("FILM done")
	quit()
