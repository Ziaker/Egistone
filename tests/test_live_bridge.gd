extends SceneTree
## Headless unit test for LiveBridge and LiveGiftMap (no network).
## Run: godot --headless --path . -s res://tests/test_live_bridge.gd

const LiveBridgeScript = preload("res://scripts/live/live_bridge.gd")
const LiveGiftMapScript = preload("res://scripts/live/live_gift_map.gd")
const VALID_TIERS := ["1", "2", "3", "4", "5", "6"]

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_live_bridge")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_test_streak()
	_test_out_of_order()
	_test_dedup()
	_test_token()
	_test_bad_json()
	_test_streak_limit()
	_test_url_validation()
	_test_gift_map()
	_test_gift_map_config()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _streak_data(msg_id: String, repeat_count: int, repeat_end: bool) -> Dictionary:
	return {
		"msg_id": msg_id,
		"user": "Duda",
		"gift_id": "tiktok",
		"gift_name": "TikTok",
		"diamonds": 10,
		"gift_type": 1,
		"group_id": "streak-1",
		"repeat_count": repeat_count,
		"repeat_end": repeat_end,
	}

func _test_streak() -> void:
	var bridge := LiveBridgeScript.new()
	var events: Array = []
	bridge.gift_event.connect(func(ev: Dictionary) -> void:
		events.append(ev))
	var steps := [[1, false], [2, false], [5, false], [20, true]]
	for i in steps.size():
		var data := _streak_data("streak-%d" % i, int(steps[i][0]), bool(steps[i][1]))
		data["unknown_field"] = "ignored"
		check(bridge.ingest_event(data), "streak repeat_count=%d accepted" % int(steps[i][0]))
	check(events.size() == 4, "streak 1->2->5->20 emits 4 gift_event")
	var added_total := 0
	for ev in events:
		added_total += int(ev["added"])
	check(added_total == 20, "streak added sums to 20, not 28 (got %d)" % added_total)
	check(int(events[0]["added"]) == 1 and int(events[1]["added"]) == 1 and int(events[2]["added"]) == 3 and int(events[3]["added"]) == 15,
		"streak per-event added is 1, 1, 3, 15")
	var expected_keys := ["user", "gift_id", "gift_name", "diamonds", "added", "total_diamonds", "group_id", "is_streak"]
	var keys_ok := true
	for key in expected_keys:
		if not events[0].has(key):
			keys_ok = false
	check(keys_ok and events[0].size() == expected_keys.size(), "gift_event carries exactly the 8 public keys")
	check(bool(events[0]["is_streak"]) and str(events[0]["gift_id"]) == "tiktok" and str(events[0]["user"]) == "Duda",
		"gift_event keeps user, gift_id and is_streak")
	check(int(events[3]["total_diamonds"]) == 200, "total_diamonds is diamonds * repeat_count for streaks (200)")
	bridge.free()

func _test_out_of_order() -> void:
	var bridge := LiveBridgeScript.new()
	var events: Array = []
	bridge.gift_event.connect(func(ev: Dictionary) -> void:
		events.append(ev))
	check(bridge.ingest_event(_streak_data("oo-1", 5, false)), "streak repeat_count=5 accepted")
	check(not bridge.ingest_event(_streak_data("oo-2", 3, false)), "out-of-order repeat_count=3 after 5 is ignored")
	check(events.size() == 1, "out-of-order event emits no gift_event")
	check(bridge.ingest_event(_streak_data("oo-3", 7, true)), "higher repeat_count=7 after the out-of-order event is accepted")
	check(events.size() == 2 and int(events[1]["added"]) == 2, "added after out-of-order is 2 (7 - 5)")
	check(not bridge.ingest_event(_streak_data("oo-4", 9, false)), "event after repeat_end closes the group")
	check(not bridge.ingest_event(_streak_data("oo-5", 12, false)), "second late event of the same closed group is ignored")
	check(events.size() == 2, "late events after repeat_end emit no gift_event")
	bridge.free()


func _test_dedup() -> void:
	var bridge := LiveBridgeScript.new()
	var events: Array = []
	bridge.gift_event.connect(func(ev: Dictionary) -> void:
		events.append(ev))
	var data := {
		"msg_id": "dup-1",
		"user": "Ana",
		"gift_id": "rose",
		"gift_name": "Rosa",
		"diamonds": 1,
		"gift_type": 0,
		"group_id": "g-simple",
		"repeat_count": 1,
	}
	check(bridge.ingest_event(data), "first msg_id accepted")
	check(not bridge.ingest_event(data), "duplicate msg_id is ignored")
	check(events.size() == 1, "duplicate msg_id emits no gift_event")
	var alias := {
		"id": "alias-1",
		"user": "Bia",
		"gift_id": "rose",
		"gift_name": "Rosa",
		"diamonds": 1,
		"added": 0,
	}
	check(bridge.ingest_event(alias), "id alias accepted")
	check(not bridge.ingest_event(alias), "duplicate id alias is ignored")
	check(events.size() == 2 and int(events[1]["added"]) == 1, "non-streak added is clamped to at least 1")
	bridge.free()

func _test_token() -> void:
	var bridge := LiveBridgeScript.new()
	bridge.token = "segredo"
	var good := _streak_data("tok-ok", 1, false)
	good["token"] = "segredo"
	var bad := _streak_data("tok-bad", 1, false)
	bad["token"] = "errado"
	var missing := _streak_data("tok-missing", 1, false)
	check(not bridge.ingest_event(bad), "wrong token is rejected")
	check(not bridge.ingest_event(missing), "missing token is rejected when a token is expected")
	check(bridge.ingest_event(good), "matching token is accepted")
	bridge.free()


func _test_bad_json() -> void:
	var bridge := LiveBridgeScript.new()
	var events: Array = []
	bridge.gift_event.connect(func(ev: Dictionary) -> void:
		events.append(ev))
	check(not bridge.ingest_json("{not valid json"), "malformed JSON returns false")
	check(not bridge.ingest_json(""), "empty JSON returns false")
	check(not bridge.ingest_json("[1, 2, 3]"), "non-object JSON returns false")
	check(events.is_empty(), "invalid JSON emits no gift_event")
	var raw := JSON.stringify({
		"msg_id": "json-1",
		"user": "Ana",
		"gift_id": "rose",
		"gift_name": "Rosa",
		"diamonds": 1,
		"gift_type": 0,
		"repeat_count": 1,
	})
	check(bridge.ingest_json(raw), "valid JSON object string is accepted")
	check(events.size() == 1, "valid JSON emits one gift_event")
	bridge.free()

func _test_gift_map() -> void:
	var map := LiveGiftMapScript.new()
	check(map.resolve_tier({"gift_id": "galaxy", "diamonds": 1, "added": 1}) == "6",
		"LiveGiftMap resolves gift_id galaxy -> 6")
	check(map.resolve_tier({"gift_id": "finger_heart", "diamonds": 1, "added": 1}) == "3",
		"LiveGiftMap resolves gift_id finger_heart -> 3")
	var cheap_a := map.resolve_tier({"gift_id": "unknown", "diamonds": 5, "added": 1})
	var cheap_b := map.resolve_tier({"gift_id": "unknown", "diamonds": 5, "added": 1})
	check(cheap_a in ["1", "2"] and cheap_b in ["1", "2"], "cheap range (1-9) resolves to tiers 1/2")
	check(cheap_a != cheap_b, "cheap range alternates help/chaos")
	var mid_a := map.resolve_tier({"gift_id": "unknown", "diamonds": 10, "added": 1})
	var mid_b := map.resolve_tier({"gift_id": "unknown", "diamonds": 99, "added": 1})
	check(mid_a in ["3", "4"] and mid_b in ["3", "4"], "mid range (10-99) resolves to tiers 3/4")
	check(mid_a != mid_b, "mid range alternates help/chaos")
	var exp_a := map.resolve_tier({"gift_id": "unknown", "diamonds": 100, "added": 1})
	var exp_b := map.resolve_tier({"gift_id": "unknown", "diamonds": 50, "added": 3})
	check(exp_a in ["5", "6"] and exp_b in ["5", "6"], "expensive range (100+) and diamonds*added resolve to tiers 5/6")
	check(exp_a != exp_b, "expensive range alternates help/chaos")
	var all_valid := true
	for diamonds in [0, 1, 9, 10, 99, 100, 500]:
		var tier := map.resolve_tier({"gift_id": "unknown", "diamonds": diamonds, "added": 1})
		if not (tier in VALID_TIERS):
			all_valid = false
	check(all_valid, "LiveGiftMap always returns a valid tier '1'-'6'")

func _test_streak_limit() -> void:
	var bridge := LiveBridgeScript.new()
	for i in range(300):
		var data := _streak_data("lim-%d" % i, 1, true)
		data["group_id"] = "group-%d" % i
		bridge.ingest_event(data)
	check(bridge._streak_max.size() <= bridge.STREAK_LIMIT,
		"streak max dictionary is bounded (%d)" % bridge._streak_max.size())
	check(bridge._streak_closed.size() <= bridge.STREAK_LIMIT,
		"streak closed dictionary is bounded (%d)" % bridge._streak_closed.size())
	var recent := _streak_data("lim-recent", 2, false)
	recent["group_id"] = "group-299"
	check(not bridge.ingest_event(recent), "recent closed group stays closed after trimming")
	bridge.free()


func _test_url_validation() -> void:
	check(LiveBridgeScript.is_local_url("ws://127.0.0.1:8765"), "ws 127.0.0.1 is allowed")
	check(LiveBridgeScript.is_local_url("ws://localhost:8765"), "ws localhost is allowed")
	check(not LiveBridgeScript.is_local_url("ws://192.168.0.10:8765"), "LAN host is rejected")
	check(not LiveBridgeScript.is_local_url("ws://evil.example:8765"), "remote host is rejected")
	check(not LiveBridgeScript.is_local_url("ws://localhost@evil.example:8765"), "userinfo host is rejected")
	check(not LiveBridgeScript.is_local_url("http://127.0.0.1:8765"), "non-ws scheme is rejected")
	check(not LiveBridgeScript.is_local_url("ws://127.0.0.1:notaport"), "bad port is rejected")
	check(not LiveBridgeScript.is_local_url(""), "empty URL is rejected")
	var bridge := LiveBridgeScript.new()
	bridge.connect_to("ws://evil.example:8765")
	check(not bridge._want_ws and bridge._ws == null, "connect_to remote host does not open a socket")
	bridge.connect_to("ws://127.0.0.1:notaport")
	check(not bridge._want_ws and bridge._ws == null, "connect_to malformed URL does not open a socket")
	bridge.free()

func _test_gift_map_config() -> void:
	var map := LiveGiftMapScript.new()
	map._apply_config({
		"ranges": [{"name": "fixed", "min": 1, "max": 99, "side": "chaos"}],
		"effects": {"help": ["9", "1"], "chaos": ["2", "99"]},
		"gift_map": {"bad": "9", "good": "5"},
	})
	check(map.resolve_tier({"gift_id": "bad", "diamonds": 5, "added": 1}) == "2",
		"invalid gift_map tier falls back to the range (fixed chaos -> 2)")
	var first := map.resolve_tier({"gift_id": "unknown", "diamonds": 5, "added": 1})
	var second := map.resolve_tier({"gift_id": "unknown", "diamonds": 5, "added": 1})
	check(first == "2" and second == "2", "fixed side=chaos does not alternate")
	check(map.resolve_tier({"gift_id": "good", "diamonds": 5, "added": 1}) == "5",
		"valid gift_map tier still overrides the range")
	map._apply_config({
		"ranges": [{"name": "fixed", "min": 1, "max": 99, "side": "help"}],
		"effects": {"help": ["0", "9"], "chaos": ["7"]},
		"gift_map": {},
	})
	check(map.resolve_tier({"gift_id": "unknown", "diamonds": 5, "added": 1}) == "1",
		"all-invalid effect tiers fall back safely to tier 1")
