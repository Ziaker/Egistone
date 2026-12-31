extends SceneTree
## Auditoria menu 2: BUG 36 (uma fase suspensa que não existe mais vira uma partida fantasma ao começar outra).
## Run: godot --headless --path . -s res://tests/test_audit_menu2.gd

var passes := 0
var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _initialize() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var save = root.get_node("Save")
	var menu_script: GDScript = load("res://scripts/menu.gd")
	save.reset_progress()
	var data_node: Node = root.get_node("Data")
	data_node.JOURNEY_OPEN = true
	var stage_file: String = save.stage_run_path()
	var stale := {"stage": "ghost_stage", "god": "ra", "score": 1234, "phase": 2, "saved_at": 1.0, "counters": {}}
	save.write_atomic(stage_file, JSON.stringify(stale))
	var runs0: int = save.stat("runs")
	var journey0: int = save.stat("runs_journey")
	var hist0: int = save.history.size()
	var started: Array = []
	var m = menu_script.new()
	root.add_child(m)
	await process_frame
	m._ask_suspended(true, func():
		started.append(true)
		save.close_suspended(true))
	await process_frame
	check(started.size() == 1, "bug36: a nova fase ainda começa")
	check(save.read_json(stage_file).is_empty(), "bug36: o arquivo da fase que não existe mais é apagado")
	check(save.stat("runs") == runs0 and save.stat("runs_journey") == journey0, "bug36: nenhuma partida fantasma é contada")
	check(save.history.size() == hist0, "bug36: nenhuma entrada fantasma no histórico")
	data_node.JOURNEY_OPEN = false
	m.free()
	save.reset_progress()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
