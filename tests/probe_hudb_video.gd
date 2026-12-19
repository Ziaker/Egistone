extends SceneTree
## HUD B video (creator, 2026-12-18): the real game scene with the HUD B top and left-pillar cards, recorded with
## Movie Maker. The HUD state is driven by script so every state shows in one take:
## spell cards filling (empty -> charging -> ready), a cast cooling down, score gains with the card pop, a sequence
## x2..x8 (stamp, portrait pop and the draining line), the phase bar filling, Apep turning urgent and attacking,
## then the stack raised into danger (portrait red wash and shake).
## godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_hudb_video.gd -- --fresh

var game


func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	root.gui_disable_input = true
	var g = game
	g.demo_reset(11, 5)
	var order: Array = g.spells.SPELL_ORDER
	for sid in order:
		g.spells.spells[sid].charge = 0.0
		g.spells.spells[sid].cooldown = 0.0
	g.spells.spells[order[3]].charge = 100.0          # the eye starts ready, is cast at frame 30 of the beat
	await _frames(105)                                  # intro and settle
	g.apep_timer = 7.0
	var window: float = g._seq_window()
	for f in 200:
		var u := f / 199.0
		g.spells.spells[order[0]].charge = clampf(u * 1.15, 0.0, 1.0) * 100.0
		g.spells.spells[order[1]].charge = u * 62.0
		g.spells.spells[order[2]].charge = clampf(35.0 + u * 130.0, 0.0, 100.0)
		if f == 30:
			g.spells.spells[order[3]].cooldown = 6.0
			g.spells.spells[order[3]].charge = 0.0
		if g.spells.spells[order[3]].cooldown > 0.0:
			g.spells.spells[order[3]].cooldown = maxf(0.0, g.spells.spells[order[3]].cooldown - 1.0 / 30.0)
		elif f > 30:
			g.spells.spells[order[3]].charge = minf(100.0, g.spells.spells[order[3]].charge + 0.4)
		# a sequence of four steps, each with a gain; the line drains between steps
		if f in [40, 62, 84, 106]:
			g.seq_level = [40, 62, 84, 106].find(f) + 1
			g.seq_timer = window
			g.seq_pop = 1.0
			var pts: int = 150 * (1 << (g.seq_level - 1))
			g.score += pts
			g._gain(pts)
		elif g.seq_level > 0:
			g.seq_timer = maxf(0.0, g.seq_timer - 1.0 / 30.0)
			if g.seq_timer <= 0.0:
				g._end_sequence()
		# later plain gains fill the phase bar
		if f >= 150 and f % 12 == 0:
			g.score += 220
			g._gain(220)
		await process_frame
	await _frames(40)
	# raise the stack into danger
	for k in 5:
		g._pillar_raise()
		await _frames(10)
	await _frames(75)
	quit()
