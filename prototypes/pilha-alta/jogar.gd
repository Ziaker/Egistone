extends SceneTree
## The game with the three warnings of a tall tower in place, to try them by hand (EXPERIMENTAR.bat): the debug console keeps the player's own
## save out of it.


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	var kit = load("res://tools/debug/kit.gd").new()
	kit.name = "Debug"
	root.add_child(kit)
	var mount = load("res://prototypes/pilha-alta/mount.gd").new()
	root.add_child(mount)
	kit.begin(OS.get_cmdline_user_args())
	await create_timer(1.0).timeout
	root.title = "Pilha alta: 1 Apep  (teclas 1, 2 e 3 trocam a opção, 0 volta ao aviso de hoje)"
	root.grab_focus()                  # the keys go to the game, not to the panel
