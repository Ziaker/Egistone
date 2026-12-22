class_name LiveGiftSim
extends Node
## Simulated livestream gifts (keyboard 1-6, only enabled with --live) with a cooldown queue and a cap on
## simultaneous negative blocks. Effects are applied only while the board is running, settled and not clearing.

signal gift_announced(label: String, is_positive: bool, color: Color)
signal gift_applied(label: String, applied_count: int, is_positive: bool)

const COOLDOWN := 1.5
const NEGATIVE_CAP := 6
const MAX_QUEUE := 12
const NEGATIVE_SPECIALS := ["scale", "mummy", "sand", "seal", "metal"]
const SCALE_COLOR := Color("8a8a86")
const SEAL_COLOR := Color("8a8a86")
const TIER_KEYS := ["1", "2", "3", "4", "5", "6"]
const KEY_ALIASES := {
	"help_cheap": "1", "chaos_cheap": "2",
	"help_mid": "3", "chaos_mid": "4",
	"help_expensive": "5", "chaos_expensive": "6",
}
const TIERS := {
	"1": {"label": "AJUDA · Radiante +1", "positive": true, "color": Color("f2b04a")},
	"2": {"label": "CAOS · Areia +1", "positive": false, "color": Color("be8226")},
	"3": {"label": "AJUDA · Explosão de Luz +1", "positive": true, "color": Color("8fe6ff")},
	"4": {"label": "CAOS · Múmia +1", "positive": false, "color": Color("a9433a")},
	"5": {"label": "AJUDA · Radiante +2", "positive": true, "color": Color("ffd76a")},
	"6": {"label": "CAOS · Rocha de Apep +2", "positive": false, "color": SCALE_COLOR},
}
const KEY_CODES := {
	KEY_1: "1",
	KEY_2: "2",
	KEY_3: "3",
	KEY_4: "4",
	KEY_5: "5",
	KEY_6: "6",
}

var board: Board
var keyboard_enabled := false
var negative_cap := NEGATIVE_CAP
var _queue: Array = []
var _cooldown := 0.0
var _expensive_toggle := 0


func setup(p_board: Board, p_keyboard_enabled: bool = false) -> void:
	board = p_board
	keyboard_enabled = p_keyboard_enabled
	_queue.clear()
	_cooldown = 0.0
	_expensive_toggle = 0
	set_process(true)
	set_process_unhandled_input(keyboard_enabled)


func _ready() -> void:
	set_process(true)
	set_process_unhandled_input(keyboard_enabled)

func _process(delta: float) -> void:
	step(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not keyboard_enabled or not (event is InputEventKey):
		return
	if not is_instance_valid(board) or board.over:
		return
	var kev := event as InputEventKey
	if not kev.pressed or kev.echo:
		return
	var code := kev.keycode if kev.keycode != KEY_NONE else kev.physical_keycode
	var tier_key := String(KEY_CODES.get(code, ""))
	if tier_key == "":
		return
	if enqueue_gift(tier_key) and is_inside_tree():
		get_viewport().set_input_as_handled()


func enqueue_gift(tier_key: String) -> bool:
	var key := _resolve_key(tier_key)
	if key == "" or _queue.size() >= MAX_QUEUE:
		return false
	var entry := _make_entry(key)
	_queue.append(entry)
	var announced_color: Color = entry["color"]
	gift_announced.emit(String(entry["label"]), bool(entry["positive"]), announced_color)
	return true


func step(delta: float) -> int:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _queue.is_empty() or _cooldown > 0.00001 or not _board_ready():
		return 0
	var entry: Dictionary = _queue.pop_front()
	var applied := _apply(entry)
	_cooldown = COOLDOWN
	gift_applied.emit(String(entry["label"]), applied, bool(entry["positive"]))
	return applied

func negative_count() -> int:
	if not is_instance_valid(board):
		return 0
	var n := 0
	for r in Board.ROWS:
		for c in Board.COLS:
			var blk = board.grid[r][c]
			if blk != null and String(blk.get("sp", "")) in NEGATIVE_SPECIALS:
				n += 1
	return n


func _resolve_key(tier_key: String) -> String:
	var k := tier_key.strip_edges().to_lower()
	if k in TIER_KEYS:
		return k
	return String(KEY_ALIASES.get(k, ""))


func _make_entry(key: String) -> Dictionary:
	var info: Dictionary = TIERS[key]
	if key == "6":
		if _expensive_toggle % 2 == 0:
			_expensive_toggle += 1
			return {"key": key, "variant": "scales", "label": "CAOS · Rocha de Apep +2", "positive": false, "color": SCALE_COLOR}
		_expensive_toggle += 1
		return {"key": key, "variant": "seal", "label": "CAOS · Selo +1", "positive": false, "color": SEAL_COLOR}
	var color: Color = info["color"]
	return {
		"key": key,
		"variant": "",
		"label": String(info["label"]),
		"positive": bool(info["positive"]),
		"color": color,
	}

func _board_ready() -> bool:
	if not is_instance_valid(board):
		return false
	if not board.running or board.over:
		return false
	if board._board_settling() or board.any_clearing():
		return false
	return true


func _apply(entry: Dictionary) -> int:
	match String(entry["key"]):
		"1":
			return board.spawn_radiant(1)
		"2":
			return _apply_negative("sand", 1)
		"3":
			var marked: Array = board.mark_light_burst(1)
			return marked.size()
		"4":
			return _apply_negative("mummy", 1)
		"5":
			return board.spawn_radiant(2)
		"6":
			if String(entry["variant"]) == "scales":
				return _apply_negative("scale", 2)
			return _apply_negative("seal", 1)
	return 0


func _apply_negative(sp_name: String, count: int) -> int:
	var remaining := clampi(negative_cap - negative_count(), 0, count)
	if remaining <= 0:
		return 0
	match sp_name:
		"scale":
			return board.drop_scales(remaining)
		"mummy":
			return board.drop_mummies(remaining)
		"sand":
			return board.drop_sand(remaining)
		"seal":
			return board.drop_seal(remaining)
	return 0
