extends "res://scripts/ui/wall_carving.gd"
## The achievement on the two god pillars, each written in its own way:
##   anubis  blue fire climbs the obsidian tablet and leaves the name burning in it
##   ra      a red sun rises behind the pale stone and the name is inlaid where its light has passed

const NEW := {
	"anubis": {"shader": preload("res://prototypes/pilares-deuses/wall_duat.gdshader"), "rect": Rect2(613, 212, 98, 186), "inner": Rect2(11, 20, 76, 148),
		"in": 0.95, "lit": 0.70, "out": 0.90, "dust": Color("6cc8ff")},
	"ra": {"shader": preload("res://prototypes/pilares-deuses/wall_sunrise.gdshader"), "rect": Rect2(613, 212, 98, 186), "inner": Rect2(11, 16, 76, 154),
		"in": 1.00, "lit": 0.70, "out": 0.90, "dust": Color("ffb04a")},
}

var proto := "anubis"


func _process(dt: float) -> void:
	super(dt)
	if plate != null:
		_put("dusk", smoothstep(0.15, 1.0, game.hour))


func _next() -> void:
	if queue.is_empty():
		return
	var d: Dictionary = queue.pop_front()
	look = proto
	var spot: Dictionary = NEW[look]
	_build(d, spot)
	var run := _run
	if Settings.reduce_motion():
		await _still()
	else:
		await _play(spot, run)
	if run != _run:
		return
	_drop_plate()
	_next()


func _fly_in(u: float, spot: Dictionary) -> void:
	var r: Rect2 = spot.rect
	if look == "anubis":                          # sparks above the climbing fire
		_grain(r.position + Vector2(_rng.randf_range(0.15, 0.85) * r.size.x, r.size.y * (1.0 - u)), Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-80, -30)),
			_rng.randf_range(0.3, 0.6), _rng.randf_range(0.8, 1.7), (spot.dust as Color).lightened(_rng.randf() * 0.5), -30.0)
	elif _rng.randf() < 0.6:                      # gold dust in the light
		_grain(r.position + Vector2(_rng.randf_range(0.1, 0.9) * r.size.x, r.size.y * (1.0 - 0.7 * u)), Vector2(_rng.randf_range(-22, 22), _rng.randf_range(-40, -8)),
			_rng.randf_range(0.4, 0.8), _rng.randf_range(0.7, 1.5), spot.dust, 20.0)


func _fly_out(u: float, spot: Dictionary) -> void:
	var r: Rect2 = spot.rect
	if look == "anubis" and u < 0.8:
		_grain(r.position + Vector2(_rng.randf_range(0.2, 0.8) * r.size.x, r.size.y * u), Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-40, -15)),
			_rng.randf_range(0.5, 0.9), _rng.randf_range(1.0, 2.0), Color(0.46, 0.50, 0.66), -10.0)
