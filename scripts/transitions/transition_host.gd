extends CanvasLayer
## Hosts the REAL animated screen transitions (fx_desert, fx_grains, fx_marble, fx_suns, fx_calm):
##   - Board entry (`begin_board_load`): full animated transition WITH curiosities (all 102 from facts_data.gd),
##     approved bottom dune controls (∞, Outra →, Pular »), minimum 8.0 s, silent shader warmup (once/session, zero
##     technical text), and Settings.infinite_loading support. The run is put together behind the picture meanwhile, a little per
##     frame, and each transition then builds the board out of its own drawing and colours (creator, 2026-12-23).
##   - Return to menu (`play_short`): short animated transition (NO curiosity, NO 8 s wait, NO dune controls).
##   - App launch goes straight to the menu (creator, 2026-12-22: curiosities & 8 s loading ONLY when entering the board).
## Creator decisions: docs/decisions.md §23.

const TransData = preload("res://scripts/transitions/trans_data.gd")
const FactsData = preload("res://scripts/transitions/facts_data.gd")
const Inks = preload("res://scripts/transitions/inks.gd")
const ControlsScript = preload("res://scripts/transitions/loading_controls.gd")
const FxCalm = preload("res://scripts/transitions/fx_calm.gd")
const Warmup = preload("res://scripts/transitions/warmup.gd")
const Cli = preload("res://scripts/util/cli.gd")

enum Mode { IDLE, BOARD_LOAD, SHORT }
enum Exit { NONE, WAKE, PANEL }   # WAKE: the run runs its first frames out of sight; PANEL: `to` runs and the board is built
const CONTROLS_IN := 0.5       # and to come up, once the old panel is half gone
const CONTROLS_OUT := 0.2      # seconds the row of controls takes to leave
const BLEND := 0.15            # from the picture of the board to the board

var without_screen := false      # tests: the loading runs without a window too
var _mode: Mode = Mode.IDLE
var _elapsed := 0.0
var _ti := 0.0
var _to := -1000.0
var _exiting := false
var _swapped := false
var _min_s := TransData.MIN_OPEN_LOADING_S
var _warmup_queue: Array = []
var _warmed := false
var _warm = null                 # scripts/transitions/warmup.gd while there is something left to prepare
var _warm_board := false
var _fx: Control
var _controls: Control
var _curiosity_idx := -1
var _pool: Array = []
var _rng := RandomNumberGenerator.new()
var _on_swap := Callable()
var _on_done := Callable()
var _audio: AudioStreamPlayer
var _tr_id := TransData.BASE_ID
var _god_id := "ra"
var _layer_root: Control
var _reveal_t := 0.0
var _run = null                  # the run being put together behind the picture
var _run_mounted := false
var _intro = null                # its entrance (scripts/ui/intro_wind.gd): put at its end, the transition takes its place
var _exit := Exit.NONE
var _wake := 0
var _handed := false             # the board is whole and the run goes on


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_layer_root = Control.new()
	_layer_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer_root)


func has_warmed_shaders() -> bool:
	return _warmed


func is_busy() -> bool:
	return _mode != Mode.IDLE


func play_transition_sound(tr_id: String = "") -> void:
	var id := tr_id if tr_id != "" else _current_id()
	var info := TransData.by_id(id)
	var path := String(info.get("audio", ""))
	if path == "" or not ResourceLoader.exists(path):
		return
	var stream = load(path)
	if not (stream is AudioStream):
		return
	if _audio == null:
		_audio = AudioStreamPlayer.new()
		_audio.bus = "SFX"
		add_child(_audio)
	var gain := float(Settings.get_value("snd_transition")) if get_node_or_null("/root/Settings") != null else 1.0
	_audio.volume_db = linear_to_db(maxf(gain, 0.001))
	_audio.stream = stream
	_audio.play()


## Kept for compatibility: app launch goes straight to the menu with no loading wait or curiosity (creator, 2026-12-22).
func begin_app_open(on_done: Callable) -> void:
	if on_done.is_valid():
		on_done.call()


## Full animated transition entering the board: curiosities + 8 s min + dune controls + silent shader warmup (once/session).
## `run` = the new scripts/game_3d.gd, not in the tree yet; `on_swap` takes the old screen away and makes the run the current one.
func begin_board_load(tex_a: Texture2D, god_id: String, touch: Vector2, run, on_swap: Callable, on_done: Callable = Callable()) -> void:
	var args := Cli.user_args()
	if (DisplayServer.get_name() == "headless" or "--no-loading" in args) and not ("--force-loading" in args or without_screen):
		_warmed = true
		if on_swap.is_valid():
			on_swap.call()
		if on_done.is_valid():
			on_done.call()
		return
	_reset_nodes()
	_mode = Mode.BOARD_LOAD
	_tr_id = _current_id()
	_god_id = god_id if god_id != "" else "ra"
	_on_swap = on_swap
	_on_done = on_done
	_min_s = TransData.MIN_OPEN_LOADING_S
	_elapsed = 0.0
	_ti = 0.0
	_to = -1000.0
	_exiting = false
	_swapped = false
	_reveal_t = 0.0
	_run = run
	_run_mounted = false
	_intro = null
	_exit = Exit.NONE
	if not _warmed:
		_warm = Warmup.new(_layer_root)
		_warm_board = false
		_warmup_queue = _warm.steps_2d()
	else:
		_warmup_queue.clear()
	_layer_root.modulate.a = 1.0
	_layer_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_pool = FactsData.available_for_save()
	_pool.shuffle()
	_curiosity_idx = -1
	_spawn_fx(tex_a, touch, true)
	_show_next_curiosity(false)
	_build_controls()
	play_transition_sound(_tr_id)


## Short animated transition (board -> menu): NO curiosity, NO 8 s wait, NO dune controls.
func play_short(tex_a: Texture2D, god_id: String, touch: Vector2, on_swap: Callable, on_done: Callable = Callable()) -> void:
	var args := Cli.user_args()
	if (DisplayServer.get_name() == "headless" or "--no-loading" in args) and not ("--force-loading" in args):
		if on_swap.is_valid():
			on_swap.call()
		if on_done.is_valid():
			on_done.call()
		return
	_reset_nodes()
	_mode = Mode.SHORT
	_tr_id = _current_id()
	_god_id = god_id if god_id != "" else "ra"
	_on_swap = on_swap
	_on_done = on_done
	_elapsed = 0.0
	_ti = 0.0
	_to = -1000.0
	_exiting = false
	_swapped = false
	_reveal_t = 0.0
	_layer_root.modulate.a = 1.0
	_layer_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_spawn_fx(tex_a, touch, false)
	play_transition_sound(_tr_id)


func _spawn_fx(tex_a: Texture2D, touch: Vector2, is_long: bool) -> void:
	var area := get_viewport().get_visible_rect().size
	if area.x < 10.0 or area.y < 10.0:
		area = Vector2(720.0, 1280.0)
	var src_tex := tex_a if tex_a != null else _fallback_tex()
	var reduce := get_node_or_null("/root/Settings") != null and Settings.reduce_motion()
	if reduce:
		_fx = FxCalm.new()
	else:
		var info := TransData.by_id(_tr_id)
		var sc = load(String(info.get("script", "res://scripts/transitions/fx_desert.gd")))
		_fx = sc.new()
	_fx.setup(area, src_tex, touch, is_long, Inks.of(_god_id, _tr_id))
	_layer_root.add_child(_fx)


func _fallback_tex() -> ImageTexture:
	var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	im.fill(Color(0.067, 0.161, 0.22, 1.0))
	return ImageTexture.create_from_image(im)


func _current_id() -> String:
	if get_node_or_null("/root/Save") != null:
		return String(Save.active_transition)
	return TransData.BASE_ID


func _lang() -> String:
	var loc = get_node_or_null("/root/Locale")
	if loc != null and String(loc.current).begins_with("pt"):
		return "pt"
	return "en"


func _build_controls() -> void:
	if _controls != null:
		_controls.queue_free()
	_controls = ControlsScript.new()
	var vp := get_viewport().get_visible_rect().size
	_controls.setup(_tr_id, vp, _god_id, _fx is FxCalm)
	_controls.toggle_infinite.connect(_on_toggle_infinite)
	_controls.next_pressed.connect(func(): _show_next_curiosity(true))
	_controls.skip_pressed.connect(_begin_exit)
	_layer_root.add_child(_controls)
	_sync_controls()


func _show_next_curiosity(restart_card: bool) -> void:
	if _pool.is_empty() or _fx == null:
		return
	_curiosity_idx = (_curiosity_idx + 1) % _pool.size()
	var entry: Dictionary = _pool[_curiosity_idx]
	_fx.set_fact_entry(entry, _lang())
	if restart_card:
		# Bring the new curiosity in using the transition's own material without collapsing the scene.
		_ti = maxf(_fx.card_from - 0.12, 0.0)
	if get_node_or_null("/root/Save") != null:
		Save.mark_curiosity_seen(String(entry.get("id", "")))


func _on_toggle_infinite() -> void:
	if get_node_or_null("/root/Settings") != null:
		var cur := bool(Settings.get_value("infinite_loading"))
		Settings.set_value("infinite_loading", not cur)
	_sync_controls()


func _is_infinite() -> bool:
	return get_node_or_null("/root/Settings") != null and bool(Settings.get_value("infinite_loading"))


func _is_ready() -> bool:
	return _elapsed >= _min_s and _warm == null and _run_whole()


func _run_whole() -> bool:
	return _run != null and _run.is_built


func _sync_controls() -> void:
	if _controls == null:
		return
	_controls.refresh(_is_infinite(), _is_ready(), _load_k())
	_controls.enter(clampf((_ti - _fx.in_len * 0.5) / CONTROLS_IN, 0.0, 1.0))
	_fx.put("row_on", 0.0 if _controls.take_row(_fx.row_up, clampf((_fx.card_t - _fx.card_len) / 0.25, 0.0, 1.0)) else 1.0)


## How far the loading is, 0..1: it only gets to the end when nothing is missing.
func _load_k() -> float:
	var k := minf(_elapsed / maxf(_min_s, 0.01), 1.0)
	return k if _warm == null and _run_whole() else minf(k, 0.92)


## One piece per frame (scripts/transitions/warmup.gd): the 2D shaders first, then, once the run is whole, what stands on its board.
func _step_warmup() -> void:
	if _warm == null or _exiting:
		return
	if not _warm_board and _run_whole():
		_warm_board = true
		_warmup_queue.append_array(_warm.steps_3d(_run))
	if not _warmup_queue.is_empty():
		(_warmup_queue.pop_front() as Callable).call()
	elif _warm_board:
		_warmed = true
		_drop_warm()


func _drop_warm() -> void:
	_warmup_queue.clear()
	if _warm != null:
		_warm.clear()
		_warm = null


## The run enters the tree under the picture and builds itself a little per frame, asleep.
func _mount_run() -> void:
	_run_mounted = true
	_run.staged = true
	_run.process_mode = Node.PROCESS_MODE_DISABLED
	var old = get_parent().current
	if old != null and "world" in old and old.world != null:
		old.world.visible = false      # "play again": the finished run is out of sight, its stones and its sun must not mix with the new ones
	get_parent().add_child(_run)


func _begin_exit() -> void:
	if _exiting or _mode != Mode.BOARD_LOAD or not _run_whole():
		return
	_exiting = true
	_drop_warm()      # only a skipped loading still has something here: the next one prepares it
	_exit = Exit.WAKE
	_wake = 0
	_handed = false
	_intro = _run.intro_ctrl
	if _intro != null:
		_intro.set_process(false)
	_swapped = true
	if _on_swap.is_valid():
		_on_swap.call()


## The first frames of the run are the heavy ones: they pass under the picture, which goes on moving.
func _step_wake(delta: float) -> void:
	_wake += 1
	if _wake == 2:
		_run.enter_play()      # the old screen has left the tree by now: it lets the display sleep and resets the clock on its way out
		if _intro != null:
			# the board comes whole, every card in its place: the transition is the movement
			_intro.t = _intro.total
			_intro._apply(_intro.t)
			_intro.t = 0.0      # what waits for the end of the entrance (the goal of a stage) goes on waiting
			_intro.layer.visible = false
			_intro.puff_layer.visible = false
	if _wake < 6 or (delta > 0.04 and _wake < 20):
		return
	_exit = Exit.PANEL
	_to = 0.0
	if not _fx is FxCalm:
		_run.process_mode = Node.PROCESS_MODE_DISABLED      # still until its picture is whole
		_fx.set_b(_shot_behind())


## Each loading builds the board out of its own material: hatched sand, singing grains, combed ink, the window of a sun.
func _step_panel(dt: float) -> void:
	_to += dt
	_controls.modulate.a = clampf(1.0 - _to / CONTROLS_OUT, 0.0, 1.0)
	if _to < _fx.out_len:
		return
	if not _handed:
		_handed = true
		_run.process_mode = Node.PROCESS_MODE_INHERIT
		_layer_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _intro != null and is_instance_valid(_intro):
			_run.skip_intro()
	# the picture of the board gives way to the board: the water has moved on meanwhile
	_layer_root.modulate.a = 1.0 - clampf((_to - _fx.out_len) / BLEND, 0.0, 1.0)
	if _fx is FxCalm or _layer_root.modulate.a <= 0.0:
		_finish()


## What is under the picture, drawn once without being shown.
func _shot_behind() -> ImageTexture:
	visible = false
	RenderingServer.force_draw(false)
	var im := get_viewport().get_texture().get_image()
	visible = true
	if im == null or im.is_empty():
		return _fallback_tex()
	im.convert(Image.FORMAT_RGBA8)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _process(delta: float) -> void:
	if _mode == Mode.IDLE:
		return
	var dt := minf(delta, 0.05)
	_elapsed += dt
	_ti += dt
	if _mode == Mode.BOARD_LOAD:
		if _run_mounted:      # not while the picture is still coming in
			_step_warmup()
		if not _run_mounted and (_fx.resting() or _elapsed > _min_s * 0.5):     # not while the picture is still coming in
			_mount_run()
		_fx.pose(_ti, _to, _load_k())
		match _exit:
			Exit.NONE:
				_sync_controls()
				if _is_ready() and not _is_infinite() and _fx.resting():
					_begin_exit()
			Exit.WAKE:
				_step_wake(delta)
			Exit.PANEL:
				_step_panel(dt)
	else:
		# Mode.SHORT (board -> menu): real short transition, no curiosity, no controls.
		if _fx != null:
			var out_t := maxf(0.0, _ti - _fx.short_lag)
			_fx.pose(_ti, out_t if _swapped else -1000.0, 1.0)
			if not _swapped and _ti >= maxf(_fx.in_len * 0.55, 0.22):
				_swapped = true
				if _on_swap.is_valid():
					_on_swap.call()
			if _swapped:
				_reveal_t += dt
				var a := clampf(1.0 - _reveal_t / maxf(_fx.out_len, 0.28), 0.0, 1.0)
				_layer_root.modulate.a = a * a * (3.0 - 2.0 * a)
				if _reveal_t >= maxf(_fx.out_len, 0.28):
					_finish()
		else:
			if not _swapped:
				_swapped = true
				if _on_swap.is_valid():
					_on_swap.call()
			_finish()


func _finish() -> void:
	var cb := _on_done
	_on_done = Callable()
	_on_swap = Callable()
	_mode = Mode.IDLE
	_exiting = false
	_exit = Exit.NONE
	_run = null
	_intro = null
	_reset_nodes()
	_layer_root.modulate.a = 1.0
	_layer_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cb.is_valid():
		cb.call()


func _reset_nodes() -> void:
	if _fx != null:
		_fx.queue_free()
		_fx = null
	if _controls != null:
		_controls.queue_free()
		_controls = null
	_drop_warm()
