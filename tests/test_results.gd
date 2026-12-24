extends SceneTree
## Results poster (scripts/ui/results_board.gd, creator 2026-12-22): what each star asks and the rule agree, the three screens
## show their content at rest, a tap skips the show, the record is celebrated only when it falls, nothing covers a line of text.
## Run: godot --headless --path . -s res://tests/test_results.gd -- --fresh

## res_<part>.wav, frozen: kit C "Harpa do Nilo", the creator's pick (2026-12-22).
const KIT_MD5 := {
	"slam": "8d03154b90e992b9b37c9a2a38d7d035",
	"title": "c333b0d864b47c84d299bac1afddee97",
	"star_1": "eb8626040cbe48c4cc2f9a72942d9554",
	"star_2": "735503268deb882a8f5f0e1eb7578aed",
	"star_3": "21db204386f113c53eb2840ce67185b9",
	"count_0": "691e49dd0245054680fcbbd5c6b81a1f",
	"count_1": "03ab4e9aabbffa0052d6a0403e512a60",
	"count_2": "d3ec7acede057b61d6bbd1c0a7ae3d05",
	"pass": "257aba3edb88ef40cfbdcb4bd6427f43",
	"record": "f2efc2f9274ee2cec5d77a96c14113d2",
	"freed": "123674edfd4c1c3a5d749438c14efe25",
	"gold_0": "a55b6fd10bd7700229bafb27910a46ca",
	"gold_1": "f3e24c16b3faa725b6241e83294999c2",
	"gold_2": "d58c4e4c356609bb08aad5ed903a6c26",
	"coin": "35400970b56176d7bed6de3e0efbfb4f",
	"sand": "d982cdd0727c17a20eb8988dfe4e2ba3",
}

var Poster                                 # by path: both need the autoloads
var J
var fails := 0
var passes := 0
var game


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _open(god: String, stage: String) -> void:
	if game != null:
		game.queue_free()
	game = load("res://scripts/game_3d.gd").new(god, false, {}, stage)
	game.probe_lock = true
	root.add_child(game)
	for i in 3:
		await process_frame
	game.skip_intro()
	for i in 3:
		await process_frame
	game.board.running = false
	game.game_over = true


func _poster():
	for n in game.results.get_children():
		if n.get_script() == Poster:
			return n
	return null


func _seen(l: Label) -> bool:
	return l.is_visible_in_tree() and l.text != "" and l.modulate.a * l.get_parent().modulate.a > 0.5


func _texts() -> Array:
	return game.results.find_children("*", "Label", true, false).filter(_seen).map(func(l): return l.text)


func _label(text: String) -> Label:
	for l in game.results.find_children("*", "Label", true, false):
		if l.text == text:
			return l
	return null


## The line of letters of a label, in the results' own space (the sheets lean a few degrees).
func _line(l: Label) -> Rect2:
	var w: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	var xf: Transform2D = game.results.get_global_transform().affine_inverse() * l.get_global_transform()
	var r := Rect2(l.size.x * 0.5 - w * 0.5, l.size.y * 0.24, w, l.size.y * 0.52)
	var b := Rect2(xf * r.position, Vector2.ZERO)
	for c in [Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		b = b.expand(xf * c)
	return b


func _no_overlap(what: String) -> void:
	var ls := []
	for l in game.results.find_children("*", "Label", true, false):
		if _seen(l):
			ls.append(l)
	var bad := ""
	for i in ls.size():
		var a := _line(ls[i])
		if a.position.x < 0.0 or a.end.x > 720.0:
			bad += " %s leaves the screen" % ls[i].text
		for k in range(i + 1, ls.size()):
			if a.intersects(_line(ls[k])):
				bad += " %s / %s" % [ls[i].text, ls[k].text]
	check(bad == "", "%s: no line covers another%s" % [what, bad])


func _run() -> void:
	await process_frame
	J = load("res://scripts/journey.gd")
	Poster = load("res://scripts/ui/results_board.gd")
	var settings = root.get_node("Settings")
	settings.values["reduce_motion"] = "off"
	root.get_node("Locale").apply("pt_BR")
	_rules()
	await _won()
	await _lost()
	await _over()
	await _gold_count()
	await _open("ra", "")
	_kit()
	for size in [0, 2]:
		settings.values["text_size"] = size
		for lang in ["pt_BR", "en"]:
			root.get_node("Locale").apply(lang)
			await _fits("%s, text size %d" % [lang, size])
	settings.values["text_size"] = 0
	root.get_node("Locale").apply("pt_BR")
	await _still()
	game.queue_free()
	await process_frame
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _rules() -> void:
	check(J.clock(72.0) == "1:12" and J.clock(90.0) == "1:30" and J.clock(90.4) == "1:31" and J.clock(5.0) == "0:05", "clock: whole seconds, never under a limit that was missed")
	var ok := true
	for st in J.stages():
		var t: Array = J.star_texts(st)
		ok = ok and t.size() == 3 and t[0] == "Vencer"
		if st.goal.type == "survive":
			var n := int(st.goal.scales)
			ok = ok and t[1] == "%d rochas" % n and t[2] == "%d rochas" % (2 * n)
			ok = ok and J.stars_for(st, 0.0, n - 1) == 1 and J.stars_for(st, 0.0, n) == 2 and J.stars_for(st, 0.0, 2 * n) == 3
		else:
			ok = ok and t[1] == "Até " + J.clock(float(st.par) * 1.5) and t[2] == "Até " + J.clock(float(st.par))
			ok = ok and J.stars_for(st, float(st.par), 0) == 3 and J.stars_for(st, float(st.par) + 0.1, 0) == 2 and J.stars_for(st, float(st.par) * 1.5 + 0.1, 0) == 1
	check(ok, "stars: every stage says exactly what its rule asks")
	J.boss_trials = true
	var boss: Array = J.star_texts(J.stage("ra_trial"))
	check(boss == ["Vencer", "Até 3:45", "Até 2:30"], "stars: Ra's Trial shows its par times %s" % [boss])
	var boss_nopar: Array = J.star_texts({"goal": {"type": "boss", "boss": "anubis", "target": 4000}, "par": 0.0})
	check(boss_nopar == ["Vencer", "", ""], "stars: a boss without times names only the first one %s" % [boss_nopar])
	J.boss_trials = false


func _won() -> void:
	await _open("ra", "ra_trial")
	game.score = 6480
	game.scales_run = 5
	game._show_stage_won(2, 100, true)
	var p = _poster()
	check(p.stars_shown() == Vector2i(2, 3), "won: 2 of 3 stars")
	await process_frame
	check(p._stars[0].node.scale.x < 0.5 and p._stars[2].node.scale.x < 0.5, "won: no star before its entrance")
	var next: Button = null
	for b in game.results.find_children("*", "Button", true, false):
		if b.text == "Próxima fase":
			next = b
	check(next != null and not next.visible, "won: the buttons wait for the picture")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	p._gui_input(tap)
	check(p.landed, "won: a tap lands everything")
	var t := _texts()
	for s in ["Fase concluída", "Sobreviva 60 s aos ataques de Apep", "Vencer", "4 rochas", "8 rochas", "Rochas quebradas", "5", "Pontos", "6.480", "Ouro", "+100", "ANÚBIS ESTÁ LIVRE!"]:
		check(s in t, "won: shows %s" % s)
	check(p._stars[1].mat.get_shader_parameter("won") == 1.0 and p._stars[2].mat.get_shader_parameter("won") == 0.0
		and is_equal_approx(p._stars[0].node.scale.x, 1.0) and p._stars[0].mat.get_shader_parameter("flash") == 0.0, "won: 2 stars of gold, the third empty, all at rest")
	_no_overlap("won")
	var mid: Rect2 = Rect2(Poster.STARS_AT[1] - Vector2(20, Poster.STARS_R[1] + 16.0), Vector2(40, 40))
	check(_line(_label("Sobreviva 60 s aos ataques de Apep")).end.y <= mid.position.y, "won: the middle star does not cover the goal")
	check(next.visible, "won: the buttons come at once with the tap")
	# a god without reaction art: the poster stands without a portrait
	await _open("ra", "ra_1")
	game.god_id = "isis"
	game._show_stage_won(1, 20, false)
	_poster().finish()
	check("Fase concluída" in _texts(), "won: a god without that art does not break it")


func _lost() -> void:
	await _open("ra", "ra_2")
	game.stage_symbols = 10
	game._show_stage_lost()
	_poster().finish()
	var t := _texts()
	for s in ["As areias venceram", "Destrua 15 blocos de Sol de Rá", "Progresso: 10 / 15"]:
		check(s in t, "lost: shows %s" % s)
	_no_overlap("lost")


func _over() -> void:
	for c in [[12840, 9950, true], [7420, 9950, false], [300, 0, true], [9950, 9950, false]]:
		await _open("anubis", "")
		game.score = c[0]
		game.prev_best = c[1]
		game.chain_peak = 4
		game.phase = 6
		game.run_gold = 87
		game._show_results()
		var p = _poster()
		await process_frame
		check(not ("NOVO RECORDE!" in _texts()), "over %d / %d: no spoiler while it counts" % [c[0], c[1]])
		p.finish()
		var t := _texts()
		check(StoneUi_group(c[0]) in t and "×4" in t and "VI" in t and "+87" in t, "over %d / %d: score, chain, phase and gold" % [c[0], c[1]])
		check(("NOVO RECORDE!" in t) == c[2] and ("Recorde: %s" % StoneUi_group(c[1]) in t) != c[2], "over %d / %d: the record %s" % [c[0], c[1], "falls" if c[2] else "stands"])
		_no_overlap("over %d" % c[0])
	# the same, left to run on its own
	await _open("ra", "")
	game.score = 12840
	game.prev_best = 9950
	game._show_results()
	await _wait(5.2)
	var u := _texts()
	check("12.840" in u and "NOVO RECORDE!" in u and _poster().landed, "over: it ends the same without a tap")


## Below the record the number is cream; from the first point above it, gold (creator, 2026-12-22), before the party starts.
func _gold_count() -> void:
	check(absf(Poster.rise_time(10000, 9999) - 0.36) < 0.01, "rise: a record beaten by a hair takes 0.36 s")
	check(is_equal_approx(Poster.rise_time(15000, 10000), 1.18) and Poster.rise_time(20000, 10000) == 2.0 and Poster.rise_time(900000, 10000) == 2.0, "rise: it grows with the difference, 2 s at most")
	await _open("ra", "")
	game.score = 20000
	game.prev_best = 10000
	for n in ["count_0", "count_1", "count_2", "gold_0", "gold_1", "gold_2", "pass", "record"]:
		game.sfx["res_" + n] = AudioStreamWAV.new()
	game.sfx_last.clear()
	game._show_results()
	var p = _poster()
	var num: Label = null
	for l in p.find_children("*", "Label", true, false):
		if l.text == "0":
			num = l
	var wrong := 0
	var cream := 0
	var gold := 0
	var early := false
	while num != null and not p.landed and gold + cream < 2000:
		await process_frame
		var n := int(num.text.replace(".", ""))
		var is_gold: bool = num.get_theme_color("font_color") == Poster.GOLD
		if n < 10000 and is_gold or n > 10000 and not is_gold:
			wrong += 1
		cream += 1 if n > 0 and n < 10000 else 0
		gold += 1 if n > 10000 and n < 20000 else 0
		early = early or (n < 20000 and game.sfx_last.has("res_record"))
	check(num != null and wrong == 0 and cream > 5 and gold > 5, "gold: the number changes colour as it passes the record (%d cream, %d gold, %d wrong)" % [cream, gold, wrong])
	check(not early and game.sfx_last.has("res_record") and game.sfx_last.has("res_pass"), "gold: the pass sounds at the record, the party only at the end")
	check([0, 1, 2].any(func(i): return game.sfx_last.has("res_count_%d" % i)) and [0, 1, 2].any(func(i): return game.sfx_last.has("res_gold_%d" % i)), "gold: the ticks change with the colour")
	# skipped in the middle: gold at the end, and no burst of ticks
	await _open("ra", "")
	game.score = 20000
	game.prev_best = 10000
	for n in ["count_0", "count_1", "count_2", "gold_0", "gold_1", "gold_2", "pass", "record"]:
		game.sfx["res_" + n] = AudioStreamWAV.new()
	game.sfx_last.clear()
	game._show_results()
	await process_frame
	_poster().finish()
	check(_label("20.000").get_theme_color("font_color") == Poster.GOLD, "gold: skipped, the number is gold")
	check(game.sfx_last.keys().filter(func(k): return String(k).begins_with("res_")) == ["res_record"], "gold: skipped, only the record sounds %s" % [game.sfx_last.keys()])


## Every sound the poster asks for is in the game, is the kit the creator picked (C), and is on the slider of the results.
func _kit() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/ui/results_board.gd")
	var parts := {}
	for m in RegEx.create_from_string(r'"res_([a-z]+)"').search_all(src):
		parts[m.get_string(1)] = true
	for n in ["star_1", "star_2", "star_3", "count_0", "count_1", "count_2", "gold_0", "gold_1", "gold_2"]:
		parts[n] = true
	var bad := ""
	for n in parts:
		var path := "res://assets/audio/duat/res_%s.wav" % n
		if not game.sfx.has("res_" + n) or game.sfx["res_" + n].get_length() < 0.1:
			bad += " %s not loaded" % n
		if FileAccess.get_md5(path) != KIT_MD5.get(n, "no such part"):
			bad += " %s is not kit C" % n
	check(parts.size() == KIT_MD5.size() and bad == "", "kit: %d sounds, all in the game%s" % [parts.size(), bad])
	check(load("res://scripts/sound_mix.gd").sfx_channel("res_gold_0") == "gameover", "kit: on the slider of the end of a run")


func StoneUi_group(n: int) -> String:
	return load("res://scripts/ui/stone_ui.gd").group(n)


## Every screen in this language and text size.
func _fits(how: String) -> void:
	await _open("ra", "ra_trial")
	game.score = 123456
	game.scales_run = 12
	game._show_stage_won(3, 1240, true)
	_poster().finish()
	_no_overlap("won, " + how)
	await _open("anubis", "anubis_3")
	game._show_stage_lost()
	_poster().finish()
	_no_overlap("lost, " + how)
	await _open("ra", "")
	game.score = 1234567
	game.prev_best = 1000000
	game.run_gold = 12345
	var defs: Array = root.get_node("Achievements").defs
	game.run_achievements = [defs[0], defs[40], defs[90]]
	game._show_results()
	_poster().finish()
	_no_overlap("record with achievements, " + how)


func _still() -> void:
	root.get_node("Settings").values["reduce_motion"] = "on"
	await _open("ra", "ra_1")
	game.score = 1620
	game.run_time = 72.0
	game._show_stage_won(3, 80, false)
	check(_poster().landed and "1:12" in _texts() and "1.620" in _texts(), "reduced motion: at rest from the start")
	root.get_node("Settings").values["reduce_motion"] = "off"
