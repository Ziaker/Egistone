class_name UiMotion
extends RefCounted
## Pre-game menu motion (Egistone, 2026-12-18).
## Round 2: all motion built from HALFTONE dot screens and RASHURA (hatching) lines, after the creator rejected
## round 1 ("desaprovo todos, eu tava esperando mais um uso de halftone, da estética de rashuras também").
## Three languages behind `--ui-motion=a|b|c`:
##   A "Trama"   - riso/silkscreen print: the painting prints through halftone dots, the wordmark's carnelian
##                 and gold dot plates slide into register (and keep breathing off-register), buttons print in
##                 dot by dot, press = a ring of halftone dots stamped out of the button edges, transition = a
##                 two-plate halftone dot dissolve.
##   B "Rashura" - pencil/scratchboard: a dark hatched board is scratched away, the wordmark is drawn behind a
##                 comb of hatch strokes with a boiling hatched shadow, ribbons drop-shadowed in hatching, press =
##                 a hatched shadow + rough double-pass sketch outline, transition = hatched board swept in and
##                 scratched away.
##   C "Clichê"  - comic-print impact: Ben-Day halftone gradient bands sweep behind the slamming title/ribbons,
##                 cross-hatch impact bursts around edges, the sun wears a boiling hatch-ray crown with a halftone
##                 dot pulse, press = punch + hatch/dot burst, transition = two halftone-panel pages slam shut,
##                 2-frame hatch impact burst, snap open.
## Without the flag nothing here runs. With Reduce motion on, every option falls back to a short fade, no spatial
## movement, no idle loops and no impact burst. Research: docs/art-references.md §23.
## The pilot covers the title screen and screen transitions; after the creator chooses, the winner becomes the
## menu-wide system and the other two leave the code.

const CliOpts = preload("res://scripts/util/cli_opts.gd")

const W := 720.0
const H := 1280.0
const SUN_C := Vector2(357.0, 274.0)
const SUN_R := 57.0
const HALFTONE_MASK = preload("res://assets/shaders/ui/halftone_mask.gdshader")
const HALFTONE_BG = preload("res://assets/shaders/ui/halftone_bg.gdshader")
const HALFTONE_GHOST = preload("res://assets/shaders/ui/halftone_ghost.gdshader")
const SUN_HALFTONE = preload("res://assets/shaders/ui/sun_halftone.gdshader")
const HALFTONE_DISSOLVE = preload("res://assets/shaders/ui/halftone_dissolve.gdshader")
const HATCH_MASK = preload("res://assets/shaders/ui/hatch_mask.gdshader")
const HATCH_LINES = preload("res://assets/shaders/ui/hatch_lines.gdshader")
const SCRATCHBOARD = preload("res://assets/shaders/ui/scratchboard.gdshader")
const BENDAY_BAND = preload("res://assets/shaders/ui/benday_band.gdshader")
const BENDAY_PANELS = preload("res://assets/shaders/ui/benday_panels.gdshader")
const DrawBox = preload("res://scripts/draw_box.gd")

static var _mode := "__unset__"
static var _boil_cycle := [0.0, 0.17, -0.13, 0.21, -0.08, 0.12, -0.19, 0.06, 0.15, -0.11, 0.2, -0.02]


# =================================================================================================================
# Flag, settings and generic helpers
# =================================================================================================================

static func parse_mode(args: PackedStringArray) -> String:
	for i in args.size():
		var a := args[i]
		var v := ""
		if a.begins_with("--ui-motion="):
			v = a.trim_prefix("--ui-motion=").to_lower()
		elif a == "--ui-motion" and i + 1 < args.size():
			v = String(args[i + 1]).to_lower()
		if v in ["a", "b", "c"]:
			return v
	return ""


static func mode() -> String:
	if _mode == "__unset__":
		_mode = parse_mode(CliOpts.user_args())
	return _mode


static func active() -> bool:
	return mode() != ""


## Test helper only: forces a language in memory without a flag (never touched by the game itself).
static func set_mode_for_test(m: String) -> void:
	_mode = m if m in ["a", "b", "c"] else ""


static func _root() -> Window:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root if tree != null else null


static func reduce() -> bool:
	var rt := _root()
	if rt != null and rt.has_node("Settings"):
		return bool(rt.get_node("Settings").reduce_motion())
	return false


static func flash_scale() -> float:
	var rt := _root()
	if rt != null and rt.has_node("Settings"):
		return float(rt.get_node("Settings").flash_scale())
	return 1.0


static func _prep(c: Control, pivot := Vector2(0.5, 0.5)) -> void:
	c.offset_transform_enabled = true
	c.offset_transform_visual_only = true
	c.offset_transform_pivot_ratio = pivot


static func _tw(node: Node, ignore := true) -> Tween:
	var tw := node.create_tween()
	if ignore:
		tw.set_ignore_time_scale(true)
	return tw


static func _kill_meta(obj: Object, key: String) -> void:
	if obj != null and obj.has_meta(key):
		var t = obj.get_meta(key)
		if t is Tween and t.is_valid():
			t.kill()


static func _after(node: Node, delay: float, cb: Callable) -> Tween:
	var tw := node.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(delay)
	tw.tween_callback(cb)
	return tw


static func _coin_label(coin: Control) -> Label:
	for ch in coin.get_children():
		if ch is Label:
			return ch
	return null


static func _roll_coin(label: Label, target: int, delay: float, dur: float) -> void:
	if label == null:
		return
	_kill_meta(label, "uim_roll")
	label.text = Achievements.group_digits(0)
	var tw := _tw(label)
	tw.tween_interval(delay)
	tw.tween_method(func(k: float):
		if is_instance_valid(label):
			label.text = Achievements.group_digits(int(round(target * k))), 0.0, 1.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		if is_instance_valid(label):
			label.text = Achievements.group_digits(target))
	label.set_meta("uim_roll", tw)


static func _is_light(kind: String) -> bool:
	return kind in ["sand", "gold"]


static func _collect_canvas(n: Node, out: Array) -> void:
	if n is CanvasItem:
		out.append(n)
	for c in n.get_children():
		_collect_canvas(c, out)


## Applies one material to a node and all its CanvasItem descendants (button + icon print/reveal together).
static func _apply_mat(node: Node, mat: Material, store: Array) -> void:
	var nodes := []
	_collect_canvas(node, nodes)
	for n in nodes:
		n.material = mat
		store.append(n)


static func _clear_mats(store: Array) -> void:
	for n in store:
		if is_instance_valid(n) and n is CanvasItem:
			n.material = null
	store.clear()


static func _tween_param(host: Node, mat: ShaderMaterial, param: String, from_v: float, to_v: float, dur: float, delay := 0.0, trans := Tween.TRANS_CUBIC, ease := Tween.EASE_OUT) -> Tween:
	var tw := host.create_tween()
	tw.set_ignore_time_scale(true)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_method(func(v: float): mat.set_shader_parameter(param, v), from_v, to_v, dur).set_trans(trans).set_ease(ease)
	return tw


# =================================================================================================================
# Press feedback (all 8 title buttons: press, return, existing UiSfx "control" knock)
# =================================================================================================================

static func wire_button(b: Button, style: String, opts: Dictionary = {}) -> void:
	if not active() or b == null or b.has_meta("uim_wired"):
		return
	b.set_meta("uim_wired", true)
	b.set_meta("uim_style", style)
	var o := opts.duplicate()
	if not o.has("dir"):
		o["dir"] = 1.0
	if not o.has("index"):
		o["index"] = 0
	if not o.has("kind"):
		o["kind"] = "carnelian"
	b.set_meta("uim_opts", o)
	_prep(b, Vector2(0.5, 0.5) if style == "rule" else Vector2(0.5, 1.0))
	var m := mode()
	if m == "a":
		# overlay child: ring of halftone dots stamped out of the button edges
		var st := {"p": 0.0, "on": false}
		var ov := DrawBox.new(func(ci): _draw_press_dots(ci, st, style, String(o.kind)), b.size)
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ov)
		ov.resized.connect(func():
			if is_instance_valid(ov) and is_instance_valid(b):
				ov.size = b.size)
		b.set_meta("uim_overlay", ov)
		b.set_meta("uim_state", st)
	elif m == "b":
		# overlay child: rough double-pass sketch outline; sibling behind: hatched shadow
		var ink := Color("f5bf64")
		if style == "ribbon":
			ink = Color("402433") if _is_light(String(o.kind)) else Color("fff0ca")
		elif style == "rule":
			ink = Color("b64332")
		var st := {"a": 0.0, "color": ink}
		var ov := DrawBox.new(func(ci): _draw_sketch_outline(ci, st), b.size)
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov.modulate.a = 0.0
		b.add_child(ov)
		ov.resized.connect(func():
			if is_instance_valid(ov) and is_instance_valid(b):
				ov.size = b.size)
		b.set_meta("uim_overlay", ov)
		b.set_meta("uim_state", st)
		var sh_st := {"dx": 0.0, "dy": 0.0}
		var style_local := style
		var shadow := DrawBox.new(func(ci): _draw_hatch_shadow(ci, sh_st, style_local), b.size)
		shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shadow.position = b.position
		shadow.modulate.a = 0.0
		var smat := ShaderMaterial.new()
		smat.shader = HATCH_LINES
		if style == "foot":
			smat.set_shader_parameter("tint", Color(0.96, 0.75, 0.39, 1.0))
			smat.set_shader_parameter("cell", 5.0)
			smat.set_shader_parameter("duty", 0.48)
		else:
			smat.set_shader_parameter("tint", Color(0.36, 0.21, 0.14, 1.0))
			smat.set_shader_parameter("cell", 5.4)
			smat.set_shader_parameter("duty", 0.46)
		shadow.material = smat
		var par := b.get_parent()
		if par != null:
			par.add_child(shadow)
			par.move_child(shadow, b.get_index())
		b.set_meta("uim_shadow", shadow)
		b.set_meta("uim_shadow_st", sh_st)
	elif m == "c":
		# overlay child: comic impact burst (cross-hatch strokes + Ben-Day dots) around the edges
		var st := {"p": 0.0, "on": false}
		var ov := DrawBox.new(func(ci): _draw_press_burst(ci, st, style, String(o.kind)), b.size)
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ov)
		ov.resized.connect(func():
			if is_instance_valid(ov) and is_instance_valid(b):
				ov.size = b.size)
		b.set_meta("uim_overlay", ov)
		b.set_meta("uim_state", st)
	b.button_down.connect(_on_button_down.bind(b))
	b.button_up.connect(_on_button_up.bind(b))
	b.mouse_exited.connect(_on_mouse_exit.bind(b))
	b.mouse_entered.connect(_on_mouse_enter.bind(b))


static func _on_button_down(b: Button) -> void:
	if not is_instance_valid(b):
		return
	UiSfx.control()   # existing UI knock (Control-A), rate-limited pool in UiSfx
	if reduce():
		return
	_kill_meta(b, "uim_tw")
	var etw = b.get_meta("uim_entrance") if b.has_meta("uim_entrance") else null
	if etw is Tween and etw.is_valid():
		etw.kill()
	b.set_meta("uim_down", true)
	b.set_meta("uim_up_started", false)
	_visual_down(b)


static func _on_button_up(b: Button) -> void:
	if not is_instance_valid(b):
		return
	var was_down := bool(b.get_meta("uim_down", false))
	if not was_down:
		return
	b.set_meta("uim_down", false)
	if bool(b.get_meta("uim_up_started", false)):
		b.set_meta("uim_up_started", false)
		return
	if not reduce():
		_visual_up(b)


static func _on_mouse_exit(b: Button) -> void:
	if not is_instance_valid(b) or reduce():
		return
	if bool(b.get_meta("uim_down", false)) and not bool(b.get_meta("uim_up_started", false)):
		b.set_meta("uim_up_started", true)
		_visual_up(b)


static func _on_mouse_enter(b: Button) -> void:
	if not is_instance_valid(b) or reduce():
		return
	if bool(b.get_meta("uim_down", false)) and bool(b.get_meta("uim_up_started", false)):
		b.set_meta("uim_up_started", false)
		_visual_down(b)


static func _visual_down(b: Button) -> void:
	var style := String(b.get_meta("uim_style", "ribbon"))
	var opts: Dictionary = b.get_meta("uim_opts", {})
	_kill_meta(b, "uim_tw")
	match mode():
		"a": _a_press_down(b, style)
		"b": _b_press_down(b, style, opts)
		"c": _c_press_down(b, style, opts)


static func _visual_up(b: Button) -> void:
	var style := String(b.get_meta("uim_style", "ribbon"))
	_kill_meta(b, "uim_tw")
	match mode():
		"a": _a_press_up(b, style)
		"b": _b_press_up(b, style)
		"c": _c_press_up(b, style)


# ---- A "Trama" press: rubber-stamp push + a ring of halftone dots squeezed out of the edges ----

static func _a_press_down(b: Button, style: String) -> void:
	b.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	var dy := 6.0 if style == "ribbon" else (4.0 if style == "foot" else 2.5)
	var sc := Vector2(0.955, 0.95) if style == "ribbon" else (Vector2(0.93, 0.92) if style == "foot" else Vector2(0.985, 0.945))
	var tw := _tw(b).set_parallel(true)
	tw.tween_property(b, "offset_transform_position", Vector2(0, dy), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_scale", sc, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	b.set_meta("uim_tw", tw)
	_dots_stamp(b)


static func _a_press_up(b: Button, style: String) -> void:
	var ov_boost := 1.022 if style == "ribbon" else (1.018 if style == "foot" else 1.012)
	var tw := _tw(b)
	tw.tween_property(b, "offset_transform_position", Vector2.ZERO, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(b, "offset_transform_scale", Vector2(ov_boost, ov_boost), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b.set_meta("uim_tw", tw)


static func _dots_stamp(b: Button) -> void:
	if not b.has_meta("uim_overlay") or not is_instance_valid(b.get_meta("uim_overlay")):
		return
	var ov: Control = b.get_meta("uim_overlay")
	var st: Dictionary = b.get_meta("uim_state")
	_kill_meta(ov, "uim_tw")
	ov.size = b.size
	st["on"] = true
	st["p"] = 0.0
	ov.queue_redraw()
	var tw := _tw(ov)
	tw.tween_method(func(v: float):
		st["p"] = v
		if is_instance_valid(ov):
			ov.queue_redraw(), 0.0, 1.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ov.set_meta("uim_tw", tw)


static func _draw_press_dots(ci: Control, st: Dictionary, style: String, kind: String) -> void:
	var p: float = float(st.get("p", 0.0))
	if not bool(st.get("on", false)) or p >= 0.999:
		return
	var w := ci.size.x
	var h := ci.size.y
	var fade := pow(1.0 - p, 0.62)
	var off := 3.0 + 10.0 * p
	var rad := lerpf(5.2, 2.8, p)
	var c1 := Color("f5bf64") if style == "foot" else (Color("b64332") if style == "rule" else Color("fff0ca"))
	var c2 := Color("fff0ca") if style != "rule" else Color("402433")
	var rim := style != "rule"
	var idx := 0
	var cols := int(maxf(2.0, floor(w / 12.0)))
	for i in cols:
		var x := w * (float(i) + 0.5) / float(cols)
		for side in [-1.0, 1.0]:
			var sf: float = side
			var y: float = (0.0 if sf < 0.0 else h) + sf * off
			_dot(ci, Vector2(x, y), rad, c1 if idx % 2 == 0 else c2, fade, rim)
			idx += 1
	var rows := int(maxf(2.0, floor(h / 12.0)))
	for j in rows:
		var y2 := h * (float(j) + 0.5) / float(rows)
		for side2 in [-1.0, 1.0]:
			var sf2: float = side2
			var x2: float = (0.0 if sf2 < 0.0 else w) + sf2 * off
			_dot(ci, Vector2(x2, y2), rad, c1 if idx % 2 == 0 else c2, fade, rim)
			idx += 1


static func _dot(ci: Control, pos: Vector2, rad: float, col: Color, fade: float, rim: bool) -> void:
	if rim:
		ci.draw_circle(pos, rad + 1.5, Color(0.13, 0.08, 0.07, fade * 0.85))
	ci.draw_circle(pos, rad, Color(col, fade))


# ---- B "Rashura" press: hand-drawn double-pass outline + hatched drop shadow growing behind ----

static func _b_press_down(b: Button, style: String, opts: Dictionary) -> void:
	var dir := float(opts.get("dir", 1.0))
	var rot := deg_to_rad(0.9) * dir if style != "rule" else 0.0
	var sc := Vector2(0.985, 0.985) if style == "ribbon" else (Vector2(0.97, 0.96) if style == "foot" else Vector2(0.99, 0.95))
	var tw := _tw(b).set_parallel(true)
	tw.tween_property(b, "offset_transform_position", Vector2(0, 2.0), 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_scale", sc, 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_rotation", rot, 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	b.set_meta("uim_tw", tw)
	if b.has_meta("uim_overlay") and is_instance_valid(b.get_meta("uim_overlay")):
		var ov: Control = b.get_meta("uim_overlay")
		_kill_meta(ov, "uim_tw")
		ov.size = b.size
		var tw2 := _tw(ov)
		tw2.tween_property(ov, "modulate:a", 1.0, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ov.set_meta("uim_tw", tw2)
	_b_shadow_to(b, style, true)


static func _b_press_up(b: Button, style: String) -> void:
	var tw := _tw(b).set_parallel(true)
	tw.tween_property(b, "offset_transform_position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_rotation", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	b.set_meta("uim_tw", tw)
	if b.has_meta("uim_overlay") and is_instance_valid(b.get_meta("uim_overlay")):
		var ov: Control = b.get_meta("uim_overlay")
		_kill_meta(ov, "uim_tw")
		var tw2 := _tw(ov)
		tw2.tween_property(ov, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ov.set_meta("uim_tw", tw2)
	_b_shadow_to(b, style, false)


static func _b_shadow_to(b: Button, style: String, pressed: bool) -> void:
	if not b.has_meta("uim_shadow") or not is_instance_valid(b.get_meta("uim_shadow")):
		return
	var shadow: Control = b.get_meta("uim_shadow")
	var st: Dictionary = b.get_meta("uim_shadow_st")
	var from_dx := float(st.get("dx", 0.0))
	var from_dy := float(st.get("dy", 0.0))
	var to_dx := 0.0
	var to_dy := 0.0
	var to_a := 0.0
	if pressed:
		if style == "ribbon":
			to_dx = 11.0
			to_dy = 12.0
			to_a = 0.96
		elif style == "foot":
			to_dx = 9.0
			to_dy = 10.0
			to_a = 0.86
		else:
			to_dx = 6.0
			to_dy = 7.0
			to_a = 0.8
	else:
		if style == "ribbon":
			to_dx = 6.0
			to_dy = 7.0
			to_a = 0.58
	_kill_meta(shadow, "uim_tw")
	var tw := _tw(shadow).set_parallel(true)
	tw.tween_method(func(v: float):
		st["dx"] = lerpf(from_dx, to_dx, v)
		st["dy"] = lerpf(from_dy, to_dy, v)
		if is_instance_valid(shadow):
			shadow.queue_redraw(), 0.0, 1.0, 0.12 if pressed else 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(shadow, "modulate:a", to_a, 0.12 if pressed else 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	shadow.set_meta("uim_tw", tw)


static func _draw_sketch_outline(ci: Control, st: Dictionary) -> void:
	var w := ci.size.x
	var h := ci.size.y
	var col: Color = st.get("color", Color("402433"))
	for pass_i in 2:
		var g := 3.2 + pass_i * 1.7
		var x0 := -g
		var x1 := w + g + (4.0 if pass_i == 0 else -2.0)
		var y0 := -g
		var y1 := h + g + (3.0 if pass_i == 0 else -2.0)
		var wv := 2.3 if pass_i == 0 else 1.6
		var pts := PackedVector2Array()
		var n := 10
		for i in n + 1:
			var u := float(i) / float(n)
			pts.append(Vector2(lerpf(x0 - 5.0 + pass_i * 4.0, x1 + 4.0, u), y0 + sin(u * 9.0 + pass_i * 2.1) * 1.5 - u * 1.4 + pass_i * 1.8))
		ci.draw_polyline(pts, Color(col, 0.95 if pass_i == 0 else 0.6), wv, true)
		pts = PackedVector2Array()
		for i in n + 1:
			var u2 := float(i) / float(n)
			pts.append(Vector2(lerpf(x1 + 5.0 - pass_i * 3.0, x0 - 4.0, u2), y1 + sin(u2 * 8.0 + 1.0 + pass_i) * 1.5 + u2 * 1.2 + pass_i * 1.4))
		ci.draw_polyline(pts, Color(col, 0.95 if pass_i == 0 else 0.6), wv, true)
		for side in [-1.0, 1.0]:
			var xs := (x0 - 2.0) if side < 0.0 else (x1 + 2.0)
			var pv := PackedVector2Array()
			for i in 7:
				var v := float(i) / 6.0
				pv.append(Vector2(xs + sin(v * 7.0 + pass_i * 1.7 + side) * 1.5, lerpf(y0 - 5.0 + pass_i * 2.5, y1 + 5.0, v)))
			ci.draw_polyline(pv, Color(col, 0.9 if pass_i == 0 else 0.55), wv, true)


static func _draw_hatch_shadow(ci: Control, st: Dictionary, style: String) -> void:
	var w := ci.size.x
	var h := ci.size.y
	var dx: float = float(st.get("dx", 0.0))
	var dy: float = float(st.get("dy", 0.0))
	var poly := PackedVector2Array()
	if style == "ribbon":
		poly = PackedVector2Array([Vector2(-6 + dx, -5 + dy), Vector2(w * 0.5 + dx, -7 + dy), Vector2(w + 6 + dx, -4 + dy), Vector2(w + 10 + dx, h * 0.4 + dy), Vector2(w + 7 + dx, h + 8 + dy), Vector2(w * 0.45 + dx, h + 10 + dy), Vector2(-5 + dx, h + 8 + dy), Vector2(-7 + dx, h * 0.45 + dy)])
	elif style == "foot":
		# corner hatch shadow (lower-right) like the BoF production-sketch shadows
		poly = PackedVector2Array([Vector2(w * 0.34 + dx, h * 0.58 + dy), Vector2(w - 2 + dx, h * 0.50 + dy), Vector2(w - 6 + dx, h + 3 + dy), Vector2(w * 0.24 + dx, h + 4 + dy)])
	else:
		poly = PackedVector2Array([Vector2(50 + dx, 32 + dy), Vector2(w - 50 + dx, 30 + dy), Vector2(w - 46 + dx, 43 + dy), Vector2(46 + dx, 45 + dy)])
	ci.draw_colored_polygon(poly, Color(1, 1, 1, 1))


# ---- C "Clichê" press: comic punch + cross-hatch/dot impact burst around the edges ----

static func _c_press_down(b: Button, style: String, opts: Dictionary) -> void:
	var dir := float(opts.get("dir", 1.0))
	b.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	var sc := Vector2(0.90, 0.90) if style == "ribbon" else (Vector2(0.86, 0.84) if style == "foot" else Vector2(0.955, 0.92))
	var rot := deg_to_rad(2.0) * dir if style != "rule" else deg_to_rad(0.9) * dir
	var off := Vector2(5.0 * dir, 3.0) if style == "ribbon" else Vector2(2.0 * dir, 2.0)
	var tw := _tw(b).set_parallel(true)
	tw.tween_property(b, "offset_transform_position", off, 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_scale", sc, 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_rotation", rot, 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	b.set_meta("uim_tw", tw)
	_burst_fire(b)


static func _c_press_up(b: Button, style: String) -> void:
	var overshoot := 1.10 if style == "foot" else (1.05 if style == "ribbon" else 1.03)
	var tw := _tw(b)
	tw.tween_property(b, "offset_transform_position", Vector2.ZERO, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(b, "offset_transform_rotation", 0.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(b, "offset_transform_scale", Vector2(overshoot, overshoot), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "offset_transform_scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b.set_meta("uim_tw", tw)


static func _burst_fire(b: Button) -> void:
	if not b.has_meta("uim_overlay") or not is_instance_valid(b.get_meta("uim_overlay")):
		return
	var ov: Control = b.get_meta("uim_overlay")
	var st: Dictionary = b.get_meta("uim_state")
	_kill_meta(ov, "uim_tw")
	ov.size = b.size
	st["on"] = true
	st["p"] = 0.0
	ov.queue_redraw()
	var tw := _tw(ov)
	tw.tween_method(func(v: float):
		st["p"] = v
		if is_instance_valid(ov):
			ov.queue_redraw(), 0.0, 1.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ov.set_meta("uim_tw", tw)


static func _burst_colors(style: String, kind: String) -> Array:
	if style == "rule":
		return [Color("b64332"), Color("fff0ca")]
	# bright comic strokes with a dark ink underlay read over both light and dark parts of the painting
	return [Color("fff0ca"), Color("f5bf64")]


static func _burst_stroke(ci: Control, s: Vector2, e: Vector2, col: Color, fade: float, th: float) -> void:
	ci.draw_line(s, e, Color(0.13, 0.08, 0.07, fade * 0.92), th + 3.4, true)
	ci.draw_line(s, e, Color(col, fade), th, true)


static func _burst_dot(ci: Control, pt: Vector2, rad: float, col: Color, fade: float) -> void:
	ci.draw_circle(pt, rad + 2.2, Color(0.13, 0.08, 0.07, fade * 0.92))
	ci.draw_circle(pt, rad, Color(col, fade))


static func _draw_press_burst(ci: Control, st: Dictionary, style: String, kind: String) -> void:
	var p: float = float(st.get("p", 0.0))
	if not bool(st.get("on", false)) or p >= 0.999:
		return
	var w := ci.size.x
	var h := ci.size.y
	var cols := _burst_colors(style, kind)
	_draw_perimeter_burst(ci, w * 0.5, h * 0.5, w, h, p, 1.0, cols[0], cols[1])


## Comic impact burst: short hatch strokes + halftone dots spilling outward from the edges (never over the label).
static func _draw_perimeter_burst(ci: Control, cx: float, cy: float, w: float, h: float, p: float, a: float, c1: Color, c2: Color) -> void:
	if a <= 0.001 or p >= 0.999:
		return
	var fade := a * pow(1.0 - p, 0.55)
	if fade <= 0.001:
		return
	var x0 := cx - w * 0.5
	var x1 := cx + w * 0.5
	var y0 := cy - h * 0.5
	var y1 := cy + h * 0.5
	var off := 3.0 + 19.0 * p
	var ln := 27.0 * (1.06 - 0.28 * p)
	var th := 5.2 - 1.1 * p
	var idx := 0
	# top edge: 4 strokes pointing up, alternating tilt
	for i in 4:
		var u := (float(i) + 0.5) / 4.0
		var ang := deg_to_rad(-90.0 + (24.0 if i % 2 == 0 else -24.0))
		var d := Vector2(cos(ang), sin(ang))
		var s := Vector2(lerpf(x0, x1, u), y0) + d * off
		_burst_stroke(ci, s, s + d * ln * (1.2 if i % 2 == 0 else 0.82), c1 if idx % 2 == 0 else c2, fade, th)
		idx += 1
	# bottom edge
	for i in 4:
		var u2 := (float(i) + 0.5) / 4.0
		var ang2 := deg_to_rad(90.0 + (24.0 if i % 2 == 0 else -24.0))
		var d2 := Vector2(cos(ang2), sin(ang2))
		var s2 := Vector2(lerpf(x0, x1, u2), y1) + d2 * off
		_burst_stroke(ci, s2, s2 + d2 * ln * (0.85 if i % 2 == 0 else 1.2), c1 if idx % 2 == 0 else c2, fade, th)
		idx += 1
	# left / right edges: 2 strokes each
	for side in [-1.0, 1.0]:
		for k in 2:
			var v := 0.32 + 0.36 * k
			var ang3 := deg_to_rad(0.0 if side > 0.0 else 180.0)
			ang3 += deg_to_rad(20.0 if k == 0 else -20.0) * side
			var d3 := Vector2(cos(ang3), sin(ang3))
			var s3 := Vector2((x1 if side > 0.0 else x0), lerpf(y0, y1, v)) + d3 * off
			_burst_stroke(ci, s3, s3 + d3 * ln, c1 if idx % 2 == 0 else c2, fade, th)
			idx += 1
	# 8 Ben-Day dots at corners and edge midpoints, pushed outward along their diagonal
	var dirs := [Vector2(-0.707, -0.707), Vector2(0.707, -0.707), Vector2(-0.707, 0.707), Vector2(0.707, 0.707),
		Vector2(0.0, -1.0), Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(1.0, 0.0)]
	var bases := [Vector2(x0, y0), Vector2(x1, y0), Vector2(x0, y1), Vector2(x1, y1),
		Vector2(cx, y0), Vector2(cx, y1), Vector2(x0, cy), Vector2(x1, cy)]
	for i in dirs.size():
		var dv: Vector2 = dirs[i]
		var base: Vector2 = bases[i]
		var pt := base + dv * (5.0 + 25.0 * p)
		_burst_dot(ci, pt, lerpf(6.0, 2.8, p), c1 if i % 2 == 0 else c2, fade)


# =================================================================================================================
# Title preparation (called from menu.gd after the title nodes are built)
# =================================================================================================================

static func prepare_title(menu: Control, r: Control, parts: Dictionary) -> void:
	if not active():
		return
	_wire_title(parts)
	var rebuilt := bool(menu.get("_rebuilding")) if menu.get("_rebuilding") != null else false
	if rebuilt:
		return
	if reduce():
		r.ready.connect(func(): _reduce_enter_title(r, parts), CONNECT_ONE_SHOT)
		return
	match mode():
		"a": _prepare_title_a(menu, r, parts)
		"b": _prepare_title_b(menu, r, parts)
		"c": _prepare_title_c(menu, r, parts)


static func _wire_title(parts: Dictionary) -> void:
	if parts.has("who") and parts.who != null:
		wire_button(parts.who, "rule", {"dir": -1.0, "kind": "rule"})
	var ribbons: Array = parts.get("ribbons", [])
	for i in ribbons.size():
		var info: Dictionary = ribbons[i]
		wire_button(info.b, "ribbon", {"index": i, "dir": -1.0 if i % 2 == 0 else 1.0, "kind": String(info.get("kind", "carnelian"))})
	var fbs: Array = parts.get("foot_buttons", [])
	for i in fbs.size():
		wire_button(fbs[i], "foot", {"index": i, "dir": -1.0 if i < 2 else 1.0, "kind": "sand"})


static func _content_nodes(parts: Dictionary) -> Array:
	var out: Array = [parts.logo, parts.who, parts.coin, parts.daily_hint, parts.foot, parts.hair]
	for info in parts.get("ribbons", []):
		out.append(info.b)
	for b in parts.get("foot_buttons", []):
		out.append(b)
	return out


static func _reduce_enter_title(r: Control, parts: Dictionary) -> void:
	# Reduce motion: a short opacity dissolve only; no transforms, no idle loops, no dot/hatch effects.
	for n in _content_nodes(parts):
		if n is CanvasItem and is_instance_valid(n):
			var c := n as CanvasItem
			c.modulate.a = 0.0
			var tw := _tw(c)
			tw.tween_property(c, "modulate:a", 1.0, 0.15)


static func _make_back(r: Control, cover_color: Color) -> Array:
	var cover := ColorRect.new()
	cover.color = cover_color
	cover.position = Vector2.ZERO
	cover.size = Vector2(W, H)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(cover)
	r.move_child(cover, 0)
	var fx := Control.new()
	fx.position = Vector2.ZERO
	fx.size = Vector2(W, H)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(fx)
	r.move_child(fx, 1)
	return [cover, fx]


static func _prep_bg(menu: Control, parts: Dictionary, scale0: float, pos0: Vector2) -> void:
	var bg: TextureRect = parts.get("bg")
	if bg == null:
		return
	_kill_meta(menu, "uim_bg_tw")
	_prep(bg, Vector2(0.5, 0.5))
	bg.offset_transform_scale = Vector2(scale0, scale0)
	bg.offset_transform_position = pos0


static func _tween_bg(menu: Control, parts: Dictionary, dur: float) -> void:
	var bg: TextureRect = parts.get("bg")
	if bg == null:
		return
	var tw := _tw(bg)
	tw.set_parallel(true)
	tw.tween_property(bg, "offset_transform_scale", Vector2.ONE, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(bg, "offset_transform_position", Vector2.ZERO, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	menu.set_meta("uim_bg_tw", tw)


# =================================================================================================================
# A - "Trama" (riso / halftone dot print)
# =================================================================================================================

static func _make_ghost_plate(logo: RichTextLabel, tint: Color) -> RichTextLabel:
	var g := logo.duplicate() as RichTextLabel
	g.name = "UiGhostPlate"
	g.bbcode_enabled = true
	g.scroll_active = false
	g.fit_content = true
	g.text = "[center]EGISTONE[/center]"
	g.position = logo.position
	g.size = logo.size
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_theme_color_override("default_color", tint)
	g.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	g.add_theme_constant_override("shadow_offset_x", 0)
	g.add_theme_constant_override("shadow_offset_y", 0)
	return g


static func _halftone_mask_mat(cell: float, wave: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HALFTONE_MASK
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("cell", cell)
	m.set_shader_parameter("wave", wave)
	return m


static func _prepare_title_a(menu: Control, r: Control, parts: Dictionary) -> void:
	var back := _make_back(r, Color(0.985, 0.945, 0.87, 1.0))
	var cover: ColorRect = back[0]
	var fx: Control = back[1]
	cover.visible = false   # the painting itself prints through halftone dots on paper
	# painting prints onto cream paper
	var bg: TextureRect = parts.get("bg")
	var bg_mat := ShaderMaterial.new()
	bg_mat.shader = HALFTONE_BG
	bg_mat.set_shader_parameter("progress", 0.0)
	if bg != null:
		_kill_meta(menu, "uim_bg_tw")
		bg.material = bg_mat
	# halftone sun halo (permanent, pulses in idle)
	var sun_mat := ShaderMaterial.new()
	sun_mat.shader = SUN_HALFTONE
	sun_mat.set_shader_parameter("pulse", 0.35)
	var halo := ColorRect.new()
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.position = SUN_C - Vector2(150, 150)
	halo.size = Vector2(300, 300)
	halo.material = sun_mat
	halo.modulate.a = 0.0
	fx.add_child(halo)
	# ghost colour plates of the wordmark (halftone dot screens): carnelian + gold
	var logo: RichTextLabel = parts.logo
	var ghost_c := _make_ghost_plate(logo, Color("b64332"))
	var ghost_g := _make_ghost_plate(logo, Color("e0a23c"))
	r.add_child(ghost_c)
	r.move_child(ghost_c, logo.get_index())
	r.add_child(ghost_g)
	r.move_child(ghost_g, logo.get_index())
	var gmc := ShaderMaterial.new()
	gmc.shader = HALFTONE_GHOST
	gmc.set_shader_parameter("duty", 0.47)
	gmc.set_shader_parameter("phase", 0.0)
	var gmg := ShaderMaterial.new()
	gmg.shader = HALFTONE_GHOST
	gmg.set_shader_parameter("duty", 0.45)
	gmg.set_shader_parameter("phase", 0.0)
	ghost_c.material = gmc
	ghost_g.material = gmg
	_prep(ghost_c)
	_prep(ghost_g)
	ghost_c.modulate.a = 0.0
	ghost_g.modulate.a = 0.0
	ghost_c.offset_transform_position = Vector2(26, -12)
	ghost_c.offset_transform_rotation = deg_to_rad(1.4)
	ghost_c.offset_transform_scale = Vector2(1.025, 1.025)
	ghost_g.offset_transform_position = Vector2(-24, 13)
	ghost_g.offset_transform_rotation = deg_to_rad(-1.2)
	ghost_g.offset_transform_scale = Vector2(1.02, 1.02)
	# main key wordmark: prints through halftone dots from left to right
	var clear_nodes := []
	_prep(logo)
	logo.offset_transform_position = Vector2(0, 8)
	logo.offset_transform_scale = Vector2(1.045, 1.045)
	var logo_mat := _halftone_mask_mat(8.5, Vector2(1.0, 0.0))
	_apply_mat(logo, logo_mat, clear_nodes)
	# rule chip: mask on the drawn rule control
	var who: Button = parts.who
	_prep(who)
	who.offset_transform_position = Vector2(-8, 0)
	var rule: Control = parts.get("rule")
	var who_mat := _halftone_mask_mat(7.0, Vector2(1.0, 0.12))
	if rule != null:
		_apply_mat(rule, who_mat, clear_nodes)
	# coin: mask + misregistered slide + count-up
	var coin: Control = parts.coin
	_prep(coin)
	coin.offset_transform_position = Vector2(10, -5)
	coin.offset_transform_scale = Vector2(1.1, 1.1)
	var coin_mat := _halftone_mask_mat(6.5, Vector2(1.0, 0.2))
	_apply_mat(coin, coin_mat, clear_nodes)
	# ribbons: each prints in behind its own dot wave
	var ribbon_mats := []
	var ribbons: Array = []
	for info in parts.get("ribbons", []):
		var b: Button = info.b
		_prep(b, Vector2(0.5, 1.0))
		b.offset_transform_position = Vector2(12, -8)
		var m := _halftone_mask_mat(9.0, Vector2(1.0, 0.34))
		_apply_mat(b, m, clear_nodes)
		ribbon_mats.append(m)
		ribbons.append(b)
	# hint, footer, pictograms
	var hint: Label = parts.daily_hint
	var hint_mat := _halftone_mask_mat(7.0, Vector2(1.0, 0.1))
	_apply_mat(hint, hint_mat, clear_nodes)
	var hair: ColorRect = parts.hair
	hair.modulate.a = 0.0
	var foot: ColorRect = parts.foot
	var foot_mat := _halftone_mask_mat(9.0, Vector2(0.25, 1.0))
	_apply_mat(foot, foot_mat, clear_nodes)
	var fb_mats := []
	var fbs: Array = []
	for fb in parts.get("foot_buttons", []):
		_prep(fb, Vector2(0.5, 1.0))
		fb.offset_transform_position = Vector2(6, -4)
		var m := _halftone_mask_mat(7.5, Vector2(0.2, 1.0))
		_apply_mat(fb, m, clear_nodes)
		fb_mats.append(m)
		fbs.append(fb)
	var st := {
		"cover": cover, "fx": fx, "bg": bg, "bg_mat": bg_mat, "sun_mat": sun_mat, "halo": halo,
		"logo": logo, "logo_mat": logo_mat, "who": who, "who_mat": who_mat, "coin": coin, "coin_mat": coin_mat,
		"coin_label": _coin_label(coin), "coin_target": int(Save.coins),
		"ghost_c": ghost_c, "ghost_g": ghost_g, "gmc": gmc, "gmg": gmg,
		"ribbons": ribbons, "ribbon_mats": ribbon_mats, "hint_mat": hint_mat, "hair": hair, "foot_mat": foot_mat,
		"fbs": fbs, "fb_mats": fb_mats, "clear_nodes": clear_nodes,
	}
	r.set_meta("uim_title", st)
	r.ready.connect(func(): _run_title_a(menu, r, parts, st), CONNECT_ONE_SHOT)


static func _run_title_a(menu: Control, r: Control, parts: Dictionary, st: Dictionary) -> void:
	var cover: ColorRect = st.cover
	cover.queue_free()
	# 1. painting prints through halftone dots on paper
	var bg: TextureRect = st.bg
	var bg_mat: ShaderMaterial = st.bg_mat
	var bgtw := _tween_param(r, bg_mat, "progress", 0.0, 1.0, 0.52, 0.0, Tween.TRANS_QUAD, Tween.EASE_OUT)
	bgtw.tween_callback(func():
		if is_instance_valid(bg):
			bg.material = null)
	# 2. sun halo fades in with the painting, pulses once, then breathes
	var sun_mat: ShaderMaterial = st.sun_mat
	var halo: ColorRect = st.halo
	var htw2 := _tw(halo)
	htw2.tween_interval(0.08)
	htw2.tween_property(halo, "modulate:a", 1.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween_param(r, sun_mat, "pulse", 0.35, 1.0, 0.16, 0.36, Tween.TRANS_QUAD, Tween.EASE_OUT)
	_tween_param(r, sun_mat, "pulse", 1.0, 0.46, 0.42, 0.52, Tween.TRANS_SINE, Tween.EASE_OUT)
	# 3. wordmark: colour plates converge into register; key logo prints left -> right
	var ghost_c: RichTextLabel = st.ghost_c
	var ghost_g: RichTextLabel = st.ghost_g
	var gmc: ShaderMaterial = st.gmc
	var gmg: ShaderMaterial = st.gmg
	var ctw := _tw(ghost_c).set_parallel(true)
	ctw.tween_interval(0.12)
	ctw.tween_property(ghost_c, "modulate:a", 0.80, 0.20).set_delay(0.12)
	ctw.tween_property(ghost_c, "offset_transform_position", Vector2(3.0, -2.2), 0.40).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ctw.tween_property(ghost_c, "offset_transform_rotation", 0.0, 0.38).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ctw.tween_property(ghost_c, "offset_transform_scale", Vector2.ONE, 0.38).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var gtw := _tw(ghost_g).set_parallel(true)
	gtw.tween_property(ghost_g, "modulate:a", 0.74, 0.20).set_delay(0.16)
	gtw.tween_property(ghost_g, "offset_transform_position", Vector2(-2.6, 2.2), 0.42).set_delay(0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	gtw.tween_property(ghost_g, "offset_transform_rotation", 0.0, 0.40).set_delay(0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	gtw.tween_property(ghost_g, "offset_transform_scale", Vector2.ONE, 0.40).set_delay(0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var logo: RichTextLabel = st.logo
	_tween_param(r, st.logo_mat, "progress", 0.0, 1.0, 0.36, 0.12, Tween.TRANS_QUAD, Tween.EASE_OUT)
	var ltw := _tw(logo).set_parallel(true)
	ltw.tween_property(logo, "offset_transform_position", Vector2.ZERO, 0.32).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ltw.tween_property(logo, "offset_transform_scale", Vector2.ONE, 0.34).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# 4. rule + coin
	var who: Button = st.who
	_tween_param(r, st.who_mat, "progress", 0.0, 1.0, 0.26, 0.44, Tween.TRANS_QUAD, Tween.EASE_OUT)
	var wtw := _tw(who)
	wtw.tween_interval(0.44)
	wtw.tween_property(who, "offset_transform_position", Vector2.ZERO, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var coin: Control = st.coin
	_tween_param(r, st.coin_mat, "progress", 0.0, 1.0, 0.24, 0.46, Tween.TRANS_QUAD, Tween.EASE_OUT)
	var ctw2 := _tw(coin).set_parallel(true)
	ctw2.tween_property(coin, "offset_transform_position", Vector2.ZERO, 0.28).set_delay(0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ctw2.tween_property(coin, "offset_transform_scale", Vector2.ONE, 0.28).set_delay(0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_roll_coin(st.coin_label, int(st.coin_target), 0.50, 0.42)
	# 5. ribbons print one after another with a small registration slide
	var ribbons: Array = st.ribbons
	var ribbon_mats: Array = st.ribbon_mats
	for i in ribbons.size():
		var b: Button = ribbons[i]
		var t0 := 0.56 + i * 0.09
		_tween_param(r, ribbon_mats[i], "progress", 0.0, 1.0, 0.30, t0, Tween.TRANS_QUAD, Tween.EASE_OUT)
		var tw := _tw(b)
		tw.tween_interval(t0)
		tw.tween_property(b, "offset_transform_position", Vector2.ZERO, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		b.set_meta("uim_entrance", tw)
	# 6. hint, footer band and pictograms print in
	_tween_param(r, st.hint_mat, "progress", 0.0, 1.0, 0.24, 0.98, Tween.TRANS_QUAD, Tween.EASE_OUT)
	var hair: ColorRect = st.hair
	var hatw := _tw(hair)
	hatw.tween_interval(0.98)
	hatw.tween_property(hair, "modulate:a", 1.0, 0.18)
	_tween_param(r, st.foot_mat, "progress", 0.0, 1.0, 0.28, 0.94, Tween.TRANS_QUAD, Tween.EASE_OUT)
	var fbs: Array = st.fbs
	var fb_mats: Array = st.fb_mats
	for i in fbs.size():
		var fb: Button = fbs[i]
		var t0b := 1.04 + i * 0.05
		_tween_param(r, fb_mats[i], "progress", 0.0, 1.0, 0.24, t0b, Tween.TRANS_QUAD, Tween.EASE_OUT)
		var twb := _tw(fb)
		twb.tween_interval(t0b)
		twb.tween_property(fb, "offset_transform_position", Vector2.ZERO, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_after(r, 1.48, func(): _clear_mats(st.clear_nodes))
	_after(r, 1.62, func(): _a_idle(st))


static func _a_idle(st: Dictionary) -> void:
	var c: Control = st.ghost_c
	if is_instance_valid(c):
		var tw := _tw(c)
		tw.set_loops()
		tw.tween_property(c, "offset_transform_position", Vector2(4.4, -3.4), 2.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(c, "offset_transform_position", Vector2(3.0, -2.2), 2.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var g: Control = st.ghost_g
	if is_instance_valid(g):
		var tw2 := _tw(g)
		tw2.set_loops()
		tw2.tween_property(g, "offset_transform_position", Vector2(-4.0, 3.3), 2.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw2.tween_property(g, "offset_transform_position", Vector2(-2.6, 2.2), 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var gmc: ShaderMaterial = st.gmc
	var gmg: ShaderMaterial = st.gmg
	var ptw := _tw(st.fx)
	ptw.set_loops()
	ptw.tween_method(func(v: float):
		gmc.set_shader_parameter("phase", v)
		gmg.set_shader_parameter("phase", v * 0.8), 0.0, 0.22, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	ptw.tween_method(func(v: float):
		gmc.set_shader_parameter("phase", v)
		gmg.set_shader_parameter("phase", v * 0.8), 0.22, 0.0, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var sun_mat: ShaderMaterial = st.sun_mat
	var stw := _tw(st.fx)
	stw.set_loops()
	stw.tween_method(func(v: float): sun_mat.set_shader_parameter("pulse", v), 0.46, 0.64, 3.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	stw.tween_method(func(v: float): sun_mat.set_shader_parameter("pulse", v), 0.64, 0.46, 3.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# =================================================================================================================
# B - "Rashura" (pencil / scratchboard hatching)
# =================================================================================================================

static func _hatch_mask_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HATCH_MASK
	m.set_shader_parameter("progress", 0.0)
	return m


static func _prepare_title_b(menu: Control, r: Control, parts: Dictionary) -> void:
	var back := _make_back(r, Color(0.11, 0.08, 0.07, 1.0))
	var cover: ColorRect = back[0]
	var fx: Control = back[1]
	cover.visible = false
	_kill_meta(menu, "uim_bg_tw")
	var clear_nodes := []
	# ghost wordmark in pencil hatching behind the real wordmark (persistent, boils in idle)
	var logo: RichTextLabel = parts.logo
	var ghost := _make_ghost_plate(logo, Color.WHITE)
	r.add_child(ghost)
	r.move_child(ghost, logo.get_index())
	var gmat := ShaderMaterial.new()
	gmat.shader = HATCH_LINES
	gmat.set_shader_parameter("tint", Color(0.42, 0.24, 0.16, 1.0))
	gmat.set_shader_parameter("cell", 5.4)
	gmat.set_shader_parameter("duty", 0.46)
	gmat.set_shader_parameter("phase", 0.0)
	ghost.material = gmat
	_prep(ghost)
	ghost.offset_transform_position = Vector2(6, 7)
	ghost.modulate.a = 0.92
	# main wordmark: drawn behind a comb of hatch strokes, settles from a small hand shift
	_prep(logo)
	logo.offset_transform_position = Vector2(0, 6)
	logo.offset_transform_rotation = deg_to_rad(0.9)
	var logo_mat := _hatch_mask_mat()
	logo_mat.set_shader_parameter("tooth", 46.0)
	logo_mat.set_shader_parameter("cell", 14.0)
	_apply_mat(logo, logo_mat, clear_nodes)
	# rule
	var who: Button = parts.who
	_prep(who)
	who.offset_transform_position = Vector2(-6, 0)
	var rule: Control = parts.get("rule")
	var who_mat := _hatch_mask_mat()
	who_mat.set_shader_parameter("tooth", 30.0)
	who_mat.set_shader_parameter("cell", 11.0)
	if rule != null:
		_apply_mat(rule, who_mat, clear_nodes)
	# coin
	var coin: Control = parts.coin
	_prep(coin)
	coin.offset_transform_position = Vector2(8, -4)
	coin.offset_transform_scale = Vector2(1.12, 1.12)
	var coin_mat := _hatch_mask_mat()
	coin_mat.set_shader_parameter("tooth", 26.0)
	coin_mat.set_shader_parameter("cell", 9.0)
	_apply_mat(coin, coin_mat, clear_nodes)
	# ribbons: hatch-drawn + persistent hatched drop shadows
	var boil_mats := [gmat]
	var ribbons: Array = []
	var ribbon_mats := []
	var ribbon_shadows := []
	var ribbon_shadow_states := []
	for info in parts.get("ribbons", []):
		var b: Button = info.b
		_prep(b, Vector2(0.5, 1.0))
		b.offset_transform_position = Vector2(0, 6)
		b.offset_transform_rotation = deg_to_rad(-0.9 if int(ribbon_mats.size()) % 2 == 0 else 0.9)
		var m := _hatch_mask_mat()
		m.set_shader_parameter("tooth", 38.0)
		m.set_shader_parameter("cell", 12.0)
		_apply_mat(b, m, clear_nodes)
		ribbon_mats.append(m)
		ribbons.append(b)
		if b.has_meta("uim_shadow") and is_instance_valid(b.get_meta("uim_shadow")):
			var sh: Control = b.get_meta("uim_shadow")
			var sh_st: Dictionary = b.get_meta("uim_shadow_st")
			sh_st["dx"] = 6.0
			sh_st["dy"] = 7.0
			sh.modulate.a = 0.58
			sh.queue_redraw()
			ribbon_shadows.append(sh)
			ribbon_shadow_states.append(sh_st)
			if sh.material is ShaderMaterial:
				boil_mats.append(sh.material)
	# hint, footer, pictograms
	var hint: Label = parts.daily_hint
	var hint_mat := _hatch_mask_mat()
	hint_mat.set_shader_parameter("tooth", 28.0)
	hint_mat.set_shader_parameter("cell", 11.0)
	_apply_mat(hint, hint_mat, clear_nodes)
	var hair: ColorRect = parts.hair
	hair.modulate.a = 0.0
	var foot: ColorRect = parts.foot
	var foot_mat := _hatch_mask_mat()
	foot_mat.set_shader_parameter("tooth", 46.0)
	foot_mat.set_shader_parameter("cell", 16.0)
	_apply_mat(foot, foot_mat, clear_nodes)
	var fbs: Array = []
	var fb_mats := []
	for fb in parts.get("foot_buttons", []):
		_prep(fb, Vector2(0.5, 0.5))
		fb.offset_transform_position = Vector2(0, 6)
		var m := _hatch_mask_mat()
		m.set_shader_parameter("tooth", 26.0)
		m.set_shader_parameter("cell", 11.0)
		_apply_mat(fb, m, clear_nodes)
		fb_mats.append(m)
		fbs.append(fb)
	# scratchboard cover on TOP of the whole title content: scratched away in the entrance
	var board_mat := ShaderMaterial.new()
	board_mat.shader = SCRATCHBOARD
	board_mat.set_shader_parameter("cover", 1.0)
	board_mat.set_shader_parameter("scratch", 0.0)
	board_mat.set_shader_parameter("dir", 1.0)
	var board := ColorRect.new()
	board.color = Color.WHITE
	board.position = Vector2.ZERO
	board.size = Vector2(W, H)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.material = board_mat
	r.add_child(board)
	r.move_child(board, r.get_child_count() - 1)
	var st := {
		"cover": cover, "fx": fx, "board": board, "board_mat": board_mat, "bg": parts.get("bg"),
		"logo": logo, "logo_mat": logo_mat, "ghost": ghost, "gmat": gmat,
		"who": who, "who_mat": who_mat, "coin": coin, "coin_mat": coin_mat, "coin_label": _coin_label(coin),
		"coin_target": int(Save.coins), "ribbons": ribbons, "ribbon_mats": ribbon_mats,
		"ribbon_shadows": ribbon_shadows, "ribbon_shadow_states": ribbon_shadow_states,
		"hint_mat": hint_mat, "hair": hair, "foot_mat": foot_mat, "fbs": fbs, "fb_mats": fb_mats,
		"clear_nodes": clear_nodes, "boil_mats": boil_mats,
	}
	r.set_meta("uim_title", st)
	r.ready.connect(func(): _run_title_b(menu, r, parts, st), CONNECT_ONE_SHOT)


static func _run_title_b(menu: Control, r: Control, parts: Dictionary, st: Dictionary) -> void:
	var cover: ColorRect = st.cover
	cover.queue_free()
	# 1. the dark hatched board is scratched away, revealing the painting + content underneath
	var board: ColorRect = st.board
	var board_mat: ShaderMaterial = st.board_mat
	var btw := _tween_param(r, board_mat, "scratch", 0.0, 1.0, 0.46, 0.0, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	btw.tween_callback(func():
		if is_instance_valid(board):
			board.queue_free())
	# 2. wordmark hatch-dresses from left to right; its hatched shadow is already behind the board
	var logo: RichTextLabel = st.logo
	_tween_param(r, st.logo_mat, "progress", 0.0, 1.0, 0.44, 0.12, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	var ltw := _tw(logo).set_parallel(true)
	ltw.tween_property(logo, "offset_transform_position", Vector2.ZERO, 0.30).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ltw.tween_property(logo, "offset_transform_rotation", 0.0, 0.28).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 3. rule + coin
	var who: Button = st.who
	_tween_param(r, st.who_mat, "progress", 0.0, 1.0, 0.26, 0.46, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	var wtw := _tw(who)
	wtw.tween_interval(0.46)
	wtw.tween_property(who, "offset_transform_position", Vector2.ZERO, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var coin: Control = st.coin
	_tween_param(r, st.coin_mat, "progress", 0.0, 1.0, 0.24, 0.46, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	var ctw := _tw(coin).set_parallel(true)
	ctw.tween_property(coin, "offset_transform_position", Vector2.ZERO, 0.28).set_delay(0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ctw.tween_property(coin, "offset_transform_scale", Vector2.ONE, 0.28).set_delay(0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_roll_coin(st.coin_label, int(st.coin_target), 0.50, 0.42)
	# 4. ribbons hatch in one after another
	var ribbons: Array = st.ribbons
	var ribbon_mats: Array = st.ribbon_mats
	for i in ribbons.size():
		var b: Button = ribbons[i]
		var t0 := 0.60 + i * 0.10
		_tween_param(r, ribbon_mats[i], "progress", 0.0, 1.0, 0.30, t0, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		var tw := _tw(b)
		tw.tween_interval(t0)
		tw.tween_property(b, "offset_transform_position", Vector2.ZERO, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(b, "offset_transform_rotation", 0.0, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		b.set_meta("uim_entrance", tw)
	# 5. hint, footer, pictograms
	_tween_param(r, st.hint_mat, "progress", 0.0, 1.0, 0.24, 1.02, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	var hair: ColorRect = st.hair
	var hatw := _tw(hair)
	hatw.tween_interval(0.98)
	hatw.tween_property(hair, "modulate:a", 1.0, 0.20)
	_tween_param(r, st.foot_mat, "progress", 0.0, 1.0, 0.26, 0.98, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	var fbs: Array = st.fbs
	var fb_mats: Array = st.fb_mats
	for i in fbs.size():
		var fb: Button = fbs[i]
		var t0b := 1.10 + i * 0.05
		_tween_param(r, fb_mats[i], "progress", 0.0, 1.0, 0.24, t0b, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		var twb := _tw(fb)
		twb.tween_interval(t0b)
		twb.tween_property(fb, "offset_transform_position", Vector2.ZERO, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_after(r, 1.58, func(): _clear_mats(st.clear_nodes))
	_after(r, 1.70, func(): _b_idle(st))


static func _set_b_boil(st: Dictionary, v: float) -> void:
	for m in st.boil_mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("phase", v)


static func _b_idle(st: Dictionary) -> void:
	# 8 fps hand-redraw boil of every hatched shadow (wordmark ghost + ribbon shadows)
	var tw := _tw(st.fx)
	tw.set_loops()
	for v in _boil_cycle:
		tw.tween_callback(func(): _set_b_boil(st, float(v)))
		tw.tween_interval(0.125)


# =================================================================================================================
# C - "Clichê" (comic-print impact: Ben-Day halftone gradients + cross-hatch bursts)
# =================================================================================================================

static func _prepare_title_c(menu: Control, r: Control, parts: Dictionary) -> void:
	var back := _make_back(r, Color(0.96, 0.905, 0.80, 1.0))
	var cover: ColorRect = back[0]
	var fx: Control = back[1]
	_prep_bg(menu, parts, 1.06, Vector2(12, 0))
	# comic sun crown: boiling hatch rays + periodic Ben-Day dot ring
	var crown_st := {"spin": 0.0, "boil": 0.0, "ring_p": -1.0, "flare": 0.0}
	var crown := DrawBox.new(func(ci): _draw_c_crown(ci, crown_st), Vector2(300, 300))
	crown.position = SUN_C - Vector2(150, 150)
	crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(crown)
	# Ben-Day halftone bands behind the title and each ribbon
	var bands := []
	var title_band := _make_ben_day_band(Rect2(18, 24, 684, 176), Color("f0b04a"), -2.4)
	fx.add_child(title_band)
	bands.append(title_band)
	var ribbon_infos: Array = parts.get("ribbons", [])
	var band_cols := [Color("f0b04a"), Color("bf3f2e"), Color("f0b04a"), Color("bf3f2e")]
	for i in ribbon_infos.size():
		var b: Button = ribbon_infos[i].b
		var rot := -2.4 if i % 2 == 0 else 2.1
		var band := _make_ben_day_band(Rect2(b.position.x - 20, b.position.y - 16, b.size.x + 40, b.size.y + 32), band_cols[i % band_cols.size()], rot)
		fx.add_child(band)
		bands.append(band)
	# impact bursts layer (behind content, around edges)
	var slots := [{"cx": 360.0, "cy": 112.0, "w": 700.0, "h": 170.0, "p": 0.0, "a": 0.0, "c1": Color("fff0ca"), "c2": Color("f5bf64")}]
	for i in ribbon_infos.size():
		var b2: Button = ribbon_infos[i].b
		slots.append({"cx": b2.position.x + b2.size.x * 0.5, "cy": b2.position.y + b2.size.y * 0.5, "w": b2.size.x, "h": b2.size.y, "p": 0.0, "a": 0.0, "c1": Color("fff0ca"), "c2": Color("f5bf64")})
	var burst_st := {"slots": slots}
	var bursts := DrawBox.new(func(ci): _draw_c_bursts(ci, burst_st), Vector2(W, H))
	bursts.position = Vector2.ZERO
	fx.add_child(bursts)
	# title slams in oversized and tilted, then snaps straight
	var logo: RichTextLabel = parts.logo
	_prep(logo)
	logo.modulate.a = 0.0
	logo.offset_transform_scale = Vector2(1.19, 1.19)
	logo.offset_transform_rotation = deg_to_rad(-4.0)
	var who: Button = parts.who
	_prep(who)
	who.modulate.a = 0.0
	who.offset_transform_position = Vector2(-46, 0)
	who.offset_transform_scale = Vector2(0.92, 0.92)
	var coin: Control = parts.coin
	_prep(coin)
	coin.modulate.a = 0.0
	coin.offset_transform_position = Vector2(26, 0)
	coin.offset_transform_scale = Vector2(0.4, 0.4)
	var ribbons: Array = []
	for i in ribbon_infos.size():
		var b: Button = ribbon_infos[i].b
		_prep(b, Vector2(0.5, 0.5))
		b.modulate.a = 0.0
		if i % 2 == 0:
			b.offset_transform_position = Vector2(-264, 22)
			b.offset_transform_rotation = deg_to_rad(-5.2)
		else:
			b.offset_transform_position = Vector2(248, -10)
			b.offset_transform_rotation = deg_to_rad(4.6)
		b.offset_transform_scale = Vector2(1.03, 1.03)
		ribbons.append(b)
	var hint: Label = parts.daily_hint
	_prep(hint)
	hint.modulate.a = 0.0
	hint.offset_transform_position = Vector2(0, 10)
	var foot: ColorRect = parts.foot
	_prep(foot)
	foot.modulate.a = 0.0
	foot.offset_transform_position = Vector2(0, 130)
	var hair: ColorRect = parts.hair
	hair.modulate.a = 0.0
	var fbs: Array = []
	for fb in parts.get("foot_buttons", []):
		_prep(fb, Vector2(0.5, 0.5))
		fb.modulate.a = 0.0
		fb.offset_transform_position = Vector2(0, 16)
		fbs.append(fb)
	var st := {
		"cover": cover, "fx": fx, "crown": crown, "crown_st": crown_st, "bands": bands, "title_band": title_band,
		"bursts": bursts, "burst_st": burst_st, "logo": logo, "who": who, "coin": coin,
		"coin_label": _coin_label(coin), "coin_target": int(Save.coins), "ribbons": ribbons,
		"hint": hint, "foot": foot, "hair": hair, "fbs": fbs,
	}
	r.set_meta("uim_title", st)
	r.ready.connect(func(): _run_title_c(menu, r, parts, st), CONNECT_ONE_SHOT)


static func _make_ben_day_band(rect: Rect2, col: Color, rot_deg: float) -> ColorRect:
	var band := ColorRect.new()
	band.position = rect.position
	band.size = rect.size
	band.color = Color(col.r, col.g, col.b, 1.0)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = BENDAY_BAND
	m.set_shader_parameter("cell", 9.0)
	band.material = m
	_prep(band, Vector2(0.5, 0.5))
	band.offset_transform_rotation = deg_to_rad(rot_deg)
	band.modulate.a = 0.0
	return band


static func _run_title_c(menu: Control, r: Control, parts: Dictionary, st: Dictionary) -> void:
	var cover: ColorRect = st.cover
	var ctw := _tw(cover)
	ctw.tween_property(cover, "modulate:a", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ctw.tween_callback(cover.queue_free)
	_tween_bg(menu, parts, 0.30)
	# title Ben-Day band behind the slam
	var tb: ColorRect = st.title_band
	var tbtw := _tw(tb)
	tbtw.tween_interval(0.10)
	tbtw.tween_property(tb, "modulate:a", 0.95, 0.05)
	tbtw.parallel().tween_property(tb, "offset_transform_position", Vector2(20, 0), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).from(Vector2(-30, 0))
	tbtw.tween_property(tb, "modulate:a", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# wordmark slam
	var logo: RichTextLabel = st.logo
	var ltw := _tw(logo)
	ltw.tween_interval(0.04)
	ltw.tween_property(logo, "modulate:a", 1.0, 0.05)
	ltw.parallel().tween_property(logo, "offset_transform_scale", Vector2(0.94, 0.94), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ltw.parallel().tween_property(logo, "offset_transform_rotation", deg_to_rad(1.0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ltw.tween_property(logo, "offset_transform_scale", Vector2(1.058, 1.058), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ltw.parallel().tween_property(logo, "offset_transform_rotation", deg_to_rad(-0.6), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ltw.tween_property(logo, "offset_transform_scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ltw.parallel().tween_property(logo, "offset_transform_rotation", 0.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_after(r, 0.16, func(): _c_impact(r, st))
	# rule, coin
	var who: Button = st.who
	var wtw := _tw(who)
	wtw.tween_interval(0.25)
	wtw.tween_property(who, "modulate:a", 1.0, 0.07)
	wtw.parallel().tween_property(who, "offset_transform_position", Vector2.ZERO, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	wtw.parallel().tween_property(who, "offset_transform_scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var coin: Control = st.coin
	var ctw2 := _tw(coin)
	ctw2.tween_interval(0.26)
	ctw2.tween_property(coin, "modulate:a", 1.0, 0.05)
	ctw2.parallel().tween_property(coin, "offset_transform_scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ctw2.parallel().tween_property(coin, "offset_transform_position", Vector2.ZERO, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_roll_coin(st.coin_label, int(st.coin_target), 0.28, 0.30)
	# ribbons fly in with a Ben-Day band + hatch burst behind each
	var ribbons: Array = st.ribbons
	for i in ribbons.size():
		var b: Button = ribbons[i]
		var t0 := 0.32 + i * 0.10
		var tw := _tw(b)
		tw.tween_interval(t0)
		tw.tween_property(b, "modulate:a", 1.0, 0.07)
		tw.parallel().tween_property(b, "offset_transform_position", Vector2.ZERO, 0.25).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(b, "offset_transform_rotation", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(b, "offset_transform_scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func():
			if is_instance_valid(b):
				b.offset_transform_pivot_ratio = Vector2(0.5, 1.0))
		b.set_meta("uim_entrance", tw)
		var idx := i
		_after(r, t0, func(): _c_strip_fx(r, st, idx))
	# hint, footer kick-up, pictograms
	var hint: Label = st.hint
	var htw := _tw(hint)
	htw.tween_interval(0.80)
	htw.tween_property(hint, "modulate:a", 1.0, 0.10)
	htw.parallel().tween_property(hint, "offset_transform_position", Vector2.ZERO, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var foot: ColorRect = st.foot
	var ftw := _tw(foot)
	ftw.tween_interval(0.76)
	ftw.tween_property(foot, "modulate:a", 1.0, 0.08)
	ftw.parallel().tween_property(foot, "offset_transform_position", Vector2.ZERO, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var hair: ColorRect = st.hair
	var hatw := _tw(hair)
	hatw.tween_interval(0.76)
	hatw.tween_property(hair, "modulate:a", 1.0, 0.09)
	var fbs: Array = st.fbs
	for i in fbs.size():
		var fb: Button = fbs[i]
		var tw2 := _tw(fb)
		tw2.tween_interval(0.84 + i * 0.035)
		tw2.tween_property(fb, "modulate:a", 1.0, 0.06)
		tw2.parallel().tween_property(fb, "offset_transform_position", Vector2.ZERO, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# hide the transient halftone bands / burst layer once the entrance is over
	_after(r, 1.42, func():
		for band in st.bands:
			if is_instance_valid(band):
				band.visible = false
		if is_instance_valid(st.bursts):
			st.bursts.visible = false)
	_after(r, 1.55, func(): _c_idle(st))


static func _c_impact(r: Control, st: Dictionary) -> void:
	if not is_instance_valid(r) or not r.is_inside_tree():
		return
	var slots: Array = st.burst_st.slots
	var s0: Dictionary = slots[0]
	s0["a"] = 1.0
	var bursts: Control = st.bursts
	var tw := _tw(r)
	tw.tween_method(func(v: float):
		s0["p"] = v
		if is_instance_valid(bursts):
			bursts.queue_redraw(), 0.0, 1.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# crown flares on the hit, then relaxes
	var cs: Dictionary = st.crown_st
	var crown: Control = st.crown
	var ftw := _tw(r)
	ftw.tween_method(func(v: float):
		cs["flare"] = v
		if is_instance_valid(crown):
			crown.queue_redraw(), 1.0, 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _c_strip_fx(r: Control, st: Dictionary, idx: int) -> void:
	if not is_instance_valid(r) or not r.is_inside_tree():
		return
	var bands: Array = st.bands
	var band_i := idx + 1
	if band_i < bands.size() and is_instance_valid(bands[band_i]):
		var band: ColorRect = bands[band_i]
		var side := -1.0 if idx % 2 == 0 else 1.0
		_kill_meta(band, "uim_tw")
		var tw := _tw(band)
		tw.tween_property(band, "modulate:a", 0.94, 0.04)
		tw.parallel().tween_property(band, "offset_transform_position", Vector2(22.0 * side, 0), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).from(Vector2(-26.0 * side, 0))
		tw.tween_property(band, "modulate:a", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		band.set_meta("uim_tw", tw)
	var slots: Array = st.burst_st.slots
	var slot_i := idx + 1
	if slot_i < slots.size():
		var slot: Dictionary = slots[slot_i]
		var bursts: Control = st.bursts
		slot["a"] = 1.0
		var btw := _tw(r)
		btw.tween_method(func(v: float):
			slot["p"] = v
			if is_instance_valid(bursts):
				bursts.queue_redraw(), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _draw_c_bursts(ci: Control, st: Dictionary) -> void:
	for slot in st.slots:
		if float(slot.a) > 0.001:
			_draw_perimeter_burst(ci, float(slot.cx), float(slot.cy), float(slot.w), float(slot.h), float(slot.p), float(slot.a), slot.c1, slot.c2)


static func _draw_c_crown(ci: Control, st: Dictionary) -> void:
	var c := Vector2(150, 150)
	var spin := float(st.get("spin", 0.0))
	var boil := float(st.get("boil", 0.0))
	var flare := float(st.get("flare", 0.0))
	# 24 short radial hatch strokes (alternating carnelian / sepia ink) that slowly turn and boil
	for i in 24:
		var a := spin + TAU * float(i) / 24.0 + (0.028 * boil if i % 2 == 0 else -0.028 * boil)
		var d := Vector2(cos(a), sin(a))
		var even := i % 2 == 0
		var r0 := 65.0 if even else 69.0
		var r1 := (94.0 if even else 82.0) * (1.0 + 0.26 * flare)
		var col := Color("b64332") if even else Color("5a3322")
		col.a = (0.52 + 0.28 * flare) if even else (0.44 + 0.24 * flare)
		ci.draw_line(c + d * r0, c + d * r1, col, 2.9 if even else 2.1, true)
	# expanding Ben-Day dot ring pulse
	var rp := float(st.get("ring_p", -1.0))
	if rp >= 0.0 and rp < 1.0:
		for i in 40:
			var ang := TAU * float(i) / 40.0 + rp * 0.35
			var dd := Vector2(cos(ang), sin(ang))
			var rr := 72.0 + 58.0 * rp
			var dc := Color("f0b04a") if i % 2 == 0 else Color("b64332")
			ci.draw_circle(c + dd * rr, 3.5 * (1.0 - 0.5 * rp), Color(dc, (1.0 - rp) * 0.9))


static func _c_idle(st: Dictionary) -> void:
	var crown: Control = st.crown
	if not is_instance_valid(crown):
		return
	var cs: Dictionary = st.crown_st
	# slow continuous rotation of the hatch crown
	var spin_tw := _tw(crown)
	spin_tw.set_loops()
	spin_tw.tween_method(func(v: float):
		cs["spin"] = v
		if is_instance_valid(crown):
			crown.queue_redraw(), 0.0, TAU, 240.0).set_trans(Tween.TRANS_LINEAR)
	# 8 fps hand-redraw boil
	var boil_tw := _tw(crown)
	boil_tw.set_loops()
	for v in _boil_cycle:
		boil_tw.tween_callback(func():
			cs["boil"] = float(v)
			if is_instance_valid(crown):
				crown.queue_redraw())
		boil_tw.tween_interval(0.125)
	# periodic Ben-Day dot pulse ring
	var ring_tw := _tw(crown)
	ring_tw.set_loops()
	ring_tw.tween_interval(2.0)
	ring_tw.tween_method(func(v: float):
		cs["ring_p"] = v
		if is_instance_valid(crown):
			crown.queue_redraw(), 0.0, 1.0, 1.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ring_tw.tween_callback(func():
		cs["ring_p"] = -1.0
		if is_instance_valid(crown):
			crown.queue_redraw())
	ring_tw.tween_interval(2.2)


# =================================================================================================================
# Screen transitions (called from menu.gd's _cut only while a flag is active)
# =================================================================================================================

static func _layer(menu: Control) -> Control:
	if menu.has_meta("uim_layer"):
		var l = menu.get_meta("uim_layer")
		if l != null and is_instance_valid(l):
			return l
	var layer := Control.new()
	layer.name = "UiMotionLayer"
	layer.position = Vector2.ZERO
	layer.size = Vector2(W, H)
	layer.z_index = 200
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.visible = false
	menu.add_child(layer)
	menu.set_meta("uim_layer", layer)
	return layer


static func _clear_layer(layer: Control) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	for c in layer.get_children():
		c.queue_free()


static func transition(menu: Control, swap: Callable, dir: String = "forward") -> void:
	var m := mode()
	if m == "":
		swap.call()
		return
	if reduce():
		_fade_transition(menu, swap)
		return
	if bool(menu.get_meta("uim_transition_busy", false)):
		return
	menu.set_meta("uim_transition_busy", true)
	var layer := _layer(menu)
	layer.visible = true
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var d := 1.0 if dir == "forward" else -1.0
	match m:
		"a":
			await _trans_a(menu, layer, swap, d)
		"b":
			await _trans_b(menu, layer, swap, d)
		"c":
			await _trans_c(menu, layer, swap, d)
	if not is_instance_valid(menu) or not is_instance_valid(layer):
		return
	_clear_layer(layer)
	layer.visible = false
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.set_meta("uim_transition_busy", false)


static func _get_tree(node: Node) -> SceneTree:
	return node.get_tree() if node != null and is_instance_valid(node) else null


static func _next_frame(node: Node) -> void:
	var tree := _get_tree(node)
	if tree != null:
		await tree.process_frame


static func _wait_tree(node: Node, sec: float) -> void:
	var tree := _get_tree(node)
	if tree != null:
		await tree.create_timer(sec, true, false, true).timeout


## Reduce motion: a short ink dissolve (no dot growth, no hatch sweep, no cutting, no scaling).
static func _fade_transition(menu: Control, swap: Callable) -> void:
	if bool(menu.get_meta("uim_transition_busy", false)):
		return
	menu.set_meta("uim_transition_busy", true)
	var layer := _layer(menu)
	layer.visible = true
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color(0.09, 0.07, 0.06, 0.0)
	veil.position = Vector2.ZERO
	veil.size = Vector2(W, H)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(veil)
	var tw := _tw(veil)
	tw.tween_property(veil, "color:a", 1.0, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_instance_valid(menu):
		return
	swap.call()
	await _next_frame(menu)
	if not is_instance_valid(menu) or not is_instance_valid(veil):
		return
	var tw2 := _tw(veil)
	tw2.tween_property(veil, "color:a", 0.0, 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw2.finished
	if not is_instance_valid(menu) or not is_instance_valid(layer):
		return
	_clear_layer(layer)
	layer.visible = false
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.set_meta("uim_transition_busy", false)


static func _trans_rect(layer: Control, shader: Shader) -> Array:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var rect := ColorRect.new()
	rect.color = Color.WHITE
	rect.position = Vector2.ZERO
	rect.size = Vector2(W, H)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = mat
	layer.add_child(rect)
	return [rect, mat]


## A "Trama": two-print halftone dissolve (carnelian fringe + key ink dot screen) covering and uncovering.
static func _trans_a(menu: Control, layer: Control, swap: Callable, dir: float) -> void:
	var made := _trans_rect(layer, HALFTONE_DISSOLVE)
	var rect: ColorRect = made[0]
	var mat: ShaderMaterial = made[1]
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("dir", dir)
	var tw := _tw(rect)
	tw.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_instance_valid(menu) or not is_instance_valid(rect):
		return
	swap.call()
	await _next_frame(menu)
	if not is_instance_valid(menu) or not is_instance_valid(rect):
		return
	# reveal: continue the sweep in the same visual direction with dots shrinking away
	mat.set_shader_parameter("dir", -dir)
	var tw2 := _tw(rect)
	tw2.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 1.0, 0.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw2.finished


## B "Rashura": dark hatched board sweeps in behind a comb of hatch teeth, then is scratched away.
static func _trans_b(menu: Control, layer: Control, swap: Callable, dir: float) -> void:
	var made := _trans_rect(layer, SCRATCHBOARD)
	var rect: ColorRect = made[0]
	var mat: ShaderMaterial = made[1]
	mat.set_shader_parameter("cover", 0.0)
	mat.set_shader_parameter("scratch", 0.0)
	mat.set_shader_parameter("dir", dir)
	var tw := _tw(rect)
	tw.tween_method(func(v: float): mat.set_shader_parameter("cover", v), 0.0, 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_instance_valid(menu) or not is_instance_valid(rect):
		return
	swap.call()
	await _next_frame(menu)
	if not is_instance_valid(menu) or not is_instance_valid(rect):
		return
	var tw2 := _tw(rect)
	tw2.tween_method(func(v: float): mat.set_shader_parameter("scratch", v), 0.0, 1.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw2.finished


## C "Clichê": two Ben-Day halftone-panel pages slam shut, 2-frame hatch impact burst, snap open.
static func _trans_c(menu: Control, layer: Control, swap: Callable, dir: float) -> void:
	var made := _trans_rect(layer, BENDAY_PANELS)
	var rect: ColorRect = made[0]
	var mat: ShaderMaterial = made[1]
	mat.set_shader_parameter("close", 0.0)
	mat.set_shader_parameter("impact", 0.0)
	mat.set_shader_parameter("dir", dir)
	var tw := _tw(rect)
	tw.tween_method(func(v: float): mat.set_shader_parameter("close", v), 0.0, 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_instance_valid(menu) or not is_instance_valid(rect):
		return
	swap.call()
	await _next_frame(menu)
	if not is_instance_valid(menu) or not is_instance_valid(rect):
		return
	var fs := flash_scale()
	if fs > 0.0:
		mat.set_shader_parameter("impact", clampf(fs, 0.35, 1.0))
		await _next_frame(menu)
		await _next_frame(menu)
		if not is_instance_valid(rect):
			return
		mat.set_shader_parameter("impact", 0.0)
	var tw2 := _tw(rect)
	tw2.tween_method(func(v: float): mat.set_shader_parameter("close", v), 1.0, 0.0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw2.finished
