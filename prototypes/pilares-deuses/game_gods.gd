extends "res://scripts/game_3d.gd"
## Isolated prototype: the real game and its real HUD on a god pair from this folder. Production files stay untouched.
## `--pil=anubis|ra` picks the pair. The production _process feeds the shader (charge, ready, level, push, dusk, t).

const DIR := "res://prototypes/pilares-deuses/"
const Carving := preload("res://prototypes/pilares-deuses/carving_gods.gd")

var pil := "anubis"


func _init(p_god_id: String = "ra", is_daily: bool = false, resume: Dictionary = {}, stage_id: String = "") -> void:
	super(p_god_id, is_daily, resume, stage_id)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pil="):
			pil = a.trim_prefix("--pil=")


func _ready() -> void:
	super()
	var c := Carving.new()                      # the achievement written in this pillar's own way, in the same layer
	hud.add_child(c)
	hud.move_child(c, wall_carving.get_index())
	wall_carving.queue_free()
	wall_carving = c
	c.setup(self)
	c.proto = pil


func _tex(n: String) -> ImageTexture:
	var im := Image.load_from_file(ProjectSettings.globalize_path(DIR + "assets/%s_%s.png" % [pil, n]))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _build_pillars() -> void:
	for r in well_rocks:
		(r as MeshInstance3D).visible = false
	if pillar_root != null:
		return
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(DIR + "assets/%s.glb" % pil), st)
	pillar_root = doc.generate_scene(st)
	world.add_child(pillar_root)
	pillar_hud_mat = ShaderMaterial.new()
	pillar_hud_mat.shader = load(DIR + "pillar_%s.gdshader" % pil)
	for n in ["albedo", "normal", "fx"]:
		pillar_hud_mat.set_shader_parameter(n + "_tex", _tex(n))
	pillar_mats.append(pillar_hud_mat)
	for mi in pillar_root.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = pillar_hud_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_apply_daylight(true)


func _extend_rocks() -> void:
	super()
	for r in well_rocks:
		(r as MeshInstance3D).visible = false
