extends SceneTree
## Bench: poses a transition between two stills at chosen instants (contact sheet material) or films it.
## -s res://prototypes/transicoes/stage.gd -- --fresh --fx=grains --a=title_ra --b=journey --hold=1.4 --touch=360,850 --times=0,0.1 --out=DIR
## [--n=12] evenly spaced stills   [--film] every frame at 60 fps   [--h=1600] taller screen   [--opt=k:v,k:v] shader values
var a := {}


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _tex(n: String, sz: Vector2i) -> ImageTexture:
	var im := Image.load_from_file(String(a.panels) + "/" + n + ".png")
	im.convert(Image.FORMAT_RGBA8)
	if im.get_size() != sz:
		im.resize(sz.x, sz.y, Image.INTERPOLATE_LANCZOS)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _run() -> void:
	var sz := Vector2i(720, int(a.get("h", "1280")))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	await process_frame
	DisplayServer.window_set_size(sz)
	DisplayServer.window_set_position(Vector2i.ZERO)
	await process_frame
	await process_frame
	var hold := float(a.get("hold", "0"))
	var fx = load("res://prototypes/transicoes/fx_%s.gd" % a.fx).new()
	var under := TextureRect.new()
	under.texture = _tex(a.b, sz)
	root.add_child(under)
	root.add_child(fx)
	var tp := String(a.get("touch", "360,850")).split(",")
	fx.setup(Vector2(sz), _tex(a.a, sz), Vector2(float(tp[0]), float(tp[1])), hold > 0.0, load("res://prototypes/transicoes/inks.gd").of(a.get("god", "ra"), a.fx))
	fx.set_b(_tex(a.b, sz))
	if a.has("fact"):
		fx.set_fact(a.fact, a.get("lang", "pt"))
	if a.has("opt"):
		for kv in String(a.opt).split(","):
			var p := kv.split(":")
			fx.put(p[0], float(p[1]))
	var lag: float = fx.in_len + hold if hold > 0.0 else fx.short_lag
	var total: float = lag + fx.out_len
	DirAccess.make_dir_recursive_absolute(a.out)
	for i in 4:
		await process_frame
	var times: Array = []
	if a.has("film"):
		for i in int(ceil((total + 0.3) * 60.0)):
			times.append(i / 60.0)
	elif a.has("n"):
		for i in int(a.n):
			times.append(total * i / (float(a.n) - 1.0))
	else:
		for s in String(a.times).split(","):
			times.append(float(s))
	for i in times.size():
		fx.pose(times[i], times[i] - lag, clampf((times[i] - fx.in_len) / maxf(hold, 0.01), 0.0, 1.0))
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/f%04d.jpg" % [a.out, i], 0.95)
	print("STAGE ", a.fx, " frames ", times.size(), " total ", total, " lag ", lag, " times ", times if times.size() < 40 else "")
	quit()
