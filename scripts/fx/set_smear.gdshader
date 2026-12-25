// The mark the mallet leaves in the air: dry brush strokes along the arc of the head.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D streak : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tone : source_color = vec3(1.0, 0.88, 0.70);
instance uniform float head : instance_index(0) = 1.0;
instance uniform float tail : instance_index(1) = 0.0;

void fragment() {
	float m = texture(streak, vec2(UV.x * 0.9 + 0.05, UV.y * 0.6)).r;
	float k = clamp((UV.y - tail) / max(0.001, head - tail), 0.0, 1.0) * step(UV.y, head);
	float a = smoothstep(0.55 - 0.45 * k, 0.75, m + 0.25) * k * k * smoothstep(0.0, 0.18, UV.x) * (1.0 - smoothstep(0.82, 1.0, UV.x)) * 0.80;
	ALBEDO = tone * a;
	ALPHA = a * 0.85;
}
