extends RefCounted
## Single source of truth for the four screen transitions (docs/decisions.md §23).
## Travessia (desert) is the base/default transition; the other three unlock in the Altar for 20,000 Save.coins each.

const BASE_ID := "desert"
const UNLOCK_COST := 20000
const MIN_OPEN_LOADING_S := 8.0
const PAUSE := "res://scripts/ui/pause_plate.gd"      # the pause of the game; a loading may bring its own ("pause")

const ALL := [
	{
		"id": "desert",
		"name_key": "TRANS_DESERT",
		"desc_key": "TRANS_DESERT_DESC",
		"cost": 0,
		"audio": "res://assets/audio/transitions/travessia.wav",
		"script": "res://scripts/transitions/fx_desert.gd",
	},
	{
		"id": "grains",
		"name_key": "TRANS_GRAINS",
		"desc_key": "TRANS_GRAINS_DESC",
		"cost": UNLOCK_COST,
		"audio": "res://assets/audio/transitions/areia.wav",
		"script": "res://scripts/transitions/fx_grains.gd",
	},
	{
		"id": "marble",
		"name_key": "TRANS_MARBLE",
		"desc_key": "TRANS_MARBLE_DESC",
		"cost": UNLOCK_COST,
		"audio": "res://assets/audio/transitions/tinta.wav",
		"script": "res://scripts/transitions/fx_marble.gd",
		"pause": "res://scripts/ui/pause_ink.gd",
	},
	{
		"id": "suns",
		"name_key": "TRANS_SUNS",
		"desc_key": "TRANS_SUNS_DESC",
		"cost": UNLOCK_COST,
		"audio": "res://assets/audio/transitions/sois.wav",
		"script": "res://scripts/transitions/fx_suns.gd",
	},
]

const COUNTDOWN_AUDIO := "res://assets/audio/transitions/largada.wav"


static func by_id(id: String) -> Dictionary:
	for t in ALL:
		if String(t.id) == id:
			return t
	return ALL[0]


static func pause_of(id: String) -> String:
	return by_id(id).get("pause", PAUSE)


static func ids() -> Array:
	var out: Array = []
	for t in ALL:
		out.append(String(t.id))
	return out
