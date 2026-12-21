extends SceneTree
## Export safety: things that work in the editor but break in an exported build (APK/PCK). Headless:
## godot --headless --path . -s res://tests/test_export_paths.gd -- --fresh
## 1. locale/strings.csv is read at runtime by scripts/locale.gd, so its .import must use importer "keep"
##    (otherwise the export only carries .translation files and the game has no text).
## 2. No game script lists a res:// folder with DirAccess (in an export it only holds "*.import" entries);
##    ResourceLoader.list_directory must be used instead.
## 3. The Duat sound folder lists its .wav files through ResourceLoader and every one of them loads.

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
	_test_locale_csv_kept()
	_test_no_dir_listing_of_res()
	_test_duat_sounds_listed()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_locale_csv_kept() -> void:
	var imp := FileAccess.get_file_as_string("res://locale/strings.csv.import")
	check(imp.contains("importer=\"keep\""), "locale/strings.csv.import uses importer \"keep\"")
	var f := FileAccess.open("res://locale/strings.csv", FileAccess.READ)
	check(f != null, "locale/strings.csv opens as a plain file")
	if f != null:
		var head := f.get_csv_line()
		check(head.size() >= 3 and head[0] == "keys" and "en" in head and "pt_BR" in head,
			"strings.csv header is keys,en,pt_BR %s" % str(head))


func _scripts_under(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_scripts_under(dir.path_join(d), out)


func _test_no_dir_listing_of_res() -> void:
	var files: Array = []
	_scripts_under("res://scripts", files)
	_scripts_under("res://prototypes", files)
	var re := RegEx.create_from_string("DirAccess\\.(get_files_at|get_directories_at|open)\\(\\s*\"res://")
	var bad: Array = []
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		var lines := text.split("\n")
		for i in lines.size():
			var line: String = lines[i]
			if line.strip_edges().begins_with("#"):
				continue
			if re.search(line) != null:
				bad.append("%s:%d" % [path, i + 1])
	check(files.size() > 20, "scanned %d game scripts" % files.size())
	check(bad.is_empty(), "no DirAccess listing of res:// in game scripts %s" % str(bad))


func _test_duat_sounds_listed() -> void:
	var listed := ResourceLoader.list_directory("res://assets/audio/duat")
	var wavs: Array = Array(listed).filter(func(n): return String(n).ends_with(".wav"))
	check(wavs.size() > 50, "ResourceLoader lists the Duat sounds (%d .wav)" % wavs.size())
	var failed: Array = []
	for n in wavs:
		if not load("res://assets/audio/duat/" + String(n)) is AudioStream:
			failed.append(n)
	check(failed.is_empty(), "every listed Duat sound loads as AudioStream %s" % str(failed.slice(0, 4)))
