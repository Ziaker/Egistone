extends SceneTree
## Visual probe for the card-choice entrance motion (options A-D) and the destruction of the unchosen slabs.
## Not headless (needs a GPU). Stage: tests/card_motion_stage.gd.
##
## Live preview:  godot --path . -s res://tests/probe_card_motion.gd -- --option A
##   keys 1-4 switch option, R/Space replays, click a card to pick it, Esc quits.
## Record:        godot --path . --write-movie captures/card_motion/A/f.png --fixed-fps 30 \
##                  -s res://tests/probe_card_motion.gd -- --option A --auto

const Stage = preload("res://tests/card_motion_stage.gd")

var _opt := "A"
var _auto := false
var _stage: Control
var _elapsed := 0.0


func _process(delta: float) -> bool:
	_elapsed += delta
	if _elapsed > 12.0:
		print("TIMEOUT: probe_card_motion did not finish")
		quit(2)
	return false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--option" and i + 1 < args.size():
			_opt = args[i + 1].to_upper()
		elif args[i] == "--auto":
			_auto = true
	_stage = Stage.new()
	_stage.position = Vector2.ZERO
	_stage.size = Vector2(720, 1280)
	root.add_child(_stage)
	_stage.finished.connect(func() -> void: quit(0))
	_start.call_deferred()


func _start() -> void:
	var loc := root.get_node_or_null("Locale")
	if loc != null:
		loc.apply("pt_BR")
	_stage.begin(_opt, _auto)
