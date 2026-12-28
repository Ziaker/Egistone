extends SceneTree
## Portrait emotion mechanic (Ra + Anubis + Set): reaction textures in the HUD B portrait. Run:
## godot --headless --path . -s res://tests/test_portrait_emotions.gd

var passes := 0
var fails := 0
var game_script: GDScript

const RA_REACTIONS := {
	"danger": "res://assets/ui/hud_b/reactions/ra_perigo.png",
	"advantage": "res://assets/ui/hud_b/reactions/ra_vantagem.png",
	"victory": "res://assets/ui/hud_b/reactions/ra_vitoria.png",
	"defeat": "res://assets/ui/hud_b/reactions/ra_derrota.png",
	"spell": "res://assets/ui/hud_b/reactions/ra_magia.png",
}
const ANUBIS_REACTIONS := {
	"danger": "res://assets/ui/hud_b/reactions/anubis_perigo.png",
	"advantage": "res://assets/ui/hud_b/reactions/anubis_vantagem.png",
	"victory": "res://assets/ui/hud_b/reactions/anubis_vitoria.png",
	"defeat": "res://assets/ui/hud_b/reactions/anubis_derrota.png",
	"spell": "res://assets/ui/hud_b/reactions/anubis_magia.png",
}
const SET_REACTIONS := {
	"danger": "res://assets/ui/hud_b/reactions/set_perigo.png",
	"advantage": "res://assets/ui/hud_b/reactions/set_vantagem.png",
	"victory": "res://assets/ui/hud_b/reactions/set_vitoria.png",
	"defeat": "res://assets/ui/hud_b/reactions/set_derrota.png",
	"spell": "res://assets/ui/hud_b/reactions/set_magia.png",
}


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _new_game(god: String = "ra"):
	if game_script == null:
		game_script = load("res://scripts/game_3d.gd")
	var g = game_script.new(god, false, {}, "")
	root.add_child(g)
	return g


func _run() -> void:
	if game_script == null:
		game_script = load("res://scripts/game_3d.gd")
	# --- source checks ---
	var src := FileAccess.get_file_as_string("res://scripts/game_3d.gd")
	check(src.contains("const PORTRAIT_REACTIONS := {"), "PORTRAIT_REACTIONS dictionary exists")
	var consts: Dictionary = game_script.get_script_constant_map()
	var reactions: Dictionary = consts.get("PORTRAIT_REACTIONS", {})
	check(reactions.has("ra") and reactions.has("anubis") and reactions.has("set"), "PORTRAIT_REACTIONS has ra, anubis and set gods")
	for e in RA_REACTIONS.keys():
		check(reactions.get("ra", {}).get(e) == RA_REACTIONS[e],
			"PORTRAIT_REACTIONS[ra][%s] maps exact path %s" % [e, RA_REACTIONS[e].get_file()])
	for e in ANUBIS_REACTIONS.keys():
		check(reactions.get("anubis", {}).get(e) == ANUBIS_REACTIONS[e],
			"PORTRAIT_REACTIONS[anubis][%s] maps exact path %s" % [e, ANUBIS_REACTIONS[e].get_file()])
	for e in SET_REACTIONS.keys():
		check(reactions.get("set", {}).get(e) == SET_REACTIONS[e],
			"PORTRAIT_REACTIONS[set][%s] maps exact path %s" % [e, SET_REACTIONS[e].get_file()])
	for path in RA_REACTIONS.values() + ANUBIS_REACTIONS.values() + SET_REACTIONS.values():
		check(ResourceLoader.exists(path), "texture exists: %s" % path.get_file())
	check(src.count("_portrait_trigger_emotion(\"spell\", 1.5)") >= 4, "spell triggers are wired in game_3d.gd")
	check(src.contains("ci.draw_texture_rect(rt, Rect2(0, 44, 152, 152), false)"), "reaction draws opaque 152x152 at (0, 44)")
	check(src.contains("func _hudb_portrait_tex(ci: Control, col: Color) -> void:\n\tif portrait_emotion != \"\" and portrait_reaction_tex.get(portrait_emotion) != null:\n\t\treturn"),
		"flash/danger wash returns early only when a reaction texture is drawn")
	check(src.contains("func _stage_continue() -> void:\n\tad_continue_used = true\n\t_back_from_the_fall(Board.REVIVE_ROWS, tr(\"REVIVE_AD\"))"),
		"_stage_continue calls _back_from_the_fall(...)")
	check(src.contains("func _back_from_the_fall(rows: int, banner: String) -> void:\n\tgame_over = false\n\t_portrait_emotion_reset()"),
		"_back_from_the_fall calls _portrait_emotion_reset() after clearing game_over")
	check(src.contains("func demo_reset(seed_value := 7, height := 8) -> void:\n\t_end_sequence()\n\t_portrait_emotion_reset()"),
		"demo_reset calls _portrait_emotion_reset()")

	# --- all 15 textures load cleanly (5 Ra + 5 Anubis + 5 Set) ---
	for path in RA_REACTIONS.values() + ANUBIS_REACTIONS.values() + SET_REACTIONS.values():
		var tex = load(path)
		check(tex is Texture2D, "texture loads cleanly: %s" % path.get_file())

	# --- shadow + 3 boil halo frames for every baked transparent reaction ---
	var baked := {
		"ra": RA_REACTIONS.keys(),
		"anubis": ANUBIS_REACTIONS.keys(),
		"set": SET_REACTIONS.keys(),
	}
	var reaction_maps := {"ra": RA_REACTIONS, "anubis": ANUBIS_REACTIONS, "set": SET_REACTIONS}
	for god in baked.keys():
		var reactions_map: Dictionary = reaction_maps[god]
		for e in baked[god]:
			var base: String = String(reactions_map[e]).get_basename()
			var sp := base + "_shadow.png"
			check(ResourceLoader.exists(sp), "shadow exists: %s" % sp.get_file())
			check(load(sp) is Texture2D, "shadow loads cleanly: %s" % sp.get_file())
			for b in 3:
				var hp := "%s_halo_%d.png" % [base, b]
				check(ResourceLoader.exists(hp), "halo exists: %s" % hp.get_file())
				check(load(hp) is Texture2D, "halo loads cleanly: %s" % hp.get_file())

	# --- Ra: preload + trigger + replacement + expiry ---
	var g = _new_game("ra")
	await _wait(0.2)
	g.skip_intro()
	await _wait(0.1)
	check(g.portrait_reaction_tex.size() == 5, "5 reaction textures preloaded for Ra (got %d)" % g.portrait_reaction_tex.size())
	var all_loaded := true
	for e in RA_REACTIONS.keys():
		if not g.portrait_reaction_tex.has(e) or g.portrait_reaction_tex[e] == null:
			all_loaded = false
	check(all_loaded, "all five Ra reaction textures are loaded (not null)")
	check(g.portrait_reaction_shadow.size() == 5, "5 reaction shadows preloaded for Ra (got %d)" % g.portrait_reaction_shadow.size())
	var ra_halos_ok := true
	for e in RA_REACTIONS.keys():
		var hs = g.portrait_reaction_halo.get(e)
		if hs == null or hs.size() != 3:
			ra_halos_ok = false
	check(ra_halos_ok, "all five Ra reaction halo boil sets (3 frames each) are preloaded")
	check(g.portrait_reaction_tex.get("danger") is Texture2D, "danger texture is a Texture2D")
	check(g.portrait_reaction_tex.get("spell") is Texture2D, "Ra spell texture is a Texture2D")
	check(g.portrait_emotion == "" and not g.portrait_emotion_locked, "portrait starts neutral and unlocked")

	g._portrait_trigger_emotion("danger")
	check(g.portrait_emotion == "danger", "trigger sets emotion to danger")
	check(is_equal_approx(g.portrait_emotion_left, 2.0), "default duration is 2.0 s (got %.2f)" % g.portrait_emotion_left)
	check(not g.portrait_emotion_locked, "non-locked trigger stays unlocked")

	g._portrait_trigger_emotion("advantage", 2.0)
	check(g.portrait_emotion == "advantage", "new emotion replaces the previous one")
	check(is_equal_approx(g.portrait_emotion_left, 2.0), "replace restarts the 2.0 s timer")

	g._portrait_trigger_emotion("bogus")
	check(g.portrait_emotion == "advantage", "unknown emotion is ignored")

	await _wait(1.0)
	check(g.portrait_emotion == "advantage" and g.portrait_emotion_left > 0.0 and g.portrait_emotion_left <= 1.2,
		"timer counts down while active (left %.2f)" % g.portrait_emotion_left)
	await _wait(1.3)
	check(g.portrait_emotion == "" and g.portrait_emotion_left == 0.0, "emotion expires to neutral after 2 s")

	# --- Ra spell: default 1.5 s duration and expiry ---
	g._portrait_trigger_emotion("spell")
	check(g.portrait_emotion == "spell", "spell trigger sets emotion to spell")
	check(is_equal_approx(g.portrait_emotion_left, 1.5), "spell default duration is 1.5 s (got %.2f)" % g.portrait_emotion_left)
	check(not g.portrait_emotion_locked, "spell trigger stays unlocked")
	await _wait(0.8)
	check(g.portrait_emotion == "spell" and g.portrait_emotion_left > 0.0, "spell stays active before 1.5 s")
	await _wait(0.9)
	check(g.portrait_emotion == "" and g.portrait_emotion_left == 0.0, "spell emotion expires back to neutral")

	# --- locked defeat / victory ---
	g._portrait_trigger_emotion("defeat", 0.0, true)
	check(g.portrait_emotion == "defeat" and g.portrait_emotion_locked, "locked defeat is set and locked")
	check(g.portrait_emotion_left == 0.0, "locked defeat has 0 s left (stays forever)")
	g._portrait_trigger_emotion("danger", 2.0)
	check(g.portrait_emotion == "defeat", "unlocked trigger is ignored while locked")
	await _wait(0.3)
	check(g.portrait_emotion == "defeat" and g.portrait_emotion_locked, "locked defeat does not expire with time")
	g._portrait_trigger_emotion("victory", 0.0, true)
	check(g.portrait_emotion == "victory" and g.portrait_emotion_locked, "locked victory replaces locked defeat")
	check(g.portrait_emotion_left == 0.0, "locked victory has 0 s left")
	await _wait(0.3)
	check(g.portrait_emotion == "victory", "locked victory does not expire")

	# --- reset ---
	g._portrait_emotion_reset()
	check(g.portrait_emotion == "" and g.portrait_emotion_left == 0.0 and not g.portrait_emotion_locked,
		"reset clears emotion, timer and lock")
	g._portrait_trigger_emotion("danger", 2.0)
	check(g.portrait_emotion == "danger", "trigger works again after reset")
	g._portrait_trigger_emotion("victory", 2.0, false)
	check(g.portrait_emotion == "victory" and not g.portrait_emotion_locked, "free-mode victory is unlocked")
	g._portrait_trigger_emotion("defeat", 0.0, true)
	g.demo_reset()
	check(g.portrait_emotion == "" and g.portrait_emotion_left == 0.0 and not g.portrait_emotion_locked,
		"demo_reset clears a locked portrait")
	g._portrait_emotion_reset()
	g.queue_free()
	await _wait(0.1)

	# --- Anubis: 5 reactions ---
	var a = _new_game("anubis")
	await _wait(0.2)
	a.skip_intro()
	await _wait(0.1)
	check(a.portrait_reaction_tex.size() == 5, "5 reaction textures preloaded for Anubis (got %d)" % a.portrait_reaction_tex.size())
	var anubis_loaded := true
	for e in ANUBIS_REACTIONS.keys():
		if not a.portrait_reaction_tex.has(e) or a.portrait_reaction_tex[e] is not Texture2D:
			anubis_loaded = false
	check(anubis_loaded, "all five Anubis reaction textures are loaded Texture2Ds")
	check(a.portrait_reaction_shadow.size() == 5, "5 reaction shadows preloaded for Anubis (got %d)" % a.portrait_reaction_shadow.size())
	check(a.portrait_reaction_halo.size() == 5, "5 reaction halo boil sets preloaded for Anubis (got %d)" % a.portrait_reaction_halo.size())
	var anubis_halos_ok := true
	for e in ANUBIS_REACTIONS.keys():
		var hs = a.portrait_reaction_halo.get(e)
		if hs == null or hs.size() != 3:
			anubis_halos_ok = false
	check(anubis_halos_ok, "all five Anubis reaction halo boil sets (3 frames each) are preloaded")
	for e in ["danger", "advantage", "victory", "defeat", "spell"]:
		a._portrait_emotion_reset()
		a._portrait_trigger_emotion(e)
		check(a.portrait_emotion == e, "Anubis triggers emotion: %s" % e)
		var want := 1.5 if e == "spell" else 2.0
		check(is_equal_approx(a.portrait_emotion_left, want), "Anubis %s default duration is %.1f s (got %.2f)" % [e, want, a.portrait_emotion_left])
	a._portrait_trigger_emotion("spell", 1.5)
	check(a.portrait_emotion == "spell" and is_equal_approx(a.portrait_emotion_left, 1.5),
		"Anubis spell trigger uses 1.5 s")
	a.queue_free()
	await _wait(0.1)

	# --- Set: 5 reactions ---
	var st = _new_game("set")
	await _wait(0.2)
	st.skip_intro()
	await _wait(0.1)
	check(st.portrait_reaction_tex.size() == 5, "5 reaction textures preloaded for Set (got %d)" % st.portrait_reaction_tex.size())
	var set_loaded := true
	for e in SET_REACTIONS.keys():
		var t = st.portrait_reaction_tex.get(e)
		set_loaded = set_loaded and t is Texture2D and t.resource_path == SET_REACTIONS[e]
	check(set_loaded, "all five Set reaction textures are loaded from his exact paths")
	check(st.portrait_reaction_shadow.size() == 5 and st.portrait_reaction_halo.size() == 5,
		"5 Set reaction shadows and halo boil sets preloaded")
	st._portrait_trigger_emotion("danger")
	check(st.portrait_emotion == "danger", "Set answers a danger trigger")
	st.queue_free()
	await _wait(0.1)

	# --- unknown god (isis): no reactions, stays neutral ---
	var s = _new_game("isis")
	await _wait(0.2)
	s.skip_intro()
	await _wait(0.1)
	s.god_id = "isis"   # _init coerces unsupported gods to Ra; force an unknown god id here
	s.portrait_reaction_tex.clear()
	s._portrait_emotion_reset()
	check(s.portrait_reaction_tex.is_empty(), "no reaction textures preloaded for Isis")
	s._portrait_trigger_emotion("danger")
	check(s.portrait_emotion == "", "trigger is ignored for Isis (danger)")
	s._portrait_trigger_emotion("spell", 1.5)
	check(s.portrait_emotion == "", "trigger is ignored for Isis (spell)")
	check(s.portrait_emotion_left == 0.0 and not s.portrait_emotion_locked, "Isis stays neutral")
	s.queue_free()
	await _wait(0.1)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _initialize() -> void:
	_run.call_deferred()
