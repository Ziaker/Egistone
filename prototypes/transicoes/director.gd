extends Node
## Prototype of the screen switcher: the real menu and the real run, with a transition between them that can wait for the
## loading. Panel to panel = short trip; menu to run = long trip (cover, hold while the run is built, reveal).

const LabMenu = preload("res://prototypes/transicoes/lab_menu.gd")
const Inks = preload("res://prototypes/transicoes/inks.gd")
const Facts = preload("res://prototypes/transicoes/facts.gd")
var kind := "grains"
var min_hold := 0.0            # films: how long the hold lasts at least (seconds)
var lang := ""                 # "" = the language of the game
var with_facts := true
var calm := false              # films: forces the version of "Reduzir movimento", which otherwise follows the settings
var current: Node
var layer: CanvasLayer
var fx                          # the transition on stage, or null
var busy := false
var god := "ra"
var ti := 0.0
var to := -1000.0
var load_k := 0.0
var load_goal := 0.0
var last_touch := Vector2(360, 850)
const MANIFEST := "res://prototypes/transicoes/run_manifest.json"
var files: Array = []          # what a run needs, asked to the loader threads while the menu is on screen; let go once it is built
var files_total := 1
var files_ready := false
var tap_ms := {}               # lab: what the first frame of a transition costs
var warm_ms := []
var gust = null                # the entrance of the run while it sweeps the hold away
var let_through := false       # a tap may already skip that entrance
static var gust_shader: Shader
var wait_for_card := false     # true: the run is put together only when the picture is at rest (1.7 s longer)


func _ready() -> void:
	process_priority = 1           # after the wind of the run, so both use the same instant
	layer = CanvasLayer.new()
	layer.layer = 60
	add_child(layer)


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		last_touch = ev.position
	if busy and not let_through and not ev is InputEventMouseMotion:
		get_viewport().set_input_as_handled()


func open_menu(g: String) -> void:
	god = g
	var m = LabMenu.new()
	m.director = self
	m.play_pressed.connect(func(gid, _daily): to_run(gid))
	add_child(m)
	move_child(m, 0)
	m.selected = g
	m._apply_god()
	m._show(m._build_title(), false)
	_settle()
	current = m
	if with_facts:
		for i in [1, 2]:
			Facts.prefetch(_fact(i))
	_fetch_run()


func _fetch_run() -> void:
	if not files.is_empty() or files_ready:
		return
	var listed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var todo: Array = listed if listed is Array else []      # without the list the run loads its files by itself, as today
	todo.append("res://prototypes/transicoes/staged_game.gd")
	files_total = todo.size()
	for p in todo:
		ResourceLoader.load_threaded_request(p, "", true)
	while not todo.is_empty():
		var i := 0
		var got := 0
		while i < todo.size() and got < 6:
			match ResourceLoader.load_threaded_get_status(todo[i]):
				ResourceLoader.THREAD_LOAD_LOADED:
					files.append(ResourceLoader.load_threaded_get(todo[i]))
					todo.remove_at(i)
					got += 1
				ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					i += 1
				_:
					todo.remove_at(i)
		await get_tree().process_frame
	await _warm()
	await _warm_run()
	files_ready = true


## The shaders of the run, compiled one per frame on a tiny 3D viewport while something else is on screen.
func _warm_run() -> void:
	var todo: Array = []
	for r in files:
		if r is Shader and not r in todo:
			todo.append(r)
		elif r is GDScript:
			for v in (r as GDScript).get_script_constant_map().values():
				if v is Shader and not v in todo:
					todo.append(v)
	var vp := SubViewport.new()
	vp.size = Vector2i(16, 16)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = get_viewport().msaa_3d      # a pipeline is only good for the same render target
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.position.z = 2.0
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	vp.add_child(sun)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	vp.add_child(box)
	var rect := ColorRect.new()
	rect.size = Vector2(16, 16)
	vp.add_child(rect)
	for s in todo:
		var c := Time.get_ticks_usec()
		var m := ShaderMaterial.new()
		m.shader = s
		var is_3d: bool = (s as Shader).get_mode() == Shader.MODE_SPATIAL
		box.material_override = m if is_3d else null
		rect.material = m if (s as Shader).get_mode() == Shader.MODE_CANVAS_ITEM else null
		await get_tree().process_frame
		await get_tree().process_frame
		warm_ms.append([(s as Shader).resource_path.get_file(), snappedf((Time.get_ticks_usec() - c) / 1000.0, 1.0)])
	vp.queue_free()


## Draws each size of the transition once on a tiny viewport, so its shaders are compiled before the first tap.
func _warm() -> void:
	for is_long in [true, false]:
		var vp := SubViewport.new()
		vp.size = Vector2i(36, 64)
		vp.size_2d_override = Vector2i(720, 1280)
		vp.size_2d_override_stretch = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		var w = _new_fx()
		vp.add_child(w)
		w.setup(Vector2(720, 1280), _bare_sand(god), Vector2(360, 640), is_long, Inks.of(god, kind))
		if is_long and with_facts:
			w.set_fact(_fact(1), _lang())
			Facts.prefetch(_fact(1))
		w.pose(w.card_from + w.card_len if is_long else w.in_len, -1000.0, 0.0)
		if is_long:
			var r := ColorRect.new()
			r.size = Vector2(720, 1280)
			r.material = ShaderMaterial.new()
			r.material.shader = _gust()
			vp.add_child(r)
		await get_tree().process_frame
		await get_tree().process_frame
		vp.queue_free()


func _process(dt: float) -> void:
	if fx == null:
		return
	dt = minf(dt, 1.0 / 30.0)      # a long frame must not eat the movement
	if gust != null and is_instance_valid(gust):
		fx.put("gust_f", gust._front())
		fx.put("gust_t", gust.t)
	ti += dt
	if to > -900.0:
		to += dt
	load_k = move_toward(load_k, load_goal, dt * 1.1)
	fx.pose(ti, to, load_k)
	if to >= fx.out_len:
		_end()


func _new_fx():
	return load("res://prototypes/transicoes/fx_%s.gd" % ("calm" if _still() else kind)).new()


func _still() -> bool:
	return calm or Settings.reduce_motion()


func _lang() -> String:
	return lang if lang != "" else ("pt" if TranslationServer.get_locale().begins_with("pt") else "en")


func _begin(is_long: bool) -> void:
	busy = true
	ti = 0.0
	to = -1000.0
	load_k = 0.0
	load_goal = 0.0
	var c := Time.get_ticks_usec()
	var a := _shot()
	tap_ms["shot"] = (Time.get_ticks_usec() - c) / 1000.0
	c = Time.get_ticks_usec()
	fx = _new_fx()
	layer.add_child(fx)
	fx.setup(get_viewport().get_visible_rect().size, a, last_touch, is_long, Inks.of(god, kind))
	tap_ms["setup"] = (Time.get_ticks_usec() - c) / 1000.0
	c = Time.get_ticks_usec()
	if is_long and with_facts:
		fx.set_fact(_fact(2 if god == "anubis" else 1), _lang())
	tap_ms["fact"] = (Time.get_ticks_usec() - c) / 1000.0


func _fact(i: int) -> String:
	return Facts.CAST[kind][i]


func _end() -> void:
	fx.queue_free()
	fx = null
	busy = false
	_hold_still(false)
	let_through = false
	gust = null


## The frame on screen, with mipmaps (the grains and the hatching read the panel at their own size).
func _shot() -> ImageTexture:
	var im := get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


## What is under the transition, drawn once without being shown.
func _shot_behind() -> ImageTexture:
	layer.visible = false
	RenderingServer.force_draw(false)
	var t := _shot()
	layer.visible = true
	return t


## The next panel must not live on behind its own picture, or it would jump when the picture gives way to it.
func _hold_still(on: bool) -> void:
	get_viewport().msaa_2d = Viewport.MSAA_4X if on and kind == "desert" else Viewport.MSAA_DISABLED      # the crests are edges of a mesh
	var alive = current.get("alive") if current != null and is_instance_valid(current) else null
	if alive != null and is_instance_valid(alive):
		alive.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


## The transition is the entrance: the pieces of the new panel are already in their places when it arrives.
func _settle() -> void:
	var sound: Array = []          # the fades of the music and of the birds keep their time
	if current != null and current.get("_theme_tweens") != null:
		sound.append_array(current._theme_tweens)
		var alive = current.get("alive")
		if alive != null and is_instance_valid(alive) and alive.get("ambience") != null:
			for s in alive.ambience._sets.values():
				sound.append(s.tween)
	for tw in get_tree().get_processed_tweens():
		if tw.is_valid() and tw.is_running() and not tw in sound:
			tw.custom_step(4.0)


func panel(swap: Callable) -> void:
	if busy:
		return
	god = current.selected
	_begin(false)
	swap.call()
	_settle()
	await get_tree().process_frame
	await get_tree().process_frame
	_hold_still(true)
	fx.set_b(_shot_behind())
	to = 0.0 if _still() else ti - fx.short_lag


func to_run(g: String) -> void:
	if busy:
		return
	god = g
	_begin(true)
	while ti < fx.in_len or not files_ready or (wait_for_card and fx.card_t < fx.card_len and fx.fact != ""):
		if min_hold <= 0.0:
			load_goal = maxf(load_goal, 0.5 * files.size() / files_total)
		await get_tree().process_frame
	var run = load("res://prototypes/transicoes/staged_game.gd").new(g)
	current.queue_free()
	run.probe_lock = true
	run.process_mode = Node.PROCESS_MODE_DISABLED
	var from := 0.5 if min_hold <= 0.0 else 0.0
	run.piece.connect(func(k): load_goal = maxf(load_goal, from + k * 0.45))
	add_child(run)
	move_child(run, 0)
	await run.build()
	current = run
	files.clear()
	files_ready = false
	# hold: at least min_hold, so a film shows what the wait looks like
	var t0 := ti
	var k0 := load_goal
	while ti - t0 < min_hold:
		load_goal = lerpf(k0, 1.0, (ti - t0) / min_hold)
		await get_tree().process_frame
	load_goal = 1.0
	run.process_mode = Node.PROCESS_MODE_INHERIT
	run.set_process(true)
	run.set_process_input(true)
	run.set_process_unhandled_input(true)
	var wind = run.intro_ctrl
	if wind != null:
		wind.set_process(false)
	for i in 3:
		await get_tree().process_frame
	while not fx.resting() or load_k < 0.99:
		await get_tree().process_frame
	await _wind_away(wind)


## The approved entrance of the run is the end of the transition: its dunes sweep the hold away and the board is already
## behind them. Same drawing, same clock; only the back dune gets an end, so that the hold shows until the gust reaches it.
func _wind_away(wind) -> void:
	if wind == null or _still():
		# reduced motion: no dunes and no flying cards, it fades over the board already in its place
		if wind != null:
			wind.set_process(true)
			current.skip_intro()
		to = 0.0
		return
	wind.cover_mat.shader = _gust()
	wind.layer.layer = layer.layer + 1
	wind.set_process(true)
	fx.frozen_at = ti
	gust = wind
	let_through = true
	while is_instance_valid(wind) and not wind.done and wind.t < 0.95:
		await get_tree().process_frame
	_end()


static func _gust() -> Shader:
	if gust_shader == null:
		var code: String = load("res://scripts/ui/intro_wind.gd").get_script_constant_map()["COVER_SHADER"]
		var line := "COLOR = vec4(col, a0);"
		assert(line in code, "the shader of the entrance changed: its back dune needs an end here")
		gust_shader = Shader.new()
		gust_shader.code = code.replace(line, """float grown = 0.02 + 0.98 * smoothstep(0.0, 0.26, t);      // it comes in from the corner
		float tail = smoothstep(150.0 * grown, 340.0 * grown, d - b2);
		vec2 tq = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 13.0;
		float dots = smoothstep(-0.06, 0.06, 0.80 * sqrt(1.0 - tail) - length(fract(tq) - 0.5));
		COLOR = vec4(col, a0 * (tail <= 0.0 ? 1.0 : dots));""")
	return gust_shader


## Opening of the app: the hold is the first thing on screen, the menu is built behind it and the title lands.
func open_app(g: String, hold: float) -> void:
	god = g
	busy = true
	fx = _new_fx()
	layer.add_child(fx)
	fx.setup(get_viewport().get_visible_rect().size, _bare_sand(g), get_viewport().get_visible_rect().size * 0.5, true, Inks.of(god, kind))
	if with_facts:
		fx.set_fact(_fact(0), _lang())
	ti = fx.in_len + 0.15
	to = -1000.0
	load_k = 0.0
	load_goal = 0.0
	var t0 := ti
	await get_tree().process_frame
	open_menu(g)
	while ti - t0 < hold:
		load_goal = clampf((ti - t0) / (hold * 0.98), 0.0, 1.0)
		await get_tree().process_frame
	load_goal = 1.0
	while not fx.resting() or load_k < 0.99:
		await get_tree().process_frame
	_hold_still(true)
	fx.set_b(_shot_behind())
	to = 0.0


func _bare_sand(g: String) -> ImageTexture:
	var a := Color("f0b95c") if g != "anubis" else Color("b9a6dc")
	var b := Color("fff0ca") if g != "anubis" else Color("efe7f4")
	var im := Image.create_empty(90, 160, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for y in 160:
		for x in 90:
			im.set_pixel(x, y, a.lerp(b, r.randf()))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)
