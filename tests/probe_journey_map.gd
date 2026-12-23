extends SceneTree
## Stills of the Journey map in its states (start, half way, the Duat open, complete), in both languages. Not headless.
## godot --path . --resolution 720x1280 -s tests/probe_journey_map.gd -- --fresh --out DIR [--tag 16x9] [--insets 60,30]
## Each state is shot where the map opens and at the top and the bottom of its scroll.

const ScreenFit = preload("res://scripts/ui/screen_fit.gd")
const STATES := {
	"comeco": {},
	"meio": {"ra_1": 3, "ra_2": 2, "ra_3": 3, "ra_trial": 2, "anubis_1": 1},
	"duat": {"ra_1": 3, "ra_2": 2, "ra_3": 3, "ra_trial": 2, "anubis_1": 1, "anubis_2": 2, "anubis_3": 1, "anubis_trial": 1},
	"completo": {"ra_1": 3, "ra_2": 3, "ra_3": 3, "ra_trial": 3, "anubis_1": 3, "anubis_2": 3, "anubis_3": 3, "anubis_trial": 3, "duat_belly": 3},
}

var out_dir := "user://probe/"
var tag := "16x9"
var menu


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out":
			out_dir = a[i + 1]
		elif a[i] == "--tag":
			tag = a[i + 1]
		elif a[i] == "--insets":
			var p: PackedStringArray = a[i + 1].split(",")
			ScreenFit.forced = Vector2(float(p[0]), float(p[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join("%s_%s.png" % [name, tag]))
	print("shot ", name)


func _run() -> void:
	root.gui_disable_input = true
	var save = root.get_node("Save")
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _wait(0.5)
	for loc in ["pt_BR", "en"]:
		root.get_node("Locale").apply(loc)
		for st in STATES:
			if loc == "en" and st != "completo":
				continue
			save.journey = STATES[st].duplicate()
			menu.stack = ["journey"]
			menu._show(menu._build_journey())
			await _wait(1.6)
			await _shot("mapa_%s_%s" % [st, loc])
			var sc: ScrollContainer = menu.screen.find_children("*", "ScrollContainer", true, false)[0]
			var bar := sc.get_v_scroll_bar()
			print(st, " scroll ", sc.scroll_vertical, " max ", bar.max_value - bar.page)
			if bar.max_value > bar.page:
				var at := sc.scroll_vertical
				for e in [["topo", 0], ["fundo", int(bar.max_value)]]:
					sc.scroll_vertical = e[1]
					await _wait(0.1)
					if sc.scroll_vertical != at:
						await _shot("mapa_%s_%s_%s" % [st, loc, e[0]])
	quit()
