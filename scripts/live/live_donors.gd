class_name LiveDonors
extends RefCounted
## Session donor leaderboard with simple display-name moderation and optional JSON persistence.

const MAX_NAME_CHARS := 24
const FALLBACK_NAME := "Viajante"
const BLOCKED_WORDS := [
	"merda", "porra", "caralho", "foda", "foder", "cacete", "bosta", "buceta", "boquete",
	"piranha", "puta", "puto", "corno", "viado", "viada", "idiota", "imbecil", "otario",
	"otário", "escroto", "arrombad", "cuzão", "cuzao", "penis", "pênis", "vagina",
	"fuck", "shit", "bitch", "asshole", "cunt", "whore", "slut", "nigger", "retard",
	"nazi", "racista",
]

var _donors: Dictionary = {}


func record_gift(user: String, diamonds: int, label: String) -> void:
	var display := sanitize_name(user)
	var amount := maxi(0, diamonds)
	if _donors.has(display):
		var entry: Dictionary = _donors[display]
		entry["diamonds"] = int(entry.get("diamonds", 0)) + amount
		entry["gifts"] = int(entry.get("gifts", 0)) + 1
		entry["last_gift"] = label
		return
	_donors[display] = {
		"user": display,
		"diamonds": amount,
		"gifts": 1,
		"last_gift": label,
	}


func top_donors(limit: int = 5) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if limit <= 0:
		return result
	for key in _donors.keys():
		var entry: Dictionary = _donors[key]
		result.append(entry.duplicate())
	result.sort_custom(_compare_donors)
	if result.size() > limit:
		result.resize(limit)
	return result


func sanitize_name(user: String) -> String:
	var text := user.replace("\r\n", " ").replace("\r", " ").replace("\n", " ").replace("\t", " ").strip_edges()
	while text.contains("  "):
		text = text.replace("  ", " ")
	if text.length() > MAX_NAME_CHARS:
		text = text.substr(0, MAX_NAME_CHARS)
	if text == "":
		return FALLBACK_NAME
	if _is_blocked(text):
		return FALLBACK_NAME
	return text


func save_to(path: String) -> bool:
	var rows: Array = []
	for key in _donors.keys():
		var entry: Dictionary = _donors[key]
		rows.append({
			"user": str(entry.get("user", "")),
			"diamonds": int(entry.get("diamonds", 0)),
			"gifts": int(entry.get("gifts", 0)),
			"last_gift": str(entry.get("last_gift", "")),
		})
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": 1, "donors": rows}))
	file.close()
	return true


func load_from(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		file.close()
		return false
	file.close()
	if not (parser.data is Dictionary):
		return false
	var data: Dictionary = parser.data as Dictionary
	var raw_rows = data.get("donors", null)
	if not (raw_rows is Array):
		return false
	var loaded: Dictionary = {}
	for item in raw_rows:
		if not (item is Dictionary):
			return false
		var row: Dictionary = item
		var user_raw = row.get("user", null)
		if not (user_raw is String):
			return false
		var display := sanitize_name(String(user_raw))
		var diamonds_raw = row.get("diamonds", null)
		if diamonds_raw == null or (not (diamonds_raw is int) and not (diamonds_raw is float)):
			return false
		var diamonds := int(diamonds_raw)
		if diamonds < 0:
			return false
		var gifts_raw = row.get("gifts", 0)
		if gifts_raw == null or (not (gifts_raw is int) and not (gifts_raw is float)):
			return false
		var gifts := maxi(0, int(gifts_raw))
		var last_raw = row.get("last_gift", "")
		if last_raw == null or not (last_raw is String):
			return false
		var last_gift := String(last_raw)
		if loaded.has(display):
			var existing: Dictionary = loaded[display]
			existing["diamonds"] = int(existing.get("diamonds", 0)) + diamonds
			existing["gifts"] = int(existing.get("gifts", 0)) + gifts
			if last_gift != "":
				existing["last_gift"] = last_gift
		else:
			loaded[display] = {
				"user": display,
				"diamonds": diamonds,
				"gifts": gifts,
				"last_gift": last_gift,
			}
	_donors = loaded
	return true


func _compare_donors(a: Dictionary, b: Dictionary) -> bool:
	var da := int(a.get("diamonds", 0))
	var db := int(b.get("diamonds", 0))
	if da != db:
		return da > db
	return str(a.get("user", "")) < str(b.get("user", ""))


func _is_blocked(text: String) -> bool:
	var lower := text.to_lower()
	for word in BLOCKED_WORDS:
		if lower.contains(word):
			return true
	return false
