extends SceneTree
## Bakes the stones of the Codex (assets/art/codex/<id>.png) out of the game itself: every kind of block is put on a frozen
## board and photographed one by one, alone, with the game's own light and shaders over a clear ground. Needs a window:
##   godot --path . -s res://tests/bake_codex_stones.gd -- --fresh [--only chameleon,eclipse] [--out res://assets/art/codex/]
## Run it again after a block is added or its look changes, then import the new pictures. A kind the board does not know
## yet (Codex.Entries.block_known) is skipped.

const PX_SIZE := 288             # picture; the stone fills about 80% of it
const ZOOM := 1.24               # cells seen across

var Entries                      # scripts/ui/codex_data.gd, loaded late: it names the autoloads
var game
var out_dir := "res://assets/art/codex/"
var only: PackedStringArray = []


func _initialize() -> void:
	root.gui_disable_input = true
	var a := OS.get_cmdline_user_args()
	for i in a.size() - 1:
		if a[i] == "--out":
			out_dir = a[i + 1]
		elif a[i] == "--only":
			only = a[i + 1].split(",")
	game = load("res://scripts/game_3d.gd").new("anubis")
	Entries = load("res://scripts/ui/codex_data.gd")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	await _wait(0.4)
	game.probe_lock = true
	game.skip_intro()
	await _wait(0.6)
	game.demo_reset(11, 8)
	game.board.running = false
	game.board.rise_offset = 0.0
	var vp := SubViewport.new()
	vp.size = Vector2i(PX_SIZE, PX_SIZE)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	var e: Environment = game.env.duplicate()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color.BLACK
	e.glow_enabled = false       # the glow has no alpha: it would leave a dark veil around the stone
	cam.environment = e
	cam.fov = 14.0
	cam.near = 0.5
	cam.far = 60.0
	vp.add_child(cam)
	cam.current = true
	var at := Vector2i(2, 6)
	var done := 0
	for id in Entries.BLOCKS:
		if (not only.is_empty() and not id in only) or not Entries.block_known(id):
			continue
		game.demo_reset(11, 8)
		game.board.running = false
		game.board.rise_offset = 0.0
		for r in Board.ROWS:
			for c in Board.COLS:
				game.board.grid[r][c] = null
		var b: Dictionary = game.board.new_block(Entries.bake_symbol(id))
		Entries.dress(b, id)
		game.board.grid[at.y][at.x] = b
		game.sun_light.shadow_enabled = false      # the walls of the well would keep the stone in the shade
		await _wait(0.5)
		var P = game.pieces.get(b.uid)
		if P == null:
			print("RESULT FAIL no piece for ", id)
			continue
		var stone: MeshInstance3D = P.mi
		_only_stone(stone)
		var c3 := stone.global_position
		var dist := (ZOOM * 0.5) / tan(deg_to_rad(7.0))
		cam.global_position = c3 + Vector3(-0.17, 0.20, 1.0).normalized() * dist
		cam.look_at(c3 + Vector3(0, 0, 0.12))
		game.process_mode = Node.PROCESS_MODE_DISABLED
		stone.rotation = Vector3.ZERO
		var img: Image
		var best := -1.0
		for take in (24 if id == "ink" else 1):       # its pigments drift: the take with the most colours stays
			stone.set_instance_shader_parameter("seed", 3.0 + 1.37 * take)
			await _wait(0.1)
			await RenderingServer.frame_post_draw
			var shot := vp.get_texture().get_image()
			var c := _colours(shot) if id == "ink" else 0.0
			if c > best:
				best = c
				img = shot
		img.convert(Image.FORMAT_RGBA8)
		img.fix_alpha_edges()
		img.save_png(ProjectSettings.globalize_path(out_dir + id + ".png"))
		game.process_mode = Node.PROCESS_MODE_INHERIT
		print("baked ", id, " key=", P.key, " used=", img.get_used_rect())
		done += 1
	print("RESULT baked ", done, " stones")
	quit(0)


## How many different pigments the picture shows, plus the share of the stone they cover.
func _colours(img: Image) -> float:
	var bins := {}
	var all := 0
	for y in range(40, 248, 6):
		for x in range(40, 248, 6):
			var p := img.get_pixel(x, y)
			all += 1
			if p.s > 0.42 and p.a > 0.9:
				bins[int(p.h * 12.0)] = int(bins.get(int(p.h * 12.0), 0)) + 1
	var seen := 0
	var cover := 0
	for k in bins:
		cover += bins[k]
		seen += 1 if float(bins[k]) > all * 0.02 else 0
	return seen + minf(1.0, float(cover) / float(all) * 1.6)


## Layer 20 is the photo: only this stone is seen by the camera, everything keeps its light.
func _only_stone(stone: MeshInstance3D) -> void:
	for n in game.world.find_children("*", "VisualInstance3D", true, false):
		if n is Light3D:
			n.light_cull_mask = 0xFFFFF
			n.layers |= 1 << 19
		else:
			n.layers = n.layers & ~(1 << 19)
	stone.layers |= 1 << 19
	var cam := root.get_children().filter(func(n): return n is SubViewport)[0].get_child(0) as Camera3D
	cam.cull_mask = 1 << 19
