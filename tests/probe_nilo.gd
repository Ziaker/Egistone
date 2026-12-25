extends SceneTree
## Nilo redesign probe: one in-game state per run, captured at 720 x 1280 (needs a GPU; never touches the save).
## godot --path . --resolution 720x1280 -s tests/probe_nilo.gd -- --out DIR --state NAME [--stage ID]
## States: hud pause powers quick upgrade relic results banner_apep banner_mummy banner_phase banner_revive
##         banner_filter callout seq_x2 seq_x4 seq_low side journey_hud journey_win journey_lose

var game
var out_dir := "user://probe/"
var state := "hud"
var stage_id := ""
var shot_name := ""
var detail := ""


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
		if a[i] == "--state" and i + 1 < a.size():
			state = a[i + 1]
		if a[i] == "--stage" and i + 1 < a.size():
			stage_id = a[i + 1]
		if a[i] == "--name" and i + 1 < a.size():
			shot_name = a[i + 1]
		if a[i] == "--detail" and i + 1 < a.size():
			detail = a[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, stage_id)
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _warm() -> void:
	var t := 0.0
	while t < 20.0:
		await _wait(0.5)
		t += 0.5
		if Engine.get_frames_per_second() >= 20 and t > 3.0:
			break
	await _wait(1.0)


func _run() -> void:
	root.gui_disable_input = true
	if detail != "":
		root.get_node("Settings").set_value("gfx_detail", detail)   # --fresh: the test profile only
	await _warm()
	print("pillar_key ", game.pillar_key)
	var g = game
	g.demo_reset(11, 8)
	await _wait(0.6)
	match state:
		"hud":
			pass
		"spells_mix":
			# one card per state: charging low, charging high, ready, cooling down (with levels 1..3)
			var order: Array = g.spells.SPELL_ORDER
			var setup := [[30.0, 0.0, 1], [72.0, 0.0, 2], [100.0, 0.0, 3], [100.0, 7.0, 1]]
			for k in order.size():
				g.spells.spells[order[k]].charge = setup[k][0]
				g.spells.spells[order[k]].cooldown = setup[k][1]
				g.spells.spells[order[k]].level = setup[k][2]
			await _wait(0.4)
		"hudb_seq":
			# a running sequence x4 with 60% of its window left, captured mid portrait pop, plus a fresh gain
			g.seq_level = 3
			g.seq_timer = g._seq_window() * 0.6
			g.seq_pop = 1.0
			g.score += 1250
			g._gain(1250)
			await _wait(0.12)
		"hudb_danger":
			g.demo_reset(11, 11)
			g.apep_timer = 2.0
			g.mummy_timer = 1.5
			await _wait(1.5)
		"map_low":
			# a low stack (3 rows) so the map behind the board shows, spells empty
			g.demo_reset(11, 3)
			for sid in g.spells.SPELL_ORDER:
				g.spells.spells[sid].charge = 0.0
			await _wait(1.0)
		"spells_empty":
			for sid in g.spells.SPELL_ORDER:
				g.spells.spells[sid].charge = 0.0
				g.spells.spells[sid].cooldown = 0.0
			await _wait(0.4)
		"pause":
			g._toggle_pause()
			g.pause_layer.finish()
			await _wait(2.0)
		"powers":
			g._toggle_pause()
			g.pause_layer.finish()
			await _wait(1.5)
			g.pause_layer.open_page("powers")
			g.pause_layer.finish()
			await _wait(2.0)
		"quick":
			g._toggle_pause()
			g.pause_layer.finish()
			await _wait(1.5)
			g.pause_layer.open_page("settings")
			g.pause_layer.finish()
			await _wait(2.0)
		"upgrade":
			g._open_upgrade_modal(g.spells.eligible_upgrades())
			await _wait(3.0)
		"relic":
			g._open_relic_modal(g._roll_relic_offer())
			await _wait(3.0)
		"results":
			g.score = 18450
			g.chain_peak = 4
			g.phase = 3
			g.run_gold = 127
			g.prev_best = 21300
			g.game_over = true
			g.board.running = false
			g._show_results()
			await _wait(4.0)
		"banner_apep":
			g._banner(g.tr("BANNER_APEP_ATTACK"), "apep")
			await _wait(0.45)
		"banner_mummy":
			g._banner(g.tr("BANNER_RED_MUMMY_ATTACK"), "mummy")
			await _wait(0.45)
		"banner_phase":
			g._banner(g.tr("BANNER_PHASE") % g._roman(3))
			await _wait(0.45)
		"banner_revive":
			g._banner(g.tr("REVIVE_HEART"))
			await _wait(0.45)
		"banner_filter":
			g._banner(g.tr("TOAST_FILTER_UNLOCKED"))
			await _wait(0.45)
		"callout":
			g._callout("COMBO", 6, Vector2(360, 700))
			await _wait(0.2)
		"grade_perfect", "grade_good", "grade_nice", "grade_try_again":
			g._grade_callout(state.trim_prefix("grade_"), Vector2(360, 700))
			await _wait(0.3)
		"raise_drag", "raise_hold":
			g.right_pillar.set_meta("y0", 640.0)
			g.board.rise_pause = 1e9
			for k in 40:
				g.rp_y = 640.0 - (150.0 if state == "raise_drag" else 260.0) * minf(1.0, k / 20.0)
				await process_frame
		"gain", "gain_big":
			var pts := 150 if state == "gain" else 12500
			g.score += pts
			g._gain(pts)
			await _wait(0.15)
		"seq_x2", "seq_x4", "seq_low":
			g.seq_level = 2 if state == "seq_x2" else 3
			g.seq_timer = g._seq_window() * (0.12 if state == "seq_low" else 0.75)
			g.board.rise_pause = 1e9
			await _wait(0.1)
		"side":
			# diagnostic oblique view: the blocks' thickness, bevels and shadows (the published view stays frontal)
			var c3 := Camera3D.new()
			c3.fov = 40.0
			g.world.add_child(c3)
			c3.look_at_from_position(Vector3(13.5, -4.0, 14.0), Vector3(3.0, -8.0, 0.0), Vector3.UP)
			c3.current = true
			await _wait(0.8)
		"journey_hud":
			pass
		"journey_win":
			g._show_stage_won(3, 80, true)
			await _wait(3.0)
		"journey_lose":
			g._show_stage_lost()
			await _wait(3.0)
	await _shot(shot_name if shot_name != "" else state)
	quit()
