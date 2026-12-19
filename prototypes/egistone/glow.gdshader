shader_type spatial;
// Additive light sprite for sparks and the soul-lights flying to the sun. Billboarded, tinted by the
// MultiMesh instance colour (alpha = intensity).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float core = exp(-r * r * 10.0);
	float halo = exp(-r * 3.2) * 0.55;
	vec3 c = COLOR.rgb;
	ALBEDO = (c * halo + mix(c, vec3(1.0), 0.65) * core) * COLOR.a * (1.0 - smoothstep(0.8, 1.0, r));
}
