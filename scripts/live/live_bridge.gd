class_name LiveBridge
extends Node
## Local WebSocket gift bridge for the Egistone livestream (only connects when connect_to() is called).

signal gift_event(ev: Dictionary)

const DEFAULT_URL := "ws://127.0.0.1:8765"
const DEDUP_LIMIT := 256
const STREAK_LIMIT := 256
const RECONNECT_BASE := 1.0
const RECONNECT_MAX := 30.0

var token := ""

var _ws: WebSocketPeer
var _want_ws := false
var _ws_url := DEFAULT_URL
var _ws_open := false
var _attempt_active := false
var _reconnect_delay := RECONNECT_BASE
var _reconnect_left := 0.0
var _seen_ids: Array[String] = []
var _seen_set: Dictionary = {}
var _seen_pos := 0
var _streak_max: Dictionary = {}
var _streak_closed: Dictionary = {}


func connect_to(url: String = DEFAULT_URL, p_token: String = "") -> void:
	var wanted := url.strip_edges()
	if wanted == "":
		wanted = DEFAULT_URL
	_ws_url = wanted
	token = p_token
	_close_socket()
	_want_ws = false
	_reconnect_delay = RECONNECT_BASE
	_reconnect_left = 0.0
	if not is_local_url(_ws_url):
		return
	_want_ws = true
	_open_socket()


static func is_local_url(url: String) -> bool:
	var u := url.strip_edges().to_lower()
	var rest := ""
	if u.begins_with("ws://"):
		rest = u.substr(5)
	elif u.begins_with("wss://"):
		rest = u.substr(6)
	else:
		return false
	for sep in ["/", "?", "#"]:
		var cut := rest.find(sep)
		if cut >= 0:
			rest = rest.substr(0, cut)
	if rest == "" or rest.contains("@") or rest.begins_with("["):
		return false
	var colon := rest.find(":")
	if colon >= 0:
		var port_part := rest.substr(colon + 1)
		if port_part != "" and not port_part.is_valid_int():
			return false
		rest = rest.substr(0, colon)
	return rest == "127.0.0.1" or rest == "localhost"


func _close_socket() -> void:
	if _ws != null:
		_ws.close()
		_ws = null
	_ws_open = false
	_attempt_active = false


func _exit_tree() -> void:
	_want_ws = false
	_close_socket()


func ingest_json(raw: String) -> bool:
	var text := raw.strip_edges()
	if text == "":
		return false
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return false
	if not (parser.data is Dictionary):
		return false
	var data: Dictionary = parser.data as Dictionary
	return ingest_event(data)

func ingest_event(data: Dictionary) -> bool:
	if token != "" and str(data.get("token", "")) != token:
		return false
	var msg_id_raw = data.get("msg_id", data.get("id", ""))
	var msg_id := "" if msg_id_raw == null else str(msg_id_raw).strip_edges()
	if msg_id != "":
		if _seen_set.has(msg_id):
			return false
		_remember_id(msg_id)
	var gift_type := int(data.get("gift_type", 0))
	var repeat_count := maxi(0, int(data.get("repeat_count", 0)))
	var group_id := str(data.get("group_id", ""))
	var repeat_end := bool(data.get("repeat_end", false))
	var is_streak := gift_type == 1
	var added := 0
	var total_repeat := 1
	if is_streak:
		if bool(_streak_closed.get(group_id, false)):
			return false
		var prev := int(_streak_max.get(group_id, 0))
		added = repeat_count - prev
		if repeat_count > prev:
			_streak_max[group_id] = repeat_count
			_trim_dict(_streak_max, STREAK_LIMIT)
		if repeat_end:
			_streak_closed[group_id] = true
			_trim_dict(_streak_closed, STREAK_LIMIT)
		if added <= 0:
			return false
		total_repeat = repeat_count
	else:
		added = maxi(1, int(data.get("added", data.get("repeat_count", 1))))
		total_repeat = added
	var diamonds := maxi(0, int(data.get("diamonds", 0)))
	var ev := {
		"user": str(data.get("user", "")),
		"gift_id": str(data.get("gift_id", "")),
		"gift_name": str(data.get("gift_name", "")),
		"diamonds": diamonds,
		"added": added,
		"total_diamonds": diamonds * total_repeat,
		"group_id": group_id,
		"is_streak": is_streak,
	}
	gift_event.emit(ev)
	return true

func _process(delta: float) -> void:
	if not _want_ws:
		return
	if _ws != null:
		_ws.poll()
		var state := _ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			if not _ws_open:
				_ws_open = true
				_attempt_active = false
				_reconnect_delay = RECONNECT_BASE
				_reconnect_left = 0.0
			_drain_packets()
			return
		if state == WebSocketPeer.STATE_CONNECTING or state == WebSocketPeer.STATE_CLOSING:
			return
	if _attempt_active or _ws_open:
		_attempt_active = false
		_ws_open = false
		if _ws != null:
			_ws.close()
			_ws = null
		_reconnect_left = _reconnect_delay
		_reconnect_delay = minf(_reconnect_delay * 2.0, RECONNECT_MAX)
	_reconnect_left = maxf(0.0, _reconnect_left - delta)
	if _reconnect_left <= 0.0:
		_open_socket()


func _open_socket() -> void:
	if not _want_ws or not is_local_url(_ws_url):
		return
	if _ws != null:
		_ws.close()
		_ws = null
	_ws = WebSocketPeer.new()
	var err := _ws.connect_to_url(_ws_url)
	if err != OK:
		_ws = null
		_attempt_active = false
		_want_ws = false
		return
	_attempt_active = true


func _drain_packets() -> void:
	while _ws != null and _ws.get_available_packet_count() > 0:
		var packet := _ws.get_packet()
		if packet.size() > 0:
			ingest_json(packet.get_string_from_utf8())


func _remember_id(msg_id: String) -> void:
	if _seen_ids.size() < DEDUP_LIMIT:
		_seen_ids.append(msg_id)
		_seen_set[msg_id] = true
		return
	var old := _seen_ids[_seen_pos]
	_seen_set.erase(old)
	_seen_ids[_seen_pos] = msg_id
	_seen_set[msg_id] = true
	_seen_pos = (_seen_pos + 1) % DEDUP_LIMIT

func _trim_dict(d: Dictionary, limit: int) -> void:
	while d.size() > limit:
		d.erase(d.keys()[0])
