extends SceneTree
## The choice of a spell upgrade or a relic (scripts/ui/choice_board.gd, creator 2026-12-22): it does not startle a player in the middle of a
## run, it cannot be taken by accident, a finger may change its mind, the pick does what the card says and gives the run back, every text fits and every sound of the kit is there.
## Run: godot --headless --path . -s res://tests/test_choice_board.gd -- --fresh

## choice_<part>.wav, frozen: the kit on the review page the creator has (docs/decisions.md §28). Another pick of his changes this table.
const KIT_MD5 := {
	"open": "a9709b797f94a301dc69125c51688a11",
	"god": "bba08d2899bfef4387236ab932600975",
	"title": "4529870c068d0b59674a64a7fd7c8c76",
	"card_1": "256ca813af65cb79e1b2534e3d4ea327",
	"card_2": "ace18f282ba288fe6b999f2754ede5b8",
	"card_3": "281fc71ca62aee9a2bc8b2368c77486f",
	"curse": "50e6b2f5b36ea52a5e492f6cb59dd50e",
	"touch": "15f4329d59cb929fe1e62e87aa24f09c",
	"back": "965d2e358a5428c83966b11a0b089519",
	"pick": "345aa128481b29b8b916b3ff7807e88d",
	"away": "0ad58d12b43b6360a3f3af1497de8bc5",
	"level": "0c4832794e7ab538a608f6c526eded7f",
	"close": "ab8a01a08537eedfc63ed571e6db4bf3",
}

var fails := 0
var passes := 0
var game
var settings
var data
var Board


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
	else:
		fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _open(god: String) -> void:
	if game != null:
		game.queue_free()
		await process_frame
	game = load("res://scripts/game_3d.gd").new(god, false, {}, "")
	game.probe_lock = true
	root.add_child(game)
	await process_frame
	game.skip_intro()
	game.spells.next_upgrade_score = 1 << 30
	game.board.running = true


func _finger(b, p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p - b._sheet.position
	b._on_input(e)


func _slide(b, p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p - b._sheet.position
	b._on_input(e)


## The clock of the board stops, and _step() moves it.
func _hold(b) -> void:
	b.set_process(false)
	for a in b._anims:
		a.tw.pause()


func _step(b, dt: float) -> void:
	for a in b._anims.duplicate():
		if a.tw.is_valid():
			a.tw.custom_step(dt)
	b._process(dt)


func _ready_(b) -> void:
	while not b.can_pick():
		await process_frame


func _run() -> void:
	await process_frame
	data = root.get_node("Data")
	settings = root.get_node("Settings")
	settings.values["reduce_motion"] = "off"
	Board = load("res://scripts/ui/choice_board.gd")
	root.get_node("Locale").apply("pt_BR")
	await _open("anubis")
	_kit()
	await _calm()
	await _lock()
	await _pick_spell()
	await _reduced()
	await _open("ra")
	await _pick_relic()
	await _texts()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _kit() -> void:
	var bad := []
	for n in KIT_MD5:
		if not game.sfx.has("choice_" + n) or FileAccess.get_md5("res://assets/audio/duat/choice_%s.wav" % n) != KIT_MD5[n]:
			bad.append(n)
		if load("res://scripts/sound_mix.gd").sfx_channel("choice_" + n) != "ui_cards":
			bad.append(n + " (slider)")
	check(bad.is_empty(), "kit: the game plays the sounds of the kit, on the slider of the cards %s" % [bad])


## The entrance over a live board (creator, 2026-12-23: it must not snap to the choice nor startle): the board darkens first, the sheet
## comes down slowly, nothing shakes or vibrates, and a finger that is still playing does not cut to the end.
## Its clock is stepped by hand, so that a slow computer does not change the answer.
func _calm() -> void:
	game._open_upgrade_modal(["mummy_path", "linen_wrap", "ankh_return"])
	var b = game.upgrade_layer
	var c: Vector2 = b.cards[1].rect.get_center()
	var tapped := false
	var cut := false
	var jump := 0.0
	var last := {"dusk": 0.0, "show": 0.0}
	var shook := 0.0
	var dark_first := false
	_hold(b)
	while b.t < b.LAY_AT + b.LAY:
		_step(b, 1.0 / 60.0)
		for k in last:
			var v: float = b._back.get_shader_parameter(k)
			jump = maxf(jump, (v - last[k]) * 60.0)
			last[k] = v
		dark_first = dark_first or last.dusk > 0.3 and last.show < 0.05
		shook = maxf(shook, b._shake)
		if tapped and b.t < 0.2:
			cut = cut or b._landed or last.show > 0.0
		elif b.t > 0.15 and not tapped:
			tapped = true
			_finger(b, c, true)
			_finger(b, c, false)
	check(dark_first, "calm: the board darkens before the sheet comes")
	check(jump < 5.0, "calm: nothing covers the board at once (%.1f of the way a second)" % jump)
	check(tapped and not cut and b.chosen < 0, "calm: a finger that is still playing cuts nothing short")
	while not b.can_pick():
		_step(b, 1.0 / 60.0)
		shook = maxf(shook, b._shake)
	check(shook == 0.0, "calm: the screen does not shake before the pick")
	check(b.t < 1.8, "calm: and it does not make the player wait long either (%.2f s)" % b.t)
	b.free()
	game.upgrade_layer = null
	game.choosing_upgrade = false


## The tap of a finger that was busy on the board takes nothing until the ink is dry.
func _lock() -> void:
	game.board.running = true
	game._open_upgrade_modal(["mummy_path", "linen_wrap", "ankh_return"])
	var b = game.upgrade_layer
	var c: Vector2 = b.cards[1].rect.get_center()
	check(game.choosing_upgrade and not game.board.running and is_equal_approx(Engine.time_scale, 1.0), "lock: the run is frozen")
	_hold(b)
	while b.t < b.LAY_AT + b.LAY + 0.02:
		_step(b, 1.0 / 60.0)
	var t0: float = b.t
	_finger(b, c, true)
	_finger(b, c, false)
	check(not b._landed and b.chosen < 0, "lock: a tap on the sheet hurries the cards, it takes none and does not cut")
	while not b._landed:
		_step(b, 1.0 / 60.0)
	check(b.t - t0 < 0.3, "lock: hurried, the cards are down in %.2f s" % (b.t - t0))
	_finger(b, c, true)
	_finger(b, c, false)
	b.choose(1)
	check(b.chosen < 0 and not b.can_pick(), "lock: nor does the next one, while the ink floods the emblems")
	t0 = b.t
	while not b.can_pick():
		_step(b, 1.0 / 60.0)
	check(b.t - t0 >= 0.25, "lock: the ink takes its time after a tap too (%.2f s)" % (b.t - t0))
	_finger(b, c, true)
	_slide(b, Vector2(360, 200))
	_finger(b, Vector2(360, 200), false)
	check(b.chosen < 0 and b.can_pick(), "lock: a finger that slides off the card takes nothing")
	_finger(b, Vector2(360, 200), true)
	_finger(b, Vector2(360, 200), false)
	check(b.chosen < 0, "lock: nor does a tap outside the cards")
	b.free()
	game.upgrade_layer = null
	game.choosing_upgrade = false


func _pick_spell() -> void:
	game.board.running = false
	game._open_upgrade_modal(["mummy_path", "linen_wrap", "ankh_return"])
	var b = game.upgrade_layer
	await _ready_(b)
	var c: Vector2 = b.cards[2].rect.get_center()
	_finger(b, c, true)
	_finger(b, c, false)
	_finger(b, b.cards[0].rect.get_center(), true)
	check(b.chosen == 2 and game.choosing_upgrade and game.spells.get_level("ankh_return") == 1, "spell: taken, and a second tap changes nothing")
	var t0 := Time.get_ticks_msec()
	await b.closed
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	check(took > 1.0 and took < 2.0, "spell: the run is back %.2f s after the pick" % took)
	check(game.spells.get_level("ankh_return") == 2 and game.spells.get_level("mummy_path") == 1, "spell: only the chosen one goes up")
	check(game.upgrade_layer == null and not game.choosing_upgrade and game.board.running, "spell: the run goes on")
	check(not b._sheet.visible and is_equal_approx(b._back.get_shader_parameter("lift"), 1.0), "spell: the sheet went away whole before the run went on")
	await create_timer(1.1).timeout
	check(not is_instance_valid(b), "spell: the board frees itself")


func _reduced() -> void:
	settings.values["reduce_motion"] = "on"
	game._open_upgrade_modal(["linen_wrap"])
	var b = game.upgrade_layer
	check(b._landed and b.cards[0].node.scale == Vector2.ONE and b.modulate.a < 0.2, "reduced motion: everything is in its place, and fades in")
	await _ready_(b)
	check(is_equal_approx(b.modulate.a, 1.0), "reduced motion: the fade is over before a card can be taken")
	b.choose(0)
	await b.closed
	check(is_zero_approx(b.modulate.a), "reduced motion: it fades out before the run goes on")
	check(game.spells.get_level("linen_wrap") == 2 and game.board.running, "reduced motion: the pick works the same")
	settings.values["reduce_motion"] = "off"


func _pick_relic() -> void:
	game.relics.clear()
	game._open_relic_modal(["red_crown_of_set", "golden_scarab", "feather_of_maat"])
	var b = game.relic_layer
	check(b.cards.map(func(c): return c.id) == ["golden_scarab", "feather_of_maat", "red_crown_of_set"], "relic: the cursed one lies under the others")
	var apart := true
	for i in b.cards.size():
		for k in i:
			apart = apart and not b.cards[i].rect.intersects(b.cards[k].rect)
	check(apart, "relic: no card covers another")
	await _ready_(b)
	b.choose(2)
	b.finish()
	check(game.relics == ["red_crown_of_set"] and game.relic_mods.get("score_mult", 0.0) > 0.0, "relic: the chosen one is worn %s" % [game.relics])
	check(game.relic_layer == null and game.board.running, "relic: the run goes on")


## Every spell at every level and every relic, in both languages and at every text size: nothing cut, nothing too small, nothing without a
## text or an emblem.
func _texts() -> void:
	var bad := []
	var n := 0
	for lang in ["en", "pt_BR"]:
		root.get_node("Locale").apply(lang)
		for size in [0, 2]:
			settings.values["text_size"] = size
			for god in ["ra", "anubis"]:
				await _open(god)
				for lv in [1, 2]:
					var ids: Array = game.spells.order
					for sid in ids:
						game.spells.spells[sid].level = lv
					for group in [ids.slice(0, 3), ids]:
						n += await _fits(Board.spells(game, group), "%s %d" % [lang, size], bad)
			var relics: Array = (data.RELICS + data.CURSED_RELICS).map(func(r): return r.id)
			while not relics.is_empty():
				var offer := relics.slice(0, 3)
				relics = relics.slice(3)
				n += await _fits(Board.relics(game, offer), "%s %d" % [lang, size], bad)
	settings.values["text_size"] = 1
	check(n > 400 and bad.is_empty(), "texts: all %d lines fit %s" % [n, bad])


func _fits(d: Dictionary, where: String, bad: Array) -> int:
	var b = Board.new()
	d.home = func(_id): return Vector2.ZERO
	game.hud.add_child(b)
	b.setup(game, d)
	b.finish()
	var labels: Array = b.find_children("*", "Label", true, false)
	for l: Label in labels:
		var f := l.get_theme_font("font")
		var px := l.get_theme_font_size("font_size")
		var ok: bool
		if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			ok = b.fits(f, l.text, px, l.size + Vector2.ONE, l.get_theme_constant("line_spacing"))
		else:
			ok = f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= l.size.x + 1.0
		if not ok or px < 19 or l.text == "" or l.text == l.text.to_upper() and "_" in l.text or l.text.begins_with("Spell_next") or l.text.begins_with("Relic_"):
			bad.append("%s: %s (%d px)" % [where, l.text, px])
	b.free()
	await process_frame
	return labels.size()
