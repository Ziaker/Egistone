extends Node
## Sounds of Sobek, the ones of the films the creator chose (docs/art-previews): his curses as a boss (troca-da-mare B, correnteza-bola,
## tocaia C, debaixo-dagua A) and his spells (sons-mare-alta A). It listens to the effects and changes nothing.

const DIR := "res://assets/audio/sobek/%s.wav"
const PARTS := ["troca_marca", "troca_derrete", "troca_bote", "troca_sobe", "troca_cospe", "troca_vai",
	"corrente_joga", "corrente_estoura", "corrente_chega", "corrente_leva", "corrente_cruza", "corrente_assenta", "corrente_vai",
	"tocaia_marca", "tocaia_passa", "tocaia_aperta", "tocaia_bote", "tocaia_morde_1", "tocaia_morde_2", "tocaia_morde_3", "tocaia_morde_4", "tocaia_volta",
	"fundo_sobe", "fundo_espera", "fundo_vai", "fundo_troca_1", "fundo_troca_2", "fundo_troca_3", "fundo_troca_4",
	"fundo_assenta_1", "fundo_assenta_2", "fundo_assenta_3", "fundo_assenta_4"]
const SPELLS := ["mare_sobe", "mare_bote", "mare_cauda", "mare_escoa", "mare_leva_areia", "mare_leva_pedra", "mare_leva_mumia", "mare_leva_selo", "mare_leva_metal"]

var game
var _fx
var _list: Array = []
var _bed: AudioStreamPlayer
var _fade: Tween


func setup(p_game, fx) -> void:
	game = p_game
	_list = PARTS if fx.river != null else SPELLS
	for part in _list:                       # in the game's own list of sounds: its voices and its volume sliders
		var st := load(DIR % part) as AudioStream
		if st == null:
			push_warning("Sobek: missing sound " + part)
		else:
			game.sfx["sobek_" + part] = st
	for v in fx.voices():
		v[0].said.connect(func(part: String): say(v[1] + part))
	_fx = fx
	if fx.deep == null:
		return
	fx.deep.bed.connect(_on_bed)
	var st = game.sfx.get("sobek_fundo_espera")
	if st is AudioStreamWAV:                 # the water that stands: a loop that waits with the game
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = int(round(st.get_length() * st.mix_rate))
		_bed = AudioStreamPlayer.new()
		_bed.stream = st
		if AudioServer.get_bus_index("SFX") >= 0:
			_bed.bus = "SFX"
		add_child(_bed)


func _on_bed(on: bool) -> void:
	if _bed == null:
		return
	if _fade != null:
		_fade.kill()
	if on:
		_bed.volume_db = 0.0
		_bed.play()
	else:
		_fade = create_tween()
		_fade.tween_property(_bed, "volume_db", -40.0, 0.35)
		_fade.tween_callback(_bed.stop)


func _process(_delta: float) -> void:
	if _bed != null and _bed.playing and _bed.stream_paused != _fx.still:
		_bed.stream_paused = _fx.still


func complete() -> bool:
	for part in _list:
		var st = game.sfx.get("sobek_" + part)
		if st == null or st.get_length() < 0.1:
			return false
	return true


func say(part: String) -> void:
	if _list.has(part):
		game._sfx("sobek_" + part, 1.0, 0.0)
