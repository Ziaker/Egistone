// Calligraphic ink ribbon (Thoth's reed, line cut option C): alpha-blended black ink with bristle gaps along its
// edges, a bright gold-leaf rim on the outer edge, eaten away by the erosion texture as it dissipates.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D streak : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D erosion_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 ink : source_color = vec3(0.04, 0.025, 0.02);
uniform vec3 rim : source_color = vec3(1.0, 0.72, 0.28);
uniform vec2 uv_scale = vec2(2.0, 4.0);
instance uniform float alpha : instance_index(0) = 1.0;
instance uniform float erode : instance_index(1) = 0.0;
instance uniform float clip_a : instance_index(2) = -1.0;
instance uniform float clip_b : instance_index(3) = 2.0;

void fragment() {
	float across = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float s = texture(streak, UV * uv_scale).r;
	float body = smoothstep(0.04, 0.34, across + (s - 0.5) * 0.5);
	float edge = smoothstep(0.0, 0.08, across) * (1.0 - smoothstep(0.1, 0.3, across));
	float e = texture(erosion_tex, UV * vec2(1.0, 3.0)).r;
	float keep = smoothstep(erode, erode + 0.18, e * 0.9 + 0.05);
	float win = smoothstep(clip_a, clip_a + 0.02, UV.y) * smoothstep(clip_b, clip_b - 0.012, UV.y);
	vec3 col = mix(ink, rim * 2.2, edge);
	ALBEDO = col;
	ALPHA = clamp(body, 0.0, 1.0) * keep * win * alpha;
}
