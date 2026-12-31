extends RefCounted
## Advanced sound options (creator, 2026-12-19): every sound heard during a run, grouped, each with its own
## volume stored in Settings as "snd_<id>" (0..1, default 1.0 = the sound's own base mix). Families share one
## channel: the 12 match notes, the coin ching/clinks, and the four drawing grades. The UI channels use the
## UiSfx keys (scripts/ui/ui_sfx.gd). Settings > Advanced sound options renders groups() as sliders with a search
## field. There will be more than one character: every entry in CHARACTER_VOICES gets its own voice channel and
## slider automatically (labelled with Data.god_name); add new characters' WAVs to that map.

const PREFIX := "snd_"

## Per-character signature voices (character/god id -> WAV path, or an Array of WAV paths for equal-chance variants).
## One entry per character; `groups()` turns each into its own "voice_<id>" channel, so new characters need no changes
## in the menu or Settings catalog.
const CHARACTER_VOICES := {
	"ra": "res://assets/audio/gods/ra/Ra-Ancestral-Falcon.wav",
	# Anubis (creator's pick 2026-12-20, round 3): A "Uivo do Lobo" and B "Uivo do Guardiao", 50/50 on every play
	"anubis": ["res://assets/audio/gods/anubis/Anubis-Uivo-do-Lobo.wav",
		"res://assets/audio/gods/anubis/Anubis-Uivo-do-Guardiao.wav"],
	"set": "res://assets/audio/gods/set/Set-Hehe.wav",   # "Hehe!" (creator's pick A, 2026-12-25)
}

## Group label key -> [[channel id, label key], ...], in the order shown in Settings.
const GROUPS := [
	{"key": "SET_SND_GROUP_BOARD", "items": [
		["match_notes", "SND_MATCH_NOTES"],
		["swap", "SND_SWAP"],
		["land", "SND_LAND"],
		["raise", "SND_RAISE"],
		["impact", "SND_IMPACT"],
		["shatter", "SND_SHATTER"],
		["slam", "SND_SLAM"],
		["heart", "SND_HEART"],
	]},
	{"key": "SET_SND_GROUP_COINS", "items": [
		["coin_ching", "SND_COIN_CHING"],
		["coin_clink", "SND_COIN_CLINK"],
	]},
	{"key": "SET_SND_GROUP_SPELLS", "items": [
		["divine_light", "SND_DIVINE_LIGHT"],
		["phase", "SND_PHASE"],
		["sun_full", "SND_SUN_FULL"],
		["sun_ding", "SND_SUN_DING"],
		["cutin", "SND_CUTIN"],
		["sun_beam_charge", "SND_SUN_BEAM_CHARGE"],
		["sun_beam_fire", "SND_SUN_BEAM_FIRE"],
		["sun_beam_impact", "SND_SUN_BEAM_IMPACT"],
		["grade_perfect", "SND_GRADE_PERFECT"],
		["grade_good", "SND_GRADE_GOOD"],
		["grade_nice", "SND_GRADE_NICE"],
		["grade_miss", "SND_GRADE_MISS"],
		["anubis_mummy_aim", "SND_ANUBIS_MUMMY_AIM"],
		["anubis_mummy_pick", "SND_ANUBIS_MUMMY_PICK"],
		["anubis_mummy_wrap", "SND_ANUBIS_MUMMY_WRAP"],
		["anubis_mummy_ready", "SND_ANUBIS_MUMMY_READY"],
		["anubis_mummy_step", "SND_ANUBIS_MUMMY_STEP"],
		["anubis_linen_aim", "SND_ANUBIS_LINEN_AIM"],
		["anubis_linen_cast", "SND_ANUBIS_LINEN_CAST"],
		["anubis_linen_loop", "SND_ANUBIS_LINEN_LOOP"],
		["anubis_linen_tick", "SND_ANUBIS_LINEN_TICK"],
		["anubis_linen_end", "SND_ANUBIS_LINEN_END"],
		["anubis_ankh_aim", "SND_ANUBIS_ANKH_AIM"],
		["anubis_ankh_cast", "SND_ANUBIS_ANKH_CAST"],
		["anubis_ankh_pick", "SND_ANUBIS_ANKH_PICK"],
		["anubis_ankh_place", "SND_ANUBIS_ANKH_PLACE"],
		["anubis_ankh_warn", "SND_ANUBIS_ANKH_WARN"],
		["anubis_ankh_expire", "SND_ANUBIS_ANKH_EXPIRE"],
		["anubis_duat_aim", "SND_ANUBIS_DUAT_AIM"],
		["anubis_duat_cast", "SND_ANUBIS_DUAT_CAST"],
		["anubis_duat_loop", "SND_ANUBIS_DUAT_LOOP"],
		["anubis_duat_detonate", "SND_ANUBIS_DUAT_DETONATE"],
		["anubis_duat_out", "SND_ANUBIS_DUAT_OUT"],
	]},
	{"key": "SET_SND_GROUP_UI", "items": [
		["ui_charge", "SND_UI_CHARGE"],
		["ui_stroke", "SND_UI_STROKE"],
		["ui_ready", "SND_UI_READY"],
		["ui_chain_end", "SND_UI_CHAIN_END"],
		["ui_cards", "SND_UI_CARDS"],
		["ui_pause", "SND_UI_PAUSE"],
		["ui_resume", "SND_UI_RESUME"],
		["ui_settings", "SND_UI_SETTINGS"],
		["ui_control", "SND_UI_CONTROL"],
		["countdown", "SND_COUNTDOWN"],
		["transition", "SND_TRANSITION"],
	]},
	{"key": "SET_SND_GROUP_SHOP", "items": [
		["shop_open", "SND_SHOP_OPEN"],
		["shop_enter", "SND_SHOP_ENTER"],
		["shop_card", "SND_SHOP_CARD"],
		["shop_select", "SND_SHOP_SELECT"],
		["shop_buy", "SND_SHOP_BUY"],
		["shop_tick", "SND_SHOP_TICK"],
		["shop_reroll", "SND_SHOP_REROLL"],
		["shop_deny", "SND_SHOP_DENY"],
		["shop_exit", "SND_SHOP_EXIT"],
	]},
	{"key": "SET_SND_GROUP_MUSIC", "items": [
		["music_run", "SND_MUSIC_RUN"],
		["music_calm", "SND_MUSIC_CALM"],
		["music_boss", "SND_MUSIC_BOSS"],
	]},
	{"key": "SET_SND_GROUP_RESULT", "items": [
		["gameover", "SND_GAMEOVER"],
	]},
]

## game_3d `_sfx(name)` -> channel id. The note, coin and grade families are matched by name in `sfx_channel`.
const SFX_CHANNELS := {
	"swap": "swap", "land": "land", "raise": "raise", "impact": "impact", "shatter": "shatter",
	"brim_hit": "impact",      # a stone hits the frieze at the top of the tower
	"slam": "slam", "heart": "heart", "phase": "phase", "sun_full": "sun_full", "card_pick": "sun_full",
	"sand_wear": "swap", "sand_crumble": "shatter",   # negative sand block SFX (option B "Ampulheta")
	# negative seal block SFX (option A "Barro Seco", creator's pick 2026-12-20): tap / break / wave on the shatter channel
	"seal_tap": "shatter", "seal_break": "shatter", "seal_wave": "shatter",
	"sun_ding": "sun_ding",
	"cutin": "cutin", "divine_light": "divine_light", "sun_beam_charge": "sun_beam_charge",
	"sun_beam_fire": "sun_beam_fire", "sun_beam_impact": "sun_beam_impact", "gameover": "gameover",
	"music_calm": "music_calm", "music_calm_fast": "music_calm", "music_tension": "music_calm",
	# Anubis spell 1 "Mummy Path": creator's kit C (2026-12-19)
	"anubis_mummy_aim": "anubis_mummy_aim", "anubis_mummy_pick": "anubis_mummy_pick",
	"anubis_mummy_wrap": "anubis_mummy_wrap", "anubis_mummy_ready": "anubis_mummy_ready",
	"anubis_mummy_step": "anubis_mummy_step",
	# Anubis spell 2 "Linen Bindings": creator's kit B "Tranca do Sarcofago" (2026-12-19)
	"anubis_linen_aim": "anubis_linen_aim", "anubis_linen_cast": "anubis_linen_cast",
	"anubis_linen_loop": "anubis_linen_loop", "anubis_linen_tick": "anubis_linen_tick",
	"anubis_linen_end": "anubis_linen_end",
	# Anubis spell 3 "Ankh of Return": creator's kit A "Pulso do Ankh" (2026-12-19)
	"anubis_ankh_aim": "anubis_ankh_aim", "anubis_ankh_cast": "anubis_ankh_cast",
	"anubis_ankh_pick": "anubis_ankh_pick", "anubis_ankh_place": "anubis_ankh_place",
	"anubis_ankh_warn": "anubis_ankh_warn", "anubis_ankh_expire": "anubis_ankh_expire",
	# Anubis spell 4 "Duat Flames": creator's kit A "Brasa Azul" (2026-12-20)
	"anubis_duat_aim": "anubis_duat_aim", "anubis_duat_cast": "anubis_duat_cast",
	"anubis_duat_loop": "anubis_duat_loop", "anubis_duat_detonate": "anubis_duat_detonate",
	"anubis_duat_out": "anubis_duat_out",
	# the boss throws the comets of the blue mummies: creator's pick A "Labareda" (2026-12-22), same slider as the Duat cast
	"anubis_comet_throw": "anubis_duat_cast",
}


## All groups in display order: the static families plus the character voices group built from CHARACTER_VOICES.
## A character voice item is [channel id, "SND_VOICE_FMT", character id]; the label is the format applied to the
## character's localized name.
static func groups() -> Array:
	var out := []
	for g in GROUPS:
		out.append(g)
		if String(g["key"]) == "SET_SND_GROUP_SPELLS":
			var voices := []
			for cid in CHARACTER_VOICES:
				voices.append(["voice_" + String(cid), "SND_VOICE_FMT", String(cid)])
			if not voices.is_empty():
				out.append({"key": "SET_SND_GROUP_CHARACTERS", "items": voices})
	return out


## Every channel id, in display order.
static func ids() -> Array:
	var out := []
	for g in groups():
		for it in g["items"]:
			out.append(it[0])
	return out


## Maps a WAV basename from assets/audio/duat (as passed to game_3d `_sfx`) to its channel. Empty if unknown.
static func sfx_channel(n: String) -> String:
	if n.begins_with("note_"):
		return "match_notes"
	if n.begins_with("coin_"):
		return "coin_ching" if n.ends_with("ching") else "coin_clink"
	if n.begins_with("grade_"):
		var g := n.trim_prefix("grade_")
		return "grade_" + g if g in ["perfect", "good", "nice", "miss"] else ""
	if n.begins_with("metal_") or n.begins_with("ink_"):
		return "shatter"   # metal block (wave / crush) and ink block (wave / charge / paint / clear), same slider as sand and seal
	if n.begins_with("chameleon_"):
		return "shatter"   # chameleon block (wave / change / tap / end), same slider as the other block waves
	if n.begins_with("rock_tap_") or n == "rock_break" or n.begins_with("mummy_tap_") \
			or n == "mummy_break" or n == "mummy_blue_break" or n.begins_with("chisel_hit_"):
		return "shatter"   # radial tap-fracture SFX, same slider as the other block taps and breaks
	if n.begins_with("set_"):
		# Set: what breaks or comes from the boss goes with the blocks, his own spells with the spells
		return "shatter" if n.begins_with("set_boss_") or n.begins_with("set_quebra_") or n.begins_with("set_musical_") else "divine_light"
	if n.begins_with("boss_notice_") or n.begins_with("choice_"):
		return "ui_cards"  # the notice before a boss, the choice of a spell upgrade or a relic
	if n.begins_with("res_"):
		return "gameover"  # the results posters, same slider as the end of a run
	return String(SFX_CHANNELS.get(n, ""))


static func ui_channel(key: String) -> String:
	return "ui_" + key


## Channel id for a character's signature voice ("voice_<character id>").
static func voice_channel(character_id: String) -> String:
	return "voice_" + character_id


static func setting(id: String) -> String:
	return PREFIX + id


static func _settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("Settings")


## Linear gain (0..1) for a channel. Unknown/empty channels (and future characters not yet in DEFAULTS) stay at 1.0.
static func gain(id: String) -> float:
	if id == "":
		return 1.0
	var st := _settings()
	if st == null:
		return 1.0
	var key := PREFIX + id
	if not st.DEFAULTS.has(key) and not st.values.has(key):
		return 1.0
	return clampf(float(st.get_value(key)), 0.0, 1.0)


## dB offset added on top of the channel's own base mix (0 at 100%, -80 dB at 0%).
static func db(id: String) -> float:
	return linear_to_db(maxf(0.0001, gain(id)))
