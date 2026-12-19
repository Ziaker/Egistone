class_name Art
extends RefCounted
## Code-drawn placeholder art: god portraits, relic and item icons (to be replaced by reference-based art).

const GOLD := Color("e6b84a")
const CREAM := Color("f6ead0")


static func _pts(c: Vector2, r: float, raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in raw:
		out.append(c + Vector2(p[0], p[1]) * r)
	return out


const RELIC_BADGE_DIR := "res://assets/art/relics/icons/%s.png"
static var _badges := {}


const RELIC_ANIM_DIR := "res://assets/art/relics/anim/%s.png"
const ANIM_FRAMES := 48       # the creator's GIF loop: 48 frames at 50 ms
const ANIM_COLS := 8
const ANIM_FRAME_PX := 112
const ANIM_FRAME_SEC := 0.05
static var _anims := {}
static var _movie_fps := -1.0


## Sprite atlas (8 x 6 frames) of an animated relic badge, or null when the relic has no animation.
static func relic_anim(id: String) -> Texture2D:
	if not _anims.has(id):
		var path := RELIC_ANIM_DIR % id
		_anims[id] = load(path) if ResourceLoader.exists(path) else null
	return _anims[id]


## The Settings switch for animated relic badges (on when Settings is not loaded, as in headless tests).
static func _relic_anim_on() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var st: Node = tree.root.get_node_or_null("Settings") if tree != null else null
	return st == null or bool(st.get_value("relic_anim"))


## Animation clock in seconds: real time, or the recorded frame count when Godot's Movie Maker renders offline
## (real time does not advance per frame there, so the loop would look frozen in a recording).
static func _anim_seconds() -> float:
	if _movie_fps < 0.0:
		_movie_fps = 0.0
		var args := OS.get_cmdline_args()
		if "--write-movie" in args:
			_movie_fps = 30.0
			var i := args.find("--fixed-fps")
			if i >= 0 and i + 1 < args.size():
				_movie_fps = maxf(1.0, float(args[i + 1]))
	if _movie_fps > 0.0:
		return float(Engine.get_frames_drawn()) / _movie_fps
	return float(Time.get_ticks_msec()) / 1000.0


## Round relic badge from assets/art/relics/icons, or null (the code-drawn placeholder is used then:
## sun_lens and heavy_heart are still waiting for their badges).
static func relic_badge(id: String) -> Texture2D:
	if not _badges.has(id):
		var path := RELIC_BADGE_DIR % id
		_badges[id] = load(path) if ResourceLoader.exists(path) else null
	return _badges[id]


## God portrait (profile facing right) inside a circle of radius r.
static func draw_portrait(ci: CanvasItem, c: Vector2, r: float, god_id: String) -> void:
	match god_id:
		"ra":
			ci.draw_circle(c + Vector2(-0.12, -0.42) * r, r * 0.42, Color("d9452f"))
			ci.draw_arc(c + Vector2(-0.12, -0.42) * r, r * 0.42, 0, TAU, 32, GOLD, r * 0.05, true)
			ci.draw_colored_polygon(_pts(c, r, [[-0.42, 0.95], [-0.5, 0.25], [-0.38, -0.2], [-0.05, -0.36],
				[0.3, -0.26], [0.52, -0.05], [0.6, 0.1], [0.6, 0.26], [0.46, 0.2], [0.3, 0.3],
				[0.16, 0.55], [0.22, 0.95]]), Color("8a5a2b"))
			ci.draw_colored_polygon(_pts(c, r, [[0.38, -0.12], [0.58, 0.0], [0.62, 0.16], [0.6, 0.3],
				[0.5, 0.18], [0.38, 0.14]]), Color("3a2a1a"))
			ci.draw_colored_polygon(_pts(c, r, [[-0.1, 0.4], [0.18, 0.5], [0.22, 0.95], [-0.2, 0.95]]), Color("c9a06a"))
			ci.draw_line(c + Vector2(0.16, -0.02) * r, c + Vector2(0.06, 0.34) * r, Color("2a1d10"), r * 0.08, true)
			ci.draw_circle(c + Vector2(0.18, -0.08) * r, r * 0.1, CREAM)
			ci.draw_circle(c + Vector2(0.2, -0.08) * r, r * 0.055, Color("1a1208"))
			ci.draw_colored_polygon(_pts(c, r, [[-0.48, 0.66], [0.24, 0.66], [0.22, 0.82], [-0.46, 0.82]]), GOLD)
		"isis":
			ci.draw_colored_polygon(_pts(c, r, [[0.05, -0.36], [0.28, -0.32], [0.36, -0.16], [0.5, 0.02],
				[0.4, 0.08], [0.44, 0.16], [0.38, 0.2], [0.4, 0.32], [0.2, 0.44], [0.14, 0.95],
				[-0.14, 0.95], [-0.1, 0.4]]), Color("c98e5a"))
			ci.draw_colored_polygon(_pts(c, r, [[-0.56, 0.78], [-0.6, 0.05], [-0.44, -0.34], [-0.1, -0.48],
				[0.24, -0.42], [0.3, -0.28], [0.06, -0.24], [0.0, 0.02], [-0.06, 0.42], [-0.2, 0.78]]), Color("1c2340"))
			ci.draw_line(c + Vector2(0.3, -0.28) * r, c + Vector2(-0.5, -0.2) * r, GOLD, r * 0.07, true)
			ci.draw_colored_polygon(_pts(c, r, [[-0.24, -0.5], [0.06, -0.5], [0.06, -0.66], [-0.04, -0.66],
				[-0.04, -0.9], [-0.24, -0.9]]), GOLD)
			ci.draw_colored_polygon(_pts(c, r, [[0.14, -0.1], [0.3, -0.14], [0.36, -0.08], [0.2, -0.04]]), Color("1a1208"))
			ci.draw_line(c + Vector2(0.14, -0.08) * r, c + Vector2(0.0, -0.06) * r, Color("1a1208"), r * 0.04, true)
			ci.draw_colored_polygon(_pts(c, r, [[-0.3, 0.66], [0.3, 0.66], [0.26, 0.84], [-0.3, 0.84]]), Color("2f5fc8"))
			ci.draw_line(c + Vector2(-0.3, 0.72) * r, c + Vector2(0.28, 0.72) * r, GOLD, r * 0.04, true)
		"anubis":
			ci.draw_colored_polygon(_pts(c, r, [[-0.38, 0.95], [-0.46, 0.3], [-0.4, -0.05], [-0.3, -0.22],
				[-0.24, -0.95], [-0.04, -0.3], [0.14, -0.24], [0.74, -0.06], [0.84, 0.04], [0.72, 0.16],
				[0.22, 0.24], [0.12, 0.5], [0.16, 0.95]]), Color("17120e"))
			ci.draw_line(c + Vector2(-0.22, -0.78) * r, c + Vector2(-0.12, -0.36) * r, GOLD, r * 0.05, true)
			ci.draw_colored_polygon(_pts(c, r, [[0.04, -0.14], [0.22, -0.16], [0.26, -0.1], [0.08, -0.08]]), GOLD)
			ci.draw_colored_polygon(_pts(c, r, [[-0.48, 0.62], [0.2, 0.62], [0.18, 0.84], [-0.46, 0.84]]), GOLD)
			for i in 4:
				var x := -0.42 + i * 0.16
				ci.draw_line(c + Vector2(x, 0.64) * r, c + Vector2(x, 0.82) * r, Color("2f5fc8"), r * 0.05, true)
	## Relic icon (half-width s).
static func draw_relic_icon(ci: CanvasItem, c: Vector2, s: float, id: String) -> void:
	var anim: Texture2D = relic_anim(id) if _relic_anim_on() else null
	if anim != null:
		# animated badge (settings can turn it off): one frame of the atlas, redrawn every frame by the caller's control
		var f := int(_anim_seconds() / ANIM_FRAME_SEC) % ANIM_FRAMES
		var src := Rect2(Vector2(f % ANIM_COLS, f / ANIM_COLS) * ANIM_FRAME_PX, Vector2(ANIM_FRAME_PX, ANIM_FRAME_PX))
		var da := s * 3.1
		ci.draw_texture_rect_region(anim, Rect2(c - Vector2(da, da) * 0.5, Vector2(da, da)), src)
		ci.queue_redraw()
		return
	var badge := relic_badge(id)
	if badge != null:
		# Creator-supplied round badge (the dark disk is part of the art): fills the backing circle the callers draw.
		var d := s * 3.1
		ci.draw_texture_rect(badge, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), false)
		return
	id = RELIC_ALIAS.get(id, id)
	var w := maxf(2.0, s * 0.16)
	match id:
		"feather_of_maat":
			ci.draw_colored_polygon(Ui.ellipse(c, s * 0.32, s * 0.95, 0.35), CREAM)
			ci.draw_line(c + Vector2(-0.3, 0.9) * s, c + Vector2(0.3, -0.9) * s, Color("8a6a3c"), w * 0.6, true)
		"hourglass":
			ci.draw_rect(Rect2(c + Vector2(-0.7, -0.95) * s, Vector2(1.4, 0.18) * s), GOLD)
			ci.draw_rect(Rect2(c + Vector2(-0.7, 0.77) * s, Vector2(1.4, 0.18) * s), GOLD)
			ci.draw_colored_polygon(_pts(c, s, [[-0.5, -0.77], [0.5, -0.77], [0.0, 0.0]]), CREAM)
			ci.draw_colored_polygon(_pts(c, s, [[0.0, 0.0], [0.5, 0.77], [-0.5, 0.77]]), Color("e0b56a"))
		"papyrus_sandals":
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, 0.1) * s, s * 0.42, s * 0.9), Color("c9a06a"))
			ci.draw_arc(c + Vector2(0, -0.2) * s, s * 0.42, PI, TAU, 12, Color("6e4a22"), w, true)
			ci.draw_line(c + Vector2(0, -0.6) * s, c + Vector2(0, -0.2) * s, Color("6e4a22"), w, true)
		"djed_pillar":
			ci.draw_rect(Rect2(c + Vector2(-0.22, -0.4) * s, Vector2(0.44, 1.35) * s), GOLD)
			for i in 4:
				ci.draw_rect(Rect2(c + Vector2(-0.6, -0.95 + i * 0.16) * s, Vector2(1.2, 0.1) * s), GOLD)
		"papyrus_scroll":
			ci.draw_rect(Rect2(c + Vector2(-0.6, -0.7) * s, Vector2(1.2, 1.4) * s), CREAM)
			ci.draw_circle(c + Vector2(-0.6, 0) * s, s * 0.22, Color("d6c39a"))
			ci.draw_circle(c + Vector2(0.6, 0) * s, s * 0.22, Color("d6c39a"))
			for i in 3:
				ci.draw_line(c + Vector2(-0.35, -0.35 + i * 0.3) * s, c + Vector2(0.35, -0.35 + i * 0.3) * s, Color("8a6a3c"), w * 0.5)
		"oil_lamp":
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(-0.1, 0.4) * s, s * 0.6, s * 0.35), Color("b5713a"))
			ci.draw_colored_polygon(_pts(c, s, [[0.3, 0.3], [0.9, 0.15], [0.8, 0.45], [0.35, 0.6]]), Color("b5713a"))
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0.82, -0.15) * s, s * 0.14, s * 0.32), Color("ffb347"))
		"copper_bracelet":
			ci.draw_arc(c, s * 0.7, 0, TAU, 32, Color("c27a4a"), s * 0.32, true)
			ci.draw_circle(c + Vector2(0, -0.7) * s, s * 0.2, Color("2db3ab"))
		"golden_scarab":
			Ui.draw_symbol(ci, c, 2, s, GOLD, Color("8a6a3c"))
		"was_scepter":
			ci.draw_line(c + Vector2(0.05, -0.75) * s, c + Vector2(0.05, 0.85) * s, GOLD, w * 1.2, true)
			ci.draw_line(c + Vector2(0.05, -0.75) * s, c + Vector2(0.55, -0.95) * s, GOLD, w * 1.2, true)
			ci.draw_line(c + Vector2(0.05, 0.85) * s, c + Vector2(-0.25, 0.95) * s, GOLD, w, true)
			ci.draw_line(c + Vector2(0.05, 0.85) * s, c + Vector2(0.35, 0.95) * s, GOLD, w, true)
		"lapis_collar":
			ci.draw_arc(c + Vector2(0, -0.5) * s, s * 0.9, 0.15, PI - 0.15, 20, Color("2f5fc8"), s * 0.32, true)
			ci.draw_arc(c + Vector2(0, -0.5) * s, s * 1.1, 0.2, PI - 0.2, 20, GOLD, s * 0.12, true)
		"heavy_heart":
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, 0.15) * s, s * 0.55, s * 0.7), Color("c0392b"))
			ci.draw_rect(Rect2(c + Vector2(-0.3, -0.85) * s, Vector2(0.6, 0.35) * s), Color("c0392b"))
			ci.draw_arc(c + Vector2(-0.55, -0.1) * s, s * 0.25, PI * 0.5, PI * 1.5, 10, GOLD, w * 0.7, true)
			ci.draw_arc(c + Vector2(0.55, -0.1) * s, s * 0.25, -PI * 0.5, PI * 0.5, 10, GOLD, w * 0.7, true)
		"double_crown":
			ci.draw_colored_polygon(_pts(c, s, [[-0.75, 0.8], [-0.75, -0.2], [-0.35, -0.2], [-0.35, 0.25],
				[0.35, 0.25], [0.45, -0.6], [0.75, -0.6], [0.75, 0.8]]), Color("c0392b"))
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, -0.25) * s, s * 0.3, s * 0.65), CREAM)
		"red_crown_of_set":
			ci.draw_colored_polygon(_pts(c, s, [[-0.8, 0.75], [-0.8, -0.1], [-0.45, 0.3], [-0.1, -0.65],
				[0.25, 0.3], [0.6, -0.1], [0.8, 0.75]]), Color("8e2b22"))
			ci.draw_rect(Rect2(c + Vector2(-0.8, 0.4) * s, Vector2(1.6, 0.35) * s), Color("e0a92e"))
			for k in 5:
				var sx := -0.6 + 0.3 * k
				ci.draw_line(c + Vector2(sx, 0.75) * s, c + Vector2(sx, 0.95) * s, CREAM, w * 0.7, true)


## Sky item icon.
## Placeholder icons until the reference-based item art exists: new items borrow the closest old icon.
const ITEM_ALIAS := {"falcon_feather": "sun_ray", "spear": "sun_ray", "sets_bolt": "sun_ray",
	"scribes_reed": "flaming_disk", "yarn": "flaming_disk", "sistrum": "tyet_knot", "hot_breath": "nile_water",
	"crescent_moon": "nile_water", "flame": "flail", "wedjat_eye": "flail", "talon": "flail", "ibis": "canopic_jar",
	"feline_gaze": "canopic_jar", "whirlwind": "wings_of_isis", "red_sand": "fire_rain"}
const RELIC_ALIAS := {"menat_necklace": "lapis_collar", "lotus_cup": "oil_lamp", "khepresh_crown": "double_crown",
	"ankh_amulet": "djed_pillar", "eye_of_ra_amulet": "golden_scarab", "book_of_the_dead": "papyrus_scroll",
	"coil_of_apep": "red_crown_of_set", "ink_pot": "oil_lamp", "sun_lens": "golden_scarab",
	"clepsydra": "hourglass"}


static func draw_item_icon(ci: CanvasItem, c: Vector2, s: float, id: String) -> void:
	id = ITEM_ALIAS.get(id, id)
	var gold := Color("ffd86a")
	var w := maxf(2.0, s * 0.18)
	match id:
		"sun_ray":
			# Sun disk with a wide descending beam
			ci.draw_colored_polygon(_pts(c, s, [[-0.22, -0.3], [0.22, -0.3], [0.55, 0.95], [-0.55, 0.95]]), Color(1, 0.85, 0.4, 0.85))
			ci.draw_colored_polygon(_pts(c, s, [[-0.08, -0.3], [0.08, -0.3], [0.2, 0.95], [-0.2, 0.95]]), Color(1, 1, 0.85, 0.95))
			for k in 8:
				var a := TAU * k / 8.0
				ci.draw_line(c + Vector2(0, -0.5) * s + Vector2(cos(a), sin(a)) * s * 0.42,
					c + Vector2(0, -0.5) * s + Vector2(cos(a), sin(a)) * s * 0.62, gold, w * 0.6, true)
			ci.draw_circle(c + Vector2(0, -0.5) * s, s * 0.36, Color("ff6a2a"))
		"flaming_disk":
			ci.draw_colored_polygon(_pts(c, s, [[-1.0, 0.0], [-0.55, -0.3], [-0.55, 0.3]]), Color("ff8a2a"))
			ci.draw_colored_polygon(_pts(c, s, [[1.0, 0.0], [0.55, -0.3], [0.55, 0.3]]), Color("ff8a2a"))
			ci.draw_colored_polygon(Ui.ellipse(c, s * 0.62, s * 0.36), Color("ff6a2a"))
			ci.draw_colored_polygon(Ui.ellipse(c, s * 0.36, s * 0.2), gold)
		"fire_rain":
			for p in [Vector2(-0.5, -0.4), Vector2(0.4, -0.55), Vector2(0.0, 0.35)]:
				var q: Vector2 = c + p * s
				ci.draw_colored_polygon(_pts(q, s, [[0.0, -0.45], [0.2, 0.05], [-0.2, 0.05]]), Color("ff8a2a"))
				ci.draw_circle(q + Vector2(0, 0.12) * s, s * 0.22, Color("ff6a2a"))
		"tyet_knot":
			ci.draw_arc(c + Vector2(0, -0.5) * s, s * 0.32, 0, TAU, 20, Color("e0503a"), w, true)
			ci.draw_line(c + Vector2(0, -0.18) * s, c + Vector2(0, 0.95) * s, Color("e0503a"), w * 1.3, true)
			ci.draw_line(c + Vector2(0, -0.1) * s, c + Vector2(-0.6, 0.35) * s, Color("e0503a"), w, true)
			ci.draw_line(c + Vector2(0, -0.1) * s, c + Vector2(0.6, 0.35) * s, Color("e0503a"), w, true)
		"nile_water":
			for i in 3:
				var pts := PackedVector2Array()
				for k in 9:
					var x := -0.9 + k * 0.225
					pts.append(c + Vector2(x, -0.5 + i * 0.5 + sin(x * 6.0) * 0.12) * s)
				ci.draw_polyline(pts, Color("5ac8f0"), w, true)
		"wings_of_isis":
			# Two open wings: feathers fanning out from the centre
			for side in [-1.0, 1.0]:
				for k in 4:
					var ang := deg_to_rad(-25.0 + k * 22.0)
					var dir := Vector2(side * cos(ang), sin(ang))
					var len := 0.95 - k * 0.12
					var mid := c + Vector2(0, -0.1) * s + dir * s * len * 0.5
					ci.draw_colored_polygon(Ui.ellipse(mid, s * len * 0.5, s * 0.13, dir.angle()),
						Color("5ac8f0").lerp(CREAM, k * 0.22))
			ci.draw_circle(c + Vector2(0, -0.1) * s, s * 0.2, gold)
		"flail":
			# Tilted handle and three bead strings hanging from its tip
			var tip := c + Vector2(0.2, -0.75) * s
			ci.draw_line(c + Vector2(-0.55, 0.95) * s, tip, gold, w * 1.3, true)
			for k in 3:
				var dx := 0.12 + k * 0.22
				for j in 4:
					var p := tip + Vector2(dx * (j + 1) * 0.35, 0.3 + j * 0.3) * s
					ci.draw_circle(p, s * 0.11, Color("5a8af0") if j % 2 == 0 else gold)
		"scale_of_maat":
			ci.draw_line(c + Vector2(0, -0.8) * s, c + Vector2(0, 0.9) * s, gold, w, true)
			ci.draw_line(c + Vector2(-0.8, -0.5) * s, c + Vector2(0.8, -0.5) * s, gold, w, true)
			for side in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(side * 0.8, -0.5) * s, c + Vector2(side * 0.8, 0.1) * s, gold, w * 0.5, true)
				ci.draw_arc(c + Vector2(side * 0.8, 0.1) * s, s * 0.3, 0, PI, 10, gold, w, true)
			ci.draw_rect(Rect2(c + Vector2(-0.4, 0.8) * s, Vector2(0.8, 0.15) * s), gold)
		"canopic_jar":
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, 0.3) * s, s * 0.5, s * 0.62), Color("d6c39a"))
			ci.draw_colored_polygon(_pts(c, s, [[-0.35, -0.3], [0.35, -0.3], [0.5, -0.55], [0.15, -0.6],
				[0.05, -0.95], [-0.15, -0.65], [-0.4, -0.55]]), Color("17120e"))
			ci.draw_line(c + Vector2(-0.3, 0.3) * s, c + Vector2(0.3, 0.3) * s, Color("2f5fc8"), w * 0.6, true)
