extends RefCounted

## Rules of the 15 cards of 2026-12-26 (docs/decisions.md §60). The game keeps one instance as game.cards; what they do to the blocks
## is in scripts/board.gd.

const BOSS_FIGHT := preload("res://scripts/boss_fight.gd")
const SPELL_CONTROLLER := preload("res://scripts/spells/spell_controller.gd")

const TITHE_AT: Array = [0, 8, 6, 4]
const TITHE_GOLD: int = 15
const KYPHI_MIN: int = 3
const KYPHI_SECS: Array = [0.0, 2.0, 3.0, 5.0]
const BRUSH_GOLD: int = 50
const MASK_GOLD: int = 150
const MASK_CHANCE: float = 0.2
const VAULT_COST: int = 100
const VAULT_ROWS: int = 3
const NEGATIVE_WAVES: Array = ["apep", "mummy", "sand", "seal", "metal"]

var game
var tithe_paid: bool = false
var mask_phase: int = 0
var ankh_revives: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(p_game) -> void:
	game = p_game
	rng.seed = int(game.rng_coins.seed) + 7919


# Banner of Wepwawet makes the negative waves later, the Uraeus sooner.
func wave_mult() -> float:
	return (1.0 + float(game.relic_mods.get("wave_late", 0.0))) * (1.0 - float(game.relic_mods.get("wave_early", 0.0)))


func wave(seconds: float) -> float:
	return seconds * wave_mult()


# Keep the five negative waves proportional when the multiplier changes.
func rescale_waves(before: float) -> void:
	var now: float = wave_mult()
	if before <= 0.0 or is_equal_approx(now, before):
		return
	var factor: float = now / before
	for key: String in NEGATIVE_WAVES:
		var timer_key: String = key + "_timer"
		var t: float = float(game.get(timer_key))
		if t < 1e8:
			game.set(timer_key, t * factor)
		var interval_key: String = key + "_interval"
		var iv: float = float(game.get(interval_key))
		if iv < 1e8:
			game.set(interval_key, iv * factor)


# Fishing Net: a match of 4 or more turns one random negative block into a coin.
func on_match(count: int, from_power: bool, at: Vector2) -> void:
	if from_power or count < 4 or _copies("net") <= 0:
		return
	game.board.turn_to_coins(1, rng, true)


# Tithe: step 1 resets the payment; reaching the level of the copies pays once.
func on_seq_step(at: Vector2) -> void:
	if int(game.seq_level) <= 1:
		tithe_paid = false
	_tithe_check(at)


func _tithe_check(at: Vector2) -> void:
	var tithe: int = _copies("tithe")
	if tithe <= 0 or tithe_paid:
		return
	var need: int = int(_pick(TITHE_AT, tithe))
	if need > 0 and int(game.seq_level) >= need:
		tithe_paid = true
		game._pay_gold(TITHE_GOLD, at)


# Kyphi: ending a sequence of 3+ delays the live negative wave closest to firing.
func on_seq_end() -> void:
	var kyphi: int = _copies("kyphi")
	if kyphi > 0 and int(game.seq_level) >= KYPHI_MIN and game.boss == null:
		var best_key: String = ""
		var best_t: float = INF
		for key: String in NEGATIVE_WAVES:
			if not game._threat_wave_live(key):
				continue
			var t: float = float(game.get(key + "_timer"))
			if t >= 1e8:
				continue
			if t < best_t:
				best_t = t
				best_key = key
		if best_key != "":
			game.set(best_key + "_timer", best_t + float(_pick(KYPHI_SECS, kyphi)))
	tithe_paid = false


# Neith: casting raises the shield. Nile Hat: casting starts the sequence when it is at 0.
func on_cast() -> void:
	if _copies("neith") > 0:
		game.board.shield_ready = true
	var hat: int = _copies("hat")
	if hat > 0 and int(game.seq_level) == 0:
		game.seq_level = hat
		game.seq_timer = game._seq_window()
		game.seq_pop = 1.0
		game.seq_forgiven = false
		tithe_paid = false
		_tithe_check(game.BOARD_POS + Vector2(240, 480))


# Corner Stone: a raise extends the live sequence instead of starting a new one.
func on_raise() -> void:
	if _copies("corner") <= 0 or int(game.seq_level) <= 0:
		return
	game.seq_level = int(game.seq_level) + 1
	game.seq_timer = game._seq_window()
	game.seq_pop = 1.0
	Save.stat_max("seq_best", int(game.seq_level))
	game.run_tally.report_best("seq", int(game.seq_level))
	on_seq_step(game.BOARD_POS + Vector2(240, 480))


# Scribe's Brush: a PERFECT drawing pays 50 coins.
func on_perfect(at: Vector2) -> void:
	if _copies("brush") > 0:
		game._pay_gold(BRUSH_GOLD, at)


# Scales turn blocks into coins, the Barque arms the first match, the Mask may make this a boss phase.
func on_phase() -> void:
	var scales: int = _copies("scales")
	if scales > 0:
		game.board.turn_to_coins(scales, rng, false)
	if _copies("barque") > 0:
		game.board.burst_first = true
	var phase: int = int(game.phase)
	if _copies("mask") > 0 and phase % int(BOSS_FIGHT.ENDLESS_EVERY) != 0 and rng.randf() < MASK_CHANCE:
		mask_phase = phase


func boss_forced() -> bool:
	return mask_phase > 0 and mask_phase == int(game.phase)


# The Mask pays for any boss beaten; the Reversed Ankh earns one free revive.
func on_boss_won() -> void:
	if _copies("mask") > 0:
		game._pay_gold(MASK_GOLD)
	if _copies("boss_revive") > 0:
		ankh_revives += 1


func take_ankh() -> bool:
	if ankh_revives <= 0:
		return false
	ankh_revives -= 1
	return true


# Vault of Ptah: 100 coins (the purse and this run) pay for one return, only in the free run.
func can_vault() -> bool:
	if _copies("vault") <= 0:
		return false
	if not game.stage.is_empty() or game.daily:
		return false
	return Save.shop_coins + int(game.shop.unbanked()) >= VAULT_COST


func pay_vault() -> bool:
	if not can_vault():
		return false
	game.shop.bank()
	Save.shop_coins -= VAULT_COST
	var idx: int = game.relics.find("vault_of_ptah")
	if idx >= 0:
		game.relics.remove_at(idx)
	game._recompute_relic_mods()
	return true


# Whether the relic can do anything in this run.
func usable(id: String) -> bool:
	if id == "scribe_brush":
		for spell_id: String in game.spells.order:
			if not SPELL_CONTROLLER.stencil_segments(spell_id).is_empty():
				return true
		return false
	if id == "death_mask" or id == "reversed_ankh":
		return bool(Journey.boss_trials) and game.stage.is_empty() and not bool(game.daily)
	if id == "vault_of_ptah":
		return game.stage.is_empty() and not bool(game.daily)
	return true


func to_dict() -> Dictionary:
	return {
		"tithe_paid": tithe_paid,
		"mask_phase": mask_phase,
		"ankh_revives": ankh_revives,
		"rng": [str(rng.seed), str(rng.state)],
	}


# Empty or old dicts keep the defaults; seed and state come back as ints from strings.
func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	if d.has("tithe_paid"):
		tithe_paid = bool(d["tithe_paid"])
	if d.has("mask_phase"):
		mask_phase = int(d["mask_phase"])
	if d.has("ankh_revives"):
		ankh_revives = int(d["ankh_revives"])
	if d.get("rng") is Array:
		var arr: Array = d["rng"] as Array
		if arr.size() >= 2:
			rng.seed = int(arr[0])
			rng.state = int(arr[1])


func _copies(key: String) -> int:
	return int(game.relic_mods.get(key, 0))


# Index a table by copies, clamped to the table size.
func _pick(table: Array, copies: int) -> Variant:
	return table[clampi(copies, 0, table.size() - 1)]
