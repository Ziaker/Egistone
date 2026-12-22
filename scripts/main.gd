extends Node
## Screen switching (menu <-> run) with a fade transition.

const MenuScript = preload("res://scripts/menu.gd")
const GameScript = preload("res://scripts/game_3d.gd")
const GuardScript = preload("res://scripts/ui/text_guard.gd")
const TransitionHostScript = preload("res://scripts/transitions/transition_host.gd")
const FADE_OUT := 0.15
const FADE_IN := 0.25
const WIPE_OUT := 0.24
const WIPE_IN := 0.30
## Menu <-> run: a 45° halftone sweep in Nile night blue (#112938). progress 1 = fully covered; dir flips the sweep
## so the reveal leaves from the far side. Dots grow from nothing (fwidth AA, no hash noise on the Mobile renderer).
const WIPE_SHADER := """shader_type canvas_item;
uniform vec4 ink : source_color = vec4(0.067, 0.161, 0.22, 1.0);
uniform vec2 box = vec2(720.0, 1280.0);
uniform float progress = 1.0;
uniform float dir = 1.0;
uniform float cell = 11.0;
void fragment() {
	vec2 px = UV * box;
	float diag = (UV.x * 0.65 + UV.y * 0.35);
	if (dir < 0.0) {
		diag = 1.0 - diag;
	}
	float band = smoothstep(progress * 1.45 - 0.45, progress * 1.45, diag);
	float tone = 1.0 - band;
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / cell;
	float d = length(fract(q) - 0.5);
	float r = 0.82 * sqrt(clamp(tone, 0.0, 1.0));
	float aa = fwidth(d) * 1.2;
	float dot_a = 1.0 - smoothstep(r - aa, r + aa, d);
	COLOR = vec4(ink.rgb, ink.a * dot_a * step(0.002, tone));
}"""

var current: Node
var fade: ColorRect
var wipe_mat: ShaderMaterial
var transition_host: CanvasLayer


func _ready() -> void:
	GuardScript.install(get_tree())
	transition_host = TransitionHostScript.new()
	add_child(transition_host)
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color(0.03, 0.02, 0.01, 1.0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = WIPE_SHADER
	wipe_mat = ShaderMaterial.new()
	wipe_mat.shader = sh
	wipe_mat.set_shader_parameter("progress", 1.0)
	if "--boss" in OS.get_cmdline_user_args():
		# prototype (GDD §8.4): opens Ra's Trial as the boss fight
		Journey.boss_trials = true
		start_stage("ra_trial", "ra")
		return
	transition_host.begin_app_open(func(): show_menu())


func _swap(n: Node) -> void:
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	if current != null and transition_host != null:
		transition_host.play_transition_sound()
	var reduce := get_node_or_null("/root/Settings") != null and Settings.reduce_motion()
	if reduce:
		# reduced motion: the plain dark fade (tweens ignore the run's slow motion)
		fade.material = null
		if fade.color.a < 1.0:
			var out := create_tween().set_ignore_time_scale(true)
			out.tween_property(fade, "color:a", 1.0, FADE_OUT)
			await out.finished
		if current != null:
			current.queue_free()
		current = n
		add_child(n)
		var tin := create_tween().set_ignore_time_scale(true)
		tin.tween_property(fade, "color:a", 0.0, FADE_IN)
		await tin.finished
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	# halftone sweep: the dots cover the screen corner to corner, the scene swaps under them, then they recede.
	# The very first screen starts already covered (the app opens on the night blue) and only recedes.
	fade.material = wipe_mat
	fade.color = Color(1, 1, 1, 1)
	wipe_mat.set_shader_parameter("box", get_viewport().get_visible_rect().size)
	if current != null:
		wipe_mat.set_shader_parameter("dir", 1.0)
		var cover := create_tween().set_ignore_time_scale(true)
		cover.tween_method(func(v: float): wipe_mat.set_shader_parameter("progress", v), 0.0, 1.0, WIPE_OUT) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await cover.finished
		current.queue_free()
	else:
		wipe_mat.set_shader_parameter("progress", 1.0)
	current = n
	add_child(n)
	wipe_mat.set_shader_parameter("dir", -1.0)
	var reveal := create_tween().set_ignore_time_scale(true)
	reveal.tween_method(func(v: float): wipe_mat.set_shader_parameter("progress", v), 1.0, 0.0, WIPE_IN) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await reveal.finished
	fade.color = Color(0.03, 0.02, 0.01, 0.0)
	fade.material = null
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_menu() -> void:
	var m = MenuScript.new()
	m.play_pressed.connect(start_game)
	m.continue_pressed.connect(continue_game)
	m.stage_pressed.connect(start_stage)
	_swap(m)


func _attach(g) -> void:
	g.back_to_menu.connect(show_menu)
	g.play_again.connect(start_game)
	g.play_stage.connect(start_stage)
	_swap(g)


func start_game(god_id: String, is_daily: bool = false) -> void:
	Save.close_suspended(false)
	_attach(GameScript.new(god_id, is_daily))


func start_stage(stage_id: String, god_id: String) -> void:
	Save.close_suspended(true)
	_attach(GameScript.new(god_id, false, {}, stage_id))


func continue_game(data: Dictionary) -> void:
	_attach(GameScript.new(data.get("god", "ra"), bool(data.get("daily", false)), data, String(data.get("stage", ""))))
