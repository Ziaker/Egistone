extends Node
## A run of the daily event (GDD §8.2), child of game_3d while `daily`: the event it belongs to (it keeps its own even after
## noon), its stars, the ribbon that announces them, and what the pause and the results say about the event.

const DailyEvent = preload("res://scripts/modes/daily_event.gd")
const DailyBook = preload("res://scripts/modes/daily_book.gd")
const Kit = preload("res://scripts/ui/event_kit.gd")

const RIBBON_HOLD := 1.6                   # s the choices of the phase wait more, for the ribbon of the star
const RIBBON_STILL := 1.05
const RULES_X := 26.0                      # start of the run: the rules of the day, right above the 3-2-1
const RULES_W := 668.0
const RULES_TOP := 236.0                   # under the portrait, which stays at the top of the screen
const RULES_GAP := 6.0
const COUNT_R := 116.0                     # half of the 3-2-1, which is in the middle of the screen
const RULES_HOLD := 2.75                   # s they stay: they leave with the last number of the start
const STAR_ROW_Y := 944.0                  # results: the row of stars between the numbers and the buttons

var game
var event := {}
var ribbon_for := 0                        # star waiting for the phase banner to leave


func setup(p_game, resume: Dictionary) -> void:
	game = p_game
	var saved := DailyBook.event_of(resume)
	var id := saved if saved > 0 else int(game.event_id)   # noon may pass behind the loading picture: the event asked for
	event = DailyEvent.for_id(id) if id > 0 else DailyEvent.current()
	game.board_seed = int(event.seed)
	if game.event_mods.is_empty():
		game.event_mods = event.mods
	if String(event.boss) != "":
		game.stage = DailyEvent.fight_stage(event)
		game.phase = DailyEvent.BOSS_LEVEL
	var dice: Array = resume.event.get("dice", []) if saved > 0 else []
	Data.waves_dice(dice if dice.size() >= 2 else [str(event.seed)])


## A new run is on the screen: from here the attempt is spent, and the run is on disk to be resumed.
func begin() -> void:
	if game.probe_lock:
		return
	DailyBook.spend(int(event.id))
	game._save_run()


func to_dict() -> Dictionary:
	return {"id": int(event.id), "dice": Data.waves_dice()}


# ---------------- start ----------------

## While the 3-2-1 counts and the stack waits, the rules of the day lie over the empty top of the well: the same torn papers of
## the screen of the event, name and one line. They leave before the first move; the pause keeps them.
func announce_rules() -> void:
	if game.game_over or game.paused or game.choosing_upgrade or game.event_mods.is_empty():
		return
	var still := Settings.reduce_motion()
	var w := RULES_W - 128.0
	var foot: float = game.get_viewport().get_visible_rect().size.y * 0.5 - COUNT_R - game.layout_y
	var lines := []
	var total := 0.0
	var k := Ui.fs(100) / 100.0
	# [name, line]: smaller lines when three rules need two each; larger text goes back to the size of the normal one before it
	# loses the line
	for px in [[30, 21], [30, 19], [roundi(30.0 / k), roundi(21.0 / k)], [roundi(30.0 / k), floori(19.0 / k)], [30, 0]]:
		lines = game.event_mods.map(func(id):
			var nh := Kit.text_h(Kit.mod_name(id), px[0], "head", w)
			var dh := Kit.text_h(Kit.mod_desc(id, String(event.boss) != ""), px[1], "body", w) if px[1] > 0 else 0.0
			return [int(id), nh, dh, maxf(76.0, nh + dh + 14.0), px])
		total = lines.reduce(func(sum, l): return sum + float(l[3]) + RULES_GAP, 0.0)
		if foot - total >= RULES_TOP + game.safe_top - game.layout_y:   # the papers go down with the board
			break
	var y := foot - total
	for i in lines.size():
		var m: int = lines[i][0]
		var nh: float = lines[i][1]
		var dh: float = lines[i][2]
		var h: float = lines[i][3]
		var q := Kit.paper(game.callouts, Rect2(RULES_X, y, RULES_W, h), Kit.PAPER_COL, 2.0 + i * 3.1, [-1.0, 0.8, -0.6][i % 3], {"hatch": 0.35, "ghost": 0.55, "cast": 0.55})
		q.set_meta("event_rule", m)
		var o := Vector2(Kit.PAD, Kit.PAD)
		Kit.stamp(q, Rect2(o + Vector2(16, (h - 68.0) * 0.5), Vector2(72, 68)), m, [-3.0, 2.5, -2.0][i % 3])
		var top := (h - nh - dh) * 0.5
		Kit.label(q, Kit.mod_name(m), int(lines[i][4][0]), "head", Nilo.BROWN, Rect2(o.x + 108, o.y + top - 2.0, w, nh))
		if dh > 0.0:
			Kit.label(q, Kit.mod_desc(m, String(event.boss) != ""), int(lines[i][4][1]), "body", Nilo.BROWN, Rect2(o.x + 108, o.y + top + nh - 2.0, w, dh), HORIZONTAL_ALIGNMENT_LEFT, true)
		StoneUi.drop(q, 0.09 * i)
		y += h + RULES_GAP
		var out := q.create_tween().set_ignore_time_scale(true)
		out.tween_interval(RULES_HOLD + 0.05 * i)
		if still:
			out.tween_property(q, "modulate:a", 0.0, 0.15)
		else:
			out.tween_property(q, "position:x", -820.0, 0.25).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		out.tween_callback(q.queue_free)


# ---------------- stars ----------------

func on_phase() -> void:
	if String(event.boss) != "":
		return
	var n := DailyEvent.stars_for_phase(game.phase)
	if DailyBook.award(event, n) <= 0:
		return
	ribbon_for = n
	game.phase_hold += RIBBON_HOLD
	Achievements.check()


func _process(_delta: float) -> void:
	# the clock of the phase banner: it stops with the pause and the ribbon comes when the banner has been read
	if ribbon_for > 0 and not game.paused and game.phase_hold <= RIBBON_HOLD:
		_ribbon(ribbon_for)
		ribbon_for = 0


## "First star!": the gold ribbon of the notices with the struck star of the results landing on its end.
func _ribbon(n: int) -> void:
	game.banner_left = RIBBON_HOLD   # no wave and no other ribbon over it
	game._callouts_give_way(game.CALLOUT_UNDER_Y)
	var still := Settings.reduce_motion()
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_meta("banner", game.CALLOUT_UNDER_Y)
	root.set_meta("event_star", n)
	root.size = Vector2(720, 130)
	root.position = Vector2(0 if still else 300, 228)
	root.pivot_offset = Vector2(360, 65)
	root.rotation = -0.075
	game.callouts.add_child(root)
	var slab := StoneUi.panel("gold", Vector2(-30, 10), Vector2(780, 110))
	root.add_child(slab)
	var text := tr("EVENT_STAR_%d" % n)
	var l: Label = game._font_label(text, 46, StoneUi.ENGRAVE, "num")
	StoneUi.fit(l, 460)
	l.position = Vector2(196, 10)
	l.size = Vector2(480, 110)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(l)
	var star := Kit.star(root, Vector2(116, 62), 56.0, true, float(n) * 1.7)
	var mat: ShaderMaterial = star.material
	root.modulate.a = 0.0
	var tw := root.create_tween().set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(root, "modulate:a", 1.0, 0.1)
	if still:
		game._sfx("res_star_%d" % n)
	else:
		tw.tween_property(root, "position:x", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		star.modulate.a = 0.0
		star.scale = Vector2(1.9, 1.9)
		star.rotation_degrees = -28.0
		var hit := root.create_tween().set_ignore_time_scale(true)
		hit.tween_interval(0.16)
		hit.tween_property(star, "modulate:a", 1.0, 0.03)
		hit.tween_property(star, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
		hit.parallel().tween_property(star, "rotation_degrees", -7.0, 0.16)
		hit.tween_callback(func() -> void:
			game._sfx("res_star_%d" % n)
			game._shake(0.10 + 0.05 * n)
			Settings.haptic(24 + 10 * n, 0.5))
		hit.tween_method(func(v: float) -> void: mat.set_shader_parameter("flash", v), float({"normal": 1.0, "reduced": 0.35}.get(Settings.flash_mode(), 0.0)), 0.0, 0.30)
		hit.tween_method(func(v: float) -> void: mat.set_shader_parameter("glint", v), -0.2, 1.2, 0.45)
	tw.chain().tween_interval(RIBBON_STILL)
	if still:
		tw.chain().tween_property(root, "modulate:a", 0.0, 0.15)
	else:
		tw.chain().tween_property(root, "position:x", -800.0, 0.25).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(root.queue_free)


# ---------------- the fight of a boss day ----------------

func fight_won() -> void:
	game.game_over = true
	Engine.time_scale = 1.0
	game._portrait_trigger_emotion("victory", 0.0, true)
	game._end_sequence()
	game._end_aim_ui()
	game.board.running = false
	var secs: float = game.boss.win_time if game.boss != null else game.run_time
	var stars := Journey.stars_for(game.stage, secs, 0)
	DailyBook.award(event, stars, secs)
	game._finalize_run()
	game._shake(0.6)
	Settings.haptic(80, 0.7)
	game._open_results()
	var poster = game._poster("won", {"title": tr("EVENT_BOSS_WON"), "goal": Journey.goal_text(game.stage), "stars": stars,
		"conds": DailyEvent.star_texts(event), "stats": [[tr("OVER_STAT_TIME"), Journey.clock(secs), false, -1],
			[tr("OVER_STAT_POINTS"), StoneUi.group(game.score), false, game.score],
			[tr("OVER_STAT_GOLD"), "+%s" % StoneUi.group(game.run_gold), true, game.run_gold]]})
	_buttons(poster)


func fight_lost() -> void:
	game.game_over = true
	Engine.time_scale = 1.0
	game._portrait_trigger_emotion("defeat", 0.0, true)
	game._end_sequence()
	game._end_aim_ui()
	game.board.running = false
	game._finalize_run()
	game._shake(1.0)
	game._sfx("gameover", 1.0, 0.0)
	game._open_results()
	var poster = game._poster("lost", {"title": tr("STAGE_LOST"), "goal": Journey.goal_text(game.stage),
		"progress": float(game._goal_value()) / maxi(1, game._goal_target()), "progress_text": tr("STAGE_PROGRESS") % game._goal_progress_text()})
	_buttons(poster)


# ---------------- results ----------------

## The end of a normal event under the poster of an Endless run: its three stars, then what can be done with it.
func finish_poster(poster) -> void:
	star_row(poster)
	_buttons(poster)


## What each star asks beside the star, in one line; the ones of the event are gold, whichever attempt won them.
func star_row(poster) -> void:
	var have := DailyBook.stars(int(event.id))
	var texts := DailyEvent.star_texts(event)
	for i in 3:
		var box := Control.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.size = Vector2(212, 80)
		box.position = Vector2(42 + 212 * i, STAR_ROW_Y - 40)
		box.pivot_offset = Vector2(44, 40)
		box.set_meta("event_star_row", i < have)
		game.results.add_child(box)
		Kit.star(box, Vector2(44, 40), 27.0, i < have, float(i) * 1.7)
		var l := Kit.label(box, texts[i], 29, "num", poster.GOLD if i < have else poster.DULL, Rect2(94, 14, 114, 52))
		l.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.06, 0.75))
		l.add_theme_constant_override("shadow_offset_y", 3)
		box.visible = false
		poster.when(1.0 + 0.12 * i, func() -> void:
			box.visible = true
			StoneUi.flip(box))


func _buttons(poster) -> void:
	var id := int(event.id)
	var main_r := Rect2(96, 1002, 528, 116)
	var left := DailyBook.left(id)
	if not DailyEvent.is_open(id):
		game._result_button(poster, tr("EVENT_NEW"), "lapis", 40, main_r, func(): game.open_event.emit())
	elif left > 0:
		game._result_button(poster, tr("EVENT_AGAIN") % left, "lapis", 40, main_r, _again)
	else:
		game._result_button(poster, tr("EVENT_AD"), "gold", 36, main_r, func(): game.RunRewards.watch(game, func():
			DailyBook.add_attempt(int(DailyEvent.current().id))   # noon during the ad: the attempt is of the event that opened
			_again()))
	game._result_button(poster, tr("OVER_MENU"), "sand", 34, Rect2(192, 1140, 336, 100), func(): game.back_to_menu.emit())


## Noon may have passed since the buttons were drawn: nobody starts an event whose rules were never on the screen.
func _again() -> void:
	if DailyEvent.is_open(int(event.id)):
		game.play_again.emit(game.god_id, true)
	else:
		game.open_event.emit()


# ---------------- pause ----------------

## The pause sheet of the event: the portrait steps aside and the rules of the day are written under the title. Changes the
## Restart item (it costs an attempt) and returns where the buttons start and their step.
func fit_pause(sheet: Control, title: Label, items: Array) -> Vector2:
	const HEAD := 190.0
	const GOAL_H := 134.0                  # the goal and the stars of a stage (stage_goal.gd)
	const TALLEST := 1232.0
	var step := 106.0
	var head: Control = sheet.get_child(0)
	var col := Rect2(118, 0, 500, 0)
	var rows := []
	var total := 0.0
	for m in game.event_mods:
		var nh := Kit.text_h(Kit.mod_name(m), 27, "head", col.size.x)
		var dh := Kit.text_h(Kit.mod_desc(m, String(event.boss) != ""), 20, "body", col.size.x)
		rows.append([m, nh, dh, maxf(74.0, nh + dh + 12.0)])
		total += float(rows[-1][3])
	var goal := GOAL_H if String(event.boss) != "" and game.goal_ui != null else 0.0
	var h := HEAD + goal + total + 24.0 + step * 4 + 92.0 + 40.0
	if h > TALLEST:                        # extra large text: the buttons come closer
		step -= (h - TALLEST) / 4.0
		h = TALLEST
	sheet.size.y = h
	sheet.position.y = maxf(24.0, 632.0 - h * 0.5)
	head.scale = Vector2.ONE * 0.66
	head.position = Vector2(44, 30)
	title.position = Vector2(186, 46)
	title.size = Vector2(420, 90)
	StoneUi.fit(title, 420)
	var n := _attempts()                   # what the number of Restart counts
	var left := Kit.label(sheet, tr("EVENT_LEFT_NONE") if n <= 0 else (tr("EVENT_LEFT_ONE") if n == 1 else tr("EVENT_LEFT") % n), 24, "num", Nilo.RULE,
		Rect2(186, 133, 420, 36), HORIZONTAL_ALIGNMENT_CENTER)
	if goal > 0.0:
		game.goal_ui.pause_lines(sheet, HEAD - 6.0)
	var y := HEAD + goal
	for r in rows:
		Kit.stamp(sheet, Rect2(38, y + 4, 62, 62), r[0], -3.0 if int(r[0]) % 2 == 0 else 2.5)
		Kit.label(sheet, Kit.mod_name(r[0]), 27, "head", Nilo.BROWN, Rect2(118, y, 500, r[1]))
		Kit.label(sheet, Kit.mod_desc(r[0], String(event.boss) != ""), 20, "body", Color(Nilo.BROWN, 0.88), Rect2(118, y + r[1] - 2.0, 500, r[2]), HORIZONTAL_ALIGNMENT_LEFT, true)
		y += float(r[3])
	items[1][0] = tr("EVENT_PAUSE_RESTART") % _attempts()
	items[1][2] = func() -> void:
		if not can_restart():      # noon passed with the pause open: this run goes on, but it cannot start over
			var off: Button = sheet.get_parent().find_children("*", "Button", true, false)[1]
			off.text = tr("EVENT_PAUSE_RESTART") % 0
			off.disabled = true
			left.text = tr("EVENT_LEFT_NONE")
			return
		Engine.time_scale = 1.0
		game._finalize_run()
		game.play_again.emit(game.god_id, true)
	return Vector2(sheet.position.y + y + 24.0, step)


## Attempts of this event a restart can use.
func _attempts() -> int:
	return DailyBook.left(int(event.id)) if DailyEvent.is_open(int(event.id)) else 0


func can_restart() -> bool:
	return _attempts() > 0
