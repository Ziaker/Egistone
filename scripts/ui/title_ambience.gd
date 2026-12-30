extends Node
## Title ambience: recorded layers on the SFX bus, so the SFX and master volumes and mute of Settings
## apply. Layers have different lengths and slow independent swells, so the bed never repeats the same way; birds and
## crickets are single calls drawn at random. The breeze layer follows the picture's gust.
## Explicit paths on purpose: listing folders fails in the exported game.

const DIR := "res://assets/audio/title/"
const DRUM := "res://assets/audio/set/tambor_batida.wav"
## [file, base dB, swell depth dB, swell period s, gust gain dB (added at full gust), silent when calm]
const LOOPS := {
	"ra": [
		["ra_agua.ogg", -7.0, 2.0, 23.0, 0.0, false],
		["ra_brisa.ogg", -8.0, 2.0, 31.0, 6.0, false],
		["areia.ogg", -7.0, 0.0, 17.0, 0.0, true],
	],
	"anubis": [
		["an_agua.ogg", -8.0, 2.0, 27.0, 0.0, false],
		["an_brisa.ogg", -8.0, 2.0, 37.0, 6.0, false],
		["areia.ogg", -10.0, 0.0, 19.0, 0.0, true],
		["an_chama.ogg", -15.0, 1.5, 13.0, 0.0, false],
	],
	"set": [                   # creator's pick B (2026-12-29): the desert's howl, and the storm while it blows
		["set_uivo.ogg", 0.0, 1.5, 27.0, 0.0, false],
		["set_tempestade.ogg", 6.0, 0.0, 31.0, 0.0, true],
	],
}
## [files, dB range, min gap s, max gap s]
const CALLS := {
	"ra": [["ra_ave_0.ogg", "ra_ave_1.ogg", "ra_ave_2.ogg", "ra_ave_3.ogg"], Vector2(-13, -7), 6.0, 14.0],
	"anubis": [["an_grilo_0.ogg", "an_grilo_1.ogg", "an_grilo_2.ogg", "an_grilo_3.ogg"], Vector2(-13, -7), 3.0, 8.0],
}

var god := ""
var gust := 0.0
var reduced := false
var strikes := 0        # Set's blows on the drum so far
var rng := RandomNumberGenerator.new()
var _sets := {}        # god -> {gain, tween, loops: [{p, def, phase}], call: AudioStreamPlayer, wait}
var _t := 0.0


func _init() -> void:
	rng.randomize()


func _bus() -> String:
	return "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"


func set_reduced(on: bool) -> void:
	reduced = on


func set_gust(v: float) -> void:
	gust = 0.0 if reduced else v


func set_god(g: String, fade: float) -> void:
	if g == god:
		return
	if god != "":
		_fade(god, 0.0, fade)
	god = g
	if not _sets.has(g):
		_sets[g] = _make(g)
	var s: Dictionary = _sets[g]
	if float(s.gain) <= 0.0001:
		for l in s.loops:
			(l.p as AudioStreamPlayer).play(rng.randf() * (l.p as AudioStreamPlayer).stream.get_length())
		s.wait = rng.randf_range(1.5, 4.0)
	_fade(g, 1.0, fade)


func leave(fade: float) -> void:
	if god != "":
		_fade(god, 0.0, fade)
	god = ""


func _make(g: String) -> Dictionary:
	var s := {"gain": 0.0, "tween": null, "loops": [], "call": null, "wait": 3.0, "voices": [], "turn": 0}
	for def in LOOPS[g]:
		var st: AudioStreamOggVorbis = load(DIR + String(def[0]))
		st.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = st
		p.bus = _bus()
		p.volume_db = -80.0
		add_child(p)
		s.loops.append({"p": p, "def": def, "phase": rng.randf() * TAU})
	var c := AudioStreamPlayer.new()
	c.bus = _bus()
	add_child(c)
	s.call = c
	if g == "set":
		var drum: AudioStream = load(DRUM)
		for i in 2:
			var v := AudioStreamPlayer.new()
			v.stream = drum
			v.bus = _bus()
			add_child(v)
			s.voices.append(v)
	return s


func _fade(g: String, to: float, dur: float) -> void:
	var s: Dictionary = _sets[g]
	if s.tween != null and (s.tween as Tween).is_valid():
		(s.tween as Tween).kill()
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float): s.gain = v, float(s.gain), to, maxf(0.01, dur))
	if to <= 0.0:
		tw.tween_callback(_silence.bind(s))
	s.tween = tw


func _silence(s: Dictionary) -> void:
	for l in s.loops:
		(l.p as AudioStreamPlayer).stop()
	(s.call as AudioStreamPlayer).stop()
	for v in s.voices:
		(v as AudioStreamPlayer).stop()


## One blow of Set's hand on the drum: amp 1.0 is the game's own level, else linear_to_db(amp).
func strike(amp: float) -> void:
	if god != "set":
		return
	var s: Dictionary = _sets["set"]
	var pool: Array = s.voices
	if pool.is_empty():
		return
	var turn: int = int(s.turn) % pool.size()
	s.turn = (turn + 1) % pool.size()
	var p: AudioStreamPlayer = pool[turn]
	var db: float = 0.0 if amp >= 1.0 else linear_to_db(amp)
	p.set_meta("db", db)
	p.volume_db = linear_to_db(maxf(0.0001, db_to_linear(db) * float(s.gain)))
	p.play()
	strikes += 1


func _process(dt: float) -> void:
	_t += dt
	for g in _sets:
		var s: Dictionary = _sets[g]
		var gain: float = s.gain
		for l in s.loops:
			var p: AudioStreamPlayer = l.p
			if not p.playing:
				continue
			var d: Array = l.def
			var db: float = float(d[1]) + float(d[2]) * sin(_t * TAU / float(d[3]) + float(l.phase)) + float(d[4]) * gust
			var lin := db_to_linear(db) * gain * (gust if bool(d[5]) else 1.0)
			p.volume_db = linear_to_db(maxf(0.0001, lin))
		var c: AudioStreamPlayer = s.call
		if g == god:
			s.wait = float(s.wait) - dt
			if CALLS.has(g) and float(s.wait) <= 0.0 and not c.playing:
				var def: Array = CALLS[g]
				c.stream = load(DIR + String(def[0][rng.randi() % def[0].size()]))
				c.pitch_scale = rng.randf_range(0.94, 1.05)
				c.set_meta("db", rng.randf_range(def[1].x, def[1].y))
				c.play()
				s.wait = rng.randf_range(float(def[2]), float(def[3]))
		if c.playing:
			c.volume_db = linear_to_db(maxf(0.0001, db_to_linear(float(c.get_meta("db", -10.0))) * gain))
		for v in s.voices:
			var sp: AudioStreamPlayer = v
			if sp.playing:
				sp.volume_db = linear_to_db(maxf(0.0001, db_to_linear(float(sp.get_meta("db", 0.0))) * gain))
