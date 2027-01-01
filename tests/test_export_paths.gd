extends SceneTree
## Export safety: things that work in the editor but break in an exported game (APK / PCK), and what must not go out in it.
## Run: godot --headless --path . -s res://tests/test_export_paths.gd -- --fresh
## 1. locale/strings.csv is read at runtime by scripts/locale.gd, so its .import must use importer "keep"
##    (otherwise the export only carries .translation files and the game has no text).
## 2. No game script lists a res:// folder with DirAccess, reads a source image with Image.load_from_file or reads the
##    command line by itself (test switches must be off in an exported game: scripts/util/cli.gd).
##    Only what goes out counts: a file dropped by the exclude filter of the presets (a prototype) may do any of these.
## 3. export_presets.cfg: four presets, no password, no prototype script goes out, and every res:// path written in a game
##    script exists and stays in the pack.
## 4. Every shipped font has its OFL text beside it, in the pack and in the credits screen.
## The proof on a real pack is tests/pack_smoke.gd.

const PRESETS := ["Windows Desktop", "Android", "Web", "Android Play"]

var passes := 0
var fails := 0
var _drop: PackedStringArray
var Credits: GDScript   # loaded once the autoloads are there


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	Credits = load("res://scripts/ui/credits.gd")
	_test_locale_csv_kept()
	_test_no_editor_only_reads()
	_test_duat_sounds_listed()
	_test_photos()
	_test_presets()
	_test_paths_in_pack()
	_test_fonts()
	_test_ignored_folders()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_locale_csv_kept() -> void:
	var imp := FileAccess.get_file_as_string("res://locale/strings.csv.import")
	check(imp.contains("importer=\"keep\""), "locale/strings.csv.import uses importer \"keep\"")
	var f := FileAccess.open("res://locale/strings.csv", FileAccess.READ)
	check(f != null, "locale/strings.csv opens as a plain file")
	if f != null:
		var head := f.get_csv_line()
		check(head.size() >= 3 and "en" in head and "pt_BR" in head, "strings.csv header is keys,en,pt_BR %s" % str(head))


func _files(dir: String, exts: Array, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in exts:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), exts, out)


func _game_scripts() -> Array:
	var files: Array = []
	_files("res://scripts", ["gd"], files)
	_files("res://prototypes", ["gd"], files)
	return files.filter(_ships)


## False for what the exclude filter of the presets leaves out (the three carry the same one: _test_presets).
func _ships(path: String) -> bool:
	if _drop.is_empty():
		var p := _presets()
		_drop = String(p["Android"][0].get_value(p["Android"][1], "exclude_filter")).split(",", false)
	return not Array(_drop).any(func(x): return path.trim_prefix("res://").matchn(x))


func _test_no_editor_only_reads() -> void:
	var files := _game_scripts()
	check(files.size() > 40, "scanned %d game scripts" % files.size())
	var rules := {
		"no DirAccess listing of res://": "DirAccess\\.(get_files_at|get_directories_at|open)\\(\\s*(\"res://|dir_path)",
		"no source image read from the project folder": "Image\\.load_from_file\\(|globalize_path\\(\\s*(\"res://|DIR)",
		"the command line is only read by scripts/util/cli.gd": "OS\\.get_cmdline",
	}
	for label in rules:
		var re := RegEx.create_from_string(rules[label])
		var bad: Array = []
		for path in files:
			if path == "res://scripts/util/cli.gd":
				continue
			var lines := FileAccess.get_file_as_string(path).split("\n")
			for i in lines.size():
				if not lines[i].strip_edges().begins_with("#") and re.search(lines[i]) != null:
					bad.append("%s:%d" % [path, i + 1])
		check(bad.is_empty(), "%s %s" % [label, str(bad)])
	var cli := FileAccess.get_file_as_string("res://scripts/util/cli.gd")
	check(cli.count("if OS.has_feature(\"template\") else OS.get_cmdline") == 2, "both reads of cli.gd are empty in an exported game")
	check("--fresh" in load("res://scripts/util/cli.gd").user_args(), "and the switches still work in the editor binary")


func _test_duat_sounds_listed() -> void:
	var listed := ResourceLoader.list_directory("res://assets/audio/duat")
	var wavs: Array = Array(listed).filter(func(n): return String(n).ends_with(".wav"))
	check(wavs.size() > 50, "ResourceLoader lists the Duat sounds (%d .wav)" % wavs.size())
	var failed: Array = []
	for n in wavs:
		if not load("res://assets/audio/duat/" + String(n)) is AudioStream:
			failed.append(n)
	check(failed.is_empty(), "every listed Duat sound loads as AudioStream %s" % str(failed.slice(0, 4)))


## The photographs of the curiosities: the .png and .jpg themselves stay behind, only what the importer made of them goes out.
func _test_photos() -> void:
	var facts: GDScript = load("res://scripts/transitions/facts.gd")
	var entries: Array = load("res://scripts/transitions/facts_data.gd").ALL.filter(func(e): return e.photo != "")
	var bad: Array = []
	for e in entries:
		var im: Image = facts.photo_at(e.photo).get_image()
		if im.get_width() < 100 or not im.has_mipmaps():
			bad.append(e.id)
	check(entries.size() > 20 and bad.is_empty(), "%d photographs of the curiosities load as resources, with mipmaps %s" % [entries.size(), str(bad)])


func _presets() -> Dictionary:
	var cf := ConfigFile.new()
	var out := {}
	if cf.load("res://export_presets.cfg") == OK:
		for s in cf.get_sections():
			if not s.ends_with(".options"):
				out[cf.get_value(s, "name", "")] = [cf, s]
	return out


func _test_presets() -> void:
	var p := _presets()
	check(p.keys() == PRESETS, "presets %s" % str(p.keys()))
	if p.size() < PRESETS.size():
		return
	var cf: ConfigFile = p["Android"][0]
	var opt: String = p["Android"][1] + ".options"
	check(cf.get_value(opt, "package/unique_name") == "com.egistone.game" and cf.get_value(opt, "architectures/arm64-v8a") \
		and not cf.get_value(opt, "architectures/armeabi-v7a") and not cf.get_value(opt, "package/signed"), "Android: com.egistone.game, arm64 only, unsigned")
	check(cf.get_value(opt, "permissions/vibrate"), "Android: may vibrate (Settings > Vibration)")
	check(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == DisplayServer.SCREEN_PORTRAIT, "portrait")
	var raw := FileAccess.get_file_as_string("res://export_presets.cfg")
	var re := RegEx.create_from_string("(?m)^(keystore/|codesign/(password|identity)|script_encryption_key|encryption_key).*=\"[^\"]+\"")
	check(re.search(raw) == null, "no password, key or keystore in the presets")
	var same := true
	for n in PRESETS:
		for k in ["include_filter", "exclude_filter", "export_filter"]:
			same = same and p[n][0].get_value(p[n][1], k) == cf.get_value(p["Android"][1], k)
	check(same, "the four presets carry the same files")
	var protos: Array = []
	_files("res://prototypes", ["gd", "tscn"], protos)
	protos = protos.filter(_ships)
	check(protos.is_empty(), "no script or scene of a prototype goes out %s" % str(protos))


## Every "res://..." written in a script or shader of the game. A "%s" or a folder stands for all the files it can name: at least
## one must exist, and none of the filters may drop them all.
func _test_paths_in_pack() -> void:
	var all: Array = []
	for d in ["assets", "scripts", "prototypes", "data", "locale"]:
		_files("res://" + d, ["png", "jpg", "webp", "svg", "glb", "obj", "wav", "mp3", "ogg", "ttf", "txt", "csv", "json", "gd", "gdshader", "gdshaderinc", "tscn"], all)
	var kept := {}
	for f in all:
		kept[f] = _ships(f)
	var src := _game_scripts()
	_files("res://scripts", ["gdshader", "gdshaderinc"], src)
	_files("res://assets", ["gdshader", "gdshaderinc"], src)
	_files("res://prototypes/egistone", ["gdshader", "gdshaderinc"], src)
	src.append("res://main.tscn")
	var re := RegEx.create_from_string("\"(res://(assets|scripts|prototypes|data|locale)/[^\"]*)\"")
	var hole := RegEx.create_from_string("%[0-9]*[sd]")
	var seen := {}
	var missing: Array = []
	var dropped: Array = []
	for path in src:
		if not kept.get(path, true):
			continue
		for m in re.search_all(FileAccess.get_file_as_string(path)):
			var want: String = m.get_string(1)
			if seen.has(want):
				continue
			seen[want] = true
			var mask := hole.sub(want, "*", true)
			if mask.get_extension() == "" or mask.ends_with("/"):
				mask = mask.trim_suffix("/") + "*"
			var hits: Array = all.filter(func(f): return f.match(mask)) if mask.contains("*") else ([mask] if kept.has(mask) else [])
			if hits.is_empty():
				missing.append(want)
			elif not hits.any(func(f): return kept[f]):
				dropped.append(want)
	check(seen.size() > 150 and missing.is_empty(), "%d res:// paths written in the game exist %s" % [seen.size(), str(missing)])
	check(dropped.is_empty(), "and none of them is left out of the pack %s" % str(dropped))
	var out: Array = kept.keys().filter(func(f): return not kept[f])
	print("      left out by the filters: %d files" % out.size())


func _test_fonts() -> void:
	var fonts: Array = []
	_files("res://assets/fonts", ["ttf", "otf", "woff2"], fonts)
	var texts: Array = Credits.FONT_LICENSES.map(func(f): return f.file)
	var bad: Array = []
	for f in fonts:
		var family: String = f.get_file().get_basename().split("-")[0]
		if not texts.any(func(t): return t.get_file().begins_with(family)):
			bad.append(f.get_file())
	check(fonts.size() >= 9 and bad.is_empty(), "%d font files, each with a license in the credits %s" % [fonts.size(), str(bad)])
	bad = texts.filter(func(t): return not FileAccess.get_file_as_string(t).contains("SIL OPEN FONT LICENSE Version 1.1"))
	check(bad.is_empty(), "every license file is the OFL 1.1 %s" % str(bad))
	var p := _presets()
	var keep: PackedStringArray = String(p["Android"][0].get_value(p["Android"][1], "include_filter")).split(",", false)
	for need in texts + ["res://locale/strings.csv", "res://data/live_gifts.json"]:
		if not Array(keep).any(func(x): return String(need).trim_prefix("res://").matchn(x)):
			bad.append(need)
	check(bad.is_empty(), "the files read with FileAccess are in the include filter %s" % str(bad))


func _test_ignored_folders() -> void:
	for d in ["docs", "captures", "tools"]:
		check(FileAccess.file_exists("res://%s/.gdignore" % d), "%s/ has a .gdignore" % d)
	var left: Array = Array(DirAccess.get_files_at("res://tests")).filter(func(f): return f.begins_with("_tmp_"))
	check(left.is_empty(), "no temporary script left in tests/ %s" % str(left))
