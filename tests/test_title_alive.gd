extends SceneTree
## Rules of the living title (scripts/ui/title_alive.gd) that can be checked without looking.
## Godot_v4.7.2-stable_win64.exe --headless --path . -s res://tests/test_title_alive.gd -- --fresh
var ok := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func t(what: String, v: bool) -> void:
	if v:
		ok += 1
	else:
		bad += 1
		print("FAIL ", what)


func _god(menu, g: String) -> void:
	menu.selected = g
	menu._apply_god()
	menu._show(menu._build_title(), false)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _run() -> void:
	var st = root.get_node("Settings")
	st.values["reduce_motion"] = "off"
	st.values["gfx_quality"] = "high"
	st.apply_all()
	var plain = load("res://scripts/menu.gd").new()
	root.add_child(plain)
	await process_frame
	t("the game's title is alive for Ra", plain.alive.visible and not plain.bg.visible and plain.alive.god == "ra")
	var dress = func(): return plain.screen.get_children().filter(func(c): return c.get_script() == load("res://scripts/ui/title_ribbons.gd"))
	t("Ra's heat reaches every ribbon", dress.call().size() == 1 and plain._title_ribbons.all(func(b): return b.material == dress.call()[0]._cloth))
	plain.alive.start_heat()
	plain.alive._heat_age = 2.4
	await process_frame
	await process_frame
	t("the ribbons follow the sun's own wave", dress.call()[0]._haze.visible and float(dress.call()[0]._cloth.get_shader_parameter("pulse")) > 0.5)
	plain.alive._heat_age = 6.0
	await process_frame
	await process_frame
	t("no haze between two waves", not dress.call()[0]._haze.visible)
	plain.selected = "anubis"
	plain._apply_god()
	plain._show(plain._build_title(), false)
	await process_frame
	t("alive for Anubis too", plain.alive.visible and plain.alive.god == "anubis")
	var ribs: Array = plain._title_ribbons
	t("his ribbons keep their size and stay on the screen", ribs.all(func(b): return b.size.x in [547.0, 483.0] and b.position.x + b.size.x <= 720.0))
	t("they burn, under the footer", ribs.all(func(b): return b.material == dress.call()[0]._cloth) and dress.call()[0].get_index() < plain._title_foot.get_index())
	t("the lantern does not take the taps", dress.call()[0].mouse_filter == Control.MOUSE_FILTER_IGNORE and dress.call()[0].get_children().all(func(c): return c.mouse_filter == Control.MOUSE_FILTER_IGNORE))
	plain.selected = "set"
	plain._apply_god()
	plain._show(plain._build_title(), false)
	t("a god without a living title keeps the still painting", not plain.alive.visible and plain.bg.visible and dress.call().is_empty())
	plain.queue_free()
	await process_frame
	var scene = load("res://scripts/menu.gd").new()
	root.add_child(scene)
	await process_frame
	var al = scene.alive
	var am = al.ambience
	_god(scene, "ra")
	await _wait(1.0)

	# sound: SFX bus, volumes, mute
	var sfx := AudioServer.get_bus_index("SFX")
	var players: Array = am.get_children()
	t("players exist", players.size() >= 4)
	t("all on SFX", players.all(func(p): return p.bus == "SFX"))
	st.set_value("volume_sfx", 0.25)
	t("sfx volume applies", absf(db_to_linear(AudioServer.get_bus_volume_db(sfx)) - 0.25) < 0.01)
	st.set_value("mute", true)
	t("mute applies", AudioServer.is_bus_mute(0))
	st.set_value("mute", false)
	st.set_value("volume_sfx", 0.8)

	# god swap: crossfade, then the old set stops
	_god(scene, "anubis")
	var worst := 0.0      # the two gains always add up to 1 while they cross (every frame, whatever the frame rate)
	var both := false
	while am._sets.anubis.gain < 1.0:
		worst = maxf(worst, absf(am._sets.ra.gain + am._sets.anubis.gain - 1.0))
		both = both or (am._sets.ra.gain > 0.05 and am._sets.anubis.gain > 0.05)
		await process_frame
	t("crossfade overlaps", both and worst < 0.02)
	await _wait(0.1)
	t("old god silent", am._sets.ra.gain == 0.0 and am._sets.ra.loops.all(func(l): return not l.p.playing))
	t("new god full", is_equal_approx(am._sets.anubis.gain, 1.0))
	t("flame only for Anubis", bool(al._bm.get_shader_parameter("flame_on")))

	# leaving the title and coming back
	scene.open("achievements")
	await _wait(1.0)
	t("silent away from the title", am._sets.anubis.gain == 0.0 and am.get_children().all(func(p): return not p.playing))
	scene.back()
	await _wait(1.5)
	t("sound returns", am._sets.anubis.gain > 0.9)

	# gust: 12-20 s apart, 4-5 s long, breeze follows
	var gaps: Array = []
	for i in 400:
		al.start_gust()
		gaps.append(al._next_gust)
	t("gust interval 12-20 s", gaps.min() >= 12.0 and gaps.max() <= 20.0)
	var up := 0.0
	for i in 100:
		if al.envelope(i * 0.1) > 0.001:
			up += 0.1
	t("gust length 4-5 s (%.1f)" % up, up >= 4.0 and up <= 5.0)
	al._gust_age = 2.3
	await process_frame
	await process_frame
	t("sound follows the gust", al.gust > 0.9 and absf(am.gust - al.gust) < 0.001)

	# reduced motion: only the halo, no gusts, sound goes on
	st.set_value("reduce_motion", "on")
	await _wait(0.2)
	al._next_gust = 0.0
	await _wait(0.3)
	var off := ["clouds_on", "water_on", "rings_on", "heat_on", "flame_on"]
	t("reduced: all but the halo still", off.all(func(k): return not al._bm.get_shader_parameter(k)))
	t("reduced: no sand", not al._sand.visible)
	t("reduced: halo weaker", al._bm.get_shader_parameter("halo_amt") > 0.0 and al._bm.get_shader_parameter("halo_amt") < 1.0)
	t("reduced: no gust", al.gust == 0.0 and am.gust == 0.0)
	t("reduced: sound goes on", am._sets.anubis.loops.any(func(l): return l.p.playing))
	st.set_value("reduce_motion", "off")
	await _wait(0.2)
	t("motion returns", al._bm.get_shader_parameter("clouds_on") and al._sand.visible)

	# quality
	var grains := {}
	for q in ["high", "medium", "low"]:
		st.set_value("gfx_quality", q)
		await process_frame
		grains[q] = al._sand.multimesh.instance_count
	t("fewer grains %s" % grains, grains.high > grains.medium and grains.medium > grains.low)
	t("low: no cloud plates, rings, heat", not al._bm.get_shader_parameter("clouds_on") and not al._bm.get_shader_parameter("rings_on") and not al._bm.get_shader_parameter("heat_on") and al._bm.get_shader_parameter("far_tex") == null)

	# the game's own files are used as they are
	t("painting is the game's", al._bm.get_shader_parameter("art") == load("res://assets/ui/nilo/bg_title_anubis.jpg"))
	print("RESULT: %d ok, %d failures" % [ok, bad])
	quit(1 if bad else 0)
