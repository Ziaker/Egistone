extends SceneTree
## Toca os lancamentos de um arquivo de casos com ml_lancamento.gd e grava cada pose, para o Python comparar.
## Quem chama e tests/test_throw_recipe.py: godot --headless --path <esta pasta> --script res://prova.gd -- casos.json saida.json


func _initialize() -> void:
	quit(1)  # um erro de script para esta funcao no meio, nao o processo: sem isto ele ficaria aberto para sempre
	var args := OS.get_cmdline_user_args()
	var launcher: GDScript = load(ProjectSettings.globalize_path("res://").path_join("../../godot/ml_lancamento.gd").simplify_path())
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out := []
	var clock := Time.get_ticks_usec()
	for c: Dictionary in data["casos"]:
		var hand := {"vel": _v2(c["vel"]), "spin": _v3(c["spin"]), "flick": _v2(c["flick"]), "corpo": _v2(c["corpo"]), "bend": c["bend"]}
		var fly: RefCounted = launcher.new(data["receitas"][c["receita"]], int(c["slot"]), _xf(c["de"]), _xf(c["para"]), _xf(c["camera"]), hand)
		var poses := []
		for t: float in c["t"]:
			var p: Dictionary = fly.at(t)
			var b: Basis = p["xf"].basis
			var o: Vector3 = p["xf"].origin
			poses.append([o.x, o.y, o.z, b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, p["corpo"].x, p["corpo"].y, p["bend"]])
		out.append(poses)
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify({"casos": out, "us": Time.get_ticks_usec() - clock}, "", true, true))
	file.close()
	quit()


## Posicao e os tres eixos, em sequencia.
func _xf(v: Array) -> Transform3D:
	return Transform3D(Basis(_v3(v.slice(3, 6)), _v3(v.slice(6, 9)), _v3(v.slice(9, 12))), _v3(v.slice(0, 3)))


func _v3(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


func _v2(v: Array) -> Vector2:
	return Vector2(v[0], v[1])
