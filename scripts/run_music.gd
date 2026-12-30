extends Node
## Background music of a run (creator, 2026-12-28): songs drawn at random alternate between day and night, and the music,
## not the phase, turns the sky. A day song plays once; GAP seconds after it ends a night song starts and the sky turns to
## night; GAP seconds after that night song ends the sky dawns and a day song starts again.

const SoundMix = preload("res://scripts/sound_mix.gd")

## sound: s where each song begins and where its last note fades under -40 dB, so that the GAP is heard as 3 s.
const SONGS := {
	"waters_day": {
		"file": "res://assets/audio/ambience/nile_waters_day.mp3",
		"fast": "res://assets/audio/ambience/nile_waters_day_fast.mp3",
		"sound": [0.0, 160.65], "period": "day",
	},
	"mirage_day": {
		"file": "res://assets/audio/ambience/nile_mirage_day.mp3",
		"fast": "res://assets/audio/ambience/nile_mirage_day_fast.mp3",
		"sound": [0.0, 164.07], "period": "day",
	},
	"waters_night": {
		"file": "res://assets/audio/ambience/nile_waters_night.mp3",
		"fast": "res://assets/audio/ambience/nile_waters_night_fast.mp3",
		"sound": [0.0, 165.86], "period": "night",
	},
	"nightfall": {
		"file": "res://assets/audio/ambience/nile_nightfall_night.mp3",
		"fast": "res://assets/audio/ambience/nile_nightfall_night_fast.mp3",
		"sound": [0.31, 161.0], "period": "night",
	},
	"submerged": {
		"file": "res://assets/audio/ambience/submerged_trial.mp3",
		"fast": "res://assets/audio/ambience/submerged_trial_fast.mp3",
		"sound": [0.0, 222.8], "period": "both",
	},
	"ancient_reed": {
		"file": "res://assets/audio/ambience/ancient_reed.mp3",
		"fast": "res://assets/audio/ambience/ancient_reed_fast.mp3",
		"sound": [0.05, 193.93], "period": "both",
	},
	"bamboo_grove": {
		"file": "res://assets/audio/ambience/bamboo_grove.mp3",
		"fast": "res://assets/audio/ambience/bamboo_grove_fast.mp3",
		"sound": [0.25, 120.06], "period": "both",
	},
	"cosmic_phantasmagoria": {
		"file": "res://assets/audio/ambience/cosmic_phantasmagoria.mp3",
		"fast": "res://assets/audio/ambience/cosmic_phantasmagoria_fast.mp3",
		"sound": [0.27, 299.16], "period": "both",
	},
	"cosmic_phantasmagoria_night": {
		"file": "res://assets/audio/ambience/cosmic_phantasmagoria_night.mp3",
		"fast": "res://assets/audio/ambience/cosmic_phantasmagoria_night_fast.mp3",
		"sound": [2.05, 271.69], "period": "night",
	},
	"hallucinogenic_nile": {
		"file": "res://assets/audio/ambience/hallucinogenic_nile.mp3",
		"fast": "res://assets/audio/ambience/hallucinogenic_nile_fast.mp3",
		"sound": [0.1, 175.97], "period": "both",
	},
	"layali_el_hawa": {
		"file": "res://assets/audio/ambience/layali_el_hawa.mp3",
		"fast": "res://assets/audio/ambience/layali_el_hawa_fast.mp3",
		"sound": [0.26, 192.35], "period": "both",
	},
	"nile_underworld": {
		"file": "res://assets/audio/ambience/nile_underworld.mp3",
		"fast": "res://assets/audio/ambience/nile_underworld_fast.mp3",
		"sound": [0.41, 227.93], "period": "both",
	},
	"nile_underworld_night": {
		"file": "res://assets/audio/ambience/nile_underworld_night.mp3",
		"fast": "res://assets/audio/ambience/nile_underworld_night_fast.mp3",
		"sound": [0.0, 228.35], "period": "night",
	},
	"pharaohs_cadence": {
		"file": "res://assets/audio/ambience/pharaohs_cadence.mp3",
		"fast": "res://assets/audio/ambience/pharaohs_cadence_fast.mp3",
		"sound": [0.62, 228.66], "period": "both",
	},
	"pharaonic_fury": {
		"file": "res://assets/audio/ambience/pharaonic_fury.mp3",
		"fast": "res://assets/audio/ambience/pharaonic_fury_fast.mp3",
		"sound": [2.92, 278.09], "period": "both",
	},
	"primal_rite": {
		"file": "res://assets/audio/ambience/primal_rite.mp3",
		"fast": "res://assets/audio/ambience/primal_rite_fast.mp3",
		"sound": [0.0, 200.58], "period": "both",
	},
	"rainforest_rites": {
		"file": "res://assets/audio/ambience/rainforest_rites.mp3",
		"fast": "res://assets/audio/ambience/rainforest_rites_fast.mp3",
		"sound": [1.01, 194.1], "period": "both",
	},
	"ritual_chamber": {
		"file": "res://assets/audio/ambience/ritual_chamber.mp3",
		"fast": "res://assets/audio/ambience/ritual_chamber_fast.mp3",
		"sound": [0.17, 210.92], "period": "both",
	},
	"sands_of_strife": {
		"file": "res://assets/audio/ambience/sands_of_strife.mp3",
		"fast": "res://assets/audio/ambience/sands_of_strife_fast.mp3",
		"sound": [0.0, 238.91], "period": "both",
	},
	"tropic_trance": {
		"file": "res://assets/audio/ambience/tropic_trance.mp3",
		"fast": "res://assets/audio/ambience/tropic_trance_fast.mp3",
		"sound": [0.08, 142.67], "period": "both",
	},
	"calm": {
		"file": "res://assets/audio/duat/music_calm.wav",
		"fast": "res://assets/audio/duat/music_calm_fast.wav",
		"sound": [0.0, 160.0], "period": "day",
	},
}
const DAY_POOL := [
	"waters_day", "mirage_day", "submerged", "calm",
	"ancient_reed", "bamboo_grove", "cosmic_phantasmagoria", "hallucinogenic_nile",
	"layali_el_hawa", "nile_underworld", "pharaohs_cadence", "pharaonic_fury",
	"primal_rite", "rainforest_rites", "ritual_chamber", "sands_of_strife",
	"tropic_trance",
]
const NIGHT_POOL := [
	"waters_night", "nightfall", "submerged",
	"ancient_reed", "bamboo_grove", "cosmic_phantasmagoria", "cosmic_phantasmagoria_night",
	"hallucinogenic_nile", "layali_el_hawa", "nile_underworld", "nile_underworld_night",
	"pharaohs_cadence", "pharaonic_fury", "primal_rite", "rainforest_rites",
	"ritual_chamber", "sands_of_strife", "tropic_trance",
]
const GAP := 3.0
const FAST := 1.35
const VOLUME := -9.0
const SPEED_FADE := 0.25
const DANGER_ON := 0.5
const DANGER_OFF := 0.05
const LOOKAHEAD := 15.0        # s: the next song is drawn and requested when the current one starts its last 15 s
const CALM_FADE := 1.5         # s: calm fades out over its last 1.5 s
const SILENT_DB := -80.0

var night := false     # period of the song playing or last played; changes only when the next song starts
var song := ""         # "" in the gap
var pos := 0.0         # seconds in the time of the normal file
var gap := 0.0
var speed_mix := 0.0   # 0..1: normal <-> fast equal-power crossfade
var muted := false
var free_clock := false   # tests: the own clock is not corrected to the player
var players: Array = []   # [normal, fast]

var _rng := RandomNumberGenerator.new()
var _last := ""            # song that has just played
var _last_period := {"day": "", "night": ""}
var _fast := false         # danger, with hysteresis
var _leading_fast := false
var _held := false
var _begun := false
var _next_id := ""
var _next_night := false
var _pending_id := ""
var _pending_at := -1.0
var _pending_night := -1   # -1 keeps night; 0 day; 1 night
var _streams := {}         # path -> loaded stream
var _req := {}             # path -> true while its threaded request is in flight
var _gone := {}            # path -> true when it does not exist or failed


func _init() -> void:
	_rng.randomize()


func _ready() -> void:
	_ensure_players()


func _ensure_players() -> void:
	if players.size() == 2:
		return
	for i in 2:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.volume_db = SILENT_DB
		if AudioServer.get_bus_index("Music") >= 0:
			p.bus = "Music"
		add_child(p)
		players.append(p)


func _exit_tree() -> void:
	for raw in _req.keys():
		var path: String = String(raw)
		var st: int = ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS or st == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(path)
	_req.clear()


func _paths(id: String) -> Array:
	var d: Dictionary = SONGS[id]
	return [String(d["file"]), String(d["fast"])]


func _sound(id: String) -> Array:
	var d: Dictionary = SONGS[id]
	var w: Array = d["sound"]
	return w


func _sound_begin(id: String) -> float:
	var w: Array = _sound(id)
	return float(w[0])


func _sound_end(id: String) -> float:
	var w: Array = _sound(id)
	return float(w[1])


func _request_song(id: String) -> void:
	if not SONGS.has(id):
		return
	for raw in _paths(id):
		_request_path(String(raw))


func _request_path(path: String) -> void:
	if _streams.has(path) or _req.has(path) or _gone.has(path):
		return
	if not ResourceLoader.exists(path):
		_gone[path] = true
		return
	if ResourceLoader.load_threaded_request(path) == OK:
		_req[path] = true
	else:
		_gone[path] = true


func _wanted_paths() -> Dictionary:
	var want := {}
	for raw_id in [song, _next_id, _pending_id]:
		var id: String = String(raw_id)
		if id == "" or not SONGS.has(id):
			continue
		for raw in _paths(id):
			want[String(raw)] = true
	return want


func _poll() -> void:
	if _req.is_empty():
		return
	var want: Dictionary = _wanted_paths()
	for raw in _req.keys():
		var path: String = String(raw)
		var st: int = ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_req.erase(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var res: Resource = ResourceLoader.load_threaded_get(path)
			if res != null:
				if want.has(path):
					_configure(res)
					_streams[path] = res
			else:
				_gone[path] = true
		else:
			_gone[path] = true


func _configure(res: Resource) -> void:
	if res is AudioStreamWAV:
		var w: AudioStreamWAV = res as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(round(w.get_length() * float(w.mix_rate)))
	elif res is AudioStreamMP3:
		var m: AudioStreamMP3 = res as AudioStreamMP3
		m.loop = false


func _is_ready(id: String) -> bool:
	if not SONGS.has(id):
		return false
	for raw in _paths(id):
		var path: String = String(raw)
		if not _streams.has(path) and not _gone.has(path):
			return false
	return true


func _stream_for(id: String, fast_flag: bool) -> AudioStream:
	var d: Dictionary = SONGS[id]
	var path: String = String(d["fast"] if fast_flag else d["file"])
	var res: Variant = _streams.get(path, null)
	if res is AudioStream:
		return res as AudioStream
	return null


func _file_pos(id: String, at: float, fast_flag: bool, st: AudioStream) -> float:
	var p: float = at / FAST if fast_flag else at
	if id == "calm" and st != null:
		var length: float = st.get_length()
		if length > 0.0:
			p = fposmod(p, length)
	return maxf(0.0, p)


func _draw(period: String) -> String:
	var pool: Array = DAY_POOL if period == "day" else NIGHT_POOL
	var last_same: String = String(_last_period.get(period, ""))
	var choices: Array = []
	var back: Array = []
	for raw in pool:
		var id: String = String(raw)
		if id == _last or id == last_same:
			back.append(id)
		else:
			choices.append(id)
	if choices.is_empty():
		choices = back
	if choices.is_empty():
		choices = pool
	return String(choices[_rng.randi_range(0, choices.size() - 1)])


func _set_pending(id: String, at: float, want_night: int) -> void:
	_request_song(id)
	var old_song: String = song
	var old_next: String = _next_id
	var old_pending: String = _pending_id
	song = ""
	pos = 0.0
	gap = 0.0
	_next_id = ""
	_next_night = false
	_pending_id = id
	_pending_at = at
	_pending_night = want_night
	_unload_players()
	_drop_song(old_song)
	_drop_song(old_next)
	_drop_song(old_pending)
	_leading_fast = _fast
	speed_mix = 1.0 if _fast else 0.0


func _start_pending() -> void:
	var id: String = _pending_id
	var at: float = _pending_at
	var want: int = _pending_night
	_pending_id = ""
	_pending_at = -1.0
	_pending_night = -1
	var as_night: bool = night if want < 0 else want > 0
	_start_song(id, at, as_night)


func _start_song(id: String, at: float, as_night: bool) -> void:
	var begin: float = _sound_begin(id)
	if at < 0.0:
		at = begin
	_stop_players()
	song = id
	night = as_night
	pos = at
	gap = 0.0
	_leading_fast = _fast
	speed_mix = 1.0 if _fast else 0.0
	_next_id = ""
	_next_night = false
	_last = id
	_last_period["night" if as_night else "day"] = id
	var nst: AudioStream = _stream_for(id, false)
	var fst: AudioStream = _stream_for(id, true)
	var p0: AudioStreamPlayer = players[0]
	var p1: AudioStreamPlayer = players[1]
	p0.volume_db = SILENT_DB
	p1.volume_db = SILENT_DB
	p0.stream = nst
	p1.stream = fst
	var lead: AudioStreamPlayer = p1 if _fast else p0
	if lead.stream != null:
		lead.play(_file_pos(id, at, _fast, lead.stream))


func _stop_players() -> void:
	for p: AudioStreamPlayer in players:
		p.stop()


func _unload_players() -> void:
	for p: AudioStreamPlayer in players:
		p.stop()
		p.stream = null


func _drop_song(id: String) -> void:
	if id == "" or not SONGS.has(id):
		return
	if id == song or id == _next_id or id == _pending_id:
		return
	for raw in _paths(id):
		_streams.erase(String(raw))


func _ensure_next() -> void:
	if _next_id != "":
		return
	_next_night = not night
	_next_id = _draw("night" if _next_night else "day")
	_request_song(_next_id)


func _end_song() -> void:
	var old: String = song
	song = ""
	pos = 0.0
	gap = GAP
	_unload_players()
	_drop_song(old)
	if _next_id == "":
		_ensure_next()


func _flip_speed() -> void:
	_leading_fast = _fast
	if song == "":
		speed_mix = 1.0 if _fast else 0.0
		return
	var other: AudioStreamPlayer = players[1] if _fast else players[0]
	var st: AudioStream = _stream_for(song, _fast)
	if st == null:
		return
	other.stream = st
	other.play(_file_pos(song, pos, _fast, st))


func _resync() -> void:
	if free_clock or song == "":
		return
	var lead: AudioStreamPlayer = players[1] if _leading_fast else players[0]
	if not lead.playing or lead.stream == null:
		return
	var actual: float = lead.get_playback_position()
	var scale: float = FAST if _leading_fast else 1.0
	if song == "calm":
		var loop_len: float = lead.stream.get_length()
		var full: float = loop_len * scale
		if full <= 0.0:
			return
		var want: float = fposmod(pos, full)
		var got: float = actual * scale
		var diff: float = fposmod(got - want + full * 0.5, full) - full * 0.5
		if absf(diff) > 0.3:
			pos = maxf(0.0, pos + diff)
	else:
		var got_pos: float = actual * scale
		if absf(got_pos - pos) > 0.3:
			pos = got_pos


func _apply_volume(duck_db: float, danger: float, boss_mix: float) -> void:
	var p0: AudioStreamPlayer = players[0]
	var p1: AudioStreamPlayer = players[1]
	if muted:
		p0.volume_db = SILENT_DB
		p1.volume_db = SILENT_DB
		return
	var base: float = VOLUME + duck_db - 4.0 * danger + linear_to_db(maxf(1.0 - boss_mix, 0.0001))
	base += SoundMix.db("music_calm" if song == "calm" else "music_run")
	if song == "calm":
		var fade: float = clampf((_sound_end("calm") - pos) / CALM_FADE, 0.0, 1.0)
		base += linear_to_db(maxf(fade, 0.0001))
	p0.volume_db = base + linear_to_db(maxf(cos(speed_mix * PI * 0.5), 0.0001))
	p1.volume_db = base + linear_to_db(maxf(sin(speed_mix * PI * 0.5), 0.0001))


## Draws and requests the first song of `is_night` without playing it (the run is built behind the loading screen).
func prepare(is_night: bool) -> void:
	_ensure_players()
	night = is_night
	_begun = false
	_fast = false
	_held = false
	_leading_fast = false
	speed_mix = 0.0
	_next_id = ""
	_next_night = false
	_pending_id = ""
	_pending_at = -1.0
	_pending_night = -1
	song = ""
	pos = 0.0
	gap = 0.0
	_unload_players()
	var id: String = _draw("night" if is_night else "day")
	_set_pending(id, -1.0, -1)


## Starts the prepared song as soon as it is loaded (called when the run wakes).
func begin() -> void:
	_ensure_players()
	_begun = true
	_poll()
	if _pending_id != "" and _is_ready(_pending_id):
		_start_pending()


## Draws and plays now a new song of `is_night`.
func restart(is_night: bool) -> void:
	_ensure_players()
	_begun = true
	night = is_night
	var id: String = _draw("night" if is_night else "day")
	_set_pending(id, -1.0, 1 if is_night else 0)
	if _is_ready(_pending_id):
		_start_pending()


## Debug: plays `id` from `at` seconds of its normal file; -1 starts at the beginning of its sound window.
func play_song(id: String, at: float = -1.0) -> void:
	if not SONGS.has(id):
		return
	_ensure_players()
	_begun = true
	var period: String = String(SONGS[id]["period"])
	var want: int = -1
	if period == "day":
		want = 0
	elif period == "night":
		want = 1
	_set_pending(id, at, want)
	if _is_ready(_pending_id):
		_start_pending()


func tick(real_delta: float, duck_db: float, danger: float, boss_on: bool, boss_mix: float) -> void:
	_ensure_players()
	_poll()
	if danger >= DANGER_ON:
		_fast = true
	elif danger < DANGER_OFF:
		_fast = false
	if boss_on and not _held:
		_held = true
	if _held and not boss_on:
		_held = false
		restart(night)
	if _held:
		if boss_mix >= 1.0:
			_stop_players()
		_apply_volume(duck_db, danger, boss_mix)
		return
	if not _begun:
		_apply_volume(duck_db, danger, boss_mix)
		return
	if _pending_id != "":
		if _is_ready(_pending_id):
			_start_pending()
		else:
			_apply_volume(duck_db, danger, boss_mix)
			return
	if song != "":
		if _leading_fast != _fast:
			_flip_speed()
		speed_mix = move_toward(speed_mix, 1.0 if _fast else 0.0, real_delta / SPEED_FADE)
		var p0: AudioStreamPlayer = players[0]
		var p1: AudioStreamPlayer = players[1]
		if speed_mix <= 0.0 and p1.playing:
			p1.stop()
		elif speed_mix >= 1.0 and p0.playing:
			p0.stop()
		pos += real_delta * (FAST if _fast else 1.0)
		_resync()
		var finish: float = _sound_end(song)
		if _next_id == "" and pos >= finish - LOOKAHEAD:
			_ensure_next()
		if pos >= finish:
			_end_song()
	else:
		if gap > 0.0:
			gap = maxf(0.0, gap - real_delta)
		if gap <= 0.0:
			if _next_id == "":
				_ensure_next()
			if _next_id != "" and _is_ready(_next_id):
				var id: String = _next_id
				var as_night: bool = _next_night
				_next_id = ""
				_start_song(id, -1.0, as_night)
	_apply_volume(duck_db, danger, boss_mix)


func info() -> Dictionary:
	var finish: float = 0.0
	if song != "":
		finish = _sound_end(song)
	return {"song": song, "night": night, "pos": pos, "end": finish, "gap": gap, "fast": _fast, "held": _held}
