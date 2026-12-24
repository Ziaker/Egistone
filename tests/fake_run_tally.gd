extends Node
## Minimal stand-in for game_3d in test_missions: the signals run_tally listens to and the fields it reads.

class FakeBoard extends Node:
	signal blocks_cleared(count: int, chain_level: int, from_power: bool, center: Vector2, symbol: int)
	signal special_gone(sp: String)

class FakeSpells extends Node:
	signal spent(id: String)

var board
var spells
var pending_run := {}
var score := 0
var seq_level := 0
var phase := 1
var relics: Array = []
var stage := {}
var daily := false
var god_id := "ra"
var ad_continue_used := false
var lesson_ref: Object = null
var run_tally


func _init() -> void:
	board = FakeBoard.new()
	add_child(board)
	spells = FakeSpells.new()
	add_child(spells)
	run_tally = load("res://scripts/modes/run_tally.gd").new()
	add_child(run_tally)
	run_tally.setup(self)


func _process(_delta: float) -> void:
	if run_tally != null:
		run_tally._process(_delta)
