extends SceneTree
## The goal of a Journey stage is said while it is played (2026-12-22): a ribbon at the start that leaves with the 3-2-1, the
## words, the numbers and the stone of the goal card, and the goal with its stars on the pause sheet. In both languages.
## Run: godot --headless --path . -s res://tests/test_goal_visible.gd -- --fresh

const DT := 1.0 / 30.0
const WANT := {
	"pt_BR": {"ra_1": ["Pontos", "FAÇA 1.500 PONTOS", "0 / 1.500"], "ra_2": ["Sóis", "LIMPE 15 SÓIS", "0 / 15"],
		"anubis_2": ["Pirâmides", "LIMPE 18 PIRÂMIDES", "0 / 18"], "ra_3": ["Correntes", "FAÇA 3 CORRENTES", "0 / 3"],
		"ra_trial": ["Sobreviva", "SOBREVIVA 1:00", "0:00 / 1:00"], "boss": ["Vença Anúbis", "VENÇA ANÚBIS", "0 / 4.000"]},
	"en": {"ra_1": ["Points", "SCORE 1,500 POINTS", "0 / 1,500"], "ra_2": ["Suns", "CLEAR 15 SUNS", "0 / 15"],
		"anubis_2": ["Pyramids", "CLEAR 18 PYRAMIDS", "0 / 18"], "ra_3": ["Chains", "MAKE 3 CHAINS", "0 / 3"],
		"ra_trial": ["Survive", "SURVIVE 1:00", "0:00 / 1:00"], "boss": ["Beat Anubis", "DEFEAT ANUBIS", "0 / 4,000"]},
}

var passes := 0
var fails := 0
var J
var Goal


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(150.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _game(id: String):
	J.boss_trials = id == "boss"
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "ra_trial" if id == "boss" else id)
	g.probe_lock = true
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.goal_ui != null:
		g.goal_ui.set_process(false)
	return g


func _ribbon(g) -> String:
	for c in g.callouts.get_children():
		if c.has_meta("banner") and not c.is_queued_for_deletion():
			return c.find_children("*", "Label", true, false)[0].text
	return ""


func _width(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


func _run() -> void:
	await process_frame
	J = load("res://scripts/journey.gd")
	Goal = load("res://scripts/ui/stage_goal.gd")
	var st: Node = root.get_node("Settings")
	for lang in WANT:
		_lang(lang)
		for size in [0, 2]:
			st.set_value("text_size", size)
			for id in WANT[lang]:
				_test_stage(lang, id, WANT[lang][id], size)
	st.set_value("text_size", 0)
	_test_ribbon_life()
	_test_symbols()
	_test_late_stars()
	var free_run = _game("")
	check(free_run.goal_ui == null and free_run.phase_lbl.visible == false, "a free run has no goal")
	free_run.free()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)


func _lang(id: String) -> void:
	TranslationServer.set_locale(id)


func _test_stage(lang: String, id: String, want: Array, size: int) -> void:
	var tag := "%s %s size %d: " % [lang, id, size]
	var g = _game(id)
	g.skip_intro()
	g._process(DT)
	g.goal_ui._process(DT)
	check(g.phase_cap.text == want[0], tag + "caption %s (%s)" % [want[0], g.phase_cap.text])
	check(g.phase_lbl.text == want[2], tag + "numbers %s (%s)" % [want[2], g.phase_lbl.text])
	check(_ribbon(g) == want[1], tag + "ribbon %s (%s)" % [want[1], _ribbon(g)])
	var full: String = {"score": "1.500 / 1.500", "boss": "4.000 / 4.000", "survive": "1:00 / 1:00"}.get(String(g.stage.goal.type), "")
	if full != "":
		g.phase_lbl.text = full
		Goal.fit_line(g.phase_lbl, Goal.NUM_SIZE)
	for l in [g.phase_cap, g.phase_lbl]:
		check(_width(l) <= l.size.x and l.get_theme_font_size("font_size") >= 16, tag + "%s fits the card at %d px" % [l.text, l.get_theme_font_size("font_size")])
	if Goal.stone_of(g.stage) >= 0:
		var box: Rect2 = Goal.STONE.grow(2.0)
		check(not box.intersects(Rect2(g.phase_cap.position, g.phase_cap.size)), tag + "the stone is beside the caption")
		var left: float = g.phase_lbl.position.x + g.phase_lbl.size.x - _width(g.phase_lbl)
		check(left > box.end.x, tag + "and never over the numbers")
	g._toggle_pause()
	var sheet: Control = g.pause_layer.get_child(1)
	var goal: Label = sheet.get_node("Goal")
	check(goal.text == J.goal_text(g.stage) and _width(goal) <= goal.size.x, tag + "the pause says the goal")
	var conds: Array = J.star_texts(g.stage).filter(func(c): return c != "")
	for i in conds.size():
		var l: Label = sheet.get_node("Star%d" % i)
		check(l.text == conds[i] and _width(l) <= l.size.x, tag + "star %d: %s" % [i + 1, l.text])
		check(120.0 + l.position.y + l.size.y <= 498.0, tag + "above the buttons")
	g.free()


func _test_ribbon_life() -> void:
	var g = _game("ra_2")
	g.goal_ui._process(DT)
	check(_ribbon(g) == "", "nothing before the goal card lands")
	g.intro_ctrl.t = 1.3
	g.goal_ui._process(DT)
	check(_ribbon(g) != "", "the ribbon comes in at the end of the entrance")
	g.skip_intro()
	g.counting = true
	for i in 90:
		g.goal_ui._process(DT)
	check(is_instance_valid(g.goal_ui.ribbon), "it stays during the whole 3-2-1")
	g.counting = false
	g.goal_ui._process(DT)
	check(g.goal_ui.ribbon == null, "it leaves when the board starts")
	g.goal_ui._process(DT)
	check(g.goal_ui.shown and g.goal_ui.ribbon == null, "and is said once")
	g.free()


func _test_symbols() -> void:
	for lang in ["pt_BR", "en"]:
		_lang(lang)
		var g = _game("ra_2")
		g.skip_intro()
		g.stage = g.stage.duplicate(true)
		for s in 6:
			g.stage.goal.symbol = s
			g._process(DT)
			check(not g.phase_cap.text.begins_with("GOAL_") and _width(g.phase_cap) <= g.phase_cap.size.x and g.phase_cap.get_theme_font_size("font_size") >= 16,
				"%s: %s fits (%d px)" % [lang, g.phase_cap.text, g.phase_cap.get_theme_font_size("font_size")])
			check(Goal.stone_of(g.stage) == s, "stone %d" % s)
		g.free()
	_lang("pt_BR")


## The pause shows what is still possible: a star whose time has passed is dull.
func _test_late_stars() -> void:
	var g = _game("ra_1")
	g.skip_intro()
	g.run_time = 100.0
	g._toggle_pause()
	var sheet: Control = g.pause_layer.get_child(1)
	check(sheet.get_node("Star1").get_theme_color("font_color") != Goal.DULL, "1:40: two stars are still possible")
	check(sheet.get_node("Star2").get_theme_color("font_color") == Goal.DULL, "1:40: the third is gone")
	g.free()
