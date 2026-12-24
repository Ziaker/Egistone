extends Node2D
## Loose sand: small grains that fly, fall, turn and thin out.

var grains: Array = []
var pull := Vector2(0, 760)
var cap := 140
var drag := 0.0
var rng := RandomNumberGenerator.new()


func puff(n: int, at: Rect2, vel: Vector2, spread: Vector2, life: float, size: float, col: Color) -> void:
	for i in n:
		if grains.size() >= cap:
			return
		var l := life * rng.randf_range(0.6, 1.25)
		grains.append([at.position + Vector2(rng.randf(), rng.randf()) * at.size, vel + Vector2(rng.randf_range(-1, 1) * spread.x, rng.randf_range(-1, 1) * spread.y), l, l,
			size * rng.randf_range(0.55, 1.5), col.lerp(Color("f6d9a2"), rng.randf() * 0.5), rng.randf() * TAU])


func tick(dt: float) -> void:
	if grains.is_empty() and dt > 0.0:
		return
	for i in range(grains.size() - 1, -1, -1):
		var g: Array = grains[i]
		g[2] -= dt
		if g[2] <= 0.0:
			grains.remove_at(i)
			continue
		g[1] += pull * dt - g[1] * drag * dt
		g[0] += g[1] * dt
	queue_redraw()


func _draw() -> void:
	for g in grains:
		var s: float = g[4] * minf(1.0, g[2] / g[3] * 2.2)
		var d: Vector2 = (g[1] as Vector2).normalized() if (g[1] as Vector2).length() > 30.0 else Vector2.from_angle(g[6])
		var l := s * (1.0 + minf((g[1] as Vector2).length() / 260.0, 2.4))
		draw_line(g[0] - d * l * 0.5, g[0] + d * l * 0.5, g[5], s, false)
