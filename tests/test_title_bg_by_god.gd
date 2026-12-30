extends SceneTree
## Title background per selected god (scripts/ui/nilo.gd, scripts/menu.gd): Ra keeps bg_title.webp, Anubis uses
## bg_title_anubis.jpg (1125x2000), Set has bg_title_set.webp (941x1672); any other god (e.g. Horus) falls back
## to bg_title.webp. Headless:
## godot --headless --path . -s res://tests/test_title_bg_by_god.gd

const DIR := "res://assets/ui/nilo/"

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
	create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_title_bg_by_god")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var NiloScript = load("res://scripts/ui/nilo.gd")
	var ra: Texture2D = NiloScript.title_bg("ra")
	var anubis: Texture2D = NiloScript.title_bg("anubis")
	var set_bg: Texture2D = NiloScript.title_bg("set")
	var fb: Texture2D = NiloScript.title_bg("horus")

	check(ra != null, "Nilo.title_bg(ra) returns a texture")
	check(ra != null and ra.resource_path == DIR + "bg_title.webp",
		"Nilo.title_bg(ra) loads bg_title.webp (%s)" % (ra.resource_path if ra != null else "null"))
	check(anubis != null, "Nilo.title_bg(anubis) returns a texture")
	check(anubis != null and anubis.resource_path == DIR + "bg_title_anubis.jpg",
		"Nilo.title_bg(anubis) loads bg_title_anubis.jpg (%s)" % (anubis.resource_path if anubis != null else "null"))
	check(anubis != null and ra != null and anubis != ra, "Ra and Anubis title backgrounds are different textures")
	check(anubis != null and anubis.get_width() == 1125 and anubis.get_height() == 2000,
		"Anubis title background is 1125x2000 (%dx%d)" % [anubis.get_width() if anubis != null else 0, anubis.get_height() if anubis != null else 0])
	check(set_bg != null and set_bg.resource_path == DIR + "bg_title_set.webp",
		"Nilo.title_bg(set) loads bg_title_set.webp (%s)" % (set_bg.resource_path if set_bg != null else "null"))
	check(set_bg != null and set_bg.get_width() == 941 and set_bg.get_height() == 1672,
		"Set title background is 941x1672 (%dx%d)" % [set_bg.get_width() if set_bg != null else 0, set_bg.get_height() if set_bg != null else 0])
	check(fb != null and fb == ra, "Nilo.title_bg(horus) falls back to bg_title.webp")
	check(fb != null and fb.resource_path == DIR + "bg_title.webp",
		"Nilo.title_bg(horus) resource path is bg_title.webp (%s)" % (fb.resource_path if fb != null else "null"))

	var src := FileAccess.get_file_as_string("res://scripts/menu.gd")
	var b0 := src.find("func _backdrop(")
	var b1 := src.find("\nfunc ", b0 + 1) if b0 >= 0 else -1
	var body := src.substr(b0, (b1 - b0) if b1 > b0 else -1) if b0 >= 0 else ""
	var t0 := body.find("\"title\":")
	var j0 := body.find("\"journey\":")
	var title_branch := body.substr(t0, (j0 - t0) if t0 >= 0 and j0 > t0 else -1) if t0 >= 0 else ""
	check(b0 >= 0, "scripts/menu.gd has _backdrop")
	check(t0 >= 0, "_backdrop has a title branch")
	check(title_branch.contains("bg.texture = Nilo.title_bg(selected)"),
		"_backdrop(title) sets bg.texture = Nilo.title_bg(selected)")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
