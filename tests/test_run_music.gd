extends SceneTree
## Run music (scripts/run_music.gd): songs drawn at random alternate day and night, and the music turns the sky.
## Run: godot --headless --path . -s res://tests/test_run_music.gd -- --fresh

const DT := 1.0 / 60.0
const RunState = preload("res://scripts/run_state.gd")

var passes := 0
var fails := 0
var save
var settings


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(180.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run_music():
	var m = load("res://scripts/run_music.gd").new()
	m.free_clock = true
	root.add_child(m)
	return m


func _game():
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.spells.next_upgrade_score = 1 << 30
	for k in ["apep", "mummy", "sand", "seal", "ink"]:
		g.set(k + "_timer", 1e9)
	g.run_music.free_clock = true
	return g


func _done(g) -> void:
	Engine.time_scale = 1.0
	g.free()


func _wait_song(m, id := "") -> void:
	var guard := 0
	while guard < 400:
		if id == "" and String(m.song) != "":
			return
		if id != "" and String(m.song) == id:
			return
		m.tick(0.0, 0.0, 0.0, false, 0.0)
		await process_frame
		guard += 1


func _play_song(m, id: String, at := -1.0) -> void:
	m.play_song(id, at)
	await _wait_song(m, id)


func _advance(m, seconds: float, danger := 0.0, boss_on := false, boss_mix := 0.0, dt := 0.05, frames := false) -> void:
	var n: int = maxi(1, int(ceil(seconds / dt - 0.0001)))
	for i in n:
		m.tick(dt, 0.0, danger, boss_on, boss_mix)
		if frames:
			await process_frame


func _wait_next_ready(m) -> void:
	var guard := 0
	while guard < 400:
		var nid: String = String(m._next_id)
		if nid == "" or bool(m._is_ready(nid)):
			return
		m.tick(0.0, 0.0, 0.0, false, 0.0)
		await process_frame
		guard += 1


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()
	save.clear_all_runs()
	settings = root.get_node("Settings")
	settings.reset_to_defaults()
	Engine.time_scale = 1.0
	_test_files()
	_test_periods()
	await _test_normal_stream()
	await _test_restart_night()
	await _test_streams()
	await _test_pools()
	await _test_rng()
	await _test_sky()
	await _test_danger()
	await _test_calm()
	await _test_boss()
	await _test_resume()
	await _test_sliders()
	settings.reset_to_defaults()
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)


func _test_files() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	for raw in RunMusic.SONGS:
		var id: String = String(raw)
		var d: Dictionary = RunMusic.SONGS[id]
		var path: String = String(d["file"])
		var fpath: String = String(d["fast"])
		var st: Resource = load(path) if ResourceLoader.exists(path) else null
		var fst: Resource = load(fpath) if ResourceLoader.exists(fpath) else null
		check(st is AudioStream and fst is AudioStream, "%s: the normal and fast files load" % id)
		if st == null or fst == null:
			continue
		var window: Array = d["sound"]
		var begin: float = float(window[0])
		var finish: float = float(window[1])
		var normal_len: float = (st as AudioStream).get_length()
		var fast_len: float = (fst as AudioStream).get_length()
		if id == "calm":
			check(begin >= 0.0 and begin < finish and absf(finish / normal_len - round(finish / normal_len)) < 0.001,
				"calm: sound [%.2f, %.2f] is %d whole loops of the file (%.2f s)" % [begin, finish, roundi(finish / normal_len), normal_len])
		else:
			check(begin >= 0.0 and begin < finish and finish <= normal_len + 0.001,
				"%s: sound [%.2f, %.2f] inside the file (%.2f s)" % [id, begin, finish, normal_len])
		check(absf(fast_len - normal_len / RunMusic.FAST) <= 0.2,
			"%s: fast length %.2f s ~ normal / %.2f (%.2f s)" % [id, fast_len, RunMusic.FAST, normal_len / RunMusic.FAST])
		if id == "calm":
			check(st is AudioStreamWAV and fst is AudioStreamWAV, "calm: both files are WAVs")
		else:
			check(st is AudioStreamMP3 and fst is AudioStreamMP3, "%s: both files are MP3s" % id)


func _test_normal_stream() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	var m = _run_music()
	for raw in RunMusic.SONGS:
		var id: String = String(raw)
		await _play_song(m, id)
		var path: String = String(RunMusic.SONGS[id]["file"])
		var st = m._streams.get(path, null)
		var p0: AudioStreamPlayer = m.players[0]
		check(st != null and p0.stream == st and p0.playing,
			"%s: the normal player has its file stream and plays" % id)
	m.free()


func _test_restart_night() -> void:
	var m = _run_music()
	m.restart(true)
	check(m.night == true, "restart(true) turns night on at once, before the song loads")
	m.restart(false)
	check(m.night == false, "restart(false) turns night off at once, before the song loads")
	await _wait_song(m)
	check(m.night == false, "the day song keeps night off")
	m.free()


func _test_streams() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	var m = _run_music()
	await _play_song(m, "waters_day", 160.65 - 2.0)
	await _wait_next_ready(m)
	for i in 4:
		m.restart(i % 2 == 1)
		await _wait_song(m)
		var id: String = String(m.song)
		var win: Array = RunMusic.SONGS[id]["sound"]
		var finish: float = float(win[1])
		_advance(m, maxf(0.0, finish - 10.0 - float(m.pos)), 0.0, false, 0.0, 1.0, false)
		await _wait_next_ready(m)
		var songs := {}
		for raw in m._streams.keys():
			var path: String = String(raw)
			for raw_id in RunMusic.SONGS:
				var sid: String = String(raw_id)
				var d: Dictionary = RunMusic.SONGS[sid]
				if path == String(d["file"]) or path == String(d["fast"]):
					songs[sid] = true
		check(songs.size() <= 2,
			"restart %d: _streams holds at most two songs after its loads (%d)" % [i, songs.size()])
	m.free()


func _test_periods() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	var songs: Dictionary = RunMusic.SONGS
	var day_pool: Array = RunMusic.DAY_POOL
	var night_pool: Array = RunMusic.NIGHT_POOL
	for raw in songs:
		var song_id: String = String(raw)
		var d: Dictionary = songs[song_id]
		var period: String = String(d["period"])
		check(period == "day" or period == "night" or period == "both", "%s: period is day, night or both" % song_id)
		if period == "day":
			check(song_id in day_pool, "%s: day song is in DAY_POOL" % song_id)
			check(not (song_id in night_pool), "%s: day song is not in NIGHT_POOL" % song_id)
		elif period == "night":
			check(song_id in night_pool, "%s: night song is in NIGHT_POOL" % song_id)
			check(not (song_id in day_pool), "%s: night song is not in DAY_POOL" % song_id)
		else:
			check((song_id in day_pool) and (song_id in night_pool), "%s: both song is in both pools" % song_id)
		if song_id.ends_with("_night"):
			check(period == "night", "%s: _night suffix means period night" % song_id)
	for raw in day_pool:
		var day_id: String = String(raw)
		check(songs.has(day_id), "%s: DAY_POOL id is in SONGS" % day_id)
		check(day_pool.count(day_id) == 1, "%s: DAY_POOL id appears once" % day_id)
	for raw in night_pool:
		var night_id: String = String(raw)
		check(songs.has(night_id), "%s: NIGHT_POOL id is in SONGS" % night_id)
		check(night_pool.count(night_id) == 1, "%s: NIGHT_POOL id appears once" % night_id)
	check(day_pool.size() == 17, "DAY_POOL has 17 ids")
	check(night_pool.size() == 18, "NIGHT_POOL has 18 ids")


func _test_pools() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	var m = _run_music()
	m._rng.seed = 1
	var seen := {"day": {}, "night": {}}
	var last_same := {"day": "", "night": ""}
	var prev := ""
	var bad: Array = []
	for i in 300:
		var want_night: bool = i % 2 == 1
		var period: String = "night" if want_night else "day"
		m.restart(want_night)
		await _wait_song(m)
		var id: String = String(m.song)
		var pool: Array = RunMusic.DAY_POOL if period == "day" else RunMusic.NIGHT_POOL
		if not (id in pool):
			bad.append("pool %s %s" % [period, id])
		if id == prev:
			bad.append("repeat %s" % id)
		if id == String(last_same[period]):
			bad.append("same period %s" % id)
		seen[period][id] = true
		prev = id
		last_same[period] = id
	check(bad.is_empty(), "300 draws stay in each pool and never repeat the song or the last of that period %s" % str(bad.slice(0, 4)))
	for raw in RunMusic.DAY_POOL:
		check(bool(seen["day"].has(String(raw))), "day pool draws %s" % String(raw))
	for raw in RunMusic.NIGHT_POOL:
		check(bool(seen["night"].has(String(raw))), "night pool draws %s" % String(raw))
	m.free()


func _test_rng() -> void:
	var g = _game()
	var rel_seed: int = g.rng_relics.seed
	var rel_state: int = g.rng_relics.state
	var board_seed: int = g.board.rng.seed
	var board_state: int = g.board.rng.state
	var coin_seed: int = g.rng_coins.seed
	var coin_state: int = g.rng_coins.state
	var curse_seed: int = g.rng_curses.seed
	var curse_state: int = g.rng_curses.state
	g.run_music.restart(false)
	await _wait_song(g.run_music)
	g.run_music.restart(true)
	await _wait_song(g.run_music)
	g.run_music.restart(false)
	await _wait_song(g.run_music)
	check(g.rng_relics.seed == rel_seed and g.rng_relics.state == rel_state
		and g.board.rng.seed == board_seed and g.board.rng.state == board_state
		and g.rng_coins.seed == coin_seed and g.rng_coins.state == coin_state
		and g.rng_curses.seed == curse_seed and g.rng_curses.state == curse_state,
		"three song draws leave the run's random generators untouched")
	_done(g)


func _test_sky() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	var g = _game()
	g.hour = 0.0
	g.sky_night = false
	var m = g.run_music
	await _play_song(m, "waters_day", 160.65 - 2.0)
	check(m.night == false and String(m.song) == "waters_day", "a day song starts near its end")
	await _advance(m, 2.05, 0.0, false, 0.0, 0.05, true)
	check(String(m.song) == "" and m.gap > 0.0 and m.night == false, "the day song ended: the gap is running")
	g._process(0.0)
	check(not g.sky_night and absf(g.hour) < 0.001, "in the gap the sky is still day")
	await _advance(m, 2.85, 0.0, false, 0.0, 0.05, true)
	check(String(m.song) == "" and m.gap > 0.0 and m.night == false, "at 2.9 s of the gap: still no song and still day")
	g._process(0.0)
	check(not g.sky_night and absf(g.hour) < 0.001, "the sky is still day at 2.9 s")
	await _wait_next_ready(m)
	await _advance(m, 0.15, 0.0, false, 0.0, 0.05, true)
	check(String(m.song) != "" and m.night == true, "after the 3 s gap a night song plays")
	check(String(m.song) in RunMusic.NIGHT_POOL, "the song after the day gap is from the night pool (%s)" % m.song)
	g._process(0.0)
	check(g.sky_night == true, "the sky turns to night with the night song")
	check(g.sky_tween != null, "a tween moves the hour")
	if g.sky_tween != null:
		g.sky_tween.custom_step(2.6)
	check(g.hour > 0.99, "the hour reaches 1 after the 2.5 s tween (%.2f)" % g.hour)
	var nid: String = String(m.song)
	var nd: Dictionary = RunMusic.SONGS[nid]
	var nwin: Array = nd["sound"]
	var nend: float = float(nwin[1])
	await _play_song(m, nid, nend - 2.0)
	check(m.night == true, "a night song is near its end")
	await _advance(m, 2.05, 0.0, false, 0.0, 0.05, true)
	check(String(m.song) == "" and m.gap > 0.0 and m.night == true, "the night song ended: the gap is running")
	g._process(0.0)
	check(g.sky_night == true and g.hour > 0.99, "the sky stays night during the gap")
	await _advance(m, 2.85, 0.0, false, 0.0, 0.05, true)
	check(String(m.song) == "" and m.night == true, "at 2.9 s of the night gap: still night")
	await _wait_next_ready(m)
	await _advance(m, 0.15, 0.0, false, 0.0, 0.05, true)
	check(String(m.song) != "" and m.night == false, "after the 3 s gap a day song plays")
	check(String(m.song) in RunMusic.DAY_POOL, "the song after the night gap is from the day pool (%s)" % m.song)
	g._process(0.0)
	check(g.sky_night == false, "the sky dawns with the day song")
	if g.sky_tween != null:
		g.sky_tween.custom_step(2.6)
	check(g.hour < 0.01, "the hour reaches 0 after the tween (%.2f)" % g.hour)
	g.paused = true
	await _play_song(m, "waters_day", 160.65 - 2.0)
	await _advance(m, 2.05, 0.0, false, 0.0, 0.05, true)
	await _advance(m, 2.85, 0.0, false, 0.0, 0.05, true)
	await _wait_next_ready(m)
	await _advance(m, 0.15, 0.0, false, 0.0, 0.05, true)
	check(m.night == true and String(m.song) != "", "paused, the music still turns to its night song")
	g._process(0.0)
	check(not g.sky_night and g.hour < 0.01, "a paused run does not move the sky")
	g.paused = false
	g._process(0.0)
	check(g.sky_night == true, "unpaused, the sky follows the music")
	if g.sky_tween != null:
		g.sky_tween.custom_step(2.6)
	check(g.hour > 0.99, "and reaches night after the tween")
	_done(g)


func _test_danger() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	var m = _run_music()
	await _play_song(m, "waters_day", 20.0)
	check(absf(m.pos - 20.0) < 0.01, "the day song starts at 20 s (%.2f)" % m.pos)
	m.tick(0.05, 0.0, 0.6, false, 0.0)
	await process_frame
	check(bool(m.info()["fast"]) == true and m.players[1].playing, "danger on: the fast player plays")
	var p1: AudioStreamPlayer = m.players[1]
	var want_pos: float = m.pos / RunMusic.FAST
	check(absf(p1.get_playback_position() - want_pos) < 1.0,
		"the fast player starts at pos / 1.35 (%.2f vs %.2f)" % [p1.get_playback_position(), want_pos])
	check(m.speed_mix > 0.0 and m.speed_mix < 1.0, "the crossfade to fast is in progress (%.2f)" % m.speed_mix)
	m.tick(0.05, 0.0, 0.3, false, 0.0)
	check(bool(m.info()["fast"]) == true, "danger between OFF and ON keeps the fast song")
	_advance(m, 0.3, 0.6, false, 0.0, 0.05, false)
	var p0: AudioStreamPlayer = m.players[0]
	check(not p0.playing and m.speed_mix >= 0.999, "after SPEED_FADE the normal player is stopped")
	var before: float = m.pos
	_advance(m, 1.0, 0.6, false, 0.0, 0.05, false)
	check(absf((m.pos - before) - RunMusic.FAST) < 0.02, "the clock runs 1.35x while fast (%.3f s in 1 s)" % (m.pos - before))
	m.tick(0.05, 0.0, 0.04, false, 0.0)
	await process_frame
	check(bool(m.info()["fast"]) == false and p0.playing, "under DANGER_OFF the normal player comes back")
	check(absf(p0.get_playback_position() - m.pos) < 1.0,
		"the normal player starts at pos (%.2f vs %.2f)" % [p0.get_playback_position(), m.pos])
	_advance(m, 0.3, 0.04, false, 0.0, 0.05, false)
	check(not p1.playing and m.speed_mix <= 0.001, "after SPEED_FADE the fast player is stopped")
	m.tick(0.0, 0.0, 0.0, false, 0.0)
	await _play_song(m, "waters_day", 160.65 - RunMusic.FAST)
	_advance(m, 0.95, 0.6, false, 0.0, 0.05, false)
	check(String(m.song) == "waters_day" and m.gap == 0.0, "with danger the last 1.35 s are not over at 0.95 s")
	_advance(m, 0.15, 0.6, false, 0.0, 0.05, false)
	check(String(m.song) == "" and m.gap > 2.5, "the song ends after 1.0 s of fast play (not 1.35 s)")
	m.tick(0.0, 0.0, 0.0, false, 0.0)
	await _play_song(m, "waters_day", 160.65 - RunMusic.FAST)
	_advance(m, 1.1, 0.0, false, 0.0, 0.05, false)
	check(String(m.song) == "waters_day", "without danger the same stretch lasts longer than 1.1 s")
	m.free()


func _test_calm() -> void:
	var m = _run_music()
	await _play_song(m, "calm")
	check(String(m.song) == "calm" and m.gap == 0.0, "calm starts")
	var w: AudioStream = m.players[0].stream
	check(w is AudioStreamWAV, "calm uses its WAV")
	if w is AudioStreamWAV:
		var wav: AudioStreamWAV = w as AudioStreamWAV
		check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_begin == 0
			and wav.loop_end == int(round(wav.get_length() * float(wav.mix_rate))),
			"calm loops the whole wav (loop_end %d)" % wav.loop_end)
	_advance(m, 23.0, 0.0, false, 0.0, 0.5, false)
	check(String(m.song) == "calm" and absf(m.pos - 23.0) < 0.01, "calm keeps playing past its first loop (%.2f s)" % m.pos)
	_advance(m, 136.5, 0.0, false, 0.0, 0.5, false)
	check(String(m.song) == "calm" and m.pos < 160.0, "calm still plays just before 160 s (%.2f s)" % m.pos)
	_advance(m, 0.5, 0.0, false, 0.0, 0.5, false)
	check(String(m.song) == "" and m.gap > 0.0, "calm ends at 160 s")
	var p0: AudioStreamPlayer = m.players[0]
	check(not p0.playing and p0.stream == null, "the calm stream is dropped at its end")
	m.free()


func _test_boss() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	var m = _run_music()
	await _play_song(m, "waters_night", 10.0)
	check(String(m.song) == "waters_night" and m.night == true, "a night song starts at 10 s")
	var old: String = String(m.song)
	var at: float = m.pos
	_advance(m, 1.0, 0.0, true, 0.2)
	check(bool(m.info()["held"]) == true and String(m.song) == old and absf(m.pos - at) < 0.0001 and m.night == true,
		"boss on: held, clock frozen, period unchanged")
	m.tick(DT, 0.0, 0.0, true, 1.0)
	await process_frame
	var p0: AudioStreamPlayer = m.players[0]
	var p1: AudioStreamPlayer = m.players[1]
	check(not p0.playing and not p1.playing, "at boss mix 1 the song stops")
	check(bool(m.info()["held"]) == true and m.night == true, "still held, still the same period")
	m.tick(DT, 0.0, 0.0, false, 1.0)
	await _wait_song(m)
	check(bool(m.info()["held"]) == false and m.night == true and String(m.song) != old and String(m.song) in RunMusic.NIGHT_POOL,
		"after the fight another night song is drawn (%s -> %s)" % [old, m.song])
	var d: Dictionary = RunMusic.SONGS[String(m.song)]
	var w: Array = d["sound"]
	var begin: float = float(w[0])
	check(absf(m.pos - begin) < 0.5, "the fight's song starts from its beginning (%.2f, begin %.2f)" % [m.pos, begin])
	check(p0.playing or p1.playing, "and it plays")
	await _play_song(m, "waters_day", 10.0)
	var before: float = m.pos
	_advance(m, 1.0, 0.0, false, 0.0)
	check(String(m.song) == "waters_day" and absf((m.pos - before) - 1.0) < 0.05 and bool(m.info()["held"]) == false,
		"a boss without a theme leaves the song alone")
	m.free()


func _test_resume() -> void:
	var RunMusic = load("res://scripts/run_music.gd")
	for raw in [[1.0, true, RunMusic.NIGHT_POOL], [0.33, false, RunMusic.DAY_POOL]]:
		var hour_in: float = float(raw[0])
		var want_night: bool = bool(raw[1])
		var pool: Array = raw[2]
		var g = _game()
		g.hour = hour_in
		g.phase = 3
		g.score = 1200
		var saved: Dictionary = RunState.serialize(g)
		_done(g)
		await process_frame
		var g2 = load("res://scripts/game_3d.gd").new("ra", false, saved)
		root.add_child(g2)
		g2.set_process(false)
		g2.board.set_process(false)
		if g2.intro_active:
			g2.skip_intro()
		g2.run_music.free_clock = true
		await _wait_song(g2.run_music)
		var want_hour: float = 1.0 if hour_in >= 0.5 else 0.0
		check(absf(g2.hour - want_hour) < 0.001, "saved hour %.2f comes back at %.1f (%.2f)" % [hour_in, want_hour, g2.hour])
		check(g2.run_music.night == want_night and String(g2.run_music.song) in pool,
			"saved hour %.2f resumes with a %s song (%s)" % [hour_in, "night" if want_night else "day", g2.run_music.song])
		_done(g2)
		await process_frame


func _test_sliders() -> void:
	var m = _run_music()
	await _play_song(m, "waters_day")
	m.tick(0.0, 0.0, 0.0, false, 0.0)
	var p0: AudioStreamPlayer = m.players[0]
	var base_run: float = p0.volume_db
	settings.set_value("snd_music_run", 0.5)
	m.tick(0.0, 0.0, 0.0, false, 0.0)
	check(absf((p0.volume_db - base_run) - linear_to_db(0.5)) < 0.01,
		"music_run slider 50%% moves the song %.2f dB" % (p0.volume_db - base_run))
	settings.set_value("snd_music_run", 1.0)
	await _play_song(m, "calm")
	m.tick(0.0, 0.0, 0.0, false, 0.0)
	var base_calm: float = p0.volume_db
	settings.set_value("snd_music_calm", 0.5)
	m.tick(0.0, 0.0, 0.0, false, 0.0)
	check(absf((p0.volume_db - base_calm) - linear_to_db(0.5)) < 0.01,
		"music_calm slider 50%% moves the song %.2f dB" % (p0.volume_db - base_calm))
	settings.set_value("snd_music_calm", 1.0)
	m.free()
