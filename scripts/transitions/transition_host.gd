extends CanvasLayer
## Hosts the active transition, app-open silent shader warmup (min 8.0 s, zero technical text),
## curiosity cycling, approved bottom dune controls (∞, Outra →, Pular »), and chosen transition audio.
## Creator decisions: docs/decisions.md §23.

const TransData = preload("res://scripts/transitions/trans_data.gd")
const FactsData = preload("res://scripts/transitions/facts_data.gd")
const ControlsScript = preload("res://scripts/transitions/loading_controls.gd")
const CardScript = preload("res://scripts/transitions/curiosity_overlay.gd")

var _active := false
var _elapsed := 0.0
var _min_s := TransData.MIN_OPEN_LOADING_S
var _warmup_queue: Array = []
var _warmed := false
var _warm_holder: Node
var _warm_vp: SubViewport
var _warm_3d: Node3D
var _card: Control
var _controls: Control
var _curiosity_idx := -1
var _pool: Array = []
var _rng := RandomNumberGenerator.new()
var _on_done := Callable()
var _audio: AudioStreamPlayer
var _tr_id := "desert"
var _layer_root: Control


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


## App-open loading screen: warms up every .gdshader silently (1 per frame behind the curiosity),
## stays at least MIN_OPEN_LOADING_S (8.0 s), and obeys Settings.infinite_loading (default false).
func begin_app_open(on_done: Callable) -> void:
	var args := OS.get_cmdline_user_args()
	if (DisplayServer.get_name() == "headless" or "--no-loading" in args) and not ("--force-loading" in args):
		_warmed = true
		on_done.call()
		return
	_on_done = on_done
	_tr_id = _current_id()
	_min_s = TransData.MIN_OPEN_LOADING_S
	_elapsed = 0.0
	_active = true
	_warmup_queue = _collect_shaders("res://scripts/fx")
	_warmup_queue.append_array(_collect_shaders("res://scripts/transitions"))
	_prepare_warm_holder()
	_pool = FactsData.available_for_save()
	_pool.shuffle()
	_curiosity_idx = -1
	_layer_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_show_next_curiosity()
	_build_controls()
	play_transition_sound(_tr_id)


func _current_id() -> String:
	if get_node_or_null("/root/Save") != null:
		return String(Save.active_transition)
	return TransData.BASE_ID


func _collect_shaders(dir_path: String) -> Array:
	var out: Array = []
	var da := DirAccess.open(dir_path)
	if da == null:
		return out
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if not da.current_is_dir() and fn.ends_with(".gdshader"):
			out.append(dir_path.path_join(fn))
		fn = da.get_next()
	da.list_dir_end()
	return out


func _prepare_warm_holder() -> void:
	if _warm_holder != null:
		_warm_holder.queue_free()
	_warm_holder = Control.new()
	_warm_holder.position = Vector2(-64, -64)
	_warm_holder.size = Vector2(8, 8)
	_warm_holder.modulate.a = 0.02
	_warm_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer_root.add_child(_warm_holder)


func _build_controls() -> void:
	if _controls != null:
		_controls.queue_free()
	_controls = ControlsScript.new()
	var vp := get_viewport().get_visible_rect().size
	_controls.setup(_tr_id, vp)
	_controls.toggle_infinite.connect(_on_toggle_infinite)
	_controls.next_pressed.connect(_show_next_curiosity)
	_controls.skip_pressed.connect(_finish)
	_layer_root.add_child(_controls)
	_sync_controls()


func _show_next_curiosity() -> void:
	if _pool.is_empty():
		return
	_curiosity_idx = (_curiosity_idx + 1) % _pool.size()
	var entry: Dictionary = _pool[_curiosity_idx]
	if _card != null:
		_card.queue_free()
	_card = CardScript.new()
	_card.setup(entry, _tr_id, false)
	_layer_root.add_child(_card)
	if _controls != null:
		_layer_root.move_child(_controls, -1)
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
	return _elapsed >= _min_s and _warmup_queue.is_empty()


func _sync_controls() -> void:
	if _controls == null:
		return
	var prog := minf(_elapsed / maxf(_min_s, 0.01), 1.0)
	if not _warmup_queue.is_empty():
		prog = minf(prog, 0.92)
	_controls.refresh(_is_infinite(), _is_ready(), prog)


func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	# Silently compile one shader per frame behind the loading art (never shown to the player).
	if not _warmup_queue.is_empty():
		var sp := String(_warmup_queue.pop_front())
		if ResourceLoader.exists(sp):
			var sh = load(sp)
			if sh is Shader:
				var mat := ShaderMaterial.new()
				mat.shader = sh
				if sh.get_mode() == Shader.MODE_CANVAS_ITEM:
					var r := ColorRect.new()
					r.size = Vector2(2, 2)
					r.material = mat
					r.mouse_filter = Control.MOUSE_FILTER_IGNORE
					_warm_holder.add_child(r)
				elif sh.get_mode() == Shader.MODE_SPATIAL:
					if _warm_vp == null:
						_warm_vp = SubViewport.new()
						_warm_vp.size = Vector2i(4, 4)
						_warm_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
						_warm_vp.transparent_bg = true
						_warm_3d = Node3D.new()
						_warm_vp.add_child(_warm_3d)
						var cam := Camera3D.new()
						cam.position = Vector3(0, 0, 2)
						_warm_3d.add_child(cam)
						_layer_root.add_child(_warm_vp)
					var mi := MeshInstance3D.new()
					mi.mesh = BoxMesh.new()
					mi.scale = Vector3.ONE * 0.1
					mi.material_override = mat
					_warm_3d.add_child(mi)
	else:
		_warmed = true
	_sync_controls()
	if _is_ready() and not _is_infinite():
		_finish()


func _finish() -> void:
	if not _active:
		return
	_active = false
	_warmed = true
	var cb := _on_done
	_on_done = Callable()
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_layer_root, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		if _card != null:
			_card.queue_free()
			_card = null
		if _controls != null:
			_controls.queue_free()
			_controls = null
		if _warm_holder != null:
			_warm_holder.queue_free()
			_warm_holder = null
		if _warm_vp != null:
			_warm_vp.queue_free()
			_warm_vp = null
			_warm_3d = null
		_layer_root.modulate.a = 1.0
		_layer_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if cb.is_valid():
			cb.call())
