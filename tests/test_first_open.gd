extends SceneTree
## First opening: the aspect decision of wide windows (scripts/ui/screen_fit.gd) and the graphics question asked once per player
## (scripts/settings.gd gfx_asked; main.gd opens it through menu.gd ask_graphics).
## Run: godot --headless --path . -s res://tests/test_first_open.gd -- --fresh

const Fit = preload("res://scripts/ui/screen_fit.gd")
const GFX_FILE := "user://test_first_open_settings.cfg"

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_test_aspect()
	_test_gfx_asked()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_aspect() -> void:
	check(Fit.aspect(Vector2(450, 800)) == Window.CONTENT_SCALE_ASPECT_KEEP_WIDTH, "450x800 (9:16) keeps keep_width")
	check(Fit.aspect(Vector2(1080, 2400)) == Window.CONTENT_SCALE_ASPECT_KEEP_WIDTH, "1080x2400 (tall phone) keeps keep_width")
	check(Fit.aspect(Vector2(1536, 2048)) == Window.CONTENT_SCALE_ASPECT_KEEP, "1536x2048 (4:3 tablet) shows the whole screen centred")
	check(Fit.aspect(Vector2(2048, 1536)) == Window.CONTENT_SCALE_ASPECT_KEEP, "2048x1536 (4:3 tablet turned) shows the whole screen centred")


func _test_gfx_asked() -> void:
	var st: Node = root.get_node("Settings")
	var save: Node = root.get_node("Save")
	var was: String = st.path
	st.path = GFX_FILE
	save.remove_file(GFX_FILE)
	st.values = st.DEFAULTS.duplicate(true)
	st._load()
	check(not bool(st.get_value("gfx_asked")) and st.needs_graphics_question(), "no settings file: never asked, so the first opening asks")

	var cf := ConfigFile.new()
	cf.set_value("settings", "volume_music", 0.5)
	check(cf.save(GFX_FILE) == OK, "an old settings file without gfx_asked is written")
	st.values = st.DEFAULTS.duplicate(true)
	st._load()
	check(bool(st.get_value("gfx_asked")) and not st.needs_graphics_question(), "an old file without the key counts as already asked")

	st.set_value("gfx_asked", true)
	st.values = st.DEFAULTS.duplicate(true)
	st._load()
	check(bool(st.get_value("gfx_asked")) and not st.needs_graphics_question(), "after an answer the question does not come back")

	st.reset_to_defaults()
	st.values = st.DEFAULTS.duplicate(true)
	st._load()
	check(not bool(st.get_value("gfx_asked")) and st.needs_graphics_question(), "delete all data asks again at the next opening")

	save.remove_file(GFX_FILE)
	st.path = was
	st.values = st.DEFAULTS.duplicate(true)
