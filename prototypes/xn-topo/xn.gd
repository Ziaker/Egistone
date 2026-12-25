extends Node
## Prototype: where the xN of the Sequence goes while the tower is tall. It lives beside the game while film.py films it ("node" and "opt").
##   hoje: as in the game.  a: in front of the frieze and of Apep, where it already is.  b: the same, and beside the portrait of the god.

const SIDE := Vector2(536.0, -96.0)      # middle of the xN in b: across the screen, and from the brim up
const SMALL := 0.38

var opt := "hoje"
var home: Node
var run: Node                  # the run it is working on
var front: CanvasLayer
var tall := false
var at := Vector2.ZERO
var pale: Shader              # b: the spent part of the word is grey, because the dark of the top would swallow the purple


func _ready() -> void:
	process_priority = 200      # after the xN and Apep
	pale = Shader.new()
	pale.code = (load("res://scripts/fx/seq_reflection.gdshader") as Shader).code.replace("(1.0 - gap) * 0.30;", "(1.0 - gap) * 0.95;")


func _process(dt: float) -> void:
	var main = get_tree().current_scene
	var game = main.current if main != null and "current" in main and is_instance_valid(main.current) else null
	if game != null and not "seq_widget" in game:
		game = null
	if game == null or not is_instance_valid(game) or game.seq_widget == null or game.apep_alarm == null:
		return
	var w: Control = game.seq_widget
	if run != game:
		run = game
		home = w.get_parent()
		tall = false
		front = CanvasLayer.new()
		front.layer = 6 if opt == "b" else 4      # a: under the portrait and the papers; b: over the dark of the top as well
		game.add_child(front)
	var up: bool = opt != "hoje" and game.tower_alarm.step() >= 2
	if up != tall:
		tall = up
		at = w.position + w.AREA * 0.5 * w.scale.x
		w.reparent(front if up else home, false)
		if opt == "b":
			w.material.shader = pale if up else w.SHADER
	if tall and opt == "b":
		at = at.lerp(Vector2(SIDE.x, game.BOARD_POS.y + game.layout_y + SIDE.y), 1.0 - exp(-9.0 * dt))
		w.scale = Vector2(SMALL, SMALL)
		w.position = at - w.AREA * 0.5 * SMALL
