shader_type spatial;
// One drop of living ink (scripts/fx/shop_blocks.gd): a wet tear stretched along its fall, lit like the ink in the carving.
render_mode unshaded, cull_disabled, shadows_disabled;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;                       // the belly is at the bottom of the quad, the tail at the top
	float k = clamp((1.0 - p.y) * 0.5, 0.0, 1.0);
	float half_w = 0.86 * sqrt(max(0.0, 1.0 - pow(1.0 - min(1.0, (1.0 - k) * 2.6), 2.0))) * pow(1.0 - k, 0.75) * 1.25;
	float x = p.x / max(half_w, 0.001);
	float edge = 1.0 - smoothstep(0.86, 1.0, abs(x));
	ALPHA = edge * COLOR.a * step(0.02, half_w);
	vec3 n = vec3(x, (k - 0.28) * 1.6, 0.0);
	float shine = smoothstep(0.34, 0.10, length(vec2(x + 0.34, (k - 0.34) * 3.4)));
	ALBEDO = mix(COLOR.rgb * (0.75 + 0.45 * smoothstep(-0.2, 0.9, -n.x + n.y * 0.4)), vec3(0.78, 0.84, 1.0), shine * 0.75);
}
