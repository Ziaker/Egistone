extends SceneTree
## Anubis spell 4 "Duat Flames" audio integration (creator's pick, 2026-12-20: kit A "Brasa Azul").
## Headless: godot --headless --path . -s res://tests/test_duat_audio.gd -- --fresh
## Checks the 5 shipped WAVs, SoundMix channels / defaults / labels, the looped stream, and the in-game flow:
## aim -> 3-stroke scales cast -> loop bed following flame_amt (fade in/out like the shader) -> forced match on the
## burned block: own detonate sound replaces the generic combo impact sound -> out when the last burned block leaves.
## Resets (demo_reset) stay silent; pause freezes the loop; channel sliders apply.

const WAVS := {"anubis_duat_aim": 0.96, "anubis_duat_cast": 1.00, "anubis_duat_loop": 2.00,
	"anubis_duat_detonate": 1.20, "anubis_duat_out": 0.70}
const LABELS := ["SND_ANUBIS_DUAT_AIM", "SND_ANUBIS_DUAT_CAST", "SND_ANUBIS_DUAT_LOOP",
	"SND_ANUBIS_DUAT_DETONATE", "SND_ANUBIS_DUAT_OUT"]
const MID := Vector2(360, 690)

var passes := 0
var fails := 0
var game


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(80.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_duat_audio")
		quit(2))
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _btn(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e


func _draw(points: Array) -> void:
	game._on_aim_input(_btn(points[0], true))
	for i in range(1, points.size()):
		game._on_aim_input(_motion(points[i]))
	game._on_aim_input(_btn(points[points.size() - 1], false))


## The scales glyph in 3 strokes as in test_anubis_run: pole+base, beam, left pan arc.
func _draw_scales() -> void:
	_draw([MID + Vector2(0, -104), MID + Vector2(0, 96), MID + Vector2(-44, 96), MID + Vector2(44, 96)])
	_draw([MID + Vector2(-92, -76), MID + Vector2(92, -76)])
	var pan := []
	for k in 9:
		var a := PI * float(k) / 8.0
		pan.append(MID + Vector2(-86.0 - cos(a) * 42.0, -28.0 + sin(a) * 34.0))
	_draw(pan)


func _fill_latin() -> void:
	for r in 12:
		for c in 6:
			game.board.grid[r][c] = null if r < 4 else game.board.new_block((r + c * 2) % 5)


func _prep() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0
	game.choosing_upgrade = false
	game.paused = false
	Engine.time_scale = 1.0
	_fill_latin()


func _charge(lv: int) -> void:
	game.spells.spells["duat_flames"].charge = 100.0
	game.spells.spells["duat_flames"].cooldown = 0.0
	game.spells.spells["duat_flames"].level = lv


func _has_pitch(name: String, want: float) -> bool:
	var st = game.sfx.get(name)
	if st == null:
		return false
	for p in game.sfx_players:
		if p.stream == st and absf(p.pitch_scale - want) < 0.001:
			return true
	return false


func _playing(name: String, want_pitch := 1.0) -> AudioStreamPlayer:
	var st = game.sfx.get(name)
	if st == null:
		return null
	for p in game.sfx_players:
		if p.stream == st and absf(p.pitch_scale - want_pitch) < 0.001:
			return p
	return null


func _burned_cell() -> Vector2i:
	for r in game.board.ROWS:
		for c in game.board.COLS:
			var bb = game.board.grid[r][c]
			if bb != null and bool(bb.get("burn", false)):
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _run() -> void:
	game.probe_lock = true
	await _wait(0.35)
	var SoundMix = load("res://scripts/sound_mix.gd")
	var Settings = root.get_node("Settings")
	var Locale = root.get_node("Locale")
	var orig := {}
	for name in WAVS:
		orig[name] = float(Settings.get_value("snd_" + name))
		Settings.set_value("snd_" + name, 1.0)
	# 1. shipped WAVs + lengths
	for name in WAVS:
		var st = game.sfx.get(name)
		check(st is AudioStreamWAV, "%s is loaded from assets/audio/duat" % name)
		if st is AudioStreamWAV:
			var ln: float = st.get_length()
			check(absf(ln - float(WAVS[name])) < 0.04, "%s length %.2f s (expected %.2f)" % [name, ln, float(WAVS[name])])
	# 2. loop stream + dedicated loop player
	var st_loop: AudioStreamWAV = game.sfx.get("anubis_duat_loop")
	check(st_loop != null and st_loop.loop_mode == AudioStreamWAV.LOOP_FORWARD, "anubis_duat_loop is set to LOOP_FORWARD")
	check(st_loop != null and absf(float(st_loop.loop_end) - float(st_loop.get_length() * st_loop.mix_rate)) < 4.0,
		"loop_end covers the whole 2.0 s stream (loop_end)")
	check(game.duat_loop_player != null and game.duat_loop_player.stream == st_loop, "game_3d builds the dedicated duat loop player")
	check(game.duat_loop_player != null and game.duat_loop_player.bus == "SFX", "duat loop player lives on the SFX bus")
	check(game.duat_loop_player != null and not game.duat_loop_player.playing, "duat loop player stays silent until a burned block exists")
	# 3. SoundMix channels, defaults, labels
	var ids: Array = SoundMix.ids()
	for name in WAVS:
		check(SoundMix.sfx_channel(name) == name, "%s maps to its own channel" % name)
		check(name in ids, "%s is listed in the advanced sound options" % name)
		check(Settings.DEFAULTS.has("snd_" + name) and is_equal_approx(float(Settings.DEFAULTS["snd_" + name]), 1.0),
			"snd_%s defaults to 1.0" % name)
	Settings.set_value("snd_anubis_duat_loop", 0.5)
	check(is_equal_approx(SoundMix.gain("anubis_duat_loop"), 0.5), "anubis_duat_loop gain follows its settings slider")
	Settings.set_value("snd_anubis_duat_loop", 1.0)
	for key in LABELS:
		check(Locale.text_in("en", key) != "" and Locale.text_in("pt_BR", key) != "", "%s has EN and PT labels" % key)

	# 4. in-game flow (Lv.1: 1 burned bottom block)
	_prep()
	await _wait(0.25)
	_charge(1)
	var cutin_before: float = float(game.sfx_last.get("cutin", -1.0))
	var phase_before: float = float(game.sfx_last.get("phase", -1.0))
	var impact_before: float = float(game.sfx_last.get("impact", -1.0))
	game._begin_spell_aim("duat_flames")
	check(game.sfx_last.has("anubis_duat_aim"), "aim plays anubis_duat_aim")
	check(_has_pitch("anubis_duat_aim", 1.0), "aim plays at pitch 1.0")
	var p_aim := _playing("anubis_duat_aim")
	check(p_aim != null and absf(p_aim.volume_db - (-4.0)) < 0.02, "aim plays at -4 dB on the SFX bus (%.2f dB)" % (p_aim.volume_db if p_aim != null else 99.0))
	check(float(game.sfx_last.get("cutin", -1.0)) == cutin_before, "aim no longer plays the cutin placeholder")
	check(is_equal_approx(Engine.time_scale, 0.25), "aim slow-mo starts (0.25x)")
	await _wait(0.05)
	_draw_scales()
	check(game.spells.aiming_spell == "" and game.board.burn_count() == 1, "3-stroke scales cast Duat Flames and burn 1 bottom block (Lv.1)")
	check(game.sfx_last.has("anubis_duat_cast"), "cast plays anubis_duat_cast")
	check(_has_pitch("anubis_duat_cast", 1.0), "cast plays at pitch 1.0")
	var p_cast := _playing("anubis_duat_cast")
	check(p_cast != null and absf(p_cast.volume_db - (-4.0)) < 0.02, "cast plays at -4 dB (%.2f dB)" % (p_cast.volume_db if p_cast != null else 99.0))
	check(float(game.sfx_last.get("phase", -1.0)) == phase_before, "cast no longer plays the phase placeholder")
	var grade_ok: bool = game.sfx_last.has("grade_perfect") or game.sfx_last.has("grade_good") or game.sfx_last.has("grade_nice") or game.sfx_last.has("grade_miss")
	check(grade_ok, "the drawing grade sound still plays on top of the cast sound")
	check(is_equal_approx(Engine.time_scale, 1.0), "aim slow-mo ends after the cast")
	await _wait(0.14)
	check(game.flame_amt > 0.02 and game.flame_amt < 0.95, "flame_amt is rising (%.2f)" % game.flame_amt)
	check(game.duat_loop_player.playing and not game.duat_loop_player.stream_paused, "the loop bed starts with the flame field")
	check(absf(game.duat_loop_player.volume_db - (linear_to_db(maxf(game.flame_amt, 0.0001)) - 11.0)) < 0.02,
		"loop bed follows flame_amt during the 0.625 s fade-in (%.2f dB at amt %.2f)" % [game.duat_loop_player.volume_db, game.flame_amt])
	await _wait(0.80)
	check(game.flame_amt > 0.999, "flame_amt reaches 1.0 (%.3f)" % game.flame_amt)
	check(absf(game.duat_loop_player.volume_db - (-11.0)) < 0.05, "loop bed settles at its -11 dB base (%.2f dB)" % game.duat_loop_player.volume_db)
	# pause freezes the loop bed
	game.paused = true
	await _frames(2)
	check(game.duat_loop_player.stream_paused, "pause freezes the loop bed")
	game.paused = false
	await _frames(2)
	check(game.duat_loop_player.playing and not game.duat_loop_player.stream_paused, "resume plays the loop bed again")
	# slider applies to the loop bed
	Settings.set_value("snd_anubis_duat_loop", 0.5)
	await _frames(2)
	check(absf(game.duat_loop_player.volume_db - (-11.0 + linear_to_db(0.5))) < 0.05,
		"loop bed channel slider 50%% lowers it 6.02 dB (%.2f dB)" % game.duat_loop_player.volume_db)
	Settings.set_value("snd_anubis_duat_loop", 1.0)
	await _frames(2)
	# force a real match on the burned block (horizontal line of 3 through it)
	var burn_cell := _burned_cell()
	check(burn_cell.x >= 0, "a burned block is on the board")
	var bt: int = int(game.board.grid[burn_cell.y][burn_cell.x].t)
	var br: int = burn_cell.y
	var bc: int = burn_cell.x
	var c1: int = bc + 1 if bc <= 3 else bc - 1
	var c2: int = bc + 2 if bc <= 3 else bc - 2
	var n1 = game.board.grid[br][c1]
	var n2 = game.board.grid[br][c2]
	check(n1 != null and n2 != null and n1.s == 0 and n2.s == 0 and String(n1.sp) == "" and String(n2.sp) == "" and n1.fy >= 0.0 and n2.fy >= 0.0,
		"neighbours for the forced line are idle normal blocks")
	n1.t = bt
	n2.t = bt
	var det_before: float = float(game.sfx_last.get("anubis_duat_detonate", -1.0))
	impact_before = float(game.sfx_last.get("impact", -1.0))
	var blast_flags := {"emits": 0, "blasts": 0}
	game.board.blocks_cleared.connect(func(_n: int, _l: int, _p: bool, _c: Vector2, _s: int) -> void:
		blast_flags["emits"] = int(blast_flags["emits"]) + 1
		if game.board.last_duat_blast:
			blast_flags["blasts"] = int(blast_flags["blasts"]) + 1)
	var waited := 0.0
	while float(game.sfx_last.get("anubis_duat_detonate", -1.0)) <= det_before and waited < 4.0:
		await _wait(0.02)
		waited += 0.02
	check(game.sfx_last.has("anubis_duat_detonate") and float(game.sfx_last.get("anubis_duat_detonate", -1.0)) > det_before, "a match on the burned block plays anubis_duat_detonate")
	check(_has_pitch("anubis_duat_detonate", 1.0), "detonate plays at pitch 1.0")
	var p_det := _playing("anubis_duat_detonate")
	check(p_det != null and absf(p_det.volume_db - (-2.0)) < 0.02, "detonate plays at -2 dB (%.2f dB)" % (p_det.volume_db if p_det != null else 99.0))
	check(float(game.sfx_last.get("impact", -1.0)) == impact_before, "the burned-block detonation replaces the generic combo impact sound")
	check(int(blast_flags["blasts"]) >= 1, "the board flags the burned-block clear as a Duat blast (%d emits, %d blasts)" % [int(blast_flags["emits"]), int(blast_flags["blasts"])])
	# the last burned block leaves -> out, loop fades with flame_amt and stops
	var out_before: float = float(game.sfx_last.get("anubis_duat_out", -1.0))
	waited = 0.0
	while game.board.burn_count() > 0 and waited < 5.0:
		await _wait(0.02)
		waited += 0.02
	check(game.board.burn_count() == 0, "the detonated burned block leaves the board")
	waited = 0.0
	while float(game.sfx_last.get("anubis_duat_out", -1.0)) <= out_before and waited < 1.0:
		await _wait(0.01)
		waited += 0.01
	check(game.sfx_last.has("anubis_duat_out") and float(game.sfx_last.get("anubis_duat_out", -1.0)) > out_before, "when the last burned block leaves, out plays")
	check(_has_pitch("anubis_duat_out", 1.0), "out plays at pitch 1.0")
	var p_out := _playing("anubis_duat_out")
	check(p_out != null and absf(p_out.volume_db - (-6.0)) < 0.02, "out plays at -6 dB (%.2f dB)" % (p_out.volume_db if p_out != null else 99.0))
	waited = 0.0
	while game.duat_loop_player.playing and waited < 2.5:
		await _wait(0.02)
		waited += 0.02
	check(not game.duat_loop_player.playing and game.flame_amt <= 0.001, "the loop bed stops when flame_amt reaches 0 (%.3f)" % game.flame_amt)
	var out_time: float = float(game.sfx_last.get("anubis_duat_out", -1.0))
	await _wait(0.25)
	check(float(game.sfx_last.get("anubis_duat_out", -1.0)) == out_time, "out plays only once when the last burned block leaves")
	check(float(game.sfx_last.get("cutin", -1.0)) == cutin_before and float(game.sfx_last.get("phase", -1.0)) == phase_before,
		"no cutin / phase placeholder sound during the whole spell")
	check(game._duat_burn_prev == 0, "burned-block tracking is back to 0")

	# 5. clear sound selection: normal clears keep the generic impact; flagged Duat blasts use the detonate sound
	_prep()
	await _wait(0.2)
	var det0: float = float(game.sfx_last.get("anubis_duat_detonate", -1.0))
	var imp0: float = float(game.sfx_last.get("impact", -1.0))
	game.board.last_duat_blast = false
	game._on_cleared(8, 1, false, Vector2(360, 640), 1)
	check(float(game.sfx_last.get("impact", -1.0)) > imp0, "a normal 8-block clear still plays the generic impact sound")
	check(float(game.sfx_last.get("anubis_duat_detonate", -1.0)) == det0, "a normal clear does not play anubis_duat_detonate")
	var imp1: float = float(game.sfx_last.get("impact", -1.0))
	game.board.last_duat_blast = true
	game._on_cleared(12, 1, false, Vector2(360, 640), 1)
	check(float(game.sfx_last.get("impact", -1.0)) == imp1, "a flagged Duat blast clear silences the generic impact sound")
	check(float(game.sfx_last.get("anubis_duat_detonate", -1.0)) > det0 and _has_pitch("anubis_duat_detonate", 1.0), "a flagged Duat blast clear plays anubis_duat_detonate")
	game.board.last_duat_blast = false

	# 6. a mid-burn reset (demo_reset) stops the loop and plays no out sound
	_prep()
	await _wait(0.2)
	_charge(1)
	game._begin_spell_aim("duat_flames")
	_draw_scales()
	await _wait(0.35)
	check(game.duat_loop_player.playing and game.flame_amt > 0.1 and game.board.burn_count() == 1, "second cast: flames and loop bed are active")
	var out_mid: float = float(game.sfx_last.get("anubis_duat_out", -1.0))
	game.demo_reset(11, 8)
	await _frames(2)
	check(game.board.burn_count() == 0 and game._duat_burn_prev == 0, "demo_reset clears the burned-block tracking")
	check(float(game.sfx_last.get("anubis_duat_out", -1.0)) == out_mid, "demo_reset mid-burn does not play the out sound")
	var waited2 := 0.0
	while game.duat_loop_player.playing and waited2 < 2.0:
		await _wait(0.02)
		waited2 += 0.02
	check(not game.duat_loop_player.playing, "the loop bed stops as the flame field dies after demo_reset")
	check(float(game.sfx_last.get("anubis_duat_out", -1.0)) == out_mid, "no out sound while the reset flames fade")

	# 7. channel slider on a one-shot (aim); clear stale pool streams so the old aim take cannot match
	_prep()
	await _wait(0.2)
	for pl in game.sfx_players:
		pl.stop()
		pl.stream = null
	_charge(1)
	Settings.set_value("snd_anubis_duat_aim", 0.5)
	game._begin_spell_aim("duat_flames")
	var p_aim2 := _playing("anubis_duat_aim")
	check(p_aim2 != null and absf(p_aim2.volume_db - (-4.0 + linear_to_db(0.5))) < 0.02,
		"aim channel slider 50%% lowers the aim sound 6.02 dB (%.2f dB)" % (p_aim2.volume_db if p_aim2 != null else 99.0))
	Settings.set_value("snd_anubis_duat_aim", 1.0)
	game._end_aim_ui()
	for name in WAVS:
		Settings.set_value("snd_" + name, float(orig[name]))

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
