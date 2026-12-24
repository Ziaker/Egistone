extends Node
## Puts one of the three "tall tower" options in the real game, without touching its code: it reads how high the tower stands and gives the
## option two layers to draw on, one behind the stones (over the painted Nile) and one over the pillars (under the cards of the HUD).
## The time left at the brim is never read here: no option can tell it.

const NAMES := {"": "sem aviso", "apep": "1 Apep", "olhos": "2 Os olhos", "simum": "3 Simum"}
const KEYS := {KEY_0: "", KEY_1: "apep", KEY_2: "olhos", KEY_3: "simum"}

var opt := "apep"
var game
var back: CanvasLayer
var front: CanvasLayer
var fx: Node
var bare := true                   # without today's red wash and red rim (they fight with the three options)
var _opt_on := "?"


## What an option knows about the run.
class State:
	var step := 0                  # 0 calm, 1 the tower reached the third row, 2 the second, 3 the brim
	var brim := 270.0              # y of the brim on the screen
	var tops: Array[float] = []    # y of the highest stone of each column
	var peak := 0                  # column of the highest stone
	var night := 0.0
	var still := false             # reduced motion
	var ambient := true            # "ambient effects" of the graphics options
	var flash := 1.0               # flashes: 1 normal, 0.45 reduced, 0 off
	var frozen := false
	var lost := false
	var vis := Vector2(720, 1280)
	var focus := Vector2(360, 300) # the highest stone


var state := State.new()


func _ready() -> void:
	process_priority = 100
	process_mode = PROCESS_MODE_ALWAYS


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and KEYS.has(ev.keycode):
		opt = KEYS[ev.keycode]
		get_window().title = "Pilha alta: " + NAMES[opt]


func _process(dt: float) -> void:
	var main = get_tree().current_scene
	var g = main.current if main != null and "current" in main and is_instance_valid(main.current) else null
	g = g if g != null and "tower_alarm" in g and g.tower_alarm != null and g.hud != null else null
	if g != game or opt != _opt_on:
		_clean()
		game = g
		_opt_on = opt
		if game != null and opt != "":
			_mount()
	if game == null:
		return
	if bare:
		game.vignette.visible = false
		game.tower_alarm.visible = false
	if fx == null:
		return
	_read()
	front.offset = Vector2(-(game.cam.position.x - 3.0), game.cam.position.y - game.EYE_Y) * game.PX
	front.visible = game.hud.visible
	fx.tick(0.0 if state.frozen else dt, state)


func _mount() -> void:
	back = CanvasLayer.new()
	back.layer = -6
	game.add_child(back)
	front = CanvasLayer.new()
	front.layer = 3
	game.add_child(front)
	fx = load("res://prototypes/pilha-alta/%s.gd" % opt).new()
	fx.name = "PilhaAlta"
	game.add_child(fx)
	fx.setup(back, front, game)


func _clean() -> void:
	for n in [fx, back, front]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	fx = null
	back = null
	front = null


func _read() -> void:
	var s := state
	var b = game.board
	s.brim = b.position.y
	s.vis = get_viewport().get_visible_rect().size
	s.night = smoothstep(0.15, 1.0, game.hour)
	s.still = Settings.reduce_motion()
	s.ambient = Settings.gfx("gfx_ambient")
	s.flash = {"normal": 1.0, "reduced": 0.45}.get(Settings.flash_mode(), 0.0)
	s.frozen = game.paused or game.choosing_upgrade
	s.lost = game.game_over or b.over
	s.tops.clear()
	var best := 1e9
	for c in 6:
		var y: float = s.brim + 960.0
		for r in b.ROWS:
			var k = b.grid[r][c]
			if k != null and not b._arriving(r, c):
				y = s.brim + r * 80.0 - b.rise_offset
				break
		s.tops.append(y)
		if y < best - 0.5:
			best = y
			s.peak = c
	s.focus = Vector2(160.0 + 80.0 * s.peak, best + 30.0)
	var w: float = game.tower_alarm.target
	s.step = 3 if w > 0.9 else (2 if w > 0.5 else (1 if w > 0.1 else 0))


## A picture of the option, straight from the disk: these files are not imported.
static func art(file: String) -> ImageTexture:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://prototypes/pilha-alta/art/" + file))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
