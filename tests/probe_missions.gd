extends SceneTree
## Film and stills of the missions: --night --god=ra|anubis --state=mix|new --stills=NAME:SEC,... --out=DIR --only=title|board|first --lang=en --large --reduced
var a := {}
var menu

func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()

func _run() -> void:
	if a.has("stills"):
		var sz: PackedStringArray = String(a.get("size", "720x1280")).split("x")
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)      # a framed window is clamped to the monitor
		await process_frame
		DisplayServer.window_set_size(Vector2i(int(sz[0]), int(sz[1])))
		await process_frame
		await process_frame
	var st = root.get_node("Settings")
	st.values["reduce_motion"] = "on" if a.has("reduced") else "off"
	if a.has("large"): st.values["text_size"] = st.TEXT_SCALES.size() - 1
	root.get_node("Locale").apply(a.get("lang", "pt_BR"))
	var save = root.get_node("Save")
	save.coins = 2480
	save.selected_god = a.get("god", "ra")
	save.best_level = 60
	seed_state(save)
	st.values["night_mode"] = a.has("night")
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	if a.get("only", "") in ["board", "first"]:
		load("res://scripts/ui/missions_board.gd").page = "period" if a.only == "board" else "first"
		menu.open("missions")
	if a.has("stills"):
		var t := 0.0
		for kv in String(a.stills).split(","):
			var p := kv.split(":")
			if p[0] == "open": menu.open("missions"); continue
			if p[0] == "period" or p[0] == "first": press(board().find_child("Tab_" + p[0], true, false)); continue
			if p[0].begins_with("tap"): tap(p[0].trim_prefix("tap")); continue
			while t < float(p[1]):
				t += await wait_frame()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s.png" % [a.out, p[0]])
	else:
		var only: String = a.get("only", "")
		if a.has("tour"):                    # the title, the first steps, two rewards, the other page and back
			await sec(2.5)
			await press(menu.screen.find_child("Missions", true, false))
			await sec(3.4)
			for k in ["first1", "first3"]:
				tap(k); await sec(2.5)
			await press(board().find_child("Tab_period", true, false))
			await sec(2.8)
			await press(board().find_child("Tab_first", true, false))
			await sec(2.4)
			menu.back()
			await sec(1.8)
			quit(); return
		if only != "board":
			await sec(float(a.get("title", "7")))
			if only == "title": quit(); return
			await press(menu.screen.find_child("Missions", true, false))
		await sec(3.6)
		for k in ["daily0", "weekly2"]:
			tap(k); await sec(2.4)
		await sec(1.0)
		menu.back()
		await sec(2.2)
	quit()

## Real missions of a real date, some done, some paid.
func seed_state(save) -> void:
	var M = load("res://scripts/modes/missions.gd")
	M.forced_now = int(Time.get_unix_time_from_datetime_string(a.get("date", "2026-12-23T18:40:00")))
	if a.get("state", "mix") != "mix": return
	for kv in [["seq_best", 6], ["phase_best_ra", 4], ["matches", 1000], ["blocks_mummy", 13], ["chain_best_ra", 3], ["drawings_perfect", 7],
			["daily_stars", 2]]:
		save.stats[kv[0]] = kv[1]
	save.journey["ra_trial"] = 2
	save.missions["first"] = {"c": ["seq"]}
	for k in ["daily", "weekly"]:
		var ms: Array = M.list(k)
		var share: Array = [1.0, 0.66, 0.4] if k == "daily" else [0.62, 0.45, 1.0, 0.3, 1.0, 0.55, 0.2, 0.7]
		var p := []
		var c := []
		for i in ms.size():
			p.append(int(ms[i].goal * share[i]))
			c.append(1 if k == "weekly" and i == 4 else 0)
		if not save.missions.has(k): save.missions[k] = {}
		save.missions[k][str(M.day_id() if k == "daily" else M.week_id())] = {"p": p, "c": c}

func board(): return menu.screen.get_child(0)
func tap(k: String) -> void: press(board().rows[k].find_child("Claim", true, false))
func press(b: Button) -> void:
	b.button_down.emit(); await sec(0.09); b.button_up.emit(); b.pressed.emit()
func sec(s: float) -> void: await create_timer(s).timeout
func wait_frame() -> float:
	await process_frame
	return root.get_process_delta_time()
