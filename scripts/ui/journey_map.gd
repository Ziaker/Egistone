extends ScrollContainer
## The Journey map (creator's pick 2026-12-12, option A): it scrolls with its own painting, one land for the whole way.
## Ra's region by day, the necropolis at dusk, the Duat at night (assets/ui/nilo/map_journey.webp, painted from the
## approved Nile map by tools/art/duat_gate_paint.py). Each region opens with its plate; the stages are round tablets on
## the sand, joined by a dotted path; the next one pulses in lapis and says its goal; locked ones are dulled. The way
## ends at the gate of the Duat, shut until Anubis's Trial is cleared.

signal stage_chosen(id: String)

const DrawBox = preload("res://scripts/draw_box.gd")
const MOUTH_SHADER := preload("res://scripts/fx/duat_mouth.gdshader")
const W := 720.0
const LENGTH := 2820.0            # height of the painting in the 720-wide layout
## Top of each region's plate.
const PLATES := {"ra": 26.0, "anubis": 1240.0, "duat": 1984.0}
const PLATE_SIZE := Vector2(528, 116)
## Centre of each tablet: always on the sand of the painting, never on the river.
const SPOTS := {
	"ra_1": Vector2(330, 296), "ra_2": Vector2(420, 588), "ra_3": Vector2(112, 762), "ra_trial": Vector2(528, 1100),
	"anubis_1": Vector2(560, 1424), "anubis_2": Vector2(262, 1530), "anubis_3": Vector2(410, 1702), "anubis_trial": Vector2(612, 1860),
	"duat_belly": Vector2(360, 2678),
}
## Where the path bends between two tablets: to the door of Ra's temple, and round the walls of the Duat to its steps.
const BENDS := {
	"ra_3": [Vector2(400, 850), Vector2(590, 960)],
	"ra_trial": [Vector2(560, 1300)],
	"anubis_trial": [Vector2(400, 1996), Vector2(150, 2050), Vector2(40, 2180), Vector2(34, 2560), Vector2(150, 2706)],
}
const TABLET := 108.0
const TABLET_FINALE := 136.0
## The gate, drawn from pylon.webp; the doorway is measured on the picture. The path needs the sand on its left.
const GATE := Rect2(70, 2100, 580, 598)
const DOOR := Rect2(304, 2383, 114, 224)
const DOT := 25.0                 # from one dot of the path to the next

var focus_y := -1.0               # centre of the tablet the map opens on


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


## `progress` = stage id -> stars. `bottom` = height of the gesture bar under the map.
func setup(progress: Dictionary, bottom := 0.0) -> Control:
	var map := Control.new()
	map.custom_minimum_size = Vector2(W, LENGTH + bottom)
	add_child(map)
	var land := TextureRect.new()
	land.texture = Nilo.tex("map_journey.webp")
	land.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	land.size = Vector2(W, LENGTH)
	land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.add_child(land)
	if bottom > 0.0:
		var under := ColorRect.new()
		under.color = Color("0a0819")
		under.position = Vector2(0, LENGTH - 1.0)
		under.size = Vector2(W, bottom + 1.0)
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map.add_child(under)
	var path := DrawBox.new(_draw_path.bind(progress), Vector2(W, LENGTH))
	map.add_child(path)
	_gate(map, Journey.is_open("duat_belly", progress))
	var k := 0
	var next := ""
	for rg in PLATES:
		_plate(map, rg, progress, k)
		k += 1
		for st in Journey.region_stages(rg):
			var is_next: bool = next == "" and Journey.is_open(st.id, progress) and int(progress.get(st.id, 0)) == 0
			if is_next:
				next = st.id
			_tablet(map, st, progress, is_next, k)
			k += 1
	focus_y = (SPOTS["duat_belly" if next == "" else next] as Vector2).y      # everything cleared: the map opens on the finale
	resized.connect(_aim)
	ready.connect(_aim, CONNECT_ONE_SHOT)
	return self


## The next stage sits a little above the middle of the screen.
func _aim() -> void:
	set_deferred("scroll_vertical", int(maxf(0.0, focus_y - size.y * 0.46)))


func _plate(map: Control, rg: String, progress: Dictionary, k: int) -> void:
	var stages: Array = Journey.region_stages(rg)
	var stars := 0
	var any_open := false
	for st in stages:
		stars += int(progress.get(st.id, 0))
		any_open = any_open or Journey.is_open(st.id, progress)
	var gate := StoneUi.panel("sand", Vector2((W - PLATE_SIZE.x) * 0.5, PLATES[rg]), PLATE_SIZE)
	if not any_open:
		gate.modulate = Color(0.70, 0.65, 0.66)
	map.add_child(gate)
	var gl := TextureRect.new()
	gl.texture = StoneUi.tex("glyph_" + glyph(rg))
	gl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gl.position = Vector2(20, 30)
	gl.size = Vector2(56, 56)
	gl.modulate = Data.god(rg).accent if rg != "duat" else Color("5a6fd0")
	gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(gl)
	var gn := StoneUi.engraved(tr("REGION_TITLE_" + rg.to_upper()), 32, "head")
	gn.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gn.position = Vector2(92, 10)
	gn.size = Vector2(416, 52)
	StoneUi.fit(gn, 416)
	gate.add_child(gn)
	var gs := StoneUi.engraved(tr("JOURNEY_STARS") % [stars, stages.size() * 3], 24, "num")
	gs.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gs.position = Vector2(92, 64)
	gs.size = Vector2(416, 38)
	gate.add_child(gs)
	StoneUi.drop(gate, 0.2 + mini(k, 9) * 0.06)


func _tablet(map: Control, st: Dictionary, progress: Dictionary, is_next: bool, k: int) -> void:
	var n := int(progress.get(st.id, 0))
	var g := String(st.god)
	var playable: bool = Journey.is_open(st.id, progress) and (g == "" or Save.is_god_unlocked(g))
	var finale: bool = st.region == "duat"
	var d := TABLET_FINALE if finale else TABLET
	var at: Vector2 = SPOTS[st.id]
	var b := TextureButton.new()
	b.name = "Stage_" + String(st.id)
	b.texture_normal = StoneUi.tex("disc_lapis" if is_next else "disc_sand")
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.position = at - Vector2(d, d) * 0.5
	b.size = Vector2(d, d)
	b.disabled = not playable
	if not playable:
		b.modulate = Color(0.62, 0.58, 0.60)   # locked: clearly dulled
	b.tooltip_text = Journey.goal_text(st)
	b.pressed.connect(func():
		Settings.haptic(12, 0.3)
		stage_chosen.emit(String(st.id)))
	map.add_child(b)
	var s := d / TABLET
	# the Trial and the finale carry the sign of their region, the others their number: always light on the dark tablet
	if int(st.index) == 4 or finale:
		var gl := TextureRect.new()
		gl.texture = StoneUi.tex("glyph_" + glyph(st.region))
		gl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gl.position = Vector2(30, 13) * s
		gl.size = Vector2(48, 44) * s
		gl.modulate = StoneUi.CREAM
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(gl)
	else:
		var nl := StoneUi.engraved("%d" % st.index, 40, "num", true)
		nl.add_theme_font_size_override("font_size", 40)   # a sign cut in the disc: it does not grow with the text size
		nl.position = Vector2(0, 4)
		nl.size = Vector2(d, 50)
		b.add_child(nl)
	var stl := StoneUi.engraved("★".repeat(n) + "☆".repeat(3 - n), int(22 * s), "body", true)
	stl.add_theme_color_override("font_color", StoneUi.GOLD if n > 0 else StoneUi.CREAM)
	stl.add_theme_font_size_override("font_size", int(22 * s))
	stl.position = Vector2(0, 58) * s
	stl.size = Vector2(d, 30 * s)
	b.add_child(stl)
	StoneUi.drop(b, 0.2 + mini(k, 9) * 0.06)
	if is_next:
		_caption(map, st, at + Vector2(0, d * 0.5 + 10.0), k)
		if not Settings.reduce_motion():
			b.pivot_offset = Vector2(d, d) * 0.5
			var pulse := b.create_tween()
			pulse.set_loops()
			pulse.tween_property(b, "scale", Vector2(1.07, 1.07), 0.6).set_trans(Tween.TRANS_SINE)
			pulse.tween_property(b, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)


## What the next stage asks, on a strip of paper under its tablet.
func _caption(map: Control, st: Dictionary, at: Vector2, k: int) -> void:
	var l := StoneUi.engraved(Journey.goal_text(st), 23, "body")
	var f: Font = l.get_theme_font("font")
	var w := minf(W - 32.0, f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x + 52.0)
	var h := maxf(52.0, l.get_theme_font_size("font_size") * 1.9)
	var p := StoneUi.panel("sand", Vector2(clampf(at.x - w * 0.5, 16.0, W - 16.0 - w), at.y), Vector2(w, h))
	p.name = "NextGoal"
	map.add_child(p)
	l.size = Vector2(w, h - 2.0)
	StoneUi.fit(l, w - 36.0)
	p.add_child(l)
	StoneUi.drop(p, 0.32 + mini(k, 9) * 0.06)


# ---------------- path ----------------

## The way as one soft line through the tablets; the regions meet behind their plates and the last steps go round the
## walls of the Duat to its door. `legs` receives, for each stretch of 24 points, the stage it leaves from.
static func route(legs: Array = []) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for id in SPOTS:
		pts.append(SPOTS[id])
		legs.append(id)
		for p in BENDS.get(id, []):
			pts.append(p)
			legs.append(id)
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var p0 := pts[maxi(0, i - 1)]
		var p3 := pts[mini(pts.size() - 1, i + 2)]
		for j in 24:
			out.append(pts[i].cubic_interpolate(pts[i + 1], p0, p3, j / 24.0))
	out.append(pts[pts.size() - 1])
	return out


## Dots at even steps along the way; the part already walked is solid, the rest waits, faint.
static func _draw_path(ci: Control, progress: Dictionary) -> void:
	var ids := []
	var line := route(ids)
	var run := 0.0
	var due := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var seg := a.distance_to(b)
		var walked := int(progress.get(ids[i / 24], 0)) > 0
		while due <= run + seg:
			var p := a.lerp(b, (due - run) / maxf(0.001, seg))
			var fade := 1.0 if walked else 0.62
			ci.draw_circle(p + Vector2(0, 1.5), 7.6, Color(0.24, 0.13, 0.10, 0.85 * fade), true, -1.0, true)
			ci.draw_circle(p, 5.8, Color(1.0, 0.93, 0.78, fade), true, -1.0, true)
			due += DOT
		run += seg


# ---------------- the gate of the Duat ----------------

func _gate(map: Control, is_open: bool) -> void:
	var clip := Control.new()                        # the leaves slide behind the jambs
	clip.position = DOOR.position
	clip.size = DOOR.size
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.add_child(clip)
	var m := ColorRect.new()
	m.size = DOOR.size
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = MOUTH_SHADER
	mat.set_shader_parameter("noise_tex", Nilo.tex("alive/noise.png"))
	mat.set_shader_parameter("size", DOOR.size)
	mat.set_shader_parameter("power", 1.0 if is_open else 0.0)
	mat.set_shader_parameter("speed", 0.25 if Settings.reduce_motion() else 1.0)
	m.material = mat
	clip.add_child(m)
	var dull := Color.WHITE if is_open else Color(0.64, 0.62, 0.74)
	for i in 2:
		var leaf := TextureRect.new()
		leaf.texture = Nilo.tex("duat/door.webp")
		leaf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		leaf.flip_h = i == 1
		leaf.size = Vector2(DOOR.size.x * 0.5, DOOR.size.y)
		var away := DOOR.size.x * (0.36 if is_open else 0.0)
		leaf.position = Vector2(-away if i == 0 else DOOR.size.x * 0.5 + away, 0)
		leaf.modulate = dull
		leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(leaf)
	var t := TextureRect.new()
	t.texture = Nilo.tex("duat/pylon.webp")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.position = GATE.position
	t.size = GATE.size
	t.modulate = dull
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.add_child(t)


static func glyph(rg: String) -> String:
	return {"ra": "sun", "anubis": "ankh", "duat": "eye"}.get(rg, "sun")
