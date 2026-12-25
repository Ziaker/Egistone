extends Node
## Sounds of Set, the drummer: ties each part to its moment. It listens to the effects and to the rules and changes neither.
## Kit B "Trovão do Deserto", the creator's pick (2026-12-25) among three (docs/art-previews/sons-set-2026-12-24), made by tools/audio/set_sfx.py.

const RhythmGame = preload("res://scripts/modes/rhythm_game.gd")
const DIR := "res://assets/audio/set/%s.wav"
const PARTS := ["copia_batida", "copia_vira", "batucada_comeca", "quebra_pele", "quebra_areia", "quebra_onda", "quebra_eco", "quebra_aros",
	"batucada_acaba", "tambor_vira", "tambor_batida", "tambor_match", "ritmo_acende", "ritmo_acerto_1", "ritmo_acerto_2", "ritmo_acerto_3",
	"ritmo_acerto_4", "ritmo_acerto_5", "ritmo_erro", "musical_match", "boss_batuque", "boss_sinal", "boss_pedra", "boss_baqueta",
	"boss_ordem_1", "boss_ordem_2", "boss_ordem_3", "boss_ordem_certa", "boss_ordem_errada"]
const BREAKS := ["quebra_pele", "quebra_areia", "quebra_onda", "quebra_eco", "quebra_aros"]   # set_drum_fx.STYLES, in order
const EARLY := {"tambor_vira": 0.36, "boss_baqueta": 0.24}   # s of creaking wood and of air in the file before its blow
const TOGETHER := 0.12                  # s: blocks that change in the same blow make one sound

var game
var _drumming := false
var _rhythm = null
var _hits := 0
var _board = null
var _early := {}                        # part -> the player that already began it, waiting for the blow


func setup(p_game, fx) -> void:
	game = p_game
	for part in PARTS:                       # in the game's own list of sounds: its voices and its volume sliders
		var st := load(DIR % part) as AudioStream
		if st == null:
			push_warning("Set: missing sound " + part)
		else:
			game.sfx["set_" + part] = st
	fx.mallet_hit.connect(func(_c, _i): say("copia_batida"))
	fx.copy_landed.connect(func(_c): say("copia_vira", TOGETHER))
	fx.drum_break.connect(_on_break)
	fx.drum_born.connect(func(_c, boss):
		if boss:
			_land("tambor_vira")
		else:
			say("tambor_vira", TOGETHER))
	fx.drum_torn.connect(func(_c, _boss): say("tambor_batida"))
	fx.drum_gone.connect(func(_c, _torn, _boss): say("tambor_match", TOGETHER))
	fx.curses.called.connect(func(_c, _left): say("boss_sinal"))
	fx.curses.mallet_struck.connect(func(_col, blow):
		if blow == 1:
			_land("boss_baqueta"))
	fx.curses.order_struck.connect(func(_c, rank): say("boss_ordem_%d" % clampi(rank + 1, 1, 3)))
	fx.drum_beat.connect(func(_c, _left): say("boss_batuque"))


## The board is born after the effects in a run of Set, and before them in a fight against him.
func _hear_board(b) -> void:
	_board = b
	b.set_signal_turned.connect(func(_c): say("boss_pedra"))
	b.set_order_done.connect(func(ok, _cells, reason):
		if ok:
			say("boss_ordem_certa")
		elif reason == "wrong":
			say("boss_ordem_errada"))


## True when the 29 parts are in the game's list (checks of the debug tools).
func complete() -> bool:
	for part in PARTS:
		var st = game.sfx.get("set_" + part)
		if st == null or st.get_length() < 0.1:
			return false
	return true


func say(part: String, gap := 0.0) -> void:
	game._sfx("set_" + part, 1.0, 0.0, gap)


## Begins a sound of the boss before its blow, so that the blow in the file falls on the blow in the picture.
func _begin_early(part: String) -> void:
	if not _early.has(part):
		_early[part] = game._sfx("set_" + part)


## The blow fell: the sound goes on if it is on time, or jumps to its own blow if the mallet had to wait or never warned.
func _land(part: String) -> void:
	var p = _early.get(part)
	_early.erase(part)
	if p == null or not p.playing or p.stream != game.sfx.get("set_" + part):
		p = game._sfx("set_" + part)
	if p != null and absf(p.get_playback_position() - EARLY[part]) > 0.05:
		p.seek(EARLY[part])


## The blow will not come now (the game stopped, or he fell): what began before it must not be heard alone.
func _drop_early(part: String) -> void:
	var p = _early.get(part)
	_early.erase(part)
	if p != null and p.playing and p.stream == game.sfx.get("set_" + part) and p.get_playback_position() < EARLY[part]:
		p.stop()


func _watch_blows() -> void:
	if game.set_fx.still:
		for part in _early.keys():
			_drop_early(part)
		return
	if game.set_fx.barrel.drums.values().any(func(D): return D.boss and D.look == "born" and D.t < 0.0):
		_begin_early("tambor_vira")
	else:
		_drop_early("tambor_vira")
	var M = game.set_fx.curses._mallet
	if M == null or (not M.struck and game.board.mallet_col != M.col):
		_drop_early("boss_baqueta")
	elif not M.struck and M.t > 0.44 and game.board.mallet_t <= EARLY["boss_baqueta"]:
		_begin_early("boss_baqueta")


func _process(_delta: float) -> void:
	if game.board != _board and game.board != null:
		_hear_board(game.board)
	if game.board != null:
		_watch_blows()
	var on: bool = game.spells.is_drumming_active()
	if on != _drumming:
		_drumming = on
		if not (game.game_over or game.counting or game.intro_active):   # a run that comes back with the spell on says nothing
			say("batucada_comeca" if on else "batucada_acaba")
	var r = game.rhythm_game
	if r != _rhythm:
		_rhythm = r
		if r != null:
			_follow(r)


## A new mini-game: its first block may already be lit by now.
func _follow(r) -> void:
	_hits = 0
	var early: bool = not r._lit.is_empty() and bool(r._lit[0])
	r.lit.connect(func(_i, _c): say("ritmo_acende"))
	r.hit.connect(func(_i, _c):
		_hits += 1
		say("ritmo_acerto_%d" % clampi(_hits, 1, 5)))
	r.missed.connect(func(_i, _c): say("ritmo_erro"))
	if early:
		say("ritmo_acende")


func _on_break(style: int, cells: Array) -> void:
	var music := style >= BREAKS.size()
	for c in cells:
		var b = game.board.grid[c.y][c.x]
		if b != null and float(b.get("music", 0.0)) > 0.0:
			music = true
	if style >= 0 and style < BREAKS.size():
		say(BREAKS[style])
	if music:
		say("musical_match")
