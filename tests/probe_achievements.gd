extends SceneTree
## Visual probe of the achievements list with a well played profile: the filters, one long scroll. Needs a GPU.
##   godot --path . --resolution 720x1280 -s res://tests/probe_achievements.gd -- --fresh --lang=pt_BR
## Recorded with --write-movie; with --out=DIR it saves a still of the first rows and of the middle of each filter in
## --cats=blocks,daily instead. --tall 20:9 safe area   --fresh-player an empty profile   --big Extra large text

var a := {}
var menu


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(String(a.out).path_join(n + ".png"))


func _profile() -> void:
	var save: Node = root.get_node("Save")
	var ach: Node = root.get_node("Achievements")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for st in ach._by_stat:   # each counter somewhere along its own tiers
		var tiers: Array = ach._by_stat[st]
		var d: Dictionary = tiers[int(pow(rng.randf(), 1.5) * tiers.size())]
		save.stats[st] = maxi(1, int(d.target * rng.randf_range(0.45, 1.3)))
	for i in 17:
		save.stats["relic_seen_r%d" % i] = 1
	ach.check()
	ach.check()


func _filter(key: String) -> void:
	menu.ach_filter = key
	menu._show(menu._build_achievements(), false)


func _scroll() -> ScrollContainer:
	return menu.ach_list.get_parent()


## A thumb's flick: quick at first, gliding to a stop.
func _flick(rows: float, sec: float) -> void:
	var sc := _scroll()
	var tw := create_tween()
	tw.tween_property(sc, "scroll_vertical", sc.scroll_vertical + int(rows * 112.0), sec).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw.finished
	await _wait(0.25)


func _run() -> void:
	if a.has("tall"):
		load("res://scripts/ui/screen_fit.gd").forced = Vector2(60, 40)
	await process_frame
	root.get_node("Locale").apply(a.get("lang", "pt_BR"))
	if a.has("big"):
		root.get_node("Settings").values["text_size"] = 2
	if not a.has("fresh-player"):
		_profile()
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _wait(1.2)
	menu.stack = ["achievements"]
	menu.ach_filter = "score"
	menu._show(menu._build_achievements())
	await _wait(2.2)
	if a.has("out"):
		DirAccess.make_dir_recursive_absolute(a.out)
		for key in String(a.get("cats", "blocks")).split(","):
			_filter(key)
			await _wait(1.6)
			await _shot(key)
			_scroll().scroll_vertical = int(_scroll().get_v_scroll_bar().max_value * 0.4)
			await _wait(0.2)
			await _shot(key + "_meio")
		quit()
		return
	await _flick(6, 0.9)
	for key in ["blocks", "spells", "daily", "boss", "shop"]:
		_filter(key)
		await _wait(1.0)
		await _flick(7, 0.9)
	_filter("blocks")
	await _wait(0.8)
	for i in 5:
		await _flick(22, 1.0)
	quit()
