extends Control
## Item floating down over the board; tapping it catches and triggers it.

signal collected(item)

const RADIUS := 40.0

var item_id := ""
var tint := Color.WHITE
var t := 0.0
var fading := -1.0     # >= 0: fading out
var base_x := 0.0


func _init() -> void:
	size = Vector2(RADIUS * 1.6, RADIUS * 1.6)
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP


func center() -> Vector2:
	return position + size * 0.5


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and fading < 0.0:
		accept_event()
		collected.emit(self)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var pulse := 0.5 + 0.5 * sin(t * 6.0)
	draw_circle(c, RADIUS + 10 + pulse * 6, Color(1, 0.85, 0.4, 0.18))
	draw_circle(c, RADIUS + 3, Color(1, 0.85, 0.4, 0.35))
	draw_circle(c, RADIUS, Color("e6b84a"))
	draw_circle(c, RADIUS - 6, tint.darkened(0.55))
	draw_arc(c, RADIUS - 6, 0, TAU, 40, Color("fff1b8"), 2.0, true)
	Art.draw_item_icon(self, c, RADIUS * 0.62, item_id)
