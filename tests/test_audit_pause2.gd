extends SceneTree

var MummyBandFx: GDScript
var MetalFx: GDScript
var CoinFx: GDScript

class Stub extends Node:
	var paused := false
	var Z_PIECE := 0.6
	var pieces := {}

	func target() -> Vector3:
		return Vector3(1, 1, 1)

var passes := 0
var fails := 0
var landed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _on_land(_i: int) -> void:
	landed += 1


func _initialize() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	root.get_node("Settings").values["reduce_motion"] = "off"
	MummyBandFx = load("res://scripts/fx/mummy_band_fx.gd")
	MetalFx = load("res://scripts/fx/metal_fx.gd")
	CoinFx = load("res://scripts/fx/coin_fx.gd")
	await _test_mummy_frozen()
	await _test_metal_paused()
	await _test_coin_paused()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
func _test_mummy_frozen() -> void:
	var fx = MummyBandFx.new()
	root.add_child(fx)
	await process_frame
	fx.set("_t", 0.0)
	fx.release_at(Vector2(0.5, 0.5), Vector2(1.5, 0.5))
	if "frozen" in fx:
		fx.set("frozen", true)
	fx._process(1.0)
	check(is_equal_approx(float(fx._t), 0.0) and fx._tatters.size() == 7, "paused mummy scraps and flutter hold")
	if "frozen" in fx:
		fx.set("frozen", false)
	fx._process(0.1)
	check(float(fx._t) > 0.0, "unpaused mummy fx resumes")
	root.remove_child(fx)
	fx.queue_free()


func _test_metal_paused() -> void:
	var stub := Stub.new()
	var fx = MetalFx.new()
	root.add_child(fx)
	fx.setup(stub)
	await process_frame
	fx.falling(1, Vector3.ZERO, 0.1, false)
	var count: int = fx.streaks.size()
	var t0: float = float(fx.streaks[0].t)
	stub.paused = true
	fx.falling(2, Vector3.ZERO, 0.1, false)
	fx.update(1.0)
	check(fx.streaks.size() == count and is_equal_approx(float(fx.streaks[0].t), t0), "metal speed lines hold while paused")
	stub.paused = false
	fx.update(0.05)
	check(not fx.streaks.is_empty() and float(fx.streaks[0].t) > t0, "metal speed lines resume after pause")
	root.remove_child(fx)
	fx.queue_free()
	stub.free()


func _test_coin_paused() -> void:
	var stub := Stub.new()
	var fx = CoinFx.new()
	root.add_child(fx)
	if "game" in fx:
		fx.set("game", stub)
	await process_frame
	landed = 0
	fx.payout(Vector3.ZERO, Callable(stub, "target"), 2, Callable(self, "_on_land"))
	var t0: float = float(fx.ribbons[0].t)
	stub.paused = true
	fx._process(2.0)
	check(landed == 0 and fx.ribbons.size() == 2 and is_equal_approx(float(fx.ribbons[0].t), t0), "coin ribbons freeze while paused")
	stub.paused = false
	fx._process(0.1)
	check(landed == 0 and fx.ribbons.size() == 2 and float(fx.ribbons[0].t) > t0, "coin ribbons move after pause")
	root.remove_child(fx)
	fx.queue_free()
	stub.free()