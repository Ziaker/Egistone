extends SceneTree
## Move um objeto de todos os jeitos que um jogo usa e grava cada um com ml_gravador.gd, para o Python comparar com a conta
## certa. Quem chama é tests/test_throw_gestures.py:
##	godot --headless --path <esta pasta> --fixed-fps 60 --script <esta pasta>/prova.gd -- <pasta de saida>
## Com "erros" depois da pasta, só usa o gravador do jeito errado, para o Python ver o que ele diz.

const Gravador := preload("../../godot/ml_gravador.gd")
const LET_GO := 0.25         ## segundos: até aqui é arraste
const END := 0.75
const TAKE := "Prova_x_1"


## O objeto. Todas as provas fazem o mesmo caminho; muda só quem o move. O Python tem a mesma conta: where().
class Mover extends Node3D:
	var clock := 0.0         ## o tempo que já passou para ele

	func go(t: float) -> void:
		clock = t
		transform = Transform3D(Basis(Vector3(0.6, 0.8, 0.0), 3.0 * t).scaled_local(Vector3(1.0, 1.2, 1.0) * (0.5 + 0.4 * t)),
			Vector3(1.2 * sin(4.0 * t), 0.6 * t, -0.8 * sin(3.0 * t)))


class ByProcess extends Mover:
	func _process(delta: float) -> void:
		go(clock + delta)


class ByPhysics extends Mover:
	func _physics_process(delta: float) -> void:
		go(clock + delta)


var folder := ""


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	_run()


func _run() -> void:
	await process_frame
	var wide := _camera(Camera3D.KEEP_WIDTH, 50.0)
	var tall := _camera(Camera3D.KEEP_HEIGHT, 70.0)
	if OS.get_cmdline_user_args().has("erros"):
		await _mistakes(wide)
		quit()
		return
	root.size = Vector2i(720, 1280)

	await _record("processo", wide, ByProcess.new())
	await _record("altura", tall, ByProcess.new())
	# O tween do objeto pode rodar antes ou depois da vez do gravador, conforme quem nasceu primeiro
	var node := Mover.new()
	root.add_child(node)
	node.create_tween().tween_method(node.go, 0.0, 9.0, 9.0)
	await _record("tween", wide, node)
	await _record("tween_depois", wide, Mover.new(), {0.0: func(n: Mover) -> void: n.create_tween().tween_method(n.go, 0.0, 9.0, 9.0)})

	await _record("fisica", wide, ByPhysics.new())
	Engine.physics_ticks_per_second = 20
	await _record("fisica_lenta", wide, ByPhysics.new())
	physics_interpolation = true
	await _record("fisica_lisa", _camera(Camera3D.KEEP_WIDTH, 50.0), ByPhysics.new())  # a câmera também é interpolada, desde que entra
	physics_interpolation = false
	Engine.physics_ticks_per_second = 60

	await _record("lento", wide, ByProcess.new(), {
		0.30: func(_n: Mover) -> void: Engine.time_scale = 0.5,
		0.40: func(_n: Mover) -> void:
			Engine.time_scale = 0.0
			await _frames(5)
			Engine.time_scale = 0.1
			await _frames(5)
			Engine.time_scale = 1.0,
	})
	await _record("pausa", wide, ByProcess.new(), {0.30: func(_n: Mover) -> void:
		paused = true
		await _frames(7)
		paused = false})
	await _record("some", wide, ByProcess.new(), {0.40: func(n: Mover) -> void: n.queue_free()})
	await _record("sai_e_volta", wide, ByProcess.new(), {0.40: func(n: Mover) -> void:
		root.remove_child(n)
		await _frames(6)
		root.add_child(n)})

	await _land(wide)
	await _turn_over(wide)
	_walk(wide)
	await _record("camera_anda", wide, ByProcess.new())
	_walk(tall)
	await _record("camera_anda_altura", tall, ByProcess.new())
	await _shake(wide)
	await _many(wide)
	quit()


## Uma trilha, em um arquivo com o nome da prova. "events" traz o que fazer com o objeto em alguns instantes.
func _record(file: String, camera: Camera3D, node: Mover, events := {}) -> void:
	camera.make_current()
	var rec := Gravador.new(camera, Vector2(1.0, 1.43), "peca")
	await _take(rec, TAKE, camera, node, events)
	_save(rec, file)


func _take(rec: Gravador, name: String, camera: Camera3D, node: Mover, events := {}) -> void:
	if not node.is_inside_tree():
		node.go(0.0)
		root.add_child(node)
	rec.details = func() -> Dictionary:
		var px := camera.unproject_position(node.get_global_transform_interpolated().origin)
		return {"relogio": node.clock, "olho": [px.x, px.y], "fracao": Engine.get_physics_interpolation_fraction()}
	rec.finger = Vector2(10.0, 20.0)
	rec.start(node, name, {"pedido": "extra"})
	while rec.time < END - 1e-6:
		for t: float in events.keys():
			if rec.time >= t - 1e-6:
				var event: Callable = events[t]
				events.erase(t)
				await event.call(node)
		await process_frame
		rec.finger = Vector2(10.0 + 100.0 * rec.time, 20.0)
		if rec.time >= LET_GO - 1e-6:
			rec.release()
	rec.stop(Transform3D(Basis(Vector3.UP, 0.5), Vector3(1.0, 2.0, 3.0)), {"flick": [0.25, -0.5]})
	if is_instance_valid(node):
		node.free()


## Quem para a gravação é o tween do objeto, no meio do quadro em que ele chega e antes da vez do gravador.
func _land(camera: Camera3D) -> void:
	camera.make_current()
	var rec := Gravador.new(camera, Vector2.ONE)
	var node := Mover.new()
	root.add_child(node)
	var flight := node.create_tween()
	flight.tween_method(node.go, 0.0, 0.51, 0.51)
	rec.start(node, TAKE)
	rec.release()
	await flight.finished
	rec.stop(node.transform)
	node.free()
	_save(rec, "pousa")


## Ao soltar, o jogo gira o nó meia volta para mostrar o verso, e avisa: na tela a peça segue o mesmo caminho.
func _turn_over(camera: Camera3D) -> void:
	camera.make_current()
	var back := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var rec := Gravador.new(camera, Vector2.ONE)
	var node := Mover.new()
	root.add_child(node)
	node.go(0.0)
	rec.start(node, TAKE)
	var turned := false
	var flight := node.create_tween()
	flight.tween_method(func(t: float) -> void:
		node.go(t)
		if rec.seen != Transform3D.IDENTITY:
			node.transform = node.transform * back, 0.0, 9.0, 9.0)
	while rec.time < END:
		await process_frame
		if rec.time >= LET_GO and not turned:
			turned = true
			rec.release()
			rec.seen = back
	rec.stop(node.transform)
	flight.kill()
	node.free()
	_save(rec, "verso")


## A câmera treme, e quem grava diz onde ela estaria sem o tremor. De quebra, dois rastros: uma reta com quina e um ponto que
## ficou atrás da câmera; e um arco de 80 pontos, em que cada um quase não se nota.
func _shake(camera: Camera3D) -> void:
	camera.make_current()
	var still := camera.global_transform
	var rec := Gravador.new(camera, Vector2.ONE)
	var node := ByProcess.new()
	rec.eye = func() -> Transform3D: return still
	var shaking := create_tween()
	shaking.tween_method(func(t: float) -> void: camera.global_transform = still.translated(Vector3(0.3 * sin(90.0 * t), 0.0, 0.0)), 0.0, 9.0, 9.0)
	root.add_child(node)
	var arc := PackedVector3Array()
	for i in 80:
		arc.append(Vector3(cos(0.03 * i), sin(0.03 * i), 0))
	rec.details = func() -> Dictionary:
		return {"rastro": [rec.line([Vector3(-1, 0, 0), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), still * Vector3(0, 0, 5)]), rec.line(arc)]}
	rec.start(node, TAKE)
	while rec.time < END:
		await process_frame
		if rec.time >= LET_GO:
			rec.release()
	rec.stop()
	rec.details = Callable()  # ela usa rec, e um seguraria o outro na memória para sempre
	shaking.kill()
	camera.global_transform = still
	node.free()
	_save(rec, "treme")


## Várias trilhas no mesmo arquivo: parada, com a câmera andando, e parada de outro lugar. Depois, só as que vieram depois.
func _many(camera: Camera3D) -> void:
	camera.make_current()
	var rec := Gravador.new(camera, Vector2.ONE)
	await _take(rec, "Prova_parada_0", camera, ByProcess.new())
	_walk(camera)
	await _take(rec, "Prova_anda_1", camera, ByProcess.new())
	await _take(rec, "Prova_outra_2", camera, ByProcess.new())
	_save(rec, "varias")
	await _take(rec, "Prova_depois_0", camera, ByProcess.new())
	_save(rec, "depois")


## Os enganos de quem começa: ninguém disse o tamanho da tela, ninguém avisou que soltou, o mesmo nome duas vezes, zoom no
## meio da trilha, uma trilha em cima da outra, stop() a mais, pasta que não existe, outra câmera na tela e câmera sem
## perspectiva.
func _mistakes(camera: Camera3D) -> void:
	camera.make_current()
	var rec := Gravador.new(camera, Vector2.ONE)
	rec.release()
	rec.stop()
	var node := ByProcess.new()
	root.add_child(node)
	rec.start(node, "Prova_sem_voo_0")
	await _frames(5)
	rec.stop()
	for i in 2:
		rec.start(node, "Prova_repetida_1", {"vez": i + 1})
		rec.release()
		await _frames(5)
		rec.stop()
	rec.start(node, "Prova_zoom_2")
	rec.release()
	await _frames(3)
	camera.fov -= 5.0
	await _frames(3)
	rec.stop()
	rec.start(node, "Prova_perdida_0")
	rec.release()
	await _frames(3)
	rec.start(node, "Prova_corte_1")
	rec.release()
	await _frames(3)
	var other := _camera(Camera3D.KEEP_WIDTH, 50.0)
	other.make_current()
	await _frames(3)
	rec.stop()
	rec.save(folder.path_join("nao/existe.json"))
	_save(rec, "erros")
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	rec.start(node, "Prova_chapada_0")
	node.free()


func _camera(keep: Camera3D.KeepAspect, fov: float) -> Camera3D:
	var camera := Camera3D.new()
	camera.keep_aspect = keep
	camera.fov = fov
	camera.transform = Transform3D(Basis.from_euler(Vector3(-0.35, 0.2, 0.05)), Vector3(1.2, 2.4, 6.0))
	root.add_child(camera)
	return camera


func _walk(camera: Camera3D) -> void:
	var from := camera.transform
	var to := Transform3D(Basis.from_euler(Vector3(-0.1, -0.3, -0.2)), from.origin + Vector3(-2.0, -1.0, 1.0))
	camera.create_tween().tween_method(func(t: float) -> void: camera.transform = from.interpolate_with(to, t), 0.0, 1.0, END)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _save(rec: Gravador, file: String) -> void:
	var error := rec.save(folder.path_join(file + ".json"))
	if error != OK:
		printerr("nao salvou %s: %s" % [file, error_string(error)])
