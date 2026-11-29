extends CanvasLayer
## Anúncio recompensado SIMULADO. Trocar por AdMob/AppLovin quando for para o celular.

var busy := false
var _panel: ColorRect
var _label: Label


func _ready() -> void:
	layer = 100
	_panel = ColorRect.new()
	_panel.color = Color(0.03, 0.02, 0.02, 0.97)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = false
	add_child(_panel)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 40)
	_label.add_theme_color_override("font_color", Color("f6ead0"))
	_panel.add_child(_label)


func show_rewarded(on_reward: Callable) -> void:
	if busy:
		return
	busy = true
	_panel.visible = true
	for i in [2, 1]:
		_label.text = "ANÚNCIO SIMULADO\n\nRecompensa em %d..." % i
		await get_tree().create_timer(1.0).timeout
	_panel.visible = false
	busy = false
	on_reward.call()
