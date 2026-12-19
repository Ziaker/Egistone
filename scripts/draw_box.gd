extends Control
## Control that draws through a given function (portraits, icons).

var draw_fn: Callable


func _init(fn: Callable = Callable(), box_size: Vector2 = Vector2(64, 64)) -> void:
	draw_fn = fn
	size = box_size
	custom_minimum_size = box_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if draw_fn.is_valid():
		draw_fn.call(self)
