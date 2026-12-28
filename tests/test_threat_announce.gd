extends SceneTree
## Threat announcement cards (creator, 2026-12-20): no wall of negative-block cards on the HUD. A wave's card appears
## only in the last THREAT_LEAD_TIME = 10 s before it drops, shows only what is really about to fall (count + glyph),
## carries a countdown in seconds, and visible cards line up side by side from the right. Run:
## godot --headless --path . -s res://tests/test_threat_announce.gd -- --fresh

var passes := 0
var fails := 0
var game_script: GDScript


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _new_game():
	if game_script == null:
		game_script = load("res://scripts/game_3d.gd")
	var g = game_script.new("ra", false, {}, "")
	root.add_child(g)
	return g


func _any_card(g) -> bool:
	return g.sand_widget.visible or g.apep_widget.visible or g.mummy_widget.visible or g.seal_widget.visible


func _run() -> void:
	# --- source checks: lead time, countdown, tidy row, no threat cards in the entrance ---
	var src := FileAccess.get_file_as_string("res://scripts/game_3d.gd")
	check(src.contains("const THREAT_LEAD_TIME := 10.0"), "THREAT_LEAD_TIME is 10 s")
	check(src.contains("func _threat_wave_live(key: String) -> bool:"), "each wave has a live gate for its announcement")
	check(src.contains("var on: bool = _threat_wave_live(key) and tm <= THREAT_LEAD_TIME and tm > 0.0"),
		"a card only shows while its own wave is live and its timer is within the last 10 s")
	check(src.contains('var ttxt := "%ds" % secs') and src.contains("ttxt, HORIZONTAL_ALIGNMENT_CENTER, 68, 20"),
		"the card draws the countdown in seconds ('Ns')")
	check(src.contains("var px: float = 674.0 - aside - 66.0 * float(active.size() - 1 - j)"),
		"visible cards line up from the right, moving aside for the plate (no pile-up)")
	check(src.contains("var aside: float = 100.0 * under / reward_ribbon.DROP if under > 0.0 and wall_carving != null and wall_carving.plate != null else 0.0"),
		"the row moves aside only while a reward ribbon is under the plate on the pillar")
	check(src.contains("if intro_active:") and src.contains("(it[0] as Control).visible = false"), "threat cards stay hidden during the entrance")
	for intro in ["res://scripts/ui/intro_wind.gd", "res://scripts/ui/intro_base.gd"]:
		var isrc := FileAccess.get_file_as_string(intro)
		check(not isrc.contains("sand_widget") and not isrc.contains("apep_widget") and not isrc.contains("mummy_widget") and not isrc.contains("seal_widget"),
			"%s no longer parks the threat cards on the HUD" % intro.get_file())
	# every forecast callback passes its stored countdown value to _threat_tag
	for key in ["sand", "apep", "mummy", "seal"]:
		check(src.contains('int(_threat_secs["%s"])' % key), "the %s card draws its stored countdown" % key)
		check(src.contains('int(_threat_count["%s"])' % key), "the %s card draws its stored announced count" % key)

	# --- behaviour in the real game script ---
	var g = _new_game()
	await _wait(0.15)
	g.skip_intro()
	await _wait(0.1)
	g.demo_reset(11, 8)
	g.apep_timer = 1e9
	g.mummy_timer = 1e9
	g.sand_timer = 1e9
	g.seal_timer = 1e9
	g.time = 31.0
	g.phase = 6
	await _wait(0.25)
	check(not _any_card(g), "no threat card is parked on the HUD when no wave is within 10 s")
	# 12 s before a wave: still hidden
	g.sand_interval = 40.0
	g.sand_next_count = 2
	g.sand_timer = 12.0
	await _wait(0.25)
	check(not g.sand_widget.visible, "a wave 12 s away shows no card yet")
	# inside the 10 s window: the sand card appears with the 2 blocks that will fall and the countdown
	g.sand_timer = 9.8
	await _wait(0.25)
	check(g.sand_widget.visible and not g.apep_widget.visible and not g.mummy_widget.visible and not g.seal_widget.visible,
		"only the incoming wave's card is visible (sand)")
	check(int(g._threat_secs["sand"]) >= 9 and int(g._threat_secs["sand"]) <= 10, "the countdown starts at 10/9 s (%d)" % int(g._threat_secs["sand"]))
	check(g.sand_next_count == 2 and is_equal_approx(g.sand_widget.position.x, 640.0), "the single card sits in the rightmost slot (x 640)")
	var s1 := int(g._threat_secs["sand"])
	await _wait(1.05)
	var s2 := int(g._threat_secs["sand"])
	check(s2 < s1 and s2 >= 1, "the countdown decreases every second (%d -> %d)" % [s1, s2])
	# a second incoming wave within 10 s: two cards side by side, the oldest left of the newest
	g.mummy_interval = 30.0
	g.mummy_next_count = 2
	g.mummy_timer = 9.0
	await _wait(0.25)
	check(g.sand_widget.visible and g.mummy_widget.visible and not g.seal_widget.visible, "with a second incoming wave, only those two cards are visible")
	check(is_equal_approx(g.sand_widget.position.x, 574.0) and is_equal_approx(g.mummy_widget.position.x, 640.0),
		"two cards line up side by side from the right (sand x 574, mummy x 640; got %.0f / %.0f)" % [g.sand_widget.position.x, g.mummy_widget.position.x])
	var xs := []
	for w in [g.sand_widget, g.apep_widget, g.mummy_widget, g.seal_widget, g.ink_widget, g.metal_widget, g.chameleon_widget]:
		if w.visible:
			xs.append(w.position.x)
	xs.sort()
	var spaced := xs.size() == 2
	for i in range(1, xs.size()):
		if not is_equal_approx(xs[i] - xs[i - 1], 66.0):
			spaced = false
	check(spaced, "each visible card sits 66 px left of the next, none overlapping (x %s)" % str(xs))
	check(g.sand_widget.position.x + 68.0 <= 720.0 and g.mummy_widget.position.x + 68.0 <= 720.0, "cards stay inside the screen")
	# when the sand wave drops, the fired card lingers only for its attack ring (keeping the count that fell), then hides
	g.sand_timer = 0.2
	await _wait(0.36)
	check(g.sand_widget.visible and int(g._threat_secs["sand"]) == 0 and int(g._threat_count["sand"]) == 2,
		"while the fired card's attack ring opens it keeps the count that fell (2) with no countdown")
	await _wait(0.62)
	check(not g.sand_widget.visible, "after the drop the sand card hides again (ready for the next last 10 s)")
	check(g.board.sand_count() == 2, "the 2 announced sand blocks really fell from the sky (%d)" % g.board.sand_count())
	check(g.mummy_widget.visible and is_equal_approx(g.mummy_widget.position.x, 640.0), "the other incoming card moves to the rightmost slot alone")
	# park the mummy wave far away: nothing stays parked
	g.mummy_timer = 25.0
	await _wait(0.25)
	check(not _any_card(g), "no card stays parked once no wave is within 10 s")
	g.queue_free()
	await _wait(0.1)
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _initialize() -> void:
	_run.call_deferred()
