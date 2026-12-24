class_name Art
extends RefCounted
## Relic badges (animated atlas or creator-supplied PNG) and the code-drawn placeholder for relics still missing art.

const Cli = preload("res://scripts/util/cli.gd")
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
		var args := Cli.args()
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


const RELIC_ALIAS := {"menat_necklace": "lapis_collar", "lotus_cup": "oil_lamp", "khepresh_crown": "double_crown",
	"ankh_amulet": "djed_pillar", "book_of_the_dead": "papyrus_scroll", "ink_pot": "oil_lamp",
	"sun_lens": "golden_scarab", "clepsydra": "hourglass"}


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
		"restless_sands":   # the sign of the desert, three hills (Gardiner N25), with the wind over them
			ci.draw_colored_polygon(_pts(c, s, [[-1.0, 0.7], [-0.86, 0.12], [-0.62, 0.0], [-0.42, 0.34], [-0.2, -0.12], [0.0, -0.22],
				[0.2, -0.12], [0.42, 0.34], [0.62, 0.0], [0.86, 0.12], [1.0, 0.7]]), Color("e0b56a"))
			for k in 2:
				ci.draw_polyline(_pts(c, s, [[-0.7, -0.5 - 0.3 * k], [-0.35, -0.64 - 0.3 * k], [0.05, -0.48 - 0.3 * k], [0.4, -0.62 - 0.3 * k], [0.7, -0.5 - 0.3 * k]]),
					CREAM, w * 0.8, true)
		"still_water":   # the sign of water, three ripples (Gardiner N35A)
			for k in 3:
				var ripple := []
				for q in 9:
					ripple.append([-0.88 + 0.22 * q, -0.55 + 0.55 * k + (0.11 if q % 2 == 0 else -0.11)])
				ci.draw_polyline(_pts(c, s, ripple), Color("6cc4dc"), w * 1.1, true)
		"echo_sistrum":   # a hooped sistrum (Gardiner Y8)
			ci.draw_arc(c + Vector2(0, -0.3) * s, s * 0.5, PI * 0.82, PI * 2.18, 24, GOLD, w * 1.1, true)
			ci.draw_polyline(_pts(c, s, [[-0.42, -0.02], [-0.16, 0.24], [0.16, 0.24], [0.42, -0.02]]), GOLD, w * 1.1, true)
			ci.draw_line(c + Vector2(0, 0.24) * s, c + Vector2(0, 0.98) * s, GOLD, w * 1.8, true)
			for k in 3:
				ci.draw_line(c + Vector2(-0.72, -0.52 + 0.22 * k) * s, c + Vector2(0.72, -0.52 + 0.22 * k) * s, CREAM, w * 0.6, true)
		"shen_ring":   # a loop of rope tied on a bar (Gardiner V9)
			ci.draw_arc(c + Vector2(0, -0.14) * s, s * 0.62, 0, TAU, 36, GOLD, w * 1.7, true)
			for k in 12:   # the lay of the rope
				var d := Vector2.from_angle(TAU * k / 12.0)
				var o := c + Vector2(0, -0.14) * s
				ci.draw_line(o + d.rotated(-0.09) * s * 0.52, o + d.rotated(0.09) * s * 0.72, Color("8a6a3c"), w * 0.5, true)
			ci.draw_line(c + Vector2(-0.72, 0.66) * s, c + Vector2(0.72, 0.66) * s, GOLD, w * 1.7, true)
			for k in 2:
				var kx := -0.2 + 0.4 * k
				ci.draw_line(c + Vector2(kx, 0.48) * s, c + Vector2(kx, 0.84) * s, Color("2db3ab"), w * 0.9, true)
		"masons_chisel":   # a chisel (Gardiner U23)
			ci.draw_colored_polygon(_pts(c, s, [[-0.2, 0.0], [0.2, 0.0], [0.3, 0.95], [-0.3, 0.95]]), Color("d08a52"))
			ci.draw_colored_polygon(_pts(c, s, [[-0.28, -0.95], [0.28, -0.95], [0.2, 0.0], [-0.2, 0.0]]), Color("8a5a30"))
			ci.draw_line(c + Vector2(-0.26, 0.0) * s, c + Vector2(0.26, 0.0) * s, GOLD, w, true)
