extends SceneTree
## Headless text layout audit over every screen, modal, pause submenu, banner and result screen.
## godot --headless --path . -s tests/test_text_layout.gd -- --fresh
## Optional: --shots DIR saves one PNG per screen (pt_BR, largest text size, 1280 high) when not headless.

const TIMEOUT_S := 240.0
const WIDTH := 720
const HEIGHTS := [1280, 1560]
const LOCALES := ["en", "pt_BR"]
const MENU_SCREENS := ["gods", "journey", "achievements", "altar", "settings", "credits"]
const BANNERS := [
	["game/banner_apep", "BANNER_APEP_ATTACK", "apep", false],
	["game/banner_mummy", "BANNER_RED_MUMMY_ATTACK", "mummy", false],
	["game/banner_phase", "BANNER_PHASE", "sand", true],
	["game/banner_revive", "REVIVE_HEART", "sand", false],
	["game/banner_filter", "TOAST_FILTER_UNLOCKED", "sand", false],
]

var violations := 0
var covered := {}
var shots_dir := ""
var headless := true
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
	var scales: Array = settings_script.TEXT_SCALES
	for loc in LOCALES:
		for si in scales.size():
			for h in HEIGHTS:
				settings.values["text_size"] = si   # in memory only, never saved
				shooting = not headless and shots_dir != "" and loc == "pt_BR" and si == scales.size() - 1 and h == 1280
				root.size = Vector2i(WIDTH, int(h))
				await _frames(2)
				locale.apply(loc)
				await _frames(1)
				var ctx := {"locale": loc, "size": float(scales[si]), "height": int(h)}
				await _run_menu(ctx)
				await _run_game(ctx)
				await _run_journey(ctx)
	guard_script.uninstall()
	for k in saved_values:
		settings.values[k] = saved_values[k]
	var names := PackedStringArray()
	for n in covered.keys():
		names.append(String(n))
	print("SCREENS: " + ", ".join(names))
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
	game._toggle_pause()
	await _frames(2)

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
	await _check("game/journey_win", game, ctx, Callable(), 1.2)
	game.score = half
	game._process(0.0)
	game._show_stage_lost()
	await _frames(2)
	await _check("game/journey_lose", game, ctx, Callable(), 1.2)
	game.queue_free()
	await _frames(2)


func _check(screen_name: String, audit_root: Node, ctx: Dictionary, settle: Callable = Callable(), capture_wait: float = 1.0) -> void:
	covered[screen_name] = true
	if shooting:
		await _wait(capture_wait)
		guard_script.flush(self)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png(shots_dir.path_join(screen_name.replace("/", "_") + ".png"))
	paused = true
	if settle.is_valid():
		settle.call()
	_force_visible(audit_root)
	guard_script.flush(self)
	var screen_rect := root.get_visible_rect()
	var list: Array[Dictionary] = guard_script.audit(audit_root, screen_rect)
	paused = false
	for v in list:
		_report(screen_name, ctx, v)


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


func _force_visible(node: Node) -> void:
	var list: Array = [node]
	list.append_array(node.find_children("*", "", true, false))
	for n in list:
		if n is CanvasItem:
			var ci := n as CanvasItem
			ci.modulate.a = 1.0
			if ci is Control:
				var c := ci as Control
				c.self_modulate.a = 1.0
				if c.offset_transform_enabled:
					c.offset_transform_position = Vector2.ZERO
					c.offset_transform_scale = Vector2.ONE
					c.offset_transform_rotation = 0.0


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
	var children: Array = game.results.get_children()
	if children.size() > 1 and children[1] is Panel:
		var big: Node = children[1]
		if big.get_child_count() > 1 and big.get_child(1) is Label:
			(big.get_child(1) as Label).text = StoneUi.group(int(game.score))


func _free_new_children(parent: Node, before: int) -> void:
	for i in range(parent.get_child_count() - 1, before - 1, -1):
		parent.get_child(i).queue_free()
