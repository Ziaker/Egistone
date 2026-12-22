extends RefCounted
## Part of the screen covered by the phone itself (camera cutout, gesture bar), in the game's 720-wide units.
## x = top, y = bottom. Only the height a screen has beyond the 720 x 1280 layout can be given up.

static var forced := Vector2(-1, -1)   # tests and captures: pretend the phone has these insets


static func insets(vis: Vector2) -> Vector2:
	var top := 0.0
	var bottom := 0.0
	if forced.x >= 0.0:
		top = forced.x
		bottom = maxf(0.0, forced.y)
	elif OS.has_feature("mobile"):   # on a computer the "safe area" is the desktop without its task bar
		var win := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if win.y > 0.0 and safe.size.y > 0.0:
			var k := vis.y / win.y
			top = maxf(0.0, safe.position.y * k)
			bottom = maxf(0.0, (win.y - safe.end.y) * k)
	var extra := maxf(0.0, vis.y - 1280.0)
	top = minf(top, extra)
	return Vector2(top, minf(bottom, extra - top))
