extends SceneTree
## Anubis combo vocalization integration (creator's pick 2026-12-20, round 3: A "Uivo do Lobo" + B "Uivo do Guardiao",
## each with 50% chance on every play).
## Headless: godot --headless --path . -s res://tests/test_anubis_voice.gd -- --fresh
## Checks the 2 shipped WAVs (assets/audio/gods/anubis, both <= 0.8 s), the voice_anubis channel / Settings default,
## and `game_3d._god_voice`: only from chain 4, dedicated player on the SFX bus at GOD_VOICE_DB + channel dB,
## equal 50/50 pick between the two howls (200 plays), no overlap while playing, channel slider applies.

const WAV_A := "res://assets/audio/gods/anubis/Anubis-Uivo-do-Lobo.wav"
const WAV_B := "res://assets/audio/gods/anubis/Anubis-Uivo-do-Guardiao.wav"
const DUR_A := 0.770
const DUR_B := 0.791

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
	create_timer(70.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_anubis_voice")
		quit(2))
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _path_of(st: AudioStream) -> String:
	return st.resource_path if st != null else ""


func _run() -> void:
	game.probe_lock = true
	await _wait(0.35)
	var SoundMix = load("res://scripts/sound_mix.gd")
	var Settings = root.get_node("Settings")
	var orig_slider: float = float(Settings.get_value("snd_voice_anubis"))
	Settings.set_value("snd_voice_anubis", 1.0)

	# 1. shipped WAVs (<= 0.8 s) and ordered variants
	check(ResourceLoader.exists(WAV_A) and ResourceLoader.exists(WAV_B), "the two Anubis howl WAVs exist in assets/audio/gods/anubis")
	check(game.god_voice_streams.size() == 2, "game_3d loads the 2 approved howl variants (%d)" % game.god_voice_streams.size())
	var sa: AudioStream = game.god_voice_streams[0] if game.god_voice_streams.size() > 0 else null
	var sb: AudioStream = game.god_voice_streams[1] if game.god_voice_streams.size() > 1 else null
	check(sa is AudioStreamWAV and sb is AudioStreamWAV, "both variants are AudioStreamWAV")
	check(_path_of(sa) == WAV_A and _path_of(sb) == WAV_B, "variants are Uivo do Lobo then Uivo do Guardiao")
	if sa != null and sb != null:
		check(absf(sa.get_length() - DUR_A) < 0.02, "Uivo do Lobo length %.3f s (expected %.3f)" % [sa.get_length(), DUR_A])
		check(absf(sb.get_length() - DUR_B) < 0.02, "Uivo do Guardiao length %.3f s (expected %.3f)" % [sb.get_length(), DUR_B])
		check(sa.get_length() <= 0.8 and sb.get_length() <= 0.8, "both howls are <= 0.8 s (%.3f / %.3f)" % [sa.get_length(), sb.get_length()])
	check(game.god_voice_player != null and game.god_voice_player.stream == sa, "the dedicated god voice player starts on the first variant")
	check(game.god_voice_player.bus == "SFX", "god voice player is on the SFX bus")

	# 2. catalog / channel / slider
	check(SoundMix.voice_channel("anubis") == "voice_anubis" and ("voice_anubis" in SoundMix.ids()), "voice_anubis channel is in the advanced sound options")
	check(Settings.DEFAULTS.has("snd_voice_anubis") and is_equal_approx(float(Settings.DEFAULTS["snd_voice_anubis"]), 1.0), "snd_voice_anubis defaults to 1.0")
	var vdef = SoundMix.CHARACTER_VOICES.get("anubis")
	check(vdef is Array and (vdef as Array).size() == 2 and String(vdef[0]) == WAV_A and String(vdef[1]) == WAV_B,
		"CHARACTER_VOICES[\"anubis\"] lists the two howls")
	check(absf(game.god_voice_player.volume_db - (game.GOD_VOICE_DB + SoundMix.db("voice_anubis"))) < 0.01,
		"player volume = GOD_VOICE_DB + voice_anubis channel (%.2f dB)" % game.god_voice_player.volume_db)

	# 3. chain >= 4 only, no overlap
	game.god_voice_player.stop()
	game.god_voice_player.stream = sa
	for lvl in [1, 2, 3]:
		game._god_voice(lvl)
	check(not game.god_voice_player.playing and game.god_voice_player.stream == sa, "chains 1-3 do not play the Anubis voice")
	game._god_voice(4)
	check(game.god_voice_player.playing, "chain 4 plays the Anubis voice")
	check(_path_of(game.god_voice_player.stream) in [WAV_A, WAV_B], "the played stream is one of the two approved howls")
	var first_stream: AudioStream = game.god_voice_player.stream
	game._god_voice(5)
	check(game.god_voice_player.playing and game.god_voice_player.stream == first_stream, "chain 5 while the howl is still playing does not retrigger or swap it")

	# 4. 50/50 chance on every play (200 plays)
	var counts := {WAV_A: 0, WAV_B: 0}
	for i in 200:
		game.god_voice_player.stop()
		game.god_voice_player.stream = null
		game._god_voice(4)
		var pth := _path_of(game.god_voice_player.stream)
		counts[pth] = int(counts.get(pth, 0)) + 1
	var ca: int = int(counts.get(WAV_A, 0))
	var cb: int = int(counts.get(WAV_B, 0))
	check(ca + cb == 200 and ca >= 65 and cb >= 65, "200 plays: Uivo do Lobo %d / Uivo do Guardiao %d (~50/50)" % [ca, cb])
	check(ca >= 65 and ca <= 135, "Uivo do Lobo picked near half the time (%d/200, expected 100)" % ca)

	# 5. channel slider applies at playback
	game.god_voice_player.stop()
	Settings.set_value("snd_voice_anubis", 0.5)
	game._god_voice(4)
	check(absf(game.god_voice_player.volume_db - (game.GOD_VOICE_DB + linear_to_db(0.5))) < 0.01,
		"voice_anubis slider 50%% lowers the howl 6.02 dB (%.2f dB)" % game.god_voice_player.volume_db)
	game.god_voice_player.stop()
	Settings.set_value("snd_voice_anubis", orig_slider)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
