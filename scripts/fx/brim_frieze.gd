extends MeshInstance3D
## The painted frieze that always shows where the top of the tower is. Its lower edge is the limit: the upper edge of the first row, where a stone
## stops the climb and the reflex time starts to run. It hangs behind the stones and in front of the map, reaches both walls and stays still until
## a stone touches it; then it breaks (brim_break.gd). Painted by tools/art/brim_frieze.py.

const TALL := 38.0                             # pixels it takes above the brim; the dark of the serpent leaves them free (apep_alarm.gd)
const Z := -0.12
const PIC := Rect2(-1.0, 0.0, 8.0, 0.5)        # what the picture covers, in cells, from the lower left
const INK := Color("2a1512")
# the cut of the bar, from the limit up: how far it stands out, and the height. The band is in relief, the bundles are painted on the wall
const PROFILE: Array[Vector2] = [Vector2(-0.05, 0.0), Vector2(0.15, 0.0), Vector2(0.17, 0.012), Vector2(0.17, 0.028), Vector2(0.15, 0.038), Vector2(0.11, 0.044),
	Vector2(0.11, 0.134), Vector2(0.14, 0.140), Vector2(0.14, 0.152), Vector2(0.05, 0.158), Vector2(0.05, 0.452), Vector2(0.09, 0.458), Vector2(0.09, 0.476), Vector2(-0.05, 0.480)]

var broken: MeshInstance3D                     # its pieces, while the reflex time runs
var bump := 0.0:                               # how far a hit has thrown it up, in cells
	set(v):
		bump = v
		position.y = _rest + v
var _rest := 0.0


func setup(game) -> void:
	mesh = _bar([[0.0, 1.0]])
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/art/well/brim_frieze.png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.92
	m.metallic_specular = 0.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ink := StandardMaterial3D.new()        # the ink line around it, as on the stones
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = INK
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = 0.016
	m.next_pass = ink
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var k: float = (game.CAM_D + game.Z_MAP - Z) / game.CAM_D      # it stands farther than the stones: the same place and size on the screen
	scale = Vector3(k, k, k)
	position = Vector3(3.0 - 3.0 * k, game.EYE_Y * (1.0 - k), Z)
	_rest = position.y
	broken = load("res://scripts/fx/brim_break.gd").new()
	add_child(broken)
	broken.setup(game)


## The bar between shares `a` and `b` of its length, for each pair; x0 = where the middle of the mesh stands in the bar.
func _bar(spans: Array, x0 := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in spans:
		for i in PROFILE.size() - 1:
			var a := PROFILE[i]
			var b := PROFILE[i + 1]
			st.set_normal(Vector3(0.0, a.x - b.x, b.y - a.y).normalized())
			for v: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 0)]:
				var p := a.lerp(b, v.y)
				var u := lerpf(s[0], s[1], v.x)
				st.set_uv(Vector2(u, 1.0 - p.y / PIC.size.y))
				st.add_vertex(Vector3(PIC.position.x + PIC.size.x * u - x0, p.y, p.x))
	return st.commit()


## Sobek opens the bar over these columns (sobek_trade_fx.gd); [] closes it.
func open(cols: Array) -> void:
	var spans: Array = []
	var from := 0.0
	var sorted := cols.duplicate()
	sorted.sort()
	for c in sorted:
		spans.append([from, (c - PIC.position.x) / PIC.size.x])
		from = (c + 1.0 - PIC.position.x) / PIC.size.x
	spans.append([from, 1.0])
	mesh = _bar(spans)


## The piece of the bar over a column, by itself, around the middle of the column.
func slab(c: int) -> ArrayMesh:
	return _bar([[(c - PIC.position.x) / PIC.size.x, (c + 1.0 - PIC.position.x) / PIC.size.x]], c + 0.5)
