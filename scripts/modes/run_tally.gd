extends Node
## Lifetime counters of a run that nothing else in the game needs (docs/settings-and-app-basics.md §5): matches, longest chain
## per mode, special blocks destroyed, spells cast, relic synergies, phases reached under a curse, phases past 8, and how the
## bosses were beaten. Created by game_3d with the board; the achievements, the Codex and the statistics read them.

const DEEP_FROM := 8             # phases above this one are the "phases beyond 8"

var game
var _phase := -1                 # -1: not seen yet (a resumed run starts from the phase and relics it was saved with)
var _relics := 0
var _synergies: Array = []


func setup(p_game) -> void:
	game = p_game
	game.board.blocks_cleared.connect(_on_cleared)
	game.board.special_gone.connect(func(sp: String): Save.stat_add("blocks_" + sp))
	game.spells.spent.connect(func(id: String): Save.stat_add("spell_cast_" + id))


## "endless", "daily" or "journey".
func mode() -> String:
	if not game.stage.is_empty() and not game.daily:
		return "journey"
	return "daily" if game.daily else "endless"


func _on_cleared(_count: int, chain_level: int, from_power: bool, _center: Vector2, _symbol: int) -> void:
	if from_power:
		return
	Save.stat_add("matches")
	Save.stat_max("chain_mode_" + mode(), chain_level)


## Called when a fight ends in victory; the total and the count per god belong to the fight itself.
func boss_won() -> void:
	if mode() == "endless":
		Save.stat_add("boss_wins_endless")
	if not game.ad_continue_used:
		Save.stat_add("boss_wins_clean")


func _process(_delta: float) -> void:
	if game.phase == _phase and game.relics.size() == _relics:
		return
	var first := _phase < 0
	var before := _phase
	_phase = game.phase
	_relics = game.relics.size()
	for syn in Data.SYNERGIES:
		if syn.id in _synergies or not syn.ids.all(func(id): return id in game.relics):
			continue
		_synergies.append(syn.id)
		if not first:
			Save.stat_add("synergies_made")
			Save.stat_max("synergy_" + String(syn.id), 1)
	if first or mode() != "endless":
		return
	for r in Data.CURSED_RELICS:
		if r.id in game.relics:
			Save.stat_max("cursed_phase_" + String(r.id), _phase)
	var deep: int = maxi(_phase, DEEP_FROM) - maxi(before, DEEP_FROM)
	if deep > 0:
		Save.stat_add("phases_deep_" + game.god_id, deep)
