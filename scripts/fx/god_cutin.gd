extends Control
## Corte do deus (direção de UI 2026-12-06: "chain 5+ triggers a god cut-in"; aqui acompanha a voz do deus, que
## o criador pôs na chain 4 e em cada nível acima, contando também a escada da sequência).
## Uma faixa de papel inclinada atravessa o topo da tela, acima do poço, emoldurada na cor do deus; a ilustração
## aprovada entra por ela e o elemento saliente (disco de Rá, chifres de Ísis, orelhas de Anúbis e Set) rompe a
## borda de cima, como pede a regra do retrato do kit Nilo. Nome e título vêm do catálogo localizado.
## Não mostra número (a chain continua no callout do tabuleiro), não recebe toque e não mexe na simulação.
## Roda em tempo real: o hitstop (Engine.time_scale) não o congela; a pausa o recolhe na hora.

const DUR_IN := 0.2
const HOLD := 0.62
const DUR_OUT := 0.26
const EXTEND := 0.45            # um novo nível durante o corte segura a faixa mais um pouco
## Faixa no canvas 720 (sobe para a direita ~3,7°; o pé esquerdo encosta no topo do poço, y 210).
const TOP_L := Vector2(-60.0, 64.0)
const TOP_R := Vector2(780.0, 10.0)
const BOT_R := Vector2(780.0, 186.0)
const BOT_L := Vector2(-60.0, 240.0)
const FRAME := 11.0             # moldura na cor do deus, acima e abaixo do papel
const ART_H := 212.0            # altura da ilustração (o topo sai da faixa sem sair da tela)
const ART_X := 14.0
const PAPER := Color("fbeed7")
const BROWN := Color("402433")
const RULE := Color("8e3924")
const PAPER_TEX := preload("res://assets/ui/nilo/paper.webp")

var god_id := "ra"
var accent := Color("e07a2f")
var god_name := ""
var god_title := ""
var art: Texture2D
var t := -1.0                    # < 0: inativo
var hold_until := 0.0
var punch := 0.0
var level := 0
var plays := 0                   # quantas vezes entrou (testes)
var reduce_motion := false
var reduce_flashes := false
var _edge_top: PackedVector2Array
var _edge_bot: PackedVector2Array
var _streaks: Array = []
var _sparks: Array = []
var _rng := RandomNumberGenerator.new()   # só visual, semente própria: não é o RNG da partida


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	z_index = 40
	_rng.seed = 7123


func setup(gid: String, acc: Color, name_text: String, title_text: String) -> void:
	god_id = gid
	accent = acc
	god_name = name_text
	god_title = title_text
	var path := "res://assets/ui/nilo/cutin_%s.webp" % gid
	art = load(path) if ResourceLoader.exists(path) else null
	_build_edges()


## Bordas talhadas (a mesma ideia do recorte das fitas do kit), fixas por partida.
func _build_edges() -> void:
	_edge_top = PackedVector2Array()
	_edge_bot = PackedVector2Array()
	var n := 18
	for i in n + 1:
		var k := float(i) / n
		var jt := (_rng.randf() - 0.5) * 5.0 if i > 0 and i < n else 0.0
		var jb := (_rng.randf() - 0.5) * 5.0 if i > 0 and i < n else 0.0
		_edge_top.append(TOP_L.lerp(TOP_R, k) + Vector2(0, jt))
		_edge_bot.append(BOT_L.lerp(BOT_R, k) + Vector2(0, jb))


func is_playing() -> bool:
	return t >= 0.0


## Entra (ou, se já está na tela, segura mais e dá um soco na ilustração).
func play(chain_level: int) -> void:
	level = chain_level
	if t >= 0.0:
		# já na tela (inclusive saindo): segura mais um pouco a partir de agora, sem reiniciar a entrada
		hold_until = maxf(hold_until, maxf(0.0, t - DUR_IN) + EXTEND)
		punch = 1.0
		_burst(10)
		return
	t = 0.0
	hold_until = HOLD
	punch = 0.0
	plays += 1
	visible = true
	_streaks.clear()
	for i in 12:
		_streaks.append({"y": _rng.randf(), "x": _rng.randf_range(0.0, 900.0), "len": _rng.randf_range(90.0, 260.0),
			"w": _rng.randf_range(1.6, 4.2), "sp": _rng.randf_range(1300.0, 2100.0), "gold": i % 3 == 0})
	_sparks.clear()
	_burst(18)


## Some na hora (pausa, fim de jogo, escolha de carta, resultado).
func dismiss() -> void:
	t = -1.0
	visible = false
	_sparks.clear()


func _burst(n: int) -> void:
	for i in n:
		var k := _rng.randf()
		var on_top := _rng.randf() < 0.5
		var p := (TOP_L.lerp(TOP_R, k) if on_top else BOT_L.lerp(BOT_R, k))
		_sparks.append({"p": p, "v": Vector2(_rng.randf_range(-260.0, -60.0), _rng.randf_range(-90.0, 90.0)),
			"life": _rng.randf_range(0.35, 0.7), "max": 0.7, "s": _rng.randf_range(2.0, 4.2)})


func _process(delta: float) -> void:
	if t < 0.0:
		return
	# tempo real: desfaz o Engine.time_scale do hitstop (o Movie Maker continua com passo fixo)
	var dt := clampf(delta / maxf(Engine.time_scale, 0.01), 0.0, 0.25)
	t += dt
	punch = maxf(0.0, punch - dt * 4.0)
	for s in _streaks:
		s.x -= s.sp * dt
		if s.x + s.len < -80.0:
			s.x = 820.0 + _rng.randf_range(0.0, 200.0)
			s.y = _rng.randf()
	var keep := []
	for p in _sparks:
		p.life -= dt
		if p.life > 0.0:
			p.p += p.v * dt
			p.v.y += 120.0 * dt
			keep.append(p)
	_sparks = keep
	if t >= DUR_IN + hold_until + DUR_OUT:
		dismiss()
		return
	queue_redraw()


## 0..1 da entrada, 0..1 da saída.
func _phase() -> Vector2:
	var p_in := clampf(t / DUR_IN, 0.0, 1.0)
	var p_out := clampf((t - DUR_IN - hold_until) / DUR_OUT, 0.0, 1.0)
	return Vector2(p_in, p_out)


static func _back_out(x: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)


func _shift() -> float:
	if reduce_motion:
		return 0.0
	var ph := _phase()
	if ph.y > 0.0:
		return -900.0 * ph.y * ph.y
	return 900.0 * (1.0 - _back_out(ph.x))


func _alpha() -> float:
	var ph := _phase()
	if reduce_motion:
		return clampf(ph.x * 1.6, 0.0, 1.0) * (1.0 - ph.y)
	return 1.0


static func _offset_poly(pts: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + d)
	return out


func _band_poly(dx: float, grow: float) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for p in _edge_top:
		poly.append(p + Vector2(dx, -grow))
	for i in range(_edge_bot.size() - 1, -1, -1):
		poly.append(_edge_bot[i] + Vector2(dx, grow))
	return poly


func _draw() -> void:
	if t < 0.0:
		return
	var a := _alpha()
	var dx := _shift()
	var ph := _phase()
	# sombra, moldura na cor do deus (papel multiplicado), papel creme
	var shadow := _offset_poly(_band_poly(dx, FRAME), Vector2(0, 9))
	draw_colored_polygon(shadow, Color(0.16, 0.06, 0.13, 0.38 * a))
	var frame := _band_poly(dx, FRAME)
	var acc := accent.darkened(0.12)
	acc.a = a
	draw_colored_polygon(frame, acc, _uvs(frame), PAPER_TEX)
	var band := _band_poly(dx, 0.0)
	var paper := PAPER
	paper.a = a
	draw_colored_polygon(band, paper, _uvs(band), PAPER_TEX)
	# filetes internos (como as fitas do kit)
	var rule_col := Color(accent.r, accent.g, accent.b, 0.55 * a)
	draw_polyline(_offset_poly(_edge_top, Vector2(dx, 9.0)), rule_col, 1.6, true)
	draw_polyline(_offset_poly(_edge_bot, Vector2(dx, -9.0)), rule_col, 1.6, true)
	# riscos de velocidade (tinta) correndo por dentro da faixa
	if not reduce_motion:
		for s in _streaks:
			var k: float = s.y
			var y0: float = lerpf(TOP_L.y, BOT_L.y, 0.15 + 0.7 * k)
			var slope := (TOP_R.y - TOP_L.y) / (TOP_R.x - TOP_L.x)
			var x0: float = float(s.x) + dx * 0.4
			var x1: float = x0 + float(s.len)
			var col := Color(accent.r, accent.g, accent.b, 0.22 * a) if not s.gold else Color(0.95, 0.75, 0.39, 0.3 * a)
			draw_line(Vector2(x0, y0 + (x0 - TOP_L.x) * slope), Vector2(x1, y0 + (x1 - TOP_L.x) * slope), col, s.w, true)
	# ilustração: recortada pelo pé da faixa, livre por cima (o disco, os chifres e as orelhas rompem a borda)
	if art != null:
		var sc := 1.0 + 0.06 * punch * (0.0 if reduce_motion else 1.0)
		var w0 := ART_H * float(art.get_width()) / float(art.get_height())
		var h := ART_H * sc
		var w := w0 * sc
		var drift := 0.0 if reduce_motion else -26.0 * clampf((t - DUR_IN) / maxf(0.01, hold_until), 0.0, 1.0)
		var ax := ART_X + dx * 1.18 + drift
		var bottom := BOT_L.lerp(BOT_R, clampf((ax + w0 * 0.5 - BOT_L.x) / (BOT_R.x - BOT_L.x), 0.0, 1.0)).y
		var rect := Rect2(ax - (w - w0) * 0.5, bottom - h + 8.0, w, h)
		var art_poly := PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0),
			rect.end, rect.position + Vector2(0, rect.size.y)])
		var clip_bot := PackedVector2Array()
		clip_bot.append_array([Vector2(-1200, -600), Vector2(2000, -600)])
		for i in range(_edge_bot.size() - 1, -1, -1):
			clip_bot.append(_edge_bot[i] + Vector2(dx, -3.0))
		var parts := Geometry2D.intersect_polygons(art_poly, _reverse_if_needed(clip_bot))
		for part in parts:
			var uvs := PackedVector2Array()
			for p in part:
				uvs.append(Vector2((p.x - rect.position.x) / rect.size.x, (p.y - rect.position.y) / rect.size.y))
			draw_colored_polygon(part, Color(1, 1, 1, a), uvs, art)
	# nome e título, inclinados com a faixa, do lado oposto ao rosto
	var text_a := clampf((ph.x - 0.45) / 0.55, 0.0, 1.0) * a * (1.0 - ph.y)
	if text_a > 0.01:
		var ang := atan2(TOP_R.y - TOP_L.y, TOP_R.x - TOP_L.x)
		var cx := 548.0 + dx * 0.9 + (0.0 if reduce_motion else 40.0 * (1.0 - text_a))
		var cy := lerpf(TOP_L.y, BOT_L.y, 0.5) + (TOP_R.y - TOP_L.y) * (cx - TOP_L.x) / (TOP_R.x - TOP_L.x)
		draw_set_transform(Vector2(cx, cy), ang)
		var serif := Ui.font("title")
		var cond := Ui.font("num")
		var name_fs := 74
		var nw := serif.get_string_size(god_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
		if nw > 330.0:
			name_fs = int(name_fs * 330.0 / nw)
			nw = serif.get_string_size(god_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
		var col := BROWN
		col.a = text_a
		draw_string(serif, Vector2(-nw * 0.5, 6.0), god_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs, col)
		var title := god_title.to_upper()
		var tfs := 22
		var tw := cond.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x + title.length() * 3.0
		var rc := RULE
		rc.a = text_a
		var x := -tw * 0.5
		for ch in title:
			draw_string(cond, Vector2(x, 46.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, rc)
			x += cond.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x + 3.0
		draw_line(Vector2(-tw * 0.5 - 62.0, 38.0), Vector2(-tw * 0.5 - 14.0, 38.0), rc, 1.6, true)
		draw_line(Vector2(tw * 0.5 + 14.0, 38.0), Vector2(tw * 0.5 + 62.0, 38.0), rc, 1.6, true)
		draw_set_transform(Vector2.ZERO, 0.0)
	# brilho que cruza o papel (fora com "reduzir flashes")
	if not reduce_flashes and not reduce_motion and ph.y <= 0.0:
		var s := clampf((t - DUR_IN * 0.6) / 0.42, 0.0, 1.0)
		if s > 0.0 and s < 1.0:
			var sx := lerpf(-120.0, 840.0, s)
			var sheen := PackedVector2Array([Vector2(sx, -20), Vector2(sx + 46.0, -20), Vector2(sx - 22.0, 260.0), Vector2(sx - 68.0, 260.0)])
			var parts := Geometry2D.intersect_polygons(sheen, _band_poly(dx, 0.0))
			for part in parts:
				draw_colored_polygon(part, Color(1.0, 0.97, 0.86, 0.32 * sin(s * PI)))
	# poeira de ouro nas bordas
	for p in _sparks:
		var k: float = clampf(p.life / p.max, 0.0, 1.0)
		var c: Vector2 = p.p + Vector2(dx * 0.5, 0)
		var r: float = p.s * (0.6 + 0.4 * k)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 1.6), c + Vector2(r, 0), c + Vector2(0, r * 1.6), c + Vector2(-r, 0)]),
			Color(0.96, 0.75, 0.39, 0.85 * k * a))


func _uvs(poly: PackedVector2Array) -> PackedVector2Array:
	var uvs := PackedVector2Array()
	for p in poly:
		uvs.append(Vector2((p.x + 60.0) / 840.0, p.y / 250.0))
	return uvs


static func _reverse_if_needed(poly: PackedVector2Array) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(poly):
		return poly
	var r := poly.duplicate()
	r.reverse()
	return r
