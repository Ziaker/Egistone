class_name LiveMvp
extends Node
## Boots and wires the livestream MVP pieces (bot, simulated gifts, overlay) for a Game3D/Board instance.

const LiveBotScript = preload("res://scripts/live/live_bot.gd")
const LiveGiftSimScript = preload("res://scripts/live/live_gift_sim.gd")
const LiveOverlayScript = preload("res://scripts/live/live_overlay.gd")

var game: Node
var board: Board
var bot: LiveBotScript
var gifts: LiveGiftSimScript
var overlay: LiveOverlayScript


func setup(p_game: Node, p_board: Board, keyboard_enabled: bool = false, bot_interval: float = 0.9) -> void:
	game = p_game
	board = p_board
	bot = LiveBotScript.new()
	bot.name = "LiveBot"
	bot.setup(p_board, bot_interval)
	add_child(bot)
	gifts = LiveGiftSimScript.new()
	gifts.name = "LiveGiftSim"
	gifts.setup(p_board, keyboard_enabled)
	add_child(gifts)
	overlay = LiveOverlayScript.new()
	overlay.name = "LiveOverlay"
	overlay.bind(bot, gifts)
	add_child(overlay)