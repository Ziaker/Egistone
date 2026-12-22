extends SceneTree
## Real time: from the tap on "Infinito" to the board, on the real menu with the director. Prints the longest frames and when
## they happened.  -s res://prototypes/transicoes/lab/probe_flow.gd -- --fresh --fx=grains [--wait] [--today] [--god=ra] [--rest=3.0]
var a := {}
var times: Array = []
var stamps: Array = []
var last := 0
var t0 := 0
var rec := false
var dir


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _process(_d: float) -> bool:
	var n := Time.get_ticks_usec()
	if rec:
		times.append((n - last) / 1000.0)
		stamps.append((last - t0) / 1e6)
	last = n
	return false


func _tap(p: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(ev, true)
		if down:
			await create_timer(0.1).timeout


func _over(ms: float) -> Array:
	var o := []
	for i in times.size():
		if times[i] > ms:
			o.append([snappedf(stamps[i], 0.01), snappedf(times[i], 1.0)])
	return o


func _run() -> void:
	var god: String = a.get("god", "ra")
	var out := {"fx": a.get("fx", "grains"), "adapter": RenderingServer.get_video_adapter_name()}
	root.get_node("Locale").apply("pt_BR")
	if a.has("today"):
		out["fx"] = "today"
		var m = load("res://scripts/main.gd").new()
		root.add_child(m)
		await create_timer(float(a.get("rest", "3.0"))).timeout
		t0 = Time.get_ticks_usec()
		last = t0
		rec = true
		await _tap(Vector2(420, 960))
		while not (m.current is Control and m.current.get("board") != null and m.current.get("intro_ctrl") != null):
			await process_frame
		out["entrance_starts_s"] = snappedf((Time.get_ticks_usec() - t0) / 1e6, 0.01)
		var w = m.current.intro_ctrl
		while is_instance_valid(w) and not w.done:
			await process_frame
	else:
		dir = load("res://prototypes/transicoes/director.gd").new()
		dir.kind = a.get("fx", "grains")
		dir.wait_for_card = a.has("wait")
		root.add_child(dir)
		t0 = Time.get_ticks_usec()
		last = t0
		rec = true
		dir.open_menu(god)
		var asked := Time.get_ticks_usec()
		while not dir.files_ready:
			await process_frame
		out["files_ready_s"] = snappedf((Time.get_ticks_usec() - asked) / 1e6, 0.01)
		out["menu_frames_over_50"] = _over(50.0)
		dir.warm_ms.sort_custom(func(x, y): return x[1] > y[1])
		out["warm"] = [dir.warm_ms.size(), dir.warm_ms.slice(0, 8)]
		rec = false
		times.clear()
		stamps.clear()
		await create_timer(float(a.get("rest", "1.0"))).timeout
		t0 = Time.get_ticks_usec()
		last = t0
		rec = true
		await _tap(Vector2(420, 960))
		while not dir.busy:
			await process_frame
		while dir.fx != null and dir.fx.frozen_at < 0.0:
			await process_frame
		out["entrance_starts_s"] = snappedf((Time.get_ticks_usec() - t0) / 1e6, 0.01)
		while dir.busy:
			await process_frame
		out["steps_ms"] = dir.current.steps_ms
		out["laps_ms"] = dir.current.laps
		out["tap_ms"] = dir.tap_ms
	out["done_s"] = snappedf((Time.get_ticks_usec() - t0) / 1e6, 0.01)
	rec = false
	out["worst_ms"] = snappedf(times.max(), 1.0)
	out["frames"] = times.size()
	out["over_50"] = _over(50.0)
	print("FLOW ", JSON.stringify(out))
	quit()
