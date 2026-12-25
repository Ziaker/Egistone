extends Control
## What cheia.gd stands on (2026-12-24): the picture of the stopped game, the words, the clock, the touch. Nothing here is used by the game.

signal chosen(id: String)          # the game acts now: resume restart powers settings quit
signal gone                        # nothing of the pause is left on the screen

const DrawBox := preload("res://scripts/draw_box.gd")
const NOISE := preload("res://assets/ui/nilo/alive/noise.png")
const W := 720.0
const H := 1280.0
const BLEED := 420.0               # drawn beyond the layout: tall phones
const IDS := ["resume", "restart", "powers", "settings", "quit"]
const ACCENT := {"ra": Color("b8331f"), "anubis": Color("6d3350")}

var d := {}                        # title items phase points goal stars rules note god night stack
var shot: Texture2D                # the scene without the HUD
var full: Texture2D                # the screen as it was
var at := Vector2(686, 40)         # where the pause was touched
var cam := Vector4(0, 0, W, H)     # what the pictures show, in the layout: taller than it on tall phones
var still := false                 # reduced motion
var t := 0.0
var pads := {}                     # id -> Rect2
var held := ""
var finger := Vector2(-999, -999)
var heat := {}                     # id -> 0..1 under the finger
var busy := false                  # leaving: no more touches
var gate := 1.0                    # s: the words are not there before it; a touch on "Continue" waits for them, the others do not count
var queued := false
var _mats: Array = []
var _live: Array = []              # {tw, fn, to}: what is still moving
static var _faces := {}


func _init() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP


func start(data: Dictionary, p_shot: Texture2D, p_full: Texture2D, p_at: Vector2) -> void:
	d = data
	shot = p_shot
	full = p_full
	at = p_at
	still = bool(d.get("still", false))
	for id in IDS:
		heat[id] = 0.0
	build()
	enter()
	if still:                          # reduced motion: the screen at rest fades in and out, and stays still
		land()
		go(func(v: float) -> void: modulate.a = v, 0.0, 1.0, 0.0, 0.16, Tween.TRANS_SINE)


func build() -> void:
	pass


func enter() -> void:
	pass


func leave(id: String) -> void:
	chosen.emit(id)
	gone.emit()


func tick(_dt: float) -> void:
	pass


# ---------------- clock ----------------

func _process(dt: float) -> void:
	dt /= maxf(0.05, Engine.time_scale)
	t += dt
	for id in IDS:
		heat[id] = move_toward(heat[id], 1.0 if held == id else 0.0, dt * (9.0 if held == id else 5.0))
	for m in _mats:
		m.set_shader_parameter("t", t if not still else 2.0)
	tick(dt)
	if queued and t >= gate and not busy:
		take("resume")


func go(fn: Callable, from: Variant, to: Variant, delay: float, dur: float, trans := Tween.TRANS_CUBIC, ease_ := Tween.EASE_OUT) -> Tween:
	if still:
		delay *= 0.0
		dur = 0.16
	fn.call(from)
	var tw := create_tween().set_ignore_time_scale(true)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_method(fn, from, to, dur).set_trans(trans).set_ease(ease_)
	_live.append({"tw": tw, "fn": fn, "to": to})
	return tw


func after(sec: float, fn: Callable) -> void:
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(maxf(0.001, sec if not still else minf(sec, 0.16)))
	tw.tween_callback(fn)
	_live.append({"tw": tw, "fn": func(_v) -> void: fn.call(), "to": 0.0})


## Everything that is still moving lands: a choice made before the opening is over starts from the screen at rest.
func land() -> void:
	for i in 4:                        # what lands may start something else
		var now := _live
		_live = []
		for q in now:
			if q.tw.is_valid() and q.tw.is_running():
				q.tw.kill()
				q.fn.call(q.to)


func put(v: Variant, m: ShaderMaterial, k: String) -> void:
	m.set_shader_parameter(k, v)


# ---------------- touch ----------------

func pad_at(p: Vector2) -> String:
	for id in pads:
		if (pads[id] as Rect2).has_point(p):
			return id
	return ""


func _gui_input(ev: InputEvent) -> void:
	if busy:
		return
	if t < gate and not still:
		if ev is InputEventMouseButton and not ev.pressed and pad_at(ev.position) == "resume":
			finger = ev.position
			queued = true
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		finger = ev.position
		if ev.pressed:
			held = pad_at(ev.position)
			touched(ev.position)
		else:
			var h := held
			held = ""
			lifted(ev.position)
			if h != "" and pad_at(ev.position) == h and d.items[IDS.find(h)][2]:
				take(h)
	elif ev is InputEventMouseMotion:
		if ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			dragged(finger, ev.position)
			finger = ev.position
			if held != "" and pad_at(ev.position) != held:
				held = ""


func touched(_p: Vector2) -> void:
	pass


func dragged(_from: Vector2, _to: Vector2) -> void:
	pass


func lifted(_p: Vector2) -> void:
	pass


func take(id: String) -> void:
	busy = true
	land()
	if still and id == "resume":
		go(func(v: float) -> void: modulate.a = v, 1.0, 0.0, 0.0, 0.16, Tween.TRANS_SINE)
		after(0.16, func():
			chosen.emit(id)
			gone.emit()
			visible = false)
		return
	leave(id)


# ---------------- pieces ----------------

func mat(shader: Shader, p := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("size", Vector2(W, H + BLEED * 2.0))
	m.set_shader_parameter("origin", Vector2(0, BLEED))
	m.set_shader_parameter("cam", cam)
	for k in p:
		m.set_shader_parameter(k, p[k])
	_mats.append(m)
	return m


## A quad over the whole screen, tall phones included.
func veil(m: ShaderMaterial, parent: Node = null) -> ColorRect:
	var c := ColorRect.new()
	c.position = Vector2(0, -BLEED)
	c.size = Vector2(W, H + BLEED * 2.0)
	c.material = m
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else self).add_child(c)
	return c


## A picture painted once by `draw(ci)`: the words of the screen, for the shaders. `k`: texels per px.
func page(draw: Callable, sz := Vector2(W, H), k := 2.0, live := false) -> ViewportTexture:
	var vp := SubViewport.new()
	vp.size = Vector2i(sz * k)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.msaa_2d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_ONCE
	var box := DrawBox.new(draw, sz)
	box.scale = Vector2(k, k)
	vp.add_child(box)
	add_child(vp)
	return vp.get_texture()


## head (Cormorant), num (Barlow Condensed), body (Lato), with lining figures and letter spacing.
static func face(kind: String, spacing := 0) -> Font:
	var key := "%s%d" % [kind, spacing]
	if not _faces.has(key):
		var f := FontVariation.new()
		f.base_font = Ui.font(kind)
		f.spacing_glyph = spacing
		f.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
		_faces[key] = f
	return _faces[key]


static func wide(s: String, f: Font, px: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## One line of text whose middle (al 0), left (-1) or right end (1) is at `p`; `p.y` is the baseline. It shrinks to fit `room`.
static func say(ci: CanvasItem, s: String, f: Font, px: int, p: Vector2, col := Color.WHITE, al := 0, room := 9999.0, bold := 0) -> int:
	while px > 12 and wide(s, f, px) > room:
		px -= 1
	var w := wide(s, f, px)
	if bold > 0:
		ci.draw_string_outline(f, p - Vector2(w * (0.5 + 0.5 * al), 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, bold, col)
	ci.draw_string(f, p - Vector2(w * (0.5 + 0.5 * al), 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	return px


static func lines(s: String, f: Font, px: int, room: float) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for w in s.split(" "):
		var nxt := w if cur == "" else cur + " " + w
		if cur != "" and wide(nxt, f, px) > room:
			out.append(cur)
			cur = w
		else:
			cur = nxt
	out.append(cur)
	return out


## The struck star of the results; dull when time has already taken it.
static func draw_star(ci: CanvasItem, c: Vector2, r: float, on: bool, dark := Color("3a1c18")) -> void:
	var rim := PackedVector2Array()
	for i in 10:
		var a := TAU * float(i) / 10.0 - PI * 0.5
		rim.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.52))
	for i in 10:
		var p := rim[i]
		var q := rim[(i + 1) % 10]
		var lit := clampf(((p + q) * 0.5 - c).normalized().dot(Vector2(-0.55, -0.835)) * 0.5 + (0.75 if i % 2 == 1 else 0.3), 0.0, 1.0)
		ci.draw_colored_polygon(PackedVector2Array([c, p, q]), Color("cc7a22").lerp(Color("ffd36b"), lit) if on else Color("8d7f78").lerp(Color("b7aaa0"), lit))
	rim.append(rim[0])
	rim.append(rim[1])
	ci.draw_polyline(rim, dark, maxf(1.6, r * 0.11), true)
	if on:
		ci.draw_circle(c, r * 0.25, dark, true, -1.0, true)
		ci.draw_circle(c, r * 0.18, Color("d8452a"), true, -1.0, true)
