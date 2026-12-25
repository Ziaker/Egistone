extends SceneTree
## Integration checks for the elastic band buttons on the real screens (menu title, gods, altar, settings) and for the
## pause screen of a run, whose five rows are plain transparent buttons touched on the clock: wiring of the ribbon/slab
## family, real clicks still firing the native actions immediately, cancellation inside a ScrollContainer, disabled
## ribbons, and the pause opens, pages, waits and leaves without saving anything (run with --fresh).
##   godot --headless --path . -s res://tests/test_elastic_ui.gd -- --fresh

const Elastic = preload("res://scripts/ui/elastic_button.gd")

var passes := 0
var fails := 0
var play_signals: Array = []
var _elapsed := 0.0


func _process(d: float) -> bool:
	_elapsed += d
	if _elapsed > 50.0:
		print("TIMEOUT test_elastic_ui")
		quit(2)
		return true
	return false


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Waits on the clock of the game, the one the screens animate on: on a busy PC the engine gives a long frame less time than
## the wall clock saw, and a wait in real seconds ended before the rebound or the way out did.
func _wait(s: float) -> void:
	await create_timer(s).timeout


func _win(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _mouse_btn(canvas_pos: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = _win(canvas_pos)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(ev)


func _mouse_move(canvas_pos: Vector2, rel := Vector2.ZERO) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _win(canvas_pos)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.relative = rel
	Input.parse_input_event(ev)


func _local(b: Button, pos: Vector2) -> Vector2:
	return b.get_global_transform_with_canvas() * pos


func _elastic(root_node: Node, part := "") -> Array:
	var out: Array = []
	for b in root_node.find_children("*", "Button", true, false):
		if (b as Button).has_meta("elastic_button"):
			if part == "" or part in (b as Button).text:
				out.append(b)
	return out


func _press(b: Button, u := 0.5, v := 0.5) -> Vector2:
	var p := _local(b, Vector2(b.size.x * u, b.size.y * v))
	_mouse_btn(p, true)
	return p


func _release(b: Button, local: Vector2) -> void:
	_mouse_btn(_local(b, local), false)


func _click_wait(b: Button, u := 0.5, hold := 0.09) -> void:
	var p := _press(b, u)
	await _wait(hold)
	await _frames(1)
	_release(b, Vector2(b.size.x * u, b.size.y * 0.5))
	await _frames(2)


func _run() -> void:
	root.size = Vector2i(720, 1280)
	var st = root.get_node_or_null("Settings")
	var saved_reduce = st.values.get("reduce_motion", "auto") if st != null else null
	var saved_lang = st.values.get("language", "auto") if st != null else null
	if st != null:
		st.values["reduce_motion"] = "off"   # memory only, never saved
		st.values["language"] = "pt_BR"
	var loc = root.get_node_or_null("Locale")
	if loc != null:
		loc.apply("pt_BR")
	var save = root.get_node_or_null("Save")
	var saved_coins = save.coins if save != null else 0

	# ---------------- menu: title ----------------
	var menu = load("res://scripts/menu.gd").new()
	menu.play_pressed.connect(func(g, daily): play_signals.append([g, daily]))
	menu.continue_pressed.connect(func(d): play_signals.append(["continue", d]))
	root.add_child(menu)
	await _frames(4)
	await _wait(0.35)
	var title_all := _elastic(menu.screen)
	var curiosidades := _elastic(menu.screen, "Curiosidades")   # the small button under the logo (creator, 2026-12-22)
	check(title_all.size() == 4 and curiosidades.size() == 1, "title: the 3 ribbons (Jornada, Infinito, Desafio diario) and Curiosidades are wired (%d)" % title_all.size())
	var jornada := _elastic(menu.screen, "Jornada")
	var infinito := _elastic(menu.screen, "Infinito")
	var desafio := _elastic(menu.screen, "Desafio")
	check(jornada.size() == 1 and infinito.size() == 1 and desafio.size() == 1, "title: each ribbon found")
	var bj: Button = jornada[0]
	var bi: Button = infinito[0]
	var bd: Button = desafio[0]
	var ej = Elastic.of(bj)
	var ei = Elastic.of(bi)
	var ed = Elastic.of(bd)
	check(not ej._light and not ei._light and ed._light, "title: Jornada/Infinito dark palette (gold ink), Desafio light palette (teal ink)")
	check(ej.capture_ready() and ei.capture_ready() and ed.capture_ready(), "title: one-shot captures prewarmed (idle, overlay hidden)")
	check(not ej.overlay_visible() and not ej.is_processing(), "title: resting ribbons draw normally (no overlay, no processing)")
	check(bj.position.is_equal_approx(Vector2(86.5, 800.0)) and bj.size.is_equal_approx(Vector2(547, 103)), "title: Jornada keeps its layout rect (86.5, 800) 547x103")

	# real Jornada click: bends while held, action runs on release (not after the 720 ms rebound)
	var jp := _press(bj, 0.5)
	await _wait(0.12)
	check(ej.is_active() and ej.overlay_visible() and bj.position.is_equal_approx(Vector2(86.5, 800.0)), "title: Jornada bends while held, layout untouched")
	check(not menu.wipe.visible and (menu.stack.is_empty() or menu.stack.back() == "title"), "title: nothing fired while still holding")
	_release(bj, Vector2(bj.size.x * 0.5, bj.size.y * 0.5))
	await _frames(2)
	check(menu.wipe.visible or menu.stack.back() == "journey", "title: releasing Jornada starts the navigation at once (before the rebound ends)")
	check(ej.state_name() == "releasing" or not is_instance_valid(bj), "title: rebound is still running when the action fires")
	await _wait(0.85)
	check(menu.stack.back() == "journey", "title: Jornada opens the Journey screen (native pressed kept)")
	check(not is_instance_valid(bj) or not ej.is_active(), "title: screen swap cleaned the old ribbon safely")
	menu.stack = []
	menu._show(menu._build_title(), false)
	await _frames(4)
	await _wait(0.2)
	# fresh title instance
	infinito = _elastic(menu.screen, "Infinito")
	desafio = _elastic(menu.screen, "Desafio")
	bi = infinito[0]
	bd = desafio[0]
	ei = Elastic.of(bi)
	ed = Elastic.of(bd)

	# Infinito: click emits play_pressed immediately on release, rebound continues after
	play_signals.clear()
	await _click_wait(bi, 0.3, 0.12)
	check(play_signals.size() == 1 and play_signals[0] == ["ra", false], "title: Infinito click emits play_pressed(ra, endless) once")
	check(ei.state_name() == "releasing", "title: Infinito rebound still animating after the action fired")
	await _wait(0.8)
	check(ei.state_name() == "idle" and not ei.overlay_visible() and bi.self_modulate == Color.WHITE, "title: Infinito returns to idle, original look restored")

	# Desafio: drag out cancels, no daily run; real click emits daily run
	play_signals.clear()
	var dp := _press(bd, 0.8)
	await _wait(0.08)
	check(ed.state_name() in ["pressing", "holding"], "title: Desafio press starts")
	_mouse_move(_local(bd, Vector2(bd.size.x * 0.8, bd.size.y + 30.0)))
	await _frames(2)
	check(ed.state_name() == "cancelled", "title: dragging out of Desafio cancels (no daily run)")
	_release(bd, Vector2(bd.size.x * 0.8, bd.size.y + 30.0))
	await _frames(2)
	await _wait(0.25)
	check(ed.state_name() == "idle" and play_signals.is_empty(), "title: cancelled Desafio fires nothing")
	await _click_wait(bd, 0.8, 0.08)
	check(menu.stack == ["event"] and play_signals.is_empty(), "title: Desafio click opens the screen of the event")
	await _wait(0.8)

	# quit confirmation ribbons (Cancelar / Confirmar)
	menu._quit_confirm()
	await _frames(3)
	var qbox: Node = menu.get_node_or_null("QuitBox")
	check(qbox != null, "title: quit confirmation opens")
	var qbtns := _elastic(qbox)
	check(qbtns.size() == 2, "quit dialog: both ribbons (stay / quit) are wired (%d)" % qbtns.size())
	if qbtns.size() == 2:
		await _click_wait(qbtns[0], 0.5, 0.07)
		await _frames(2)
		check(menu.get_node_or_null("QuitBox") == null, "quit dialog: Stay ribbon cancels the dialog (native action immediate)")

	# ---------------- gods: "Jogar com Ra" ribbon ----------------
	menu.stack = ["gods"]
	menu._show(menu._build_gods(), false)
	await _frames(4)
	var gbtns := _elastic(menu.screen)
	check(gbtns.size() == 1, "gods screen: the main ribbon action is wired (%d)" % gbtns.size())
	if gbtns.size() == 1:
		play_signals.clear()
		await _click_wait(gbtns[0], 0.5, 0.09)
		check(play_signals.size() == 1, "gods screen: Jogar com Ra fires play_pressed immediately on release")
		await _wait(0.8)

	# ---------------- achievements: filter slabs wired ----------------
	menu.stack = ["achievements"]
	menu._show(menu._build_achievements(), false)
	await _frames(4)
	var abtns := _elastic(menu.screen)
	check(abtns.size() >= 5, "achievements screen: category filter slabs are wired (%d elastic buttons)" % abtns.size())

	# ---------------- altar: Girar o altar (enabled) + disabled state ----------------
	if save != null:
		save.coins = 500
	menu.stack = ["altar"]
	menu._show(menu._build_altar(), false)
	await _frames(4)
	var spin_list := _elastic(menu.screen, "Girar")
	check(spin_list.size() == 1, "altar screen: Girar o altar is wired")
	if spin_list.size() == 1:
		var spin: Button = spin_list[0]
		var es = Elastic.of(spin)
		check(es._light and es._kind == "gold", "altar: gold ribbon uses the light ink palette")
		var sp := _press(spin, 0.5)
		await _wait(0.1)
		check(es.is_active(), "altar: Girar o altar bends while held")
		# drag out: cancel, so the random spin is not triggered here
		_mouse_move(_local(spin, Vector2(spin.size.x * 0.5, spin.size.y + 30.0)))
		await _frames(2)
		check(es.state_name() == "cancelled", "altar: dragging out cancels the spin")
		_release(spin, Vector2(spin.size.x * 0.5, spin.size.y + 30.0))
		await _frames(2)
		await _wait(0.25)
		check(es.state_name() == "idle" and save.coins == 500, "altar: cancelled spin changes nothing")
	if save != null:
		save.coins = 0
	menu._show(menu._build_altar(), false)
	await _frames(4)
	spin_list = _elastic(menu.screen, "Girar")
	if spin_list.size() == 1 and (spin_list[0] as Button).disabled:
		var spin_d: Button = spin_list[0]
		var esd = Elastic.of(spin_d)
		check(esd.state_name() == "disabled", "altar: disabled spin reports disabled")
		_press(spin_d, 0.5)
		await _frames(2)
		check(not esd.is_active() and not esd.overlay_visible(), "altar: disabled spin does not react or deform")
		_release(spin_d, Vector2(spin_d.size.x * 0.5, spin_d.size.y * 0.5))
		await _frames(2)
	if save != null:
		save.coins = maxi(saved_coins, 500)

	# ---------------- settings: action slabs wired, toggles/options untouched; ScrollContainer cancel ----------------
	menu.stack = ["settings"]
	menu._show(menu._build_settings(), false)
	await _frames(5)
	var sbtns := _elastic(menu.screen)
	check(sbtns.size() >= 8, "settings screen: action slabs are wired (%d elastic buttons)" % sbtns.size())
	var toggle_found := 0
	var toggle_elastic := 0
	for b in menu.screen.find_children("*", "Button", true, false):
		if b is OptionButton:
			if (b as Button).has_meta("elastic_button"):
				toggle_elastic += 1
			continue
		if (b as Button).text == tr("SET_ON") or (b as Button).text == tr("SET_OFF"):
			toggle_found += 1
			if (b as Button).has_meta("elastic_button"):
				toggle_elastic += 1
	check(toggle_found > 0 and toggle_elastic == 0, "settings: ON/OFF toggles and option pickers stay out of the elastic system (%d toggles, %d wired)" % [toggle_found, toggle_elastic])
	var cancels := _elastic(menu.screen, tr("SET_BACKUP"))
	check(cancels.size() == 1, "settings: backup action slab is wired")
	if cancels.size() == 1:
		var cb: Button = cancels[0]
		var ec = Elastic.of(cb)
		# bring the slab into the scroll viewport first (it sits below the fold)
		var scx: Node = cb.get_parent()
		while scx != null and not (scx is ScrollContainer):
			scx = scx.get_parent()
		if scx != null:
			(scx as ScrollContainer).ensure_control_visible(cb)
			await _frames(3)
		var cp := _press(cb, 0.5)
		await _wait(0.08)
		check(ec.is_active(), "settings: action slab bends inside the ScrollContainer")
		check(ec._scroll != null, "settings: controller watches its ScrollContainer")
		if ec._scroll != null:
			ec._scroll.scroll_vertical = ec._scroll.scroll_vertical + 40
			await _frames(2)
			check(ec.state_name() == "cancelled", "settings: the ScrollContainer taking over cancels the pressure")
		_release(cb, Vector2(cb.size.x * 0.5, cb.size.y * 0.5))
		await _frames(2)
		await _wait(0.25)
		check(ec.state_name() == "idle" and cb.self_modulate == Color.WHITE, "settings: cancelled action slab restores (no backup triggered)")
	menu.stack = []

	# ---------------- pause screen of a real run ----------------
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(g)
	await _frames(3)
	var guard := 0.0
	while bool(g.intro_active) and guard < 5.0:
		await _frames(1)
		guard += 1.0 / 30.0
	check(not g.intro_active and g.board.running, "run: entrance finished and the board is live")
	var left := []
	g.back_to_menu.connect(func(): left.append(true))
	var played := []
	g.play_again.connect(func(a, b): played.append([a, b]))
	_mouse_btn(Vector2(687, 39), true)
	await _frames(2)
	_mouse_btn(Vector2(687, 39), false)
	await _frames(3)
	check(g.paused and g.pause_layer != null, "run: tapping the HUD pause opens the pause screen")
	var p = g.pause_layer
	var rows := {"resume": "PAUSE_RESUME", "restart": "PAUSE_RESTART", "powers": "PAUSE_POWERS", "settings": "PAUSE_SETTINGS", "quit": "PAUSE_QUIT"}
	var rows_ok: bool = p.buttons.size() == 5
	for id in rows:
		var b: Button = p.buttons.get(id)
		rows_ok = rows_ok and b != null and b.visible and b.text == tr(rows[id])
	check(rows_ok, "pause screen: the five rows are there, visible, with their texts")
	check(_elastic(p).is_empty() and p.buttons.values().all(func(b): return not (b as Button).has_meta("elastic_button")),
		"pause screen: none of the rows is an elastic ribbon")
	# Sair before the rows appear is not remembered
	var quit_btn: Button = p.buttons.quit
	_press(quit_btn)
	await _frames(1)
	_release(quit_btn, quit_btn.size * 0.5)
	await _frames(2)
	p.finish()
	await _wait(0.35)
	check(g.paused and g.pause_layer == p and not g.board.running and left.is_empty(), "pause: a tap on Sair before the rows appear does nothing")
	# Recomecar pressed and released outside does not count
	var again: Button = p.buttons.restart
	_press(again, 0.5)
	await _frames(1)
	_mouse_move(_local(again, Vector2(again.size.x * 0.5, again.size.y + 24.0)))
	await _frames(2)
	_release(again, Vector2(again.size.x * 0.5, again.size.y + 24.0))
	await _frames(2)
	await _wait(0.35)
	check(g.paused and g.pause_layer == p and not g.board.running and played.is_empty(), "pause: Recomecar pressed and released outside does not restart the run")
	# Poderes opens its page and Voltar closes it
	var powers: Button = p.buttons.powers
	_press(powers, 0.5)
	await _frames(1)
	_release(powers, powers.size * 0.5)
	await _frames(2)
	p.finish()
	var back_btn: Button = p.buttons.get("back")
	check(p.page == "powers" and back_btn != null and back_btn.visible and back_btn.text == tr("SET_BACK_TO_PAUSE"),
		"pause: tapping Poderes opens its page, with Voltar on it")
	_press(back_btn, 0.5)
	await _frames(1)
	_release(back_btn, back_btn.size * 0.5)
	await _frames(2)
	p.finish()
	check(p.page == "" and not back_btn.visible and g.paused and g.pause_layer == p and not g.board.running,
		"pause: Voltar closes the page, still paused")
	# Continuar gives the run back only when the way out ends, within 1.2 s
	var cont: Button = p.buttons.resume
	_press(cont, 0.5)
	await _frames(1)
	_release(cont, cont.size * 0.5)
	await _frames(2)
	await _wait(0.45)
	check(g.paused and g.pause_layer == p and p.leaving and not g.board.running, "pause: Continuar keeps the run until the way out ends")
	await _wait(0.55)
	check(not g.paused and g.pause_layer == null and g.board.running, "pause: Continuar gives the run back within 1.2 s")
	# Continuar before the rows appear is remembered
	_mouse_btn(Vector2(687, 39), true)
	await _frames(2)
	_mouse_btn(Vector2(687, 39), false)
	await _frames(2)
	check(g.paused and g.pause_layer != null, "pause (reopened): the HUD pause opens it again")
	var p2 = g.pause_layer
	var early: Button = p2.buttons.resume
	_press(early, 0.5)
	await _frames(1)
	_release(early, early.size * 0.5)
	await _frames(2)
	check(p2.t < p2.gate and not p2.leaving, "pause: the tap on Continuar came before the rows appear")
	p2.finish()
	await _frames(2)
	check(p2.leaving and g.paused and g.pause_layer == p2, "pause: a tap on Continuar before the rows appear is remembered")
	p2.finish()
	check(not g.paused and g.pause_layer == null and g.board.running, "pause: and it gives the run back when they appear")
	# Sair leaves to the menu once
	_mouse_btn(Vector2(687, 39), true)
	await _frames(2)
	_mouse_btn(Vector2(687, 39), false)
	await _frames(2)
	check(g.paused and g.pause_layer != null, "pause (reopened): ready for Sair")
	var p3 = g.pause_layer
	p3.finish()
	quit_btn = p3.buttons.quit
	_press(quit_btn, 0.5)
	await _frames(1)
	_release(quit_btn, quit_btn.size * 0.5)
	await _frames(2)
	p3.finish()
	check(left.size() == 1, "pause: Sair emits back_to_menu exactly once")
	await _wait(0.3)
	check(left.size() == 1, "pause: and it is not emitted again")
	g.queue_free()
	await _frames(3)
	menu.queue_free()
	await _frames(2)
	if st != null:
		if saved_reduce != null:
			st.values["reduce_motion"] = saved_reduce
		if saved_lang != null:
			st.values["language"] = saved_lang
	if save != null:
		save.coins = saved_coins
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _initialize() -> void:
	_run.call_deferred()
