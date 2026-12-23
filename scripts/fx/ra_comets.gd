extends "res://scripts/fx/blue_comets.gd"
## The comets of the blue mummies in the gold fire of Ra: his curses leave his hands the same way and burst where they work.

const SUN_COMET := preload("res://scripts/fx/sun_comet.gdshader")
const SUN_BURST := preload("res://scripts/fx/sun_burst.gdshader")


func _mat(shader: Shader, seed_v: float) -> ShaderMaterial:
	var m := super._mat(shader, seed_v)
	m.shader = SUN_COMET if shader == COMET else SUN_BURST
	return m


## The board waits while the Ankh of Return is open, and so does the fire (it is Anubis who fights Ra).
func _process(delta: float) -> void:
	if game.spells.ankh_phase != "":
		return
	super._process(delta)


func _draw_sparks() -> void:
	for q in _marks:
		var k: float = float(q.l) / float(q.m)
		var way: Vector2 = (q.v as Vector2).normalized() * float(q.s) * (0.5 + 0.5 * k)
		if way.length() < 0.6:
			continue
		var hot: Color = q.get("col", Color("ff8a1c").lerp(Color("fff0a8"), k))
		for c in [[1.4, Color("3a0a04")], [1.0, hot]]:
			var w: Vector2 = way * float(c[0])
			_over.draw_colored_polygon(PackedVector2Array([q.p + w * 1.6, q.p + w.orthogonal() * 0.7, q.p - w * 2.4,
				q.p - w.orthogonal() * 0.7]), c[1])
