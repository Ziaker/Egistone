extends SceneTree
## Intro video (creator, 2026-12-18): one run of the real game, recorded with Movie Maker.
##   godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s res://tests/probe_intro_video.gd \
##         -- --fresh [--skip-frame=N] [--tap=x,y] [--frames=N] [--log=PATH]
## Records the game's default entrance ("Vento do Nilo" with halftone, scripts/ui/intro_wind.gd).
## Timeline: real launch, entrance, settle and the first seconds of play. With --skip-frame=N a real mouse press/release
## is injected at frame N (and --tap=X,Y picks the point on the 720x1280 canvas, default centre) to check that
## tapping the screen skips the entrance; --log writes one JSON state line per frame for the audit.

var game
var skip_frame := -1
var tap := Vector2(360, 640)
var total := 150
var log_path := ""
var log_lines: PackedStringArray = []
var elapsed := 0
var tapped := false
var released := false
var last_active := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--skip-frame="):
			skip_frame = int(a.trim_prefix("--skip-frame="))
		elif a.begins_with("--tap="):
			var p := a.trim_prefix("--tap=").split(",")
			if p.size() == 2:
				tap = Vector2(float(p[0]), float(p[1]))
		elif a.begins_with("--frames="):
			total = int(a.trim_prefix("--frames="))
		elif a.begins_with("--log="):
			log_path = a.trim_prefix("--log=")
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	if game == null:
		print("FAILED to load game_3d.gd")
		quit(2)
		return
	root.add_child(game)
	_run.call_deferred()


func _process(_d: float) -> bool:
	elapsed += 1
	if elapsed > total + 60:
		print("TIMEOUT probe_intro_video")
		quit(2)
		return true
	return false


func _tap(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = root.get_final_transform() * tap
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _s(v: float) -> float:
	return snappedf(v, 0.001)


func _ctrl(c: Control) -> Array:
	return [_s(c.position.x), _s(c.position.y), _s(c.rotation), _s(c.scale.x), _s(c.modulate.a), c.is_visible_in_tree()]


func _run() -> void:
	var g = game
	for f in total:
		if f == skip_frame and not tapped:
			tapped = true
			_tap(true)
		if f == skip_frame + 2 and tapped and not released:
			released = true
			_tap(false)
		await process_frame
		if f == skip_frame:
			print("EVENT tap frame=%d at=%s active_before=%s" % [f, str(tap), str(last_active)])
		if f == skip_frame + 1 or f == skip_frame + 2:
			print("EVENT after-tap frame=%d active=%s paused=%s run=%s blocker=%s" % [f, str(g.intro_active), str(g.paused), str(g.board.running), str(g.intro_blocker != null)])
		last_active = g.intro_active
		var rec := {
			"f": f, "t": _s(g.time), "intro": _s(g.intro), "active": g.intro_active, "run": g.board.running,
			"paused": g.paused, "rise": _s(g.board.rise_pause), "blocker": g.intro_blocker != null,
			"cam": [_s(g.cam.position.y), _s(g.cam.position.z), _s(g.cam.rotation.x)],
			"band": [_s(g.hudb_band_clip.position.x), _s(g.hudb_band_clip.position.y), _s(g.hudb_band_clip.size.x), _s(g.hudb_band_clip.size.y)],
			"reveal": (9999.0 if (g.hudb_band.material as ShaderMaterial).get_shader_parameter("reveal_x") == null else _s(float((g.hudb_band.material as ShaderMaterial).get_shader_parameter("reveal_x")))),
			"score": _ctrl(g.hudb_score_slot), "phase": _ctrl(g.hudb_phase), "portrait": _ctrl(g.hudb_portrait_slot),
			"apep": _ctrl(g.apep_widget), "mummy": _ctrl(g.mummy_widget), "pause": _ctrl(g.hudb_pause),
			"left": _ctrl(g.left_pillar), "right": _ctrl(g.right_pillar),
			"cards": [_ctrl(g.hudb_left_cards[0]), _ctrl(g.hudb_left_cards[1]), _ctrl(g.hudb_left_cards[2]), _ctrl(g.hudb_left_cards[3])],
		}
		log_lines.append(JSON.stringify(rec))
		if f == 0 or f == 15 or f == 30 or f == 49 or f == 50 or f == 60 or f == 80 or f == total - 1:
			print("FRAME %d active=%s intro=%.3f run=%s rise=%.2f cam=%s" % [f, str(g.intro_active), g.intro, str(g.board.running), g.board.rise_pause, str(g.cam.position)])
	if log_path != "":
		var fh := FileAccess.open(log_path, FileAccess.WRITE)
		if fh != null:
			fh.store_string("[\n" + ",\n".join(log_lines) + "\n]\n")
			fh.close()
	print("EVENT end active=%s paused=%s run=%s game_over=%s" % [str(g.intro_active), str(g.paused), str(g.board.running), str(g.game_over)])
	quit()
