extends SceneTree
## Writes the curiosities as JSON for the review page.  -s res://prototypes/transicoes/lab/dump_facts.gd -- --out=FILE


func _initialize() -> void:
	var out := ""
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--out="):
			out = s.trim_prefix("--out=")
	var facts = load("res://prototypes/transicoes/facts.gd")
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"all": facts.ALL, "cast": facts.CAST}, " ", false))
	f.close()
	quit()
