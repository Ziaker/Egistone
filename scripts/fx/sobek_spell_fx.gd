extends "res://scripts/fx/sobek_fx.gd"
## The look of the spells of Sobek when he is the one who plays (films approved by the creator in docs/art-previews/efeitos-sobek-2026-12-28 and the
## ones after it). One part per spell; the drops, the water in flight and the curves are the ones of his curses (sobek_fx.gd).

const TideFx = preload("res://scripts/fx/sobek_tide_fx.gd")

var tide


func _make_parts() -> void:
	drops_over = 12
	tide = TideFx.new()
	parts = [tide]


func voices() -> Array:
	return [[tide, "mare_"]]


func _done() -> bool:
	return game.collapse or game.game_over


func pairs() -> Array:
	var out: Array = []
	for part in parts:
		out.append_array(part.pairs())
	return out
