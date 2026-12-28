extends SceneTree
## Boss fight music (scripts/boss_music.gd): the theme of the god being fought takes over from the two beds during the
## fight, loops inside its sound window, and the beds come back after it. Run:
## godot --headless --path . -s res://tests/test_boss_music.gd -- --fresh

const DT := 1.0 / 60.0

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
	create_timer(100.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _game(stage := "", staged := false):
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, stage)
	if staged:
		g.staged = true
		g.process_mode = Node.PROCESS_MODE_DISABLED      # asleep, the way the transition host mounts it
	root.add_child(g)
	g.set_process(false)
	if not staged:
		g.board.set_process(false)
		if g.intro_active:
			g.skip_intro()
		g.spells.next_upgrade_score = 1 << 30
		for k in ["apep", "mummy", "sand", "seal", "ink"]:
			g.set(k + "_timer", 1e9)
	return g


func _ticks(g, s: float) -> void:
	for i in int(ceil(s / DT - 0.0001)):
		g.boss_music.tick(DT, 0.0)


## The volume block of the run with a zero delta: it sets the beds from the theme's mix without advancing the game.
func _beds(g) -> void:
	g._process(0.0)


func _done(g) -> void:
	Engine.time_scale = 1.0
	g.free()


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
	_test_catalog()
	await _test_fight()
	_test_no_theme()
	await _test_staged()
	Engine.time_scale = 1.0
	settings.reset_to_defaults()
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)


func _test_files() -> void:
	var BossMusic = load("res://scripts/boss_music.gd")
	for god in ["ra", "anubis", "set", "isis"]:
		var path := String(BossMusic.THEMES.get(god, ""))
		var st = load(path) if ResourceLoader.exists(path) else null
		check(st is AudioStreamMP3, "%s: the boss theme loads as AudioStreamMP3" % god)
		var lp: Array = BossMusic.LOOP.get(god, [])
		var begin := float(lp[0]) if lp.size() > 0 else -1.0
		var finish := float(lp[1]) if lp.size() > 1 else -1.0
		var inside: bool = st != null and lp.size() == 2 and begin >= 0.0 and begin < finish \
			and finish <= float(st.get_length()) + 0.001
		check(inside, "%s: loop [%.2f, %.2f] is inside the file (%.2f s)" % [god, begin, finish, st.get_length() if st != null else 0.0])


func _test_catalog() -> void:
	var SoundMix = load("res://scripts/sound_mix.gd")
	var ids: Array = SoundMix.ids()
	check("music_boss" in ids and settings.DEFAULTS.has("snd_music_boss")
		and is_equal_approx(float(settings.DEFAULTS["snd_music_boss"]), 1.0)
		and "music_run" in ids and settings.DEFAULTS.has("snd_music_run")
		and is_equal_approx(float(settings.DEFAULTS["snd_music_run"]), 1.0)
		and not settings.DEFAULTS.has("snd_music_tension"),
		"music_boss and music_run are channels of the advanced sound screen with a 1.0 default, with no tension")
	var music_items: Array = []
	for g in SoundMix.groups():
		if g["key"] == "SET_SND_GROUP_MUSIC":
			music_items = g["items"]
	check(music_items.size() == 3 and music_items[0][0] == "music_run" and music_items[1][0] == "music_calm"
		and music_items[2][0] == "music_boss" and music_items[2][1] == "SND_MUSIC_BOSS",
		"music_run, music_calm and music_boss sit in the Music group in that order")


func _test_fight() -> void:
	var BossMusic = load("res://scripts/boss_music.gd")
	var g = _game()
	var p: AudioStreamPlayer = g.boss_music._player
	_beds(g)
	var norm0: float = g.run_music.players[0].volume_db
	var fast0: float = g.run_music.players[1].volume_db
	check(g.boss_music.mix == 0.0 and not p.playing and p.stream == null, "before the fight: no theme is playing")
	g._start_boss("anubis", 0, 4000)
	check(p.playing and p.bus == "Music" and p.stream != null and String(p.stream.resource_path) == String(BossMusic.THEMES["anubis"]),
		"after _start_boss(\"anubis\") the theme of Anubis plays on the Music bus")
	check(absf(p.get_playback_position() - float(BossMusic.LOOP["anubis"][0])) < 1.0,
		"the theme starts at the beginning of its sound (%.2f s)" % p.get_playback_position())
	_ticks(g, 1.0)
	_beds(g)
	check(is_equal_approx(g.boss_music.mix, 1.0), "after 1 s of ticks the theme has taken over (mix %.2f)" % g.boss_music.mix)
	check(g.run_music.players[0].volume_db < -60.0 and g.run_music.players[1].volume_db < -60.0,
		"the run music is under -60 dB (%.1f / %.1f dB)" % [g.run_music.players[0].volume_db, g.run_music.players[1].volume_db])
	var lp: Array = BossMusic.LOOP["anubis"]
	p.seek(float(lp[1]) - 0.01)
	g.boss_music.tick(DT, 0.0)
	await process_frame
	var pos: float = p.get_playback_position()
	check(pos < float(lp[1]) and absf(pos - float(lp[0])) < 1.0,
		"at the loop end the theme goes back to the start of its sound (%.2f s)" % pos)
	var before: float = p.volume_db
	settings.set_value("snd_music_boss", 0.5)
	g.boss_music.tick(DT, 0.0)
	check(absf((p.volume_db - before) - linear_to_db(0.5)) < 0.05,
		"the music_boss channel at 0.5 lowers the theme %.2f dB" % (p.volume_db - before))
	settings.set_value("snd_music_boss", 1.0)
	g.boss_music.stop()
	_ticks(g, 1.0)
	_beds(g)
	check(not p.playing and p.stream == null, "after stop() and 1 s of ticks the player is stopped and the stream freed")
	check(absf(g.run_music.players[0].volume_db - norm0) < 0.01 and absf(g.run_music.players[1].volume_db - fast0) < 0.01,
		"the run music is back at its level (%.1f / %.1f dB)" % [g.run_music.players[0].volume_db, g.run_music.players[1].volume_db])
	_done(g)


func _test_no_theme() -> void:
	var g = _game()
	g._start_boss("horus", 0, 4000)
	_ticks(g, 1.0)
	_beds(g)
	check(g.boss_music.mix == 0.0 and not g.boss_music._player.playing and g.boss_music._player.stream == null,
		"a god without a theme (horus) leaves the mix at 0 and the beds in place")
	_done(g)


func _test_staged() -> void:
	var g = _game("ra_trial", true)
	var guard := 0
	while guard < 1500 and not g.is_built:
		guard += 1
		await process_frame
	g.board.set_process(false)
	check(g.is_built and g.boss != null and g.boss.id == "anubis", "staged: Ra's Trial builds its boss fight behind the loading")
	check(g.staged and not g.boss_music._player.playing and g.boss_music.mix == 0.0
		and not g.run_music.players[0].playing and not g.run_music.players[1].playing,
		"staged: the boss theme does not play before enter_play")
	g.enter_play()
	g.set_process(false)      # enter_play wakes the run; the checks read it without letting it process
	g.board.set_process(false)
	var guard_play := 0
	while guard_play < 120 and String(g.run_music.song) == "":
		g.run_music.tick(0.0, 0.0, 0.0, false, 0.0)
		await process_frame
		guard_play += 1
	check(g.boss_music._player.playing and String(g.boss_music._player.stream.resource_path) == "res://assets/audio/themes/boss_anubis.mp3",
		"enter_play starts the boss theme with the beds")
	check(String(g.run_music.song) != "" and (g.run_music.players[0].playing or g.run_music.players[1].playing),
		"enter_play starts the run music too")
	_done(g)
