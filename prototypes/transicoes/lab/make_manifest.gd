extends SceneTree
## Lists every resource a run loads that the menu had not loaded yet (what a background loader has to fetch).
func _initialize() -> void:
	_run.call_deferred()


func _files(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".import"):
			out.append(dir.path_join(f.trim_suffix(".import")))
		elif f.get_extension() in ["gd", "gdshader", "gdshaderinc", "tres", "tscn", "res"]:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), out)


func _run() -> void:
	var all := []
	for d in ["res://assets", "res://scripts", "res://prototypes"]:
		_files(d, all)
	var m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	for i in 5:
		await process_frame
	var before := {}
	for p in all:
		if ResourceLoader.has_cached(p):
			before[p] = true
	var out := {}
	for god in ["ra", "anubis"]:
		var g = load("res://scripts/game_3d.gd").new(god)
		g.probe_lock = true
		root.add_child(g)
		for i in 10:
			await process_frame
		for p in all:
			if ResourceLoader.has_cached(p) and not before.has(p):
				out[p] = true
		g.queue_free()
		await process_frame
	var list: Array = out.keys()
	list.sort()
	var f := FileAccess.open("res://prototypes/transicoes/run_manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(list, "\n"))
	f.close()
	var by := {}
	for p in list:
		var e: String = String(p).get_extension()
		by[e] = int(by.get(e, 0)) + 1
	print("MANIFEST ", list.size(), " ", by)
	quit()
