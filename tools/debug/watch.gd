extends CanvasLayer
## The eyes of the debug console (docs/debug-tools.md): script errors, runs that got stuck, impossible boards, slow frames, sounds, and the
## last minute of the run kept in memory. Each problem keeps a copy of the run as it was, ready for the command `load`.

const RunState = preload("res://scripts/run_state.gd")
const KEEP_EVERY := 1.0            # s between two copies of the run in memory
const KEEP := 90
const HITCH_MS := 100.0
const QUIET := 20.0                # s before the same kind of problem is written again


## Hears the errors of the engine and of the scripts, from any thread.
class Ear extends Logger:
	var heard: Array = []
	var lock := Mutex.new()
	var no_screen := DisplayServer.get_name() == "headless"

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_WARNING or (no_screen and "rendering/dummy" in file):      # without a window there is no picture to read
			return
		var at := "%s:%d (%s)" % [file, line, function]
		for t in traces:
			if t.get_frame_count() > 0:
				at = "%s:%d (%s)" % [t.get_frame_file(0), t.get_frame_line(0), t.get_frame_function(0)]
				break
		lock.lock()
		heard.append("%s  %s" % [rationale if rationale != "" else code, at])
		lock.unlock()

	func take() -> Array:
		lock.lock()
		var all := heard
		heard = []
		lock.unlock()
		return all


var kit
var ear := Ear.new()
var on := true
var problems: Array = []           # {kind, text, snap}
var tag := ""                      # what is being tried (the seed of a fuzz run)
var show_info := false
var show_grid := false
var sounds: Array = []
var _listening := false
var _players := {}                 # sound player -> where it was
var _ring: Array = []              # [run time, copy]
var _ring_t := 0.0
var _ring_run := 0
var _bad_for := {}                 # what is wrong -> for how many seconds
var _quiet := {}                   # kind -> s until it may be written again
var _slow_t := 0.0
var _score := 0
var _draw_misses := 0
var _score_run := 0
var _frame_us := 0
var _frames: Array = []            # ms of each frame while perf measures
var _measuring := false
var _ms := 16.7
var _paint: Control
var _text: Label


func setup(p_kit) -> void:
	kit = p_kit
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(ear)
	_paint = Control.new()
	_paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paint.draw.connect(_draw_grid)
	add_child(_paint)
	_text = Label.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.position = Vector2(8, 330)
	_text.add_theme_font_size_override("font_size", 17)
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_text.add_theme_constant_override("outline_size", 6)
	add_child(_text)


func _exit_tree() -> void:
	OS.remove_logger(ear)


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _frame_us > 0:
		_ms = (now - _frame_us) / 1000.0
		if _measuring:
			_frames.append(_ms)
	_frame_us = now
	for text in ear.take():
		problem("erro", text)
	look(delta / maxf(0.05, Engine.time_scale))
	if _listening:
		_hear()
	_text.visible = show_info
	if show_info:
		_text.text = _info()
	_paint.visible = show_grid
	if show_grid:
		_paint.queue_redraw()


## Writes the problem down, with the run as it is now.
func problem(kind: String, text: String) -> void:
	var key := kind + text.left(80)
	if float(_quiet.get(key, 0.0)) > 0.0:
		return
	_quiet[key] = QUIET
	var snap := ""
	if kit.game != null and problems.size() < 50:
		var d := _copy()
		if not d.is_empty():
			snap = kit._snap_path("problema_%d_%d" % [OS.get_process_id(), problems.size()])
			kit._put(snap, JSON.stringify(d))
	var words := "%s%s%s" % [text, "  {%s}" % kit.last.left(80) if kit.last != "" else "", "  <%s>" % tag if tag != "" else ""]
	problems.append({"kind": kind, "text": words, "snap": snap})
	kit.say("PROBLEMA %s: %s%s" % [kind, words, "  [%s]" % snap if snap != "" else ""])


func _copy() -> Dictionary:
	var g = kit.game
	if g == null or not g.is_built or g.game_over or g.finalized or g.tutorial != null:
		return {}
	return RunState.serialize(g)


## The run as it was `secs` ago.
func past(secs: float) -> Dictionary:
	if _ring.is_empty() or kit.game == null or _ring_run != kit.game.run_id:
		return {}
	var want: float = kit.game.run_time - secs
	var best: Dictionary = _ring[0][1]
	for one in _ring:
		if one[0] <= want:
			best = one[1]
	return best


# =====================================================================================================
# What must never happen in a run
# =====================================================================================================

func look(delta: float) -> void:
	for k in _quiet:
		_quiet[k] = maxf(0.0, _quiet[k] - delta)
	var g = kit.game
	if g == null or not g.is_built or g.staged:
		_bad_for.clear()
		return
	if _ring_run != g.run_id:
		_ring_run = g.run_id
		_ring.clear()
		_ring_t = 0.0
	_ring_t -= delta
	if _ring_t <= 0.0 and not _measuring and not g._in_choice() and not g.game_over and not g.intro_active:
		_ring_t = KEEP_EVERY
		var d := _copy()
		if not d.is_empty():
			_ring.append([g.run_time, d])
			if _ring.size() > KEEP:
				_ring.pop_front()
	if not on:
		return
	var b = g.board
	var idle: bool = g.paused or g.game_over or g.intro_active or g.counting or g.tutorial != null or g.boss != null and g.boss.get("dying") == true
	# the board
	var seen := {}
	var loose := ""
	for r in Board.ROWS:
		for c in Board.COLS:
			var x = b.grid[r][c]
			if x == null:
				continue
			if seen.has(x.uid):
				problem("tabuleiro", "a mesma peça em duas casas: %s e %s" % [seen[x.uid], Vector2i(c, r)])
			seen[x.uid] = Vector2i(c, r)
			if x.t < 0 or x.t > 5:
				problem("tabuleiro", "símbolo %d em %s" % [x.t, Vector2i(c, r)])
			if not is_finite(x.fy) or not is_finite(x.sx) or not is_finite(x.timer):
				problem("tabuleiro", "posição inválida em %s" % Vector2i(c, r))
			if loose == "" and r + 1 < Board.ROWS and b.grid[r + 1][c] == null and x.s == Board.S.IDLE:
				loose = "%s em %s" % [x.sp if x.sp != "" else "peça", Vector2i(c, r)]
	_for_long("solta", loose != "" and b.running and not b.time_stop and not idle, delta, 1.5, "tabuleiro", "peça parada no ar: " + loose)
	_slow_t -= delta
	if _slow_t <= 0.0:
		_slow_t = 0.25
		var kept: bool = b.running and not idle and not b.any_clearing() and not b.move_pending() and not b._board_settling() and not b.find_matches().is_empty()
		_for_long("combina", kept, 0.25, 1.5, "tabuleiro", "combinação pronta que não estoura")
	# the run
	var frozen: bool = kit.frozen or g.process_mode == Node.PROCESS_MODE_DISABLED
	var held: bool = g.shop.freezes() or g.spells.ankh_phase != "" or g.shop.visiting() or g.get("rhythm_game") != null or g.boss_notice != null
	_for_long("parado", not b.running and not idle and not g.choosing_upgrade and not held and not frozen and g.boss == null, delta, 4.0, "travou",
		"tabuleiro parado sem pausa, escolha ou fim de partida")
	_for_long("escolha", g.choosing_upgrade and not g.counting and g.upgrade_layer == null and g.relic_layer == null and g.reward_layer == null and not g.shop.visiting() and not frozen and g.get("boss_scene") == null, delta, 4.0,
		"travou", "a partida espera uma escolha que não está na tela")
	_for_long("lento", Engine.time_scale < 0.99 and g.spells.aiming_spell == "" and not frozen, delta, 4.0, "travou", "câmera lenta sem mira aberta (%.2f)" % Engine.time_scale)
	_for_long("over", b.over and not g.game_over and not idle and not frozen, delta, 3.0, "travou", "a pilha derrubou e a partida não acabou")
	var misses: int = int(g.draw_misses)
	if _score_run == g.run_id and g.score < _score:
		var missed: int = maxi(0, misses - _draw_misses)
		if missed <= 0 or _score - g.score > missed * SpellController.GRADE_MISS_PENALTY:
			problem("regra", "os pontos caíram de %d para %d" % [_score, g.score])
	_score = g.score
	_draw_misses = misses
	_score_run = g.run_id
	for k in ["score", "run_time", "seq_timer", "hour"]:
		if not is_finite(float(g.get(k))):
			problem("regra", k + " deixou de ser um número")


func forget_score() -> void:
	_draw_misses = 0
	_score_run = 0


func _for_long(id: String, wrong: bool, delta: float, limit: float, kind: String, text: String) -> void:
	if not wrong:
		_bad_for[id] = 0.0
		return
	var was: float = _bad_for.get(id, 0.0)
	_bad_for[id] = was + delta
	if was < limit and was + delta >= limit:
		problem(kind, text)


# =====================================================================================================
# Numbers
# =====================================================================================================

func perf(secs: float) -> String:
	if "--fixed-fps" in OS.get_cmdline_args() or DisplayServer.get_name() == "headless":
		return kit.fail("precisa da janela e do relógio real (dbg run --real)")
	_frames.clear()
	_measuring = true
	var draws := 0
	var prims := 0
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < secs * 1000.0:
		await get_tree().process_frame
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims = maxi(prims, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	_measuring = false
	var ms := _frames.duplicate()
	ms.sort()
	if ms.is_empty():
		return "nenhum quadro"
	var at := func(k: float) -> float: return ms[mini(ms.size() - 1, int(ms.size() * k))]
	var sum := 0.0
	for x in ms:
		sum += x
	return "%d quadros, média %.1f ms, 95%% até %.1f, 99%% até %.1f, pior %.1f; %d acima de 20 ms, %d acima de 33 ms; até %d desenhos e %d triângulos; vídeo %.0f MB" % [ms.size(),
		sum / ms.size(), at.call(0.95), at.call(0.99), ms.back(), ms.filter(func(x): return x > 20.0).size(), ms.filter(func(x): return x > 33.4).size(), draws, prims,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]


func counts() -> Dictionary:
	return {"nós": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "nós soltos": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"objetos": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "recursos": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"KB": int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1024.0)}


func listen(yes: bool) -> void:
	_listening = yes
	_players.clear()
	if yes:
		sounds.clear()


func _hear() -> void:
	for p in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		var at: float = p.get_playback_position() if p.playing else -1.0
		var was: float = _players.get(p.get_instance_id(), -1.0)
		if at >= 0.0 and (was < 0.0 or at < was) and p.stream != null:
			var name_: String = p.stream.resource_path.get_file()
			sounds.append("%7.2f s  %-34s %6.1f dB  x%.2f  %s" % [Time.get_ticks_msec() / 1000.0, name_ if name_ != "" else p.stream.get_class(), p.volume_db, p.pitch_scale, p.bus])
			if sounds.size() > 400:
				sounds.pop_front()
		_players[p.get_instance_id()] = at


func _info() -> String:
	var said := "%d fps  %.1f ms  %d desenhos  %d nós" % [Engine.get_frames_per_second(), _ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]
	if kit.speed != 1.0 or kit.frozen or kit.immortal or kit.bot > 0.0:
		said += "\n" + " ".join([("congelado" if kit.frozen else "x%s" % kit.speed), "imortal" if kit.immortal else "", "robô" if kit.bot > 0.0 else ""])
	var d: Dictionary = kit.state()
	for k in d:
		said += "\n%s: %s" % [k, d[k]]
	return said


func _draw_grid() -> void:
	var g = kit.game
	if g == null:
		return
	var font := ThemeDB.fallback_font
	var at: Vector2 = g.board.get_global_transform_with_canvas().origin
	for r in Board.ROWS:
		for c in Board.COLS:
			var p := at + Vector2(c, r) * Board.CELL - Vector2(0, g.board.rise_offset)
			_paint.draw_rect(Rect2(p, Vector2.ONE * Board.CELL), Color(1, 1, 1, 0.25), false, 1.0)
			_paint.draw_string_outline(font, p + Vector2(4, 16), "%d,%d" % [c, r], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.BLACK)
			_paint.draw_string(font, p + Vector2(4, 16), "%d,%d" % [c, r], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.8))
			var b = g.board.grid[r][c]
			if b == null:
				continue
			var words: Array = [["parada", "troca", "cai", "some"][b.s] + " %d" % b.t]
			if b.sp != "":
				words.append(b.sp)
			for k in ["hits", "walk", "wrap_to", "sand_moves", "scorch", "bound"]:
				if float(b.get(k, 0)) != 0.0:
					words.append("%s %s" % [k, snappedf(float(b[k]), 0.1)])
			for i in words.size():
				_paint.draw_string_outline(font, p + Vector2(4, 34 + i * 14), words[i], HORIZONTAL_ALIGNMENT_LEFT, Board.CELL - 6, 12, 4, Color.BLACK)
				_paint.draw_string(font, p + Vector2(4, 34 + i * 14), words[i], HORIZONTAL_ALIGNMENT_LEFT, Board.CELL - 6, 12, Color("ffe08a"))
