extends SceneTree
## Headless text layout audit over every screen, modal, pause submenu, banner and result screen.
## The guard is tried first on planted texts, and again on every screen: a twin set on each text in sight has to be reported.
## godot --headless --path . -s tests/test_text_layout.gd -- --fresh
## Optional: --shots DIR saves one PNG per screen (pt_BR, largest text size, 1280 high) when not headless.
## The whole takes a few minutes. In parts of under a minute: --part menu|game|journey, --lang en|pt_BR, --text 0|1|2,
## --high 1280|1560, together or alone (with --shots, a PNG of every combination asked for).

const TIMEOUT_S := 240.0
const WIDTH := 720
const HEIGHTS := [1280, 1560]
const LOCALES := ["en", "pt_BR"]
const MENU_SCREENS := ["gods", "journey", "duat", "achievements", "altar", "settings", "credits", "missions"]
const BANNERS := [
	["game/banner_apep", "BANNER_APEP_ATTACK", "apep", false],
	["game/banner_mummy", "BANNER_RED_MUMMY_ATTACK", "mummy", false],
	["game/banner_phase", "BANNER_PHASE", "sand", true],
	["game/banner_revive", "REVIVE_HEART", "sand", false],
	["game/banner_filter", "TOAST_FILTER_UNLOCKED", "sand", false],
]

## Where a surface hides whole texts: the sheet of the pause (the gold) and its submenus, and a notice over the ribbon it lands on. Anywhere
## else a text the guard calls hidden is a mistake of the guard.
const COVERS := ["game/pause", "game/pause_powers", "game/pause_settings", "menu/toast", "menu/toast_event"]

var violations := 0
var covered := {}
var seen := 0
var hidden := 0
var shots_dir := ""
var headless := true
var part := ""
var locales: Array = LOCALES
var heights: Array = HEIGHTS
var only_size := -1
var picked := false
var shooting := false
var saved_values := {}
var menu_script
var game_script
var guard_script


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--shots" and i + 1 < args.size():
			shots_dir = args[i + 1]
		elif args[i] == "--part":
			part = args[i + 1]
			picked = true
		elif args[i] == "--lang":
			locales = [args[i + 1]]
			picked = true
		elif args[i] == "--text":
			only_size = int(args[i + 1])
			picked = true
		elif args[i] == "--high":
			heights = [int(args[i + 1])]
			picked = true
	headless = DisplayServer.get_name() == "headless"
	if shots_dir != "" and not headless:
		DirAccess.make_dir_recursive_absolute(shots_dir)
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(_on_timeout)
	_run.call_deferred()


func _on_timeout() -> void:
	print("TIMEOUT: test_text_layout exceeded %.0f s" % TIMEOUT_S)
	quit(2)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _run() -> void:
	await process_frame
	guard_script = load("res://scripts/ui/text_guard.gd")
	menu_script = load("res://scripts/menu.gd")
	game_script = load("res://scripts/game_3d.gd")
	var settings_script = load("res://scripts/settings.gd")
	var settings := root.get_node("Settings")
	var locale := root.get_node("Locale")
	for k in ["text_size", "reduce_motion"]:
		saved_values[k] = settings.values.get(k)
	settings.values["reduce_motion"] = "on"   # shorter animations; in memory only
	guard_script.install(self)
	_check_guard()
	var scales: Array = settings_script.TEXT_SCALES
	for loc in locales:
		for si in scales.size():
			if only_size >= 0 and si != only_size:
				continue
			for h in heights:
				settings.values["text_size"] = si   # in memory only, never saved
				shooting = not headless and shots_dir != "" and (picked or (loc == "pt_BR" and si == scales.size() - 1 and h == 1280))
				root.size = Vector2i(WIDTH, int(h))
				await _frames(2)
				locale.apply(loc)
				await _frames(1)
				var ctx := {"locale": loc, "size": float(scales[si]), "height": int(h)}
				if part in ["", "menu"]:
					await _run_menu(ctx)
				if part in ["", "game"]:
					await _run_game(ctx)
				if part in ["", "journey"]:
					await _run_journey(ctx)
	guard_script.uninstall()
	for k in saved_values:
		settings.values[k] = saved_values[k]
	var names := PackedStringArray()
	for n in covered.keys():
		names.append(String(n))
	print("SCREENS: " + ", ".join(names))
	print("TEXTS: %d in sight, %d under a cover" % [seen, hidden])
	print("RESULT: %d violations" % violations)
	quit(1 if violations > 0 else 0)


func _run_menu(ctx: Dictionary) -> void:
	var menu = menu_script.new()
	root.add_child(menu)
	await _frames(2)
	await _check("menu/title", menu, ctx, Callable(), 1.2)
	menu._quit_confirm()
	await _frames(1)
	await _check("menu/quit_confirm", menu, ctx, Callable(), 1.0)
	if menu.has_node("QuitBox"):
		menu.get_node("QuitBox").queue_free()
	await _frames(1)
	for name in MENU_SCREENS:
		menu.open(String(name))
		await _frames(2)
		await _check("menu/" + String(name), menu, ctx, Callable(), 1.2)
		menu.back()
		await _frames(2)
	var toast_before: int = menu.get_child_count()
	menu._toast(String(TranslationServer.translate("SET_BACKUP_DONE")) % "user://backup.json")
	await _frames(1)
	await _check("menu/toast", menu, ctx, Callable(), 0.5)
	_free_new_children(menu, toast_before)
	await _frames(1)
	toast_before = menu.get_child_count()
	menu._toast(String(TranslationServer.translate("EVENT_CLOSED_TOAST")))   # the one that opens over the title
	await _frames(1)
	await _check("menu/toast_event", menu, ctx, Callable(), 0.5)
	_free_new_children(menu, toast_before)
	await _frames(1)
	menu.queue_free()
	await _frames(1)


func _run_game(ctx: Dictionary) -> void:
	var game = game_script.new("ra")
	root.add_child(game)
	await _frames(3)
	await _end_intro(game)
	game.probe_lock = true
	game.demo_reset(11, 8)
	await _frames(2)
	await _check("game/hud", game, ctx, _settle_game_pillars.bind(game), 2.6)

	for b in BANNERS:
		var text: String = String(TranslationServer.translate(b[1]))
		if bool(b[3]):
			text = text % game._roman(3)
		var before: int = game.callouts.get_child_count()
		game._banner(text, String(b[2]))
		await _frames(1)
		await _check(String(b[0]), game, ctx, _settle_banners.bind(game, before), 0.9)
		_free_new_children(game.callouts, before)
		await _frames(1)

	var cb: int = game.callouts.get_child_count()
	game._callout("COMBO", 6, Vector2(360, 700))
	await _frames(1)
	await _check("game/callout", game, ctx, _settle_banners.bind(game, cb), 0.35)
	_free_new_children(game.callouts, cb)
	await _frames(1)

	game._toggle_pause()
	await _frames(2)
	await _check("game/pause", game, ctx, _settle_game_pillars.bind(game), 1.0)
	var pb: int = game.pause_layer.get_child_count()
	game._open_powers(game.pause_layer)
	await _frames(2)
	await _check("game/pause_powers", game, ctx, Callable(), 1.0)
	_free_new_children(game.pause_layer, pb)
	await _frames(1)
	var qb: int = game.pause_layer.get_child_count()
	game._open_quick_settings(game.pause_layer)
	await _frames(2)
	await _check("game/pause_settings", game, ctx, Callable(), 1.0)
	_free_new_children(game.pause_layer, qb)
	await _frames(1)
	var closing: Control = game.pause_layer
	game._toggle_pause()
	while is_instance_valid(closing):   # the sheet sinks out before anything else opens
		await process_frame

	game._open_upgrade_modal(game.spells.eligible_upgrades())
	await _frames(2)
	await _check("game/upgrade_modal", game, ctx, Callable(), 0.8)
	if game.upgrade_layer != null and is_instance_valid(game.upgrade_layer):
		game.upgrade_layer.queue_free()
	game.upgrade_layer = null
	game.choosing_upgrade = false
	game.board.running = not game.paused and not game.game_over
	await _frames(2)

	game.phase = 3
	var rb: int = game.hud.get_child_count()
	game._open_relic_modal(["clepsydra", "hourglass", "feather_of_maat"])
	await _frames(2)
	await _check("game/relic_modal", game, ctx, Callable(), 0.8)
	_free_new_children(game.hud, rb)
	if game.relic_layer != null and is_instance_valid(game.relic_layer):
		game.relic_layer.queue_free()
	game.relic_layer = null
	game.choosing_upgrade = false
	game.board.running = not game.paused and not game.game_over
	await _frames(2)

	game.score = 18450
	game.chain_peak = 4
	game.phase = 3
	game.run_gold = 127
	game.prev_best = 21300
	game.game_over = true
	game.board.running = false
	game._show_results()
	await _frames(2)
	await _check("game/results", game, ctx, _settle_results.bind(game), 2.6)
	if game.results != null and is_instance_valid(game.results):
		game.results.queue_free()
	game.results = null
	game.game_over = false
	await _frames(1)
	game.queue_free()
	await _frames(2)


## The audit reads the resting layout, and the pause menu only opens once the entrance is over.
func _end_intro(game: Node) -> void:
	game.skip_intro()
	while game.intro_active:
		await process_frame
	await _wait(0.6)


func _run_journey(ctx: Dictionary) -> void:
	var st: Dictionary = Journey.stages()[0]
	var game = game_script.new("ra", false, {}, String(st.id))
	root.add_child(game)
	await _frames(3)
	await _end_intro(game)
	game.probe_lock = true
	game.demo_reset(11, 8)
	var half := maxi(1, game._goal_target() / 2)
	game.score = half
	game._process(0.0)
	await _frames(2)
	await _check("game/journey_hud", game, ctx, _settle_game_pillars.bind(game), 2.6)
	game.score = game._goal_target()
	game.game_over = true
	game.board.running = false
	game._show_stage_won(3, 80, true)
	await _frames(2)
	await _check("game/journey_win", game, ctx, _settle_results.bind(game), 1.2)
	game.score = half
	game._process(0.0)
	game._show_stage_lost()
	await _frames(2)
	await _check("game/journey_lose", game, ctx, _settle_results.bind(game), 1.2)
	game.queue_free()
	await _frames(2)


func _check(screen_name: String, audit_root: Node, ctx: Dictionary, settle: Callable = Callable(), capture_wait: float = 1.0) -> void:
	covered[screen_name] = true
	if shooting:
		await _wait(capture_wait)
		guard_script.flush(self)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var tag := "_%s_%.2f_%d" % [ctx["locale"], ctx["size"], ctx["height"]] if picked else ""
		img.save_png(shots_dir.path_join(screen_name.replace("/", "_") + tag + ".png"))
	paused = true
	if settle.is_valid():
		settle.call()
	_force_visible(audit_root)
	guard_script.flush(self)
	var screen_rect := root.get_visible_rect()
	var list: Array[Dictionary] = guard_script.audit(audit_root, screen_rect)
	var blind := _twins(audit_root, screen_rect)
	paused = false
	for v in list:
		_report(screen_name, ctx, v)
	seen += int(blind["seen"])
	hidden += (blind["missed"] as Array).size()
	if not screen_name in COVERS or int(blind["seen"]) == 0:
		for t in blind["missed"]:
			violations += 1
			print("VIOLATION screen=%s locale=%s text_size=%.2f height=%d kind=not_read text=\"%s\": the guard does not see it" % [screen_name, ctx["locale"], ctx["size"], ctx["height"], t])


## Sets a twin with one letter more on every text of the screen and counts the ones the guard reports: "seen", and the texts of the
## "missed" ones (hidden by a cover). Texts outside the screen or scrolled out of their list do not count.
func _twins(audit_root: Node, screen_rect: Rect2) -> Dictionary:
	var twins := {}
	for n in audit_root.find_children("*", "", true, false):
		if not (n is Label or n is Button) or not guard_script._is_live_viewport(n) or not guard_script._is_visible(n):
			continue
		var item: Dictionary = guard_script._audit_text_control(n)
		if item.is_empty() or (item["ink"] as Array).is_empty() or not screen_rect.intersects(item["ink_rect"]):
			continue
		var box: Rect2 = guard_script._content_rect_local(n)
		var l := Label.new()
		l.text = String(item["text"]) + "X"
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.add_theme_font_override("font", n.get_theme_font("font"))
		l.add_theme_font_size_override("font_size", n.get_theme_font_size("font_size"))
		l.horizontal_alignment = guard_script._h_alignment(n)
		l.vertical_alignment = guard_script._v_alignment(n)
		l.autowrap_mode = n.autowrap_mode if (item["ink"] as Array).size() > 1 else TextServer.AUTOWRAP_OFF   # one letter more must not break a full line in two
		l.clip_text = true          # or the height it had before it knew its width stays with it
		n.add_child(l)
		l.position = box.position
		l.size = box.size
		twins[l] = item["text"]
	var reported := {}
	for v in guard_script.audit(audit_root, screen_rect):
		if String(v["kind"]) == "overlap" and twins.has(v["other_node"]) and (v["other_node"] as Node).get_parent() == v["node"]:
			reported[v["other_node"]] = true
	var missed := []
	for l in twins:
		if not reported.has(l):
			missed.append(twins[l])
		(l as Node).free()
	return {"seen": reported.size(), "missed": missed}


# ---------------- the guard on planted texts ----------------

func _planted(at: Vector2, text := "Planted", deg := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Ui.font("body"))
	l.add_theme_font_size_override("font_size", 30)
	l.position = at
	l.size = Vector2(200, 40)
	l.rotation_degrees = deg
	return l


func _surface(rect: Rect2, alpha := 1.0) -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0.1, 0.1, 0.1, alpha)
	c.position = rect.position
	c.size = rect.size
	return c


func _plant(name: String, want: Array, nodes: Array) -> void:
	var box := Control.new()
	box.size = Vector2(720, 1280)
	root.add_child(box)
	for n in nodes:
		box.add_child(n)
	var kinds := []
	for v in guard_script.audit(box, Rect2(0, 0, 720, 1280)):
		kinds.append(String(v["kind"]))
	box.free()
	print("guard %s: %s" % [name, kinds])
	if kinds != want:
		violations += 1
		print("VIOLATION guard: %s gave %s, expected %s" % [name, kinds, want])


func _check_guard() -> void:
	var a := Vector2(100, 300)
	var over := Rect2(90, 290, 240, 70)            # all of the first text
	_plant("two texts on each other", ["overlap"], [_planted(a), _planted(a + Vector2(20, 6), "Second")])
	_plant("a hair of one on the other", ["overlap"], [_planted(a), _planted(a + Vector2(0, 22), "Second")])
	_plant("only the empty room of their lines meets", [], [_planted(a), _planted(a + Vector2(0, 30), "Second")])
	_plant("turned, one on the other", ["overlap"], [_planted(a, "Planted", 12.0), _planted(a + Vector2(60, 16), "Second", 12.0)])
	_plant("turned, side by side", [], [_planted(a, "Planted", 30.0), _planted(a + Vector2(0, 45), "Second", 30.0)])
	_plant("a text on an opaque card over the first", [], [_planted(a), _surface(over), _planted(a + Vector2(20, 6), "Second")])
	_plant("the card is under both", ["overlap"], [_surface(over), _planted(a), _planted(a + Vector2(20, 6), "Second")])
	_plant("the card lets the first show through", ["overlap"], [_planted(a), _surface(over, 0.73), _planted(a + Vector2(20, 6), "Second")])
	var faded := _surface(over)
	faded.modulate.a = 0.0
	_plant("the card is faded out", ["overlap"], [_planted(a), faded, _planted(a + Vector2(20, 6), "Second")])
	var low := _surface(over)
	low.z_index = -1
	_plant("the card is behind by z index", ["overlap"], [_planted(a), low, _planted(a + Vector2(20, 6), "Second")])
	_plant("a card cuts a text", ["covered"], [_planted(a), _surface(Rect2(90, 318, 240, 90))])
	_plant("a ribbon cuts the tails of a text", ["covered"], [_planted(a, "Registro"), StoneUi.panel("sand", Vector2(90, 330), Vector2(240, 90))])
	_plant("a ribbon under its own text", [], [StoneUi.panel("sand", Vector2(90, 270), Vector2(240, 90)), _planted(a, "Registro")])
	_plant("a card beside a text", [], [_planted(a), _surface(Rect2(90, 345, 240, 90))])
	_plant("a modal over its veil cuts the background", [], [_planted(a), _surface(Rect2(0, 0, 720, 1280), 0.73), _surface(Rect2(90, 318, 240, 90))])
	var panel := Panel.new()
	panel.position = Vector2(100, 600)
	panel.size = Vector2(300, 80)
	panel.add_child(_planted(Vector2(2, 20)))
	_plant("letters on the edge of their panel", ["panel_tight"], [panel])
	var spill := Panel.new()
	spill.position = Vector2(100, 600)
	spill.size = Vector2(300, 80)
	spill.add_child(_planted(Vector2(250, 20)))
	_plant("a text out of its panel", ["panel_spill"], [spill])
	var short := _planted(a, "A text longer than its box")
	short.clip_text = true
	short.size = Vector2(120, 40)
	_plant("a text cut by its own box", ["overflow", "clipped"], [short])
	var window := Control.new()
	window.clip_contents = true
	window.position = a
	window.size = Vector2(120, 60)
	window.add_child(_planted(Vector2(70, 10)))
	_plant("a text cut by what holds it", ["clipped"], [window])
	_plant("a text out of the screen", ["off_screen"], [_planted(Vector2(680, 300))])


func _report(screen_name: String, ctx: Dictionary, v: Dictionary) -> void:
	violations += 1
	var text := String(v.get("text", "")).replace("\n", "\\n").replace("\t", " ")
	var rect: Rect2 = v.get("rect", Rect2())
	var box: Rect2 = v.get("box", Rect2())
	var extra := ""
	if v.has("other_path"):
		extra = " other=%s" % String(v["other_path"])
	print("VIOLATION screen=%s locale=%s text_size=%.2f height=%d path=%s kind=%s rect=(%.1f,%.1f %.1fx%.1f) box=(%.1f,%.1f %.1fx%.1f) text=\"%s\"%s" % [
		screen_name, String(ctx["locale"]), float(ctx["size"]), int(ctx["height"]),
		String(v.get("path", "")), String(v.get("kind", "")),
		rect.position.x, rect.position.y, rect.size.x, rect.size.y,
		box.position.x, box.position.y, box.size.x, box.size.y,
		text, extra])


## The texts at rest: every one of them, and what holds it, faded in and in its place. A flash or a veil without text keeps its
## own strength, or it would hide the screen from the guard.
func _force_visible(node: Node) -> void:
	var list: Array = [node]
	list.append_array(node.find_children("*", "", true, false))
	for n in list:
		if n is Control and (n as Control).offset_transform_enabled:
			(n as Control).offset_transform_position = Vector2.ZERO
			(n as Control).offset_transform_scale = Vector2.ONE
			(n as Control).offset_transform_rotation = 0.0
		if not (n is Label or n is Button or n is RichTextLabel):
			continue
		var up: Node = n
		while up != null:
			if up is CanvasItem:
				(up as CanvasItem).modulate.a = 1.0
			if up is Control:
				(up as Control).self_modulate.a = 1.0
			up = up.get_parent() if up != node else null


func _settle_game_pillars(game: Node) -> void:
	game.intro = 0.0
	for p in [game.left_pillar, game.right_pillar]:
		if p != null and is_instance_valid(p):
			(p as CanvasItem).modulate.a = 1.0
			(p as Control).position.x = 0.0 if p == game.left_pillar else 604.0
			(p as Control).mouse_filter = Control.MOUSE_FILTER_STOP


func _settle_banners(game: Node, before: int) -> void:
	var parent: Node = game.callouts
	for i in range(before, parent.get_child_count()):
		var n: Node = parent.get_child(i)
		if n is Control and not n.has_meta("callout"):
			(n as Control).position.x = 0.0


func _settle_results(game: Node) -> void:
	if game.results == null or not is_instance_valid(game.results):
		return
	game.results.get_child(0).finish()


func _free_new_children(parent: Node, before: int) -> void:
	for i in range(parent.get_child_count() - 1, before - 1, -1):
		parent.get_child(i).queue_free()
