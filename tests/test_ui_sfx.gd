extends SceneTree
## The nine spell/UI sounds (scripts/ui/ui_sfx.gd) wired into the 3D run. Run:
## godot --headless --path . -s res://tests/test_ui_sfx.gd -- --fresh

var fails := 0
var passes := 0
var game


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _count(k: String) -> int:
	return int(UiSfx.plays.get(k, 0))


func _sfx_clock_ms() -> float:
	var h = UiSfx._host
	if h == null:
		return 0.0
	return float(h.get("clock_ms"))


func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()


func _run() -> void:
	await _wait(0.6)
	game.demo_reset(5, 6)
	game.board.running = false
	await _wait(0.2)
	var sp = game.spells

	# --- all nine files load and use the SFX bus ---
	for k in UiSfx.FILES:
		check(UiSfx._stream(k) != null, "%s loads" % k)
	check(not FileAccess.file_exists("res://assets/audio/ui/Control-A-Repeat.wav"), "Control-A-Repeat preview is not shipped")

	# --- 1. full charge: once per transition ---
	sp.spells.sun_beam.charge = 90.0
	await process_frame
	await process_frame
	check(_count("charge") == 0, "no charge sound below 100%")
	sp.spells.sun_beam.charge = 100.0
	await _wait(0.1)
	check(_count("charge") == 1, "charge sound once at 100%")
	await _wait(0.3)
	sp.add_charge_from_clear({2: 3}, {}, "", true)   # more energy into an already full spell
	await _wait(0.2)
	check(_count("charge") == 1, "no retrigger when a full spell gets more energy")
	sp.spells.sun_beam.charge = 40.0
	await _wait(0.1)
	sp.spells.sun_beam.charge = 100.0
	await _wait(0.1)
	check(_count("charge") == 2, "charge sound again after dropping and refilling")

	# --- 3. cooldown complete: once, not confused with full charge ---
	var before_charge := _count("charge")
	sp.spells.line_cut.charge = 100.0
	await _wait(0.1)
	check(_count("charge") == before_charge + 1, "line_cut full charge counted separately")
	sp.begin_aim("line_cut")
	sp.fail_aim()
	await _wait(0.1)
	check(_count("charge") == before_charge + 1, "failing the aim (charge stays 100) is not a new full charge")
	check(_count("ready") == 0, "no ready sound while the cooldown runs")
	sp.spells.line_cut.cooldown = 0.2
	await _wait(0.5)
	check(_count("ready") == 1, "ready sound once when the cooldown ends")
	await _wait(0.4)
	check(_count("ready") == 1 and _count("charge") == before_charge + 1, "ready is not repeated and not a charge alert")

	# --- 4. chain finished (creator: >= 2; waits for the falcon call) ---
	var ce := _count("chain_end")
	game._on_chain_finished(1)
	check(_count("chain_end") == ce, "chain 1 is silent")
	game._on_chain_finished(2)
	check(_count("chain_end") == ce + 1, "chain 2 plays ChainEnd")
	game.god_voice_player.play()
	game._on_chain_finished(5)
	check(_count("chain_end") == ce + 1, "ChainEnd waits while the falcon call rings")
	check(game.god_voice_player.playing, "falcon call is not replaced")
	for i in 60:           # the call ends by the clock of the sound card, late on a busy PC
		await _wait(0.1)
		if _count("chain_end") > ce + 1:
			break
	check(_count("chain_end") == ce + 2, "ChainEnd plays once the falcon call has ended")
	await _wait(0.3)
	check(_count("chain_end") == ce + 2, "no duplicate ChainEnd")

	# --- 2. drawing gesture ---
	sp.spells.line_cut.cooldown = 0.0
	sp.spells.line_cut.charge = 100.0
	await _wait(0.1)
	game._begin_spell_aim("line_cut")
	sp.aim_time_left = 1000000.0
	check(sp.aiming_spell == "line_cut", "line_cut aim started")
	var st := _count("stroke")
	game._on_aim_input(_btn(Vector2(300, 600), true))
	check(not UiSfx.stroke_active(), "pressing without moving is silent")
	game._on_aim_input(_motion(Vector2(330, 600)))
	check(UiSfx.stroke_active() and _count("stroke") == st + 1, "movement starts the stroke sound")
	var pl: AudioStreamPlayer = UiSfx._stroke
	check(pl.playing, "stroke player is playing")
	var lo := 9.0
	var hi := 0.0
	var one_instance := false
	var held_still := false
	var resumed := false
	var released := false
	var valid := false
	for attempt in 12:
		if attempt > 0:
			UiSfx.stroke_stop(true)
			game._drop_aim()
			sp.spells.line_cut.cooldown = 0.0
			sp.spells.line_cut.charge = 100.0
			game._begin_spell_aim("line_cut")
			sp.aim_time_left = 1000000.0
			if sp.aiming_spell != "line_cut":
				continue
			game._on_aim_input(_btn(Vector2(300, 600), true))
			game._on_aim_input(_motion(Vector2(330, 600)))
		pl = UiSfx._stroke
		var base := _count("stroke")
		lo = 9.0
		hi = 0.0
		one_instance = false
		held_still = false
		resumed = false
		released = false
		var t0: float = _sfx_clock_ms()
		var prev_ms := t0
		var max_gap := 0.0
		var guard := 0
		while _sfx_clock_ms() - t0 < 720.0 and guard < 600:   # a finger moves in every frame, measured on the sound's own clock
			guard += 1
			await process_frame
			sp.aim_time_left = 1000000.0
			var now_ms := _sfx_clock_ms()
			max_gap = maxf(max_gap, now_ms - prev_ms)
			prev_ms = now_ms
			if max_gap >= UiSfx.STROKE_IDLE_MS:
				break
			game._on_aim_input(_motion(Vector2(330 + minf(now_ms - t0, 720.0) / 3.0, 600)))
			lo = minf(lo, pl.get_playback_position())
			hi = maxf(hi, pl.get_playback_position())
		if max_gap >= UiSfx.STROKE_IDLE_MS or sp.aiming_spell != "line_cut" or not game.aim_drawing:
			continue
		one_instance = _count("stroke") == base and pl.playing
		await _wait(0.4)
		if sp.aiming_spell != "line_cut" or not game.aim_drawing:
			continue
		held_still = pl.stream_paused or pl.volume_db < -40.0
		game._on_aim_input(_motion(Vector2(600, 620)))
		resumed = not pl.stream_paused and pl.playing
		if not held_still or not resumed:
			continue
		var last_mv := _sfx_clock_ms()
		var rec := 0
		while float(UiSfx._host.get("level")) < 0.9 and rec < 2000:
			rec += 1
			await process_frame
			sp.aim_time_left = 1000000.0
			if _sfx_clock_ms() - last_mv >= UiSfx.STROKE_IDLE_MS:
				break
		if _sfx_clock_ms() - last_mv >= UiSfx.STROKE_IDLE_MS or float(UiSfx._host.get("level")) < 0.9 or sp.aiming_spell != "line_cut" or not game.aim_drawing:
			continue
		game._on_aim_input(_btn(Vector2(600, 620), false))
		released = UiSfx.stroke_releasing()
		if not released:
			continue
		valid = true
		break
	check(valid and one_instance, "continued movement keeps one instance (no restarts)")
	check(valid and hi <= 0.5, "playback stays inside the looped body while moving (max %.3f s)" % hi)
	check(valid and held_still, "finger held still ducks the sound out")
	check(valid and resumed, "moving again resumes it")
	check(valid and released, "lifting the finger leaves the loop (tail rings out)")
	if valid:
		await _wait(1.0)
	else:
		UiSfx.stroke_stop(true)
		game._drop_aim()
		await _wait(0.1)
	check(valid and not pl.playing, "tail ends by itself")
	# interruption
	sp.aiming_spell = "line_cut"
	sp.aim_time_left = 1000000.0
	sp.ink_budget = 99.0
	sp.ink_used = 0.0
	sp.strokes_allowed = 9
	game.aim_strokes.clear()
	game._on_aim_input(_btn(Vector2(300, 700), true))
	game._on_aim_input(_motion(Vector2(340, 700)))
	game._on_aim_input(_motion(Vector2(380, 700)))
	check(pl.playing and UiSfx.stroke_active(), "second gesture sounds")
	game._end_aim_ui()   # failure / timeout / interruption path
	await _wait(0.2)
	check(not pl.playing and not UiSfx.stroke_active(), "interruption stops the sound")
	# safety net: gesture ends with no release (e.g. pause)
	sp.aiming_spell = "line_cut"
	sp.aim_time_left = 1000000.0
	game._on_aim_input(_btn(Vector2(300, 700), true))
	game._on_aim_input(_motion(Vector2(340, 700)))
	game.aim_drawing = false
	sp.aiming_spell = ""
	await _wait(0.3)
	check(not pl.playing, "safety net stops a gesture that lost its aim state")

	# --- 5. cards ---
	game.choosing_upgrade = false
	for n in [3, 2, 1]:
		var c0 := _count("cards")
		var t_start := 0.0
		var early_ok := false
		for attempt in 8:
			UiSfx._cards_token += 1
			c0 = _count("cards")
			t_start = _sfx_clock_ms()
			UiSfx.cards(n)
			var guard := 0
			while _sfx_clock_ms() - t_start < 300.0 and guard < 6000:
				guard += 1
				await process_frame
			if _count("cards") == c0 and _sfx_clock_ms() - t_start < (UiSfx.CARDS_FLIP_START - UiSfx.CARDS_FIRST_KNOCK) * 1000.0:
				early_ok = true
				break
			# the frame jumped past the first knock before 0.3 s could be sampled: cancel and repeat instead of passing silently
			UiSfx._cards_token += 1
		check(early_ok, "cards(%d): not yet at 0.3 s (knock 1 lands on the first flip at 0.5 s)" % n)
		var wait_guard := 0
		while _count("cards") == c0 and _sfx_clock_ms() - t_start < 1500.0 and wait_guard < 6000:
			wait_guard += 1
			await process_frame
		var cp: AudioStreamPlayer = UiSfx._players.get("cards") as AudioStreamPlayer
		check(_count("cards") == c0 + 1 and cp != null and cp.playing, "cards(%d): one WAV for the whole sequence" % n)
		var t_play: float = _sfx_clock_ms()
		wait_guard = 0
		while cp != null and cp.playing and _sfx_clock_ms() - t_play < 2000.0 and wait_guard < 6000:
			wait_guard += 1
			await process_frame
		check(cp != null and not cp.playing, "cards(%d): finished" % n)
		if n < 3 and cp != null:
			check(cp.get_playback_position() < 0.09 + 0.18 * n, "cards(%d): cut before the knock that has no card" % n)

	# --- 6/7. pause and resume ---
	var pa := _count("pause")
	var re := _count("resume")
	game._toggle_pause()
	check(game.paused and _count("pause") == pa + 1, "pause plays Pause-C")
	game.pause_layer.finish()   # the way in is over before a page opens from it
	var se := _count("settings")
	game.pause_layer.open_page("settings")
	check(_count("settings") == se + 1, "settings from pause: one sound")
	check(_count("resume") == re and _count("pause") == pa + 1, "submenu does not trigger pause/resume")
	game.pause_layer.finish()
	await _wait(1.8)   # the rows' entrance animation + scripted slider fill
	check(_count("control") == 0, "settings initialisation and slider fill are silent")
	var host = UiSfx._host
	check(host.process_mode == Node.PROCESS_MODE_ALWAYS and UiSfx._players["pause"].bus == "SFX", "UI sounds run while paused, on SFX")
	game._toggle_pause()
	check(not game.paused and _count("resume") == re + 1, "resume plays Resume-C immediately")
	pa = _count("pause")
	re = _count("resume")
	game._toggle_pause()
	check(game.paused and _count("pause") == pa + 1, "pause again plays Pause-C")
	var layer: Control = game.pause_layer
	layer.finish()
	layer.leave()
	check(_count("resume") == re + 1, "the way out plays Resume-C at once")
	layer.finish()
	check(not game.paused and _count("resume") == re + 1 and game.pause_layer == null, "and the end of the way out does not play it again")

	# --- 9. control rate limit ---
	var cc := _count("control")
	for i in 20:
		UiSfx.control()
	check(_count("control") == cc + 1, "20 knocks in one frame: one sound")
	cc = _count("control")
	for i in 5:
		await _wait(0.06)
		UiSfx.control()
	check(_count("control") == cc + 5, "paced steps (60 ms) all sound")

	# --- 8/9 in the main menu ---
	var m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	await _wait(0.5)
	var se2 := _count("settings")
	var cc2 := _count("control")
	m.open("settings")
	await _wait(1.6)
	check(_count("settings") == se2 + 1, "menu settings opening: one sound")
	check(_count("control") == cc2, "menu settings initialisation is silent")
	m._rebuild()
	await _wait(0.5)
	check(_count("settings") == se2 + 1, "a rebuild (language change) does not replay the opening sound")
	var sl: HSlider = _find(m.screen, "HSlider")
	var ob: OptionButton = _find(m.screen, "OptionButton")
	sl.value = 0.55
	check(_count("control") == cc2 + 1, "user slider step sounds")
	await _wait(0.08)
	sl.value = 0.6
	check(_count("control") == cc2 + 2, "next step sounds")
	ob.item_selected.emit(0)
	await _wait(0.08)
	check(_count("control") >= cc2 + 3 - 1, "option change sounds (rate limit may merge with the previous)")
	m.queue_free()

	# --- mute: SFX volume 0 / master mute silence every player (all on the SFX bus) ---
	var all_sfx := true
	for k in UiSfx._players:
		all_sfx = all_sfx and (UiSfx._players[k] as AudioStreamPlayer).bus == "SFX"
	for p in UiSfx._control:
		all_sfx = all_sfx and (p as AudioStreamPlayer).bus == "SFX"
	all_sfx = all_sfx and UiSfx._stroke.bus == "SFX"
	check(all_sfx, "every UI sound player is on the SFX bus")
	var settings = root.get_node("Settings")
	settings.set_value("volume_sfx", 0.0)
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")) <= -79.0, "volume_sfx = 0 drives the SFX bus to -80 dB")
	settings.set_value("volume_sfx", 0.8)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _btn(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e


func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null
