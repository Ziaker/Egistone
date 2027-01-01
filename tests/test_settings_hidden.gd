extends SceneTree
## Settings screen (scripts/menu.gd, _build_settings): the rows that do nothing yet and the four link buttons whose
## address is still empty are not built (creator, 2026-12-31); their neighbours stay on the screen and no example
## address is left in scripts/.
## Run: godot --headless --path . -s res://tests/test_settings_hidden.gd -- --fresh

const HIDDEN := ["SET_KEEP_OTHER_MUSIC", "SET_DAILY_REMINDER"]
const LINK_ROWS := ["SET_PRIVACY_POLICY", "SET_TERMS", "SET_RATE", "SET_CONTACT"]
const PRESENT := ["SET_MUTE", "SET_PERSONALIZED_ADS", "SET_BACKUP", "SET_REPLAY_TUTORIAL", "SET_CREDITS"]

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
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _texts(n: Node) -> Array:
	var out := []
	if n is Button:
		out.append((n as Button).text)
	elif n is Label:
		out.append((n as Label).text)
	for c in n.get_children():
		out.append_array(_texts(c))
	return out


func _files(dir: String, out: Array) -> void:
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))


func _run() -> void:
	await process_frame
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	menu.stack = ["settings"]
	menu._show(menu._build("settings"), false)
	await process_frame
	await process_frame
	var texts := _texts(menu.screen)
	for k in HIDDEN:
		check(not (menu.tr(k) in texts), "%s is not on the screen" % k)
	for k in LINK_ROWS:
		check(not (menu.tr(k) in texts), "%s is not on the screen" % k)
	for k in PRESENT:
		check(menu.tr(k) in texts, "%s is on the screen" % k)
	var files := []
	_files("res://scripts", files)
	var left := []
	for p in files:
		if FileAccess.get_file_as_string(p).contains("egistone.example"):
			left.append(p)
	check(left.is_empty(), "no egistone.example is left in scripts/ %s" % str(left.slice(0, 4)))
	menu.queue_free()
	await process_frame
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
