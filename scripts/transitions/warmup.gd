extends RefCounted
## What a run draws for the first time in the middle of play, made ready under the picture of the loading (creator, 2026-12-22:
## the loading may pass 8 s "para não travar nada in-game").
##   Text: every shader is asked for first, all of them at work in the engine's own threads while the picture goes on moving.
##   2D: the engine makes a pipeline only when a shader is really drawn inside the window, one per kind of shape. Each shader is
##       drawn once, two pixels wide, under the picture, one per step; asking a file draws nothing, so three asks share a step.
##   3D: a pipeline belongs to a shader and the vertex layout of its mesh. One tiny copy of each pair stands in front of the run's
##       camera, under the picture, with the run's own lights and antialiasing.
## Everything made here is held until the game closes: a shader that nobody holds is thrown away with its pipelines.

const Kit := preload("res://scripts/fx/vfx_kit.gd")
const FOLDERS := ["res://scripts/fx", "res://assets/shaders/fx"]
const NOT_IN_PLAY := ["title_", "duat_leaf", "duat_mouth", "codex_", "base_"]      # the menu, the Codex, and the ground of the well: the run builds the one it uses
const LOOSE := ["res://prototypes/egistone/impact.gdshader", "res://assets/shaders/ui/stone_sheen.gdshader", "res://assets/shaders/ui/elastic_button.gdshader",
	"res://assets/shaders/ui/feira_focus.gdshader", "res://assets/shaders/ui/halftone_dissolve.gdshader"]
const SHAPES := {      # the others are drawn on rectangles only
	"pause_page": ["rect", "polygon", "polygon colours", "polygon both", "line", "line soft"],      # texts, signs, stars and frames of Powers and Settings
	"stone_sheen": ["slab"], "burn_banner": ["rect", "polygon", "line soft"], "ra_falcon": ["polygon texture"],
	"apep_body": ["polygon both"], "apep_head": ["rect", "polygon", "polygon colours", "line soft"], "blue_comet": ["sparks"], "sun_comet": ["sparks"],
}
const IN_GROUP := ["apep_body", "apep_head", "apep_dark"]      # also drawn inside a CanvasGroup
const RIBBONS := ["vfx_master", "vfx_ink", "fx_ribbon", "mummy_cloth"]      # drawn on ribbons as well as on squares
const SHAPE := ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
const BURSTS := [["spark", SHAPE], ["dust", SHAPE], ["glow", SHAPE], ["glow", ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE],
	["glow", ParticleProcessMaterial.EMISSION_SHAPE_BOX]]
const SETTLE := 3                 # frames everything stays in place after the last one, so that all of it has been drawn

static var _held: Array = []

var _corner: Control              # 2D, the first child of the layer of the loading: the picture covers it
var _yard: Node3D                 # 3D, in the world of the run
var _kit


func _init(layer: Control) -> void:
	_corner = Control.new()
	_corner.position = Vector2(4, 4)
	_corner.modulate.a = 0.02
	_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_corner)
	layer.move_child(_corner, 0)


static func files() -> Array:
	var out: Array = LOOSE.duplicate()
	for d in FOLDERS:
		# ResourceLoader, not DirAccess: in an exported game a folder of res:// may only hold the converted files.
		for fn in ResourceLoader.list_directory(d):
			if fn.ends_with(".gdshader") and not NOT_IN_PLAY.any(func(p: String) -> bool: return fn.begins_with(p)):
				out.append(d.path_join(fn))
	return out


## One step per frame, three files asked in the same one: the shapes of the engine's own 2D shader, then every shader that can be drawn without a run.
func steps_2d() -> Array:
	var out: Array = []
	var paths: Array = files()
	for i in range(0, paths.size(), 3):
		out.append(_ask.bind(paths.slice(i, i + 3)))
	for shape in PLAIN:
		out.append(_swatch.bind(null, shape))
	out.append(_swatch.bind(null, "line soft", true))
	for blend in [CanvasItemMaterial.BLEND_MODE_ADD, CanvasItemMaterial.BLEND_MODE_MUL]:
		var m := CanvasItemMaterial.new()
		m.blend_mode = blend
		_held.append(m)
		out.append(_swatch.bind(m, "rect"))
	for f in paths:
		var sh := load(f) as Shader
		if sh != null and sh.get_mode() == Shader.MODE_CANVAS_ITEM:
			var id: String = f.get_file().get_basename()
			out.append(_shader_2d.bind(sh, id))
			if id in IN_GROUP:
				out.append(_shader_2d.bind(sh, id, true))
	return out


## The stones, their fragments and the effects, each with the mesh it is drawn on. `run` is whole and asleep under the picture.
func steps_3d(run) -> Array:
	_yard = Node3D.new()
	_yard.position = Vector3(3.0, -6.0, 1.4)      # the middle of the board, in front of the stones
	_yard.scale = Vector3.ONE * 0.01
	run.world.add_child(_yard)
	_kit = Kit.new()
	_yard.add_child(_kit)
	_kit.process_mode = Node.PROCESS_MODE_ALWAYS      # the run sleeps
	var seen := {}
	var out: Array = []
	for k in run.meshes:
		_pair(out, seen, run.meshes[k], [], run.mats.get(k))
		_pair(out, seen, run.meshes[k], [], run.ghost_mats.get(k))
	for kind in run.chunk_src:
		for part in run.chunk_src[kind]:
			var on: Array = []
			for i in part[0].get_surface_count():
				on.append(run.raw_ghosts.get(kind) if i == part[2] else run.ghost_mats.get(kind))
			_pair(out, seen, part[0], on, null)
			_pair(out, seen, part[0], [], run._light_chunk_mat())
	_pair(out, seen, run.brim_frieze.broken.mesh, [], run.brim_frieze.broken.material_override)
	if run.set_kit != null:
		for p in run.set_kit[0].pairs():
			_pair(out, seen, p[0], p[1] if p[1] is Array else [], p[1] if p[1] is Material else null)
	if run.sobek_fx != null:
		for p in run.sobek_fx.pairs():
			_pair(out, seen, p[0], p[1] if p[1] is Array else [], p[1] if p[1] is Material else null)
	for f in files():
		var sh := load(f) as Shader
		if sh != null and sh.get_mode() == Shader.MODE_SPATIAL:
			out.append(_shader_3d.bind(sh, f.get_file().get_basename()))
	for b in BURSTS:
		out.append(_burst.bind(b[0], b[1]))
	for i in SETTLE:
		out.append(func() -> void: pass)
	return out


func clear() -> void:
	for n in [_corner, _yard]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_corner = null
	_yard = null
	_kit = null


## Reading the shader and asking for its id is what sets the engine to work on it; asking draws nothing, so three files fit in the one step.
func _ask(paths: Array) -> void:
	for path in paths:
		var sh := load(path) as Shader
		if sh != null:
			sh.get_rid()
			_held.append(sh)


# ---------------- 2D ----------------

const PLAIN := ["rect", "slab", "polygon", "polygon colours", "polygon texture", "polygon both", "line", "line soft", "sparks", "spark"]


func _shader_2d(sh: Shader, id: String, grouped: bool = false) -> void:
	var m := ShaderMaterial.new()
	m.shader = sh
	for shape in SHAPES.get(id, ["rect"]):
		_swatch(m, shape, grouped)


func _swatch(m: Material, shape: String, grouped: bool = false) -> void:
	if _corner == null:
		return
	while _corner.get_child_count() > 6:      # already drawn; some of them copy the screen, so they do not pile up
		var old := _corner.get_child(0)
		_corner.remove_child(old)
		old.queue_free()
	var c := Control.new()
	c.material = m
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(_draw_shape.bind(c, shape))
	if grouped:
		var g := CanvasGroup.new()
		_corner.add_child(g)
		g.add_child(c)
	else:
		_corner.add_child(c)


## The ways the game paints in 2D; the engine keeps one pipeline for each.
static func _draw_shape(c: Control, shape: String) -> void:
	var p := PackedVector2Array([Vector2.ZERO, Vector2(2, 0), Vector2(0, 2)])
	var many := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	var one := PackedColorArray([Color.WHITE])
	match shape:
		"rect":
			c.draw_rect(Rect2(0, 0, 2, 2), Color.WHITE)
		"slab":
			var slab := StyleBoxTexture.new()
			slab.texture = Kit.T_SPARK
			slab.set_texture_margin_all(4.0)
			c.draw_style_box(slab, Rect2(0, 0, 10, 10))
		"polygon":
			c.draw_colored_polygon(p, Color.WHITE)
		"polygon colours":
			c.draw_polygon(p, many)
		"polygon texture":
			c.draw_polygon(p, one, p)
		"polygon both":
			c.draw_polygon(p, many, p)
		"line":
			c.draw_line(Vector2.ZERO, Vector2(2, 2), Color.WHITE)
			c.draw_polyline(p, Color.WHITE, 2.0)
		"line soft":
			c.draw_line(Vector2.ZERO, Vector2(2, 2), Color.WHITE, 2.0, true)
			c.draw_polyline(p, Color.WHITE, 2.0, true)
		"sparks":
			c.draw_primitive(p, many, p)
		"spark":
			c.draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]), one, PackedVector2Array())


# ---------------- 3D ----------------

## `on` = a material for each surface, or `over` for the whole mesh. The same shaders on the same vertex layout are asked for once.
func _pair(out: Array, seen: Dictionary, mesh: Mesh, on: Array, over: Material) -> void:
	if mesh == null or (over == null and on.is_empty()):
		return
	var key := ""
	for i in mesh.get_surface_count():
		var m: Material = over if over != null else on[i]
		var layout: int = mesh.surface_get_format(i) if mesh is ArrayMesh else 0
		while m != null:
			key += "%s %d %s|" % [mesh.get_class() if layout == 0 else "", layout, m.shader.get_rid() if m is ShaderMaterial else m.get_class()]
			m = m.next_pass
	if seen.has(key):
		return
	seen[key] = true
	out.append(_stand.bind(mesh, on, over))


func _stand(mesh: Mesh, on: Array, over: Material) -> void:
	if _yard == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = over
	for i in on.size():
		mi.set_surface_override_material(i, on[i])
	_yard.add_child(mi)


func _shader_3d(sh: Shader, id: String) -> void:
	if _kit == null:
		return
	var m := ShaderMaterial.new()
	m.shader = sh
	_kit.quad(Vector2.ONE, m, Vector3.ZERO)
	if id in RIBBONS:
		_kit.ribbon(PackedVector3Array([Vector3.ZERO, Vector3.UP]), func(_u: float) -> float: return 0.5, m)


func _burst(kind: String, shape: int) -> void:
	if _kit == null:
		return
	var p: GPUParticles3D = _kit.burst(_yard.global_position, 4, {"kind": kind, "shape": shape, "size": 0.01, "quad": Vector2(0.01, 0.01)})
	_held.append_array([p.process_material, p.draw_pass_1])
