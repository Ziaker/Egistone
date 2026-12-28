class_name LiveMvp
extends Node
## Boots and wires the livestream MVP pieces (bot, simulated gifts, overlay, optional WebSocket bridge) for a Game3D/Board instance.

const LiveBotScript = preload("res://scripts/live/live_bot.gd")
const LiveGiftSimScript = preload("res://scripts/live/live_gift_sim.gd")
const LiveOverlayScript = preload("res://scripts/live/live_overlay.gd")
const LiveBridgeScript = preload("res://scripts/live/live_bridge.gd")
const LiveGiftMapScript = preload("res://scripts/live/live_gift_map.gd")
const LiveBossScript = preload("res://scripts/live/live_boss.gd")
const LiveDonorsScript = preload("res://scripts/live/live_donors.gd")
const LiveTelemetryScript = preload("res://scripts/live/live_telemetry.gd")
const Cli = preload("res://scripts/util/cli.gd")

const SIM_GIFT_PROGRESS := 5
const BOT_ACTION_PROGRESS := 1

var game: Node
var board: Board
var bot: LiveBotScript
var gifts: LiveGiftSimScript
var overlay: LiveOverlayScript
var bridge: LiveBridgeScript
var gift_map: LiveGiftMapScript
var boss: LiveBossScript
var donors: LiveDonorsScript
var telemetry: LiveTelemetryScript


func setup(p_game: Node, p_board: Board, keyboard_enabled: bool = false, bot_interval: float = 0.9) -> void:
	game = p_game
	board = p_board
	bot = LiveBotScript.new()
	bot.name = "LiveBot"
	bot.setup(p_board, bot_interval, p_game)
	add_child(bot)
	gifts = LiveGiftSimScript.new()
	gifts.name = "LiveGiftSim"
	gifts.setup(p_board, keyboard_enabled)
	add_child(gifts)
	boss = LiveBossScript.new()
	boss.name = "LiveBoss"
	add_child(boss)
	donors = LiveDonorsScript.new()
	telemetry = LiveTelemetryScript.new()
	telemetry.name = "LiveTelemetry"
	add_child(telemetry)
	overlay = LiveOverlayScript.new()
	overlay.name = "LiveOverlay"
	overlay.bind(bot, gifts)
	overlay.bind_phase3(boss, donors)
	add_child(overlay)
	gifts.gift_applied.connect(_on_gift_applied)
	bot.bot_action.connect(_on_bot_action)
	boss.boss_completed.connect(_on_boss_completed)
	gift_map = LiveGiftMapScript.new()
	var live_args: PackedStringArray = Cli.args()
	live_args.append_array(Cli.user_args())
	var ws_url := ""
	var ws_token := ""
	for arg in live_args:
		if arg.begins_with("--live-ws="):
			ws_url = arg.substr("--live-ws=".length()).strip_edges()
		elif arg.begins_with("--live-token="):
			ws_token = arg.substr("--live-token=".length()).strip_edges()
	if ws_url != "":
		connect_bridge(ws_url, ws_token)


func connect_bridge(url: String, p_token: String = "") -> void:
	if bridge != null and is_instance_valid(bridge):
		bridge.queue_free()
	if gift_map == null:
		gift_map = LiveGiftMapScript.new()
	bridge = LiveBridgeScript.new()
	bridge.name = "LiveBridge"
	bridge.gift_event.connect(_on_gift_event)
	add_child(bridge)
	bridge.connect_to(url, p_token)


func _on_gift_event(ev: Dictionary) -> void:
	var tier := ""
	if gift_map != null:
		tier = gift_map.resolve_tier(ev)
	var user := str(ev.get("user", ""))
	var gift_name := str(ev.get("gift_name", ev.get("gift_id", "")))
	var diamonds := maxi(0, int(ev.get("diamonds", 0)))
	var added := maxi(1, int(ev.get("added", 1)))
	var total := maxi(1, diamonds * added)
	if donors != null:
		donors.record_gift(user, total, gift_name)
	if boss != null:
		boss.add_progress(total, "gift")
	if telemetry != null:
		telemetry.log_event("gift", user, tier, diamonds, "%s x%d" % [gift_name, added])
	if overlay != null and donors != null:
		overlay.update_donors(donors.top_donors(5))
	if gifts != null and tier != "":
		gifts.enqueue_gift(tier)


func _on_gift_applied(label: String, applied_count: int, is_positive: bool) -> void:
	var kind := "help" if is_positive else "chaos"
	if boss != null:
		boss.add_progress(SIM_GIFT_PROGRESS, "sim_gift")
	if telemetry != null:
		telemetry.log_event("gift_sim", "sim", kind, 0, "%s x%d" % [label, applied_count])


func _on_bot_action(kind: String, detail: String) -> void:
	if boss != null:
		boss.add_progress(BOT_ACTION_PROGRESS, "bot")
	if telemetry != null:
		telemetry.log_event("bot", "", kind, 0, detail)


func _on_boss_completed(completed_level: int, next_target: int, source: String) -> void:
	if telemetry != null:
		telemetry.log_event("boss_done", "", "", 0, "level=%d next=%d source=%s" % [completed_level, next_target, source])
