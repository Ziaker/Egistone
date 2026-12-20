extends Node
## Static game data: symbols, gods, sky items, relics, chambers and the difficulty curve.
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


## The eight gods. `accent` is the god's single UI signature color (docs/ui-motion-direction.md):
## hues of Egyptian pigments at full strength. Texts: GOD_<ID>_NAME/_TITLE, POWER_<ID>_NAME/_DESC, PASSIVE_<ID>.
const GOD_IDS := ["ra", "isis", "anubis", "horus", "thoth", "sekhmet", "set", "bastet"]
## Currently playable gods in the overhauled 3D mode.
const ACTIVE_GOD_IDS := ["ra", "anubis"]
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
var GODS := [
	{"id": "ra", "accent": Color("e07a2f"), "region": "ra"},
	{"id": "isis", "accent": Color("3f9a6e"), "region": "isis"},
	{"id": "anubis", "accent": Color("8a6bd1"), "region": "anubis"},
	{"id": "horus", "accent": Color("2f5fc8"), "region": "horus"},
	{"id": "thoth", "accent": Color("8a86d6"), "region": "thoth"},
	{"id": "sekhmet", "accent": Color("e8b13a"), "region": "sekhmet"},
	{"id": "set", "accent": Color("b5392c"), "region": "set"},
	{"id": "bastet", "accent": Color("2fa8a0"), "region": "bastet"},
]

## Phase (Endless) the player must have reached once to unlock each god, until the Journey frees them.
const GOD_UNLOCK := {"ra": 0, "isis": 2, "anubis": 3, "horus": 4, "thoth": 5, "sekhmet": 6, "set": 7, "bastet": 8}

## Passive numbers (one place, so balance edits stay local).
const PASSIVE := {
	"ra_score": 0.15, "isis_chain_power": 0.5, "horus_item_rate": 1.25,
	"thoth_freeze": 1.5, "sekhmet_combo4": 0.5, "set_score": 0.4, "set_rise": 1.15, "bastet_gold": 0.25,
}


func god(id: String) -> Dictionary:
	for g in GODS:
		if g.id == id:
			return g
	return GODS[0]


func god_name(id: String) -> String:
	return tr("GOD_%s_NAME" % id.to_upper())


func god_title(id: String) -> String:
	return tr("GOD_%s_TITLE" % id.to_upper())


func has_power(id: String) -> bool:
	var k := "POWER_%s_NAME" % id.to_upper()
	return tr(k) != k


func has_passive(id: String) -> bool:
	var k := "PASSIVE_%s" % id.to_upper()
	return tr(k) != k


func power_name(id: String) -> String:
	var k := "POWER_%s_NAME" % id.to_upper()
	var s := tr(k)
	return "" if s == k else s


func power_desc(id: String) -> String:
	var k := "POWER_%s_DESC" % id.to_upper()
	var s := tr(k)
	return "" if s == k else s


func passive_desc(id: String) -> String:
	var k := "PASSIVE_%s" % id.to_upper()
	var s := tr(k)
	return "" if s == k else s


## The six cards of the left pillar explain ONLY the god in play: power, passive, three items, how to use the power.
## Gods waiting for their kit (Anubis zeroed on 2026-12-19) simply list no cards.
func symbol_info(god_id: String) -> Array:
	var col: Color = god(god_id).accent
	var out := []
	if has_power(god_id):
		out.append({"title": "%s · %s" % [god_name(god_id), power_name(god_id)], "text": power_desc(god_id), "color": col})
	if has_passive(god_id):
		out.append({"title": tr("INFO_PASSIVE_TITLE") % god_name(god_id), "text": passive_desc(god_id), "color": col})
	for it in ITEMS[god_id]:
		out.append({"title": item_name(it.id), "text": item_desc(it.id), "color": col})
	if has_power(god_id):
		out.append({"title": tr("INFO_POWER_HOWTO_TITLE"), "text": tr("INFO_POWER_HOWTO") % power_name(god_id), "color": col})
	return out


const RARITIES := ["common", "rare", "legendary"]
var RARITY_COLORS := {"common": Color("c9b48a"), "rare": Color("4fa3e0"), "legendary": Color("f0b429")}
var RARITY_WEIGHTS := {"common": 60, "rare": 30, "legendary": 10}


func rarity_name(r: String) -> String:
	return tr("RARITY_" + r.to_upper())


## Longest Sequence window reachable by stacking the Clepsydra relic (base 2 s + 3 copies of +1 s).
const SEQ_WINDOW_MAX := 5.0

## Relics. Texts: RELIC_<ID>_NAME/_DESC. `mods` are summed by game.gd.
var RELICS := [
	{"id": "feather_of_maat", "rarity": "common", "stack": true, "mods": {"score_mult": 0.2}},
	{"id": "hourglass", "rarity": "common", "stack": true, "mods": {"rise_mult": 0.9}},
	{"id": "papyrus_sandals", "rarity": "common", "stack": true, "mods": {"combo_mult": 0.3}},
	{"id": "djed_pillar", "rarity": "common", "stack": true, "mods": {"power_mult": 0.25}},
	{"id": "papyrus_scroll", "rarity": "common", "stack": true, "mods": {"chain_mult": 0.25}},
	{"id": "oil_lamp", "rarity": "common", "stack": true, "mods": {"coin_chain": 1}},
	{"id": "copper_bracelet", "rarity": "common", "stack": true, "mods": {"coin_mult": 0.2}},
	{"id": "menat_necklace", "rarity": "common", "stack": true, "mods": {"score_mult": 0.1, "combo_mult": 0.1}},
	{"id": "lotus_cup", "rarity": "common", "stack": true, "mods": {"chain_mult": 0.15, "coin_chain": 1}},
	{"id": "clepsydra", "rarity": "common", "stack": true, "mods": {"seq_bonus": 1.0}},
	{"id": "still_water", "rarity": "common", "stack": true, "mods": {"stop_time": 0.25}},
	{"id": "golden_scarab", "rarity": "rare", "stack": true, "mods": {"coin_mult": 0.5}},
	{"id": "nub_purse", "rarity": "rare", "stack": true, "mods": {"coin_rate": 1}},
	{"id": "was_scepter", "rarity": "rare", "stack": true, "mods": {"chain_mult": 0.6}},
	{"id": "lapis_collar", "rarity": "rare", "stack": true, "mods": {"power_now": 50}},
	{"id": "khepresh_crown", "rarity": "rare", "stack": true, "mods": {"score_mult": 0.35}},
	{"id": "ankh_amulet", "rarity": "rare", "stack": true, "mods": {"power_mult": 0.4}},
	{"id": "eye_of_ra_amulet", "rarity": "rare", "stack": true, "mods": {"item_rate": 0.25}},
	{"id": "ink_pot", "rarity": "rare", "stack": true, "mods": {"ink_bonus": 0.25}},
	{"id": "sun_lens", "rarity": "legendary", "stack": false, "mods": {"sun_cols": 1}},
	{"id": "heavy_heart", "rarity": "legendary", "stack": false, "mods": {"free_retry": 1}},
	{"id": "double_crown", "rarity": "legendary", "stack": false, "mods": {"double_power": true}},
	{"id": "book_of_the_dead", "rarity": "legendary", "stack": false, "mods": {"coin_mult": 1.0, "score_mult": 0.2}},
	{"id": "masons_chisel", "rarity": "legendary", "stack": false, "mods": {"rock_hits": 6}},
	{"id": "echo_sistrum", "rarity": "legendary", "stack": false, "mods": {"echo_sistrum": true}},
]

## Fourth option of the phase choices: a strong bonus with a cost.
var CURSED_RELICS := [
	{"id": "red_crown_of_set", "rarity": "legendary", "stack": false, "cursed": true,
		"mods": {"score_mult": 0.6, "rise_curse": 0.3}},
	{"id": "coil_of_apep", "rarity": "legendary", "stack": false, "cursed": true,
		"mods": {"score_mult": 0.8, "item_rate": -0.5}},
	{"id": "restless_sands", "rarity": "legendary", "stack": false, "cursed": true,
		"mods": {"chain_bonus_mult": 2.0, "no_stop": true}},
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


var STARTING_RELICS := ["feather_of_maat", "hourglass", "papyrus_sandals", "djed_pillar", "papyrus_scroll", "clepsydra"]
const ALTAR_COST := 40
const ALTAR_REFUND := 15
const STARTING_COINS := 80

## Ascension: permanent difficulty levels unlocked by the best phase reached.
const ASCENSION_MAX := 3
const ASCENSION_FIRST_LEVEL := 3
const ASCENSION_RISE := 0.1


func ascension_unlocked(best_level: int) -> int:
	return clampi(best_level - (ASCENSION_FIRST_LEVEL - 1), 0, ASCENSION_MAX)


## Sky items: 3 per god, all act on the board. Texts: ITEM_<ID>_NAME/_DESC.
var ITEMS := {
	"ra": [
		{"id": "sun_ray", "weight": 3, "min_level": 1},
		{"id": "flaming_disk", "weight": 2, "min_level": 2},
		{"id": "fire_rain", "weight": 1, "min_level": 3},
	],
	"isis": [
		{"id": "tyet_knot", "weight": 3, "min_level": 1},
		{"id": "nile_water", "weight": 2, "min_level": 2},
		{"id": "wings_of_isis", "weight": 1, "min_level": 3},
	],
	"anubis": [],   # zeroed 2026-12-19: to be rebuilt from scratch
	"horus": [
		{"id": "falcon_feather", "weight": 3, "min_level": 1},
		{"id": "wedjat_eye", "weight": 2, "min_level": 2},
		{"id": "talon", "weight": 1, "min_level": 3},
	],
	"thoth": [
		{"id": "crescent_moon", "weight": 3, "min_level": 1},
		{"id": "ibis", "weight": 2, "min_level": 2},
		{"id": "scribes_reed", "weight": 1, "min_level": 3},
	],
	"sekhmet": [
		{"id": "flame", "weight": 3, "min_level": 1},
		{"id": "spear", "weight": 2, "min_level": 2},
		{"id": "hot_breath", "weight": 1, "min_level": 3},
	],
	"set": [
		{"id": "whirlwind", "weight": 3, "min_level": 1},
		{"id": "sets_bolt", "weight": 2, "min_level": 2},
		{"id": "red_sand", "weight": 1, "min_level": 3},
	],
	"bastet": [
		{"id": "sistrum", "weight": 3, "min_level": 1},
		{"id": "yarn", "weight": 2, "min_level": 2},
		{"id": "feline_gaze", "weight": 1, "min_level": 3},
	],
}
const ITEM_MIN_TIME := 25.0
const ITEM_MAX_TIME := 40.0
const FIRST_LEVEL_SCORE := 500.0
const LEVEL_SCORE_GROWTH := 1.5


func all_item_ids() -> Array:
	var out := []
	for g in GOD_IDS:
		for it in ITEMS[g]:
			out.append(it.id)
	return out


func item(id: String) -> Dictionary:
	for g in ITEMS:
		for it in ITEMS[g]:
			if it.id == id:
				return it
	return {}


func item_name(id: String) -> String:
	return tr("ITEM_%s_NAME" % id.to_upper())


func item_desc(id: String) -> String:
	return tr("ITEM_%s_DESC" % id.to_upper())


func relic(id: String) -> Dictionary:
	for r in RELICS:
		if r.id == id:
			return r
	for r in CURSED_RELICS:
		if r.id == id:
			return r
	return {}


func roll_rarity(rng: RandomNumberGenerator) -> String:
	var total := 0
	for k in RARITY_WEIGHTS:
		total += RARITY_WEIGHTS[k]
	var x := rng.randi_range(1, total)
	for k in RARITY_WEIGHTS:
		x -= RARITY_WEIGHTS[k]
		if x <= 0:
			return k
	return "common"


## Difficulty curve per phase. Phase 1 values are the tuned prototype values.
const LEVEL_HANG := 0.25
const LEVEL_GRACE := 1.6
const LEVEL_ITEM_MIN := 25.0
const LEVEL_ITEM_MAX := 40.0

## Phase from which Apep starts dropping scales on the stack in Endless (GDD §4).
const APEP_FIRST_LEVEL := 4

## Red mummy waves (3D run): the forecast HUD starts at MUMMY_FIRST_TIMER s with MUMMY_FIRST_INTERVAL s and
## MUMMY_FIRST_COUNT mummies; the wave clock ticks from phase MUMMY_ACTIVE_LEVEL or after MUMMY_ACTIVE_TIME s.
const MUMMY_FIRST_TIMER := 22.0
const MUMMY_FIRST_INTERVAL := 30.0
const MUMMY_FIRST_COUNT := 1
const MUMMY_ACTIVE_LEVEL := 2
const MUMMY_ACTIVE_TIME := 20.0


## Seconds between red mummy waves after a wave at `phase` (34 s at phase 2, 30 s at phase 4, floor 20 s).
func mummy_interval_for_phase(phase: int) -> float:
	return maxf(20.0, 38.0 - 2.0 * float(phase))


## Red mummies announced for the next wave after a wave at `phase` (1, then 2 from phase 2, up to 3 from phase 4).
func mummy_count_for_phase(phase: int) -> int:
	return clampi(1 + phase / 2, 1, 3)


## Whether the red mummy wave clock is ticking at `phase` and run `time` (seconds).
func mummy_wave_active(phase: int, time: float) -> bool:
	return phase >= MUMMY_ACTIVE_LEVEL or time > MUMMY_ACTIVE_TIME

## Negative sand block waves: the burnt-yellow forecast card starts at SAND_FIRST_TIMER s with SAND_FIRST_INTERVAL s
## and SAND_FIRST_COUNT blocks; the wave clock ticks from phase SAND_ACTIVE_LEVEL or after SAND_ACTIVE_TIME s.
const SAND_FIRST_TIMER := 34.0
const SAND_FIRST_INTERVAL := 40.0
const SAND_FIRST_COUNT := 1
const SAND_ACTIVE_LEVEL := 3
const SAND_ACTIVE_TIME := 30.0


## Seconds between sand block waves after a wave at `phase` (38 s at phase 3, 32 s at phase 6, floor 24 s).
func sand_interval_for_phase(phase: int) -> float:
	return maxf(24.0, 44.0 - 2.0 * float(phase))


## Sand blocks announced for the next wave after a wave at `phase` (1, then 2 from phase 4, up to 3 from phase 7).
func sand_count_for_phase(phase: int) -> int:
	return clampi(1 + (phase - 1) / 3, 1, 3)


## Whether the sand block wave clock is ticking at `phase` and run `time` (seconds).
func sand_wave_active(phase: int, time: float) -> bool:
	return phase >= SAND_ACTIVE_LEVEL or time > SAND_ACTIVE_TIME

## Negative seal block waves: own wave, separate from sand and Apep. The forecast card starts at SEAL_FIRST_TIMER s
## with SEAL_FIRST_INTERVAL s and SEAL_FIRST_COUNT block; the clock ticks from phase SEAL_ACTIVE_LEVEL or after
## SEAL_ACTIVE_TIME s (the same gate as the sand wave).
const SEAL_FIRST_TIMER := 38.0
const SEAL_FIRST_INTERVAL := 46.0
const SEAL_FIRST_COUNT := 1
const SEAL_ACTIVE_LEVEL := 3
const SEAL_ACTIVE_TIME := 30.0


## Seconds between seal block waves after a wave at `phase` (40 s at phase 3, 34 s at phase 6, floor 26 s).
func seal_interval_for_phase(phase: int) -> float:
	return maxf(26.0, 46.0 - 2.0 * float(phase))


## Seal blocks announced for the next wave after a wave at `phase` (1, then 2 from phase 5, up to 3 from phase 9).
func seal_count_for_phase(phase: int) -> int:
	return clampi(1 + (phase - 1) / 4, 1, 3)


## Whether the seal block wave clock is ticking at `phase` and run `time` (seconds).
func seal_wave_active(phase: int, time: float) -> bool:
	return phase >= SEAL_ACTIVE_LEVEL or time > SEAL_ACTIVE_TIME

const CHAMBERS := [
	{"id": "sands", "power_bonus": 0.0, "rise_bonus": 0.0, "item_speed": 1.0},
	{"id": "fire", "power_bonus": 0.1, "rise_bonus": 0.0, "item_speed": 1.0},
	{"id": "wind", "power_bonus": 0.0, "rise_bonus": 0.0, "item_speed": 1.3},
	{"id": "duat", "power_bonus": 0.0, "rise_bonus": 0.1, "item_speed": 1.0},
]


func chamber_name(ch: Dictionary) -> String:
	return tr("CHAMBER_%s" % String(ch.id).to_upper())


func chamber_for_level(level: int) -> Dictionary:
	return CHAMBERS[clampi(level - 2, 0, CHAMBERS.size() - 1)]


func level_params(level: int) -> Dictionary:
	var t := maxi(0, level - 1)
	return {"hang": maxf(0.15, LEVEL_HANG - 0.02 * t),
		"grace": maxf(1.0, LEVEL_GRACE - 0.1 * t),
		"item_min": maxf(15.0, LEVEL_ITEM_MIN - 1.0 * t),
		"item_max": maxf(24.0, LEVEL_ITEM_MAX - 2.0 * t),
		"chamber": chamber_for_level(level)}


static func spell_list(god_id: String) -> Array:
	return ANUBIS_SPELLS if god_id == "anubis" else RA_SPELLS


static func spell_order(god_id: String) -> Array:
	return ANUBIS_SPELL_ORDER if god_id == "anubis" else ["line_cut", "sun_beam", "divine_light", "light_burst"]


func spell_def(id: String) -> Dictionary:
	for sp in RA_SPELLS:
		if sp.id == id:
			return sp
	for sp in ANUBIS_SPELLS:
		if sp.id == id:
			return sp
	return {}


func spell_name(id: String) -> String:
	var sp := spell_def(id)
	return id if sp.is_empty() else tr(String(sp.name_key))


## Daily run: same seed (UTC date) and same active god for everyone on the same day.
func daily_run() -> Dictionary:
	var date := Time.get_date_dict_from_system(true)
	var seed_value := int(date.year) * 10000 + int(date.month) * 100 + int(date.day)
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var gid: String = ACTIVE_GOD_IDS[r.randi_range(0, ACTIVE_GOD_IDS.size() - 1)]
	return {"seed": seed_value, "god": gid}


## Rarity weights per phase: strong rarities gain room with depth.
func weights_for_level(level: int) -> Dictionary:
	var t := maxi(0, level - 1)
	return {"common": maxi(30, 60 - 5 * t), "rare": 30 + 2 * t, "legendary": 10 + 3 * t}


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


## Sky item: only items unlocked at the current phase, stronger ones weigh less.
func pick_item(god_id: String, level: int, rng: RandomNumberGenerator) -> String:
	var pool := []
	var weights := []
	var total := 0.0
	for it in ITEMS[god_id]:
		if level < int(it.min_level):
			continue
		var w := float(it.weight)
		pool.append(it.id)
		weights.append(w)
		total += w
	if pool.is_empty():
		return ITEMS[god_id][0].id if not ITEMS[god_id].is_empty() else ""
	var x := rng.randf_range(0.0, total)
	for i in pool.size():
		x -= weights[i]
		if x <= 0.0:
			return pool[i]
	return pool[pool.size() - 1]


## Old (Portuguese) ids from the prototype saves -> new ids.
const LEGACY_IDS := {
	"pena_maat": "feather_of_maat", "ampulheta": "hourglass", "sandalias": "papyrus_sandals",
	"pilar_djed": "djed_pillar", "rolo_papiro": "papyrus_scroll", "lamparina": "oil_lamp",
	"bracelete": "copper_bracelet", "escaravelho_ouro": "golden_scarab", "cetro_was": "was_scepter",
	"colar_lapis": "lapis_collar", "coracao_pesado": "heavy_heart", "coroa_dupla": "double_crown",
	"coroa_espinhos": "red_crown_of_set",
}
