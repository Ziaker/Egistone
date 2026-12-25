extends "res://scripts/transitions/fx_base.gd"
## 1 "Canto da areia" (particles first): the halftone dots of the panel are grains; the wave of the tap throws them up and
## they settle on the still lines of a vibrating plate (Chladni, 1787) until the next panel calls them home.

## directions of the wave, wave number, turn, ink of the dotted half, ink of the hatched half
const FIGURES := [
	[3, 0.044, 0.0, Color("1d6670"), Color("6a4fa0")],
	[4, 0.050, 0.3927, Color("4a3f8f"), Color("b0563c")],
	[5, 0.056, 0.0, Color("8a3350"), Color("2a8f8a")],
	[7, 0.062, 0.2244, Color("1d6670"), Color("a8456a")],
	[4, 0.074, 0.0, Color("5a3f8c"), Color("c07a34")],
	[5, 0.080, 0.3142, Color("23706a"), Color("7a55b0")],
]
const STEP := 0.96          # seconds on each figure
const NIGHT_LOBES := [[Color("2a4a9a"), Color("6a4aa8")], [Color("5a2f86"), Color("2f86c8")], [Color("23407e"), Color("a05aa0")],
	[Color("4a2f80"), Color("4a7fd8")], [Color("2f6fb0"), Color("7a4aa0")], [Color("6a2f70"), Color("3f8fc8")]]
var cell := 6.0
var _h := 0.0
var plate: ColorRect
var grains: MultiMeshInstance2D
var pm: ShaderMaterial
var gm: ShaderMaterial


func _init() -> void:
	in_len = 0.95
	out_len = 1.05
	short_lag = 0.24
	card_from = 1.45
	card_len = 1.45


func _build() -> void:
	pm = _mat("res://scripts/transitions/grains_plate.gdshader")
	plate = _full_rect(pm)
	gm = _mat("res://scripts/transitions/grains.gdshader")
	grains = MultiMeshInstance2D.new()
	grains.multimesh = _marks(int(ceil(area.x / cell)) * int(ceil(area.y / cell)))
	grains.material = gm
	add_child(grains)
	put("cell", cell)
	if not long_trip:
		out_len = 0.72
		short_lag = 0.13
		put("speed", 3900.0)
		put("LAND", 0.28)
	put("centre", area * 0.5)
	put("origin_out", area * 0.5 if long_trip else touch)


func _place(half: Vector2, words_half: Vector2) -> void:
	super(half, words_half)
	put("centre", Vector2(area.x * 0.5, (area.y - 1280.0) * 0.5 + 400.0))      # the figure stands round the photograph


## Steps on the figures: whole part = which one, 0..0.42 of the step at rest, then the hop to the next.
func _figure_at(ti: float, to: float) -> float:
	var t := ti - maxf(0.0, to)      # it stops once the panel starts to build
	if fact != "":
		t = minf(t, card_from + 0.30)      # and stays on the second figure while there is something to read
	return maxf(0.0, t - 0.45) / STEP


func resting() -> bool:
	return super() if fact != "" else not long_trip or fposmod(_h, 1.0) < 0.22


func _pose(ti: float, to: float, load_k: float) -> void:
	var h := _figure_at(ti, to)
	_h = h
	var i := int(h)
	var a: Array = FIGURES[i % FIGURES.size()]
	var b: Array = FIGURES[(i + 1) % FIGURES.size()]
	var m := clampf((h - i - 0.42) / 0.58, 0.0, 1.0)
	put("fold_a", a[0])
	put("wave_a", a[1])
	put("turn_a", a[2])
	put("fold_b", b[0])
	put("wave_b", b[1])
	put("turn_b", b[2])
	put("morph", m)
	var lobes: Array = own.get("lobes", NIGHT_LOBES if night else [])
	var la: Array = [a[3], a[4]] if lobes.is_empty() else lobes[i % 6]
	var lb: Array = [b[3], b[4]] if lobes.is_empty() else lobes[(i + 1) % 6]
	put("lobe_dot", (la[0] as Color).lerp(lb[0], m))
	put("lobe_line", (la[1] as Color).lerp(lb[1], m))
	put("load_k", load_k)
	put("figure", 1.0 if long_trip else 0.0)
