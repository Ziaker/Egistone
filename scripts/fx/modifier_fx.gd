extends Node
## What the player sees of the daily modifiers (scripts/modes/modifiers.gd). The stone itself tells everything
## (docs/tile-effects-rule.md): a block about to change trembles and heats for 0.6 s; then it takes the metal or the sand, is
## bandaged, or makes the turn of the Ankh of Return and lands as the new block. No text and no overlay.

const FORGE_TIME := 0.34         # s: the punch of a block that just became metal (as in the curse of the boss)
const SAND_TIME := 0.45          # s: the sand veil closing over the face
const TURN_TIME := 0.56          # s: the approved "Virada do Ankh"
const SHUFFLE_SWEEP := 0.12      # s between the lowest and the highest row when the whole board turns
const CLEAR_SHOW := 0.20         # s a block taken by a line in the middle of its turn shows its new face before it breaks
const CARD_FLIP := 0.42          # s: the four spell cards turning over
## Bare stone, linen, clay and ink have no carved symbol to light up: their warning is the tremble alone.
const NO_HEAT := ["scale", "mummy", "seal", "ink"]
const STILL_WARN := 0.9          # reduced motion: how far the face of one of those brightens instead of trembling
const LINEN_FADE := 0.05         # s: the linen goes quiet when its block is gone
const STILL := [Vector3.ZERO, 0.0, 1.0, 0.0, 0.0]

var game
var heating := {}               # uid -> 0..1 of its warning
var forge := {}                 # uid -> s left
var veil := {}                  # uid -> s left
var turns := {}                 # uid -> {was, was_key, t, soft, shown}
var flip: Tween                 # the spell cards turning over; the new spells sit down half way
var linen := []                 # sounds of the linen still closing: {b, voice, frame, db, out}


func setup(p_game) -> void:
	game = p_game


# =====================================================================================================
# Warnings and changes
# =====================================================================================================

func warn(jobs: Array, total: float) -> void:
	heating.clear()
	for job in jobs:
		if float(job.t) < total and String(job.to) != "wild":
			heating[int(job.uid)] = clampf(1.0 - float(job.t) / total, 0.0, 1.0)


## The block took its new material: steel closes with a punch and a cold glint, sand falls over the face.
func forged(p: Vector2i, b: Dictionary, sp: String) -> void:
	var at := _at(p, b)
	if sp == "sand":
		veil[int(b.uid)] = SAND_TIME
		game._sand_burst(at + Vector3(0, 0.3, 0.2), 9, 0.8)
		game._sfx("sand_crumble", 0.86 + 0.02 * p.x, -7.0, 0.12)
		Settings.haptic(8, 0.25)
		return
	forge[int(b.uid)] = FORGE_TIME
	game.metal_fx.glint(at + Vector3(randf_range(-0.36, 0.36), 0.43, 0.42))
	game.metal_fx.glint(at + Vector3(0.43, randf_range(-0.36, 0.36), 0.42))
	if game.time - float(game.sfx_last.get("metal_wave", -10.0)) > 0.35:   # a whole row rings once
		game._metal_sfx("wave", 1.0, -5.0)
	game._shake(0.10)
	Settings.haptic(16, 0.4)


## The linen starts to close over the block (8: its own colour, 9: crimson).
func wrapped(p: Vector2i) -> void:
	game._wrap_start_fx(p, false)
	var voice: AudioStreamPlayer = game._sfx("anubis_mummy_wrap", 1.0, -4.0)
	if voice != null:
		linen.append({"b": game.board.grid[p.y][p.x], "voice": voice, "frame": game.sfx_used[voice][0], "db": voice.volume_db, "out": 0.0})


## The clip ends with the snap of the closed linen: a block that left before it takes its sound along.
func _process(delta: float) -> void:
	for i in range(linen.size() - 1, -1, -1):
		var L: Dictionary = linen[i]
		if not L.voice.playing or game.sfx_used[L.voice][0] != L.frame:   # over, or the voice plays something else now
			linen.remove_at(i)
		elif L.out > 0.0 or L.b == null or L.b.s == Board.S.CLEAR or not _on_board(L.b):
			L.out += delta
			L.voice.volume_db = L.db - 60.0 * L.out / LINEN_FADE
			if L.out >= LINEN_FADE:
				L.voice.stop()


func _on_board(b: Dictionary) -> bool:
	return game.board.grid.any(func(row): return row.any(func(q): return is_same(q, b)))


func red_mummy_ready(_p: Vector2i) -> void:
	game._sfx("anubis_mummy_ready", 0.74, -4.0)
	game._shake(0.10)


## Modifier 6: the stack is pushed up with the sound of the raise.
func raised() -> void:
	game._sfx("raise", 0.86, -4.0)
	game._shake(0.12)
	Settings.haptic(12, 0.3)


func turned(_p: Vector2i) -> void:
	game._sfx("anubis_ankh_place", randf_range(0.97, 1.05), -5.0, 0.12)
	Settings.haptic(10, 0.3)


func shuffled() -> void:
	game._sfx("anubis_ankh_place", 0.90, -3.0)
	game._shake(0.10)
	Settings.haptic(16, 0.35)


func _at(p: Vector2i, b: Dictionary) -> Vector3:
	var v: Vector2 = game.board.visual_pos(p.y, p.x, b) + Vector2(40, 40)
	return Vector3(v.x / game.PX, -v.y / game.PX, game.Z_PIECE)


## [offset, tilt, scale, heat, flash] added to the pose of a block (game_3d._pose_piece).
func pose(P: Dictionary, b: Dictionary, delta: float) -> Array:
	var uid := int(b.uid)
	var out := STILL
	if heating.has(uid):
		var k: float = heating[uid]
		var amp := (0.012 + 0.036 * k) * (0.0 if Settings.reduce_motion() else 1.0)
		out = [Vector3(sin(game.time * 61.0 + P.phase) * amp, cos(game.time * 53.0 + P.phase * 1.7) * amp * 0.7, 0.10 * k),
			sin(game.time * 47.0 + P.phase) * amp * 1.7, 1.0 + 0.07 * k * k, 0.25 + 0.75 * k,
			STILL_WARN * k if Settings.reduce_motion() and b.sp in NO_HEAT else 0.0]   # a slow brightening, not a flash
	if forge.has(uid):
		var f := float(forge[uid]) / FORGE_TIME
		out = [Vector3(0, 0, 0.16 * f), 0.0, 1.0 + (0.10 if Settings.reduce_motion() else 0.22) * f * f, f * f,
			0.75 * f * f * Settings.flash_scale()]
		forge[uid] = float(forge[uid]) - delta
		if forge[uid] <= 0.0:
			forge.erase(uid)
	if veil.has(uid):
		var v := float(veil[uid]) / SAND_TIME
		game._ip(P.mi, "sand_film", 1.0 - v)
		game._ip(P.mi, "sand_wear", v)
		out = [Vector3.ZERO, 0.0, 1.0 + 0.06 * sin(v * PI), 0.5 * v * v, 0.0]
		veil[uid] = float(veil[uid]) - delta
		if veil[uid] <= 0.0 or b.sp != "sand":
			veil.erase(uid)
	return out


# =====================================================================================================
# The turn of the Ankh on any number of blocks
# =====================================================================================================

## `b` is already the new block in the grid; `was` is a copy of what it was. `soft`: the whole board turns at once, so the
## light of the landing is lower.
func turn(b: Dictionary, was: Dictionary, delay := 0.0, soft := false) -> void:
	veil.erase(int(b.uid))   # the turn itself brings the sand
	turns[int(b.uid)] = {"was": was, "was_key": game._mat_key(was), "t": -delay, "soft": soft, "shown": ""}


## Poses a turning block (true) until it lands. A line that takes it hurries the turn, so that the player still sees what the
## block became before it breaks.
func pose_turn(P: Dictionary, b: Dictionary, r: int, c: int, delta: float) -> bool:
	var uid := int(b.uid)
	if not turns.has(uid):
		return false
	var T: Dictionary = turns[uid]
	var taken: bool = b.s == Board.S.CLEAR
	if taken and P.state != Board.S.CLEAR:   # what game_3d does when a piece enters a line
		P.clear_t = 0.0
		P.clear_total = b.timer
		if not game.break_plan.has(Vector2i(c, r)):
			game.new_clears.append(Vector2i(c, r))
	T.t += delta * (maxf(1.0, (TURN_TIME - float(T.t)) / maxf(float(b.timer) - CLEAR_SHOW, 0.001)) if taken else 1.0)
	var p := clampf(float(T.t) / TURN_TIME, 0.0, 1.0)
	var mi: MeshInstance3D = P.mi
	if p >= 1.0:
		turns.erase(uid)
		game._ankh_fx_zero(mi)
		game._ipc.erase(mi.get_instance_id())
		P.key = ""
		if not taken:
			b.pop = 0.0
		return false
	var ks := clampf(p / 0.66, 0.0, 1.0)
	var e := ks * ks * (3.0 - 2.0 * ks)
	var face := "new" if e >= 0.5 else "old"   # not the mesh: gold, sand and the wildcard share it with the plain stone
	if T.shown != face:
		T.shown = face
		var key: String = game._mat_key(b) if e >= 0.5 else T.was_key
		mi.mesh = game.meshes[key]
		mi.material_override = game.mats[key]
		game._ankh_fx_apply_visual(mi, b if e >= 0.5 else T.was)
		if e >= 0.5:
			game._ip(mi, "crack", 0.0)   # the cracks of a tapped rock leave with its face
	var lift := sin(PI * ks)
	var land := (p - 0.66) / 0.34
	var pos := _at(Vector2i(c, r), b)
	var rot := Vector3.ZERO
	var sc: Vector3 = Vector3.ONE * game.PIECE_SCALE
	if Settings.reduce_motion():
		sc *= 1.0 - 0.10 * lift   # no spin: the stone only breathes in while the new face comes
	else:
		rot = Vector3(0.13 * lift, TAU * e, 0.07 * lift * sin(PI * ks * 2.0 + float(P.phase)))
		pos += Vector3(0.0, 0.03 * lift, 0.42 * lift)
		sc *= 1.0 + (0.02 if T.soft else 0.10) * lift
		if land > 0.0:
			var wave := exp(-land * 4.2) * sin(land * PI * 2.2)
			sc.x *= 1.0 + 0.15 * wave
			sc.y *= 1.0 - 0.12 * wave
			pos.y -= 0.02 * maxf(0.0, wave)
	var power := 0.45 if T.soft else 1.0
	mi.set_instance_shader_parameter("hover", power * 1.6 * (lift if land <= 0.0 else exp(-land * 2.4)))
	mi.set_instance_shader_parameter("glow", power * (0.95 * lift + (0.85 * exp(-land * 1.7) if land > 0.0 else 0.0)))
	mi.set_instance_shader_parameter("heat", 0.30 * lift)
	mi.set_instance_shader_parameter("flash", power * 0.85 * exp(-land * 2.9) * Settings.flash_scale() if land > 0.0 else 0.0)
	mi.set_instance_shader_parameter("dim", 0.0)
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc
	P.pos = pos
	P.rot = rot
	P.sc = sc
	P.state = b.s
	P.born = 0.0
	return true


# =====================================================================================================
# Spell cards (3) and marks of the drag (10, 11)
# =====================================================================================================

## The four cards turn over together; `swap` seats the new spells while they show their edge. Reduced motion: they fade out
## and come back with the new spells.
func flip_cards(swap: Callable) -> void:
	if is_inside_tree():
		game._sfx("card_pick", 1.0, -6.0)
	if not is_inside_tree() or game.hudb_left_cards.is_empty():
		swap.call()
		return
	flip = create_tween()
	var tw := flip
	var show := _card_light if Settings.reduce_motion() else _card_width
	tw.tween_method(show, 1.0, 0.0, CARD_FLIP * 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(swap)
	tw.tween_method(show, 0.0, 1.0, CARD_FLIP * 0.58).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func flipping() -> bool:
	return flip != null and flip.is_valid() and flip.is_running()


func _card_width(k: float) -> void:
	for card in game.hudb_left_cards:
		(card as Control).scale.x = maxf(k, 0.02)


func _card_light(k: float) -> void:
	for card in game.hudb_left_cards:
		(card as Control).modulate.a = clampf(k, 0.0, 1.0)


## Where the finger pulls the held block, in cells from its centre.
func _pull() -> Vector2:
	var b = game.board
	return (Vector2(b.drag_px, b.drag_py) - b.cell_center(b.drag_cell)) / Board.CELL


## The marks beside the block give way when the finger leaves its row.
func side_focus() -> float:
	return clampf(1.0 - 2.0 * absf(_pull().y), 0.0, 1.0)


## The corner marks of the approved drag, on the cells above, below and on the diagonals the block can trade with.
func draw_drag_marks(ci: Control, breathe: float, diagonal: bool, vertical: bool) -> void:
	var b = game.board
	var cell: Vector2i = b.drag_cell
	var pull := _pull()
	var dirs := []
	if vertical:
		dirs.append_array([Vector2i(0, -1), Vector2i(0, 1)])
	if diagonal:
		dirs.append_array([Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)])
	for d: Vector2i in dirs:
		var q := cell + d
		var ok: bool = b.vertical_ok(Vector2i(cell.x, mini(cell.y, q.y))) if d.x == 0 else b.can_swap_diagonal(cell, d)
		var qb = b._move_block(q.y, q.x)
		if not ok or (qb != null and qb.s != Board.S.IDLE):
			continue
		var dir := Vector2(d).normalized()
		var focus := clampf(pull.dot(dir) / 0.5, 0.0, 1.0) * clampf(1.0 - 2.2 * absf(pull.cross(dir)), 0.0, 1.0)
		var alpha: float = game.drag_mark_alpha
		var col := Color(1.0, 0.85, 0.45).lerp(Color(1.0, 0.96, 0.78), focus)
		col.a = (0.42 + 0.58 * focus) * alpha
		var o: Vector2 = game.BOARD_POS + Vector2(q.x, q.y) * Board.CELL - Vector2(0.0, b.rise_offset)
		var arm := 13.0 + 9.0 * focus
		var inset := 9.0 + breathe * (1.0 - 0.5 * focus) - 5.0 * focus
		var thick := 2.4 + 1.8 * focus
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var p := o + corner * Board.CELL + (Vector2.ONE - corner * 2.0) * inset
			var s := Vector2.ONE - corner * 2.0
			ci.draw_line(p, p + Vector2(arm * s.x, 0), col, thick, true)
			ci.draw_line(p, p + Vector2(0, arm * s.y), col, thick, true)
		if focus > 0.15:
			var mid := o + Vector2.ONE * Board.CELL * 0.5 - dir * (16.0 - 6.0 * focus)
			var side := dir.orthogonal() * 10.0
			ci.draw_polyline(PackedVector2Array([mid - dir * 7.0 + side, mid + dir * 5.0, mid - dir * 7.0 - side]),
				Color(1.0, 0.96, 0.8, focus * alpha), 3.4, true)


## Modifier 19: torn-paper plaque at the top of the board declaring the required sequence (>= X) and countdown.
func draw_seq_goal(ci: Control) -> void:
	if game.modifiers == null or not game.modifiers.seq_goal_active():
		return
	var target: int = game.modifiers.seq_goal_target()
	var left: float = maxf(0.0, game.modifiers.seq_goal_left())
	var total: float = maxf(0.1, game.modifiers.seq_goal_total())
	var share := clampf(left / total, 0.0, 1.0)
	var urgent := left <= 5.0
	var pulse := 0.0 if (not urgent or Settings.reduce_motion()) else 0.5 + 0.5 * sin(game.time * 12.0)
	var w := 284.0
	var h := 72.0
	var x: float = game.BOARD_POS.x + (float(Board.COLS) * Board.CELL - w) * 0.5
	var y: float = game.BOARD_POS.y + 52.0
	var back_col: Color = Color("b23a32").lerp(Color("d65a44"), pulse * 0.45) if urgent else game._hudb_god_cols().acc
	if game.hudb_serif == null:
		game.hudb_serif = game.hudb_font()
	var fnt: Font = game.hudb_serif
	# offset back card + front torn parchment card (same HUD B paper recipe as score/phase cards)
	ci.draw_set_transform(Vector2(x, y), deg_to_rad(-1.0 if not urgent else (-1.0 + sin(game.time * 24.0) * (0.0 if Settings.reduce_motion() else 0.8))))
	game._hudb_paper(ci, "phase_back", Rect2(7, 7, w, h), back_col, false, false)
	game._hudb_paper(ci, "phase_front", Rect2(0, 0, w, h), game.HUDB_PAPER, false, true)
	# top caption + target sequence (>= X) + countdown (s)
	var cap := String(tr("MOD_19_HUD"))
	var goal_txt := "≥ %d×" % target
	var time_txt := "%ds" % maxi(0, ceili(left))
	var sepia: Color = game.HUDB_SEPIA
	var time_col := Color("a93228") if urgent else sepia
	ci.draw_string(fnt, Vector2(18, 21), cap, HORIZONTAL_ALIGNMENT_LEFT, 160, 14, Color(sepia, 0.82))
	ci.draw_string(fnt, Vector2(18, 46), goal_txt, HORIZONTAL_ALIGNMENT_LEFT, 150, 26, sepia)
	ci.draw_string(fnt, Vector2(w - 116, 46), time_txt, HORIZONTAL_ALIGNMENT_RIGHT, 98, 28, time_col)
	# hatched countdown bar (matches _draw_hudb_phase)
	var bx := 18.0
	var by := 54.0
	var bw := w - 36.0
	var bh := 10.0
	var fill := bw * share
	var bar_tint := Color(0.76, 0.24, 0.20, 0.72) if urgent else Color(0.87, 0.48, 0.24, 0.58)
	if fill > 0.5:
		ci.draw_rect(Rect2(bx, by, fill, bh), bar_tint)
		ci.draw_texture_rect(game._hudb("hatch_tight"), Rect2(bx, by, fill, bh), true)
	var o := Vector2(bx, by)
	var pts := PackedVector2Array([o, o + Vector2(bw * 0.5, 0.4), o + Vector2(bw, 0), o + Vector2(bw + 0.3, bh),
		o + Vector2(bw * 0.5, bh - 0.3), o + Vector2(0, bh), o])
	ci.draw_polyline(pts, sepia, 1.9, true)
	ci.draw_set_transform(Vector2.ZERO)
