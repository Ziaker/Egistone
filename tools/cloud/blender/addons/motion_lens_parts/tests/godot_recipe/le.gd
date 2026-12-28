extends SceneTree
## Diz quais receitas o leitor aceita. Quem chama espera o aviso das recusadas no console.
func _initialize() -> void:
	quit(1)  # um erro de script para a funcao no meio, nao o processo
	var launcher: GDScript = load("res://ml_lancamento.gd")
	var said := "LEU"
	for name in ["bom", "nova", "outro", "quebrado", "falta"]:
		said += " %s:%s" % [name, not launcher.read("res://%s.json" % name).is_empty()]
	print(said)
	quit()
