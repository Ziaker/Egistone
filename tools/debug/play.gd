extends SceneTree
## Opens the real game (main.tscn) with the debug console on it. Started by tools/debug/dbg.py, which gives it a user folder of its own:
## nothing here ever touches the player's save. The game itself knows nothing about this: no game script loads it and tools/ is not exported.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var script: GDScript = load("res://tools/debug/kit.gd")
	if script == null or not script.can_instantiate():      # an error in the console itself: say so and leave, never hang
		print("PROBLEMA o console de debug não abriu")
		quit(2)
		return
	var kit = script.new()
	kit.name = "Debug"
	root.add_child(kit)
	kit.begin(OS.get_cmdline_user_args())
