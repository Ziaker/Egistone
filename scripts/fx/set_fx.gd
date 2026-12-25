extends "res://scripts/fx/vfx_kit.gd"
## Effects of Set, the drummer (docs/art-previews/magias-set-2026-12-24): what the spells share. Only a run with Set, or a fight against
## him (or any run with modifier 3, which draws his spells), builds this. set_barrel_fx.gd is the drum block: spell 3 and the first curse of the boss; set_curses_fx.gd has his other three curses.
## The three parts listen to the rules and never change them: set_copy_fx.gd (the beat that copies), set_drum_fx.gd (matches while
## the drumming lasts), set_rhythm_fx.gd (the blocks to tap in time and the musical blocks).
## The creator chose look A of the copy and of the rhythm and the five drum breaks shuffled (2026-12-24). The other looks are still here, switched off:
## --set-copy=A|B  --set-rhythm=A|B  --set-drum=1..5 (0 = the shuffled five); in the console `setlook`.

const Cli = preload("res://scripts/util/cli.gd")
const CopyFx = preload("res://scripts/fx/set_copy_fx.gd")
const DrumFx = preload("res://scripts/fx/set_drum_fx.gd")
const RhythmFx = preload("res://scripts/fx/set_rhythm_fx.gd")
const BarrelFx = preload("res://scripts/fx/set_barrel_fx.gd")
const CursesFx = preload("res://scripts/fx/set_curses_fx.gd")
const PIECE = preload("res://scripts/fx/set_piece.gdshader")
const HOOP = preload("res://scripts/fx/set_hoop.gdshader")
const RIPPLE = preload("res://scripts/fx/set_ripple.gdshader")
const CALL = preload("res://scripts/fx/set_call.gdshader")
const SHEET = preload("res://scripts/fx/set_sheet.gdshader")
const OUTLINE = preload("res://scripts/fx/set_outline.gdshader")
const ZIGZAG = preload("res://assets/art/set_fx/zigzag_albedo.png")

const BEAT := 0.52                      # s of one beat, half of RhythmGame.RHYTHM_STEP: every effect of Set keeps this time
const SKIN := Color("fadab0")
const ZIG := Color("d35b3b")
const WOOD := Color("723d33")
const BRASS := Color("ffce62")
const FACE_Z := 0.21                    # from the centre of a block to its face, at the scale of the board
const MAX_POOL := 80

## For the sound (the coordinator makes it): each one comes at the frame of the picture.
signal mallet_hit(cell: Vector2i, strike: int)
signal copy_landed(cell: Vector2i)
signal drum_break(style: int, cells: Array)
signal beat(n: int)
signal rhythm_hit(cell: Vector2i)
signal rhythm_miss(cell: Vector2i)
signal drum_born(cell: Vector2i, boss: bool)              # a block became a drum (the blow)
signal drum_torn(cell: Vector2i, boss: bool)              # the skin gave way under the finger
signal drum_beat(cell: Vector2i, left: int)               # beat of the boss's drum, and the ones still to come
signal drum_gone(cell: Vector2i, torn: bool, boss: bool)  # it left in a match

var game
var copy
var drum
var rhythm
var barrel
var curses                              # signal, mallet and order of the boss
var still := false                      # the game is stopped (pause, choice, 3-2-1, shop, Ankh, end of the run): what the boss does stands too
var clock := 1.0                        # 0 while an eclipse of the shop holds the clocks of the board; the taps are still answered
var _over := false                      # he fell, or the stack did
var beat_t := 0.0                       # clock of the beat, in beats
var _cuts := {}                         # "gore_sun" -> [{mesh, at, raw}]
var cuts_ready := false                 # the pieces of cuts.glb and the hoop were read (only a run that casts his spells reads them)
var _dyed := {}
var _acts: Array = []                   # moving pieces {n, t, dur, fn, pool}
var _pool: Array = []
var _hoop_mesh: Mesh
var _hoop_mat: ShaderMaterial
var _hoops: Array = []
var _ripples: Array = []
var _ripple_mat: ShaderMaterial
var _ripple_quad: QuadMesh
var rush := 1.0                         # how much faster the pieces made now play, so that a break ends before the blocks above fall
var _bodies := {}                       # symbol -> the block cut across at seven heights, so that it bends
var _skins: Array = []                  # free nodes that wear the skin of the spells
var _waist_line: ShaderMaterial


## Everything is read and made here, a piece per frame while the run loads: nothing of it may wait for a file in the middle of play.
func setup(p_game) -> void:
	game = p_game
	copy = CopyFx.new()
	drum = DrumFx.new()
	rhythm = RhythmFx.new()
	barrel = BarrelFx.new()
	curses = CursesFx.new()
	for part in [copy, drum, rhythm, barrel, curses]:
		part.fx = self
		part.game = game
		add_child(part)
	_waist_line = ShaderMaterial.new()
	_waist_line.shader = OUTLINE
	_hoop_mat = ShaderMaterial.new()
	_hoop_mat.shader = HOOP
	_hoop_mat.set_shader_parameter("albedo_tex", ZIGZAG)
	_hoop_mat.set_shader_parameter("noise_tex", game.STONE_NOISE)
	_ripple_mat = ShaderMaterial.new()
	_ripple_mat.shader = RIPPLE
	_ripple_quad = QuadMesh.new()
	_ripple_quad.size = Vector2(7.0, 7.0)
	await game._breathe()
	if game.plays_set():                          # only a run that casts his spells cuts a block open
		await _read_cuts()
	copy.setup()
	await game._breathe()
	barrel.ready_up()
	await game._breathe()
	await barrel.make_all(not game.plays_set())
	curses.ready_up()
	for a in Cli.user_args():
		for what in ["copy", "rhythm", "drum"]:
			if a.begins_with("--set-%s=" % what):
				set_look(what, a.get_slice("=", 1))


## The pieces only a run that casts his spells reads: a kit made for the boss can take them when modifier 3 draws his spells.
func ready_for_play() -> void:
	if cuts_ready:
		return
	await _read_cuts()


func _read_cuts() -> void:
	var root: Node = (load("res://assets/art/set_fx/cuts.glb") as PackedScene).instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var w := String(mi.name).split("_")
		var raw := -1
		for k in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(k)
			if m != null and m.resource_name.begins_with("raw"):
				raw = k
		var key := "%s_%s" % [w[0], w[1]]
		if not _cuts.has(key):
			_cuts[key] = []
		_cuts[key].append({"mesh": mi.mesh, "at": mi.position, "raw": raw, "i": int(w[2])})
	root.free()
	for key in _cuts.keys():
		_cuts[key].sort_custom(func(a, b): return a.i < b.i)
		if key.begins_with("bar_"):
			_bodies[key.trim_prefix("bar_")] = _joined(_cuts[key])
			await game._breathe()
		if not (key.begins_with("hollow_") or key.begins_with("slat_")):
			_cuts.erase(key)
	_hoop_mesh = mesh_of("res://assets/art/set_fx/hoop.glb")
	drum.setup()
	cuts_ready = true
	await game._breathe()


## Each mesh of him with what it wears, for the warm-up of the loading (scripts/transitions/warmup.gd).
func pairs() -> Array:
	var out: Array = barrel.pairs()
	out.append([game.meshes["sun"], curses._skin("sun", 0, 0)])
	out.append([copy._mallet_mesh, copy._mallet_mat])
	if game.plays_set() and cuts_ready:
		out.append([_hoop_mesh, _hoop_mat])
		out.append([game.meshes["sun"], _skin_mat("sun", "sun", 0, 0, 0.0)])
		var bent := _skin_mat("sun", "sun", 4, 0, 0.0)
		bent.next_pass = _waist_line
		out.append([_bodies["sun"], bent])
		for kind in ["hollow", "slat"]:
			var part: Dictionary = _cuts[kind + "_sun"][0]
			out.append([part.mesh, range(part.mesh.get_surface_count()).map(func(k): return _inside(kind, "sun") if k == part.raw else game.ghost_mats["sun"])])
	return out


## The seven bars of a block as one mesh, without the faces of the cuts.
func _joined(bars: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	for bar in bars:
		for k in bar.mesh.get_surface_count():
			if k != bar.raw:
				st.append_from(bar.mesh, k, Transform3D(Basis(), bar.at))
	return st.commit()


func mesh_of(path: String) -> Mesh:
	var root: Node = (load(path) as PackedScene).instantiate()
	var m: Mesh = root.find_children("*", "MeshInstance3D", true, false)[0].mesh
	root.free()
	return m


## what: copy / rhythm with A or B; drum with 1..5 (0 = the five, shuffled).
func set_look(what: String, v: String) -> void:
	match what:
		"copy":
			copy.look = 1 if v.to_upper() == "B" else 0
		"rhythm":
			rhythm.look = 1 if v.to_upper() == "B" else 0
		"drum":
			drum.only = clampi(int(v), 0, DrumFx.STYLES.size())


func _process(delta: float) -> void:
	if game == null:
		return
	var fell: bool = game.boss != null and game.boss.defeated
	if (fell or game.collapse) != _over:
		_over = not _over
		if _over:
			curses.let_go()
	still = game.paused or (game.choosing_upgrade and not fell) or game.game_over or game.intro_active or game.counting \
		or game.spells.ankh_phase != "" or (game.shop != null and game.shop.visiting())
	clock = 0.0 if game.shop != null and game.shop.freezes() else 1.0
	if still:
		if game.collapse:                         # the stack comes down: what was in the air ends its way
			_play(delta)
		return
	if not fell:                                  # under the scene of the boss's fall only what was his goes on
		var before := int(beat_t)
		beat_t += delta / BEAT
		if int(beat_t) != before:
			beat.emit(int(beat_t))
		copy.tick(delta)
		drum.tick(delta)
		rhythm.tick(delta)
	barrel.tick(delta)
	curses.tick(delta)
	_play(delta)


func _play(delta: float) -> void:
	var i := 0
	while i < _acts.size():
		var a: Dictionary = _acts[i]
		a.t += delta * a.rate
		if a.t >= a.dur:
			a.n.visible = false
			a.pool.append(a.n)
			_acts.remove_at(i)
			continue
		if a.t >= 0.0:
			a.n.visible = true
			a.fn.call(a.n, a.t / a.dur, a.t)
		i += 1


# =====================================================================================================
# The blocks themselves
# =====================================================================================================

## Called for every block, every frame, after the board posed it: [offset, rotation, scale] or [].
func pose(P: Dictionary, b, delta: float) -> Array:
	var turning: bool = copy.busy(int(b.uid))   # a block on its way to be a copy, or in the X, wears only that
	if turning and P.has("bar"):
		barrel.undress(P, int(b.uid))
	var out: Array = [] if turning else barrel.pose(P, b, delta)
	if out.is_empty() and not turning:
		out = curses.pose(P, b, delta)
	if out.is_empty() and not turning:
		out = rhythm.pose(P, b, delta)
	if out.is_empty() and not turning:
		out = drum.pose(P, b, delta)
	if out.is_empty() and not turning and P.has("set_mat"):
		P.erase("set_mat")
		P.mi.material_override = game.mats[P.key]
	return _sum(_sum(_sum(out, copy.pose(P, b, delta)), barrel.shock(P, b, delta)), curses.column(P, b, delta))


func _sum(a: Array, b: Array) -> Array:
	if a.is_empty() or b.is_empty():
		return b if a.is_empty() else a
	return [a[0] + b[0], a[1] + b[1], a[2] * b[2]]


## The block left the board: true when an effect of Set already shows how it goes.
func take(uid: int, P: Dictionary) -> bool:
	curses.take(uid, P)
	if not (barrel.take(uid, P) or copy.take(uid, P) or drum.take(uid, P)):
		return false
	barrel.weak.erase(uid)
	barrel.drums.erase(uid)
	drum.jobs.erase(uid)
	P.mi.visible = false
	game.free_mis.append(P.mi)
	return true


func plain(key: String) -> bool:
	return key in game.NAMES


## Puts a block under the skin of the spells (set_skin.gdshaderinc). from = the symbol it was, for a copy.
func wear(P: Dictionary, mode: int, look: int, k1: float, k2: float, k3: float, march := 0.0, from := "") -> void:
	var src: String = from if from != "" else P.key
	var id := "set_%s>%s_%d_%d_%d" % [src, P.key, mode, look, int(march * 100.0)]
	if not game.mats.has(id):
		game.mats[id] = _skin_mat(src, P.key, mode, look, march)
	P.set_mat = id
	P.mi.material_override = game.mats[id]
	keys(P.mi, k1, k2, k3)


func keys(n: GeometryInstance3D, k1: float, k2: float, k3: float) -> void:
	game._ip(n, "wrap_white", k1)
	game._ip(n, "sand_wear", k2)
	game._ip(n, "sand_film", -k3)


## A node of its own under the skin of the spells: the whole block (mesh null = squeezed body) or a sheet of its face.
func skin(sym: String, mode: int, at: Vector3, sc: float, mesh: Mesh = null) -> MeshInstance3D:
	var n: MeshInstance3D = _skins.pop_back() if not _skins.is_empty() else null
	if n == null:
		n = MeshInstance3D.new()
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-1.5, -1.5, -1), Vector3(3, 3, 2.5))
		add_child(n)
	var id := "skin_%s_%d" % [sym, mode]
	if not _dyed.has(id):
		var m := _skin_mat(sym, sym, mode, 0, 0.0)
		if mode in [5, 6]:
			m.shader = SHEET
			m.next_pass = null
		elif mode == 4:
			m.next_pass = _waist_line
		_dyed[id] = m
	n.mesh = mesh if mesh != null else _bodies[sym]
	n.material_override = _dyed[id]
	lit_as(_dyed[id], sym)
	for pn in ["flash", "heat", "glow", "hover", "dim", "gilded", "wild", "crack", "dissolve", "alarm"]:
		game._ip(n, pn, 0.0)
	keys(n, 0.0, 0.0, 0.0)
	n.rotation = Vector3.ZERO
	n.scale = Vector3.ONE * sc
	n.position = at
	return n


func free_skin(n: MeshInstance3D, dur: float, fn: Callable) -> void:
	act(n, dur, 0.0, _skins, fn)


func _skin_mat(from: String, to: String, mode: int, look: int, march: float) -> ShaderMaterial:
	var a: ShaderMaterial = game.mats[from]
	var b: ShaderMaterial = game.mats[to]
	var m := ShaderMaterial.new()
	m.shader = PIECE
	for pn in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex", "night"]:
		m.set_shader_parameter(pn, b.get_shader_parameter(pn))
	m.set_shader_parameter("prev_albedo", a.get_shader_parameter("albedo_tex"))
	m.set_shader_parameter("prev_normal", a.get_shader_parameter("normal_tex"))
	m.set_shader_parameter("prev_fx", a.get_shader_parameter("fx_tex"))
	m.set_shader_parameter("zigzag_tex", ZIGZAG)
	m.set_shader_parameter("set_mode", mode)
	m.set_shader_parameter("set_look", look)
	m.set_shader_parameter("march", march)
	m.next_pass = b.next_pass
	return m


## A material of its own takes the light of the hour each time it is put on: the game only keeps its own list up to date.
func lit_as(m: ShaderMaterial, key: String) -> void:
	m.set_shader_parameter("night", game.mats[key].get_shader_parameter("night"))


## 1 at the beat, gone before the next one.
func pulse(phase := 0.0, double := false) -> float:
	var x := fposmod((beat_t - phase) * (2.0 if double else 1.0), 1.0)
	return exp(-x * 5.0) * smoothstep(0.0, 0.04, x)


# =====================================================================================================
# Pieces that fly: blocks cut open, hoops, ripples, grains
# =====================================================================================================

func act(n: Node3D, dur: float, delay: float, pool: Array, fn: Callable) -> void:
	n.visible = delay <= 0.0
	_acts.append({"n": n, "t": -delay, "dur": dur, "fn": fn, "pool": pool, "rate": rush})
	if delay <= 0.0:
		fn.call(n, 0.0, 0.0)   # no frame without the block between its own picture and this one


## The cut pieces of a block (hollow, slat), standing where the block stands.
func cut(kind: String, sym: String, at: Vector3, sc: float, delay := 0.0) -> Array:
	var out := []
	for part in _cuts["%s_%s" % [kind, sym]]:
		var n: MeshInstance3D = _pool.pop_back() if not _pool.is_empty() else null
		if n == null:
			n = MeshInstance3D.new()
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(n)
		n.mesh = part.mesh
		for k in part.mesh.get_surface_count():
			n.set_surface_override_material(k, _inside(kind, sym) if k == part.raw else game.ghost_mats[sym])
		for pn in ["flash", "glow", "hover", "dim", "gilded", "wild", "crack", "dissolve", "alarm", "fade", "prog", "gmode"]:
			game._ip(n, pn, 0.0)
		game._ip(n, "heat", 0.0)
		n.rotation = Vector3.ZERO
		n.scale = Vector3.ONE * sc
		n.position = at + part.at * sc
		n.visible = delay <= 0.0
		out.append({"n": n, "off": part.at * sc, "i": part.i})
	return out


## What shows inside a cut block: the hollow of a drum is dark, in the colour of the block.
func _inside(kind: String, sym: String) -> Material:
	if kind != "hollow":
		return game.raw_ghosts[sym]
	var id := "%s_%s" % [kind, sym]
	if not _dyed.has(id):
		var m := ShaderMaterial.new()
		m.shader = preload("res://scripts/fx/set_hollow.gdshader")
		m.set_shader_parameter("own", paint(sym))
		_dyed[id] = m
	return _dyed[id]


func fly(part: Dictionary, dur: float, delay: float, fn: Callable) -> void:
	act(part.n, dur, delay, _pool, fn)


func fade(n: GeometryInstance3D, v: float) -> void:
	game._ip(n, "fade", clampf(v, 0.0, 1.0))


## The rim of the drum as a ring of sound. radius(k) and gone(k) over the life 0..1.
func hoop(at: Vector3, r0: float, r1: float, dur: float, thick := 1.0, delay := 0.0) -> void:
	var n: MeshInstance3D = _hoops.pop_back() if not _hoops.is_empty() else null
	if n == null:
		n = MeshInstance3D.new()
		n.mesh = _hoop_mesh
		n.material_override = _hoop_mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-4, -4, -1), Vector3(8, 8, 2))
		add_child(n)
	n.position = at
	n.rotation = Vector3(0.0, 0.0, randf() * TAU)
	act(n, dur, delay, _hoops, func(m: MeshInstance3D, k: float, _t: float) -> void:
		var e := 1.0 - pow(1.0 - k, 2.4)
		m.set_instance_shader_parameter("radius", lerpf(r0, r1, e))
		m.set_instance_shader_parameter("thick", thick * (1.0 - 0.45 * k))
		m.set_instance_shader_parameter("gone", smoothstep(0.42, 1.0, k))
		m.set_instance_shader_parameter("glow", 0.28 + 0.5 * exp(-k * 9.0))
		m.set_instance_shader_parameter("wob", 1.0 - k)
		m.rotation.z += 0.012)


## The colour that says which block it was, dark enough to stand on bare hide.
func ink_of(sym: String) -> Color:
	var c := paint(sym)
	return c if c.get_luminance() < 0.70 else Color("3c57a0")


## Ripples of a struck skin across the board: `reach` = where the first ridge ends.
func ripple(at: Vector3, r0: float, reach: float, dur: float, ridges := 3, gap := 0.34, power := 1.0, delay := 0.0) -> void:
	var n: MeshInstance3D = _ripples.pop_back() if not _ripples.is_empty() else null
	if n == null:
		n = MeshInstance3D.new()
		n.mesh = _ripple_quad
		n.material_override = _ripple_mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
	n.position = at
	n.set_instance_shader_parameter("ridges", float(ridges))
	n.set_instance_shader_parameter("gap", gap)
	n.set_instance_shader_parameter("wide", clampf(reach / 2.9, 0.55, 1.0))
	act(n, dur, delay, _ripples, func(m: MeshInstance3D, k: float, _t: float) -> void:
		m.set_instance_shader_parameter("front", lerpf(r0, reach, k))
		m.set_instance_shader_parameter("power", power * (1.0 - smoothstep(0.45, 1.0, k))))


## Grains of skin, zigzag and stone thrown in a ring from `at`.
func grains(at: Vector3, n: int, v0: float, v1: float, colors: Array, r := 0.2, up := 1.2, size := 0.07) -> void:
	for i in n:
		var a := TAU * (float(i) + randf()) / n
		var d := Vector3(cos(a), sin(a), 0.0)
		if game.sand_grains.size() >= game.MAX_SAND_GRAINS:
			return
		var life := randf_range(0.35, 0.7)
		game.sand_grains.append({"p": at + d * r, "v": d * randf_range(v0, v1) + Vector3(0.0, up * randf(), randf_range(0.3, 1.6)), "life": life,
			"max": life, "s": size * randf_range(0.6, 1.5), "c": _flat(colors)})


## Splinters of stone and hide with corners (the chips of the seal block carry them).
func chips(at: Vector3, n: int, v: float, colors: Array, size := 0.09) -> void:
	for i in n:
		var a := TAU * randf()
		game._seal_chip(at + Vector3(cos(a), sin(a), 0.0) * 0.32, Vector3(cos(a) * v * randf_range(0.5, 1.2), sin(a) * v * randf_range(0.5, 1.2) + 0.9, randf_range(0.5, 1.8)),
			randf_range(0.35, 0.65), size * randf_range(0.6, 1.4), _flat(colors))


## One of the colours, as the unlit grains of the game want it.
func _flat(colors: Array) -> Color:
	return (colors[randi() % colors.size()] as Color).srgb_to_linear()


func paint(sym: String) -> Color:
	return game.ChameleonFx.PAINT[maxi(0, game.NAMES.find(sym))]


func piece_of(uid: int):
	return game.pieces.get(uid)


## The point that hides `p` from the camera at another depth: what is drawn there is seen exactly over it.
func over(p: Vector3, z: float) -> Vector3:
	var k := nearer(z) / nearer(p.z)
	return Vector3(3.0 + (p.x - 3.0) * k, game.EYE_Y + (p.y - game.EYE_Y) * k, z)


## The size that something needs at depth `z` to look as it does on the board.
func nearer(z: float) -> float:
	return (game.CAM_D + game.Z_MAP - z) / (game.CAM_D + game.Z_MAP - game.Z_PIECE)


func board_pos(cell: Vector2i) -> Vector3:
	var xy: Vector2 = game._cell_xy(cell)
	return Vector3(xy.x, xy.y, game.Z_PIECE)
