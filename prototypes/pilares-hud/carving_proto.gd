extends "res://scripts/ui/wall_carving.gd"
## The achievement on the three new pillars, one way of writing each, cut to the blank panel the right pillar keeps for it.
##   nilometro  the flood runs down the stela and stays in the carved letters
##   naos       the gold leaf is pressed out from behind, then the letters are filled with lapis
##   canopos    the lamp is lit: the name was painted on the inside of the alabaster

const NEW := {
	"nilometro": {"shader": preload("res://prototypes/pilares-hud/wall_flood.gdshader"), "rect": Rect2(613, 211, 98, 187), "inner": Rect2(8, 24, 82, 152),
		"in": 0.95, "lit": 0.70, "out": 0.90, "dust": Color("58d3cc")},
	"naos": {"shader": preload("res://prototypes/pilares-hud/wall_repousse.gdshader"), "rect": Rect2(613, 208, 98, 189), "inner": Rect2(11, 16, 76, 157),
		"in": 0.80, "lit": 0.75, "out": 0.70, "dust": Color("ffd873")},
	"canopos": {"shader": preload("res://prototypes/pilares-hud/wall_lamp.gdshader"), "rect": Rect2(613, 210, 98, 187), "inner": Rect2(10, 16, 78, 155),
		"in": 0.90, "lit": 0.70, "out": 0.85, "dust": Color("ffb45e")},
}

var proto := "nilometro"


func _process(dt: float) -> void:
	super(dt)
	if plate != null:
		_put("dusk", smoothstep(0.15, 1.0, game.hour))     # the letters change ink when the night falls on the stone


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
	match look:
		"nilometro":                  # drops thrown by the front of the water
			for i in 2:
				_grain(r.position + Vector2(_rng.randf_range(0.08, 0.92) * r.size.x, u * r.size.y), Vector2(_rng.randf_range(-45, 45), _rng.randf_range(-80, 20)),
					_rng.randf_range(0.25, 0.5), _rng.randf_range(0.9, 2.0), (spot.dust as Color).lightened(_rng.randf() * 0.4), 520.0)
		"naos":                       # the leaf rings under the hammer
			if _rng.randf() < 0.6:
				_grain(r.position + Vector2(_rng.randf_range(0.1, 0.9) * r.size.x, _rng.randf_range(0.1, 0.9) * r.size.y), Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-60, 0)),
					_rng.randf_range(0.2, 0.45), _rng.randf_range(0.8, 1.7), spot.dust, 260.0, true)
		"canopos":                    # sparks off the wick
			if _rng.randf() < 0.7:
				_grain(r.position + Vector2(_rng.randf_range(0.25, 0.75) * r.size.x, r.size.y * (1.0 - 0.6 * u)), Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-70, -20)),
					_rng.randf_range(0.4, 0.8), _rng.randf_range(0.7, 1.5), spot.dust, -20.0)


func _fly_out(u: float, spot: Dictionary) -> void:
	var r: Rect2 = spot.rect
	if look == "nilometro" and u < 0.8:
		_grain(r.position + Vector2(_rng.randf_range(0.15, 0.85) * r.size.x, r.size.y - 4.0), Vector2(_rng.randf_range(-8, 8), _rng.randf_range(10, 50)),
			_rng.randf_range(0.3, 0.5), _rng.randf_range(1.0, 2.0), spot.dust, 480.0)
	elif look == "canopos" and u < 0.5:
		_grain(r.position + Vector2(_rng.randf_range(0.3, 0.7) * r.size.x, r.size.y * 0.7), Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-40, -15)),
			_rng.randf_range(0.5, 0.9), _rng.randf_range(1.0, 2.2), Color(0.55, 0.45, 0.42), -10.0)
