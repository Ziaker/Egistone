extends Node2D
## The head cut from the painting, with a mouth that opens. Origin at the joint of the neck; drawn in the pixels of the painting.

const JOINT := Vector2(425, 133)
const HINGE := Vector2(299, 298)
const LIP := [Vector2(25, 234), Vector2(39, 247), Vector2(59, 260), Vector2(87, 280), Vector2(120, 299), Vector2(157, 311), Vector2(195, 319), Vector2(235, 320), Vector2(267, 312), Vector2(299, 298)]
const INK := Color("251a18")
const RED := Color("b8402e")
const DEEP := Color("431019")
const IVORY := Color("f7efda")

var up: Texture2D
var jaw: Texture2D
var cast := false
var gape := 0.0
var lick := -1.0
var tongue := 1.0                  # how long
var t := 0.0


func _draw() -> void:
	var o := -JOINT
	var open := smoothstep(0.05, 0.26, gape)
	if gape > 0.03:
		_mouth(o)
	_tongue(o)
	draw_set_transform(HINGE + o, -gape, Vector2.ONE)
	if open > 0.0:
		_fang(_lip_at(58.0) - HINGE, -1.0, 44.0 * open, 9.0)
		_fang(_lip_at(92.0) - HINGE, -1.0, 30.0 * open, 7.5)
	draw_texture(jaw, -HINGE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if open > 0.0:
		_fang(_lip_at(52.0) + o + Vector2(0, -6), 1.0, 96.0 * open, 14.0)
		_fang(_lip_at(90.0) + o + Vector2(0, -6), 1.0, 62.0 * open, 11.0)
	draw_texture(up, o)


## The inside of the mouth: between the lip and the same lip carried by the jaw, open to the front.
func _mouth(o: Vector2) -> void:
	var poly := PackedVector2Array()
	var cols := PackedColorArray()
	for i in range(2, LIP.size()):
		poly.append(LIP[i] + o)
		cols.append(RED.lerp(DEEP, smoothstep(50.0, 250.0, LIP[i].x)))
	for i in range(LIP.size() - 2, 1, -1):
		poly.append(_turned(LIP[i], 1.0) + o)
		cols.append(RED.lerp(DEEP, smoothstep(70.0, 290.0, LIP[i].x)))
	var front := PackedVector2Array()
	for i in 11:                       # each point is a point of the lip on its way to the jaw, so the edge never crosses the lips
		var f := i / 10.0
		var p := _turned(_lip_at(59.0 + 74.0 * sin(PI * f)), 1.0 - f) + o
		front.append(p)
		if i > 0 and i < 10:
			poly.append(p)
			cols.append(RED)
	draw_polygon(poly, cols)
	if cast:
		return
	draw_polyline(front, INK, 4.0, true)
	for k in range(1, 6):              # strokes that follow the throat
		var from: Vector2 = LIP[8 - k] - HINGE
		var arc := PackedVector2Array()
		for j in 11:
			arc.append(HINGE + from.rotated(-gape * j / 10.0) + o)
		draw_polyline(arc, Color(INK, 0.62), 5.4 - 0.7 * k, true)


func _turned(p: Vector2, k: float) -> Vector2:
	return HINGE + (p - HINGE).rotated(-gape * k)


func _lip_at(x: float) -> Vector2:
	for i in LIP.size() - 1:
		if x <= LIP[i + 1].x:
			return (LIP[i] as Vector2).lerp(LIP[i + 1], (x - LIP[i].x) / (LIP[i + 1].x - LIP[i].x))
	return LIP[-1]


## A sabre of ivory, bent towards the throat.
func _fang(at: Vector2, down: float, h: float, w: float) -> void:
	if h < 6.0:
		return
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	for i in 8:
		var f := i / 7.0
		var c := at + Vector2(h * (0.36 * f * f), h * f * down)
		var hw := w * pow(1.0 - f, 0.75)
		a.append(c + Vector2(-hw, 0))
		b.append(c + Vector2(hw, 0))
	b.reverse()
	a.append_array(b.slice(1))
	draw_colored_polygon(a, IVORY)
	if not cast:
		draw_polyline(a, INK, 4.2, true)


func _tongue(o: Vector2) -> void:
	if lick < 0.0:
		return
	var k := sin(PI * clampf(lick, 0.0, 1.0))
	var root := _turned(Vector2(66, 270), 0.45) + o
	var l := 190.0 * k * tongue
	if l < 24.0 * tongue:
		return
	var line := PackedVector2Array()
	for i in 14:
		var f := i / 13.0
		line.append(root + Vector2(46.0 - (l + 46.0) * f, 18.0 * f + sin(f * 5.5 - t * 38.0) * 17.0 * f * k))
	var tip := line[13]
	var d := (tip - line[11]).normalized()
	for w in [[17.0, INK], [9.0, Color("d8452f")]]:
		draw_polyline(line, w[1], w[0], true)
		for sgn in [-1.0, 1.0]:
			draw_polyline(PackedVector2Array([tip - d * 3.0, tip + d.rotated(sgn * 0.30) * 26.0 * k, tip + d.rotated(sgn * 0.55) * 54.0 * k]), w[1], w[0] * 0.70, true)
