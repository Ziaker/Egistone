class_name MLLancamento
extends RefCounted
## Toca uma receita do Motion Lens (docs/RECEITA.md). A carta sai com o lugar, a velocidade, o giro, o tamanho e a forma
## que tinha na mao, faz a curva da receita e termina exatamente na pose do slot. As contas sao as de throw/recipe.py.
##
## No Magispelll, dentro de Throws._swing (throws.gd), no lugar de "place", "pose" e do tween do voo:
##
##   var giro := MLLancamento.read("res://receitas/giro.json")     # uma vez so, ao abrir o jogo
##
##   var fly := MLLancamento.new(giro, slot, from, to, rig.goal, {
##       "vel": card.drift,                         # px/s na tela: card.follow() ja mede enquanto ela esta na mao
##       "spin": Vector3(0, 0, card.twirl),         # rad/s nos eixos da carta; o jogo so mede o giro
##       "flick": flick,                            # puxao na tela: direcao e forca, de 0 a 1
##       "corpo": Vector2(card.body.scale.x, card.body.scale.y),
##       "bend": card.bend()})
##   var tw := create_tween()
##   tw.tween_method(func(t: float):
##       var p := fly.at(t)
##       card.global_transform = p["xf"]
##       card.stretch(p["corpo"].x, p["corpo"].y)
##       card.param("bend", p["bend"]), 0.0, fly.flight, fly.flight)
##   await tw.finished                              # e _slam continua dai, na mesma velocidade
##
## Para tocar tambem a queda e o assentamento, leve o tween ate fly.total: o contato com a mesa e em fly.touch.

const FORMAT := "motion-lens.lancamento"
const VERSION := 1
const PROGRESS := ["progresso", "distancia", "giro", "virada"]  ## vao de 0 a 1; o fim e sempre levado a 1
const PACE_STEP := 0.01          ## fracao do voo, para cada lado, em que ritmo e sentido da rota sao medidos
const ROUTE_CHECKS := 32         ## em quantos trechos a rota e conferida contra a borda da tela

var flight: float                ## quanto dura o voo, em segundos
var touch: float                 ## quando ela encosta no slot
var total: float                 ## quando para de se mexer
var force: float                 ## do puxao, de 0 a 1: mistura as curvas "calmo" e "forte"
var side: float                  ## -1 = a volta sai pela esquerda, 1 = pela direita
var turns: int
var room := 1.0                  ## quanto da volta cabe entre a rota e a borda da tela

var _recipe: Dictionary
var _slot: Dictionary
var _melts: Dictionary           ## em que fracao do voo se desfaz cada coisa que ela trazia da mao
var _view: Transform3D
var _to: Transform3D
var _enter: Vector3              ## onde o voo entrega a carta para a queda
var _half: Vector2               ## meia tela, em pixels
var _lens: float                 ## tangente de meia largura da tela
var _hand := {"vel": Vector2.ZERO, "spin": Vector3.ZERO, "flick": Vector2.ZERO, "corpo": Vector2.ONE, "bend": 0.0}
var _q0: Quaternion
var _q1: Quaternion              ## ate a virada, o destino e a pose do slot vista do outro lado
var _p0: Vector2
var _p1: Vector2
var _v0: Vector2
var _v1: Vector2
var _d0: float
var _d1: float
var _sink: float
var _seen0: float
var _seen1: float


## A receita do arquivo. Se ele nao serve, avisa no console o motivo e devolve {}: confira antes de tocar.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("MLLancamento: nao achei a receita " + path)
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("formato") != FORMAT:
		push_error("MLLancamento: %s nao e uma receita de lancamento (%s)" % [path, FORMAT])
		return {}
	if int(data.get("versao", 0)) > VERSION:
		push_error("MLLancamento: %s e da versao %s; este leitor le ate a %d" % [path, data["versao"], VERSION])
		return {}
	return data


## "from" e onde a carta esta; "to", a pose final dela, deitada no slot; "view", a camera do jogo sem tremor.
func _init(recipe: Dictionary, slot: int, from: Transform3D, to: Transform3D, view: Transform3D, hand := {}) -> void:
	_recipe = recipe
	_slot = recipe["slots"][slot]
	_melts = recipe["inicio"]
	_hand.merge(hand, true)
	_view = view
	_to = to
	var land: Dictionary = recipe["pouso"]
	flight = recipe["voo_s"]
	touch = flight + land["queda_s"]
	total = touch + land["assenta_s"]
	var scene: Dictionary = recipe["cena"]
	_half = Vector2(scene["tela"][0], scene["tela"][1]) * 0.5
	_lens = tan(deg_to_rad(scene["camera"]["fov"]) * 0.5)
	if scene["camera"].get("fov_eixo", "largura") == "altura":
		_lens *= _half.x / _half.y

	# O gesto escolhe a forca, o lado e as voltas.
	var flick: Vector2 = _hand["flick"]
	force = minf(flick.length(), 1.0)
	side = signf(flick.x) if absf(flick.x) > recipe["lado"]["gesto_minimo"] else float(recipe["lado"]["por_slot"][slot])
	for v in recipe["voltas"]:
		if force >= v[0]:
			turns = v[1]

	# Pontas da rota: lugar na tela, distancia da camera e a velocidade de cada uma, por voo inteiro.
	_enter = to.origin + Vector3.UP * float(land["altura_m"])
	var fall: Vector3 = Vector3.DOWN * (land["altura_m"] / land["queda_s"])
	_p0 = _to_px(from.origin)
	_p1 = _to_px(_enter)
	_d0 = _depth(from.origin)
	_d1 = _depth(_enter)
	# O jogo mede "vel" nos pixels da tela dele, que pode nao ser a da receita.
	var own: Array = scene.get("tela_do_jogo", scene["tela"])
	_v0 = _hand["vel"] * flight * minf(scene["tela"][0], scene["tela"][1]) / minf(own[0], own[1])
	_v1 = _px_rate(_enter, fall) * flight
	_sink = (view.basis.inverse() * fall).z * -flight
	_q0 = from.basis.get_rotation_quaternion()
	_q1 = to.basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -PI * side)
	_seen0 = from.basis.z.length() / _d0
	_seen1 = to.basis.z.length() / _d1
	room = _fit_screen(slot)


## A carta "t" segundos depois de solta: "xf" (global_transform), "corpo" (Card.stretch) e "bend".
func at(t: float) -> Dictionary:
	if t >= touch:
		var x := (t - touch) / (total - touch)
		var land: Dictionary = _recipe["pouso"]
		return {"xf": _to, "corpo": Vector2.ONE + Vector2(_keys(land["achata_x"], x), _keys(land["achata_y"], x)), "bend": 0.0}
	if t >= flight:
		return {"xf": Transform3D(_to.basis, _enter.lerp(_to.origin, (t - flight) / (touch - flight))), "corpo": Vector2.ONE, "bend": 0.0}
	var u := maxf(t / flight, 0.0)
	var r := _route(u)
	var pos := _at(r)
	var seen := lerpf(_seen0, _seen1, _curve("distancia", u)) * (1.0 + _curve("tamanho", u))
	var b := Basis(_rotation(u)).scaled(Vector3.ONE * seen * r.z)
	# Estica no sentido da rota, nao importa para onde ela esteja virada, e afina o resto.
	var a := _route(maxf(u - PACE_STEP, 0.0))
	var z := _route(minf(u + PACE_STEP, 1.0))
	var pace := Vector2(a.x, a.y).distance_to(Vector2(z.x, z.y)) / (2.0 * PACE_STEP * flight)
	var dir := (_at(z) - _at(a)).normalized()
	var along := 1.0 + _curve("esticao", u) * minf(pace / _recipe["ritmo_cheio_px_s"], 1.0)
	var thin := 1.0 / sqrt(along)
	b.x = b.x * thin + dir * dir.dot(b.x) * (along - thin)
	b.y = b.y * thin + dir * dir.dot(b.y) * (along - thin)
	return {
		"xf": Transform3D(b, pos),
		"corpo": Vector2.ONE.lerp(_hand["corpo"], _melt(u, _melts["esticao"])),
		"bend": _hand["bend"] * _melt(u, _melts["curvatura"]) + _curve("curvatura", u)}


## Rota na tela (x, y) e distancia da camera (z). A distancia muda por fora: nenhum quadro pula para quem olha.
func _route(u: float) -> Vector3:
	var px := _path(u) + Vector2(_curve("desvio_x", u) * side * room, _curve("desvio_y", u))
	return Vector3(px.x, px.y, lerpf(_d0, _d1, _curve("distancia", u)) + _sink * _reach(u))


## O caminho sem a volta.
func _path(u: float) -> Vector2:
	return _p0.lerp(_p1, _curve("progresso", u)) + _v0 * _leave(u, _melts["velocidade"]) + _v1 * _reach(u)


func _rotation(u: float) -> Quaternion:
	var spin: Vector3 = _hand["spin"] * flight
	# A inclinacao que ainda assentava na mao continua um pouco e se desfaz.
	var lean := _q0 * Vector3(spin.x, spin.y, 0.0) * _leave(u, _melts["inclinacao"])
	var hand := _q0.slerp(_q1 if _q1.dot(_q0) >= 0.0 else -_q1, _curve("progresso", u))
	if not lean.is_zero_approx():
		hand = Quaternion(lean.normalized(), lean.length()) * hand
	var roll := -side * TAU * turns * _curve("giro", u) + spin.z * _leave(u, _melts["giro"])
	return (Quaternion(_view.basis.y, side * deg_to_rad(_curve("inclina_y", u))) * Quaternion(_view.basis.x, deg_to_rad(_curve("inclina_x", u))) \
			* hand * Quaternion(Vector3.BACK, roll) * Quaternion(Vector3.UP, PI * side * _curve("virada", u))).normalized()


## A volta encolhe para caber entre a rota e a borda da tela. Com "trava", tambem ponto a ponto: ela nunca leva a carta
## alem do limite.
func _fit_screen(slot: int) -> float:
	var edge: Dictionary = _recipe["borda"]
	var limit := maxf(edge["limite_px"], side * (_p0.x - _half.x))
	var most := 0.0
	var fits := 1.0
	for i in range(1, ROUTE_CHECKS):
		var u := float(i) / ROUTE_CHECKS
		var loop := _curve("desvio_x", u)
		most = maxf(most, loop)
		if edge["trava"] and loop > 1e-6:
			fits = minf(fits, (limit - side * (_path(u).x - _half.x)) / loop)
	if most <= 1e-6:
		return 1.0
	var push: float = 0.15 * _melts["velocidade"] * maxf(side * _v0.x, 0.0)
	var free: float = edge["limite_px"] - side * ((_p0.x + _p1.x) * 0.5 - _half.x) - push
	return maxf(minf(fits, maxf(free / edge["folga"][slot], edge["minimo_px"]) / most), 0.0)


func _curve(name: String, u: float) -> float:
	var calm: Array = _slot["calmo"][name]
	var strong: Array = _slot.get("forte", {}).get(name, calm)
	var v := lerpf(_keys(calm, u), _keys(strong, u), force)
	return v / lerpf(calm[-1][1], strong[-1][1], force) if name in PROGRESS else v


## Chaves [u, valor, inclinacao antes, inclinacao depois], com uma cubica de Hermite entre elas.
static func _keys(keys: Array, u: float) -> float:
	var i := 0
	while i < keys.size() - 2 and u >= keys[i + 1][0]:
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var h: float = b[0] - a[0]
	var x := clampf((u - a[0]) / h, 0.0, 1.0)
	var y := 1.0 - x
	return a[1] * (1.0 + 2.0 * x) * y * y + a[3] * h * x * y * y + b[1] * x * x * (3.0 - 2.0 * x) - b[2] * h * x * x * y


## Quanto anda quem sai com velocidade 1 e para, sem tranco, em "window".
static func _leave(u: float, window: float) -> float:
	var x := minf(u / window, 1.0)
	return window * x * (1.0 - x) * (1.0 - x)


static func _reach(u: float) -> float:
	return u * u * (u - 1.0)


static func _melt(u: float, window: float) -> float:
	return 1.0 - smoothstep(0.0, window, u)


func _depth(p: Vector3) -> float:
	return -(_view.affine_inverse() * p).z


func _to_px(p: Vector3) -> Vector2:
	var local := _view.affine_inverse() * p
	var k := _half.x / (_lens * -local.z)
	return Vector2(_half.x + local.x * k, _half.y - local.y * k)


## Velocidade na tela de quem passa por "p" a "speed" metros por segundo.
func _px_rate(p: Vector3, speed: Vector3) -> Vector2:
	return (_to_px(p + speed * 0.001) - _to_px(p)) * 1000.0


## Do ponto da tela e da distancia da camera para o mundo.
func _at(r: Vector3) -> Vector3:
	var k := _lens * r.z / _half.x
	return _view * Vector3((r.x - _half.x) * k, (_half.y - r.y) * k, -r.z)
