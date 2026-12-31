extends RefCounted
## The entries of the Codex (GDD §9): gods, spells, relics, blocks and enemies. An entry is a Dictionary:
##   id, group, name, tag (one line of capitals), what (the rule, with today's numbers), lore (one true sentence about
##   Egypt), met (the player already saw it), hint (how to meet it), art {kind, id}
## Numbers are read from the consts the game itself uses, never typed here. What the player has not met keeps its secret:
## the screen shows a shadow, "???" and the hint. `block_seen_<id>` and `boss_seen_<god>` are written by note_block / note_boss.

const SpellCtl = preload("res://scripts/spells/spell_controller.gd")
const GROUPS := ["gods", "spells", "relics", "blocks", "enemies"]
const STONE := "res://assets/art/codex/%s.png"
## Every kind of block, in the order of the page. The last three come with the market and the chameleon with its own wave:
## they show only when the game has them.
const BLOCKS := ["sun", "pyramid", "scarab", "ankh", "eye", "lotus", "wild", "gold", "coin", "radiant", "light_burst",
	"walk", "burn", "ink", "chameleon", "mummy", "mummyblue", "scale", "sand", "seal", "metal", "eclipse", "vessel", "livingink"]
const CATEGORY := {"wild": "UNIVERSAL", "mummy": "NEGATIVE", "mummyblue": "NEGATIVE", "scale": "NEGATIVE", "sand": "NEGATIVE",
	"seal": "NEGATIVE", "metal": "NEGATIVE", "eclipse": "SHOP", "vessel": "SHOP", "livingink": "SHOP"}
## Symbol under each special kind in its picture (tests/bake_codex_stones.gd).
const PICTURE_SYMBOL := {"wild": "eye", "gold": "ankh", "coin": "lotus", "radiant": "sun", "light_burst": "scarab", "walk": "pyramid",
	"burn": "eye", "sand": "sun", "metal": "ankh", "chameleon": "scarab", "eclipse": "pyramid", "vessel": "eye", "livingink": "lotus"}
const SHOP_EFFECTS := "res://scripts/modes/shop_effects.gd"


# ---------------- what the player has met ----------------

## Id of a block of the board, as the Codex names it.
static func block_id(b: Dictionary) -> String:
	var sp := String(b.get("sp", ""))
	if int(b.get("walk", 0)) != 0:
		return "walk"
	if sp == "mummy":
		return "mummyblue" if bool(b.get("fire", false)) else "mummy"
	if sp != "":
		return sp
	if bool(b.get("burn", false)):
		return "burn"
	return Data.SYMBOLS[clampi(int(b.get("t", 0)), 0, Data.SYMBOLS.size() - 1)]


## A block showed up on the player's board (called by game_3d whenever a piece takes a new look).
static func note_block(b: Dictionary) -> void:
	var key := "block_seen_" + block_id(b)
	if Save.stat(key) == 0:
		Save.stat_max(key, 1)


static func note_boss(god: String) -> void:
	Save.stat_max("boss_seen_" + god, 1)


static func _stat(keys: Array) -> bool:
	return keys.any(func(k): return Save.stat(k) > 0)


static func block_met(id: String) -> bool:
	var also: Array = {"coin": ["coin_blocks"], "scale": ["rocks_broken", "scales_cracked"]}.get(id, [])
	return _stat(["block_seen_" + id, "blocks_" + id, "cleared_" + id] + also)


static func boss_met(god: String) -> bool:
	return _stat(["boss_seen_" + god, "boss_wins_" + god])


static func god_met(god: String) -> bool:
	return (god in Data.STORY_GOD_IDS and Save.is_god_unlocked(god)) or boss_met(god)


## Picked once in a run (no relic is locked any more).
static func relic_met(id: String) -> bool:
	return _stat(["relic_seen_" + id])


# ---------------- what the game has today ----------------

static func block_known(id: String) -> bool:
	if id == "chameleon":
		return _has("BLOCK_CHAMELEON_NAME") and _has("BLOCK_CHAMELEON_DESC")
	if CATEGORY.get(id, "") == "SHOP":
		return ResourceLoader.exists(SHOP_EFFECTS)
	return true


static func _has(key: String) -> bool:
	return _tr(key) != key


# ---------------- pictures ----------------

static func bake_symbol(id: String) -> int:
	return maxi(0, Data.SYMBOLS.find(PICTURE_SYMBOL.get(id, id)))


## Turns a plain block into the kind `id`, for the picture.
static func dress(b: Dictionary, id: String) -> void:
	match id:
		"walk":
			b.walk = 1
		"burn":
			b.burn = true
		"mummyblue":
			b.sp = "mummy"
			b.fire = true
		_:
			if not id in Data.SYMBOLS:
				b.sp = id


# ---------------- entries ----------------

static func entries(group: String) -> Array:
	var out := []
	match group:
		"gods":
			for g in Data.GOD_IDS:
				out.append(_god(g))
		"spells":
			for g in Data.STORY_GOD_IDS:
				for sid in Data.spell_order(g):
					out.append(_spell(g, sid))
		"relics":
			for r in Data.RELICS + Data.CURSED_RELICS:
				out.append(_relic(r))
		"blocks":
			for id in BLOCKS:
				# a kind with no picture yet would be an empty frame: it waits for the next run of the bake
				if block_known(id) and ResourceLoader.exists(STONE % id):
					out.append(_block(id))
		"enemies":
			out.append(_apep())
			for g in Data.GOD_IDS:
				# a boss with no picture yet would be an empty frame: he waits for his art
				if Journey.CURSES.has(g) and ResourceLoader.exists("res://assets/ui/hud_b/reactions/%s_magia.png" % g):
					out.append(_boss(g))
	return out


static func count_met(list: Array) -> int:
	return list.filter(func(e): return e.met).size()


## [met, all] over the five groups.
static func totals() -> Vector2i:
	var t := Vector2i.ZERO
	for g in GROUPS:
		var l := entries(g)
		t += Vector2i(count_met(l), l.size())
	return t


static func _entry(group: String, id: String, name: String, tag: String, what: String, lore: String, met: bool, hint: String,
		art: Dictionary) -> Dictionary:
	return {"group": group, "id": id, "name": name, "tag": tag, "what": what, "lore": lore, "met": met, "hint": hint, "art": art}


static func _tr(key: String) -> String:
	return String(TranslationServer.translate(key))


static func _lore(key: String) -> String:
	return _tr("CODEX_LORE_" + key.to_upper())


static func _god(g: String) -> Dictionary:
	var what := _tr("CODEX_HINT_GOD_SOON")
	var hint := what
	if g in Data.STORY_GOD_IDS:
		what = _tr("CODEX_GOD_WHAT") % ", ".join(Data.spell_order(g).map(func(s): return Data.spell_name(s)))
		hint = _tr("GODS_LOCKED") % [Data.god_name(g), StoneUi.group(int(Data.GOD_PRICE.get(g, 0)))]
	return _entry("gods", g, Data.god_name(g), Data.god_title(g), what, _lore("god_" + g), god_met(g), hint, {"kind": "god", "id": g})


static func _spell(g: String, sid: String) -> Dictionary:
	var d: Dictionary = Data.spell_def(sid)
	var top := int(d.max_level)
	var n := top - 1
	var args := []
	match sid:
		"line_cut":
			args = [top, d.strokes[n], roundi((float(d.ink_mult[n]) - 1.0) * 100.0)]
		"sun_beam":
			args = [top, d.cols[n]]
		"divine_light":
			args = [int(d.duration)]
		"light_burst":
			args = [d.marks[0], d.marks[n], top, d.ring_neighbors]
		"mummy_path":
			args = [d.targets[0], d.targets[n], top]
		"linen_wrap":
			args = [int(d.duration[0]), int(d.duration[n]), top]
		"ankh_return":
			args = [int(d.choose_time), d.history[0], d.history[n], top]
		"duat_flames":
			args = [d.marks[0], d.marks[n], top]
	var tag := "%s · %s" % [Data.god_name(g), Data.symbol_name(int(d.symbol))]
	return _entry("spells", sid, Data.spell_name(sid), tag, _tr("CODEX_SPELL_" + sid.to_upper()) % args, _lore(sid), god_met(g),
		_tr("CODEX_HINT_SPELL") % Data.god_name(g), {"kind": "spell", "id": sid})


static func _relic(r: Dictionary) -> Dictionary:
	var id := String(r.id)
	var cursed := bool(r.get("cursed", false))
	var hint := "CODEX_HINT_RELIC"
	if cursed:
		hint = "CODEX_HINT_RELIC_CURSED"
	return _entry("relics", id, Data.relic_name(id), _tr("CODEX_CAT_CURSED") if cursed else Data.rarity_name(r.rarity),
		Data.relic_desc(id), _lore(id), relic_met(id), _tr(hint), {"kind": "relic", "id": id})


## Phase from which each kind falls in Endless (1 = from the start, or not a matter of phase).
static func block_phase(id: String) -> int:
	match id:
		"lotus":
			return Data.LOTUS_PHASE
		"mummy":
			return Data.MUMMY_ACTIVE_LEVEL
		"scale":
			return Data.APEP_FIRST_LEVEL
		"sand":
			return Data.SAND_ACTIVE_LEVEL
		"seal":
			return Data.SEAL_ACTIVE_LEVEL
		"ink":
			return Data.INK_ACTIVE_LEVEL
		"metal":
			return Data.METAL_ACTIVE_LEVEL
		"chameleon":   # read by name, so that this file also runs in a game without the chameleon
			return int((Data.get_script() as Script).get_script_constant_map().get("CHAMELEON_ACTIVE_LEVEL", 1))
	return 1


static func _charge_text(sym: int) -> String:
	var out := []
	for g in Data.STORY_GOD_IDS:
		var own := ""
		for sid in Data.spell_order(g):
			if int(Data.spell_def(sid).symbol) == sym:
				own = Data.spell_name(sid)
		out.append(_tr("CODEX_CHARGE_ONE") % [Data.god_name(g), own] if own != "" else _tr("CODEX_CHARGE_ALL") % Data.god_name(g))
	return " ".join(out)


static func _decimal(v: float) -> String:
	var s := str(snappedf(v, 0.1)).trim_suffix(".0")
	return s.replace(".", ",") if TranslationServer.get_locale().begins_with("pt") else s


static func _block(id: String) -> Dictionary:
	var game: Dictionary = (load("res://scripts/game_3d.gd") as Script).get_script_constant_map()
	var up := id.to_upper()
	var sym: int = Data.SYMBOLS.find(id)
	var name: String = Data.symbol_name(sym) if sym >= 0 else _tr("CODEX_BLOCK_%s_NAME" % up)
	var what := _tr("CODEX_BLOCK_" + up)
	var phase := block_phase(id)
	var hint := _tr("CODEX_HINT_BLOCK_PHASE") % phase if phase > 1 and sym < 0 else _tr("CODEX_HINT_BLOCK_RISES")
	match id:
		"wild":
			hint = _tr("CODEX_HINT_BLOCK_EVENT")
		"gold":
			what = what % int(game.GOLD_PER_BLOCK)
			hint = _tr("CODEX_HINT_BLOCK_EVENT")
		"coin":
			what = what % [int(game.COIN_MIN), int(game.COIN_MAX), int(game.COIN_EVERY[0])]
		"radiant":
			what = what % _decimal(SpellCtl.RADIANT_BASE_MULT)
		"light_burst":
			what = what % int(Data.spell_def(id).ring_neighbors)
			hint = _tr("CODEX_HINT_BLOCK_SPELL") % Data.spell_name(id)
		"walk":
			hint = _tr("CODEX_HINT_BLOCK_SPELL") % Data.spell_name("mummy_path")
		"burn":
			hint = _tr("CODEX_HINT_BLOCK_SPELL") % Data.spell_name("duat_flames")
		"ink":
			what = what % [int(Board.INK_PULSE), Board.LIGHT_BURST_RING.size()]
		"mummy":
			what = what % [Board.MUMMY_HITS, int(Board.MUMMY_CYCLE)]
		"mummyblue":
			what = what % [int(Board.FIRE_MUMMY_SPEED), Board.MUMMY_HITS]
			hint = _tr("CODEX_HINT_BLOCK_BOSS") % Data.god_name("anubis")
		"scale":
			what = what % Board.ROCK_HITS
		"sand":
			what = what % Board.SAND_MOVES
		"seal":
			what = what % Board.SEAL_HITS
		"chameleon":
			name = _tr("BLOCK_CHAMELEON_NAME")
			what = _tr("BLOCK_CHAMELEON_DESC")
		"eclipse", "vessel", "livingink":
			hint = _tr("CODEX_HINT_BLOCK_SHOP")
	if sym >= 0:
		what = _tr("CODEX_BLOCK_SYMBOL") % _charge_text(sym)
	var tag := _tr("CODEX_CAT_" + ("NORMAL" if sym >= 0 else String(CATEGORY.get(id, "SPECIAL"))))
	if phase > 1:
		tag += " · " + _tr("CODEX_FROM_PHASE") % phase
	return _entry("blocks", id, name, tag, what, _lore("block_" + id), block_met(id), hint, {"kind": "stone", "id": id})


static func _apep() -> Dictionary:
	var phase: int = Data.APEP_FIRST_LEVEL
	return _entry("enemies", "apep", _tr("CODEX_APEP_NAME"), _tr("CODEX_CAT_SERPENT") + " · " + _tr("CODEX_FROM_PHASE") % phase,
		_tr("CODEX_APEP") % [Data.apep_count_for_phase(phase), int(Data.apep_interval_for_phase(phase))], _lore("apep"),
		block_met("scale"), _tr("CODEX_HINT_APEP") % phase, {"kind": "apep", "id": "apep"})


static func _boss(g: String) -> Dictionary:
	var curses := []
	for c in Journey.CURSES[g]:
		var t := _tr("CODEX_CURSE_" + String(c).to_upper())
		match c:
			"scorch":
				t = t % [BossFight.SCORCH_COUNT, int(Board.SCORCH_TIME)]
			"bind":
				t = t % int(Board.BIND_TIME)
			"blue":
				t = t % BossFight.BLUE_COUNT
		curses.append(t)
	return _entry("enemies", "boss_" + g, Data.god_name(g), _tr("CODEX_CAT_BOSS"),
		_tr("CODEX_BOSS_WHAT") % [int(BossFight.CURSE_EVERY), "; ".join(curses)], _lore("boss_" + g), boss_met(g),
		_tr("CODEX_HINT_BOSS") % BossFight.ENDLESS_EVERY, {"kind": "boss", "id": g})
