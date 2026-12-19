extends SceneTree
## Video of the 10 animation improvements inside the real game scene (items 1-9; item 10 is in probe_anim10_menu).
## Beats: idle hint -> drag guides with the chevron -> long fall, damped landing and the bump below -> score popups by
## tier -> COMBO and PERFECT slam-in -> Apep and mummy banners with the threat-card recoil -> spells waking (ring,
## lean, sparks) with the charge meniscus -> pause in/out -> stage won (stamped stars, rolling gold).
## godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_anim10_video.gd -- --fresh

var game


func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _cell_px(g, c: int, r: int) -> Vector2:
	return Vector2(c * 80.0 + 40.0, r * 80.0 + 40.0 - g.board.rise_offset)


func _run() -> void:
	root.gui_disable_input = true
	var g = game
	g.demo_reset(11, 6)
	var order: Array = g.spells.SPELL_ORDER
	for sid in order:
		g.spells.spells[sid].charge = 0.0
		g.spells.spells[sid].cooldown = 0.0
	await _frames(100)                                 # intro and settle
	print("BEAT hint at ", g.time)
	# 1. idle hint: pretend the last move was long ago
	g.last_move = g.time - 10.0
	g.hint_check = 0.0
	await _frames(100)
	print("hint cells: ", g.hint_cells)
	# 7. drag guides: lean right on a bottom stone, hold, then complete the swap
	var r0: int = 11
	var c0: int = 2
	g.board.press(_cell_px(g, c0, r0))
	await _frames(6)
	for k in 18:
		g.board.drag(_cell_px(g, c0, r0) + Vector2(2.0 * k, 0))
		await process_frame
	await _frames(40)
	for k in 18:
		g.board.drag(_cell_px(g, c0, r0) + Vector2(-2.0 * k, 0))
		await process_frame
	await _frames(30)
	g.board.drag_active = false
	await _frames(20)
	# 2. long fall: open a 3-high gap at the bottom of two columns; the stacks above drop and land
	print("BEAT fall at ", g.time)
	# (the stones are lifted out quietly, as demo_reset does, so no break effect plays: only the fall shows)
	for c in [1, 4]:
		for r in [8, 9, 10, 11]:
			var b = g.board.grid[r][c]
			if b != null and g.pieces.has(b.uid):
				var P = g.pieces[b.uid]
				P.mi.visible = false
				g.free_mis.append(P.mi)
				g.pieces.erase(b.uid)
			g.board.grid[r][c] = null
	await _frames(80)
	# 4. popups by tier
	print("BEAT popups at ", g.time)
	g._popup(80, Vector2(220, 760))
	await _frames(14)
	g._popup(300, Vector2(380, 700))
	await _frames(14)
	g._popup(1200, Vector2(300, 820))
	await _frames(40)
	# 5. slam-in callouts
	print("BEAT callouts at ", g.time)
	g._callout("COMBO", 5, Vector2(360, 900))
	await _frames(40)
	g._grade_callout("perfect", Vector2(360, 900))
	await _frames(45)
	# 6. threat banners + recoil
	print("BEAT threats at ", g.time)
	g.apep_recoil = 1.0
	g.board.drop_scales(2)
	g._banner(tr("BANNER_APEP_ATTACK"), "apep")
	await _frames(50)
	g.mummy_recoil = 1.0
	g._banner(tr("BANNER_RED_MUMMY_ATTACK"), "mummy")
	await _frames(55)
	# 3. spells waking: the sun fills to ready, the pyramid shows the meniscus, the eye leaves its cooldown ready
	print("BEAT spells at ", g.time)
	g.spells.spells[order[3]].charge = 100.0
	g.spells.spells[order[3]].cooldown = 1.2
	for f in 70:
		g.spells.spells[order[0]].charge = minf(100.0, 60.0 + f * 1.0)
		g.spells.spells[order[1]].charge = 35.0 + f * 0.3
		g.spells.spells[order[2]].charge = minf(100.0, 20.0 + f * 1.5)
		await process_frame
	await _frames(40)
	# 8. pause in and out
	print("BEAT pause at ", g.time)
	g._toggle_pause()
	await _frames(40)
	g._toggle_pause()
	await _frames(30)
	# 9. stage won
	print("BEAT stage won at ", g.time)
	g.game_over = true
	g.board.running = false
	g.stage = Journey.stages()[1]
	g._show_stage_won(3, 240, false)
	await _frames(100)
	quit()
