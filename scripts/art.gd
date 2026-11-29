class_name Art
extends RefCounted
## Arte desenhada em código: retratos dos deuses, ícones de relíquias e de itens.

const GOLD := Color("e6b84a")
const CREAM := Color("f6ead0")


static func _pts(c: Vector2, r: float, raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in raw:
		out.append(c + Vector2(p[0], p[1]) * r)
	return out


## Retrato do deus (perfil voltado para a direita) dentro de um círculo de raio r.
static func draw_portrait(ci: CanvasItem, c: Vector2, r: float, god_id: String) -> void:
	match god_id:
		"ra":
			ci.draw_circle(c + Vector2(-0.12, -0.42) * r, r * 0.42, Color("d9452f"))
			ci.draw_arc(c + Vector2(-0.12, -0.42) * r, r * 0.42, 0, TAU, 32, GOLD, r * 0.05, true)
			ci.draw_colored_polygon(_pts(c, r, [[-0.42, 0.95], [-0.5, 0.25], [-0.38, -0.2], [-0.05, -0.36],
				[0.3, -0.26], [0.52, -0.05], [0.6, 0.1], [0.6, 0.26], [0.46, 0.2], [0.3, 0.3],
				[0.16, 0.55], [0.22, 0.95]]), Color("8a5a2b"))
			ci.draw_colored_polygon(_pts(c, r, [[0.38, -0.12], [0.58, 0.0], [0.62, 0.16], [0.6, 0.3],
				[0.5, 0.18], [0.38, 0.14]]), Color("3a2a1a"))
			ci.draw_colored_polygon(_pts(c, r, [[-0.1, 0.4], [0.18, 0.5], [0.22, 0.95], [-0.2, 0.95]]), Color("c9a06a"))
			ci.draw_line(c + Vector2(0.16, -0.02) * r, c + Vector2(0.06, 0.34) * r, Color("2a1d10"), r * 0.08, true)
			ci.draw_circle(c + Vector2(0.18, -0.08) * r, r * 0.1, CREAM)
			ci.draw_circle(c + Vector2(0.2, -0.08) * r, r * 0.055, Color("1a1208"))
			ci.draw_colored_polygon(_pts(c, r, [[-0.48, 0.66], [0.24, 0.66], [0.22, 0.82], [-0.46, 0.82]]), GOLD)
		"isis":
			ci.draw_colored_polygon(_pts(c, r, [[0.05, -0.36], [0.28, -0.32], [0.36, -0.16], [0.5, 0.02],
				[0.4, 0.08], [0.44, 0.16], [0.38, 0.2], [0.4, 0.32], [0.2, 0.44], [0.14, 0.95],
				[-0.14, 0.95], [-0.1, 0.4]]), Color("c98e5a"))
			ci.draw_colored_polygon(_pts(c, r, [[-0.56, 0.78], [-0.6, 0.05], [-0.44, -0.34], [-0.1, -0.48],
				[0.24, -0.42], [0.3, -0.28], [0.06, -0.24], [0.0, 0.02], [-0.06, 0.42], [-0.2, 0.78]]), Color("1c2340"))
			ci.draw_line(c + Vector2(0.3, -0.28) * r, c + Vector2(-0.5, -0.2) * r, GOLD, r * 0.07, true)
			ci.draw_colored_polygon(_pts(c, r, [[-0.24, -0.5], [0.06, -0.5], [0.06, -0.66], [-0.04, -0.66],
				[-0.04, -0.9], [-0.24, -0.9]]), GOLD)
			ci.draw_colored_polygon(_pts(c, r, [[0.14, -0.1], [0.3, -0.14], [0.36, -0.08], [0.2, -0.04]]), Color("1a1208"))
			ci.draw_line(c + Vector2(0.14, -0.08) * r, c + Vector2(0.0, -0.06) * r, Color("1a1208"), r * 0.04, true)
			ci.draw_colored_polygon(_pts(c, r, [[-0.3, 0.66], [0.3, 0.66], [0.26, 0.84], [-0.3, 0.84]]), Color("2f5fc8"))
			ci.draw_line(c + Vector2(-0.3, 0.72) * r, c + Vector2(0.28, 0.72) * r, GOLD, r * 0.04, true)
		"anubis":
			ci.draw_colored_polygon(_pts(c, r, [[-0.38, 0.95], [-0.46, 0.3], [-0.4, -0.05], [-0.3, -0.22],
				[-0.24, -0.95], [-0.04, -0.3], [0.14, -0.24], [0.74, -0.06], [0.84, 0.04], [0.72, 0.16],
				[0.22, 0.24], [0.12, 0.5], [0.16, 0.95]]), Color("17120e"))
			ci.draw_line(c + Vector2(-0.22, -0.78) * r, c + Vector2(-0.12, -0.36) * r, GOLD, r * 0.05, true)
			ci.draw_colored_polygon(_pts(c, r, [[0.04, -0.14], [0.22, -0.16], [0.26, -0.1], [0.08, -0.08]]), GOLD)
			ci.draw_colored_polygon(_pts(c, r, [[-0.48, 0.62], [0.2, 0.62], [0.18, 0.84], [-0.46, 0.84]]), GOLD)
			for i in 4:
				var x := -0.42 + i * 0.16
				ci.draw_line(c + Vector2(x, 0.64) * r, c + Vector2(x, 0.82) * r, Color("2f5fc8"), r * 0.05, true)


## Ícone de relíquia (meia-largura s).
static func draw_relic_icon(ci: CanvasItem, c: Vector2, s: float, id: String) -> void:
	var w := maxf(2.0, s * 0.16)
	match id:
		"pena_maat":
			ci.draw_colored_polygon(Ui.ellipse(c, s * 0.32, s * 0.95, 0.35), CREAM)
			ci.draw_line(c + Vector2(-0.3, 0.9) * s, c + Vector2(0.3, -0.9) * s, Color("8a6a3c"), w * 0.6, true)
		"ampulheta":
			ci.draw_rect(Rect2(c + Vector2(-0.7, -0.95) * s, Vector2(1.4, 0.18) * s), GOLD)
			ci.draw_rect(Rect2(c + Vector2(-0.7, 0.77) * s, Vector2(1.4, 0.18) * s), GOLD)
			ci.draw_colored_polygon(_pts(c, s, [[-0.5, -0.77], [0.5, -0.77], [0.0, 0.0]]), CREAM)
			ci.draw_colored_polygon(_pts(c, s, [[0.0, 0.0], [0.5, 0.77], [-0.5, 0.77]]), Color("e0b56a"))
		"sandalias":
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, 0.1) * s, s * 0.42, s * 0.9), Color("c9a06a"))
			ci.draw_arc(c + Vector2(0, -0.2) * s, s * 0.42, PI, TAU, 12, Color("6e4a22"), w, true)
			ci.draw_line(c + Vector2(0, -0.6) * s, c + Vector2(0, -0.2) * s, Color("6e4a22"), w, true)
		"pilar_djed":
			ci.draw_rect(Rect2(c + Vector2(-0.22, -0.4) * s, Vector2(0.44, 1.35) * s), GOLD)
			for i in 4:
				ci.draw_rect(Rect2(c + Vector2(-0.6, -0.95 + i * 0.16) * s, Vector2(1.2, 0.1) * s), GOLD)
		"rolo_papiro":
			ci.draw_rect(Rect2(c + Vector2(-0.6, -0.7) * s, Vector2(1.2, 1.4) * s), CREAM)
			ci.draw_circle(c + Vector2(-0.6, 0) * s, s * 0.22, Color("d6c39a"))
			ci.draw_circle(c + Vector2(0.6, 0) * s, s * 0.22, Color("d6c39a"))
			for i in 3:
				ci.draw_line(c + Vector2(-0.35, -0.35 + i * 0.3) * s, c + Vector2(0.35, -0.35 + i * 0.3) * s, Color("8a6a3c"), w * 0.5)
		"lamparina":
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(-0.1, 0.4) * s, s * 0.6, s * 0.35), Color("b5713a"))
			ci.draw_colored_polygon(_pts(c, s, [[0.3, 0.3], [0.9, 0.15], [0.8, 0.45], [0.35, 0.6]]), Color("b5713a"))
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0.82, -0.15) * s, s * 0.14, s * 0.32), Color("ffb347"))
		"bracelete":
			ci.draw_arc(c, s * 0.7, 0, TAU, 32, Color("c27a4a"), s * 0.32, true)
			ci.draw_circle(c + Vector2(0, -0.7) * s, s * 0.2, Color("2db3ab"))
		"escaravelho_ouro":
			Ui.draw_symbol(ci, c, 2, s, GOLD, Color("8a6a3c"))
		"cetro_was":
			ci.draw_line(c + Vector2(0.05, -0.75) * s, c + Vector2(0.05, 0.85) * s, GOLD, w * 1.2, true)
			ci.draw_line(c + Vector2(0.05, -0.75) * s, c + Vector2(0.55, -0.95) * s, GOLD, w * 1.2, true)
			ci.draw_line(c + Vector2(0.05, 0.85) * s, c + Vector2(-0.25, 0.95) * s, GOLD, w, true)
			ci.draw_line(c + Vector2(0.05, 0.85) * s, c + Vector2(0.35, 0.95) * s, GOLD, w, true)
		"colar_lapis":
			ci.draw_arc(c + Vector2(0, -0.5) * s, s * 0.9, 0.15, PI - 0.15, 20, Color("2f5fc8"), s * 0.32, true)
			ci.draw_arc(c + Vector2(0, -0.5) * s, s * 1.1, 0.2, PI - 0.2, 20, GOLD, s * 0.12, true)
		"coracao_pesado":
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, 0.15) * s, s * 0.55, s * 0.7), Color("c0392b"))
			ci.draw_rect(Rect2(c + Vector2(-0.3, -0.85) * s, Vector2(0.6, 0.35) * s), Color("c0392b"))
			ci.draw_arc(c + Vector2(-0.55, -0.1) * s, s * 0.25, PI * 0.5, PI * 1.5, 10, GOLD, w * 0.7, true)
			ci.draw_arc(c + Vector2(0.55, -0.1) * s, s * 0.25, -PI * 0.5, PI * 0.5, 10, GOLD, w * 0.7, true)
		"coroa_dupla":
			ci.draw_colored_polygon(_pts(c, s, [[-0.75, 0.8], [-0.75, -0.2], [-0.35, -0.2], [-0.35, 0.25],
				[0.35, 0.25], [0.45, -0.6], [0.75, -0.6], [0.75, 0.8]]), Color("c0392b"))
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, -0.25) * s, s * 0.3, s * 0.65), CREAM)


## Ícone de item que cai do céu.
static func draw_item_icon(ci: CanvasItem, c: Vector2, s: float, id: String) -> void:
	var gold := Color("ffd86a")
	var w := maxf(2.0, s * 0.18)
	match id:
		"raio_solar":
			# Disco solar com feixe largo descendo
			ci.draw_colored_polygon(_pts(c, s, [[-0.22, -0.3], [0.22, -0.3], [0.55, 0.95], [-0.55, 0.95]]), Color(1, 0.85, 0.4, 0.85))
			ci.draw_colored_polygon(_pts(c, s, [[-0.08, -0.3], [0.08, -0.3], [0.2, 0.95], [-0.2, 0.95]]), Color(1, 1, 0.85, 0.95))
			for k in 8:
				var a := TAU * k / 8.0
				ci.draw_line(c + Vector2(0, -0.5) * s + Vector2(cos(a), sin(a)) * s * 0.42,
					c + Vector2(0, -0.5) * s + Vector2(cos(a), sin(a)) * s * 0.62, gold, w * 0.6, true)
			ci.draw_circle(c + Vector2(0, -0.5) * s, s * 0.36, Color("ff6a2a"))
		"disco_flamejante":
			ci.draw_colored_polygon(_pts(c, s, [[-1.0, 0.0], [-0.55, -0.3], [-0.55, 0.3]]), Color("ff8a2a"))
			ci.draw_colored_polygon(_pts(c, s, [[1.0, 0.0], [0.55, -0.3], [0.55, 0.3]]), Color("ff8a2a"))
			ci.draw_colored_polygon(Ui.ellipse(c, s * 0.62, s * 0.36), Color("ff6a2a"))
			ci.draw_colored_polygon(Ui.ellipse(c, s * 0.36, s * 0.2), gold)
		"chuva_fogo":
			for p in [Vector2(-0.5, -0.4), Vector2(0.4, -0.55), Vector2(0.0, 0.35)]:
				var q: Vector2 = c + p * s
				ci.draw_colored_polygon(_pts(q, s, [[0.0, -0.45], [0.2, 0.05], [-0.2, 0.05]]), Color("ff8a2a"))
				ci.draw_circle(q + Vector2(0, 0.12) * s, s * 0.22, Color("ff6a2a"))
		"no_tyet":
			ci.draw_arc(c + Vector2(0, -0.5) * s, s * 0.32, 0, TAU, 20, Color("e0503a"), w, true)
			ci.draw_line(c + Vector2(0, -0.18) * s, c + Vector2(0, 0.95) * s, Color("e0503a"), w * 1.3, true)
			ci.draw_line(c + Vector2(0, -0.1) * s, c + Vector2(-0.6, 0.35) * s, Color("e0503a"), w, true)
			ci.draw_line(c + Vector2(0, -0.1) * s, c + Vector2(0.6, 0.35) * s, Color("e0503a"), w, true)
		"agua_nilo":
			for i in 3:
				var pts := PackedVector2Array()
				for k in 9:
					var x := -0.9 + k * 0.225
					pts.append(c + Vector2(x, -0.5 + i * 0.5 + sin(x * 6.0) * 0.12) * s)
				ci.draw_polyline(pts, Color("5ac8f0"), w, true)
		"asas_isis":
			# Duas asas abertas: penas em leque saindo do centro
			for side in [-1.0, 1.0]:
				for k in 4:
					var ang := deg_to_rad(-25.0 + k * 22.0)
					var dir := Vector2(side * cos(ang), sin(ang))
					var len := 0.95 - k * 0.12
					var mid := c + Vector2(0, -0.1) * s + dir * s * len * 0.5
					ci.draw_colored_polygon(Ui.ellipse(mid, s * len * 0.5, s * 0.13, dir.angle()),
						Color("5ac8f0").lerp(CREAM, k * 0.22))
			ci.draw_circle(c + Vector2(0, -0.1) * s, s * 0.2, gold)
		"mangual":
			# Cabo inclinado e três correntes de contas pendendo da ponta
			var tip := c + Vector2(0.2, -0.75) * s
			ci.draw_line(c + Vector2(-0.55, 0.95) * s, tip, gold, w * 1.3, true)
			for k in 3:
				var dx := 0.12 + k * 0.22
				for j in 4:
					var p := tip + Vector2(dx * (j + 1) * 0.35, 0.3 + j * 0.3) * s
					ci.draw_circle(p, s * 0.11, Color("5a8af0") if j % 2 == 0 else gold)
		"balanca_maat":
			ci.draw_line(c + Vector2(0, -0.8) * s, c + Vector2(0, 0.9) * s, gold, w, true)
			ci.draw_line(c + Vector2(-0.8, -0.5) * s, c + Vector2(0.8, -0.5) * s, gold, w, true)
			for side in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(side * 0.8, -0.5) * s, c + Vector2(side * 0.8, 0.1) * s, gold, w * 0.5, true)
				ci.draw_arc(c + Vector2(side * 0.8, 0.1) * s, s * 0.3, 0, PI, 10, gold, w, true)
			ci.draw_rect(Rect2(c + Vector2(-0.4, 0.8) * s, Vector2(0.8, 0.15) * s), gold)
		"jarro_canopico":
			ci.draw_colored_polygon(Ui.ellipse(c + Vector2(0, 0.3) * s, s * 0.5, s * 0.62), Color("d6c39a"))
			ci.draw_colored_polygon(_pts(c, s, [[-0.35, -0.3], [0.35, -0.3], [0.5, -0.55], [0.15, -0.6],
				[0.05, -0.95], [-0.15, -0.65], [-0.4, -0.55]]), Color("17120e"))
			ci.draw_line(c + Vector2(-0.3, 0.3) * s, c + Vector2(0.3, 0.3) * s, Color("2f5fc8"), w * 0.6, true)
