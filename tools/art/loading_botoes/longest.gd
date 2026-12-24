extends SceneTree
func _initialize() -> void:
	var all: Array = load("res://scripts/transitions/facts_data.gd").ALL
	var best := [[0, 0], [0, 0]]
	for i in all.size():
		var e: Dictionary = all[i]
		var src := String((e.links[0] as Dictionary).get("label", ""))
		if src.length() > best[0][0]:
			best[0] = [src.length(), i]
		var n := String(e.pt_body).length()
		if n > best[1][0]:
			best[1] = [n, i]
	print("LONGEST ", best)
	quit()
