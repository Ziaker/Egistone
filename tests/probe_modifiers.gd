extends SceneTree
## Films the puzzle modifiers of the daily event (GDD §8.2), one after the other: a real run of each, with real drags and a real
## cast. Prints "mark <id> frame=N" when a modifier starts and "hit <id> frame=N" at its moment.
## Movie: godot --path . --write-movie x.avi --fixed-fps 30 -s res://tests/probe_modifiers.gd -- --fresh --no-countdown --ids 1,5,8

const ROWS := ["2....4", "012340", "123401", "340123", "401234", "123401", "002040"]
const WAVES := ["mummy", "sand", "seal", "metal", "ink", "apep", "chameleon"]

var ids: Array = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
var g


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if "--ids" in a:
		ids = Array(a[a.find("--ids") + 1].split(",")).map(func(x): return int(x))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _say(what: String, id: int) -> void:
	print("%s %d frame=%d" % [what, id, Engine.get_process_frames()])


func _run() -> void:
	await process_frame
	root.get_node("Settings").values["reduce_motion"] = "off"
	root.get_node("Locale").apply("pt_BR")
	seed(3)
	for id in ids:
		await _one(id)
	quit()


func _fill(rows: Array) -> void:
	var b = g.board
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null
	for i in rows.size():
		for c in b.COLS:
			if rows[i][c] != ".":
				b.grid[b.ROWS - rows.size() + i][c] = b.new_block(int(rows[i][c]))


## Puts the luck of a modifier right before a draw that falls under its chance.
func _force(id: int) -> void:
	var rng: RandomNumberGenerator = g.modifiers.rngs[id]
	for i in 1000:
		var st := rng.state
		if rng.randf() < 0.3:
			rng.state = st
			return


func _drag(from: Vector2i, to: Vector2i, secs := 0.45, hold := 0.0) -> void:
	var b = g.board
	b.press(b.cell_center(from))
	var t := 0.0
	while t < secs:
		t += 1.0 / 30.0
		b.drag(b.cell_center(from).lerp(b.cell_center(to), minf(t / secs, 1.0) * (0.45 if hold > 0.0 and t < secs * 0.5 else 1.0)))
		await process_frame
	await _wait(hold)
	b.release()


func _play() -> void:
	var pair: Array = g.board.find_player_move()
	if not pair.is_empty():
		await _drag(pair[0], pair[1])


## Divine Light, drawn: the triangle of the player and the cast of the game.
func _cast() -> void:
	g.spells.spells.divine_light.charge = 100.0
	g._begin_spell_aim("divine_light")
	await _wait(0.35)
	var mid: Vector2 = g.BOARD_POS + Vector2(g.board.COLS, g.board.ROWS) * g.board.CELL * 0.5
	var pts := [mid + Vector2(0, -110), mid + Vector2(110, 90), mid + Vector2(-110, 90), mid + Vector2(0, -110)]
	var line := []
	for i in 3:
		for k in 8:
			line.append(pts[i].lerp(pts[i + 1], k / 8.0))
	g.aim_strokes = [line]
	g._cast_drawing_spell("divine_light")


func _one(id: int) -> void:
	g = load("res://scripts/game_3d.gd").new("ra", false)
	g.probe_lock = true
	g.event_mods = [id]
	root.add_child(g)
	g.skip_intro()
	for k in WAVES:
		if g.get(k + "_timer") != null:
			g.set(k + "_timer", 1e9)
	g.board.rise_speed = 0.0
	g.board.types = 6 if id == 3 else 5
	_fill(ROWS)
	await _wait(0.4)
	_say("mark", id)
	var b = g.board
	match id:
		1:
			g.modifiers.metal_clock = 8.9
			await _wait(1.1)
			_say("hit", id)
			await _wait(1.6)
		2:
			await _play()
			await _wait(0.8)
			g.seq_timer = minf(g.seq_timer, 0.4)
			while g.modifiers.shuffle_due:
				await process_frame
			_say("hit", id)
			await _wait(1.8)
		3:
			await _wait(0.6)
			g.phase = 2
			_say("hit", id)
			await _wait(2.0)
		4, 12, 15:
			await _cast()
			while g.modifiers.casts > 0:
				await process_frame
			_say("hit", id)
			await _wait(2.6)
		5:
			g.modifiers.row_clock = 18.9
			await _wait(1.1)
			_say("hit", id)
			await _wait(1.8)
		6, 8, 9:
			_force(id)
			await _play()
			_say("hit", id)
			await _wait(2.0 if id != 6 else 2.4)
			for k in 2 if id == 8 else 0:       # she walks while the board is stopped: that is what the next matches give
				await _play()
				await _wait(1.6)
			await _wait(1.4 if id == 9 else 0.0)
		7:
			g.phase = 6
			for k in ["sand", "metal", "mummy"]:
				g.set(k + "_timer", {"sand": 2.2, "metal": 3.6, "mummy": 5.0}[k])
			g.modifiers._read_waves()
			await _wait(2.3)
			_say("hit", id)
			await _wait(4.4)
		10, 11:
			var pair := _pair(id)
			await _drag(pair[0], pair[1], 0.8, 0.7)
			_say("hit", id)
			await _wait(1.5)
		13, 14:
			for p in [Vector2i(1, 6), Vector2i(4, 7), Vector2i(2, 8)]:
				b.make_red_mummy(p)
			await _wait(1.2)
			_say("hit", id)
			await _wait(3.6)
	g.free()
	await process_frame


## A trade off the row that makes a match and no trade of a row does better: [from, to].
func _pair(id: int) -> Array:
	var b = g.board
	var dirs := [Vector2i(0, 1), Vector2i(0, -1)] if id == 11 else [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	for r in range(7, 11):
		for c in b.COLS:
			for d in dirs:
				var q: Vector2i = Vector2i(c, r) + d
				if q.x < 0 or q.x >= b.COLS or q.y >= b.ROWS or b.grid[r][c] == null or b.grid[q.y][q.x] == null:
					continue
				var x = b.grid[r][c]
				b.grid[r][c] = b.grid[q.y][q.x]
				b.grid[q.y][q.x] = x
				var ok: bool = not b.find_matches().is_empty()
				b.grid[q.y][q.x] = b.grid[r][c]
				b.grid[r][c] = x
				if ok:
					return [Vector2i(c, r), q]
	return [Vector2i(2, 8), Vector2i(2, 8) + dirs[0]]
