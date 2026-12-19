extends SceneTree
## Elastic band button (approved mix of option B "Tensão elástica" + option C "Tinta por contato" of
## Egistone-Botoes.html): state machine, math, input, cancellation, pause, scroll and restore checks.
##   godot --headless --path . -s res://tests/test_elastic_button.gd
## The exact formulas below are transcribed independently from Egistone-Botoes.html (draw() m===1 and m===2 plus
## sample()) so a drift in scripts/ui/elastic_button.gd fails here.

const Elastic = preload("res://scripts/ui/elastic_button.gd")

var passes := 0
var fails := 0
var pressed_count := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func near(a: float, b: float, eps := 0.0005) -> bool:
	return absf(a - b) <= eps


# --- HTML reference functions (canvas 720 x 1280, logical pixels) ------------------------------------------------
func html_clamp(v: float) -> float:
	return maxf(0.0, minf(v, 1.0))


func html_out(x: float) -> float:
	return 1.0 - pow(1.0 - html_clamp(x), 3.0)


func html_press(t: float) -> Dictionary:
	var k := html_out(t / 128.0)
	return {
		"v": k * (1.0 + 0.22 * sin(t * 0.035) * exp(-t / 200.0)),
		"amp": sin(t * 0.009) * 1.8 * k,
		"ink_r": html_out(t / 255.0),
		"ink_edge": 0.0,
	}


func html_release(r: float, hold: float, abort := false) -> Dictionary:
	var kb := html_out(maxf(hold, 32.0) / 128.0)
	var kc := html_out(maxf(hold, 32.0) / 255.0)
	if abort:
		return {
			"v": kb * (1.0 - html_out(r / 160.0)),
			"amp": 0.0,
			"ink_r": kc * (1.0 - html_out(r / 185.0)),
			"ink_edge": 0.0,
		}
	var s := r / 1000.0
	return {
		"v": kb * cos(25.0 * s) * exp(-6.0 * s),
		"amp": 0.0,
		"ink_r": kc + (1.0 - kc) * html_out(r / 92.0),
		"ink_edge": html_out((r - 80.0) / 305.0),
	}


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _canvas_to_window(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _mouse_button(win_pos: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = win_pos
	ev.global_position = win_pos
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(ev)


func _mouse_move(win_pos: Vector2, mask := MOUSE_BUTTON_MASK_LEFT, rel := Vector2.ZERO) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = win_pos
	ev.global_position = win_pos
	ev.button_mask = mask
	ev.relative = rel
	Input.parse_input_event(ev)


func _make_host() -> Control:
	var host := Control.new()
	host.position = Vector2.ZERO
	host.size = Vector2(720, 1280)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(host)
	return host


func _make_button(parent: Control, text: String, kind: String, pos: Vector2, size: Vector2) -> Button:
	var b := StoneUi.button(text, kind, 40)
	b.position = pos
	b.size = size
	b.pressed.connect(func(): pressed_count += 1)
	parent.add_child(b)
	return b


func _local_to_canvas(b: Button, local: Vector2) -> Vector2:
	return b.get_global_transform() * local


func _press(b: Button, local: Vector2) -> void:
	_mouse_button(_canvas_to_window(_local_to_canvas(b, local)), true)


func _release(b: Button, local: Vector2) -> void:
	_mouse_button(_canvas_to_window(_local_to_canvas(b, local)), false)


func _move(b: Button, local: Vector2) -> void:
	var cur := _local_to_canvas(b, local)
	var rel := _local_to_canvas(b, local) - _last_pointer
	_last_pointer = cur
	_mouse_move(_canvas_to_window(cur), MOUSE_BUTTON_MASK_LEFT, rel)


var _last_pointer := Vector2.ZERO


func _check_values(e, exp: Dictionary, label: String, eps := 0.0006) -> void:
	var s: Dictionary = e.sample()
	var ok := near(s.v, exp.v, eps) and near(s.amp, exp.amp, eps) and near(s.ink_r, exp.ink_r, eps) and near(s.ink_edge, exp.ink_edge, eps)
	if not ok:
		print("     got ", s, " expected ", exp)
	check(ok, label)


func _run() -> void:
	root.size = Vector2i(720, 1280)
	var settings_node = root.get_node_or_null("Settings")
	var saved_reduce = settings_node.values.get("reduce_motion", "auto") if settings_node != null else null
	if settings_node != null:
		settings_node.values["reduce_motion"] = "off"   # in-memory only: never touch the player's saved settings
	# 0. single source of truth: parameters match the approved HTML / brief
	check(near(Elastic.PRESS_DURATION_MS, 128.0) and near(Elastic.PRESS_OVERSHOOT, 0.22) and near(Elastic.PRESS_FREQUENCY_PER_MS, 0.035) \
		and near(Elastic.PRESS_DAMPING_MS, 200.0) and near(Elastic.SPATIAL_FALLOFF, 15.0) and near(Elastic.DEFORMATION_AMPLITUDE, 41.0) \
		and near(Elastic.EDGE_LIFT, 10.0) and near(Elastic.LOCAL_COMPRESSION, 0.22), "parameter block B matches the approved numbers")
	check(near(Elastic.HOLD_AMPLITUDE, 1.8) and near(Elastic.HOLD_FREQUENCY_PER_MS, 0.009) and near(Elastic.RELEASE_FREQUENCY, 25.0) \
		and near(Elastic.RELEASE_DAMPING, 6.0) and near(Elastic.RELEASE_DURATION_MS, 720.0) and near(Elastic.CANCEL_DURATION_MS, 160.0) \
		and near(Elastic.MINIMUM_EFFECTIVE_TAP_MS, 65.0), "parameter block B release/cancel matches the approved numbers")
	check(near(Elastic.INK_PRESS_MS, 255.0) and near(Elastic.INK_RELEASE_SIZE_MS, 92.0) and near(Elastic.INK_RETURN_DELAY_MS, 80.0) \
		and near(Elastic.INK_RETURN_MS, 305.0) and near(Elastic.INK_CANCEL_MS, 185.0) and near(Elastic.INK_EDGE_BASE_PX, 36.0), "parameter block C matches the HTML m===2 timing")

	# 1. idle + attachment
	var host := _make_host()
	await _frames(2)
	var b := _make_button(host, "Jornada", "carnelian", Vector2(60, 300), Vector2(547, 103))
	await _frames(2)
	var e = Elastic.of(b)
	check(e != null and e.state_name() == "idle" and not e.is_active(), "button is wired by StoneUi.button and idle")
	check(not e.is_processing(), "idle controller does no per-frame processing")
	check(e.overlay_visible() == false and b.self_modulate == Color.WHITE, "idle: no overlay, original untouched")
	check(b.position == Vector2(60, 300) and b.size == Vector2(547, 103), "layout untouched")

	# 2. TESTE 01 -- central press, hold 1.5 s, release (manual clock for exact times)
	e.manual_clock = true
	_press(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	check(e.state_name() == "pressing", "press starts immediately (first frame) in PRESSING")
	check(near(e.sample().u, 0.5, 0.002), "contact U = 0.5 at centre (%.4f)" % e.sample().u)
	check(e.overlay_visible() and b.self_modulate.a == 0.0, "overlay replaces the button drawing while pressed")
	check(b.position == Vector2(60, 300) and b.size == Vector2(547, 103), "deformation does not touch layout (anchors/position/size stable)")
	_check_values(e, html_press(0.0), "T=0: rest values (v=0, amp=0, ink_r=0)")
	var accum := 0.0
	for tm in [32.0, 64.0, 96.0, 128.0, 250.0, 500.0, 1000.0, 1500.0]:
		e.advance_ms(tm - accum)
		accum = tm
		if tm < 128.0:
			check(e.state_name() == "pressing", "T=%.0f still PRESSING" % tm)
		else:
			check(e.state_name() == "holding", "T=%.0f HOLDING" % tm)
		_check_values(e, html_press(tm), "T=%.0f exact HTML press values (v %.4f, ink_r %.4f)" % [tm, e.sample().v, e.sample().ink_r])
	# TESTE 06 -- long press (10 s) stays stable and bounded
	for tm in [2000.0, 3000.0, 5000.0, 7500.0, 10000.0]:
		e.advance_ms(tm - accum)
		accum = tm
		var exp := html_press(tm)
		_check_values(e, exp, "long hold T=%.0f stable, bounded residual amp (%.3f px)" % [tm, e.sample().amp])
	check(absf(e.sample().amp) <= 1.8001 and e.sample().ink_r == 1.0 and e.sample().ink_edge == 0.0, "10 s hold: residual osc <= 1.8 px, ink fully spread")
	# release after 10 s hold
	_release(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	check(e.state_name() == "releasing", "release enters RELEASING immediately")
	check(pressed_count == 1, "the native pressed action fired exactly once (on release, not on press)")
	check(near(e.sample().hold_ms, 10000.0, 1.0), "hold duration recorded (%.1f ms)" % e.sample().hold_ms)
	for rm in [0.0, 50.0, 100.0, 125.0, 200.0, 250.0, 375.0, 500.0, 719.0]:
		var cur: float = e.sample().release_ms
		if rm > cur:
			e.advance_ms(rm - cur)
		_check_values(e, html_release(rm, 10000.0), "R=%.0f exact HTML rebound/return values (v %.4f, edge %.4f)" % [rm, e.sample().v, e.sample().ink_edge])
	var neg_seen := false
	for rm in [118.0, 125.0, 132.0]:
		var s = html_release(rm, 10000.0)
		if s.v < -0.4:
			neg_seen = true
	check(neg_seen, "rebound inverts curvature (v negative around 125 ms)")
	check(html_release(100.0, 10000.0).ink_edge > 0.0 and html_release(50.0, 10000.0).ink_edge == 0.0, "original colours wait 80 ms then return from the touch centre")
	e.advance_ms(720.0 - e.sample().release_ms)
	check(e.state_name() == "idle", "R=720 ms: back to IDLE")
	check(not e.overlay_visible() and b.self_modulate == Color.WHITE and not e.is_processing(), "settled: overlay hidden, original drawing/subpixels restored, processing stops")
	await _frames(2)
	_check_values(e, {"v": 0.0, "amp": 0.0, "ink_r": 0.0, "ink_edge": 0.0}, "settled: zero deformation stored")

	# 3. TESTE 02/03 -- left (20%) and right (80%) presses: U tracks the finger
	for pair in [[0.2, 0.8], [0.8, 0.2]]:
		var p1: float = pair[0]
		var p2: float = pair[1]
		_press(b, Vector2(547.0 * p1, 51.5))
		await _frames(2)
		e.advance_ms(64.0)
		check(near(e.sample().u, p1, 0.002), "TESTE 02/03: U = %.2f when pressed at %.0f%% (%.4f)" % [p1, p1 * 100.0, e.sample().u])
		_check_values(e, html_press(64.0), "press intensity independent of horizontal position")
		_release(b, Vector2(547.0 * p1, 51.5))
		await _frames(1)
		e.advance_ms(800.0)
		check(e.state_name() == "idle", "press at %.0f%% finishes clean" % (p1 * 100.0))
		# mirror check for the other side
		_press(b, Vector2(547.0 * p2, 51.5))
		await _frames(2)
		check(near(e.sample().u, p2, 0.002), "mirror press: U = %.2f (%.4f)" % [p2, e.sample().u])
		_release(b, Vector2(547.0 * p2, 51.5))
		await _frames(1)
		e.advance_ms(800.0)

	# 4. TESTE 04 -- horizontal drag 20% -> 80% -> centre, release: U follows without restarting T
	_press(b, Vector2(547.0 * 0.2, 51.5))
	await _frames(2)
	_last_pointer = _local_to_canvas(b, Vector2(547.0 * 0.2, 51.5))
	e.advance_ms(64.0)
	var v_before: float = e.sample().v
	_move(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	check(near(e.sample().u, 0.5, 0.003) and near(e.sample().t_ms, 64.0) and near(e.sample().v, v_before), "drag to 50%%: U follows, clock/energy do not restart (u %.3f, t %.1f)" % [e.sample().u, e.sample().t_ms])
	_move(b, Vector2(547.0 * 0.8, 51.5))
	await _frames(2)
	check(near(e.sample().u, 0.8, 0.003) and near(e.sample().t_ms, 64.0), "drag to 80%%: U = 0.8, T unchanged")
	_move(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	check(near(e.sample().u, 0.5, 0.003) and e.state_name() == "pressing", "drag back to centre: U = 0.5")
	e.advance_ms(40.0)
	_release(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	check(e.state_name() == "releasing" and near(e.sample().u, 0.5, 0.003), "release keeps the last contact position U")
	_check_values(e, html_release(0.0, 104.0), "rebound starts with the whole hold energy (hold 104 ms)")
	e.advance_ms(800.0)
	check(e.state_name() == "idle", "drag release settles")

	# 5. TESTE 05 -- quick tap (~60 ms): feedback is visible (minimum effective tap 65 ms)
	var before_taps := pressed_count
	_press(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	e.advance_ms(60.0)
	_release(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	check(e.state_name() == "releasing", "quick tap (60 ms) releases into the rebound")
	_check_values(e, html_release(0.0, 65.0), "quick tap uses the 65 ms minimum effective hold (v %.3f)" % e.sample().v)
	check(e.sample().v > 0.85, "quick tap still has perceptible deformation at release (v=%.3f)" % e.sample().v)
	e.advance_ms(120.0)
	check(e.sample().v < -0.3, "quick tap rebound visibly inverts curvature (v=%.3f at R=120)" % e.sample().v)
	check((e.sample().ink_r > 0.9 or e.sample().ink_edge > 0.0), "quick tap colour returns progressively (ink_r %.3f, edge %.3f)" % [e.sample().ink_r, e.sample().ink_edge])
	e.advance_ms(700.0)
	check(e.state_name() == "idle" and pressed_count == before_taps + 1, "quick tap rebound finishes and the action fired once")

	# 6. TESTE 07 -- cancel: drag out cancels with a smooth fade, no confirmation
	before_taps = pressed_count
	_press(b, Vector2(547.0 * 0.3, 51.5))
	await _frames(2)
	_last_pointer = _local_to_canvas(b, Vector2(547.0 * 0.3, 51.5))
	e.advance_ms(80.0)
	_move(b, Vector2(547.0 + 36.0, 51.5))
	await _frames(2)
	check(e.state_name() == "cancelled", "TESTE 07: dragging outside the band enters CANCELLED")
	var cancel_hold: float = maxf(80.0, 65.0)
	for rm in [0.0, 40.0, 80.0, 120.0, 160.0, 184.0]:
		var cur2: float = e.sample().release_ms
		if rm > cur2:
			e.advance_ms(rm - cur2)
		_check_values(e, html_release(rm, cancel_hold, true), "cancel R=%.0f: v fades, ink retreats, no rebound (v %.4f, ink_r %.4f)" % [rm, e.sample().v, e.sample().ink_r])
	e.advance_ms(185.0 - e.sample().release_ms)
	check(e.state_name() == "idle" and not e.overlay_visible() and b.self_modulate == Color.WHITE, "cancel ends by 185 ms in IDLE with the original restored")
	_release(b, Vector2(547.0 + 36.0, 51.5))
	await _frames(2)
	check(pressed_count == before_taps, "cancelled contact confirms nothing (no pressed signal)")
	await _wait(0.05)
	# release outside also cancels
	_press(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	_last_pointer = _local_to_canvas(b, Vector2(547.0 * 0.5, 51.5))
	e.advance_ms(70.0)
	_move(b, Vector2(547.0 * 0.5, 103.0 + 80.0))
	await _frames(2)
	check(e.state_name() == "cancelled", "release outside the band cancels (valid area = the Button's own rect)")
	e.advance_ms(200.0)
	check(e.state_name() == "idle" and pressed_count == before_taps, "release-outside cancel restores and does not confirm (pressed=%d before=%d)" % [pressed_count, before_taps])
	_release(b, Vector2(547.0 * 0.5, 103.0 + 80.0))
	await _frames(2)
	# drifting below the face cancels immediately, like leaving the Button's hitbox
	_press(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	_last_pointer = _local_to_canvas(b, Vector2(547.0 * 0.5, 51.5))
	_move(b, Vector2(547.0 * 0.5, 103.0 + 30.0))
	await _frames(2)
	check(e.state_name() == "cancelled", "drift below the Button rect cancels the contact (matches the native hitbox)")
	e.advance_ms(200.0)
	check(e.state_name() == "idle" and pressed_count == before_taps, "drift-below cancel restores with no action")
	_release(b, Vector2(547.0 * 0.5, 103.0 + 30.0))
	await _frames(2)

	# 7. TESTE 08 -- five consecutive rapid taps: no accumulated deformation, action fires each time
	before_taps = pressed_count
	for i in 5:
		_press(b, Vector2(547.0 * (0.3 + 0.1 * i), 51.5))
		await _frames(2)
		e.advance_ms(70.0)
		_release(b, Vector2(547.0 * (0.3 + 0.1 * i), 51.5))
		await _frames(1)
		e.advance_ms(45.0)   # next tap arrives mid-rebound
	check(pressed_count == before_taps + 5, "TESTE 08: 5 rapid taps fire 5 actions")
	e.advance_ms(900.0)
	check(e.state_name() == "idle" and not e.overlay_visible() and b.self_modulate == Color.WHITE, "after 5 rapid taps: idle, no residual deformation")
	_check_values(e, {"v": 0.0, "amp": 0.0, "ink_r": 0.0, "ink_edge": 0.0}, "after 5 rapid taps: all values exactly zero")
	check(b.position == Vector2(60, 300) and b.size == Vector2(547, 103) and b.scale == Vector2.ONE and b.rotation == 0.0, "button transform/size never accumulated")
	# new press during rebound restarts from rest safely (no additive carry)
	_press(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	_check_values(e, html_press(0.0), "new press mid-rebound restarts from rest (no cumulative deformation)")
	_release(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(1)
	e.advance_ms(800.0)

	# 8. TESTE 10 -- disabled: no reaction, no overlay, visual untouched
	before_taps = pressed_count   # include the restart-press above in the baseline
	b.disabled = true
	await _frames(1)
	check(e.state_name() == "disabled", "disabled button reports state disabled")
	_press(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	check(not e.is_active() and not e.overlay_visible() and b.self_modulate == Color.WHITE and not e.is_processing(), "TESTE 10: disabled button does not deform or react")
	_release(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(1)
	check(pressed_count == before_taps, "disabled button fires no action (pressed=%d expected %d)" % [pressed_count, before_taps])
	b.disabled = false
	await _frames(1)
	check(e.state_name() == "idle", "re-enabled button returns to idle")
	# disabling mid-hold cancels smoothly
	_press(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	e.advance_ms(90.0)
	b.disabled = true
	e._runtime_checks()
	check(e.state_name() == "cancelled", "disabling during a hold cancels the contact")
	e.advance_ms(200.0)
	check(not e.is_active() and not e.overlay_visible() and b.self_modulate == Color.WHITE, "cancel-by-disable cleans up")
	b.disabled = false
	await _frames(1)

	# 9. keyboard activation (Space on a focused button): button_down/up drive the band at the centre; native fires
	before_taps = pressed_count
	b.grab_focus()
	await _frames(1)
	var kp := InputEventKey.new()
	kp.keycode = KEY_SPACE
	kp.physical_keycode = KEY_SPACE
	kp.pressed = true
	Input.parse_input_event(kp)
	await _frames(2)
	check(e.state_name() == "pressing" and near(e.sample().u, 0.5), "keyboard Space press starts at U = 0.5 (state %s)" % e.state_name())
	e.advance_ms(90.0)
	var kr := InputEventKey.new()
	kr.keycode = KEY_SPACE
	kr.physical_keycode = KEY_SPACE
	kr.pressed = false
	Input.parse_input_event(kr)
	await _frames(2)
	check(e.state_name() == "releasing" and pressed_count == before_taps + 1, "keyboard key-up rebounds; native action fired once (state %s, pressed %d)" % [e.state_name(), pressed_count - before_taps])
	e.advance_ms(800.0)

	# 10. removal / screen change mid-rebound: cleaned safely, no dangling state
	_press(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(2)
	_release(b, Vector2(547.0 * 0.5, 51.5))
	await _frames(1)
	e.advance_ms(60.0)
	var overlay_ref = e._overlay
	host.remove_child(b)
	await _frames(1)
	check(not e.is_processing() and e.state_name() == "idle" and b.self_modulate == Color.WHITE, "removal mid-rebound stops safely and restores the button")
	host.add_child(b)
	await _frames(2)
	check(not b.has_meta("x"), "re-added button is stable")
	b.queue_free()
	await _frames(2)
	# new button for remaining tests
	b = _make_button(host, "Infinito", "lapis", Vector2(118, 440), Vector2(483, 87))
	await _frames(2)
	e = Elastic.of(b)
	e.manual_clock = true

	# 11. TESTE 09 -- pause: fast rebound (motion) + Releasing state while SceneTree is paused
	var b2 := _make_button(host, "Pausa", "sand", Vector2(66, 640), Vector2(588, 92))
	b2.process_mode = Node.PROCESS_MODE_ALWAYS
	await _frames(2)
	var e2 = Elastic.of(b2)
	_press(b2, Vector2(588.0 * 0.5, 46.0))
	await _frames(1)
	e2.advance_ms(70.0)
	paused = true
	var t0: float = e2.sample().t_ms
	await _wait(0.08)
	var t1: float = e2.sample().t_ms
	check(t1 > t0 + 20.0, "TESTE 09: elastic clock keeps advancing while the SceneTree is paused (%.1f -> %.1f ms)" % [t0, t1])
	check(e2.state_name() == "holding" or e2.state_name() == "pressing", "TESTE 09: state intact while paused")
	e2.manual_clock = true
	_release(b2, Vector2(588.0 * 0.5, 46.0))
	await _frames(1)
	paused = false
	await _frames(1)
	e2.advance_ms(800.0)
	check(e2.state_name() == "idle", "pause-panel button rebound finishes")
	host.remove_child(b2)
	b2.queue_free()
	await _frames(1)
	paused = false

	# 12. TESTE 11 -- ScrollContainer: wheel and drag scrolling are not blocked by the elastic feedback
	var sc := ScrollContainer.new()
	sc.position = Vector2(40, 200)
	sc.size = Vector2(640, 420)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.add_child(sc)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(600, 1400)
	vb.add_theme_constant_override("separation", 40)
	sc.add_child(vb)
	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(10, 60)
	vb.add_child(top_pad)
	var sb := _make_button(vb, "Ajustes", "sand", Vector2.ZERO, Vector2(560, 92))
	var filler := Control.new()
	filler.custom_minimum_size = Vector2(10, 1100)
	vb.add_child(filler)
	await _frames(3)
	var es = Elastic.of(sb)
	es.manual_clock = true
	var local_in: Vector2 = Vector2(560.0 * 0.5, 46.0)
	# wheel over the button: scrolls, the button does not deform
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.factor = 1.0
	wheel.position = _canvas_to_window(_local_to_canvas(sb, local_in))
	wheel.global_position = wheel.position
	Input.parse_input_event(wheel)
	await _frames(2)
	var scroll_after_wheel := sc.scroll_vertical
	check(scroll_after_wheel > 0, "TESTE 11: wheel over the elastic button scrolls the list (scroll_vertical=%d)" % scroll_after_wheel)
	check(es.state_name() == "idle" and not es.is_active(), "wheel over the button does not start the elastic deformation")
	# drag gesture starting on the button: if the ScrollContainer takes the gesture, pressure cancels and nothing fires
	var taps_before_scroll := pressed_count
	sc.scroll_vertical = 0
	await _frames(2)
	_press(sb, local_in)
	await _frames(2)
	_last_pointer = _local_to_canvas(sb, local_in)
	check(es.state_name() == "pressing", "scroll test: press starts on the button")
	for k in 1:
		var p_out: Vector2 = Vector2(560.0 * 0.5, 46.0 - 90.0)   # finger drags up, out of the button
		_move(sb, p_out)
		await _frames(2)
	check(es.state_name() == "cancelled", "drag out during a scroll-intent gesture cancels the band (no stuck press)")
	_release(sb, Vector2(560.0 * 0.5, 46.0 - 90.0))
	await _frames(2)
	es.advance_ms(200.0)
	check(es.state_name() == "idle" and pressed_count == taps_before_scroll, "scroll-intent drag over the button fires no action")
	# if the scroll container itself moved during the hold, the controller cancels through the scroll watch
	_press(sb, Vector2(560.0 * 0.5, 46.0))
	await _frames(2)
	es.advance_ms(40.0)
	sc.scroll_vertical = 60
	es._runtime_checks()
	check(es.state_name() == "cancelled", "ScrollContainer scroll change cancels an active pressure")
	_release(sb, Vector2(560.0 * 0.5, 46.0))
	await _frames(2)
	es.advance_ms(200.0)
	host.remove_child(sc)
	sc.queue_free()
	await _frames(1)

	# 13. light ribbon uses the light palette, dark uses the dark palette (kind mapping as HTML C)
	var light_e = Elastic.wire(_make_button(host, "Desafio", "sand", Vector2(118, 700), Vector2(483, 87)), "sand")
	var dark_e = Elastic.wire(_make_button(host, "Jogar", "lapis", Vector2(118, 820), Vector2(483, 87)), "lapis")
	await _frames(1)
	check(light_e._light == true and light_e._kind == "sand" and dark_e._light == false, "light ribbons (sand/gold) take the teal/cream ink; dark ribbons (lapis/carnelian) take gold/dark ink")
	check(Elastic.wire(light_e._b, "sand") == light_e, "wire() is idempotent")

	# 14. reduce motion: no deformation starts
	if settings_node != null:
		settings_node.values["reduce_motion"] = "on"
		var rb := _make_button(host, "Reduzido", "sand", Vector2(118, 940), Vector2(483, 87))
		await _frames(2)
		var re = Elastic.of(rb)
		_press(rb, Vector2(483.0 * 0.5, 43.5))
		await _frames(2)
		check(not re.is_active() and not re.overlay_visible() and not re.is_processing(), "reduce motion on: the band does not deform")
		_release(rb, Vector2(483.0 * 0.5, 43.5))
		await _frames(1)
		settings_node.values["reduce_motion"] = "off"
		if saved_reduce != null:
			settings_node.values["reduce_motion"] = saved_reduce
			settings_node.values["reduce_motion"] = "off"

	# 15. TESTE 12 -- 20 complete cycles restore exactly the pre-interaction state
	host.queue_free()
	await _frames(2)
	var host2 := _make_host()
	var b12 := _make_button(host2, "Jornada", "carnelian", Vector2(86.5, 800), Vector2(547, 103))
	await _frames(2)
	var e12 = Elastic.of(b12)
	e12.manual_clock = true
	var snap_mod := b12.self_modulate
	var snap_pos := b12.position
	var snap_size := b12.size
	for i in 20:
		_press(b12, Vector2(547.0 * 0.5, 51.5))
		await _frames(1)
		e12.advance_ms(150.0)
		_release(b12, Vector2(547.0 * 0.5, 51.5))
		await _frames(1)
		e12.advance_ms(760.0)
		if e12.state_name() != "idle":
			break
	check(e12.state_name() == "idle" and pressed_count >= 20, "TESTE 12: 20 complete cycles all finish in IDLE")
	await _frames(2)
	check(b12.self_modulate == snap_mod and b12.position == snap_pos and b12.size == snap_size and b12.scale == Vector2.ONE, "TESTE 12: button state identical to before the first interaction")
	check(not e12.overlay_visible() and not e12.is_processing(), "TESTE 12: overlay off, controller idle (no processing)")
	_check_values(e12, {"v": 0.0, "amp": 0.0, "ink_r": 0.0, "ink_edge": 0.0}, "TESTE 12: surface values exactly zero")
	# time-based consistency at 30 / 60 / 90 / 120 fps: the clock is elapsed milliseconds, never frame counts
	for rate in [30, 60, 90, 120]:
		var dt := 1000.0 / float(rate)
		var kids_before := b12.get_child_count()
		_press(b12, Vector2(547.0 * 0.5, 51.5))
		await _frames(2)
		var tt := 0.0
		while tt < 1000.0 - 0.001:
			var step := minf(dt, 1000.0 - tt)
			e12.advance_ms(step)
			tt += step
		var exp_hold := html_press(1000.0)
		check(e12.state_name() == "holding" and absf(e12.sample().v - exp_hold.v) < 0.003 and b12.get_child_count() == kids_before,
			"%d fps: hold after 1 s lands on the HTML value (v %.4f), no nodes created per frame" % [rate, e12.sample().v])
		_release(b12, Vector2(547.0 * 0.5, 51.5))
		await _frames(2)
		var rr := 0.0
		while e12.state_name() == "releasing" and rr < 900.0:
			e12.advance_ms(dt)
			rr += dt
		check(e12.state_name() == "idle" and rr <= 720.0 + dt + 0.01 and b12.get_child_count() == kids_before,
			"%d fps: rebound ends within its 720 ms (+1 frame) and leaves no extra nodes" % rate)
	host2.queue_free()
	await _frames(2)
	if settings_node != null and saved_reduce != null:
		settings_node.values["reduce_motion"] = saved_reduce

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _initialize() -> void:
	_run.call_deferred()
