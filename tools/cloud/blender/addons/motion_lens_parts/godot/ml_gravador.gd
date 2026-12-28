extends RefCounted
## Gravador do Motion Lens: anota, quadro a quadro, o que um Node3D faz na tela e salva no formato
## "motion-lens.gesto" versão 2. Serve em qualquer projeto Godot 4.4 ou mais novo, com ou sem janela. Ver docs/GRAVAR.md.
##
##	const Gravador := preload("res://ml_gravador.gd")     # ou o caminho absoluto, sem copiar nada para o projeto
##
##	var rec := Gravador.new(get_viewport().get_camera_3d(), Vector2(1.0, 1.43))   # largura e altura do objeto, em metros
##	rec.finger = event.position                 # a cada movimento do dedo; se não há dedo, não mexa
##	rec.start(carta, "Giro_forte_0")            # o dedo pegou o objeto: grupo, gesto e slot saem do nome
##	rec.release()                               # o dedo soltou: daqui em diante é voo
##	rec.stop(slot.global_transform)             # parou, e esta é a pose exata em que devia parar
##	rec.save("user://giro.json")                # uma trilha para cada nome; outro save() no mesmo arquivo junta as novas
##
## A amostra sai no fim do quadro, depois de _process, timers e tweens: é a pose que vai para a tela. O tempo é o do jogo, a
## soma dos deltas dele: um engasgo aparece como é, mas câmera lenta e congelamento não. stop() avisa quando houve um.

const FOREVER := 1.0e9
const STILL := "@parada@"     ## no texto de uma trilha, o lugar da câmera que não saiu do lugar: save() a escreve ou a tira

var finger := Vector2.INF     ## onde o dedo está, em pixels da tela; INF = não gravar dedo
var details := Callable()     ## devolve o que mais o jogo sabe do quadro: {"corpo": [x, y], "bend": v, "rastro": [line(...)]}
var eye := Callable()         ## devolve a pose da câmera sem o tremor; vazio = a câmera como ela está
var seen := Transform3D.IDENTITY  ## o lado que o jogador vê, nos eixos do objeto: gire 180 graus aqui quando o jogo virar o nó de uma vez
var time := 0.0               ## segundos de jogo desde start(), no fim do último quadro

var _camera: Camera3D
var _screen: Vector2
var _object := {}
var _done := {}               ## as trilhas prontas, nome -> [o texto que vai para o arquivo, a câmera do primeiro quadro dela]
var _saved := {}              ## arquivo -> as trilhas que este gravador já pôs nele
var _tree: SceneTree
var _node: Node3D
var _last: Transform3D        ## a pose dele na última amostra
var _take := {}
var _name := ""
var _phase := ""
var _clock: Tween             ## não anima nada: avisa que mais um quadro passou
var _frame := 0               ## o último quadro do Godot em que o relógio andou
var _frozen := 0              ## quadros que o jogador viu e em que o tempo do jogo não andou
var _slowed := 0              ## quadros com o tempo do jogo em outra velocidade
var _on_air := true           ## a câmera do gravador era a da tela no começo da trilha
var _cut := false             ## e deixou de ser


func _init(camera: Camera3D, size: Vector2, object := "objeto") -> void:
	_camera = camera
	_screen = camera.get_viewport().get_visible_rect().size
	_object = {"nome": object, "largura": size.x, "altura": size.y}
	if camera.get_viewport().get("size") == Vector2i(64, 64):
		push_error("Motion Lens: com --headless a tela do Godot tem 64 x 64. Antes de abrir a cena: root.size = Vector2i(largura, altura)")


## Começa uma trilha, com o objeto na mão. "info" vai junto com ela: slot, lado_do_slot, grupo, gesto e o que mais ajudar.
func start(node: Node3D, name: String, info := {}) -> void:
	if _clock != null:
		push_error("Motion Lens: '%s' ficou de fora: '%s' comecou antes do stop() dela. Para dois objetos ao mesmo tempo, um gravador para cada" % [_name, name])
	_on_air = _camera.is_current()
	if not _on_air:
		push_error("Motion Lens: a camera dada ao gravador nao e a que esta na tela ao comecar '%s'" % name)
	var at := node.global_position
	if _project(_camera.get_camera_transform().affine_inverse() * at).distance_to(_camera.unproject_position(at)) > 1.0:
		push_error("Motion Lens: esta camera nao e de perspectiva simples; a posicao na tela vai sair errada")
	_node = node
	_last = node.get_global_transform_interpolated()
	_name = name
	_take = info.duplicate()
	_take["quadros"] = []
	_phase = "arraste"
	time = 0.0
	_frame = Engine.get_process_frames()
	_frozen = 0
	_slowed = 0
	_cut = false
	if _clock != null:
		_clock.kill()
	_tree = node.get_tree()
	_clock = _tree.create_tween()
	_clock.tween_method(_tick, 0.0, 1.0, FOREVER)


## O jogador soltou. Chame no instante em que o jogo recebe o soltar: a última amostra do arraste é a pose nesse instante.
func release() -> void:
	if _clock == null:
		push_error("Motion Lens: release() sem start(): nao ha trilha em curso")
		return
	_phase = "voo"


## Fim da trilha. "goal" é a pose final exata, um Transform3D, se o jogo a conhece.
func stop(goal: Variant = null, info := {}) -> void:
	if _clock == null:
		push_error("Motion Lens: stop() sem start(): nao ha trilha em curso")
		return
	# Quem avisa que o objeto parou costuma ser o tween dele, no meio do quadro: essa última pose ainda não foi anotada
	if _in_scene() and _node.get_global_transform_interpolated() != _last:
		_sample()
	_clock.kill()
	_clock = null
	var rows: Array = _take["quadros"]
	if rows.size() < 2 or rows[-1]["fase"] != "voo":
		push_error("Motion Lens: '%s' ficou de fora: tem %d quadros e nao chegou a voar. Faltou release()?" % [_name, rows.size()])
		return
	if _done.has(_name):
		push_error("Motion Lens: '%s' foi gravada de novo e a de antes se perdeu. De um nome a cada trilha" % _name)
	if rows.any(func(row: Dictionary) -> bool: return row["camera"]["fov"] != rows[0]["camera"]["fov"]):
		push_error("Motion Lens: a abertura da camera mudou durante '%s'; a analise usa a do comeco" % _name)
	if _cut:
		push_error("Motion Lens: a tela passou para outra camera durante '%s'; os pixels gravados sao os da camera dada ao gravador" % _name)
	if _frozen > 0 or _slowed > 0:
		_take["tempo_mexido"] = {"parado": _frozen, "outro_ritmo": _slowed}
		push_warning("Motion Lens: em '%s' o jogo parou o tempo por %d quadros e mudou a velocidade dele em %d; a gravacao conta o tempo do jogo, nao o do jogador" % [_name, _frozen, _slowed])
	_take.merge(info, true)
	if goal != null:
		_take["pose_final"] = pose(goal * seen)
	var seat: Dictionary = rows[0]["camera"]
	if rows.all(func(row: Dictionary) -> bool: return row["camera"] == seat):
		for row: Dictionary in rows:
			row["camera"] = STILL
	_done[_name] = [JSON.stringify(_name) + ": " + JSON.stringify(_take), JSON.stringify(seat)]
	_take = {}


## Escreve as trilhas prontas, uma por linha, e esvazia o gravador. No arquivo em que ele já salvou, as de antes continuam.
func save(path: String) -> Error:
	if _done.is_empty():
		push_error("Motion Lens: nao ha trilha nova para salvar em %s; o arquivo ficou como estava" % path)
		return ERR_DOES_NOT_EXIST
	var place := ProjectSettings.globalize_path(path).simplify_path()
	var takes: Dictionary = _saved.get(place, {}).duplicate() if FileAccess.file_exists(path) else {}
	for name: String in _done:
		if takes.has(name):
			push_error("Motion Lens: '%s' ja estava em %s e a de antes se perdeu. De um nome a cada trilha" % [name, path])
		takes[name] = _done[name]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		var why := FileAccess.get_open_error()
		push_error("Motion Lens: nao salvou %s: %s" % [path, error_string(why)])
		return why
	var seat: String = takes.values()[0][1]  # a câmera da primeira vai uma vez só no arquivo; quem não está nela leva a sua em cada quadro
	var head := {"formato": "motion-lens.gesto", "versao": 2, "eixo_vertical": "Y", "tela": [_screen.x, _screen.y],
		"origem": ProjectSettings.get_setting("application/config/name", "godot"), "objeto": _object}
	file.store_string(JSON.stringify(head).trim_suffix("}") + ", \"camera\": %s, \"trilhas\": {\n" % seat)
	var gap := ""
	for take: Array in takes.values():
		file.store_string(gap + take[0].replace("\"camera\":\"%s\"," % STILL, "" if take[1] == seat else "\"camera\":%s," % take[1]))
		gap = ",\n"
	file.store_string("\n}}\n")
	_saved[place] = takes
	_done.clear()
	return OK


## Posição e eixos de um Transform3D no formato do arquivo.
static func pose(xf: Transform3D, step := 1e-6) -> Dictionary:
	var b := xf.basis
	return {"pos": short([xf.origin.x, xf.origin.y, xf.origin.z], step),
		"base": short([b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z], step)}


static func short(values: Array, step := 1e-5) -> Array:
	return values.map(func(v: float) -> float: return snappedf(v, step))


## Linha de um rastro na tela, a partir dos pontos dele no mundo. Os que mudariam a linha em menos de 1 pixel ficam de fora.
func line(points: PackedVector3Array) -> Array:
	var to_eye := _eye().affine_inverse()
	var px := PackedVector2Array()
	for p in points:
		var at := to_eye * p
		if at.z < -_camera.near:
			px.append(_project(at))
	var out := []
	var kept := 0
	for i in px.size():
		if i == 0 or i == px.size() - 1 or _strays(px, kept, i + 1):
			kept = i
			out.append(short([px[i].x, px[i].y], 1.0))
	return out


## Algum ponto entre estes dois fica a mais de 1 pixel da reta que os une?
static func _strays(px: PackedVector2Array, from: int, to: int) -> bool:
	for i in range(from + 1, to):
		if px[i].distance_to(Geometry2D.get_closest_point_to_segment(px[i], px[from], px[to])) > 1.0:
			return true
	return false


func _tick(_t: float) -> void:
	_sample.call_deferred()  # os outros tweens do quadro ainda vão rodar


func _sample() -> void:
	var delta := _tree.root.get_process_delta_time()
	if _clock == null:
		return
	var frame := Engine.get_process_frames()
	_frozen += maxi(frame - _frame - 1, 0)  # com o jogo em pausa, nem o relógio roda
	_frame = frame
	if delta <= 0.0:  # o tempo está congelado, e este quadro repete o anterior
		_frozen += 1
		return
	if not is_equal_approx(Engine.time_scale, 1.0):
		_slowed += 1
	if _on_air and not _camera.is_current():
		_cut = true
	time += delta
	if not _in_scene():  # o jogo tirou o objeto: o tempo segue sem ele
		return
	var from := _eye()
	_last = _node.get_global_transform_interpolated()
	var px := _project(from.affine_inverse() * _last.origin)
	var lens := {"fov": _camera.fov, "fov_eixo": "largura" if _camera.keep_aspect == Camera3D.KEEP_WIDTH else "altura"}
	var row := {"t": time, "fase": _phase, "px": short([px.x, px.y], 1e-3), "camera": pose(from, 1e-8).merged(lens)}
	row.merge(pose(_last * seen))
	if finger != Vector2.INF:
		row["dedo"] = short([finger.x, finger.y], 1e-3)
	if details.is_valid():
		row.merge(details.call())
	_take["quadros"].append(row)


func _in_scene() -> bool:
	return is_instance_valid(_node) and _node.is_inside_tree()


func _eye() -> Transform3D:
	return eye.call() if eye.is_valid() else _camera.get_camera_transform()


## Pixel de um ponto dado nos eixos da câmera.
func _project(at: Vector3) -> Vector2:
	var span := _screen.x if _camera.keep_aspect == Camera3D.KEEP_WIDTH else _screen.y
	return _screen * 0.5 + Vector2(at.x, -at.y) * (0.5 * span / (tan(deg_to_rad(_camera.fov) * 0.5) * -at.z))
