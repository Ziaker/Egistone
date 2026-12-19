extends SceneTree
func _initialize() -> void:
	await process_frame
	print("SIZE1 root.size=", root.size, " win=", DisplayServer.window_get_size(), " vp=", root.get_visible_rect().size)
	root.size = Vector2i(720, 1280)
	await process_frame
	await process_frame
	await process_frame
	print("SIZE2 root.size=", root.size, " win=", DisplayServer.window_get_size(), " vp=", root.get_visible_rect().size, " img=", root.get_texture().get_image().get_size())
	quit()
