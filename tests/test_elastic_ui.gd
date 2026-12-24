extends SceneTree
## Integration checks for the elastic band buttons on the real screens (menu title, gods, altar, settings, pause):
## wiring of the ribbon/slab family, real clicks still firing the native actions immediately, cancellation inside a
## ScrollContainer, disabled ribbons and the 5 pause controls (without saving anything; run with --fresh).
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


## Waits on the clock of the game, the one the ribbons animate on: on a busy PC the engine gives a long frame less time than
## the wall clock saw, and a wait in real seconds ended before the rebound did.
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

	# ---------------- pause panel of a real run ----------------
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(g)
	await _frames(3)
	var guard := 0.0
	while bool(g.intro_active) and guard < 5.0:
		await _frames(1)
		guard += 1.0 / 30.0
	check(not g.intro_active and g.board.running, "run: entrance finished and the board is live")
	_mouse_btn(Vector2(687, 39), true)
	await _frames(2)
	_mouse_btn(Vector2(687, 39), false)
	await _frames(3)
	check(g.paused and g.pause_layer != null, "run: tapping the HUD pause opens the pause panel")
	await _wait(0.75)
	var pbtns := _elastic(g.pause_layer)
	check(pbtns.size() == 5, "pause panel: the 5 ribbons (Continuar, Recomecar, Poderes, Ajustes, Sair) are wired (%d)" % pbtns.size())
	var by_text := {}
	for b in pbtns:
		by_text[(b as Button).text] = b
	var cont: Button = by_text.get(tr("PAUSE_RESUME"))
	var powers: Button = by_text.get(tr("PAUSE_POWERS"))
	var settings_b: Button = by_text.get(tr("PAUSE_SETTINGS"))
	check(cont != null and powers != null and settings_b != null, "pause panel: found Continuar / Poderes / Ajustes")
	check(Elastic.of(cont)._light == false and Elastic.of(powers)._light == true and Elastic.of(settings_b)._light == true, "pause panel: dark ribbon = gold ink, light ribbons = teal ink")
	# Poderes opens its sub-screen on release, immediately
	await _click_wait(powers, 0.5, 0.09)
	check(Elastic.of(powers).state_name() == "releasing", "pause: Poderes rebound continues after the action fires")
	await _frames(3)
	var backs := _elastic(g.pause_layer, "Voltar")
	check(backs.size() == 1, "pause > Poderes: the Voltar para pausa ribbon opens at once and is wired")
	await _wait(0.1)
	if backs.size() == 1:
		var back_btn: Button = backs[0]
		await _click_wait(back_btn, 0.5, 0.08)
		await _frames(3)
		check(_elastic(g.pause_layer, "Voltar").is_empty(), "pause > Poderes: Voltar closes the sub-screen")
		check(g.paused and g.pause_layer != null, "pause: back on the pause panel, still paused")
	await _wait(0.8)
	# Continuar resumes immediately on release
	var cp2 := _press(cont, 0.5)
	await _wait(0.1)
	check(g.paused and not g.board.running and Elastic.of(cont).is_active(), "pause: holding Continuar keeps the run paused and the ribbon bent")
	_release(cont, Vector2(cont.size.x * 0.5, cont.size.y * 0.5))
	await _frames(3)
	check(not g.paused and g.pause_layer == null and g.board.running, "pause: releasing Continuar resumes the run at once (no 720 ms wait)")
	await _wait(0.85)
	# restart the pause panel and check Recomecar / Sair cancel + rest without triggering them
	_mouse_btn(Vector2(687, 39), true)
	await _frames(2)
	_mouse_btn(Vector2(687, 39), false)
	await _wait(0.8)
	if g.pause_layer != null:
		var pbtns2 := _elastic(g.pause_layer)
		var again: Button = null
		var quit_b: Button = null
		for b in pbtns2:
			if tr("PAUSE_RESTART") in (b as Button).text:
				again = b
			if tr("PAUSE_QUIT") in (b as Button).text:
				quit_b = b
		check(again != null and quit_b != null, "pause panel (reopened): Recomecar and Sair are wired")
		if again != null and quit_b != null:
			check(Elastic.of(again)._light == true and Elastic.of(quit_b)._light == false, "pause panel: Recomecar light, Sair dark")
			var rp := _press(again, 0.6)
			await _wait(0.08)
			var er = Elastic.of(again)
			_mouse_move(_local(again, Vector2(again.size.x * 0.6, again.size.y + 24.0)))
			await _frames(2)
			check(er.state_name() == "cancelled", "pause: dragging out of Recomecar cancels (run not restarted)")
			_release(again, Vector2(again.size.x * 0.6, again.size.y + 24.0))
			await _frames(2)
			await _wait(0.25)
			check(er.state_name() == "idle" and g.paused and is_instance_valid(g), "pause: Recomecar cancel keeps the same run paused")
			# Sair: real click leaves to the menu (signal back_to_menu) immediately
			var left := []
			g.back_to_menu.connect(func(): left.append(true))
			await _click_wait(quit_b, 0.5, 0.08)
			check(left.size() == 1, "pause: Sair para o menu emits back_to_menu on release at once")
			check(Elastic.of(quit_b).state_name() == "releasing", "pause: Sair rebound still running after the action fires")
			await _wait(0.2)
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
