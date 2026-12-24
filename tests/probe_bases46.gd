extends SceneTree
## In-game evidence of bases 04 Terra Vermelha and 06 Obsidiana do Duat. Record it with Movie Maker (30 fps fixed).
##   -s tests/probe_bases46.gd -- --fresh [--do=loops,stills,run,altar] [--bases=terra_vermelha,obsidiana] [--out=DIR]
##   loops:  two turns of the ground (240 frames), day; prints MARK lines with the movie frame where each section starts
##   stills: frames 0 31 60 89 120, night, flames of the Duat, close-up of the seam (size of the window: 720x1280 or 720x1600)
##   run:    a real run with the bot, the sun going down on the way
##   altar:  the section of the bases: buying one, fixing it, switching the draw

const BaseSurfaceLoader = preload("res://scripts/fx/base_surface_loader.gd")
const Bot = preload("res://scripts/live/live_bot.gd")

var sections := PackedStringArray(["loops", "stills", "run", "altar"])
var bases := PackedStringArray(["terra_vermelha", "obsidiana"])
var out_dir := "user://probe/"
var g = null
var tick := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--do="):
			sections = a.trim_prefix("--do=").split(",")
		elif a.begins_with("--bases="):
			bases = a.trim_prefix("--bases=").split(",")
		elif a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	process_frame.connect(func(): tick += 1)
	_main.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join("%s-%d.png" % [name, root.size.y]))


func _mark(name: String) -> void:
	print("MARK %s %d" % [name, tick])


func _main() -> void:
	root.gui_disable_input = true
	# the window manager may shrink the window; the picture keeps the size asked with --size
	root.size = Vector2i(ProjectSettings.get_setting("display/window/size/window_width_override", 720), ProjectSettings.get_setting("display/window/size/window_height_override", 1280))
	root.get_node("Settings").values["reduce_motion"] = "off"
	root.get_node("Settings").set_value("language", "pt_BR")
	var save = root.get_node("Save")
	save.unlocked_bases = save.BASE_IDS.duplicate()
	for id in bases:
		save.set_fixed_base(id)   # the run takes it from the save, like a player's
		if "loops" in sections or "stills" in sections:
			await _open(4)
			g.paused = true
			await _frames(4)
			if "loops" in sections:
				await _loop(id)
			if "stills" in sections:
				await _stills(id)
			await _close()
		if "run" in sections:
			await _run(id)
			await _close()
	if "altar" in sections:
		await _altar(save)
	quit()


func _open(height: int, god := "ra") -> void:
	g = load("res://scripts/game_3d.gd").new(god, false, {}, "")
	root.add_child(g)
	await _frames(2)
	if g.intro_active:
		g.skip_intro()
	await _frames(2)
	if height > 0:
		g.demo_reset(11, height)
	await _frames(60)


func _close() -> void:
	g.queue_free()
	g = null
	await _frames(3)


func _lock(frame: int) -> void:
	var t := float(frame % 120) / 30.0
	g.base_surface_locked_t = t
	BaseSurfaceLoader.set_param(g.base_surface_mats, "manual_t", t)
	BaseSurfaceLoader.update_fx(g.base_surface_fx, t)


func _hour(h: float) -> void:
	g.hour = h
	g._apply_daylight(true)


func _loop(id: String) -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var gpu := 0.0
	_lock(0)
	_mark("loop-" + id)
	for f in 240:
		_lock(f)
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	_mark("end")
	print("PERF %s gpu_ms=%.2f" % [id, gpu / 240.0])


func _stills(id: String) -> void:
	for f in [0, 31, 60, 89, 120]:
		_lock(f)
		await _frames(3)
		await _snap("%s-f%03d" % [id, f])
	_hour(1.0)
	for f in [31, 89]:
		_lock(f)
		await _frames(3)
		await _snap("%s-noite-f%03d" % [id, f])
	_hour(0.0)
	_lock(31)
	g.set_process(false)
	g.flames_mat.set_shader_parameter("amount", 1.0)
	g.flames_mat.set_shader_parameter("opacity", 0.85)
	g.flames.visible = true
	await _frames(12)
	await _snap("%s-chamas" % id)
	g.flames_mat.set_shader_parameter("amount", 0.0)
	_lock(31 if id == "terra_vermelha" else 30)
	g.hud.visible = false
	var c: Camera3D = g.cam
	c.projection = Camera3D.PROJECTION_PERSPECTIVE
	c.fov = 38.0
	c.frustum_offset = Vector2.ZERO
	c.look_at_from_position(Vector3(1.26, -9.96, 6.18), Vector3(0.56, -11.40, 1.36), Vector3.UP)
	await _frames(3)
	await _snap("%s-perto" % id)


func _run(id: String) -> void:
	_mark("run-" + id)
	await _open(0)
	var bot = Bot.new()
	bot.setup(g.board, 0.7)
	g.add_child(bot)
	for f in 390:
		if f > 150 and f < 300:
			_hour((f - 150) / 150.0)
		if f == 200:
			g._pillar_raise()   # the buried row comes up from behind the ground
		if g.choosing_upgrade and f % 15 == 0:
			_take_card(g.hud)
		await process_frame
	_mark("end")


func _take_card(node: Node) -> void:
	for c in node.find_children("*", "", true, false):
		if c.has_method("card_root") and c.can_pick():
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			(c.card_root(0) as Control).gui_input.emit(ev)
			return


func _press(menu: Node, text: String, nth := 0) -> void:
	var hits: Array = menu.screen.find_children("*", "Button", true, false).filter(func(b): return text in _label(b))
	print("PRESS ", text, " ", hits.size())
	if nth < hits.size():
		hits[nth].pressed.emit()


func _label(b: Button) -> String:
	var t := b.text
	for l in b.find_children("*", "Label", true, false):
		t += (l as Label).text
	return t


func _altar(save: Node) -> void:
	save.unlocked_bases = ["desert", "nilo"]
	save.enabled_bases = ["desert", "nilo"]
	save.set_base_mode("all_random")
	save.coins = 11250
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _frames(50)
	menu.open("altar")
	await _frames(60)
	_mark("altar")
	await _to_bases(menu, true)
	await _frames(20)
	await _snap("altar-antes")
	_press(menu, "5.000", 2)   # Terra Vermelha: the third locked base
	await _frames(70)   # the screen comes back where it was
	await _snap("altar-comprada")
	_press(menu, "Usar sempre", 2)
	await _frames(90)
	await _snap("altar-escolhida")
	_mark("end")
	print("SAVE ", save.unlocked_bases, " ", save.base_mode, " ", save.fixed_base, " ", save.coins)


func _to_bases(menu: Node, slide: bool) -> void:
	var sc: ScrollContainer = menu.screen.find_children("*", "ScrollContainer", true, false)[0]
	var end := int(sc.get_v_scroll_bar().max_value)
	if slide:
		for i in 40:
			sc.scroll_vertical = int(end * smoothstep(0.0, 1.0, i / 39.0))
			await process_frame
	sc.scroll_vertical = end
	await _frames(2)
