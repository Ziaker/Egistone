extends SceneTree
## Runs FROM an exported pack, in an empty folder, and proves that the game is whole in there: texts, sounds, fonts and their
## licences, every converted resource, the menu, one Endless run and one Journey stage. Not a test_*.gd: in the project folder it
## would prove nothing.
##   godot --headless --main-pack build/egistone.pck -s <absolute path>/tests/pack_smoke.gd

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
	create_timer(240.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	print("project folder: ", ProjectSettings.globalize_path("res://"), "   template: ", OS.has_feature("template"), "   working folder: ", DirAccess.get_files_at("."))
	check(not FileAccess.file_exists("res://project.godot") and FileAccess.file_exists("res://project.binary"), "running from a pack, not from the project folder")
	_test_intruders()
	_test_texts()
	_test_fonts()
	_test_resources()
	await _test_game()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_intruders() -> void:
	var bad: Array = []
	for d in ["res://docs", "res://tests", "res://tools", "res://captures", "res://prototypes/transicoes", "res://prototypes/linha-tempo", "res://prototypes/pilares-hud"]:
		if not ResourceLoader.list_directory(d).is_empty():
			bad.append(d)
	check(bad.is_empty(), "no docs, tests, tools or captures in the pack %s" % str(bad))


func _test_texts() -> void:
	var loc: Node = root.get_node("Locale")
	var keys: Array = loc.keys()
	check(keys.size() > 400, "%d texts read from the CSV" % keys.size())
	for l in ["en", "pt_BR"]:
		loc.apply(l)
		var bad: Array = keys.filter(func(k): return tr(k) == String(k) and String(k).contains("_"))
		check(bad.is_empty(), "%s: every key has its text %s" % [l, str(bad.slice(0, 5))])
		print("      %s: PAUSE_RESUME = %s" % [l, tr("PAUSE_RESUME")])


func _test_fonts() -> void:
	var kinds: Dictionary = load("res://scripts/ui.gd").FONT_PATHS
	var bad: Array = kinds.keys().filter(func(k): return not load(kinds[k]) is FontFile)
	check(bad.is_empty(), "%d font roles load %s" % [kinds.size(), str(bad)])
	var licences: Array = load("res://scripts/ui/credits.gd").FONT_LICENSES
	bad = licences.filter(func(f): return not FileAccess.get_file_as_string(f.file).contains("SIL OPEN FONT LICENSE"))
	check(bad.is_empty(), "%d font licences are readable in the pack %s" % [licences.size(), str(bad)])


## Loads everything the pack lists: a resource whose converted file stayed behind fails here.
func _test_resources() -> void:
	var files: Array = []
	_list("res://", files)
	var by := {}
	var bad: Array = []
	for f in files:
		var ext: String = f.get_extension()
		if ext in ["gd", "uid", "txt", "csv", "cfg"] or f == "res://main.tscn":
			continue
		by[ext] = int(by.get(ext, 0)) + 1
		var r: Resource = load(f)
		if r == null:
			bad.append(f)
	check(bad.is_empty(), "every resource of the pack loads %s %s" % [str(by), str(bad.slice(0, 5))])
	var facts: GDScript = load("res://scripts/transitions/facts.gd")
	facts.prefetch("memnon")
	var photo: ImageTexture = facts.photo("memnon")
	check(photo != null and photo.get_width() > 100 and photo.get_image().has_mipmaps() 		and ResourceLoader.load_threaded_get_status("res://assets/art/curiosidades/memnon.png") == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "a photograph of a loading screen comes out of the pack, and its request is let go")
	var entries: Array = load("res://scripts/transitions/facts_data.gd").ALL.filter(func(e): return e.photo != "")
	bad = entries.filter(func(e): return not (facts.photo_at(e.photo).get_width() > 100 and facts.photo_at(e.photo).get_image().has_mipmaps())).map(func(e): return e.id)
	check(entries.size() > 20 and bad.is_empty(), "the %d curiosities with a photograph show it %s" % [entries.size(), str(bad)])
	var wavs: Array = Array(ResourceLoader.list_directory("res://assets/audio/duat")).filter(func(n): return n.ends_with(".wav"))
	check(wavs.size() > 80, "%d Duat sounds listed" % wavs.size())


func _list(dir: String, out: Array) -> void:
	for n in ResourceLoader.list_directory(dir):
		if n.ends_with("/"):
			_list(dir.path_join(n.trim_suffix("/")), out)
		else:
			out.append(dir.path_join(n))


func _test_game() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	var menu = main.current
	check(menu != null and menu.get_script() == load("res://scripts/menu.gd"), "the menu opens")
	for s in ["gods", "journey", "achievements", "altar", "settings", "settings_sound", "credits", "curiosities"]:
		menu.open(s)
		await create_timer(0.5).timeout
	check(menu.screen != null, "eight menu screens open")
	menu.open("credits")
	await create_timer(0.5).timeout
	var words := "
".join(menu.screen.find_children("*", "Label", true, false).map(func(l): return l.text))
	check(["Falco peregrinus Tunstall", "KOGL", "11wolf.wav", "Data Clock", "CC BY 4.0", "commons.wikimedia.org"].all(func(w): return words.contains(w)), "the credits of the two voices are in the pack")
	check(main.transition_host.Warmup.files().size() > 35, "the loading screen finds the shaders to warm up")
	root.get_node("Save").tutorial_done = true      # a new save opens on the lesson, with fewer stones
	main.start_game("ra")
	await _play(main, "Endless run (Ra)")
	main.start_stage("ra_1", "ra")
	await _play(main, "Journey stage")


func _play(main: Node, label: String) -> void:
	# the loading screen stays for 8 s at least, and the count before the start comes after it
	var left := 45.0
	while main.transition_host.is_busy() and left > 0.0:
		await create_timer(0.25).timeout
		left -= 0.25
	await create_timer(0.3).timeout
	var g = main.current
	if g == null or not "board" in g or g.board == null:
		check(false, "%s starts" % label)
		return
	if g.intro_active:
		g.skip_intro()
	left = 12.0
	while not g.board.running and left > 0.0:
		await create_timer(0.25).timeout
		left -= 0.25
	await create_timer(1.0).timeout
	var filled := 0
	for row in g.board.grid:
		for b in row:
			filled += 1 if b != null else 0
	check(g.board.running and filled > 20, "%s starts: board running, %d stones" % [label, filled])
	var expected: Array = Array(ResourceLoader.list_directory("res://assets/audio/duat")).filter(func(n): return n.ends_with(".wav"))
	var mute: Array = expected.filter(func(n): return not g.sfx.get(n.get_basename()) is AudioStream)
	check(mute.is_empty() and g.sfx.size() >= expected.size(), "%s: %d sounds loaded %s" % [label, g.sfx.size(), str(mute.slice(0, 5))])
