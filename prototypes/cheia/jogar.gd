extends SceneTree
## The game with "Cheia" in the place of the pause (EXPERIMENTAR.bat). The debug console keeps the player's own save out of it.


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	var kit = load("res://tools/debug/kit.gd").new()
	kit.name = "Debug"
	root.add_child(kit)
	root.add_child(load("res://prototypes/cheia/mount.gd").new())
	kit.begin(OS.get_cmdline_user_args())
	await create_timer(1.0).timeout
	root.title = "Cheia (guardada): aperte a pausa"
	root.grab_focus()
