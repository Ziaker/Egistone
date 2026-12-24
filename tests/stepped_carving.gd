extends "res://scripts/ui/wall_carving.gd"
## The carving on a clock turned by hand: nothing in it runs on the computer's time, so a test gives the same on a busy one.
## Used by test_wall_carving.gd. Loaded at run time, once the autoloads exist.

signal ticked

var now := 0.0
var _tweens: Array = []


func _ready() -> void:
	set_process(false)


func tick(dt: float) -> void:
	now += dt
	_process(dt)
	ticked.emit()                  # the engine's order: timers, then tweens
	for t in _tweens:
		if t.is_valid():
			t.custom_step(dt)
	_tweens = _tweens.filter(func(t): return t.is_valid())


func _wait(s: float) -> void:
	var until := now + s - 0.0001
	while now < until:
		await ticked


func _tw() -> Tween:
	var t := super()
	t.pause()
	_tweens.append(t)
	return t
