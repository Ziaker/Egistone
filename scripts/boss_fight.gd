class_name BossFight
extends Node
## Boss fight (GDD §8.4, creator 2026-12-21): another god curses the board every CURSE_EVERY s while the player scores the
## points of the fight. This node owns the curse clock, the boss's portrait on the HUD and its reactions; the curses
## themselves are board rules (scripts/board.gd), their look is scripts/fx/boss_fx.gd (Anubis) and scripts/fx/ra_curses.gd (Ra) and
## the end is scripts/ui/boss_defeat.gd. Created by game_3d (Journey Trials, and every ENDLESS_EVERY phases in Endless).

const BossFx = preload("res://scripts/fx/boss_fx.gd")
const BlueComets = preload("res://scripts/fx/blue_comets.gd")
const RaCurses = preload("res://scripts/fx/ra_curses.gd")
const BossDefeat = preload("res://scripts/ui/boss_defeat.gd")

const CURSE_EVERY := 8.0
## Draw weights of Sobek's curses: riptide comes twice as often as each of the others (4 in 10).
const CURSE_WEIGHTS := {"riptide": 4}
const CAST_ICON := 1.5           # s the boss stays on the magic icon
const LAST_STAND := 0.9          # share of the points from which the boss is in danger and shakes
const SCARE_SEQUENCE := 4        # "more than 3" consecutive matches put the boss in danger
const SCARE_TIME := 2.0          # s, the same as the player's advantage icon
const ENDLESS_EVERY := 10        # a boss on phases 10, 20, 30...
## Gods that may enter the random Endless draw; Horus waits there until his combat VFX are built.
const LIVE_BOSSES := ["anubis", "ra", "set", "sobek"]
const SCORCH_COUNT := 2
const BLUE_COUNT := 2
const BLUE := Color("2f66e0")

# feel (seconds, px): anticipation -> cast -> comet -> impact
const CHARGE := 0.6
const RELEASE := 0.30
const FLIGHT := 0.40
const MALLET_WINDUP := 1.05      # s of flight and wind-up of Set's mallet: the first rise waits for the blow
const ENTER := 0.95
const ENTER_HIT := 0.62
# HUD of the fight (creator, 2026-12-22): both portraits lower than in a normal run and apart from each other, but no wider
# than the space between the score and goal cards, so that no icon covers them (centres at x 258 and 428, y 174)
const SMALL := 0.84
const PLAYER_OFF := Vector2(-102, 30)
const BOSS_POS := Vector2(352, 64)
const TIMER_AT := Vector2(506, 146)      # on the top outer corner of the boss's portrait, under the goal card (creator, 2026-12-25)
const VICTORY_NUDGE := Vector2(-24, 0)   # the head thrown back of the victory icon carries the ears towards the goal card
const CARD_NUDGE := Vector2(6, -6)       # the goal card gives way to the boss's ears
const GAIN_AT := Vector2(290, 78)        # the "+points" rise beside the player's portrait, over the gap between the two
const SCORE_BUMP := 0.34                 # the score card jumps this much of its normal jump: a whole one hits the sun of Ra's portrait
const URGENT := 3.0                      # s: gold digits and a shaking stamp, the warning of the threat cards

var game
var id := ""
var from_score := 0
var target := 1
var win_time := 0.0
var fx                           # scripts/fx/boss_fx.gd
var ra                           # scripts/fx/ra_curses.gd, when the boss is Ra
var player_off := Vector2.ZERO
var player_scale := 1.0

var enter_t := 0.0
var cast_left := 0.0
var release_t := -1.0
var casting := ""
var scared_left := 0.0
var defeated := false
var waiting := false             # the opening cutscene is on: the portrait enters when it says so (creator, 2026-12-28)
var slot: Control
var veil: ColorRect
var timer: Control
var _tex := {}                   # icon -> {tex, shadow, halos}
var _icon := ""
var _pop := 0.0
var _flash := 0.0
var _knock := 0.0                # px, spring pushed by the player's hits
var _knock_v := 0.0
var _veil := 0.0
var _hit_done := false
var _timer_pop := 0.0            # 1 -> 0 when the timer arrives, and when it starts over with a curse
var voice: AudioStreamPlayer     # its own player: the voice of the player's god never cuts it off
var _voices: Array = []
var comets: Control              # scripts/fx/blue_comets.gd, while they fly and burst
var _gain_at := 0                # place of the "+points" label among the cards, before the fight


static func can_fight(god: String) -> bool:
	return Journey.CURSES.has(god)


## Gods that can fight `god` in Endless: every god with curses, never the player's own. Works for a player god
## outside the Journey (e.g. "set": Ra and Anubis); the Journey's fixed rivals stay in Journey.BOSSES.
static func rivals(god: String) -> Array:
	var out := []
	for id in LIVE_BOSSES:
		if id != god and can_fight(id):
			out.append(id)
	return out


## A random rival of `god` by `dice` ("" when none can fight).
static func draw_rival(god: String, dice: RandomNumberGenerator) -> String:
	var pool := rivals(god)
	if pool.is_empty():
		return ""
	return pool[dice.randi_range(0, pool.size() - 1)]


func setup(p_game, p_id: String, p_from: int, p_target: int) -> void:
	game = p_game
	id = p_id
	from_score = p_from
	target = p_target
	fx = BossFx.new()
	game.world.add_child(fx)
	fx.setup(game)
	if id == "ra":
		ra = RaCurses.new()
		game.world.add_child(ra)
		ra.setup(game, self)
	_load_icons()
	_build_hud()
	_voices = game.voices_of(id)
	voice = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("SFX") >= 0:
		voice.bus = "SFX"
	add_child(voice)
	game.board.scorch_done.connect(_on_scorch_done)
	game.board.bind_refused.connect(_on_bind_refused)
	game.board.bind_ended.connect(_on_bind_ended)
	game.board.doom_triggered.connect(_on_doom_triggered)
	game.board.doom_dropped.connect(_on_doom_dropped)


func progress() -> float:
	return clampf(float(game.score - from_score) / float(maxi(1, target)), 0.0, 1.0)


# =====================================================================================================
# Rules (called by game_3d only while the run is live)
# =====================================================================================================

## Advances the fight; true once the points were made and the board came to rest.
func update(delta: float) -> bool:
	if enter_t < ENTER:
		return false
	if game.score - from_score >= target:
		if game.board.chain > 1 or game.board.any_clearing():
			return false
		win_time = game.run_time
		return true
	cast_left = maxf(0.0, cast_left - delta)
	if game.seq_level >= SCARE_SEQUENCE:
		scared_left = SCARE_TIME
	else:
		scared_left = maxf(0.0, scared_left - delta)
	if release_t >= 0.0:
		release_t -= delta
		if release_t < 0.0:
			_release()
	game.boss_curse_t -= delta
	if game.boss_curse_t <= 0.0:
		game.boss_curse_t = CURSE_EVERY
		var nc := next_curse()
		if nc != "":
			cast(nc)
	return false


## A random curse, never the one cast before it, nor one with nothing to act on. The dice never look at the player: in the daily
## event the n-th curse is the same for everyone. When it has nothing to act on, another takes only its turn, and it is neither
## the one before nor the one that comes after.
func next_curse() -> String:
	var dice: RandomNumberGenerator = game.rng_curses
	var curse := _drawn(dice, game.boss_last_drawn)
	game.boss_last_drawn = curse
	if _castable(curse):
		return curse
	if id == "sobek":
		var cand: Array = (Journey.CURSES[id] as Array).filter(func(c): return c != curse and _castable(c))
		if cand.is_empty():
			return ""
		var pick: String = String(cand[0])
		var best: int = int(CURSE_WEIGHTS.get(pick, 1))
		for c in cand:
			var w: int = int(CURSE_WEIGHTS.get(String(c), 1))
			if w > best:
				best = w
				pick = String(c)
		return pick
	var ahead := RandomNumberGenerator.new()
	ahead.seed = dice.seed
	ahead.state = dice.state
	var after := _drawn(ahead, curse)
	var others: Array = (Journey.CURSES[id] as Array).filter(func(c): return c != curse and _castable(c))
	if others.is_empty():
		return ""
	var free := others.filter(func(c): return c != after)
	return (free if not free.is_empty() else others)[0]


func _drawn(dice: RandomNumberGenerator, last: String) -> String:
	var pool: Array = []
	for c in (Journey.CURSES[id] as Array):
		if c == last:
			continue
		var w: int = maxi(1, int(CURSE_WEIGHTS.get(c, 1)))
		for i in w:
			pool.append(c)
	return pool[dice.randi_range(0, pool.size() - 1)]


func _castable(curse: String) -> bool:
	if curse == game.boss_last_curse:
		return false
	if ra != null:
		return ra.can_cast(curse)
	if id == "set":
		return game.board.can_cast_set(curse)
	if id == "horus":
		return game.board.can_cast_horus(curse)
	if id == "sobek":
		return game.board.sobek.can_cast(curse)
	return true


## The boss changes to the magic icon, winds up, and RELEASE s later the curse leaves its hands.
func cast(curse: String) -> void:
	game.boss_last_curse = curse
	casting = curse
	cast_left = CAST_ICON
	release_t = RELEASE
	_veil = 1.0
	_timer_pop = 1.0
	_call_out()
	if id != "horus" and id != "sobek":
		game._sfx("divine_light" if ra != null else ("anubis_linen_cast" if curse == "bind" else "anubis_duat_cast"), 1.0, -3.0)
	game._shake(0.14)
	Settings.haptic(18, 0.35)


## The boss casts with the voice its god has on a sequence of 4 (creator, 2026-12-22), any of its variants.
func _call_out() -> void:
	if _voices.is_empty():
		return
	voice.stream = _voices.pick_random()
	voice.volume_db = game.GOD_VOICE_DB + game.SoundMix.db(game.SoundMix.voice_channel(id))
	voice.play()


func _release() -> void:
	if ra != null:
		game._shake(0.12)
		ra.release(casting)
		return
	if id == "set":
		game._shake(0.12)
		_release_set()
		return
	if id == "horus":
		game._shake(0.12)
		_release_horus()
		return
	if id == "sobek":
		game._shake(0.12)
		_release_sobek()
		return
	var b = game.board
	var from: Vector3 = game._coin_fx_world(_portrait_px() + Vector2(0, 24))
	game._shake(0.12)
	match casting:
		"scorch":
			var cells: Array = b.pick_scorch(SCORCH_COUNT)
			for i in cells.size():
				var cell: Vector2i = cells[i]
				var block = b.grid[cell.y][cell.x]
				fx.shoot(from, block, FLIGHT, "blue", 1.0, _land_scorch.bind(block), 0.09 * i)
		"bind":
			var row: int = b.pick_bind_row()
			if row >= 0:
				var anchor = null
				for c in Board.COLS:
					if b.grid[row][c] != null:
						anchor = b.grid[row][c]
				var y: float = game._cell_xy(Vector2i(0, row)).y
				for i in 2:
					fx.shoot(from, Vector3(6.1, y + (0.28 if i == 0 else -0.28), 0.7), FLIGHT, "linen", 1.0,
						_land_bind.bind(anchor) if i == 1 else func() -> void: pass, 0.05 * i)
		"doom":
			for i in 5:
				fx.shoot(from, Vector3(0.6 + 1.2 * i, 0.1, 0.7), FLIGHT + 0.05 * i, "red", 0.9,
					_land_doom if i == 4 else func() -> void: pass)
		"blue":
			_throw_comets()


func _cell_of(block) -> Vector2i:
	for r in Board.ROWS:
		for c in Board.COLS:
			if game.board.grid[r][c] != null and is_same(game.board.grid[r][c], block):
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _land_scorch(block) -> void:
	var cell := _cell_of(block)
	if not game.board.scorch(cell):
		# the player cleared the block while the comet flew: it lands on another one
		var again: Array = game.board.pick_scorch(1)
		if again.is_empty():
			return
		cell = again[0]
		game.board.scorch(cell)
	var at: Vector3 = fx.block_pos(game.board.grid[cell.y][cell.x])
	fx.ring(at, fx.BLUE_GRAD, 2.4)
	fx.sparks(at, Color(0.25, 0.58, 1.0), 16, 1.0)
	_hurt_player(0.26)
	game._sfx("shatter", 1.35, -8.0)


func _land_bind(anchor) -> void:
	var row := _cell_of(anchor).y
	if row < 0:
		row = game.board.pick_bind_row()
	if game.board.bind_row(row).is_empty():
		return
	game._sfx("anubis_mummy_wrap", 1.0, -2.0)
	_hurt_player(0.20)


func _land_doom() -> void:
	game.board.doom_armed = true
	for c in Board.COLS:
		fx.sparks(Vector3(0.5 + c, 0.1, 0.5), Color(1.0, 0.24, 0.12), 5, 0.8)
	game._sfx("heart", 0.8, 0.0)
	_hurt_player(0.20)


## Two comets over the HUD, each to the column where its mummy will fall (creator, 2026-12-22: behind the portraits they
## could hardly be seen).
func _throw_comets() -> void:
	var cols: Array = game.board.pick_mummy_cols(BLUE_COUNT)
	if cols.is_empty():
		return
	var to_hud: Transform2D = game.callouts.get_global_transform_with_canvas().affine_inverse()
	var well: Transform2D = to_hud * game.board.get_global_transform_with_canvas()
	comets = BlueComets.new()
	comets.land = _land_blue.bind(cols)
	game.hud.add_child(comets)
	game.hud.move_child(comets, game.aim_overlay.get_index())   # over the cards, under the aims, the notices and the panels
	game._sfx("anubis_comet_throw")
	comets.setup(game, to_hud * (_portrait_px() + Vector2(0, 50)),
		cols.map(func(c: int) -> Vector2: return well * Vector2(Board.CELL * (c + 0.5), Board.MUMMY_BURST_Y)))


func _land_blue(cols: Array) -> void:
	if game.board.drop_mummies(BLUE_COUNT, true, cols) <= 0:
		return
	# the banner opens with the bursts (creator, 2026-12-22), behind them: it would hide half of their fire
	game._banner(tr("BANNER_BLUE_MUMMY_ATTACK"), "mummyblue")
	game.callouts.move_child(game.callouts.get_child(-1), 0)
	comets.reparent(game.callouts, false)
	game.callouts.move_child(comets, 1)
	game._sfx("shatter", 0.62, -2.0)
	_hurt_player(0.34)


func _hurt_player(shake: float) -> void:
	game._shake(shake)
	game._hitstop(0.05)
	Settings.haptic(26, 0.5)
	game._portrait_trigger_emotion("danger", 2.0)


func _on_scorch_done(cell: Vector2i) -> void:
	fx.forged(cell)
	game._shake(0.24)
	game._hitstop(0.04)
	game._sfx("slam", 1.25, -4.0, 0.05)
	Settings.haptic(24, 0.5)


func _on_bind_refused(cell: Vector2i) -> void:
	fx.tug_row(cell)
	game._sfx("anubis_linen_tick", 0.8, -4.0, 0.08)
	Settings.haptic(10, 0.25)


func _on_bind_ended(_cells: Array) -> void:
	game._sfx("anubis_linen_end", 1.0, -5.0)


func _on_doom_triggered(count: int, center: Vector2) -> void:
	var at: Vector3 = game._coin_fx_world(game.BOARD_POS + center + Vector2(0, game.layout_y))
	fx.ring(at, fx.RED_GRAD, 3.4, 0.4)
	for i in count:
		fx.shoot(at, Vector3(randf_range(0.4, 5.6), 1.0, 0.7), 0.42 + 0.03 * i, "red", 1.0, func() -> void: pass)
	game._sfx("anubis_duat_detonate", 0.9, -4.0)


func _on_doom_dropped(count: int) -> void:
	game._banner(tr("BANNER_RED_MUMMY_ATTACK"), "mummy")
	game._sfx("shatter", 0.62, -2.0)
	_hurt_player(0.24 + 0.03 * count)


## Curses of Set leave his hands straight into the board: the rules are in scripts/board.gd, the look listens to its
## signals and reads the block fields (`weak`, `war_drum`, `signal_t`, `order_lit`, `order_bonus`).
func _release_set() -> void:
	var b = game.board
	match casting:
		"drumbeat":
			b.cast_drumbeat()
		"signal":
			b.cast_signal()
		"mallet":
			if b.cast_mallet():
				b.mallet_t = MALLET_WINDUP   # board.gd counts this same clock between the two rises
		"order":
			b.cast_order()


## Curses of Horus leave his hands straight into the board (scripts/board.gd); his look comes later.
func _release_horus() -> void:
	var b = game.board
	match casting:
		"cross_bar":
			b.cast_cross_bar()
		"string_yank":
			b.cast_string_yank()
		"set_doll":
			b.cast_set_doll()
		"snare_string":
			b.cast_snare_string()


## Curses of Sobek leave his hands straight into the board (scripts/spells/sobek_rules.gd); his look is scripts/fx/sobek_fx.gd.
func _release_sobek() -> void:
	game.board.sobek.cast(casting)


## Every score of the player flies to the boss's portrait and knocks it back, harder with more points.
func on_player_hit(pts: int, at: Vector2) -> void:
	if defeated or enter_t < ENTER:
		return
	var power := clampf(0.35 + log(maxf(1.0, float(pts) / 30.0)) * 0.22, 0.35, 1.5)
	var from: Vector3 = game._coin_fx_world(at + Vector2(0, game.layout_y))
	fx.shoot(from, game._coin_fx_world(_portrait_px()), 0.36, "hit", 0.7 + 0.5 * power, _land_hit.bind(power))


func _land_hit(power: float) -> void:
	_knock_v += 330.0 * power
	_flash = minf(1.0, 0.45 + 0.4 * power)
	game._shake(0.05 * power)


## The points were made: the run waits while the defeat scene plays, then `done` gives the victory.
func defeat(done: Callable) -> void:
	defeated = true
	game.choosing_upgrade = true   # no input, no pause, no save while the scene plays
	game.board.running = false
	game._end_sequence()
	game._drop_aim()
	fx.clear()
	if ra != null:
		ra.clear()
	_drop_comets()
	clear_curses()
	for ch in game.callouts.get_children():   # a banner still open would be read behind the scene; it frees itself
		ch.create_tween().set_ignore_time_scale(true).tween_property(ch, "modulate:a", 0.0, 0.12)
	slot.visible = false
	var scene = BossDefeat.new()
	scene.finished.connect(func() -> void:
		game.choosing_upgrade = false
		done.call(), CONNECT_ONE_SHOT)
	scene.play(game, id, _tex, _portrait_px())


func _drop_comets() -> void:
	if is_instance_valid(comets):
		comets.queue_free()


func clear_curses() -> void:
	game.board.doom_armed = false
	game.board.doom_left = 0
	for row in game.board.grid:
		for b in row:
			if b != null:
				b.bound = 0.0
				b.scorch = 0.0
				b.lit = false
				b.war_drum = 0
				b.war_drum_t = 0.0
				b.signal_t = 0.0
				b.order_lit = 0
				b.cross_bar = 0
				b.yank = 0
				b.snare = 0
				b.doll = 0
				b.doll_t = 0.0
				b.doll_taps = 0
	for k in game.RunState.BOARD_RA:
		game.board.set(k, game.RunState.BOARD_RA[k])
	game.board.clear_set_state()
	game.board.clear_horus_curses()
	game.board.sobek.clear_curses()


## Endless: the run goes on without the boss.
func leave() -> void:
	_drop_comets()
	game.hudb_phase.position -= CARD_NUDGE
	game.gain_lbl.position.x = 150.0
	game.gain_y = game.GAIN_Y
	game.hud_top.move_child(game.gain_lbl, _gain_at)
	if ra != null:
		ra.clear()
		ra.queue_free()
	for n in [slot, veil, timer, fx]:
		n.queue_free()
	queue_free()


# =====================================================================================================
# HUD: the boss's portrait
# =====================================================================================================

func _load_icons() -> void:
	var base := "res://assets/ui/hud_b/portrait_%s" % id
	_tex[""] = _icon_set(base + ".png")
	var reactions: Dictionary = game.PORTRAIT_REACTIONS.get(id, {})
	for e in ["danger", "advantage", "victory", "defeat", "spell"]:
		if reactions.has(e):
			_tex[e] = _icon_set(String(reactions[e]))
		else:
			_tex[e] = _tex[""]


func _tex_load(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _icon_set(path: String) -> Dictionary:
	var base := path.get_basename()
	var tex := _tex_load(path)
	if tex == null:   # a boss without art yet falls back to Ra's portrait, never crashes
		base = "res://assets/ui/hud_b/portrait_ra"
		tex = _tex_load(base + ".png")
	var out := {"tex": tex, "shadow": _tex_load(base + "_shadow.png"), "halos": []}
	for i in 3:
		out.halos.append(_tex_load("%s_halo_%d.png" % [base, i]))
	return out


func _build_hud() -> void:
	veil = ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = preload("res://scripts/fx/boss_veil.gdshader")
	if ra != null:
		vm.set_shader_parameter("col", ra.VEIL)
	veil.material = vm
	game.hud.add_child(veil)
	game.hud.move_child(veil, game.hud_top.get_index())   # over the scene, under the cards
	slot = Control.new()
	slot.position = BOSS_POS
	slot.size = Vector2(152, 196)
	slot.pivot_offset = Vector2(76, 110)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.visible = false
	game.hud_top.add_child(slot)
	slot.add_child(game.DrawBox.new(_draw_portrait, Vector2(152, 196)))
	var hot = game.DrawBox.new(func(ci: Control) -> void:
		if _flash > 0.01:
			_portrait_quad(ci, _tex[_icon].tex, Color(1.0, 0.86, 0.62, _flash * maxf(0.25, Settings.flash_scale()))), Vector2(152, 196))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	hot.material = add
	slot.add_child(hot)
	timer = game.DrawBox.new(_draw_timer, Vector2(720, 270))
	timer.visible = false
	game.hud_top.add_child(timer)
	game.gain_lbl.position.x = GAIN_AT.x
	game.gain_y = GAIN_AT.y
	_gain_at = game.gain_lbl.get_index()
	game.hud_top.move_child(game.gain_lbl, -1)   # a six-digit gain reaches the portraits: over them, never cut


func _portrait_px() -> Vector2:
	return game.hud_top.get_global_transform_with_canvas() * (BOSS_POS + Vector2(76, 110))


## Which icon the boss shows: defeat > magic (casting) > danger (90 %, or the player's sequence) > advantage (the player is
## in danger) > neutral. Once the player lost, victory.
func icon() -> String:
	if defeated:
		return "defeat"
	if game.game_over:
		return "victory"
	if cast_left > 0.0:
		return "spell"
	if progress() >= LAST_STAND or scared_left > 0.0:
		return "danger"
	if game.portrait_emotion == "danger" or game.board.in_danger():
		return "advantage"
	return ""


func _process(delta: float) -> void:
	if game == null or game.paused:
		return
	var real := minf(delta / maxf(0.05, Engine.time_scale), 0.05)   # a hit-stop that starts in this frame has its old delta
	if not waiting and not game.intro_active and enter_t < ENTER:
		_enter(real)
	var want := icon()
	if want != _icon:
		_icon = want
		_pop = 1.0
	_pop = maxf(0.0, _pop - real / 0.42)
	_flash = maxf(0.0, _flash - real * 5.0)
	_veil = maxf(0.0, _veil - real / 0.75)
	if is_instance_valid(comets) and comets.flying():
		_veil = maxf(_veil, 0.85)   # the dusk of the cast lasts until they burst
	if ra != null and not defeated and not game.game_over:
		_veil = maxf(_veil, ra.dusk())
	_timer_pop = maxf(0.0, _timer_pop - real / 0.5)
	if _veil > 0.0:
		var vis: Vector2 = game.get_viewport().get_visible_rect().size
		veil.position.y = -game.layout_y   # tall screens: the HUD layer starts below the top edge
		(veil.material as ShaderMaterial).set_shader_parameter("at", _portrait_px() / vis)
	(veil.material as ShaderMaterial).set_shader_parameter("k", _veil * _veil * (0.4 + 0.6 * Settings.flash_scale()))
	# damped spring: the hits push the portrait away and it comes back
	_knock_v += (-620.0 * _knock - 22.0 * _knock_v) * minf(real, 0.033)
	_knock = clampf(_knock + _knock_v * minf(real, 0.033), -16.0, 22.0)
	if enter_t >= ENTER:
		_pose_portrait()
	for ch in slot.get_children():
		ch.queue_redraw()
	var clock_on: bool = enter_t >= ENTER and not defeated and not game.game_over
	if clock_on and not timer.visible:
		_timer_pop = 1.0   # it winds up on arrival, as after a curse
	timer.visible = clock_on
	timer.queue_redraw()


func _pose_portrait() -> void:
	var t: float = game.time / maxf(0.05, Engine.time_scale)
	var calm := 0.0 if Settings.reduce_motion() else 1.0
	var off := Vector2(_knock, 1.5 - 1.5 * cos(TAU * fmod(t, 2.9) / 2.9))
	if _icon == "victory":
		off += VICTORY_NUDGE
	var rot := _knock * 0.006
	var sc := SMALL
	if progress() >= LAST_STAND and not defeated:
		# last stand: it cannot hide the fear any more
		off += Vector2(sin(t * 71.0), cos(t * 83.0) * 0.7) * 3.2 * calm
		rot += sin(t * 57.0) * 0.028 * calm
	var charge := clampf(1.0 - game.boss_curse_t / CHARGE, 0.0, 1.0) if release_t < 0.0 else 0.0
	if charge > 0.0:
		sc *= 1.0 - 0.09 * charge
		off += Vector2(sin(t * 60.0), cos(t * 49.0)) * 1.6 * charge * calm
	if cast_left > 0.0:
		var u := CAST_ICON - cast_left
		sc *= 1.0 + 0.24 * exp(-u * 6.0) * cos(u * 16.0) * (0.4 + 0.6 * calm)
	elif _pop > 0.0:
		var k := 1.0 - _pop
		sc *= 1.0 + 0.13 * sin(PI * clampf(k / 0.55, 0.0, 1.0)) * (0.4 + 0.6 * calm)
	slot.position = BOSS_POS + off
	slot.rotation = rot
	slot.scale = Vector2.ONE * sc


## The player's portrait gives way and the boss slams in from the right.
func _enter(real: float) -> void:
	enter_t = minf(ENTER, enter_t + real)
	var a := clampf(enter_t / 0.40, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - a, 3.0)
	player_off = PLAYER_OFF * e
	player_scale = lerpf(1.0, SMALL, e)
	slot.visible = enter_t > 0.22
	var u := clampf((enter_t - 0.22) / (ENTER_HIT - 0.22), 0.0, 1.0)
	var fall := u * u * u
	slot.position = BOSS_POS + Vector2(430, -60) * (1.0 - fall)
	slot.rotation = 0.5 * (1.0 - fall)
	slot.scale = Vector2.ONE * lerpf(1.7, SMALL, fall)
	if enter_t >= ENTER_HIT and not _hit_done:
		_hit_done = true
		game.hudb_phase.position += CARD_NUDGE
		game.board.rise_pause = maxf(game.board.rise_pause, 1.0)
		game._impact(2, 0.42, _portrait_px() - Vector2(0, game.layout_y))
		game._sfx("slam", 0.95, -1.0)
		_flash = 0.8
		_knock_v = -260.0
	if _hit_done:
		var v := (enter_t - ENTER_HIT) / (ENTER - ENTER_HIT)
		player_off = PLAYER_OFF + Vector2(-9.0 * sin(PI * clampf(v * 1.4, 0.0, 1.0)), 0)
		slot.position = BOSS_POS + Vector2(_knock, 0)
		slot.scale = Vector2.ONE * SMALL * (1.0 + 0.10 * exp(-v * 4.0) * cos(v * 9.0))


## The boss looks at the player: its art is mirrored.
func _portrait_quad(ci: Control, t: Texture2D, col := Color.WHITE, off := Vector2.ZERO) -> void:
	if t == null:
		return
	var w := 184.0
	var h := w * float(t.get_height()) / float(t.get_width())
	ci.draw_set_transform(Vector2(152, 0) + off, 0.0, Vector2(-1, 1))
	ci.draw_texture_rect(t, Rect2(-16, -16, w, h), false, col)
	ci.draw_set_transform(Vector2.ZERO)


func _draw_portrait(ci: Control) -> void:
	var s: Dictionary = _tex[_icon]
	_portrait_quad(ci, s.shadow, Color.WHITE, Vector2(7, 9))
	_portrait_quad(ci, s.tex)
	_portrait_quad(ci, s.halos[game._hudb_boil()], Color.WHITE)


## The number on the timer: 8 right after a curse, 1 in the last second.
func timer_secs() -> int:
	return clampi(int(ceil(game.boss_curse_t)), 1, int(CURSE_EVERY))


## The time to the next curse (creator, 2026-12-22): a stamp on the outer side of the boss, the twin of the player's
## sequence stamp. The seconds count down inside a ring that empties with them. In the last URGENT s the digits turn gold
## and the stamp beats and shakes; when the boss casts, a ring opens from it and the count starts over.
func _draw_timer(ci: Control) -> void:
	var left := clampf(game.boss_curse_t, 0.0, CURSE_EVERY)
	var secs := timer_secs()
	var urgent := left <= URGENT
	var calm := 0.0 if Settings.reduce_motion() else 1.0
	var t: float = game.time / maxf(0.05, Engine.time_scale)
	var at := TIMER_AT
	var sc := 1.0 + 0.20 * sin(PI * _timer_pop) * calm
	if urgent:
		at += Vector2([-1.5, 1.0, -1.0, 0.0][int(t * 8.0) % 4], [1.0, -1.0, 0.0, 0.0][int(t * 8.0) % 4]) * calm
		sc += 0.13 * pow(1.0 - (float(secs) - left), 3.0) * calm   # one beat per second
	ci.draw_set_transform(at, deg_to_rad(8.0), Vector2(sc, sc))
	if urgent:
		ci.draw_texture_rect(game._hudb("stamp_paper"), Rect2(-34, -34, 68, 68).grow(21.0), false,
			Color(1.0, 0.8, 0.32, 0.55 + 0.45 * sin(t * 10.0)))
	game._hudb_paper(ci, "stamp", Rect2(-34, -34, 68, 68), (game.HUDB_GODS.get(id, game.HUDB_GODS.ra).bg as Color).darkened(0.42), false, true)
	var ink: Color = Color("ffd678") if urgent else game.HUDB_CREAM
	# it empties clockwise, up to 12 o'clock at zero; after a cast it winds up again before it goes on emptying
	var frac := lerpf(left / CURSE_EVERY, 0.0, _timer_pop)
	ci.draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 40, Color(0.0, 0.0, 0.0, 0.34), 5.0, true)
	if frac > 0.01:
		ci.draw_arc(Vector2.ZERO, 27.0, PI * 1.5 - TAU * frac, PI * 1.5, maxi(6, int(40.0 * frac)), ink, 5.0, true)
	if game.hudb_serif == null:
		game.hudb_serif = game.hudb_font()
	var f: Font = game.hudb_serif
	var num := str(secs)
	var nw := f.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	var uw := f.get_string_size("s", HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var x := -(nw + uw) * 0.5
	ci.draw_string(f, Vector2(x, 10.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, ink)
	ci.draw_string(f, Vector2(x + nw, 10.0), "s", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
	if _timer_pop > 0.0:
		var k := 1.0 - _timer_pop
		ci.draw_arc(Vector2.ZERO, 35.0 + 30.0 * k, 0.0, TAU, 32,
			Color(game.HUDB_CREAM, _timer_pop * 0.85 * maxf(0.4, Settings.flash_scale())), 3.5 * _timer_pop, true)
	ci.draw_set_transform(Vector2.ZERO)
