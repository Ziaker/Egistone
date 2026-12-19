// Stroke ribbon for the line-cut spell (Item 5): UV.x along the stroke, UV.y across. Vertex colour carries tint and
// strength (alpha). Soft edge across, white core.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float intensity = 3.0;
uniform float core = 0.8;

void fragment() {
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	float body = smoothstep(0.0, 0.55, across);
	float hot = pow(across, 6.0) * core;
	ALBEDO = (COLOR.rgb * body + vec3(1.0, 0.96, 0.88) * hot) * COLOR.a * intensity;
}
