extends SceneTree
## Background lab probe: stills and Movie Maker demo (not headless: needs a GPU).
## Stills:
##   godot --path . --resolution 720x1280 -s res://tests/probe_bg_lab.gd -- --out=captures/bg_lab --stills
## Movie:
##   godot --path . --write-movie captures/bg_lab_video/f.png --fixed-fps 30 -s res://tests/probe_bg_lab.gd -- --movie

const PHOTO_IDS := ["foto_1", "foto_2", "foto_3"]
const PRESET_IDS := ["coffee", "swirl", "melt", "dither", "crt"]
const ALL_BG_IDS := ["foto_1", "foto_2", "foto_3", "nilo_title", "nilo_journey", "nilo_game", "nilo_sky"]

var lab
var out_dir := "captures/bg_lab"
var mode := "stills"
var manifest := []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
		elif a == "--movie":
			mode = "movie"
		elif a == "--stills":
			mode = "stills"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var lab_script = load("res://prototypes/bg_lab/bg_lab.gd")
	if lab_script == null:
		print("probe_bg_lab: cannot load lab script")
		quit(1)
		return
	lab = lab_script.new()
	root.add_child(lab)
	_watchdog.call_deferred()
	_run.call_deferred()


func _watchdog() -> void:
	await create_timer(150.0, true, false, true).timeout
	print("TIMEOUT probe_bg_lab")
	quit(2)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _settle() -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	manifest.append({"name": name, "frame": Engine.get_frames_drawn()})
	print("shot ", name, " ", img.get_size(), " frame=", Engine.get_frames_drawn())


func _run() -> void:
	await _wait(1.2)
	if mode == "movie":
		await _run_movie()
	else:
		await _run_stills()
	print("probe_bg_lab done (", mode, ")")
	quit()


func _run_stills() -> void:
	lab.set_paused(true)
	# 1. lab UI with sliders + preset applied
	lab.set_controls_visible(true)
	lab.set_mock_hud(false)
	lab.set_bg("foto_2")
	lab.apply_preset("coffee")
	lab.set_time(1.3)
	lab.set_caption("")
	await _settle()
	await _shot("ui_lab")
	# 2. lab UI + mock HUD context
	lab.set_bg("foto_1")
	lab.apply_preset("limpo")
	lab.set_time(0.0)
	lab.set_mock_hud(true)
	await _settle()
	await _shot("ui_hud")
	lab.set_mock_hud(false)
	lab.set_controls_visible(false)
	lab.set_show_button(false)
	# 3. every background clean
	for b in ALL_BG_IDS:
		lab.set_bg(b)
		lab.apply_preset("limpo")
		lab.set_time(0.0)
		lab.set_caption("")
		await _settle()
		await _shot("bg_%s_limpo" % b)
	# 4. every preset on the 3 photos
	for p in PRESET_IDS:
		for b in PHOTO_IDS:
			lab.set_bg(b)
			lab.apply_preset(p)
			lab.set_time(2.2)
			await _settle()
			await _shot("preset_%s_%s" % [p, b])
	# 5. every preset on a Nilo painted background
	var nilo_ids := ["nilo_title", "nilo_journey", "nilo_game", "nilo_title", "nilo_game"]
	for i in PRESET_IDS.size():
		lab.set_bg(nilo_ids[i])
		lab.apply_preset(PRESET_IDS[i])
		lab.set_time(2.2)
		await _settle()
		await _shot("preset_%s_%s" % [PRESET_IDS[i], nilo_ids[i]])
	# 6. mock HUD over a filtered photo
	lab.set_bg("foto_2")
	lab.apply_preset("coffee")
	lab.set_time(1.6)
	lab.set_mock_hud(true)
	await _settle()
	await _shot("mock_hud_coffee_foto_2")
	var mf := FileAccess.open(out_dir.path_join("manifest.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify(manifest))
	mf.close()


func _run_movie() -> void:
	lab.set_paused(false)
	lab.set_mock_hud(false)
	lab.set_controls_visible(true)
	lab.set_caption("")
	# part A: lab UI visible - backgrounds swap clean, then presets apply
	for b in ["foto_1", "foto_2", "foto_3", "nilo_title", "nilo_journey", "nilo_game"]:
		lab.set_bg(b)
		lab.apply_preset("limpo")
		await _wait(0.7)
	var seq := [["coffee", "foto_1"], ["swirl", "foto_2"], ["melt", "foto_3"], ["dither", "foto_2"], ["crt", "foto_1"]]
	for pair in seq:
		lab.set_bg(pair[1])
		lab.apply_preset(pair[0])
		await _wait(1.7)
	# live slider drag (wave amplitude) on Coffee Break + Foto 2
	lab.set_bg("foto_2")
	lab.apply_preset("coffee")
	await _wait(0.5)
	var base_wave := float(lab.params.wave_x)
	for i in 36:
		var k := float(i) / 35.0
		var amp := base_wave + 0.05 * sin(k * PI)
		lab.set_slider("wave_x", amp)
		await _wait(1.0 / 30.0)
	lab.set_slider("wave_x", base_wave)
	await _wait(0.6)
	# part B: full screen (controls hidden), one full segment per preset
	lab.set_controls_visible(false)
	lab.set_show_button(false)
	var show := [
		["coffee", "foto_1", "Coffee Break — Foto 1"],
		["swirl", "foto_2", "Redemoinho — Foto 2"],
		["melt", "foto_3", "Derretendo — Foto 3"],
		["dither", "foto_2", "Dither Pixel — Foto 2"],
		["crt", "foto_1", "CRT — Foto 1"],
		["coffee", "nilo_title", "Coffee Break — Nilo (título)"],
		["dither", "nilo_game", "Dither Pixel — Nilo (partida)"],
	]
	for s in show:
		lab.set_bg(s[1])
		lab.apply_preset(s[0])
		lab.set_caption(s[2])
		await _wait(2.6)
	lab.set_caption("")
	await _wait(0.4)
