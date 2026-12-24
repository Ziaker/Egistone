extends SceneTree
## Nilo redesign probe for menu states the screen probe does not reach: toast, quit confirmation and the gallery
## on gods with and without art. godot --path . --resolution 720x1280 -s tests/probe_nilo_menu.gd -- --out DIR --fresh

var menu
var out_dir := "user://probe/"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	root.gui_disable_input = true
	await _wait(2.0)
	menu._toast(menu.tr("MENU_DAILY") + " · indisponível")
	await _wait(0.6)
	await _shot("n18_toast")
	await _wait(2.6)
	menu._quit_confirm()
	await _wait(0.8)
	await _shot("n17_quit")
	menu.get_node("QuitBox").queue_free()
	for g in ["anubis", "set", "isis", "sobek", "horus"]:
		menu.gods_view = g
		menu.stack = ["gods"]
		menu._show(menu._build_gods(), false)
		await _wait(0.8)
		await _shot("n01_gods_" + g)
	quit()
