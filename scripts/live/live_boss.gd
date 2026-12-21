class_name LiveBoss
extends Node
## Open-goal boss ("Fera do Nilo") for the Egistone livestream: gifts and bot actions add progress to a
## level-based target and completion emits boss_completed so the overlay/telemetry can react.

signal boss_completed(completed_level: int, next_target: int, source: String)
signal boss_updated(level: int, progress: int, target: int)

const BOSS_NAME := "Fera do Nilo"
const BASE_TARGET := 100

var boss_level := 1
var progress := 0
var target := BASE_TARGET


func add_progress(amount: int, source: String) -> bool:
	var gained := maxi(0, amount)
	if gained > 0:
		progress += gained
	var completed := false
	while progress >= target:
		progress -= target
		var completed_level := boss_level
		boss_level += 1
		target = BASE_TARGET * boss_level
		completed = true
		boss_completed.emit(completed_level, target, source)
	boss_updated.emit(boss_level, progress, target)
	return completed


func reset_boss() -> void:
	boss_level = 1
	progress = 0
	target = BASE_TARGET
	boss_updated.emit(boss_level, progress, target)
