extends Control
## Card-choice motion chosen by the creator (2026-12-16, Option C "Revelação Solar") and the destruction of the
## unchosen slabs ("Ruptura"), shared by the spell-upgrade and relic-choice modals (scripts/game_3d.gd).
##
## Entrance: the real card slabs rise dark (silhouette), then a vertical blade of sunlight sweeps the screen from
## left to right. Where it passes, the slab takes its real colour (the lit copy is revealed by a clip), its glyph or
## icon ignites and pops, golden dust drifts off the beam and a sheen crosses each face. Effects stay below the head
## slab (which the modal keeps at z_index 100) and above the shade (this helper sits at z_index 10; its canvases are
## relative to it).
##
## Pick: the chosen slab presses in, rises to the centre, grows (1.40x for spells, 1.15x for relics) with a warm
## halo, a gold pulse ring and a sheen. Each unchosen slab is nudged away, trembles while gold cracks spread from
## the side facing the chosen card along a Voronoi mesh; then the slab vanishes and breaks into textured chunks made
## from a snapshot of the real card (glyph/icon, name, level and text stay on the shards), with stone powder, sand,
## chips and gold sparks. The layer fades out at 1.20-1.42 s and `closed` is emitted so the caller can apply the
## reward. Settings > reduce motion swaps all of this for a short fade + smooth rise.

signal closed

class FxCanvas extends Control:
	var fx
	var layer_name := ""
	func _draw() -> void:
		if fx != null:
			fx.paint_fx(self, layer_name)


const W := 720.0
const H := 1280.0

# Option C — Revelação Solar (same timeline as the approved prototype).
const C_RISE_T0 := 0.14
const C_RISE_STAG := 0.05
const C_RISE_DUR := 0.56
const C_RISE_DROP := 46.0
const C_END := 1.18
const C_SWEEP_T0 := 0.36
const C_SWEEP_DUR := 0.62
const C_SWEEP_X0 := -30.0
const C_SWEEP_X1 := 760.0

# Destruction after a pick (same timeline as the approved prototype).
const PICK_BURST := 0.17
const PICK_CLOSE := 1.20
const PICK_FADE := 0.22
const PICK_DONE := PICK_CLOSE + PICK_FADE

# Reduced-motion timings.
const RED_END := 0.20
const RED_CAN_PICK := 0.22
const RED_RISE := 0.25
const RED_CLOSE := 0.40
const RED_FADE := 0.14
const RED_DONE := RED_CLOSE + RED_FADE

const SAND_COL := Color(0.82, 0.69, 0.52)
const GOLD := Color(1.0, 0.78, 0.42)
const GOLD_HOT := Color(1.0, 0.93, 0.74)
const PALETTES := {
	"lapis": [Color("1b3366"), Color("24407a"), Color("2f4f8f"), Color("3c64b0"), Color("5a7fc8"), Color("142650")],
	"sand": [Color("5e3518"), Color("7a4a24"), Color("9c6136"), Color("c98b55"), Color("e0a56c"), Color("4a2a16")],
	"gold": [Color("6e4a12"), Color("8a5a14"), Color("b07a1e"), Color("e0a83a"), Color("f2c15a"), Color("5a3a0c")],
	"carnelian": [Color("4a1a12"), Color("5e2114"), Color("7a2a1c"), Color("b2462c"), Color("d8643e"), Color("35120d")],
}
const SIL_TINTS := {
	"lapis": Color(0.27, 0.32, 0.52), "sand": Color(0.36, 0.30, 0.27), "gold": Color(0.40, 0.33, 0.22),
	"carnelian": Color(0.38, 0.22, 0.20),
}
const POWDER := {
	"lapis": Color(0.60, 0.68, 0.88), "sand": Color(0.86, 0.74, 0.58), "gold": Color(0.90, 0.76, 0.46),
	"carnelian": Color(0.82, 0.52, 0.42),
}

var layer: Control
var reduced := false
var cards: Array = []
var t := 0.0
var _started := false
var _snap_frames := 0
var _snap_ready := false

var canv_glow: FxCanvas
var canv_add: FxCanvas
var canv_top: FxCanvas
var chunk_holder: Control
var soft_tex: ImageTexture

var beam_y0 := 325.0
var beam_y1 := 860.0
var beam_cy := 590.0
var beam_span := 535.0

var dust: Array = []
var chips: Array = []
var sparks: Array = []

var picked := false
var pick_i := -1
var pick_t := -1.0
var pick_start_center := Vector2.ZERO
var pick_target_center := Vector2.ZERO
var pick_target_scale := 1.4
var _entrance_done := false
var done := false


# ---------------------------------------------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------------------------------------------

## entries: Array of Dictionaries, one per card in the modal:
##   "panel": the StoneUi Panel already added to `layer`
##   "kind": "lapis" | "sand" | "gold" | "carnelian"
##   optional "pop": Control whose scale pops when the light reaches it (glyph / relic icon DrawBox)
##   optional "pop_center": Vector2, the pop control's centre in the panel's local coordinates
##   optional "glow_color": Color for the additive glow behind the icon when it ignites
##   optional "id": String stored as meta "choice_id" on the card root (probes / game logic)
func setup(layer_node: Control, entries: Array) -> void:
	layer = layer_node
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 10
	var settings := get_node_or_null("/root/Settings")
	reduced = settings != null and settings.has_method("reduce_motion") and bool(settings.reduce_motion())
	soft_tex = _make_soft_tex()
	canv_glow = _make_canvas("glow", true, -5)
	add_child(canv_glow)
	canv_add = _make_canvas("add", true, 5)
	add_child(canv_add)
	canv_top = _make_canvas("top", false, 6)
	add_child(canv_top)
	chunk_holder = Control.new()
	chunk_holder.position = Vector2.ZERO
	chunk_holder.size = Vector2(W, H)
	chunk_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chunk_holder.z_index = 7
	add_child(chunk_holder)
	for i in entries.size():
		_wrap_card(entries[i], i)
	_beam_setup()
	_setup_entrance_fx()
	if reduced:
		for card in cards:
			(card["root"] as Control).visible = true
	t = 0.0
	_started = true


func _make_canvas(layer_name: String, additive: bool, z: int) -> FxCanvas:
	var c := FxCanvas.new()
	c.fx = self
	c.layer_name = layer_name
	c.position = Vector2.ZERO
	c.size = Vector2(W, H)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.z_index = z
	if additive:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		c.material = m
	return c


func _make_soft_tex() -> ImageTexture:
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := float(n - 1) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a = pow(a, 1.35)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _wrap_card(entry: Dictionary, i: int) -> void:
	var panel: Panel = entry["panel"]
	var kind: String = String(entry.get("kind", "lapis"))
	var pos: Vector2 = panel.position
	var sz: Vector2 = panel.size
	var w: float = sz.x
	var h: float = sz.y
	# Snapshot of the real card (panel + glyph/icon + labels) used to build the shatter chunks.
	var vp: SubViewport = null
	if not reduced:
		var dup: Node = panel.duplicate()
		if dup is Control:
			var dc := dup as Control
			dc.position = Vector2(4.0, 0.0)
			dc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dc.modulate = Color(1, 1, 1, 1)
			for ch in dc.get_children():
				if ch is StoneUi.Tilt:
					dc.remove_child(ch)
					ch.queue_free()
			if dc is CanvasItem:
				(dc as CanvasItem).material = null
		vp = SubViewport.new()
		vp.size = Vector2i(int(round(w)) + 8, int(round(h)) + 52)
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.gui_disable_input = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.add_child(dup)
		add_child(vp)
	# Wrapper root: clickable, transformed by the animations, sits above the shade (z 0) and helper (z 10).
	var root := Control.new()
	root.position = pos
	root.size = sz
	root.pivot_offset = sz * 0.5
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	root.z_index = 11 + i
	root.visible = false
	root.set_meta("choice_card", true)
	root.set_meta("choice_index", i)
	if entry.has("id"):
		root.set_meta("choice_id", String(entry["id"]))
	# Dark silhouette slab + clipped lit copy of the real card.
	var sil := StoneUi.panel(kind, Vector2.ZERO, sz)
	sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sil.modulate = SIL_TINTS.get(kind.trim_suffix("_plain"), Color(0.30, 0.30, 0.38))
	var clip := Control.new()
	clip.position = Vector2(-4, 0)
	clip.size = Vector2(w + 8.0, h + 52.0)
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sil)
	root.add_child(clip)
	if panel.get_parent() != null:
		panel.get_parent().remove_child(panel)
	panel.position = Vector2(4, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(panel)
	layer.add_child(root)
	var mat := panel.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("phase", -1.0)
	var pop: Control = entry.get("pop", null)
	var pop_center: Vector2 = entry.get("pop_center", sz * 0.5)
	if pop != null:
		pop.pivot_offset = pop_center - pop.position
		pop.scale = Vector2.ONE
	if reduced:
		clip.size = Vector2(w + 8.0, h + 52.0)
		sil.visible = false
		root.modulate = Color(1, 1, 1, 0)
		root.visible = true
	cards.append({
		"i": i, "root": root, "panel": panel, "sil": sil, "clip": clip, "pop": pop,
		"pop_offset": pop_center - sz * 0.5, "w": w, "h": h, "half": sz * 0.5, "size": sz,
		"rest_center": pos + sz * 0.5, "kind": kind,
		"glow_color": entry.get("glow_color", Color(1.0, 0.84, 0.55)),
		"snap_vp": vp, "snap_tex": null,
		"crack_edges": [], "crack_origin": Vector2.ZERO, "crack_max_r": 1.0, "chunk_nodes": [],
		"cur_center": pos + sz * 0.5, "cur_scale": 1.0, "rest_z": 11 + i,
	})


func _beam_setup() -> void:
	var min_y := 1e9
	var max_y := -1e9
	for card in cards:
		min_y = minf(min_y, float(card["rest_center"].y) - float(card["h"]) * 0.5)
		max_y = maxf(max_y, float(card["rest_center"].y) + float(card["h"]) * 0.5)
	beam_y0 = min_y - 95.0
	beam_y1 = max_y + 100.0
	beam_cy = (beam_y0 + beam_y1) * 0.5
	beam_span = beam_y1 - beam_y0


func card_root(i: int) -> Control:
	return cards[i]["root"] as Control


func can_pick() -> bool:
	if not _started or picked or done:
		return false
	return t >= (RED_CAN_PICK if reduced else C_END - 0.15)


# ---------------------------------------------------------------------------------------------------------------
# Process
# ---------------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _started:
		return
	t += delta / maxf(Engine.time_scale, 0.01)
	if not reduced and not _snap_ready:
		_snap_frames += 1
		if _snap_frames >= 3:
			_snap_ready = true
			for card in cards:
				var vp: SubViewport = card["snap_vp"]
				if vp != null:
					vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
					card["snap_tex"] = vp.get_texture()
	if not picked:
		if reduced:
			_entrance_reduced(t)
		elif t < C_END:
			_entrance_C(t)
		else:
			if not _entrance_done:
				_finalize_entrance()
			_update_idle_sheen(t)
	else:
		if reduced:
			_update_pick_reduced(t)
		else:
			_update_pick(t)
	if picked and not done:
		var u: float = t - pick_t
		if u >= (RED_DONE if reduced else PICK_DONE):
			done = true
			if layer != null and is_instance_valid(layer):
				layer.modulate = Color(1, 1, 1, 0)
			closed.emit()
	_redraw_fx()


func _redraw_fx() -> void:
	if canv_glow != null:
		canv_glow.queue_redraw()
	if canv_add != null:
		canv_add.queue_redraw()
	if canv_top != null:
		canv_top.queue_redraw()


func _set_pose(card: Dictionary, center: Vector2, rot_deg: float, sx: float, sy: float, alpha: float, z: int) -> void:
	var root: Control = card["root"]
	root.position = center - (card["half"] as Vector2)
	root.rotation = deg_to_rad(rot_deg)
	root.scale = Vector2(sx, sy)
	root.modulate = Color(1, 1, 1, alpha)
	root.z_index = z
	card["cur_center"] = center
	card["cur_scale"] = (absf(sx) + absf(sy)) * 0.5


func _set_phase(panel: Control, value: float) -> void:
	if panel.material is ShaderMaterial:
		(panel.material as ShaderMaterial).set_shader_parameter("phase", value)


func _finalize_entrance() -> void:
	_entrance_done = true
	for card in cards:
		var w: float = card["w"]
		var h: float = card["h"]
		(card["clip"] as Control).size = Vector2(w + 8.0, h + 52.0)
		(card["sil"] as Panel).visible = false
		var pop: Control = card["pop"]
		if pop != null:
			pop.scale = Vector2.ONE
		_set_pose(card, card["rest_center"], 0.0, 1.0, 1.0, 1.0, int(card["rest_z"]))


# ---------------------------------------------------------------------------------------------------------------
# Entrance C — Revelação Solar
# ---------------------------------------------------------------------------------------------------------------

func _sweep_x(time: float) -> float:
	var k: float = clampf((time - C_SWEEP_T0) / C_SWEEP_DUR, 0.0, 1.0)
	return lerpf(C_SWEEP_X0, C_SWEEP_X1, _ease_in_out_cubic(k))


func _sweep_inv(x: float) -> float:
	var lo: float = C_SWEEP_T0
	var hi: float = C_SWEEP_T0 + C_SWEEP_DUR
	for _k in 24:
		var mid: float = (lo + hi) * 0.5
		if _sweep_x(mid) < x:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


func _c_beam_alpha(time: float) -> float:
	if time < C_SWEEP_T0 - 0.02 or time > C_SWEEP_T0 + C_SWEEP_DUR + 0.08:
		return 0.0
	var a_in: float = _smooth(clampf((time - (C_SWEEP_T0 - 0.02)) / 0.10, 0.0, 1.0))
	var a_out: float = 1.0 - _smooth(clampf((time - (C_SWEEP_T0 + C_SWEEP_DUR - 0.07)) / 0.15, 0.0, 1.0))
	return a_in * a_out


func _entrance_reduced(time: float) -> void:
	var a: float = _smooth(clampf(time / RED_END, 0.0, 1.0))
	for card in cards:
		var root: Control = card["root"]
		root.visible = true
		root.modulate = Color(1, 1, 1, a)
		_set_phase(card["panel"], -1.0)


func _entrance_C(time: float) -> void:
	var sx_beam: float = _sweep_x(time)
	for card in cards:
		var root: Control = card["root"]
		var i: int = card["i"]
		var appear: float = clampf((time - (0.07 + C_RISE_STAG * i)) / 0.20, 0.0, 1.0)
		if appear <= 0.0:
			root.visible = false
			continue
		root.visible = true
		var w: float = card["w"]
		var h: float = card["h"]
		var rest_c: Vector2 = card["rest_center"]
		var rs: float = C_RISE_T0 + C_RISE_STAG * i
		var k: float = clampf((time - rs) / C_RISE_DUR, 0.0, 1.0)
		var e: float = _ease_out_cubic(k)
		var center := Vector2(rest_c.x, lerpf(rest_c.y + C_RISE_DROP, rest_c.y, e))
		var sc: float = lerpf(0.90, 1.0, e)
		_set_pose(card, center, 0.0, sc, sc, _smooth(appear), int(card["rest_z"]))
		var reveal: float = clampf((sx_beam - center.x) / sc + w * 0.5 + 4.0, 0.0, w + 8.0)
		(card["clip"] as Control).size = Vector2(reveal, h + 52.0)
		(card["sil"] as Panel).visible = reveal < (w + 8.0) - 0.8
		var tg: float = _sweep_inv(rest_c.x)
		var gs: float = time - tg
		var pop: Control = card["pop"]
		if pop != null:
			if gs >= 0.0 and gs < 0.55:
				pop.scale = Vector2.ONE * (1.0 + 0.22 * exp(-gs * 7.5) * sin(gs * 24.0))
			else:
				pop.scale = Vector2.ONE
		var sh_start: float = _sweep_inv(rest_c.x - w * 0.125) + 0.05
		var sh_k: float = clampf((time - sh_start) / 0.62, 0.0, 1.0)
		_set_phase(card["panel"], lerpf(-0.45, 1.45, _ease_in_out_sine(sh_k)))


func _update_idle_sheen(time: float) -> void:
	for card in cards:
		var rest_c: Vector2 = card["rest_center"]
		var sh_start: float = _sweep_inv(rest_c.x - float(card["w"]) * 0.125) + 0.05
		var k: float = clampf((time - sh_start) / 0.62, 0.0, 1.0)
		_set_phase(card["panel"], lerpf(-0.45, 1.45, _ease_in_out_sine(k)) if k < 1.0 else -1.0)


# ---------------------------------------------------------------------------------------------------------------
# Pick and destruction
# ---------------------------------------------------------------------------------------------------------------

func pick(index: int, target_scale: float) -> bool:
	if picked or done or index < 0 or index >= cards.size() or not can_pick():
		return false
	if not _entrance_done:
		_finalize_entrance()
	picked = true
	pick_i = index
	pick_t = t
	var ch: Dictionary = cards[index]
	pick_start_center = ch["rest_center"]
	pick_target_center = Vector2(360.0, 470.0 + float(ch["h"]) * 0.5)
	pick_target_scale = target_scale
	for card in cards:
		var panel: Control = card["panel"]
		for child in panel.get_children():
			if child is StoneUi.Tilt:
				child.queue_free()
		(card["root"] as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if reduced:
		for i in cards.size():
			if i != index:
				(cards[i]["root"] as Control).visible = false
	else:
		_prepare_shatter(index)
		_spawn_destruction_fx(index)
	return true


func _update_pick_reduced(time: float) -> void:
	var u: float = time - pick_t
	var ch: Dictionary = cards[pick_i]
	var k: float = _ease_out_cubic(clampf(u / RED_RISE, 0.0, 1.0))
	var c: Vector2 = pick_start_center.lerp(pick_target_center, k)
	var sc: float = lerpf(1.0, pick_target_scale, k)
	_set_pose(ch, c, 0.0, sc, sc, 1.0, 60)
	_set_phase(ch["panel"], -1.0)
	if u >= RED_CLOSE and layer != null and is_instance_valid(layer):
		layer.modulate = Color(1, 1, 1, 1.0 - _smooth(clampf((u - RED_CLOSE) / RED_FADE, 0.0, 1.0)))


func _chosen_pose(u: float) -> Dictionary:
	var c0: Vector2 = pick_start_center
	var target: Vector2 = pick_target_center
	var tscale: float = pick_target_scale
	if u < 0.06:
		var dip: float = sin(PI * clampf(u / 0.06, 0.0, 1.0))
		return {"center": c0, "rot": 0.0, "scale": lerpf(1.0, 0.955, dip)}
	var k: float = clampf((u - 0.06) / 0.58, 0.0, 1.0)
	var c: Vector2 = c0.lerp(target, _ease_out_cubic(k))
	c.y -= 14.0 * sin(PI * k) * (1.0 - 0.35 * k)
	var sc: float = lerpf(1.0, tscale, _ease_out_back(k, 1.25))
	if k >= 1.0:
		var s: float = u - 0.64
		if s > 0.0:
			var damp: float = exp(-s * 8.0)
			sc = tscale + 0.018 * damp * sin(s * 20.0)
			c.y += 3.0 * damp * sin(s * 22.0)
	return {"center": c, "rot": 0.0, "scale": sc}


func _reject_kick(u: float, away: float) -> Array:
	var k: float = clampf((u - 0.02) / (PICK_BURST - 0.02), 0.0, 1.0)
	var env: float = sin(PI * k)
	return [5.0 * away * env, 0.9 * away * env * sin(u * 95.0), 1.0 + 0.035 * env]


func _update_pick(time: float) -> void:
	var u: float = time - pick_t
	var ch: Dictionary = cards[pick_i]
	var pose: Dictionary = _chosen_pose(u)
	var sc: float = float(pose["scale"])
	_set_pose(ch, pose["center"], 0.0, sc, sc, 1.0, 60)
	_set_phase(ch["panel"], _sheen_phase(time, pick_t + 0.20, 0.62, 99.0))
	for i in cards.size():
		if i == pick_i:
			continue
		var card: Dictionary = cards[i]
		var root: Control = card["root"]
		if u < PICK_BURST:
			root.visible = true
			var away: float = signf((card["rest_center"] as Vector2).x - (ch["rest_center"] as Vector2).x)
			if away == 0.0:
				away = 1.0
			var kick: Array = _reject_kick(u, away)
			root.position = (card["rest_center"] as Vector2) - (card["half"] as Vector2) + Vector2(float(kick[0]), 0.0)
			root.rotation = deg_to_rad(float(kick[1]))
			root.scale = Vector2(float(kick[2]), float(kick[2]))
			root.modulate = Color(1, 1, 1, 1)
			root.z_index = int(card["rest_z"])
		else:
			root.visible = false
		for chd in card["chunk_nodes"]:
			var tau: float = u - PICK_BURST - float(chd["delay"])
			var node: Node2D = chd["node"]
			if tau <= 0.0 or tau > 0.98:
				node.visible = false
				continue
			node.visible = true
			node.position = (chd["start_pos"] as Vector2) + (chd["v0"] as Vector2) * tau + Vector2(0.0, 0.5 * float(chd["g"]) * tau * tau)
			node.rotation = float(chd["start_rot"]) + float(chd["spin"]) * tau
			var scl: float = 1.0 - 0.06 * clampf(tau / 0.9, 0.0, 1.0)
			node.scale = Vector2(scl, scl)
			var a: float = 1.0
			if tau > 0.50:
				a = 1.0 - clampf((tau - 0.50) / 0.44, 0.0, 1.0)
			node.modulate.a = a
	if u >= PICK_CLOSE and layer != null and is_instance_valid(layer):
		layer.modulate = Color(1, 1, 1, 1.0 - _smooth(clampf((u - PICK_CLOSE) / PICK_FADE, 0.0, 1.0)))


func _prepare_shatter(chosen: int) -> void:
	var ch_center: Vector2 = cards[chosen]["rest_center"]
	for i in cards.size():
		if i == chosen:
			continue
		var card: Dictionary = cards[i]
		var away: float = signf((card["rest_center"] as Vector2).x - ch_center.x)
		if away == 0.0:
			away = 1.0
		var frac_x: float = 0.80 if away < 0.0 else 0.20
		var origin := Vector2(4.0 + frac_x * float(card["w"]), 0.42 * float(card["h"]))
		var v: Dictionary = _voronoi(card, origin, 710 + i * 37)
		card["crack_origin"] = origin
		card["crack_edges"] = v["edges"]
		card["crack_max_r"] = float(v["max_r"])
		_spawn_chunks(card, v["cells"], origin, away)


func _voronoi(card: Dictionary, origin: Vector2, seed_val: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	var w: float = card["w"]
	var h: float = card["h"]
	var rect := Rect2(4.0, 0.0, w, h + 36.0)
	var sites: Array = []
	var cols: int = 3 if w <= 300.0 else 5
	var rows: int = 4 if h >= 300.0 else 2
	for row in rows:
		for col in cols:
			var px: float = rect.position.x + (float(col) + 0.5 + r.randf_range(-0.30, 0.30)) * rect.size.x / float(cols)
			var py: float = rect.position.y + (float(row) + 0.5 + r.randf_range(-0.30, 0.30)) * rect.size.y / float(rows)
			sites.append(Vector2(px, py))
	sites.append(origin + Vector2(r.randf_range(-10.0, 10.0), r.randf_range(-10.0, 10.0)))
	sites.append(origin + Vector2(r.randf_range(-28.0, 28.0), r.randf_range(26.0, 46.0)))
	for k in sites.size():
		var s: Vector2 = sites[k]
		sites[k] = Vector2(clampf(s.x, rect.position.x + 8.0, rect.end.x - 8.0), clampf(s.y, rect.position.y + 8.0, rect.end.y - 8.0))
	var cells: Array = []
	var edges: Array = []
	var seen := {}
	var max_r := 1.0
	for i in sites.size():
		var poly := PackedVector2Array([
			Vector2(rect.position.x, rect.position.y), Vector2(rect.end.x, rect.position.y),
			Vector2(rect.end.x, rect.end.y), Vector2(rect.position.x, rect.end.y)])
		for j in sites.size():
			if i == j:
				continue
			var a: Vector2 = sites[i]
			var b: Vector2 = sites[j]
			var mid: Vector2 = (a + b) * 0.5
			poly = _clip_poly(poly, mid, b - a)
			if poly.size() < 3:
				break
		if poly.size() < 3:
			continue
		var sarea := 0.0
		var cen := Vector2.ZERO
		for k in poly.size():
			var p0: Vector2 = poly[k]
			var p1: Vector2 = poly[(k + 1) % poly.size()]
			var cr: float = p0.x * p1.y - p1.x * p0.y
			sarea += cr
			cen += (p0 + p1) * cr
		if absf(sarea) < 320.0:
			continue
		cen /= (3.0 * sarea)
		cells.append({"points": poly, "centroid": cen})
		for k in poly.size():
			var ea: Vector2 = poly[k]
			var eb: Vector2 = poly[(k + 1) % poly.size()]
			var elen: float = ea.distance_to(eb)
			if elen < 6.0:
				continue
			var on_border: bool = (absf(ea.x - rect.position.x) < 0.6 and absf(eb.x - rect.position.x) < 0.6) \
				or (absf(ea.x - rect.end.x) < 0.6 and absf(eb.x - rect.end.x) < 0.6) \
				or (absf(ea.y - rect.position.y) < 0.6 and absf(eb.y - rect.position.y) < 0.6) \
				or (absf(ea.y - rect.end.y) < 0.6 and absf(eb.y - rect.end.y) < 0.6)
			if on_border:
				continue
			var k1 := "%.1f,%.1f" % [ea.x, ea.y]
			var k2 := "%.1f,%.1f" % [eb.x, eb.y]
			var key: String = (k1 + "|" + k2) if k1 < k2 else (k2 + "|" + k1)
			if seen.has(key):
				continue
			seen[key] = true
			edges.append({"a": ea, "b": eb})
			max_r = maxf(max_r, maxf(ea.distance_to(origin), eb.distance_to(origin)) + 8.0)
	return {"cells": cells, "edges": edges, "max_r": max_r}


func _clip_poly(poly: PackedVector2Array, mid: Vector2, n: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := poly.size()
	if count == 0:
		return out
	for k in count:
		var a: Vector2 = poly[k]
		var b: Vector2 = poly[(k + 1) % count]
		var da: float = (a - mid).dot(n)
		var db: float = (b - mid).dot(n)
		var ina: bool = da <= 0.0001
		var inb: bool = db <= 0.0001
		if ina:
			out.append(a)
		if ina != inb:
			var tt: float = da / (da - db)
			out.append(a.lerp(b, tt))
	return out


func _seg_in_circle(a: Vector2, b: Vector2, o: Vector2, rad: float) -> Array:
	var d: Vector2 = b - a
	var f: Vector2 = a - o
	var A: float = d.dot(d)
	if A < 0.0001:
		return []
	var B: float = 2.0 * f.dot(d)
	var C: float = f.dot(f) - rad * rad
	var disc: float = B * B - 4.0 * A * C
	if disc < 0.0:
		return []
	var sq: float = sqrt(disc)
	var t0: float = (-B - sq) / (2.0 * A)
	var t1: float = (-B + sq) / (2.0 * A)
	var lo: float = maxf(0.0, t0)
	var hi: float = minf(1.0, t1)
	if lo >= hi:
		return []
	return [a + d * lo, a + d * hi]


func _spawn_chunks(card: Dictionary, cells: Array, origin: Vector2, away: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 9100 + int(card["i"]) * 97
	var palette: Array = PALETTES.get(String(card["kind"]).trim_suffix("_plain"), PALETTES["lapis"])
	var half: Vector2 = card["half"]
	var rest_c: Vector2 = card["rest_center"]
	var w: float = card["w"]
	var h: float = card["h"]
	var list: Array = []
	for cell in cells:
		var cen: Vector2 = cell["centroid"]
		var pts: PackedVector2Array = cell["points"]
		var local := PackedVector2Array()
		var uv := PackedVector2Array()
		for p in pts:
			local.append(p - cen)
			uv.append(p)
		var n := Node2D.new()
		var dep := Polygon2D.new()
		var dep_pts := PackedVector2Array()
		for p in local:
			dep_pts.append(p * 1.015 + Vector2(2.4, 5.2))
		dep.polygon = dep_pts
		dep.color = Color("081327")
		n.add_child(dep)
		var face := Polygon2D.new()
		face.polygon = local
		face.uv = uv
		face.texture = card["snap_tex"]
		face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		n.add_child(face)
		var gpos: Vector2 = rest_c + (cen - Vector2(4.0, 0.0) - half)
		n.position = gpos
		n.rotation = 0.0
		n.visible = false
		chunk_holder.add_child(n)
		var dir: Vector2 = cen - origin
		if dir.length() < 1.0:
			dir = Vector2(away, -0.5)
		dir = dir.normalized()
		var relx: float = (cen.x - 4.0 - w * 0.5) / maxf(1.0, w * 0.5)
		var rely: float = (cen.y - h * 0.5) / maxf(1.0, h * 0.5)
		var vx: float = away * r.randf_range(130.0, 360.0) + dir.x * r.randf_range(50.0, 180.0) + relx * 90.0
		var vy: float = dir.y * r.randf_range(100.0, 220.0) - r.randf_range(110.0, 330.0) + rely * 70.0
		list.append({
			"node": n, "start_pos": gpos, "v0": Vector2(vx, vy), "spin": r.randf_range(-7.5, 7.5),
			"start_rot": 0.0, "g": 2050.0, "delay": r.randf_range(0.0, 0.01),
		})
	card["chunk_nodes"] = list


func _spawn_destruction_fx(chosen: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5511 + chosen * 31
	var ch_center: Vector2 = cards[chosen]["rest_center"]
	for i in cards.size():
		if i == chosen:
			continue
		var card: Dictionary = cards[i]
		var ctr: Vector2 = card["rest_center"]
		var w: float = card["w"]
		var h: float = card["h"]
		var away: float = signf(ctr.x - ch_center.x)
		if away == 0.0:
			away = 1.0
		var powder: Color = POWDER.get(String(card["kind"]).trim_suffix("_plain"), Color(0.66, 0.70, 0.84))
		var palette: Array = PALETTES.get(String(card["kind"]).trim_suffix("_plain"), PALETTES["lapis"])
		for j in 8:
			var q := Vector2(r.randf_range(-w * 0.42, w * 0.42), r.randf_range(-h * 0.43, h * 0.44))
			var vel := Vector2(away * r.randf_range(80.0, 300.0) + q.x * 1.1 + r.randf_range(-70.0, 70.0), q.y * 0.9 + r.randf_range(-150.0, 30.0))
			var col: Color = powder if j < 5 else SAND_COL
			_add_dust(r, pick_t + PICK_BURST + r.randf_range(0.0, 0.025), r.randf_range(0.48, 0.78), ctr + q, vel, 30.0,
				r.randf_range(26.0, 42.0), r.randf_range(80.0, 132.0), 0.25 if j < 5 else 0.28, col, r.randf_range(0.0, TAU), 0.0, r.randf_range(1.15, 1.6))
		_add_dust(r, pick_t + PICK_BURST, 0.62, ctr + Vector2(away * 25.0, h * 0.44), Vector2(away * r.randf_range(45.0, 100.0), 18.0), 30.0,
			40.0, 118.0, 0.26, SAND_COL, 0.0, 0.0, 1.5)
		for j in 9:
			var q2 := Vector2(r.randf_range(-w * 0.465, w * 0.465), r.randf_range(-h * 0.465, h * 0.465))
			var vel := Vector2(away * r.randf_range(150.0, 470.0) + r.randf_range(-170.0, 170.0), -r.randf_range(40.0, 400.0))
			var col2: Color = palette[r.randi_range(0, palette.size() - 1)] if r.randf() > 0.16 else StoneUi.GOLD
			_add_chip(r, pick_t + PICK_BURST + r.randf_range(0.0, 0.02), r.randf_range(0.68, 0.9), ctr + q2, vel, 1750.0,
				r.randf_range(4.5, 10.5), col2, r.randf_range(-8.0, 8.0))
		var origin_g: Vector2 = _rest_map(card, card["crack_origin"])
		for j in 11:
			var q3 := Vector2(r.randf_range(-w * 0.455, w * 0.455), r.randf_range(-h * 0.455, h * 0.455))
			var dir: Vector2 = (ctr + q3) - origin_g
			if dir.length() < 1.0:
				dir = Vector2(away, -0.4)
			dir = dir.normalized()
			var vel := dir * r.randf_range(110.0, 420.0) + Vector2(away * 120.0, -90.0)
			_add_spark(r, pick_t + PICK_BURST + r.randf_range(0.0, 0.02), r.randf_range(0.3, 0.52), ctr + q3, vel, 480.0,
				r.randf_range(7.0, 17.0), GOLD_HOT if j % 3 != 0 else GOLD, r.randf_range(0.55, 0.9))


# ---------------------------------------------------------------------------------------------------------------
# Particles & FX setup
# ---------------------------------------------------------------------------------------------------------------

func _add_dust(r: RandomNumberGenerator, birth: float, life: float, p0: Vector2, v: Vector2, g: float, s0: float, s1: float, alpha: float, color: Color, rot0: float, spin: float, aspect: float) -> void:
	dust.append({"birth": birth, "life": life, "p0": p0, "v": v, "g": g, "s0": s0, "s1": s1, "a": alpha, "color": color, "rot0": rot0, "spin": spin, "aspect": aspect})


func _rand_chip_shape(r: RandomNumberGenerator) -> PackedVector2Array:
	var n: int = 3 if r.randf() < 0.5 else 4
	var pts := PackedVector2Array()
	for k in n:
		var ang: float = TAU * float(k) / float(n) + r.randf_range(-0.35, 0.35)
		pts.append(Vector2(cos(ang), sin(ang)) * r.randf_range(0.55, 1.0))
	return pts


func _add_chip(r: RandomNumberGenerator, birth: float, life: float, p0: Vector2, v: Vector2, g: float, size: float, color: Color, spin: float) -> void:
	chips.append({"birth": birth, "life": life, "p0": p0, "v": v, "g": g, "size": size, "color": color, "spin": spin, "rot0": r.randf_range(0.0, TAU), "shape": _rand_chip_shape(r)})


func _add_spark(r: RandomNumberGenerator, birth: float, life: float, p0: Vector2, v: Vector2, g: float, size: float, color: Color, alpha: float) -> void:
	sparks.append({"birth": birth, "life": life, "p0": p0, "v": v, "g": g, "size": size, "color": color, "a": alpha})


func _setup_entrance_fx() -> void:
	dust.clear()
	chips.clear()
	sparks.clear()
	if reduced:
		return
	var r := RandomNumberGenerator.new()
	r.seed = 3303
	for j in 30:
		var px: float = r.randf_range(15.0, 725.0)
		var birth: float = _sweep_inv(px)
		_add_spark(r, birth, r.randf_range(0.35, 0.6), Vector2(px + r.randf_range(-10.0, 10.0), r.randf_range(beam_y0 + 25.0, beam_y1 - 15.0)),
			Vector2(r.randf_range(35.0, 130.0), r.randf_range(-85.0, 25.0)), -10.0,
			r.randf_range(6.0, 16.0), Color(1.0, r.randf_range(0.74, 0.90), r.randf_range(0.42, 0.62)), r.randf_range(0.35, 0.7))
	for card in cards:
		var rest_c: Vector2 = card["rest_center"]
		var w: float = card["w"]
		var h: float = card["h"]
		var th: float = _sweep_inv(rest_c.x - w * 0.2)
		var bottom: float = rest_c.y + h * 0.5
		for j in 3:
			_add_dust(r, th + r.randf_range(0.0, 0.10), r.randf_range(0.35, 0.55),
				Vector2(rest_c.x + r.randf_range(-w * 0.3, w * 0.2), bottom - 2.0 + r.randf_range(-4.0, 8.0)),
				Vector2(r.randf_range(40.0, 130.0), r.randf_range(-45.0, 5.0)), 20.0,
				r.randf_range(16.0, 26.0), r.randf_range(48.0, 76.0), 0.24, Color(0.93, 0.78, 0.52), r.randf_range(-0.3, 0.3), 0.0, r.randf_range(1.2, 1.7))


# ---------------------------------------------------------------------------------------------------------------
# Rendering (custom draw canvases)
# ---------------------------------------------------------------------------------------------------------------

func _draw_soft(canvas: Control, pos: Vector2, size: Vector2, rot: float, color: Color) -> void:
	canvas.draw_set_transform(pos, rot, Vector2(size.x, size.y))
	canvas.draw_texture_rect(soft_tex, Rect2(-0.5, -0.5, 1.0, 1.0), false, color)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _rest_map(card: Dictionary, snap_pt: Vector2) -> Vector2:
	return (card["rest_center"] as Vector2) + (snap_pt - Vector2(4.0, 0.0) - (card["half"] as Vector2))


func _crack_map(card: Dictionary, snap_pt: Vector2, u: float) -> Vector2:
	var away: float = signf((card["rest_center"] as Vector2).x - (cards[pick_i]["rest_center"] as Vector2).x)
	if away == 0.0:
		away = 1.0
	var kick: Array = _reject_kick(u, away)
	return (card["rest_center"] as Vector2) + Vector2(float(kick[0]), 0.0) + ((snap_pt - Vector2(4.0, 0.0) - (card["half"] as Vector2)) * float(kick[2])).rotated(deg_to_rad(float(kick[1])))


func paint_fx(canvas: Control, layer_name: String) -> void:
	if reduced:
		return
	match layer_name:
		"glow": _paint_glow(canvas)
		"add": _paint_add(canvas)
		"top": _paint_top(canvas)


func _paint_glow(canvas: Control) -> void:
	if not picked:
		return
	var u: float = t - pick_t
	if u < 0.0:
		return
	var ch: Dictionary = cards[pick_i]
	var pose: Dictionary = _chosen_pose(u)
	var a: float = _smooth(clampf((u - 0.08) / 0.34, 0.0, 1.0)) * (0.66 + 0.05 * sin(u * 6.0))
	var outer := Vector2(float(ch["w"]) * pick_target_scale * 2.1, float(ch["h"]) * pick_target_scale * 1.64)
	var inner := Vector2(float(ch["w"]) * pick_target_scale * 1.37, float(ch["h"]) * pick_target_scale * 1.13)
	_draw_soft(canvas, pose["center"], outer, 0.0, Color(1.0, 0.68, 0.30, a * 0.55))
	_draw_soft(canvas, pose["center"], inner, 0.0, Color(1.0, 0.86, 0.58, a * 0.42))


func _paint_add(canvas: Control) -> void:
	if not picked:
		var beam: float = _c_beam_alpha(t)
		if beam > 0.0:
			var sx: float = _sweep_x(t)
			_draw_soft(canvas, Vector2(sx, beam_cy), Vector2(230.0, beam_span * 1.45), 0.0, Color(1.0, 0.70, 0.30, 0.50 * beam))
			_draw_soft(canvas, Vector2(sx, beam_cy), Vector2(84.0, beam_span * 1.30), 0.0, Color(1.0, 0.86, 0.58, 0.55 * beam))
			canvas.draw_line(Vector2(sx, beam_y0), Vector2(sx, beam_y1), Color(1.0, 0.93, 0.72, 0.86 * beam), 3.0, true)
			canvas.draw_line(Vector2(sx, beam_y0 + 24.0), Vector2(sx, beam_y1 - 24.0), Color(1.0, 0.98, 0.92, 0.92 * beam), 1.4, true)
		for card in cards:
			var tg: float = _sweep_inv((card["rest_center"] as Vector2).x)
			var gs: float = t - tg
			if gs >= -0.02 and gs < 0.50:
				var gg: float = maxf(gs, 0.0)
				var gc: Color = card["glow_color"]
				var a: float = 0.62 * exp(-gg * 5.2) * (1.0 - _smooth(clampf((gg - 0.30) / 0.20, 0.0, 1.0))) * _smooth(clampf((gs + 0.02) / 0.04, 0.0, 1.0))
				var gpos: Vector2 = (card["cur_center"] as Vector2) + (card["pop_offset"] as Vector2) * float(card["cur_scale"])
				_draw_soft(canvas, gpos, Vector2(260.0, 260.0), 0.0, Color(minf(1.0, gc.r * 1.15 + 0.15), minf(1.0, gc.g * 1.15 + 0.12), minf(1.0, gc.b * 1.15 + 0.08), a))
	else:
		_paint_pick_add(canvas)
	_paint_sparks(canvas)


func _paint_pick_add(canvas: Control) -> void:
	var u: float = t - pick_t
	var ch: Dictionary = cards[pick_i]
	if u >= 0.0 and u <= 0.48:
		var k: float = clampf(u / 0.48, 0.0, 1.0)
		var ring_end: float = maxf(440.0, Vector2(float(ch["w"]), float(ch["h"])).length() * 0.9)
		var rad: float = lerpf(72.0, ring_end, _ease_out_cubic(k))
		canvas.draw_arc(pick_start_center, rad, 0.0, TAU, 72, Color(1.0, 0.82, 0.50, 0.42 * (1.0 - k)), 5.0 * (1.0 - k) + 1.0, true)
	for i in cards.size():
		if i == pick_i:
			continue
		var card: Dictionary = cards[i]
		var away: float = signf((card["rest_center"] as Vector2).x - (ch["rest_center"] as Vector2).x)
		if away == 0.0:
			away = 1.0
		if u > 0.02 and u < PICK_BURST:
			var kc: float = clampf((u - 0.02) / (PICK_BURST - 0.02), 0.0, 1.0)
			var rad: float = float(card["crack_max_r"]) * _ease_out_cubic(kc)
			var ga: float = _smooth(clampf((u - 0.02) / 0.035, 0.0, 1.0))
			var origin: Vector2 = card["crack_origin"]
			_draw_soft(canvas, _crack_map(card, origin, u), Vector2(130.0, 130.0), 0.0, Color(1.0, 0.80, 0.45, 0.40 * ga))
			for edge in card["crack_edges"]:
				var seg: Array = _seg_in_circle(edge["a"], edge["b"], origin, rad)
				if seg.is_empty():
					continue
				var pa: Vector2 = _crack_map(card, seg[0], u)
				var pb: Vector2 = _crack_map(card, seg[1], u)
				canvas.draw_line(pa, pb, Color(1.0, 0.48, 0.12, 0.36 * ga), 6.5, true)
				canvas.draw_line(pa, pb, Color(1.0, 0.90, 0.68, 0.92 * ga), 2.4, true)
		var tau: float = u - PICK_BURST
		if tau >= -0.005 and tau < 0.26:
			var kk: float = clampf((tau + 0.005) / 0.265, 0.0, 1.0)
			var origin_g: Vector2 = _rest_map(card, card["crack_origin"])
			var f0: float = (1.0 - kk) * (1.0 - kk)
			_draw_soft(canvas, origin_g + Vector2(away * 26.0, -8.0), Vector2(270.0 * (0.7 + 0.8 * kk), 330.0 * (0.7 + 0.8 * kk)), 0.0, Color(1.0, 0.66, 0.28, 0.78 * f0))
			_draw_soft(canvas, origin_g, Vector2(176.0 * (0.6 + 0.8 * kk), 176.0 * (0.6 + 0.8 * kk)), 0.0, Color(1.0, 0.94, 0.78, 0.88 * f0))
			for ray in 4:
				var ang: float = (float(ray) - 1.5) * 0.72
				var dv := Vector2(away * cos(ang), sin(ang))
				var r0: float = 18.0 + 30.0 * kk
				var r1: float = r0 + (60.0 + 34.0 * float(ray % 2)) * _ease_out_cubic(clampf(kk * 1.8, 0.0, 1.0))
				canvas.draw_line(origin_g + dv * r0, origin_g + dv * r1, Color(1.0, 0.92, 0.72, 0.75 * (1.0 - kk)), 3.2 * (1.0 - kk) + 0.8, true)


func _paint_sparks(canvas: Control) -> void:
	for sp in sparks:
		var dt: float = t - float(sp["birth"])
		var life: float = float(sp["life"])
		if dt < 0.0 or dt >= life:
			continue
		var q: float = dt / life
		var pos: Vector2 = (sp["p0"] as Vector2) + (sp["v"] as Vector2) * dt + Vector2(0.0, 0.5 * float(sp["g"]) * dt * dt)
		var a: float = float(sp["a"]) * pow(1.0 - q, 1.3) * minf(1.0, dt * 18.0)
		var size: float = float(sp["size"]) * (1.0 - 0.35 * q)
		var col: Color = sp["color"]
		_draw_soft(canvas, pos, Vector2(size, size), 0.0, Color(col.r, col.g, col.b, a))


func _paint_top(canvas: Control) -> void:
	for d in dust:
		var dt: float = t - float(d["birth"])
		var life: float = float(d["life"])
		if dt < 0.0 or dt >= life:
			continue
		var q: float = dt / life
		var tsec: float = q * life
		var pos: Vector2 = (d["p0"] as Vector2) + (d["v"] as Vector2) * tsec + Vector2(0.0, 0.5 * float(d["g"]) * tsec * tsec)
		var size: float = lerpf(float(d["s0"]), float(d["s1"]), _ease_out_cubic(q))
		var a: float = float(d["a"]) * minf(1.0, q * 8.0) * pow(1.0 - q, 1.25)
		var col: Color = d["color"]
		_draw_soft(canvas, pos, Vector2(size * float(d["aspect"]), size), float(d["rot0"]) + float(d["spin"]) * q, Color(col.r, col.g, col.b, a))
	for c in chips:
		var dt: float = t - float(c["birth"])
		var life: float = float(c["life"])
		if dt < 0.0 or dt >= life:
			continue
		var q: float = dt / life
		var tsec: float = q * life
		var pos: Vector2 = (c["p0"] as Vector2) + (c["v"] as Vector2) * tsec + Vector2(0.0, 0.5 * float(c["g"]) * tsec * tsec)
		var rot: float = float(c["rot0"]) + float(c["spin"]) * tsec
		var a: float = 1.0
		if q > 0.62:
			a = 1.0 - (q - 0.62) / 0.38
		var pts := PackedVector2Array()
		var shape: PackedVector2Array = c["shape"]
		var sz: float = float(c["size"])
		for v in shape:
			pts.append(pos + (v * sz).rotated(rot))
		var col: Color = c["color"]
		canvas.draw_colored_polygon(pts, Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0)))


# ---------------------------------------------------------------------------------------------------------------
# Math helpers
# ---------------------------------------------------------------------------------------------------------------

func _sheen_phase(time: float, start: float, dur: float, period: float) -> float:
	if time < start:
		return -1.0
	var cyc: float = fmod(time - start, period)
	if cyc >= dur:
		return -1.0
	return lerpf(-0.45, 1.45, _ease_in_out_sine(cyc / dur))


func _smooth(k: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _ease_out_cubic(k: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	var f: float = 1.0 - u
	return 1.0 - f * f * f


func _ease_in_out_cubic(k: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	if u < 0.5:
		return 4.0 * u * u * u
	var f: float = -2.0 * u + 2.0
	return 1.0 - f * f * f / 2.0


func _ease_in_out_sine(k: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	return 0.5 - 0.5 * cos(PI * u)


func _ease_out_back(k: float, s: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	var f: float = u - 1.0
	return 1.0 + (s + 1.0) * f * f * f + s * f * f
