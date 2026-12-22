extends "res://scripts/game_3d.gd"
## The real run, built one piece per frame instead of all inside _ready(), so the transition keeps moving meanwhile.
## Same calls, same order as game_3d._ready() for a new free run; only the waits between them are new. Left out: the boss of
## a stage, a run brought back from a save and the live mode, which are also part of that _ready().

signal piece(k: float)
var steps_ms := {}
var built := false


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)


func _step(n: String, f: Callable, k: float) -> void:
	var a := Time.get_ticks_usec()
	set("_lap_t", a)            # only the sliced game_3d.gd has these two (lab/slice_world.py)
	await f.call()
	steps_ms[n] = snappedf((Time.get_ticks_usec() - a) / 1000.0, 0.1)
	piece.emit(k)
	await get_tree().process_frame


func build() -> void:
	set("staged", true)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap_fx_style = _parse_wrap_fx_style()
	mummy_fx_style = _parse_mummy_fx_style()
	ankh_fx_style = _parse_ankh_fx_style()
	ankh_hud_style = _parse_ankh_hud_style()
	_parse_seal_opts()
	spells = SpellCtrl.new(god_id)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	board_seed = int(Data.daily_run().seed) if daily else rng.randi()
	if not stage.is_empty():
		board_seed = hash(stage.id) & 0x7fffffff
		phase = maxi(1, int(stage.level))
	noise.seed = 7
	noise.frequency = 0.9
	await _step("audio", _build_audio, 0.10)
	await _step("layout", _compute_layout, 0.12)
	await _step("world", _build_world, 0.45)
	await _step("wrap", _build_wrap_fx, 0.50)
	await _step("board", _build_board, 0.56)
	await _step("fx", _build_fx, 0.66)
	await _step("hud", _build_hud, 0.84)
	await _step("rest", _rest, 0.92)
	built = true


func _rest() -> void:
	_build_ankh_dim()
	_apply_layout()
	get_viewport().size_changed.connect(_on_screen_resized)
	hud.child_entered_tree.connect(_fit_modal)
	if not stage.is_empty() and stage.has("apep"):
		apep_interval = float(stage.apep)
		apep_timer = apep_interval
		apep_next_count = clampi(1 + (int(stage.level) - Data.APEP_FIRST_LEVEL) / 2, 1, 4)
	_place_camera()
	_play_intro(1.8)
	Settings.set_playing(true)
	_apply_gfx("")
	_apply_colorblind()
	Settings.changed.connect(_apply_gfx)
	Achievements.unlocked.connect(_on_achievement)
