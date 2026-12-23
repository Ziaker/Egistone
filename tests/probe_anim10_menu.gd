extends SceneTree
## Video of item 10 through the real main scene: title -> Altar (spin button spring, the won relic banner and its
## tablet greeting in the collection) -> title -> Play: the Nile halftone sweep into the run -> back to the menu with
## the same sweep.
## godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_anim10_menu.gd -- --fresh

var main


func _initialize() -> void:
	main = load("res://scripts/main.gd").new()
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _find_button(n: Node, text_part: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if text_part in (b as Button).text:
			return b
	return null


func _run() -> void:
	root.gui_disable_input = true
	await _frames(90)
	root.get_node("Save").coins = 900
	var menu = main.current
	menu.open("altar")
	await _frames(60)
	var spin := _find_button(main.current, str(Data.ALTAR_COST))
	print("spin button: ", spin)
	if spin != null:
		spin.button_down.emit()
		await _frames(8)
		spin.button_up.emit()
		await _frames(4)
		spin.pressed.emit()
	await _frames(110)
	menu.back()
	await _frames(45)
	print("BEAT start game")
	root.get_node("Save").tutorial_done = true
	main.start_game("ra")
	await _frames(170)
	print("BEAT back to menu")
	main.current.back_to_menu.emit()
	await _frames(80)
	quit()
