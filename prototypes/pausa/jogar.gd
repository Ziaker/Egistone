extends SceneTree
## The game with the pause prototypes in place, to try them by hand (EXPERIMENTAR.bat): the debug console keeps the player's own save out of it.


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	var kit = load("res://tools/debug/kit.gd").new()
	kit.name = "Debug"
	root.add_child(kit)
	var mount = load("res://prototypes/pausa/mount.gd").new()
	root.add_child(mount)
	kit.begin(OS.get_cmdline_user_args())
	await create_timer(1.0).timeout
	root.title = "Pausa: 1 Gravura  (teclas 1 a 5 trocam a opção, 0 é a de hoje)"
	root.grab_focus()                  # the keys go to the game, not to the panel
