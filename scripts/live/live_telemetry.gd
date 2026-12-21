class_name LiveTelemetry
extends Node
## CSV telemetry logger for livestream events (RFC 4180 escaping, safe immediate flush).

const DEFAULT_PATH := "user://live_telemetry.csv"
const HEADER := "ts_sec,kind,user,tier,diamonds,detail"

var path := DEFAULT_PATH


func setup(p_path: String = DEFAULT_PATH) -> void:
	var wanted := p_path.strip_edges()
	if wanted != "":
		path = wanted


func format_row(ts_sec: float, kind: String, user: String, tier: String, diamonds: int, detail: String = "") -> String:
	return "%s,%s,%s,%s,%d,%s" % [
		"%.3f" % ts_sec,
		_escape_field(kind),
		_escape_field(user),
		_escape_field(tier),
		diamonds,
		_escape_field(detail),
	]


func log_event(kind: String, user: String, tier: String, diamonds: int, detail: String = "") -> bool:
	var ts_sec := Time.get_unix_time_from_system()
	var row := format_row(ts_sec, kind, user, tier, diamonds, detail)
	var file: FileAccess
	if FileAccess.file_exists(path):
		file = FileAccess.open(path, FileAccess.READ_WRITE)
	else:
		file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("[LiveTelemetry] falha ao abrir %s" % path)
		return false
	if file.get_length() == 0:
		file.store_line(HEADER)
	else:
		file.seek_end()
	file.store_line(row)
	file.flush()
	file.close()
	return true


func _escape_field(value: String) -> String:
	if value.contains(",") or value.contains("\"") or value.contains("\n") or value.contains("\r"):
		return "\"" + value.replace("\"", "\"\"") + "\""
	return value
