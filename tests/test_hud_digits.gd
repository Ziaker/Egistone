extends SceneTree
## HUD numbers must use lining figures (creator, 2026-12-18: "711" read broken with Young Serif's default old-style
## figures: the 7 drops below the line, the 1s sit at x-height). Shapes every digit with the HUD font and with the
## bare face and checks that the HUD font picks the lining glyphs, and that all digits share one height.
## godot --headless --path . -s res://tests/test_hud_digits.gd

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _glyphs(font: Font, text: String, size: int) -> Array:
	var ts := TextServerManager.get_primary_interface()
	var rid := ts.create_shaped_text()
	ts.shaped_text_add_string(rid, text, font.get_rids(), size, (font as FontVariation).opentype_features if font is FontVariation else {})
	ts.shaped_text_shape(rid)
	var out := []
	for g in ts.shaped_text_get_glyphs(rid):
		out.append(int(g.index))
	ts.free_rid(rid)
	return out


func _spread(font: Font, glyphs: Array) -> Vector2:
	var ts := TextServerManager.get_primary_interface()
	var frid: RID = font.get_rids()[0]
	var size := Vector2i(46, 0)
	var tops := []
	var bottoms := []
	for gi in glyphs:
		var off: Vector2 = ts.font_get_glyph_offset(frid, size, gi)
		var sz: Vector2 = ts.font_get_glyph_size(frid, size, gi)
		tops.append(off.y)
		bottoms.append(off.y + sz.y)
	return Vector2(float(tops.max()) - float(tops.min()), float(bottoms.max()) - float(bottoms.min()))


func _initialize() -> void:
	var game_script = load("res://scripts/game_3d.gd")
	var hud: Font = game_script.hudb_font()
	var bare: Font = load("res://assets/fonts/YoungSerif-Regular.ttf")
	var digits := "0123456789"
	var g_hud := _glyphs(hud, digits, 46)
	var g_bare := _glyphs(bare, digits, 46)
	check(g_hud.size() == 10 and g_bare.size() == 10, "every digit shapes to one glyph")
	var swapped := 0
	for i in mini(g_hud.size(), g_bare.size()):
		if g_hud[i] != g_bare[i]:
			swapped += 1
	check(swapped >= 6, "the HUD font swaps the face's old-style digits for lining ones (%d of 10 differ)" % swapped)
	# every lining digit stands on one line: Young Serif's lining set spans ~3 px of top (the 5's flag) and ~1 px of
	# bottom at 46 px; its old-style set spans ~10 px both ways (7, 3, 4, 5 descend; 1, 2, 0 stop at x-height)
	var hud_spread := _spread(bare, g_hud)
	var bare_spread := _spread(bare, g_bare)
	check(hud_spread.x <= 4.5 and hud_spread.y <= 2.0,
		"HUD digits share one line and height (top spread %.1f px, bottom spread %.1f px)" % [hud_spread.x, hud_spread.y])
	check(bare_spread.x > 6.0 and bare_spread.y > 6.0,
		"control: the bare face's old-style digits do not (top %.1f px, bottom %.1f px)" % [bare_spread.x, bare_spread.y])
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
