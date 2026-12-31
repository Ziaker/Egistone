extends Node
## Static game data: symbols, gods, relics, negative-block wave curves and spell definitions.
## Every player-facing text is a translation key (locale/strings.csv); call `tr()` when displaying it.

## The six tile symbols. Ids are stable (saves, achievements); text comes from SYMBOL_<ID>.
const SYMBOLS := ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
var SYMBOL_COLORS := [
	Color("d9452f"), # sun: red
	Color("e3b23c"), # pyramid: gold
	Color("3d9a4b"), # scarab: green
	Color("2db3ab"), # ankh: turquoise
	Color("2f5fc8"), # eye: lapis blue
	Color("8e4fc2"), # lotus: purple
]


func symbol_name(t: int) -> String:
	return tr("SYMBOL_" + SYMBOLS[t].to_upper())


## The gods that have approved art. `accent` is the god's single UI signature color.
## Only ACTIVE_GOD_IDS are playable for now; the others stay in the gallery as upcoming.
## Texts: GOD_<ID>_NAME/_TITLE.
const GOD_IDS := ["ra", "isis", "anubis", "set", "sobek", "horus"]
## Currently playable gods in the 3D mode.
const ACTIVE_GOD_IDS := ["ra", "anubis", "set"]
## Gods the Journey already tells; the Codex follows this one until Set's campaign exists.
const STORY_GOD_IDS := ["ra", "anubis"]
const SPELL_SLOWMO_TIME := 4.0
const SPELL_FAIL_COOLDOWN := 10.0
const SPELL_UPGRADE_SCORE_STEP := 5000   # creator, 2026-12-12: 15,000 took far too long
const UNIT_DESTROY_SCORE_MULT := 0.25
const UNIT_DESTROY_CHARGE_MULT := 0.25

const RA_SPELLS := [
	{
		"id": "line_cut",
		"symbol": 2, # scarab
		"name_key": "SPELL_LINE_CUT_NAME",
		"universal": true,
		"max_level": 3,
		"ink_base": 4.5,
		"ink_mult": [1.0, 1.4, 1.8],
		"strokes": [1, 2, 2],
	},
	{
		"id": "sun_beam",
		"symbol": 0, # sun
		"name_key": "SPELL_SUN_BEAM_NAME",
		"universal": false,
		"max_level": 3,
		"cols": [1, 2, 2],
		"bottom_row": [false, false, true],
	},
	{
		"id": "divine_light",
		"symbol": 1, # pyramid
		"name_key": "SPELL_DIVINE_LIGHT_NAME",
		"universal": false,
		"max_level": 3,
		"duration": 5.0,
		"reset_symbol": [-1, 1, 1],
		"gilded": [false, false, true],
	},
	{
		"id": "light_burst",
		"symbol": 4, # eye
		"name_key": "SPELL_LIGHT_BURST_NAME",
		"universal": false,
		"max_level": 3,
		"marks": [1, 2, 3],
		"ring_neighbors": 8,
	},
]
## Anubis's 4 spells (creator, 2026-12-19). Same charge/levels/upgrade rules as Ra; only the effects and the
## casting interaction differ (no draw-to-destroy: the glyph drawings are the spell emblems and the cast gesture).
## Symbols: scarab -> 1, lotus -> 2, ankh -> 3, eye -> 4; sun and pyramid charge every spell (universal).
const ANUBIS_SPELL_ORDER := ["mummy_path", "linen_wrap", "ankh_return", "duat_flames"]
const ANUBIS_SPELLS := [
	{
		"id": "mummy_path",   # 1: colored mummy that walks to a match (Lv.2: 2 targets, Lv.3: 3 + up to 3 negatives)
		"symbol": 2, # scarab
		"name_key": "SPELL_MUMMY_PATH_NAME",
		"universal": false,
		"max_level": 3,
		"targets": [1, 2, 3],
		"negatives": [0, 0, 3],
	},
	{
		"id": "linen_wrap",   # 2: bandages wrap the top, locking the rise there for 5/10/15 s (no recharge while active)
		"symbol": 5, # lotus
		"name_key": "SPELL_LINEN_WRAP_NAME",
		"universal": false,
		"max_level": 3,
		"duration": [5.0, 10.0, 15.0],
	},
	{
		"id": "ankh_return",  # 3: pick one of the last 3/5/5 destroyed blocks (specials from Lv.3) within 3 s and place it
		"symbol": 3, # ankh
		"name_key": "SPELL_ANKH_RETURN_NAME",
		"universal": false,
		"max_level": 3,
		"history": [3, 5, 5],
		"specials": [false, false, true],
		"choose_time": 3.0,
	},
	{
		"id": "duat_flames",  # 4: dark flames; 1/2/3 bottom blocks burn; matching one detonates every block of that symbol
		"symbol": 4, # eye
		"name_key": "SPELL_DUAT_FLAMES_NAME",
		"universal": false,
		"max_level": 3,
		"marks": [1, 2, 3],
	},
]
## Set's 4 spells (creator, 2026-12-24). The drummer: same charge/levels/upgrade rules as Ra and Anubis.
## Symbols: pyramid -> copy beat (1), lotus -> drumming (5), scarab -> drum block (2), eye -> rhythm (4);
## sun and ankh charge every spell (universal).
const SET_SPELL_ORDER := ["copy_beat", "drumming", "drum_block", "rhythm"]
const SET_SPELLS := [
	{
		"id": "copy_beat",   # 1: picked blocks copy onto diagonal neighbours; Lv.3 clears diagonal runs of 3+
		"symbol": 1, # pyramid
		"name_key": "SPELL_COPY_BEAT_NAME",
		"universal": false,
		"max_level": 3,
		"targets": [1, 2, 2],
	},
	{
		"id": "drumming",   # 2: matches hold the rise 1 s more for 5/7/10 s and score x1.25 (no recharge while active)
		"symbol": 5, # lotus
		"name_key": "SPELL_DRUMMING_NAME",
		"universal": false,
		"max_level": 3,
		"duration": [5.0, 7.0, 10.0],
	},
	{
		"id": "drum_block",   # 3: 1/2/3 random plain resting blocks become drums; whole drum taps destroy negative neighbours
		"symbol": 2, # scarab
		"name_key": "SPELL_DRUM_BLOCK_NAME",
		"universal": false,
		"max_level": 3,
		"marks": [1, 2, 3],
	},
	{
		"id": "rhythm",   # 4: rules come in another task
		"symbol": 4, # eye
		"name_key": "SPELL_RHYTHM_NAME",
		"universal": false,
		"max_level": 3,
		"targets": [3, 4, 5],
		"bonus": [0.20, 0.35, 0.50],
	},
]
const HORUS_SPELL_ORDER := ["pull_strings", "free_strings", "set_puppet", "taut_string"]
const HORUS_SPELLS := [
	{"id": "pull_strings", "symbol": 3, "name_key": "SPELL_PULL_STRINGS_NAME", "universal": false, "max_level": 3,
		"swaps": [1, 2, 3], "targets": [1, 2, 3], "negatives": [false, true, true], "bonus": [0.0, 0.0, 0.5]},
	{"id": "free_strings", "symbol": 1, "name_key": "SPELL_FREE_STRINGS_NAME", "universal": false, "max_level": 3,
		"duration": [5.0, 7.0, 10.0], "bonus": [0.0, 0.25, 0.25], "diagonal": [false, false, true]},
	{"id": "set_puppet", "symbol": 0, "name_key": "SPELL_SET_PUPPET_NAME", "universal": false, "max_level": 3,
		"puppets": [1, 2, 2], "targets": [1, 2, 2], "mimics": [3, 4, 5], "bonus": [0, 0, 150], "neighbour_break": [false, false, true]},
	{"id": "taut_string", "symbol": 4, "name_key": "SPELL_TAUT_STRING_NAME", "universal": false, "max_level": 3,
		"strings": [1, 2, 2], "targets": [1, 2, 2], "cascade": [false, false, true]},
]
const SOBEK_SPELL_ORDER := ["high_tide", "hungry_wave", "scaly_block", "open_jaws"]
const SOBEK_SPELLS := [
	{"id": "high_tide", "symbol": 5, "name_key": "SPELL_HIGH_TIDE_NAME", "universal": false, "max_level": 3,
		"rows": [2, 3, 4], "points": [100, 200, 300]},
	{"id": "hungry_wave", "symbol": 3, "name_key": "SPELL_HUNGRY_WAVE_NAME", "universal": false, "max_level": 3,
		"bites": [2, 3, 4], "duration": 10.0},
	{"id": "scaly_block", "symbol": 2, "name_key": "SPELL_SCALY_BLOCK_NAME", "universal": false, "max_level": 3,
		"points": [100, 250, 350], "pick_time": 3.0},
	{"id": "open_jaws", "symbol": 0, "name_key": "SPELL_OPEN_JAWS_NAME", "universal": false, "max_level": 3,
		"duration": [7.0, 11.0, 15.0], "points": [100, 200, 300]},
]
var GODS := [
	{"id": "ra", "accent": Color("e07a2f"), "region": "ra"},
	{"id": "isis", "accent": Color("3f9a6e"), "region": "isis"},
	{"id": "anubis", "accent": Color("8a6bd1"), "region": "anubis"},
	{"id": "set", "accent": Color("b5392c"), "region": "set"},
	{"id": "sobek", "accent": Color("3f8f7a"), "region": "sobek"},
	{"id": "horus", "accent": Color("fce4c6"), "region": "horus"},   # the ivory of his feathers: no other god has it
]

## Whether the Journey (campaign) is open: closed for now ("coming soon"); Endless and the Daily event are the main modes.
## Its code stays; turning this on brings the Journey back (screens, missions and achievements read it); a var only so that the tests can open the Journey.
var JOURNEY_OPEN := false
## Gods bought with gold (creator, 2026-12-31): Anubis 1000, Set 5000. Ra is free; no other way opens them.
const GOD_PRICE := {"anubis": 1000, "set": 5000}
## The OLD unlock rule (phase reached in Endless or the previous region's Trial won by the Journey); kept only so the
## save migration of old profiles can tell which gods they had opened. No current rule reads it.
const GOD_UNLOCK := {"ra": 0, "isis": 2, "anubis": 3, "set": 0}


func god(id: String) -> Dictionary:
	for g in GODS:
		if g.id == id:
			return g
	return GODS[0]


func god_name(id: String) -> String:
	var k := "GOD_%s_NAME" % id.to_upper()
	var s := tr(k)
	return s if s != k else tr("GOD_RA_NAME")


func god_title(id: String) -> String:
	var k := "GOD_%s_TITLE" % id.to_upper()
	var s := tr(k)
	return s if s != k else tr("GOD_RA_TITLE")


const RARITIES := ["common", "rare", "exotic", "legendary"]
var RARITY_COLORS := {"common": Color("c9b48a"), "rare": Color("4fa3e0"), "exotic": Color("2c9a62"), "legendary": Color("f0b429")}
var RARITY_WEIGHTS := {"common": 45, "rare": 30, "exotic": 15, "legendary": 10}


func rarity_name(r: String) -> String:
	return tr("RARITY_" + r.to_upper())


## Longest Sequence window reachable by stacking the Clepsydra relic (base 2 s + 3 copies of +1 s).
const SEQ_WINDOW_MAX := 5.0
## Highest multiplier of a Sequence with no Prosperity Pyramid (x2, x4, x8, x16 and it stays there): with no cap one
## trio is worth a whole phase after ten matches in a row. The level keeps counting for the portraits and the statistics.
const SEQ_MULT_MAX := 16
## Sequence multiplier caps by copies of the Prosperity Pyramid relic (index = copies).
const SEQ_CAPS := [16, 24, 36, 48]


## Multiplier of a Sequence of `level` consecutive matches: 2^(level - 1), up to `cap`.
func seq_mult(level: int, cap := SEQ_MULT_MAX) -> int:
	return mini(cap, 1 << clampi(level - 1, 0, 29))


## Relics. Texts: RELIC_<ID>_NAME/_DESC. `mods` are summed by game_3d.gd.
var RELICS := [
	{"id": "feather_of_maat", "rarity": "common", "stack": true, "mods": {"score_mult": 0.2}},
	{"id": "hourglass", "rarity": "common", "stack": true, "mods": {"rise_mult": 0.9}},
	{"id": "papyrus_sandals", "rarity": "common", "stack": true, "mods": {"combo_mult": 0.3}},
	{"id": "djed_pillar", "rarity": "common", "stack": true, "max_copies": 3, "mods": {"power_mult": 0.15}},
	{"id": "papyrus_scroll", "rarity": "common", "stack": true, "mods": {"chain_mult": 0.25}},
	{"id": "oil_lamp", "rarity": "common", "stack": true, "mods": {"coin_chain": 1}},
	{"id": "copper_bracelet", "rarity": "common", "stack": true, "mods": {"coin_mult": 0.2}},
	{"id": "menat_necklace", "rarity": "common", "stack": true, "mods": {"score_mult": 0.1, "combo_mult": 0.1}},
	{"id": "lotus_cup", "rarity": "common", "stack": true, "mods": {"chain_mult": 0.15, "coin_chain": 1}},
	{"id": "clepsydra", "rarity": "common", "stack": true, "mods": {"seq_bonus": 1.0}},
	{"id": "still_water", "rarity": "common", "stack": true, "mods": {"stop_time": 0.25}},
	{"id": "wepwawet_banner", "rarity": "common", "stack": true, "max_copies": 3, "mods": {"wave_late": 0.15}},
	{"id": "nile_hat", "rarity": "common", "stack": true, "max_copies": 3, "mods": {"hat": 1}},
	{"id": "golden_scarab", "rarity": "rare", "stack": true, "mods": {"coin_mult": 0.5}},
	{"id": "nub_purse", "rarity": "rare", "stack": true, "mods": {"coin_rate": 1}},
	{"id": "was_scepter", "rarity": "rare", "stack": true, "mods": {"chain_mult": 0.6}},
	{"id": "lapis_collar", "rarity": "rare", "stack": true, "mods": {"power_now": 50}},
	{"id": "khepresh_crown", "rarity": "rare", "stack": true, "mods": {"score_mult": 0.35}},
	{"id": "ankh_amulet", "rarity": "rare", "stack": true, "mods": {"power_mult": 0.4}},
	{"id": "ink_pot", "rarity": "rare", "stack": true, "mods": {"ink_bonus": 0.25}},
	{"id": "shen_ring", "rarity": "rare", "stack": true, "max_copies": 3, "mods": {"grace_bonus": 1.0}},
	{"id": "sequence_tithe", "rarity": "rare", "stack": true, "max_copies": 3, "mods": {"tithe": 1}},
	{"id": "vault_of_ptah", "rarity": "rare", "stack": false, "mods": {"vault": 1}},
	{"id": "corner_stone", "rarity": "rare", "stack": false, "mods": {"corner": 1}},
	{"id": "prosperity_pyramid", "rarity": "rare", "stack": true, "max_copies": 3, "mods": {"seq_cap": 1}},
	{"id": "merchant_scales", "rarity": "exotic", "stack": true, "max_copies": 3, "mods": {"scales": 1}},
	{"id": "kyphi_incense", "rarity": "exotic", "stack": true, "max_copies": 3, "mods": {"kyphi": 1}},
	{"id": "shield_of_neith", "rarity": "exotic", "stack": false, "mods": {"neith": 1}},
	{"id": "scribe_brush", "rarity": "exotic", "stack": false, "mods": {"brush": 1}},
	{"id": "fishing_net", "rarity": "exotic", "stack": false, "mods": {"net": 1}},
	{"id": "night_barque", "rarity": "exotic", "stack": false, "mods": {"barque": 1}},
	{"id": "sun_lens", "rarity": "legendary", "stack": false, "mods": {"sun_cols": 1}},
	{"id": "heavy_heart", "rarity": "legendary", "stack": false, "mods": {"free_retry": 1}},
	{"id": "double_crown", "rarity": "legendary", "stack": false, "mods": {"double_power": true}},
	{"id": "book_of_the_dead", "rarity": "legendary", "stack": false, "mods": {"coin_mult": 1.0, "score_mult": 0.2}},
	{"id": "masons_chisel", "rarity": "common", "stack": false, "mods": {"rock_hits": 6, "mummy_hits": 3, "seal_hits": 4}},
	{"id": "echo_sistrum", "rarity": "legendary", "stack": false, "mods": {"echo_sistrum": true}},
]

## Fourth option of the phase choices: a strong bonus with a cost.
var CURSED_RELICS := [
	{"id": "red_crown_of_set", "rarity": "legendary", "stack": false, "cursed": true,
		"mods": {"score_mult": 0.6, "rise_curse": 0.3}},
	{"id": "restless_sands", "rarity": "legendary", "stack": false, "cursed": true,
		"mods": {"chain_bonus_mult": 2.0, "no_stop": true}},
	{"id": "death_mask", "rarity": "legendary", "stack": false, "cursed": true, "mods": {"mask": 1}},
	{"id": "uraeus", "rarity": "legendary", "stack": false, "cursed": true,
		"mods": {"charge_x2": 1, "wave_early": 0.25}},
	{"id": "reversed_ankh", "rarity": "legendary", "stack": false, "cursed": true,
		"mods": {"boss_revive": 1, "rise_curse": 0.15}},
]

var SYNERGIES := [
	{"id": "rhythm_of_the_nile", "ids": ["papyrus_scroll", "was_scepter"], "mods": {"chain_mult": 0.15}},
	{"id": "royal_treasure", "ids": ["oil_lamp", "copper_bracelet"], "mods": {"coin_mult": 0.2}},
	{"id": "divine_fury", "ids": ["djed_pillar", "lapis_collar"], "mods": {"power_mult": 0.1}},
]


func relic_name(id: String) -> String:
	return tr("RELIC_%s_NAME" % id.to_upper())


func relic_desc(id: String) -> String:
	return tr("RELIC_%s_DESC" % id.to_upper())


func synergy_name(id: String) -> String:
	return tr("SYNERGY_%s" % id.to_upper())


const STARTING_COINS := 80

## Ascension: permanent difficulty levels unlocked by the best phase reached.
const ASCENSION_MAX := 3
const ASCENSION_FIRST_LEVEL := 3
const ASCENSION_RISE := 0.1    # the stack rises this much faster per level, in Endless
const ASCENSION_GOLD := 0.1    # and the run pays this much more gold per level


func ascension_unlocked(best_level: int) -> int:
	return clampi(best_level - (ASCENSION_FIRST_LEVEL - 1), 0, ASCENSION_MAX)


## The phase of Endless that opens a level.
func ascension_phase(level: int) -> int:
	return ASCENSION_FIRST_LEVEL + level - 1


## The gold of an Endless run played at this level.
func ascension_gold(gold: int, level: int) -> int:
	return gold + int(gold * level * ASCENSION_GOLD + 0.001)


## Rarity weights per phase: strong rarities gain room with depth.
func relic(id: String) -> Dictionary:
	for r in RELICS:
		if r.id == id:
			return r
	for r in CURSED_RELICS:
		if r.id == id:
			return r
	return {}


## Phase from which Apep starts dropping scales on the stack in Endless; 3D free run: from phase 5.
const APEP_FIRST_LEVEL := 5
## Free-run Apep waves (3D run): first timer 30 s, first interval 36 s, first count 1 rock; active only from phase 5
## (no time bypass: rocks only start once the run reaches phase 5).
const APEP_FIRST_TIMER := 30.0
const APEP_FIRST_INTERVAL := 36.0
const APEP_FIRST_COUNT := 1


## Seconds between free-run Apep waves after a wave at `phase` (36 s at phase 5, 30 s at phase 8, floor 20 s).
func apep_interval_for_phase(phase: int) -> float:
	return maxf(20.0, 36.0 - 2.0 * float(phase - APEP_FIRST_LEVEL))


## Apep rocks announced for the next free-run wave after a wave at `phase` (1 at phases 5-6, 2 at 7-8, 3 at 9-10,
## 4 from phase 11).
func apep_count_for_phase(phase: int) -> int:
	return clampi(1 + (phase - APEP_FIRST_LEVEL) / 2, 1, 4)


## Red mummy waves (3D run): the forecast HUD starts at MUMMY_FIRST_TIMER s with MUMMY_FIRST_INTERVAL s and
## MUMMY_FIRST_COUNT mummies; the wave clock ticks from phase MUMMY_ACTIVE_LEVEL or after MUMMY_ACTIVE_TIME s.
const MUMMY_FIRST_TIMER := 22.0
const MUMMY_FIRST_INTERVAL := 30.0
const MUMMY_FIRST_COUNT := 1
const MUMMY_ACTIVE_LEVEL := 2
const MUMMY_ACTIVE_TIME := 20.0


## Red mummies get rarer as the phase grows (creator, 2026-12-20): the gap between waves grows by 3 s per phase
## above phase 2 (30 s at phase 2, 39 s at phase 5, 54 s at phase 10, 84 s at phase 20).
func mummy_interval_for_phase(phase: int) -> float:
	return 30.0 + 3.0 * float(maxi(0, phase - 2))


## Red mummies announced for the next wave after a wave at `phase` (1 up to phase 7, then 2 from phase 8; max 2).
func mummy_count_for_phase(phase: int) -> int:
	return clampi(1 + phase / 8, 1, 2)


## Whether the red mummy wave clock is ticking at `phase` and run `time` (seconds).
func mummy_wave_active(phase: int, time: float) -> bool:
	return phase >= MUMMY_ACTIVE_LEVEL or time > MUMMY_ACTIVE_TIME

## Negative sand block waves (creator, 2026-12-20): steady and normal — active from phase 2 (no time bypass), a wave
## every SAND_INTERVAL s; each wave brings a random 1-5 blocks, where 5 has chance 10% + 2% per phase (capped at 60%).
const SAND_FIRST_TIMER := 30.0
const SAND_FIRST_INTERVAL := 32.0
const SAND_FIRST_COUNT := 1
const SAND_ACTIVE_LEVEL := 2
const SAND_INTERVAL := 32.0
const SAND_FIVE_BASE := 0.10
const SAND_FIVE_PER_PHASE := 0.02
const SAND_FIVE_CAP := 0.60

## One die per kind of wave: the n-th sand wave of a daily event is the same for everyone, whatever came before it.
const WAVE_KINDS := ["sand", "seal", "ink", "metal", "chameleon"]
var _wave_seed := 0
var _wave_rngs := {}


func _ready() -> void:
	waves_dice([str(randi())])


## Seconds between sand block waves: constant (steady, "mais constante e normal").
func sand_interval_for_phase(_phase: int) -> float:
	return SAND_INTERVAL


## Chance that a sand wave brings 5 blocks at `phase`: 10% + 2% per phase, capped at 60%.
func sand_five_chance(phase: int) -> float:
	return clampf(SAND_FIVE_BASE + SAND_FIVE_PER_PHASE * float(maxi(1, phase)), 0.0, SAND_FIVE_CAP)


## Rolls the sand blocks of a wave at `phase` with `rng`: 1..5. 5 has chance sand_five_chance(phase); the remaining
## chance goes to 1..4, where 1 is always the most likely and 3-4 grow slowly with the phase.
func sand_roll_count(phase: int, rng: RandomNumberGenerator) -> int:
	var p := float(maxi(1, phase))
	var p5 := sand_five_chance(phase)
	var w := [maxf(18.0, 44.0 - 1.4 * p), 30.0, 14.0 + 0.6 * p, 12.0 + 0.6 * p]
	var total := 0.0
	for x in w:
		total += float(x)
	var roll := rng.randf()
	if roll < p5:
		return 5
	var u := (roll - p5) / maxf(0.0001, 1.0 - p5) * total
	var acc := 0.0
	for i in 4:
		acc += float(w[i])
		if u < acc:
			return i + 1
	return 4


## Sand blocks announced for the next wave at `phase` (random 1-5; see sand_roll_count).
func sand_count_for_phase(phase: int) -> int:
	return sand_roll_count(phase, _wave_rngs.sand)


## Whether the sand block wave clock is ticking at `phase` (phase 2 onward).
func sand_wave_active(phase: int, _time: float) -> bool:
	return phase >= SAND_ACTIVE_LEVEL

## Negative seal block waves (creator, 2026-12-20): own wave, only from phase SEAL_ACTIVE_LEVEL = 6 (no time bypass).
## Seal blocks get rarer as the phase grows: the gap between waves grows by 4 s per phase above phase 6 (46 s at phase
## 6, 62 s at phase 10, 102 s at phase 20), and a wave almost always brings 1 block — 2 only very rarely.
const SEAL_FIRST_TIMER := 38.0
const SEAL_FIRST_INTERVAL := 46.0
const SEAL_FIRST_COUNT := 1
const SEAL_ACTIVE_LEVEL := 6
const SEAL_TWO_BASE := 0.02
const SEAL_TWO_PER_PHASE := 0.01
const SEAL_TWO_CAP := 0.10


## Seconds between seal block waves after a wave at `phase` (46 s at phase 6, +4 s per phase above that).
func seal_interval_for_phase(phase: int) -> float:
	return 46.0 + 4.0 * float(maxi(0, phase - SEAL_ACTIVE_LEVEL))


## Chance that a seal wave brings 2 blocks at `phase`: 2% at phase 6, +1% per phase, capped at 10% (very rare).
func seal_two_chance(phase: int) -> float:
	return clampf(SEAL_TWO_BASE + SEAL_TWO_PER_PHASE * float(maxi(0, phase - SEAL_ACTIVE_LEVEL)), 0.0, SEAL_TWO_CAP)


## Rolls the seal blocks of a wave at `phase` with `rng`: 1 almost always, 2 with chance seal_two_chance(phase).
func seal_roll_count(phase: int, rng: RandomNumberGenerator) -> int:
	return 2 if rng.randf() < seal_two_chance(phase) else 1


## Seal blocks announced for the next wave at `phase` (1, very rarely 2; never more than 2).
func seal_count_for_phase(phase: int) -> int:
	return seal_roll_count(phase, _wave_rngs.seal)


## Whether the seal block wave clock is ticking at `phase` (phase 6 onward).
func seal_wave_active(phase: int, _time: float) -> bool:
	return phase >= SEAL_ACTIVE_LEVEL

## Special ink block waves (creator, 2026-12-21): own wave, from phase INK_ACTIVE_LEVEL = 8 (no time bypass). First wave
## 40 s in; the gap between waves is 50 s + 4 s per phase above 8 (50 s at phase 8, 70 s at phase 13); a wave brings 1
## block, or 2 with chance 2% at phase 8 (+1% per phase, capped at 10%); never 3.
const INK_FIRST_TIMER := 40.0
const INK_FIRST_INTERVAL := 50.0
const INK_FIRST_COUNT := 1
const INK_ACTIVE_LEVEL := 8
const INK_TWO_BASE := 0.02
const INK_TWO_PER_PHASE := 0.01
const INK_TWO_CAP := 0.10


## Seconds between ink block waves after a wave at `phase` (50 s at phase 8, +4 s per phase above that).
func ink_interval_for_phase(phase: int) -> float:
	return 50.0 + 4.0 * float(maxi(0, phase - INK_ACTIVE_LEVEL))


## Chance that an ink wave brings 2 blocks at `phase`: 2% at phase 8, +1% per phase, capped at 10%.
func ink_two_chance(phase: int) -> float:
	return clampf(INK_TWO_BASE + INK_TWO_PER_PHASE * float(maxi(0, phase - INK_ACTIVE_LEVEL)), 0.0, INK_TWO_CAP)


## Rolls the ink blocks of a wave at `phase` with `rng`: 1, or 2 with chance ink_two_chance(phase).
func ink_roll_count(phase: int, rng: RandomNumberGenerator) -> int:
	return 2 if rng.randf() < ink_two_chance(phase) else 1


## Ink blocks announced for the next wave at `phase` (1, rarely 2; never more than 2).
func ink_count_for_phase(phase: int) -> int:
	return ink_roll_count(phase, _wave_rngs.ink)


## Whether the ink block wave clock is ticking at `phase` (phase 8 onward).
func ink_wave_active(phase: int, _time: float) -> bool:
	return phase >= INK_ACTIVE_LEVEL


## Negative metal block waves (creator, 2026-12-21): own wave, from phase METAL_ACTIVE_LEVEL = 9 (no time bypass). First
## wave 60 s in; the gap is 60 s - 3 s per phase above 9, never under 40 s; a wave brings 1 block at phases 9-12 and a
## uniform random 1-3 from phase 13 on.
const METAL_FIRST_TIMER := 60.0
const METAL_FIRST_INTERVAL := 60.0
const METAL_MIN_INTERVAL := 40.0
const METAL_INTERVAL_STEP := 3.0
const METAL_ACTIVE_LEVEL := 9
const METAL_MANY_LEVEL := 13
const METAL_MAX_COUNT := 3


## Seconds between metal block waves after a wave at `phase` (60 s at phase 9, 3 s less per phase, floor 40 s).
func metal_interval_for_phase(phase: int) -> float:
	return maxf(METAL_MIN_INTERVAL, METAL_FIRST_INTERVAL - METAL_INTERVAL_STEP * float(maxi(0, phase - METAL_ACTIVE_LEVEL)))


## Rolls the metal blocks of a wave at `phase` with `rng`: 1 up to phase 12, uniform 1..3 from phase 13.
func metal_roll_count(phase: int, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(1, METAL_MAX_COUNT) if phase >= METAL_MANY_LEVEL else 1


## Metal blocks announced for the next wave at `phase` (see metal_roll_count).
func metal_count_for_phase(phase: int) -> int:
	return metal_roll_count(phase, _wave_rngs.metal)


## Whether the metal block wave clock is ticking at `phase` (phase 9 onward).
func metal_wave_active(phase: int, _time: float) -> bool:
	return phase >= METAL_ACTIVE_LEVEL


## Special chameleon block waves (creator, 2026-12-22): own wave, from phase CHAMELEON_ACTIVE_LEVEL = 7 (no time bypass). First
## wave 36 s in; the gap is 48 s + 3 s per phase above 7; a wave brings 1 block, or 2 with chance 5% at phase 7 (+1% per phase,
## capped at 15%); never 3.
const CHAMELEON_FIRST_TIMER := 36.0
const CHAMELEON_FIRST_INTERVAL := 48.0
const CHAMELEON_INTERVAL_STEP := 3.0
const CHAMELEON_FIRST_COUNT := 1
const CHAMELEON_ACTIVE_LEVEL := 7
const CHAMELEON_TWO_BASE := 0.05
const CHAMELEON_TWO_PER_PHASE := 0.01
const CHAMELEON_TWO_CAP := 0.15


## Seconds between chameleon waves after a wave at `phase` (48 s at phase 7, +3 s per phase above that).
func chameleon_interval_for_phase(phase: int) -> float:
	return CHAMELEON_FIRST_INTERVAL + CHAMELEON_INTERVAL_STEP * float(maxi(0, phase - CHAMELEON_ACTIVE_LEVEL))


## Chance that a chameleon wave brings 2 blocks at `phase`.
func chameleon_two_chance(phase: int) -> float:
	return clampf(CHAMELEON_TWO_BASE + CHAMELEON_TWO_PER_PHASE * float(maxi(0, phase - CHAMELEON_ACTIVE_LEVEL)), 0.0, CHAMELEON_TWO_CAP)


## Rolls the chameleon blocks of a wave at `phase` with `rng`: 1, or 2 with chance chameleon_two_chance(phase).
func chameleon_roll_count(phase: int, rng: RandomNumberGenerator) -> int:
	return 2 if rng.randf() < chameleon_two_chance(phase) else 1


## Chameleon blocks announced for the next wave at `phase`.
func chameleon_count_for_phase(phase: int) -> int:
	return chameleon_roll_count(phase, _wave_rngs.chameleon)


## Whether the chameleon wave clock is ticking at `phase` (phase 7 onward).
func chameleon_wave_active(phase: int, _time: float) -> bool:
	return phase >= CHAMELEON_ACTIVE_LEVEL


static func spell_list(god_id: String) -> Array:
	if god_id == "set":
		return SET_SPELLS
	if god_id == "horus":
		return HORUS_SPELLS
	if god_id == "sobek":
		return SOBEK_SPELLS
	return ANUBIS_SPELLS if god_id == "anubis" else RA_SPELLS


static func spell_order(god_id: String) -> Array:
	if god_id == "set":
		return SET_SPELL_ORDER
	if god_id == "horus":
		return HORUS_SPELL_ORDER
	if god_id == "sobek":
		return SOBEK_SPELL_ORDER
	return ANUBIS_SPELL_ORDER if god_id == "anubis" else ["line_cut", "sun_beam", "divine_light", "light_burst"]


func spell_def(id: String) -> Dictionary:
	for sp in RA_SPELLS:
		if sp.id == id:
			return sp
	for sp in ANUBIS_SPELLS:
		if sp.id == id:
			return sp
	for sp in SET_SPELLS:
		if sp.id == id:
			return sp
	for sp in HORUS_SPELLS:
		if sp.id == id:
			return sp
	for sp in SOBEK_SPELLS:
		if sp.id == id:
			return sp
	return {}


func spell_name(id: String) -> String:
	var sp := spell_def(id)
	return id if sp.is_empty() else tr(String(sp.name_key))


## The daily event open now (GDD §8.2, scripts/modes/daily_event.gd): same seed, god and modifiers for everyone with the
## same event date. Loaded by path: that script reads this one.
func daily_run() -> Dictionary:
	return load("res://scripts/modes/daily_event.gd").current()


## State of the dice of the waves of negative blocks, as text ([seed, one state per kind]); with an argument it is put back
## (only the seed: they start over). The daily
## event starts them from its own seed: the waves are the same for everyone.
func waves_dice(back := []) -> Array:
	if back.size() >= 1:
		_wave_seed = String(back[0]).to_int()
		for i in WAVE_KINDS.size():
			var die := RandomNumberGenerator.new()
			die.seed = hash([_wave_seed, WAVE_KINDS[i]])
			if back.size() == WAVE_KINDS.size() + 1:
				die.state = String(back[i + 1]).to_int()
			_wave_rngs[WAVE_KINDS[i]] = die
	return [str(_wave_seed)] + WAVE_KINDS.map(func(k): return str(_wave_rngs[k].state))


## Free-run phases (creator, 2026-12-21): phases 1-8 follow PHASE_POINTS_BASE (points needed to ENTER phase n =
## PHASE_POINTS_BASE[n - 1]); there is no maximum phase, every phase above 8 needs PHASE_STEP_ABOVE_8 more points
## than the previous one (phase 9 = 70,000, 10 = 85,000, 20 = 235,000, 32 = 415,000).
const PHASE_POINTS_BASE := [0, 2500, 6500, 12000, 19000, 28000, 40000, 55000]
const PHASE_STEP_ABOVE_8 := 15000
## Phase (stage level in the Journey) from which the lotus joins the first five symbols.
const LOTUS_PHASE := 3
## Rarity weights stop changing at this phase (creator, 2026-12-21).
const RARITY_FREEZE_PHASE := 8


## Score needed to enter phase `n` (n >= 1).
func phase_start_points(n: int) -> int:
	if n <= 1:
		return 0
	if n <= PHASE_POINTS_BASE.size():
		return int(PHASE_POINTS_BASE[n - 1])
	return int(PHASE_POINTS_BASE[PHASE_POINTS_BASE.size() - 1]) + PHASE_STEP_ABOVE_8 * (n - PHASE_POINTS_BASE.size())


## Roman numeral of a phase (full Roman numerals, no cap: XI, XII, XX, XXXII...). Empty for n < 1.
func roman(n: int) -> String:
	if n < 1:
		return ""
	var vals := [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1]
	var syms := ["M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"]
	var out := ""
	var left := n
	for i in vals.size():
		while left >= int(vals[i]):
			out += String(syms[i])
			left -= int(vals[i])
	return out


## Rarity weights per phase: strong rarities gain room with depth (frozen at RARITY_FREEZE_PHASE).
func weights_for_level(level: int) -> Dictionary:
	var t := maxi(0, mini(level, RARITY_FREEZE_PHASE) - 1)
	return {"common": maxi(15, 45 - 5 * t), "rare": 30 + 2 * t, "exotic": 15 + 2 * t, "legendary": 10 + 3 * t}


## Picks an id from the list weighted by rarity. `weights` replaces the base weights and `copies` lowers the
## weight of relics already owned (soft anti-duplicate).
func weighted_pick(ids: Array, rng: RandomNumberGenerator, weights: Dictionary = {}, copies: Dictionary = {}) -> String:
	var vals := []
	var total := 0.0
	for id in ids:
		var r: Dictionary = relic(id)
		var w := float(weights.get(r.rarity, RARITY_WEIGHTS[r.rarity]))
		var n := int(copies.get(id, 0))
		w /= 1.0 + 0.5 * float(n)
		vals.append(w)
		total += w
	if total <= 0.0 or ids.is_empty():
		return ids[ids.size() - 1] if not ids.is_empty() else ""
	var x := rng.randf_range(0.0, total)
	for i in ids.size():
		x -= vals[i]
		if x <= 0.0:
			return ids[i]
	return ids[ids.size() - 1]


## Old (Portuguese) ids from the prototype saves -> new ids.
const LEGACY_IDS := {
	"pena_maat": "feather_of_maat", "ampulheta": "hourglass", "sandalias": "papyrus_sandals",
	"pilar_djed": "djed_pillar", "rolo_papiro": "papyrus_scroll", "lamparina": "oil_lamp",
	"bracelete": "copper_bracelet", "escaravelho_ouro": "golden_scarab", "cetro_was": "was_scepter",
	"colar_lapis": "lapis_collar", "coracao_pesado": "heavy_heart", "coroa_dupla": "double_crown",
	"coroa_espinhos": "red_crown_of_set",
}
