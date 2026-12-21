class_name LiveGiftMap
extends RefCounted
## Resolves gift events to LiveGiftSim tier keys ('1'-'6') using data/live_gifts.json (with a safe code fallback).

const CONFIG_PATH := "res://data/live_gifts.json"
const TIER_KEYS := ["1", "2", "3", "4", "5", "6"]
const DEFAULT_CONFIG := {
	"ranges": [
		{"name": "cheap", "min": 1, "max": 9, "side": "alternate"},
		{"name": "mid", "min": 10, "max": 99, "side": "alternate"},
		{"name": "expensive", "min": 100, "max": null, "side": "alternate"},
	],
	"effects": {
		"help": ["1", "3", "5"],
		"chaos": ["2", "4", "6"],
	},
	"gift_map": {},
}

var _ranges: Array = []
var _effects: Dictionary = {}
var _gift_map: Dictionary = {}
var _side_toggle: Dictionary = {}


func _init() -> void:
	_load_config()


func resolve_tier(ev: Dictionary) -> String:
	var gift_id := str(ev.get("gift_id", "")).strip_edges()
	if gift_id != "" and _gift_map.has(gift_id):
		var mapped := _valid_tier(str(_gift_map[gift_id]))
		if mapped != "":
			return mapped
	var diamonds := maxi(0, int(ev.get("diamonds", 0)))
	var added := maxi(1, int(ev.get("added", 1)))
	var total := diamonds * added
	var index := _range_index_for(total)
	if index < 0:
		if _ranges.is_empty():
			return "1"
		index = 0 if total < int(_ranges[0].get("min", 0)) else _ranges.size() - 1
	var range: Dictionary = _ranges[index]
	var side := str(range.get("side", "")).to_lower()
	if side != "help" and side != "chaos":
		var toggle_count := int(_side_toggle.get(index, 0))
		side = "help" if toggle_count % 2 == 0 else "chaos"
		_side_toggle[index] = toggle_count + 1
	var tier := _valid_tier(str(range.get(side, "")))
	if tier == "":
		tier = _effect_tier(side, index)
	if tier == "":
		tier = "1" if side == "help" else "2"
	return tier

func _load_config() -> void:
	var cfg: Dictionary = DEFAULT_CONFIG
	if FileAccess.file_exists(CONFIG_PATH):
		var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
		if file != null:
			var parser := JSON.new()
			if parser.parse(file.get_as_text()) == OK and parser.data is Dictionary:
				cfg = parser.data as Dictionary
	_apply_config(cfg)
	if _ranges.is_empty():
		_apply_config(DEFAULT_CONFIG)


func _apply_config(cfg: Dictionary) -> void:
	_ranges.clear()
	_effects.clear()
	_gift_map.clear()
	_side_toggle.clear()
	var raw_ranges = cfg.get("ranges", [])
	if raw_ranges is Array:
		for item in raw_ranges:
			if not (item is Dictionary):
				continue
			var raw: Dictionary = item
			var max_raw = raw.get("max", null)
			var entry := {
				"name": str(raw.get("name", "range_%d" % _ranges.size())),
				"min": int(raw.get("min", 0)),
				"max": -1 if max_raw == null else int(max_raw),
				"side": str(raw.get("side", "")).to_lower(),
				"help": _valid_tier(str(raw.get("help", ""))),
				"chaos": _valid_tier(str(raw.get("chaos", ""))),
			}
			_ranges.append(entry)
	_ranges.sort_custom(_sort_by_min)
	var raw_effects = cfg.get("effects", {})
	if raw_effects is Dictionary:
		var effects: Dictionary = raw_effects
		for side in ["help", "chaos"]:
			var tiers: Array = []
			var raw_list = effects.get(side, [])
			if raw_list is Array:
				for item in raw_list:
					var tier := _valid_tier(str(item))
					if tier != "":
						tiers.append(tier)
			_effects[side] = tiers
	var raw_map = cfg.get("gift_map", cfg.get("gift_overrides", cfg.get("gift_tiers", {})))
	if raw_map is Dictionary:
		var gift_map: Dictionary = raw_map
		for key in gift_map.keys():
			var tier := _valid_tier(str(gift_map[key]))
			if tier != "":
				_gift_map[str(key)] = tier

func _sort_by_min(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("min", 0)) < int(b.get("min", 0))


func _range_index_for(total: int) -> int:
	for i in _ranges.size():
		var range: Dictionary = _ranges[i]
		var lo := int(range.get("min", 0))
		var hi := int(range.get("max", -1))
		if total < lo:
			continue
		if hi < 0 or total <= hi:
			return i
	return -1


func _effect_tier(side: String, range_index: int) -> String:
	var raw_list = _effects.get(side, [])
	if not (raw_list is Array):
		return ""
	var tiers: Array = raw_list
	if tiers.is_empty():
		return ""
	var pos := mini(range_index, tiers.size() - 1)
	return _valid_tier(str(tiers[pos]))


func _valid_tier(value: String) -> String:
	var key := value.strip_edges()
	if key in TIER_KEYS:
		return key
	return ""