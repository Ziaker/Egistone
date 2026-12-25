extends Node
## Shows the kept "Cheia" over the real game, in the place of the pause: the words are the ones of the pause and every choice does what it does.

const Kit := preload("res://prototypes/cheia/kit.gd")

var game
var layer: CanvasLayer
var ui: Control


func _ready() -> void:
	process_priority = 100


func _process(_dt: float) -> void:
	var main = get_tree().current_scene
	game = main.current if main != null and "current" in main and is_instance_valid(main.current) and "pause_layer" in main.current else null
	if game == null or game.pause_layer == null or game.pause_layer.has_meta("cheia"):
		return
	var pause = game.pause_layer
	pause.set_meta("cheia", true)
	pause.finish()
	pause.get_parent().visible = false
	layer = CanvasLayer.new()
	layer.layer = 7
	game.add_child(layer)
	ui = load("res://prototypes/cheia/cheia.gd").new()
	ui.position.y = pause.position.y
	ui.cam = pause.cam
	layer.add_child(ui)
	ui.chosen.connect(_chosen)
	ui.gone.connect(layer.queue_free)
	var full := _photo([])
	ui.start(_words(pause), _photo([game.popups, game.callouts, game.seq_widget]), full, pause.at)


func _chosen(id: String) -> void:
	match id:
		"resume":
			game._toggle_pause()
		"restart":
			game.pause_restart()
		"quit":
			game.pause_quit()
		_:                                 # the pages were never drawn in this look
			ui.busy = false


func _photo(hide: Array) -> ImageTexture:
	var was := hide.map(func(n): return n.visible)
	for n in hide:
		n.visible = false
	get_viewport().disable_3d = false
	RenderingServer.force_draw(false)
	for i in hide.size():
		hide[i].visible = was[i]
	var img := get_viewport().get_texture().get_image()
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _words(pause) -> Dictionary:
	var items := []
	for id in Kit.IDS:
		items.append([id, pause.label_of(id), pause.open_to(id)])
	var stack := []
	for c in 6:
		var y := 1240.0
		for r in game.board.ROWS:
			if game.board.grid[r][c] != null:
				y = game.board.position.y + r * 80.0 - pause.position.y
				break
		stack.append(y)
	return {"god": game.god_id, "night": pause.info.night, "still": Settings.reduce_motion(), "title": tr("PAUSE_TITLE"), "items": items, "goal": pause.info.goal,
		"stars": pause.info.stars, "rules": pause.info.rules, "note": pause.info.note, "stack": stack}
