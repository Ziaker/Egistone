extends SceneTree
## Stills of the real game and its HUD over a pillar pair, one per HUD state.
##   godot --path . --resolution 720x1280 -s res://prototypes/pilares-hud/probe.gd -- --fresh --pil=NAME --out=DIR [--states=a,b] [--god=anubis] [--tall] [--phase=N]

var game
var a := {}


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(String(a.out).path_join(n + ".png"))


func _charge(v: Array, lv: Array, cd := 0.0) -> void:
	var i := 0
	for sid in game.spells.order:
		var s: Dictionary = game.spells.spells[sid]
		s.charge = float(v[i])
		s.level = int(lv[i])
		s.cooldown = cd if i % 2 == 0 else 0.0
		i += 1


func _run() -> void:
	if a.has("tall"):
		load("res://scripts/ui/screen_fit.gd").forced = Vector2(60, 40)
	root.size = Vector2i(720, 1600 if a.has("tall") else 1280)
	seed(8)
	root.get_node("Locale").apply("pt_BR")
	if a.has("stage"):
		load("res://scripts/journey.gd").boss_trials = true
	game = load("res://prototypes/pilares-hud/game_proto.gd").new(a.get("god", "ra"), false, {}, a.get("stage", ""))
	game.probe_lock = true
	game.pause_after_intro = false
	root.add_child(game)
	DirAccess.make_dir_recursive_absolute(a.out)
	await _wait(2.6)
	game.skip_intro()
	if not a.has("stage"):
		game.demo_reset(11, 6)
	game.phase = int(a.get("phase", "1"))
	game.hour = root.get_node("Data").sky_hour_for_phase(game.phase)
	game._apply_daylight(true)
	await _wait(1.2)
	var pre: String = a.get("pre", "")
	for st in String(a.get("states", "empty,mix,ready,cool,seal,ach,raise")).split(","):
		match st:
			"bare":
				game.hud.visible = false
				await _wait(0.2)
			"empty":
				_charge([0, 0, 0, 0], [1, 1, 1, 1])
				await _wait(0.4)
			"mix":
				_charge([100, 68, 36, 8], [3, 2, 1, 1])
				await _wait(1.6)
			"ready":
				_charge([100, 100, 100, 100], [3, 3, 3, 3])
				await _wait(1.6)
			"cool":
				_charge([100, 40, 100, 70], [2, 2, 2, 2], 9.0)
				await _wait(0.4)
			"seal":
				_charge([100, 60, 100, 30], [1, 2, 3, 1])
				game.board.drop_seal(1)
				await _wait(2.2)
			"ach":
				game._on_achievement(root.get_node("Achievements").get_def(a.get("ach", "score_endless_ra_1")))
				await _wait(2.4)
			"raise":
				game._clear_ach_toasts()
				game.right_pillar.set_meta("y0", 640.0)
				for k in 40:
					game.rp_y = lerpf(640.0, 400.0, k / 40.0)
					await process_frame
				await _wait(0.2)
			"aim":
				game._clear_ach_toasts()
				_charge([100, 100, 100, 100], [2, 2, 2, 2])
				game._begin_spell_aim(game.spells.order[1])
				await _wait(0.8)
			"boss":
				_charge([100, 68, 36, 8], [3, 2, 1, 1])
				await _wait(float(a.get("wait", "7")))
			"wrap":
				_charge([100, 100, 40, 70], [2, 3, 1, 1])
				game.spells.cast_linen_wrap(game.board)
				await _wait(1.4)
		await _shot(pre + st)
		if st == "bare":
			game.hud.visible = true
		if st == "raise":
			game.right_pillar.set_meta("y0", -1.0)
			game.rp_y = -1.0
	quit()
