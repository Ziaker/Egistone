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
	await process_frame
	t("Set's title is alive with his own painting", plain.alive.visible and not plain.bg.visible and plain.alive.god == "set")
	var set_ribs: Array = plain._title_ribbons
	t("Set's ribbons are 438 or 386 wide, at x 0 or 25, inside the screen", set_ribs.all(func(b): return b.size.x in [438.0, 386.0] and b.position.x in [0.0, 25.0] and (b.size.x == 438.0) == (b.position.x == 0.0) and b.position.x >= 0.0 and b.position.x + b.size.x <= 720.0))
	var set_nodes: Array = dress.call()
	t("one Set drum node, under the footer, ignoring the mouse",
		set_nodes.size() == 1 and set_nodes[0].get_index() < plain._title_foot.get_index()
		and set_nodes[0].mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var set_mats := set_ribs.map(func(b): return b.material)
	var own_mat := set_mats.all(func(m): return m is ShaderMaterial and m.shader.resource_path == "res://scripts/fx/title_drum.gdshader")
	for i in set_mats.size():
		for j in range(i + 1, set_mats.size()):
			if set_mats[i] == set_mats[j]:
				own_mat = false
	t("every Set ribbon has its own drum material", set_ribs.size() > 0 and own_mat)
	var dt := 0.05
	var started: int = plain.alive.beats
	plain.alive.start_beat()
	var blows := 0
	var blow_young := true
	var max_lift := 0.0
	var min_lift := 0.0
	var set_am = plain.alive.ambience
	set_am._sets["set"].gain = 1.0
	var gain_before: float = float(set_am._sets["set"].gain)
	var gust_before: float = set_am.gust
	var reduced_before: bool = set_am.reduced
	var set_loops: Array = set_am._sets["set"].loops
	t("Set has two ambience loops on the SFX bus, looping, with his own streams",
		set_am._sets["set"].loops.size() == 2
		and set_loops.all(func(l): return l.p.bus == "SFX" and l.p.playing and l.p.stream.resource_path in ["res://assets/audio/title/set_uivo.ogg", "res://assets/audio/title/set_tempestade.ogg"] and (l.p.stream as AudioStreamOggVorbis).loop)
		and set_loops.size() == 2 and set_loops[0].p.stream.resource_path == "res://assets/audio/title/set_uivo.ogg" and set_loops[1].p.stream.resource_path == "res://assets/audio/title/set_tempestade.ogg")
	set_am.gust = 0.0
	set_am._process(dt)
	var storm_calm_db: float = (set_loops[1].p as AudioStreamPlayer).volume_db
	var storm_calm_playing: bool = (set_loops[1].p as AudioStreamPlayer).playing
	set_am.gust = 1.0
	set_am._process(dt)
	var calm_wind_db: float = (set_loops[0].p as AudioStreamPlayer).volume_db
	var storm_wind_db: float = (set_loops[1].p as AudioStreamPlayer).volume_db
	t("Set's storm is silent when calm and louder than the desert's howl when it blows",
		storm_calm_playing and storm_calm_db <= -79.0 and storm_wind_db > calm_wind_db)
	set_am.set_reduced(true)
	set_am.set_gust(1.0)
	set_am._process(dt)
	t("reduced motion: Set's howl goes on and the storm stays silent",
		set_am.gust == 0.0
		and (set_loops[0].p as AudioStreamPlayer).playing and (set_loops[0].p as AudioStreamPlayer).volume_db > -79.0
		and (set_loops[1].p as AudioStreamPlayer).volume_db <= -79.0)
	set_am.set_reduced(reduced_before)
	set_am.set_gust(gust_before)
	set_am._sets["set"].gain = gain_before
	var started_strikes: int = set_am.strikes
	var blows_heard := 0
	var first_voice: AudioStreamPlayer = null
	var second_voice: AudioStreamPlayer = null
	var first_still := false
	set_am._sets["set"].turn = 0
	for i in 40:
		plain.alive._process(dt)
		max_lift = maxf(max_lift, plain.alive.lift)
		min_lift = minf(min_lift, plain.alive.lift)
		if plain.alive.beats > started + blows:
			blows = plain.alive.beats - started
			blow_young = blow_young and plain.alive.beat_age.x <= dt + 0.001
		if set_am.strikes > started_strikes + blows_heard:
			blows_heard = set_am.strikes - started_strikes
			var pool: Array = set_am._sets["set"].voices
			if blows_heard == 1:
				first_voice = pool[0]
			elif blows_heard == 2:
				second_voice = pool[1]
				first_still = first_voice != null and first_voice.playing
	t("Set's drum beats twice in one phrase", blows == 2 and plain.alive.beats - started == 2 and blow_young)
	var set_voices: Array = set_am._sets["set"].voices
	t("Set's drum plays one strike for each blow", set_am.strikes - started_strikes == 2 and blows_heard == 2)
	t("Set's drum has two voices on the SFX bus with the drum stream",
		set_voices.size() == 2 and set_voices[0] != set_voices[1]
		and set_voices.all(func(v): return v.bus == "SFX" and v.stream == load("res://assets/audio/set/tambor_batida.wav")))
	t("the second blow does not cut the first", first_still and first_voice != null and second_voice != null and first_voice != second_voice)
	t("Set's drum plays at the blows' strength", first_voice != null and second_voice != null
		and is_equal_approx(first_voice.volume_db, linear_to_db(0.72))
		and is_equal_approx(second_voice.volume_db, 0.0))
	t("Set's hand rises and comes down at the end", max_lift > 0.5 and plain.alive.lift == 0.0)
	t("Set's hand sinks into the skin and springs back", min_lift < 0.0 and min_lift >= -0.2)
	dress.call()[0]._process(0.0)
	t("Set's ribbons receive the drum's beat_age", set_ribs.all(func(b): return b.material.get_shader_parameter("beat_age") == plain.alive.beat_age))
	# Set's sandstorm on the ribbons (scripts/ui/title_ribbons.gd): they wave, the sand heaps up and runs off
	var set_drum = dress.call()[0]
	var run_off: Vector2 = set_drum.get_script().RUN_OFF
	plain.alive.start_gust()
	plain.alive._next_gust = 100.0
	plain.alive._next_phrase = 100.0
	set_drum._sparks.clear()
	set_drum._dues.clear()
	for i in 74:
		plain.alive._process(dt)
		set_drum._process(dt)
	t("Set's storm: every ribbon gets the storm's clocks and waves",
		absf(plain.alive.gust_age() - 3.7) < 0.05 and set_ribs.all(func(b): return b.material.get_shader_parameter("gust_age") == plain.alive.gust_age() and b.material.get_shader_parameter("travel") == plain.alive.travel() and b.material.get_shader_parameter("t") == plain.alive.clock() and bool(b.material.get_shader_parameter("wind_on"))))
	t("Set's storm: no sand runs off before %.1f s" % float(run_off.x), set_drum._sparks.is_empty())
	for i in 34:
		plain.alive._process(dt)
		set_drum._process(dt)
	t("Set's storm: sand runs off between %.1f s and %.1f s" % [float(run_off.x), float(run_off.y)], absf(plain.alive.gust_age() - 5.4) < 0.05 and not set_drum._sparks.is_empty())
	for i in 40:
		plain.alive._process(dt)
		set_drum._process(dt)
	t("Set's storm: the sand is gone about 2 s later", absf(plain.alive.gust_age() - 7.4) < 0.05 and set_drum._sparks.is_empty())
	t("Set's storm: each ribbon's quad has room over the cloth", set_ribs.all(func(b): return b.get_theme_stylebox("normal").region_rect.position.y == -24.0 and b.size.x in [438.0, 386.0]))
	st.set_value("reduce_motion", "on")
	set_drum._grain(Vector2(10.0, 10.0), Vector2.ZERO)
	for i in 3:
		plain.alive._process(dt)
		set_drum._process(dt)
	t("Set's storm: reduced motion stops the wave, the grains and the sand",
		set_ribs.all(func(b): return not bool(b.material.get_shader_parameter("wind_on")))
		and set_drum._sparks.is_empty() and not set_drum._gale.visible)
	st.set_value("reduce_motion", "off")
	st.set_value("gfx_quality", "low")
	plain.alive._process(dt)
	set_drum._process(dt)
	t("Set's storm: low quality keeps the wave without the dust in front",
		set_ribs.all(func(b): return not bool(b.material.get_shader_parameter("storm_on")) and bool(b.material.get_shader_parameter("wind_on"))))
	st.set_value("gfx_quality", "high")
	var fresh: Button = load("res://scripts/ui/nilo.gd").ribbon("x")
	t("Set's ribbons do not leak their taller style", fresh.get_theme_stylebox("normal").region_rect.size == Vector2.ZERO)
	fresh.free()
	st.set_value("reduce_motion", "on")
	await process_frame
	var still_beats: int = plain.alive.beats
	var still_strikes: int = plain.alive.ambience.strikes
	plain.alive.start_beat()
	for i in 40:
		plain.alive._process(dt)
	t("reduced motion: no beat, no lift and no strike", plain.alive.beats == still_beats and plain.alive.lift == 0.0 and plain.alive.ambience.strikes == still_strikes)
	st.set_value("reduce_motion", "off")
	st.set_value("gfx_quality", "high")
	await process_frame
	plain.selected = "ra"
	plain._apply_god()
	plain._show(plain._build_title(), false)
	await process_frame
	t("back to Ra: the shader title_bg.gdshader returns", plain.alive._bm.shader.resource_path == "res://scripts/fx/title_bg.gdshader")
	var ra_am = plain.alive.ambience
	var ra_strikes: int = ra_am.strikes
	ra_am.strike(1.0)
	t("a strike outside Set does nothing", ra_am.god == "ra" and ra_am.strikes == ra_strikes and ra_am._sets["ra"].voices.is_empty())
	plain.selected = "horus"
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
