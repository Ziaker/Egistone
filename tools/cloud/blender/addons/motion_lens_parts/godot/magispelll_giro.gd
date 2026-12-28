extends SceneTree
## Joga e grava lançamentos do Magispelll sem ninguém na frente: um dedo virtual faz cada gesto da lista e o gravador
## amostra a carta do toque até ela assentar no slot.
##
##	godot --headless --path <jogo> --fixed-fps 60 --script <esta pasta>/magispelll_giro.gd -- \
##		gestos=<lista.json> saida=<gravacao.json>
##
## A lista vem de throw/gestures.py. O dedo anda por tempo, igual em qualquer --fixed-fps. O jogo só é lido: nada entra na
## pasta dele nem nas opções salvas do criador.

const Gravador := preload("ml_gravador.gd")
const SCREEN := Vector2(1080, 1920)
const TILTED := 1             ## a visão, o lançamento e a chegada que o criador usa hoje
const GIRO := 1
const WAVE := 1
const AWAY := [1.15, 1.8]
const BACK := Transform3D(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3.ZERO)  ## o verso da carta
const CHALK := 0.27           ## abaixo disso mais da metade do giz do rastro já sumiu (ribbon.gdshader)
const PATIENCE := 20.0        ## segundos de jogo, além do arraste, sem terminar um gesto: alguma coisa quebrou

var game: Node3D
var rec: Gravador
var card: Card
var failed := 0
var _waited := 0.0
var _drag := 0.0              ## quanto dura o arraste deste gesto
var _saved := {}              ## as opções salvas do criador que não são as desta gravação


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_run()


## Se o jogo mudar e algum nome sumir, o roteiro morre no meio e o processo ficaria aberto para sempre.
func _process(delta: float) -> bool:
	_waited += delta
	if _waited > PATIENCE + _drag:
		printerr("PAROU: %d s sem terminar um gesto; veja o erro acima" % int(PATIENCE))
		quit(2)
		return true
	return false


func _run() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.substr(a.find("=") + 1)
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(args["gestos"]))["gestos"]
	while current_scene == null:
		await process_frame
	game = current_scene
	game.fx.muted = true
	game.script_ranks = {"hold": true, "hand": [1, 2, 3, 4, 5, 6, 7, 8]}  # a Besta não joga
	while game.phase != game.Phase.STRATEGY:
		await process_frame
	for option: Array in [["visao", game.view, TILTED], ["distancia", game.away, AWAY], ["lancamento", game.launch, GIRO], ["chegada", game.landing, WAVE]]:
		if option[1] != option[2]:
			_saved[option[0]] = {"salva": option[1], "gravada": option[2]}
	game.view = TILTED
	game.away = AWAY.duplicate()
	game._place_camera()
	game.pick_versions(GIRO, WAVE)
	if game.vs != SCREEN:
		printerr("PAROU: a tela do jogo tem %s e os gestos sao de %s" % [game.vs, SCREEN])
		quit(2)
		return
	rec = Gravador.new(game.rig, Vector2(Card.W, Card.H), "carta")
	rec.eye = func() -> Transform3D: return game.rig.goal  # o tremor do pouso não é movimento da carta
	rec.details = _details
	for g: Dictionary in list:
		await _throw(g)
		_waited = 0.0
	var error := rec.save(args["saida"])
	if error != OK:
		failed += 1
		printerr("NAO SALVOU %s: %s" % [args["saida"], error_string(error)])
	print("FIM: %d gestos, %d com problema, em %s" % [list.size(), failed, args["saida"]])
	quit(1 if failed > 0 else 0)


## O que a carta tem além do lugar: o esticão, a curvatura e o rastro de giz que ainda se vê.
func _details() -> Dictionary:
	var lines := []
	for r: Ribbon in game.fx.get_children().filter(func(n: Node) -> bool: return n is Ribbon):
		var points := PackedVector3Array()
		for i in r._pts.size():
			if 1.0 - r._ages[i] / r.life > CHALK:
				points.append(r._pts[i])
		if points.size() > 1:
			lines.append(rec.line(points))
	var side := 1.0 if rec.seen == Transform3D.IDENTITY else -1.0  # pelo verso, a mesma curvatura é para o outro lado
	return {"corpo": Gravador.short([card.body.scale.x, card.body.scale.y]), "bend": snappedf(card.bend() * side, 1e-5), "rastro": lines}


func _throw(g: Dictionary) -> void:
	var name: String = g["nome"]
	var slot := int(g["slot"])
	var tap: bool = g.get("toque", false)
	var keys: Array = g["dedo"]
	var ends: float = keys[-1][0]
	_drag = ends
	var last := _finger(keys, ends)
	await _clear(int(g.get("mao", 8)), slot, g.get("cheios", false))

	var at := _finger(keys, 0.0)
	game.press(at)
	card = game.dragging
	if card == null:
		_fail(name, "o dedo em %s nao pegou carta nenhuma" % at)
		return
	rec.finger = Vector2.INF if tap else at
	rec.seen = Transform3D.IDENTITY
	if tap:
		game.release(at)  # um toque só levanta a carta
	rec.start(card, name, {"grupo": "Giro", "gesto": name.trim_prefix("Giro_").trim_suffix("_%d" % slot), "slot": slot,
		"lado_do_slot": slot - 1, "familia": g.get("familia", "avulso"), "pedido": g})
	await process_frame
	while rec.time < ends - 1e-6:
		# A janela de _velocity tem 9 quadros certos a 60 por segundo, e o último bit do relógio decidia se a força do
		# mesmo gesto saía 12% maior. Um nanossegundo por quadro desempata, sempre para a força certa
		game._pulse += 1e-9
		if not tap:
			_move(_finger(keys, rec.time))
		await process_frame

	var aimed := slot
	var flick := Vector2.ZERO
	if tap:
		rec.release()
		game.press(last)  # o segundo toque lança a carta levantada
		game.pointer_down = false
	else:
		_move(last)
		var v: Vector2 = game._velocity(last)
		flick = v.limit_length(game.FULL_FLICK) / game.FULL_FLICK
		aimed = game._aim(last, v)
		rec.release()
		if aimed == slot:
			game.release(last)
		else:
			game._let_go()  # a mira não daria neste slot: lança nele assim mesmo, como release() faria, e avisa
			game._try_place(card, slot, flick)
	# Ao soltar, a frente dá lugar ao verso e o nó gira meia volta no mesmo quadro (Giro._flip): na tela a carta não gira
	if not card.revealed:
		rec.seen = BACK
	var info := {"flick": [flick.x, flick.y], "drift": [card.drift.x, card.drift.y], "twirl": card.twirl, "mira_do_jogo": aimed,
		"mira_forcada": aimed != slot}
	if not _saved.is_empty():
		info["opcoes_do_criador"] = _saved
	if game.field[0][slot] != card:
		_fail(name, "a carta nao foi para o slot %d" % slot)
		return
	while game._flying > 0 or not card.body.scale.is_equal_approx(Vector3.ONE):  # voa, bate e assenta
		await process_frame
	var goal: Transform3D = game.slot_xf(0, slot, false)
	rec.stop(goal, info)
	if not card.global_transform.is_equal_approx(goal):
		_fail(name, "parou em %s, fora do slot %s" % [card.global_transform, goal])
	print("%s forca %.3f%s" % [name, flick.length(), " MIRA FORCADA, o jogo daria no %d" % aimed if aimed != slot else ""])


func _fail(name: String, why: String) -> void:
	failed += 1
	printerr("PROBLEMA em %s: %s" % [name, why])


## Onde o dedo está: entre um ponto e outro da lista ele anda em linha reta, sem acelerar.
func _finger(keys: Array, t: float) -> Vector2:
	for i in range(1, keys.size()):
		var a: Array = keys[i - 1]
		var b: Array = keys[i]
		if t < b[0] - 1e-6:
			return Vector2(a[1], a[2]).lerp(Vector2(b[1], b[2]), (t - a[0]) / (b[0] - a[0]))
	return Vector2(keys[-1][1], keys[-1][2])


## Dedo parado não manda evento nenhum, como na tela de verdade.
func _move(p: Vector2) -> void:
	if p != game.drag_pos:
		game.drag(p)
		rec.finger = p


## Mesa limpa, mão completa e parada: um gesto dá sempre o mesmo resultado, em qualquer ordem da lista. Quem manda nas cartas
## é o motor de regras do jogo, e quem o arruma é o Demo dele.
func _clear(cards: int, slot: int, full: bool) -> void:
	for n in game.fx.get_children():
		if n is Ribbon:
			n.queue_free()
	seed(3)
	Demo.refill(game, range(1, cards + 1) + ([1, 2, 3] if full else []))
	# Com os outros dois slots cheios e o reforço já usado, a mira só tem este para escolher
	for s: int in ([0, 1, 2].filter(func(k: int) -> bool: return k != slot) if full else []):
		while game.hand.size() > cards and (game.field[0][s] == null or game._can(s)):
			game._try_place(game.hand[-1], s)
	while game._flying > 0:
		await process_frame
	await process_frame
	for i in cards:
		var c: Card = game.hand[i]
		c.transform = game._hand_xf(i).scaled_local(Vector3.ONE * game.HAND_SCALE)
		c.stretch(1.0, 1.0)
		c.param("bend", 0.0)
		c.pull = Vector2.ZERO
		c.tilt = 0.0
		c.forget()
	game.rig._left = 0.0  # o tremor do pouso anterior acabou
