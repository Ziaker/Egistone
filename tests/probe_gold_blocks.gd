extends SceneTree
## Gold special variation showcase: ALL 6 block symbols (sun, pyramid, scarab, ankh, eye, lotus) as gold blocks
## (sp = "gold") in the top visible row, with the same 6 symbols as normal blocks right below for comparison.
## The lotus joins the board from phase III (board.types = 6), so it is shown here in both rows too.
## Records a short real in-game Movie Maker clip used by docs/art-previews/bloco-dourado-*-2026-12-20.
##   godot --path . --resolution 720x1280 --write-movie captures/anubis/gold_new.avi --fixed-fps 30 \
##         -s res://tests/probe_gold_blocks.gd -- --fresh
## (use --gold-old-name etc. not needed: the output path is chosen by --write-movie)

var game
var frames := 0


func _initialize() -> void:
	root.gui_disable_input = true
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		frames += 1


func _run() -> void:
	await _wait(0.35)
	game.probe_lock = true
	var ach = root.get_node_or_null("Achievements")
	if ach != null and ach.unlocked.is_connected(game._on_achievement):
		ach.unlocked.disconnect(game._on_achievement)
	if game.aim_overlay.gui_input.is_connected(game._on_aim_input):
		game.aim_overlay.gui_input.disconnect(game._on_aim_input)
	if game.ankh_overlay.gui_input.is_connected(game._on_ankh_input):
		game.ankh_overlay.gui_input.disconnect(game._on_ankh_input)
	game.skip_intro()
	await _wait(0.6)
	game.demo_reset(11, 8)
	var g = game.board.grid
	for r in range(0, 4):
		for c in 6:
			g[r][c] = null
	# background rows 6..11: shifted latin pattern with no matches against rows 4-5
	for r in range(6, 12):
		for c in 6:
			g[r][c] = game.board.new_block((c + 2 * (r - 6) + 1) % 6)
	game.board.types = 6   # lotus (symbol 5) joins from phase III
	# row 4 (top visible row): GOLD variation of ALL 6 symbols (sun, pyramid, scarab, ankh, eye, lotus)
	for c in 6:
		g[4][c] = game.board.new_block(c)
		g[4][c].sp = "gold"
	# row 5: the same 6 symbols as NORMAL blocks for comparison
	for c in 6:
		g[5][c] = game.board.new_block(c)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.seal_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0
	game.choosing_upgrade = false
	Engine.time_scale = 1.0
	await _wait(0.4)
	print("GOLDBLOCKS start f=", Engine.get_frames_drawn(), " rise=", game.board.rise_offset, " matches=", game.board.find_matches().size())
	print("GOLDBLOCKS matches=", game.board.find_matches().size())
	await _frames(90)
	print("GOLDBLOCKS end f=", Engine.get_frames_drawn())
	quit(0)
