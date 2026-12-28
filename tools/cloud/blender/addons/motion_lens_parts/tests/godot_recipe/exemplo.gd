extends SceneTree
## Roda o exemplo de docs/RECEITA.md em uma cena vazia e diz de onde a carta saiu e onde ela parou.
## Quem chama e tests/test_throw_recipe.py, que copia o exemplo para res://doc.gd.


func _initialize() -> void:
	await process_frame  # so daqui em diante a cena esta viva
	var stage: Node3D = load("res://doc.gd").new()
	root.add_child(stage)
	var place: Dictionary = stage.giro["cena"]
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.global_transform = _xf(place["camera"])
	var card := Node3D.new()
	stage.add_child(card)
	card.global_transform = Transform3D(camera.global_basis.scaled(Vector3.ONE * 0.3), camera.global_transform * Vector3(0.1, -0.5, -2.5))
	var hand := card.global_transform
	var to := _xf(place["slots"][2])
	stage.lancar(card, 2, to, {"vel": Vector2(300, -2800), "spin": Vector3(0, 0, 1), "flick": Vector2(0.1, -0.8)})
	await process_frame
	await process_frame
	var first := card.global_position.distance_to(hand.origin)
	while is_instance_valid(card) and not card.global_transform.is_equal_approx(to):
		await process_frame
	print("SAIU %.3f PAROU %d" % [first, get_frame()])
	quit()


func _xf(place: Dictionary) -> Transform3D:
	var v: Array = place["base"] + place["pos"]
	return Transform3D(Basis(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), Vector3(v[6], v[7], v[8])), Vector3(v[9], v[10], v[11]))
