extends SceneTree
## 3 options for the combo/sequence timer line (HUD B, under the portrait): Movie Maker clip or stills.
##   godot --path . --resolution 720x1280 --write-movie OUT/f.png --fixed-fps 30 -s res://tests/probe_seq_line.gd -- --fresh --option=1|2|3
##   godot --path . --resolution 720x1280 -s res://tests/probe_seq_line.gd -- --fresh --option=1|2|3 --stills --out=DIR
## --option=0 captures the current thin sepia line + stamp for reference (`atual.png`).
## Sequence steps are simulated with the same values the game sets on a matching move (seq_level, seq_timer =
## _seq_window(), seq_pop = 1.0); the timer itself drains through the real _update_sequence.

const SeqLineHudScript = preload("res://scripts/ui/seq_line_hud.gd")

var game
var overlay
var option := 1
var stills := false
var out_dir := "user://probe/"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--option="):
			option = clampi(int(a.trim_prefix("--option=")), 0, 3)
		elif a == "--stills":
			stills = true
		elif a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	if stills:
		DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(shot_name: String) -> void:
	if not stills:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("shot ", shot_name)


func _step(level: int) -> void:
	game.seq_level = level
	game.seq_timer = game._seq_window()
	game.seq_pop = 1.0


func _run() -> void:
	root.gui_disable_input = true
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.35)
	game.skip_intro()
	await _wait(0.45)
	game.demo_reset(11, 7)
	game.board.running = false
	game.board.rise_pause = 1e9
	await _wait(0.5)
	if option == 0:
		# reference: the current sepia line + stamp, sequence x4 with 60% of the window left
		game.seq_level = 3
		game.seq_timer = game._seq_window() * 0.6
		game.seq_pop = 1.0
		await _wait(0.15)
		await _shot("atual")
		await _wait(0.1)
		quit()
		return
	overlay = SeqLineHudScript.new()
	overlay.game = game
	overlay.option = option
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(720, 1280)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.hud.add_child(overlay)
	await _wait(0.5)
	# 2 s window: x1 -> x2 -> x4 with a refill on every step, then let it drain to zero (low blink, fade)
	_step(1)
	await _wait(0.09)
	await _shot("1_reposicao_x1")
	await _wait(0.50)
	_step(2)
	await _wait(0.11)
	await _shot("2_reposicao_x2")
	await _wait(0.62)
	_step(3)
	await _wait(0.11)
	await _shot("3_reposicao_x4")
	await _wait(0.54)
	await _shot("4_ativo_x4")
	await _wait(1.08)
	await _shot("5_baixo_x4")
	await _wait(0.62)
	# extended window with 3 Clepsydra copies (5 s): x1, then x2, then draining mid-way
	game.relic_mods["seq_bonus"] = 3.0
	await _wait(0.1)
	_step(1)
	await _wait(0.12)
	await _shot("6_reposicao_5s_x1")
	await _wait(0.42)
	_step(2)
	await _wait(0.14)
	await _shot("7_reposicao_5s_x2")
	await _wait(0.96)
	await _shot("8_ativo_5s_x2")
	await _wait(1.35)
	await _shot("9_meio_5s_x2")
	await _wait(0.25)
	print("SEQ_SUMMARY option=%d level=%d timer=%.2f window=%.2f" % [option, int(game.seq_level), float(game.seq_timer), float(game._seq_window())])
	quit()
