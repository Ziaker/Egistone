extends SceneTree
## Full-size stills of the Journey map (start, half way, the Duat open, complete) and of the god choice at the gate (nobody,
## Ra, Anubis, Anubis locked). Run it as a movie, so the window is not cut to the height of the monitor:
## gd.py movie <stream> res://tests/probe_duat_stills.gd out.mp4 --frames 3000 --size 720x1600 -- --out DIR [--tag 20x9]
## [--insets 60,30] [--only map|gate] [--loc en]

const ScreenFit = preload("res://scripts/ui/screen_fit.gd")
const STATES := {
	"comeco": {},
	"meio": {"ra_1": 3, "ra_2": 2, "ra_3": 3, "ra_trial": 2, "anubis_1": 1},
	"duat": {"ra_1": 3, "ra_2": 2, "ra_3": 3, "ra_trial": 2, "anubis_1": 1, "anubis_2": 2, "anubis_3": 1, "anubis_trial": 1},
	"completo": {"ra_1": 3, "ra_2": 3, "ra_3": 3, "ra_trial": 3, "anubis_1": 3, "anubis_2": 3, "anubis_3": 3, "anubis_trial": 3, "duat_belly": 3},
}

var out_dir := "user://probe/"
var tag := "16x9"
var only := ""
var loc := "pt_BR"
var menu


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		match a[i]:
			"--out": out_dir = a[i + 1]
			"--tag": tag = a[i + 1]
			"--only": only = a[i + 1]
			"--loc": loc = a[i + 1]
			"--insets":
				var p: PackedStringArray = a[i + 1].split(",")
				ScreenFit.forced = Vector2(float(p[0]), float(p[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_png(out_dir.path_join("%s_%s_%s.png" % [name, loc, tag]))
	print("shot ", name, " ", im.get_size())


func _run() -> void:
	root.gui_disable_input = true
	root.borderless = true                # a window with a title bar is cut to the height of the monitor
	root.size = Vector2i(ProjectSettings.get_setting("display/window/size/window_width_override"), ProjectSettings.get_setting("display/window/size/window_height_override"))
	var save = root.get_node("Save")
	root.get_node("Locale").apply(loc)
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _frames(10)
	if only != "gate":
		for st in STATES:
			save.journey = STATES[st].duplicate()
			menu.stack = ["journey"]
			menu._show(menu._build("journey"))
			await _frames(48)
			await _shot("mapa_" + st)
			var sc: ScrollContainer = menu.screen.find_children("*", "ScrollContainer", true, false)[0]
			var bar := sc.get_v_scroll_bar()
			print(st, " scroll ", sc.scroll_vertical, " max ", bar.max_value - bar.page)
			if st == "duat":
				continue
			var at := sc.scroll_vertical
			for e in [["topo", 0], ["centro", int((bar.max_value - bar.page) * 0.55)], ["fundo", int(bar.max_value)]]:
				sc.scroll_vertical = e[1]
				await _frames(3)
				if absi(sc.scroll_vertical - at) > 60:
					await _shot("mapa_%s_%s" % [st, e[0]])
	if only != "map":
		save.journey = STATES["duat"].duplicate()
		for e in [["ninguem", ""], ["ra", "ra"], ["anubis", "anubis"], ["bloqueado", ""], ["bloqueado_ra", "ra"]]:
			if e[0] == "bloqueado":
				save.journey = {}
				save.best_level = 1
			menu.stack = ["journey", "duat"]
			menu._show(menu._build("duat"))
			await _frames(4)
			if e[1] != "":
				menu.screen.find_child("DuatChoice", true, false).choose(e[1])
			await _frames(16)
			await _shot("escolha_" + e[0])
	quit()
