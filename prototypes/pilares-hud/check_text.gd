extends SceneTree
## Every achievement name, in both languages, must fit the blank panel of each new pillar in letters of 13 px or more, and
## every plate must stay on the pillar, above the raise arrow. Same limits as tests/test_wall_carving.gd.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var Carving = load("res://prototypes/pilares-hud/carving_proto.gd")
	var game = load("res://prototypes/pilares-hud/game_proto.gd").new("ra", false, {}, "")
	root.add_child(game)
	for i in 5:
		await process_frame
	var ach: Node = root.get_node("Achievements")
	var bad := 0
	for st in Carving.NEW:
		var r: Rect2 = Carving.NEW[st].rect
		if not (r.position.x >= 596.0 and r.end.x <= 720.0 and r.position.y >= 196.0 and r.end.y <= Carving.METER_TOP):
			bad += 1
		var worst := {"size": 99}
		for lang in ["en", "pt_BR"]:
			root.get_node("Locale").apply(lang)
			for d in ach.defs:
				var w: Dictionary = game.wall_carving._arrange(d, Carving.NEW[st].inner)
				if int(w.size) < int(worst.size):
					worst = {"size": w.size, "n": w.lines.size(), "t": ach.title(d), "id": d.id}
				if int(w.size) < 13 or w.lines.size() > 4:
					bad += 1
		print("TEXT %s rect=%s smallest=%s" % [st, r, worst])
	print("RESULT bad=%d of %d names" % [bad, ach.defs.size()])
	quit(bad)
