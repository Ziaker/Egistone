extends SceneTree
## Films and photographs the choice of a spell upgrade or a relic (scripts/ui/choice_board.gd) in the real game: a run of Anubis on phase VII
## with 40,430 points raising a spell, and a run of Ra on phase V taking a relic (the fourth one is cursed).
##   --show LIST       spell (three spells of Anubis), ra (Ra's spells), relic (3 + a cursed one), relic3 (3 relics, one with the longest text),
##                     one, two (1 and 2 spells), long (the longest texts of the spells), cursed (the longest text of a cursed relic),
##                     noart (the relics whose icon is still drawn by code), fair (the card "Spell Level" bought at the Feira do Nilo: four spells). live,then (a match on the live board opens a relic, and
##                     the spell upgrade follows). Default: spell,relic
##   --pick N          which card is taken, from 0 (default 1); --hold S  seconds at rest before the pick (default 2.0)
##   --stills DIR      pictures of each: SHOW_rest, SHOW_press (finger down), SHOW_leave (0.25 s after the pick), SHOW_level (0.65 s after it)
##   --frames DIR      every frame from the first show on, f%08d.png (Movie Maker only writes the project's small window: use it for the sound)
##   --skip S          a tap S seconds into the entrance: it must choose nothing and cut nothing short
##   --slide           before the pick, a finger goes down on card 0 and slides off it: nothing may be chosen
##   --lang en, --reduced, --text 2 (index of the text size), --check: prints texts that do not fit
##   --show count      straight to the 3-2-1 that gives the board back after a choice, with no choice before it (pictures: count_3, _2, _1)
##   --tall            a 20:9 phone (720 x 1600) instead of 720 x 1280
## The window has no border and sits off the screen, so it may be taller than the monitor and disturbs nobody.
## Movies and pictures, several at once: python tools/art/_cc_run.py movie:spell --show spell + en --show long --lang en

const FAIR := preload("res://scripts/ui/shop_catalog.gd")

var game
var screen
var god := ""
var shows := ["spell", "relic"]
var pick_i := 1
var hold := 2.0
var stills := ""
var skip := -1.0
var slide := false
var frames := ""
var rolling := false
var saving: Array = []                     # pictures still being written


func _initialize() -> void:
	seed(5)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(stills.path_join(n + ".png"))


func _mark(n: String) -> void:
	print("mark %s frame=%d" % [n, Engine.get_process_frames()])
	if frames != "" and not rolling:
		rolling = true
		RenderingServer.frame_post_draw.connect(_keep_frame)


func _keep_frame() -> void:
	var img := root.get_texture().get_image()
	var path := "%s/f%08d.png" % [frames, Engine.get_process_frames()]
	saving.append(WorkerThreadPool.add_task(func() -> void: img.save_png(path)))


func _open_run(g: String) -> void:
	if god == g:
		return
	god = g
	if game != null:
		game.queue_free()
		await process_frame
	game = load("res://scripts/game_3d.gd").new(g, false, {}, "")
	game.probe_lock = true
	game.count_back = false
	root.add_child(game)
	await _wait(0.9)
	game.skip_intro()
	await _wait(1.6)
	game.score = 40430 if g == "anubis" else 21300
	game.phase = 7 if g == "anubis" else 5
	game.spells.next_upgrade_score = 1 << 30
	game.board.running = false
	await _wait(0.6)


func _show(s: String) -> void:
	await _open_run("ra" if s in ["ra", "relic", "relic3", "cursed", "noart"] else "anubis")
	game.relics.clear()
	match s:
		"spell":
			game._open_upgrade_modal(["mummy_path", "linen_wrap", "ankh_return"])
		"ra":
			game._open_upgrade_modal(["line_cut", "sun_beam", "divine_light"])
		"one":
			game._open_upgrade_modal(["duat_flames"])
		"two":
			game._open_upgrade_modal(["linen_wrap", "duat_flames"])
		"long":
			for sid in ["mummy_path", "ankh_return", "duat_flames"]:
				while game.spells.get_level(sid) < 2:
					game.spells.upgrade_spell(sid)
			game._open_upgrade_modal(["mummy_path", "ankh_return", "duat_flames"])
		"relic3":
			game._open_relic_modal(["nub_purse", "djed_pillar", "heavy_heart"])
		"noart":
			game._open_relic_modal(["echo_sistrum", "masons_chisel", "still_water", "restless_sands"])
		"cursed":
			game._open_relic_modal(["feather_of_maat", "restless_sands"])
		"fair":
			await _buy_level()
		"live":
			await _cross_5000()
		"then":
			while game.upgrade_layer == null:
				await process_frame
		_:
			game._open_relic_modal(["feather_of_maat", "golden_scarab", "double_crown", "red_crown_of_set"])
	screen = game.upgrade_layer if game.upgrade_layer != null else game.relic_layer


## The way it happens in a run: a match on the live board passes 5,000 points, phase II asks for a relic, and the spell upgrade is due next
## (--show live,then).
func _cross_5000() -> void:
	game.demo_reset(11, 6)
	await _wait(2.4)
	game.phase = 1
	game.score = 4990
	game.shown_score = 4990.0
	game.spells.next_upgrade_score = 5000
	var b = game.board
	var rows := ["..3.2.", "440415", "031253", "214035", "325143", "140325", "513204"]
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null
	for i in rows.size():
		for c in b.COLS:
			if rows[i][c] != ".":
				b.grid[b.ROWS - rows.size() + i][c] = b.new_block(int(rows[i][c]))
	_mark("play")
	await _wait(0.9)
	b.try_swap(b.ROWS - 6, 2)
	while game.relic_layer == null:
		await process_frame


func _count() -> void:
	await _open_run("ra")
	game.demo_reset(11, 10)   # a tall stack: the number is over the stones
	game.spells.next_upgrade_score = 1 << 30
	game.relic_offers_pending = 0
	game.count_back = true
	await _wait(0.5)
	game._back_to_board()
	for k in 3:
		await _wait(0.6 if k == 0 else 0.9)
		await _shot("count_%d" % (3 - k))


## The fair opens, the player goes in and buys "Spell Level".
func _buy_level() -> void:
	root.get_node("Save").shop_coins = 500
	game.shop.open_visit()
	var ui = game.shop.visit_ui.ui
	await _wait(1.2)
	ui._enter_shop()
	ui.offers[1] = ui._offer(FAIR.card("spell_level"))
	await _wait(2.6)
	ui._try_buy(1)
	while game.upgrade_layer == null:
		await process_frame


func _finger(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = screen.get_global_transform_with_canvas() * p
	e.global_position = e.position
	root.push_input(e, true)


func _slide(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = screen.get_global_transform_with_canvas() * p
	e.global_position = e.position
	root.push_input(e, true)


## Every line that does not fit its place, or got too small to read.
func _overflow() -> Array:
	var bad := []
	for l: Label in screen.find_children("*", "Label", true, false):
		var f := l.get_theme_font("font")
		var px := l.get_theme_font_size("font_size")
		var ok: bool
		if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			ok = screen.fits(f, l.text, px, l.size + Vector2.ONE, -2)
		else:
			ok = f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= l.size.x + 1.0
		if not ok or px < 19:
			bad.append("%s (%d px)" % [l.text, px])
	return bad


func _run() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var set_ = root.get_node("Settings")
	root.get_node("Locale").apply("pt_BR")
	for i in a.size():
		match a[i]:
			"--show":
				shows = Array(a[i + 1].split(","))
			"--pick":
				pick_i = int(a[i + 1])
			"--hold":
				hold = float(a[i + 1])
			"--stills":
				stills = a[i + 1]
				DirAccess.make_dir_recursive_absolute(stills)
			"--skip":
				skip = float(a[i + 1])
			"--slide":
				slide = true
			"--frames":
				frames = a[i + 1]
			"--lang":
				root.get_node("Locale").apply(a[i + 1])
			"--text":
				set_.values["text_size"] = int(a[i + 1])
	set_.values["reduce_motion"] = "on" if a.has("--reduced") else "off"
	root.borderless = true
	root.size = Vector2i(720, 1600 if a.has("--tall") else 1280)
	root.position = Vector2i(-3000, 0)
	await process_frame
	for s in shows:
		if s == "count":
			await _count()
			continue
		await _show(s)
		_mark(s)
		if skip >= 0.0:
			await _wait(skip)
			_finger(Vector2(360, 900), true)
			_finger(Vector2(360, 900), false)
			if screen.phase > 0 or screen._landed:
				print("FAIL %s: the tap at %.2f s must choose nothing and cut nothing short" % [s, skip])
		while screen.phase == 0:
			await process_frame
		_mark(s + "_ready")
		await _wait(hold)
		if a.has("--check"):
			print("check %s: overflow %s" % [s, _overflow()])
		if stills != "":
			await _shot(s + "_rest")
		if slide:
			_finger(screen.cards[0].rect.get_center(), true)
			await _wait(0.25)
			_slide(Vector2(360, 20))
			await _wait(0.1)
			_finger(Vector2(360, 20), false)
			await _wait(0.4)
			if screen.phase != 1:
				print("FAIL %s: sliding off a card must choose nothing" % s)
		var i := mini(pick_i, screen.cards.size() - 1)
		_mark(s + "_press")
		_finger(screen.cards[i].rect.get_center(), true)
		await _wait(0.25)
		if stills != "":
			await _shot(s + "_press")
		_mark(s + "_pick")
		_finger(screen.cards[i].rect.get_center(), false)
		await process_frame
		if screen.phase < 2 or screen.chosen != i:
			print("FAIL %s: the tap on card %d did not pick it" % [s, i])
			screen.choose(i)
		if stills != "" and not a.has("--reduced"):
			await _wait(0.25)
			await _shot(s + "_leave")
			await _wait(0.4)
			await _shot(s + "_level")
		if screen.phase != 3:
			await screen.closed
		_mark(s + "_closed")
		await _wait(0.7)
	_mark("end")
	print("size %s" % root.get_texture().get_image().get_size())
	if rolling:
		RenderingServer.frame_post_draw.disconnect(_keep_frame)
	for id in saving:
		WorkerThreadPool.wait_for_task_completion(id)   # Godot hangs at the exit if they are left running
	quit()
