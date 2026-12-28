extends SceneTree
## The ribbons and the single screen of the rewards (scripts/ui/reward_ribbon.gd, reward_board.gd; decisions.md §60) on the real game: what
## they show, where the finger lands, what fits. The rules have their own test (test_reward_ribbon).

var passes := 0
var fails := 0
var game
var data
var save


func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("FAIL: ", what)


func _initialize() -> void:
	_run.call_deferred()


func _open(god: String) -> void:
	if game != null:
		game.queue_free()
		await process_frame
	var script = load("res://scripts/game_3d.gd")
	if script == null or not script.can_instantiate():
		print("RESULT: 0 ok, 1 failures (game_3d.gd does not compile)")
		quit(1)
		await create_timer(9.0).timeout
	game = script.new(god, false, {}, "")
	game.probe_lock = true
	root.add_child(game)
	await process_frame
	game.rewards.luck.seed = 4242
	game.skip_intro()
	game.spells.next_upgrade_score = 1 << 30
	game.board.running = true
	if game.reward_ribbon == null:
		print("RESULT: %d ok, 1 failures (no ribbon)" % passes)
		quit(1)
		await create_timer(9.0).timeout
	game.count_back = false


func _wait(cond: Callable, sec := 6.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


## True once `cond` holds for 3 frames in a row (TRANS_BACK passes 1 before settling), limited to `sec` real seconds.
func _settled(cond: Callable, sec := 6.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	var held := 0
	while Time.get_ticks_msec() <= end:
		if cond.call():
			held += 1
			if held >= 3:
				return true
		else:
			held = 0
		await process_frame
	return false


func _relic(n: int, ids: Array, cursed := "") -> Dictionary:
	return {"kind": "relic", "n": n, "ids": ids, "cursed": cursed}


func _spell(n: int) -> Dictionary:
	return {"kind": "spell", "n": n, "ids": game.spells.order.slice(0, 3), "cursed": ""}


func _tap(board, p: Vector2, down := true, up := true) -> void:
	for on in [true, false]:
		if (on and not down) or (not on and not up):
			continue
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = on
		e.position = p - board._sheet.position
		board._on_input(e)


func _run() -> void:
	await process_frame
	data = root.get_node("Data")
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	root.get_node("Settings").values["reduce_motion"] = "off"
	root.get_node("Locale").apply("pt_BR")
	for god in ["ra", "anubis", "set"]:
		await _open(god)
		await _ribbon(god)
		if god == "ra":
			await _single()
			await _three()
			await _many()
		game.rewards.items.clear()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)


func _ribbon(god: String) -> void:
	var q = game.rewards
	var rb = game.reward_ribbon
	q.add(_relic(2, ["feather_of_maat", "hourglass", "golden_scarab"]))
	check(await _settled(func(): return rb.up() and rb._in == 1.0), god + ": the ribbon comes in")
	check(rb._tag.position.x >= 440.0 and rb._tag.position.y >= 120.0, god + ": under the phase card, on the right")
	check(rb._title.text == "Recompensa" and not rb._badge.visible, god + ": one reward has no count")
	q.add(_spell(5000))
	check(rb._title.text == "Recompensas" and rb._badge.visible, god + ": two are counted")
	for l in [rb._title, rb._sub]:
		var f: Font = l.get_theme_font("font")
		check(f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x <= rb._wide - 100.0, god + ": '%s' fits" % l.text)
	q.left = 0.01
	check(await _wait(func(): return q.showing == "drawn" and rb._shown == 0), god + ": the ribbon shows what was drawn")
	check(rb._title.text in [data.relic_name(q.prizes[0].id)], god + ": by its name (%s)" % rb._title.text)
	q.left = 0.4
	check(await _wait(func(): return rb._shown == 1), god + ": then the second")
	check(await _wait(func(): return not rb.up()), god + ": and leaves")
	check(await _wait(func(): return rb.drop == 0.0), god + ": the warnings of the waves go back up")


func _open_with(items: Array):
	game.rewards.items = []
	for it in items:
		game.rewards.add(it)
	await _wait(func(): return game.rewards.showing == "reward")
	check(game.rewards.tap(), "the tap opens the screen (%d)" % items.size())
	var b = game.reward_layer
	check(b != null and not game.board.running, "the run stops under it")
	check(await _wait(func(): return b.can_pick()), "the cards can be picked")
	return b


func _inside(b) -> void:
	var bad := []
	for row in b.rows:
		for c in row.cards:
			for l in c.body.find_children("*", "Label", true, false):
				if l.get_parent() != c.body:
					continue
				var f: Font = l.get_theme_font("font")
				var s: int = l.get_theme_font_size("font_size")
				var h: float = f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, l.size.x if l.autowrap_mode != 0 else -1, s).y
				if l.position.y + minf(h, 999.0) > c.box.size.y - 28.0 + 3.0 or s < 14:
					bad.append("%s (%d px)" % [l.text, s])
	check(bad.is_empty(), "every text stays on its card: %s" % [bad])


func _single() -> void:
	game.relics.clear()
	game._recompute_relic_mods()
	var b = await _open_with([_relic(2, ["feather_of_maat", "hourglass", "golden_scarab"])])
	_inside(b)
	var n: int = game.relics.size()
	_tap(b, b.rows[0].cards[1].rect.get_center())
	check(await _wait(func(): return game.reward_layer == null), "one reward: the pick is the way out")
	check(game.relics.size() == n + 1 and game.relics[-1] == "hourglass", "and it is taken")


func _three() -> void:
	for sid in game.spells.order:
		game.spells.spells[sid].level = 1
	game.relics.clear()
	game._recompute_relic_mods()
	var b = await _open_with([_relic(3, ["feather_of_maat", "khepresh_crown", "ankh_amulet"], "red_crown_of_set"), _spell(5000), _spell(10000)])
	_inside(b)
	check(b._reach == 0.0, "three rows fit on the sheet")
	for i in 3:
		for c in b.rows[i].cards:
			check(c.rect.end.y <= 1180.0, "row %d ends above the button" % i)
	_tap(b, b.GO.get_center())
	check(b.can_pick(), "the button sleeps until every row has its card")
	_tap(b, b.rows[0].cards[0].rect.get_center())
	_tap(b, b.rows[0].cards[3].rect.get_center())
	check(b.picks[0] == "red_crown_of_set" and b.rows[0].cards[3].sel and not b.rows[0].cards[0].sel, "a choice can be changed")
	var sid: String = game.spells.order[0]
	_tap(b, b.rows[1].cards[0].rect.get_center())
	check(b.rows[2].cards[0].lv == game.spells.get_level(sid) + 1, "the same spell in the next row already shows the level after")
	_tap(b, b.rows[2].cards[0].rect.get_center())
	check(b.complete(), "all chosen")
	var lv: int = game.spells.get_level(sid)
	_tap(b, b.GO.get_center())
	check(await _wait(func(): return game.reward_layer == null), "back to the game")
	check(game.spells.get_level(sid) == lv + 2 and game.relics[-1] == "red_crown_of_set" and game.rewards.items.is_empty(), "everything was applied at once")


func _many() -> void:
	game.relics.clear()
	game._recompute_relic_mods()
	var items := []
	for i in 5:
		items.append(_relic(4 + i, ["feather_of_maat", "papyrus_sandals", "papyrus_scroll"], "restless_sands" if i == 0 else ""))
	var b = await _open_with(items)
	_inside(b)
	check(b._reach > 0.0, "five rows scroll (%d px)" % int(b._reach))
	_tap(b, Vector2(360, 900), true, false)
	var m := InputEventMouseMotion.new()
	m.position = Vector2(360, 100) - b._sheet.position
	b._on_input(m)
	_tap(b, Vector2(360, 100), false, true)
	check(is_equal_approx(b._scroll, minf(800.0, b._reach)) and b.picks.count("") == 5, "a drag scrolls and picks nothing")
	var last: Rect2 = b.rows[4].cards[1].rect
	b._scroll_to(9999.0)
	check(last.end.y - b._scroll <= 1180.0, "the last row comes into sight")
	_tap(b, last.get_center() - Vector2(0, b._scroll))
	check(b.picks[4] == "papyrus_sandals", "and takes the tap where it is seen")
	for i in 4:
		b.pick(i, "feather_of_maat")
	b.confirm()
	check(await _wait(func(): return game.reward_layer == null), "five at once")
