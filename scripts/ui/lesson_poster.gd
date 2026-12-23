extends "res://scripts/ui/results_board.gd"
## The end of the first lesson (scripts/modes/tutorial.gd): the same poster as the results, with the god and one line.
## setup(game, "won", {god, title, goal}).


func _won() -> void:
	const P := 0.22
	_enter_portrait(_portrait(d.god, "vitoria", Vector2(360, 690), 1.45), P)
	var tt := P + 0.42
	_title(712.0, tt)
	_goal(812.0, tt + 0.12)
