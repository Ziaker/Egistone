extends Node
## Prototype: gives the run one of the three candidate sounds of a stone hitting the brim. opt: "a", "b", "c", or "" for none.
var opt := ""


func _process(_dt: float) -> void:
	var main = get_tree().current_scene
	var g = main.current if main != null and "current" in main and is_instance_valid(main.current) else null
	if g == null or not "sfx" in g or g.sfx.get("brim_hit_opt", "") == opt:
		return
	g.sfx["brim_hit_opt"] = opt
	g.sfx.erase("brim_hit")
	if opt != "":
		g.sfx["brim_hit"] = AudioStreamWAV.load_from_file(ProjectSettings.globalize_path("res://docs/art-previews/batida-topo-2026-12-24/audio/%s.wav" % opt))
