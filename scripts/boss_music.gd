extends Node
## Boss fight music (GDD §8.4, creator 2026-12-28): during a fight the run's two music beds give way to the theme of the
## god being fought, looping, and come back after the fight. The files are the boss_<god>.mp3 of the project; the silence
## before and after the sound is skipped at the start and on every loop (LOOP: s where the sound begins and ends).

const SoundMix = preload("res://scripts/sound_mix.gd")

const THEMES := {
	"ra": "res://assets/audio/themes/boss_ra.mp3",
	"anubis": "res://assets/audio/themes/boss_anubis.mp3",
	"set": "res://assets/audio/themes/boss_set.mp3",
	"isis": "res://assets/audio/themes/boss_isis.mp3",   # Isis is not a boss yet: her entry just waits
}
const LOOP := {"ra": [0.0, 207.2], "anubis": [0.57, 171.3], "set": [0.58, 162.8], "isis": [0.0, 146.35]}
const VOLUME := -9.0      # dB, as loud as the calm bed
const FADE := 0.8         # s, real time

var mix := 0.0            # 0..1: how much the theme has taken over from the beds
var _player: AudioStreamPlayer
var _god := ""
var _on := false


func _ready() -> void:
	_ensure_player()


func _ensure_player() -> void:
	if _player != null:
		return
	_player = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("Music") >= 0:
		_player.bus = "Music"
	add_child(_player)


## Starts the theme of `god` from the start of its sound. A god without a shipped theme leaves the beds alone.
func start(god: String) -> void:
	var path := String(THEMES.get(god, ""))
	if path == "" or not ResourceLoader.exists(path):
		return
	_ensure_player()
	if _on and _god == god and _player.playing:
		return
	if _god != god or _player.stream == null:
		var st := load(path) as AudioStreamMP3
		if st == null:
			return
		st.loop = false
		_player.stream = st
	_god = god
	_on = true
	_player.play(float(LOOP[god][0]))


## Ends the theme: it fades out over FADE and the beds come back.
func stop() -> void:
	_on = false


## Moves the mix, loops the theme inside its sound window and sets its level.
func tick(real_delta: float, duck_db: float) -> void:
	_ensure_player()
	mix = move_toward(mix, 1.0 if _on else 0.0, real_delta / FADE)
	if not _on and mix <= 0.0:
		if _player.playing:
			_player.stop()
		if _player.stream != null:
			_player.stream = null
		_god = ""
		return
	if _player.playing:
		var loop: Array = LOOP.get(_god, [0.0, 0.0])
		var begin := float(loop[0])
		var finish := float(loop[1])
		var pos := _player.get_playback_position()
		if pos >= finish or pos + real_delta >= finish:
			_player.seek(begin)
	_player.volume_db = VOLUME + duck_db + linear_to_db(maxf(mix, 0.0001)) + SoundMix.db("music_boss")


func is_on() -> bool:
	return _on
