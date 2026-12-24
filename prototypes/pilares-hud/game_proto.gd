extends "res://scripts/game_3d.gd"
## Isolated prototype: the real game and its real HUD on a pillar pair from this folder. Production files stay untouched.
## `--pil=NAME` picks nilometro, naos or canopos; without it the game keeps its own pillar.

const DIR := "res://prototypes/pilares-hud/"
const KINDS := ["nilometro", "naos", "canopos"]
const Carving := preload("res://prototypes/pilares-hud/carving_proto.gd")

var pil := ""
var pil_mat: ShaderMaterial
var pil_ready := Vector4.ZERO
var pil_level := -7.6
var pil_t := 0.0


func _init(p_god_id: String = "ra", is_daily: bool = false, resume: Dictionary = {}, stage_id: String = "") -> void:
	super(p_god_id, is_daily, resume, stage_id)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pil="):
			pil = a.trim_prefix("--pil=")


func _ready() -> void:
	super()
	if pil == "":
		return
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
	if pil == "":
		super()
		return
	if pillar_root != null:
		return
	for r in well_rocks:
		(r as MeshInstance3D).visible = false
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(DIR + "assets/%s.glb" % pil), st)
	pillar_root = doc.generate_scene(st)
	world.add_child(pillar_root)
	pil_mat = ShaderMaterial.new()
	pil_mat.shader = load(DIR + "pillar.gdshader")
	for n in ["albedo", "normal", "fx"]:
		pil_mat.set_shader_parameter(n + "_tex", _tex(n))
	pil_mat.set_shader_parameter("kind", KINDS.find(pil))
	for mi in pillar_root.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = pil_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _extend_rocks() -> void:
	super()
	if pil != "":
		for r in well_rocks:
			(r as MeshInstance3D).visible = false


func _process(dt: float) -> void:
	super(dt)
	if pil_mat == null:
		return
	var rd := dt / maxf(0.05, Engine.time_scale)
	if not Settings.reduce_motion():
		pil_t += rd
	var ch := Vector4.ZERO
	for i in 4:
		var sid: String = spells.order[i]
		ch[i] = spells.get_charge(sid) / 100.0 if not seal_blocking() and spells.get_cooldown(sid) <= 0.0 else 0.0
		var want := 1.0 if spells.is_ready(sid) and not seal_blocking() else 0.0
		pil_ready[i] = lerpf(pil_ready[i], want, clampf(rd * 5.0, 0.0, 1.0))
	pil_level = (210.0 - (220.0 + RP_BOT - rp_handle)) / PX
	pil_mat.set_shader_parameter("charge", ch)
	pil_mat.set_shader_parameter("ready", pil_ready)
	pil_mat.set_shader_parameter("level", pil_level)
	pil_mat.set_shader_parameter("push", rp_pulse)
	pil_mat.set_shader_parameter("dusk", smoothstep(0.15, 1.0, hour))
	pil_mat.set_shader_parameter("t", pil_t)
