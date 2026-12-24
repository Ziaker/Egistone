extends Node
## Elastic band feedback for the ribbon/slab buttons of Egistone (creator, 2026-12-19): a MIX of the two approved
## interactions of Egistone-Botoes.html -- OPTION B "Tensão elástica" (the band yields at the contact, follows the
## finger, rebounds with a damped cosine) and OPTION C "Tinta por contato" (the contact ink spreads from the finger
## with wavy fronts; on release the original colour comes back from the touch centre).
##
## How it works: while pressed, the button is drawn by a separate overlay (a ColorRect with a canvas_item shader) that
## samples a one-shot capture of the button's full appearance (slab texture, extrusion, shadow, label, icon). The
## shader reproduces the HTML canvas math per pixel: the B gaussian/column warp (inverse mapped, so no mesh needed) and
## the C ink/return wavy clips in the undeformed surface space, so the warp carries the ink with the material. The real
## Button is never moved, resized or re-anchored; only its own drawing is hidden while the overlay runs and restored
## exactly when the surface settles. Idle buttons have no processing and no visible overlay.
##
## Attach with `preload("res://scripts/ui/elastic_button.gd").wire(button, kind)`.
## Disabled buttons, ScrollContainer take-over, focus loss, drag-out and removal are handled as cancellations.

enum State { IDLE, PRESSING, HOLDING, RELEASING, CANCELLED }

# --- parameters: single source of truth (also pushed to the shader uniforms) --------------------------------
# OPTION B -- Tensão elástica
const PRESS_DURATION_MS := 128.0
const PRESS_OVERSHOOT := 0.22
const PRESS_FREQUENCY_PER_MS := 0.035
const PRESS_DAMPING_MS := 200.0
const SPATIAL_FALLOFF := 15.0
const DEFORMATION_AMPLITUDE := 41.0
const EDGE_LIFT := 10.0
const LOCAL_COMPRESSION := 0.22
const HOLD_AMPLITUDE := 1.8
const HOLD_FREQUENCY_PER_MS := 0.009
const RELEASE_FREQUENCY := 25.0
const RELEASE_DAMPING := 6.0
const RELEASE_DURATION_MS := 720.0
const CANCEL_DURATION_MS := 160.0
const MINIMUM_EFFECTIVE_TAP_MS := 65.0
# OPTION C -- Tinta por contato (the ink half of the mix)
const INK_PRESS_MS := 255.0
const INK_RELEASE_SIZE_MS := 92.0
const INK_RETURN_DELAY_MS := 80.0
const INK_RETURN_MS := 305.0
const INK_CANCEL_MS := 185.0
const INK_EDGE_BASE_PX := 36.0
const INK_WAVE_A1 := 6.0
const INK_WAVE_A2 := 3.0
const INK_WAVE_TILT := 11.0
const INK_WAVE_MID := 0.5

## Light ribbons take the teal ground + cream ink alt palette; dark ribbons take gold ground + dark ink (HTML C).
const LIGHT_KINDS := ["sand", "sand_hot", "gold", "coral"]
## Vertical/horizontal breathing room around the captured button for the warp (720x1280 canvas pixels).
const PAD_X := 2.0
const PAD_TOP := 32.0
const PAD_BOTTOM := 20.0

const SHADER := preload("res://assets/shaders/ui/elastic_button.gdshader")

## One off-screen host under the Window keeps the capture viewports (and their proxy buttons) out of every screen's
## subtree, so tree scans, accessibility and layout code never see them. Each capture remains UPDATE_DISABLED (one
## shot) and is freed with its owner button.
static var _host: Node

var _b: Button
var _kind := ""
var _light := false
var _state: int = State.IDLE

var _t_ms := 0.0            # clock since the contact began
var _release_ms := 0.0      # clock since release/cancel began
var _hold_ms := 0.0
var _u := 0.5
var _v := 0.0
var _amp := 0.0
var _ink_r := 0.0
var _ink_edge := 0.0
var _k_rel_b := 0.0
var _k_rel_c := 0.0
var _k_can_b := 0.0
var _k_can_c := 0.0

var _pointer := false       # the active contact belongs to a pointer (vs. keyboard)
var _overlay: Node2D        # drawn in button-local space; Node2D keeps exact subpixel placement (no Control snapping)
var _overlay_size := Vector2.ZERO
var _mat: ShaderMaterial
var _capture: SubViewport
var _cap_tex: Texture2D
var _cap_valid := false
var _cap_sig := ""
var _cap_px := Vector2.ZERO        # capture texture size (physical px)
var _cap_ppu := Vector2.ONE        # physical px per logical canvas unit
var _cap_origin := Vector2.ZERO    # logical position of texel (0,0) in button-local coords
var _cap_grid := Vector2.ZERO      # subpixel phase of the capture grid (logical)
var _face := Vector2.ZERO
var _originals_hidden := false
var _saved_self := Color.WHITE
var _hidden: Array = []
var _scroll: ScrollContainer
var _scroll_snap := Vector2.ZERO
var _prewarm_queued := false
var _capture_in_host := false

## Test/probe hook: when true, `_process` does not advance the clock; drive it with `advance_ms`.
var manual_clock := false


## Makes `b` an elastic band button. `kind` is the ribbon kind ("sand", "lapis", "carnelian", "gold"...); light kinds
## get the teal/cream ink palette. Safe to call twice (returns the existing controller).
static func wire(b: Button, kind := "") -> Node:
	if b == null or not is_instance_valid(b):
		return null
	if b.has_meta("elastic_button"):
		var prev = b.get_meta("elastic_button")
		if is_instance_valid(prev):
			return prev
	var script: GDScript = load("res://scripts/ui/elastic_button.gd")
	var e: Node = script.new()
	e.name = "ElasticButton"
	e._b = b
	e.set_kind(kind)
	e.set_meta("elastic_internal", true)
	b.add_child(e)
	b.set_meta("elastic_button", e)
	e._setup()
	return e


## The ribbon under the button changed (night mode).
func set_kind(kind: String) -> void:
	_kind = kind
	_light = kind in LIGHT_KINDS


## Returns the controller attached to `b`, or null.
static func of(b: Button) -> Node:
	if b != null and is_instance_valid(b) and b.has_meta("elastic_button"):
		var e = b.get_meta("elastic_button")
		if is_instance_valid(e):
			return e
	return null


func _ready() -> void:
	_queue_prewarm()


func _setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	_b.gui_input.connect(_on_gui_input)
	_b.button_down.connect(_on_button_down)
	_b.button_up.connect(_on_button_up)
	_b.resized.connect(_on_button_resized)
	_queue_prewarm()


# ---------------------------------------------------------------------------------------------------------------
# Public state (tests, probes)
# ---------------------------------------------------------------------------------------------------------------

## Ready-state names: "idle" | "pressing" | "holding" | "releasing" | "cancelled" | "disabled".
func state_name() -> String:
	if _state == State.IDLE:
		if _b != null and is_instance_valid(_b) and _b.disabled:
			return "disabled"
		return "idle"
	match _state:
		State.PRESSING:
			return "pressing"
		State.HOLDING:
			return "holding"
		State.RELEASING:
			return "releasing"
		State.CANCELLED:
			return "cancelled"
	return "idle"


func is_active() -> bool:
	return _state != State.IDLE


func capture_ready() -> bool:
	return _cap_valid and _capture != null and is_instance_valid(_capture) and _overlay != null and is_instance_valid(_overlay)


func overlay_visible() -> bool:
	return _overlay != null and is_instance_valid(_overlay) and _overlay.visible


## Current sampled values (the same numbers the shader receives).
func sample() -> Dictionary:
	return {
		"state": state_name(), "u": _u, "v": _v, "amp": _amp, "ink_r": _ink_r, "ink_edge": _ink_edge,
		"t_ms": _t_ms, "release_ms": _release_ms, "hold_ms": _hold_ms,
	}


## Advances the whole interaction clock by `dt_ms` real milliseconds (called by `_process`, or by tests/probes).
func advance_ms(dt_ms: float) -> void:
	if dt_ms <= 0.0 or _state == State.IDLE:
		return
	match _state:
		State.PRESSING, State.HOLDING:
			_t_ms += dt_ms
			if _state == State.PRESSING and _t_ms >= PRESS_DURATION_MS:
				_state = State.HOLDING
			_sample_press()
			_push_uniforms()
		State.RELEASING:
			_release_ms += dt_ms
			if _release_ms >= RELEASE_DURATION_MS:
				_finish()
				return
			_sample_release()
			_push_uniforms()
		State.CANCELLED:
			_release_ms += dt_ms
			if _release_ms >= _cancel_end_ms():
				_finish()
				return
			_sample_cancel()
			_push_uniforms()


## Normalized contact x for the current state (0..1 across the button face).
func contact_u() -> float:
	return _u


# ---------------------------------------------------------------------------------------------------------------
# Clock / process
# ---------------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _state == State.IDLE:
		set_process(false)
		return
	if manual_clock:
		return
	_runtime_checks()
	if _state == State.IDLE:
		return
	var dt_ms := delta * 1000.0
	var ts := Engine.time_scale
	if ts > 0.0001:
		dt_ms /= ts     # real elapsed time even in hit-stop/slow motion
	advance_ms(dt_ms)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_cancel_from_runtime()
	elif what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_UNPARENTED:
		_stop_now()
		_drop_capture()


static func _capture_host(anchor: Node) -> Node:
	if _host != null and is_instance_valid(_host) and _host.is_inside_tree():
		return _host
	var tree := anchor.get_tree()
	if tree == null:
		return null
	var root := tree.root
	var h := root.get_node_or_null("ElasticCaptureHost")
	if h == null:
		h = Node.new()
		h.name = "ElasticCaptureHost"
		h.set_meta("elastic_internal", true)
		root.add_child(h)
	_host = h
	return h


func _drop_capture() -> void:
	_cap_valid = false
	_cap_sig = ""
	var sv := _capture
	_capture = null
	_cap_tex = null
	if sv != null and is_instance_valid(sv):
		if sv.get_parent() != null:
			sv.get_parent().remove_child(sv)
		sv.queue_free()
	_capture_in_host = false


func _runtime_checks() -> void:
	if _b == null or not is_instance_valid(_b) or not _b.is_inside_tree() or not _b.is_visible_in_tree():
		_stop_now()
		return
	if _state == State.PRESSING or _state == State.HOLDING:
		if _b.disabled:
			_start_cancel()
			return
		if _scroll != null and is_instance_valid(_scroll):
			if not Vector2(_scroll.scroll_horizontal, _scroll.scroll_vertical).is_equal_approx(_scroll_snap):
				_start_cancel()     # the ScrollContainer took over the gesture


func _cancel_from_runtime() -> void:
	if _state == State.PRESSING or _state == State.HOLDING:
		_start_cancel()


# ---------------------------------------------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------------------------------------------

func _on_gui_input(ev: InputEvent) -> void:
	if _b == null or not is_instance_valid(_b) or _b.disabled:
		return
	if ev is InputEventMouseButton:
		if ev.button_index != MOUSE_BUTTON_LEFT:
			return
		if ev.pressed:
			if _pointer or _reduce_motion():
				return
			_pointer = true
			if _state == State.PRESSING or _state == State.HOLDING:
				# button_down arrived first in the same event: take the pointer position, keep the clock
				_set_u_from_x(ev.position.x)
				_push_uniforms()
			else:
				_set_u_from_x(ev.position.x)
				_begin_contact()
		elif _pointer:
			_pointer = false
			if _state == State.PRESSING or _state == State.HOLDING:
				if _inside(ev.position):
					_set_u_from_x(ev.position.x)
					_begin_release()
				else:
					_start_cancel()
	elif ev is InputEventMouseMotion and _pointer:
		if _state == State.PRESSING or _state == State.HOLDING:
			if _inside(ev.position):
				_set_u_from_x(ev.position.x)
				_push_uniforms()
			else:
				_start_cancel()


## Keyboard activation (Space/Enter on a focused button): BaseButton emits button_down/up; the band bends at centre.
func _on_button_down() -> void:
	if _pointer or _b.disabled or _reduce_motion():
		return
	if _state == State.PRESSING or _state == State.HOLDING:
		return
	_u = 0.5
	_begin_contact()


func _on_button_up() -> void:
	if _pointer:
		return
	if _state == State.PRESSING or _state == State.HOLDING:
		_begin_release()


func _inside(pos: Vector2) -> bool:
	if _b == null or not is_instance_valid(_b):
		return false
	# the Button's own rect is the valid contact area: leaving it cancels the pressure at once (as native Buttons do)
	return pos.x >= 0.0 and pos.x <= _b.size.x and pos.y >= 0.0 and pos.y <= _b.size.y


func _set_u_from_x(x: float) -> void:
	var w := maxf(1.0, _b.size.x)
	_u = clampf(x / w, 0.0, 1.0)


# ---------------------------------------------------------------------------------------------------------------
# State transitions
# ---------------------------------------------------------------------------------------------------------------

func _begin_contact() -> void:
	if _b == null or not is_instance_valid(_b) or _b.disabled or _reduce_motion():
		return
	_restore_originals()
	if not _ensure_capture():
		return
	_t_ms = 0.0
	_release_ms = 0.0
	_hold_ms = 0.0
	_k_rel_b = 0.0
	_k_rel_c = 0.0
	_k_can_b = 0.0
	_k_can_c = 0.0
	_v = 0.0
	_amp = 0.0
	_ink_r = 0.0
	_ink_edge = 0.0
	_state = State.PRESSING
	_scroll = _find_scroll()
	_scroll_snap = Vector2(_scroll.scroll_horizontal, _scroll.scroll_vertical) if _scroll != null else Vector2.ZERO
	_hide_originals()
	if _overlay != null:
		_overlay.visible = true
	_push_uniforms()
	set_process(true)


func _begin_release() -> void:
	_pointer = false
	_hold_ms = _t_ms
	var hold_eff := maxf(_hold_ms, MINIMUM_EFFECTIVE_TAP_MS)
	_k_rel_b = _ease_out_cubic(hold_eff / PRESS_DURATION_MS)
	_k_rel_c = _ease_out_cubic(hold_eff / INK_PRESS_MS)
	_release_ms = 0.0
	_state = State.RELEASING
	_sample_release()
	_push_uniforms()
	set_process(true)


func _start_cancel() -> void:
	if not (_state == State.PRESSING or _state == State.HOLDING):
		return
	_pointer = false
	var hold_eff := maxf(_t_ms, MINIMUM_EFFECTIVE_TAP_MS)
	_k_can_b = _ease_out_cubic(hold_eff / PRESS_DURATION_MS)
	_k_can_c = _ease_out_cubic(hold_eff / INK_PRESS_MS)
	_release_ms = 0.0
	_state = State.CANCELLED
	_sample_cancel()
	_push_uniforms()
	set_process(true)


func _finish() -> void:
	_state = State.IDLE
	_pointer = false
	_v = 0.0
	_amp = 0.0
	_ink_r = 0.0
	_ink_edge = 0.0
	_t_ms = 0.0
	_release_ms = 0.0
	_restore_originals()
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.visible = false
	set_process(false)


## Removes the effect immediately (node leaving the tree, button hidden/freed): no rebound, original restored.
func _stop_now() -> void:
	_state = State.IDLE
	_pointer = false
	_v = 0.0
	_amp = 0.0
	_ink_r = 0.0
	_ink_edge = 0.0
	_restore_originals()
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.visible = false
	set_process(false)


# ---------------------------------------------------------------------------------------------------------------
# Math (verbatim from the approved HTML: option B + option C)
# ---------------------------------------------------------------------------------------------------------------

static func _ease_out_cubic(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - c, 3.0)


func _sample_press() -> void:
	var t := _t_ms
	var k := _ease_out_cubic(t / PRESS_DURATION_MS)
	_v = k * (1.0 + PRESS_OVERSHOOT * sin(t * PRESS_FREQUENCY_PER_MS) * exp(-t / PRESS_DAMPING_MS))
	_amp = sin(t * HOLD_FREQUENCY_PER_MS) * HOLD_AMPLITUDE * k
	_ink_r = _ease_out_cubic(t / INK_PRESS_MS)
	_ink_edge = 0.0


func _sample_release() -> void:
	var s := _release_ms / 1000.0
	_v = _k_rel_b * cos(RELEASE_FREQUENCY * s) * exp(-RELEASE_DAMPING * s)
	_amp = 0.0
	_ink_r = _k_rel_c + (1.0 - _k_rel_c) * _ease_out_cubic(_release_ms / INK_RELEASE_SIZE_MS)
	_ink_edge = _ease_out_cubic((_release_ms - INK_RETURN_DELAY_MS) / INK_RETURN_MS)


func _sample_cancel() -> void:
	_v = _k_can_b * (1.0 - _ease_out_cubic(_release_ms / CANCEL_DURATION_MS))
	_amp = 0.0
	_ink_r = _k_can_c * (1.0 - _ease_out_cubic(_release_ms / INK_CANCEL_MS))
	_ink_edge = 0.0


func _cancel_end_ms() -> float:
	return maxf(CANCEL_DURATION_MS, INK_CANCEL_MS)


func _reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var st := get_tree().root.get_node_or_null("Settings")
	return st != null and st.has_method("reduce_motion") and st.reduce_motion()


func _find_scroll() -> ScrollContainer:
	var n: Node = _b.get_parent()
	while n != null:
		if n is ScrollContainer:
			return n
		n = n.get_parent()
	return null


# ---------------------------------------------------------------------------------------------------------------
# Rendering: one-shot capture of the full button + overlay shader
# ---------------------------------------------------------------------------------------------------------------

func _on_button_resized() -> void:
	if _state == State.IDLE:
		_cap_valid = false
		_queue_prewarm()


func _queue_prewarm() -> void:
	if _prewarm_queued or not is_inside_tree():
		return
	_prewarm_queued = true
	_prewarm_deferred.call_deferred()


func _prewarm_deferred() -> void:
	_prewarm_queued = false
	if not is_inside_tree() or _b == null or not is_instance_valid(_b):
		return
	await get_tree().process_frame
	if not is_inside_tree() or _b == null or not is_instance_valid(_b):
		return
	if _state != State.IDLE or _b.disabled or _reduce_motion():
		return
	if not _b.is_visible_in_tree() or _b.size.x < 4.0 or _b.size.y < 4.0:
		return
	_ensure_capture()


func _ensure_capture() -> bool:
	if _b == null or not is_instance_valid(_b) or not is_inside_tree() or not _b.is_inside_tree():
		return false
	var w := _b.size.x
	var h := _b.size.y
	if w < 4.0 or h < 4.0:
		return false
	var sb := _b.get_theme_stylebox("normal")
	var e_l := 0.0
	var e_t := 0.0
	var e_r := 0.0
	var e_b := 0.0
	if sb is StyleBoxTexture:
		e_l = maxf(0.0, sb.expand_margin_left)
		e_t = maxf(0.0, sb.expand_margin_top)
		e_r = maxf(0.0, sb.expand_margin_right)
		e_b = maxf(0.0, sb.expand_margin_bottom)
	# Live Controls snap their drawing origin to the logical pixel grid (gui/common/snap_controls_to_pixels): a button
	# at x=86.5 draws at x=87. The capture replicates that snapped origin in logical units at the live display density
	# and subpixel phase, so the overlay replaces the live button without any shift, blur or glyph-placement pop.
	var gt := _b.get_global_transform_with_canvas()
	var vp_xf := _b.get_viewport().get_final_transform()
	var sc := vp_xf.get_scale() * gt.get_scale()
	var sx := clampf(absf(sc.x), 0.25, 4.0)
	var sy := clampf(absf(sc.y), 0.25, 4.0)
	var ppu := Vector2(sx, sy)
	var gsnap := Vector2(round(gt.origin.x), round(gt.origin.y))
	var origin_log := Vector2(PAD_X + e_l, PAD_TOP + e_t)
	var o_log := (gsnap - origin_log).floor()      # integer logical origin of the capture; overlay sits at o_log
	var p_log := gsnap - o_log                     # integer logical position of the proxy content inside the capture
	var grid := Vector2.ZERO
	var log_w := w + e_l + e_r + 2.0 * PAD_X
	var log_h := h + e_t + e_b + PAD_TOP + PAD_BOTTOM
	var cap_w := int(ceil(log_w)) + 1
	var cap_h := int(ceil(log_h)) + 1
	var px := Vector2i(int(ceil(cap_w * sx)), int(ceil(cap_h * sy)))
	var sig := _capture_signature(w, h, ppu, p_log, sb)
	if _cap_valid and _cap_sig == sig and _capture != null and is_instance_valid(_capture) and _overlay != null and is_instance_valid(_overlay):
		return true
	# --- rebuild the capture ---
	_drop_capture()
	var host := _capture_host(self)
	if host == null:
		return false
	var sv := SubViewport.new()
	sv.name = "Capture"
	sv.size = px
	sv.transparent_bg = true
	sv.disable_3d = true
	sv.gui_disable_input = true
	sv.msaa_2d = Viewport.MSAA_DISABLED
	sv.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var live_over := _b.get_viewport().get_oversampling() if _b.get_viewport().has_method("get_oversampling") else 0.0
	if live_over <= 0.001:
		live_over = (sx + sy) * 0.5
	sv.oversampling_override = live_over   # glyphs rasterise at the live screen density (same as the window)
	sv.set_meta("elastic_internal", true)
	host.add_child(sv)
	_capture_in_host = true
	var stage := Control.new()
	stage.name = "Stage"
	# stage scales the capture like the window scales the canvas; proxy.position is an integer logical position,
	# so the proxy snaps exactly like the live button does.
	stage.position = Vector2.ZERO
	stage.scale = ppu
	stage.size = Vector2(px)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(stage)
	var proxy := _make_proxy()
	proxy.position = p_log
	proxy.size = Vector2(w, h)
	stage.add_child(proxy)
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	_capture = sv
	_cap_tex = sv.get_texture()
	_cap_px = Vector2(px)
	_cap_ppu = ppu
	_cap_origin = p_log
	_cap_grid = grid
	_face = Vector2(w, h)
	_cap_sig = sig
	_cap_valid = true
	if _overlay == null or not is_instance_valid(_overlay):
		_overlay = Node2D.new()
		_overlay.name = "ElasticOverlay"
		_overlay.set_meta("elastic_internal", true)
		_overlay.visible = false
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		_overlay.material = _mat
		_overlay.draw.connect(_draw_overlay)
		_b.add_child(_overlay)
	_apply_shader_params()
	_mat.set_shader_parameter("surface", _cap_tex)
	_mat.set_shader_parameter("surface_px", _cap_px)
	_mat.set_shader_parameter("px_per_unit", _cap_ppu)
	_mat.set_shader_parameter("origin", _cap_origin)
	_mat.set_shader_parameter("grid_phase", _cap_grid)
	_mat.set_shader_parameter("face", _face)
	_mat.set_shader_parameter("light_ribbon", 1.0 if _light else 0.0)
	_overlay.position = -(_cap_origin + _cap_grid)
	_overlay_size = _cap_px / _cap_ppu
	_overlay.queue_redraw()
	return true


## Draws the shader quad (UV 0..1 across the overlay): the fragment shader samples the captured surface itself.
func _draw_overlay() -> void:
	if _overlay_size.x > 0.0 and _overlay_size.y > 0.0:
		_overlay.draw_texture_rect(_white_texture(), Rect2(Vector2.ZERO, _overlay_size), false)


static var _white_tex: ImageTexture

static func _white_texture() -> ImageTexture:
	if _white_tex == null or not is_instance_valid(_white_tex):
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex


func _apply_shader_params() -> void:
	_mat.set_shader_parameter("spatial_falloff", SPATIAL_FALLOFF)
	_mat.set_shader_parameter("deformation_amp", DEFORMATION_AMPLITUDE)
	_mat.set_shader_parameter("edge_lift", EDGE_LIFT)
	_mat.set_shader_parameter("local_compression", LOCAL_COMPRESSION)
	_mat.set_shader_parameter("ink_edge_base", INK_EDGE_BASE_PX)
	_mat.set_shader_parameter("wave_a1", INK_WAVE_A1)
	_mat.set_shader_parameter("wave_a2", INK_WAVE_A2)
	_mat.set_shader_parameter("wave_tilt", INK_WAVE_TILT)
	_mat.set_shader_parameter("wave_mid", INK_WAVE_MID)


func _push_uniforms() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("u", _u)
	_mat.set_shader_parameter("b_v", _v)
	_mat.set_shader_parameter("b_amp", _amp)
	_mat.set_shader_parameter("ink_r", _ink_r)
	_mat.set_shader_parameter("ink_edge", _ink_edge)


func _capture_signature(w: float, h: float, ppu: Vector2, ph: Vector2, sb: StyleBox) -> String:
	var parts := PackedStringArray()
	parts.append(_b.text)
	parts.append("%.2f,%.2f,%.3f,%.3f,%.3f,%.3f" % [w, h, ppu.x, ppu.y, ph.x, ph.y])
	parts.append(str(_b.get_theme_font_size("font_size")))
	var f := _b.get_theme_font("font")
	parts.append(str(f.get_instance_id()) if f != null else "0")
	parts.append(_b.get_theme_color("font_color").to_html())
	parts.append("L" if _light else "D")
	parts.append(str(int(_b.flat)))
	parts.append(str(sb.get_instance_id()) if sb != null else "0")
	var th := _effective_theme()
	parts.append(str(th.get_instance_id()) if th != null else "0")
	for c in _b.get_children():
		if c == _overlay or c is SubViewport or (c is Node and (c as Node).has_meta("elastic_internal")):
			continue
		if c is CanvasItem:
			var ci := c as CanvasItem
			var tex = c.get("texture")
			parts.append("%s:%s:%.2f,%.2f,%.2f,%.2f:%s:%s" % [c.get_class(), str(tex.get_instance_id()) if tex != null else "-",
				ci.position.x, ci.position.y, ci.size.x, ci.size.y, ci.modulate.to_html(), "1" if ci.visible else "0"])
	return "|".join(parts)


func _effective_theme() -> Theme:
	var t: Theme = _b.theme
	var n: Node = _b.get_parent()
	while t == null and n != null:
		if n is Control:
			t = (n as Control).theme
		elif n is Window:
			t = (n as Window).theme
		n = n.get_parent()
	return t


## A detached copy of the button that draws the same appearance once inside the capture viewport.
func _make_proxy() -> Button:
	var p := Button.new()
	p.name = "Proxy"
	p.focus_mode = Control.FOCUS_NONE
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := _effective_theme()
	if th != null:
		p.theme = th
	var props := {
		"text": true, "icon": true, "flat": true, "clip_text": true, "alignment": true,
		"vertical_icon_alignment": true, "icon_alignment": true, "expand_icon": true,
		"text_overrun_behavior": true, "autowrap_mode": true, "autowrap_trim_flags": true,
		"text_direction": true, "language": true, "uppercase": true, "keep_pressed_outside": true,
		"structured_text_bidi_override": true, "structured_text_bidi_override_options": true,
	}
	for pr in _b.get_property_list():
		var nm: String = pr.name
		if nm.begins_with("theme_override_") or props.has(nm):
			p.set(nm, _b.get(nm))
	# visual children (ribbon icon, etc.) copied as-is; internal nodes stay out
	for c in _b.get_children():
		if c == _overlay or c is SubViewport or (c is Node and (c as Node).has_meta("elastic_internal")):
			continue
		if c is CanvasItem:
			var d = c.duplicate(0)
			if d != null:
				p.add_child(d)
	return p


func _hide_originals() -> void:
	if _originals_hidden:
		return
	_originals_hidden = true
	_saved_self = _b.self_modulate
	_hidden.clear()
	for c in _b.get_children():
		if c == _overlay or c is SubViewport or (c is Node and (c as Node).has_meta("elastic_internal")):
			continue
		if c is CanvasItem:
			var ci := c as CanvasItem
			_hidden.append([ci, ci.visible])
			ci.visible = false
	# hide only the Button's own drawing (styleboxes + label); children were hidden above
	_b.self_modulate = Color(_saved_self.r, _saved_self.g, _saved_self.b, 0.0)


func _restore_originals() -> void:
	if not _originals_hidden:
		return
	_originals_hidden = false
	if _b != null and is_instance_valid(_b):
		_b.self_modulate = _saved_self
	for item in _hidden:
		var ci = item[0]
		if is_instance_valid(ci):
			ci.visible = item[1]
	_hidden.clear()
