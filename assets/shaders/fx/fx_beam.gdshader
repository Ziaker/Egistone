// Light beam on an open cylinder (Items 5/14/15/16). Layered like a stylised energy beam: a white-hot core, a
// coloured body with scrolling noise (optionally twisted into a spiral), soft caps. Additive, so it blooms.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.78, 0.4);
uniform float intensity = 3.0;
uniform float alpha = 1.0;
uniform float core = 0.6;
uniform float scroll = 2.0;
uniform float twist = 0.0;      // > 0: the noise winds round the beam (spiral)
uniform float grow = 1.0;       // visible fraction of the length
uniform float from_bottom = 0.0; // 1: grows from the far end (UV.y = 1) instead of the start
uniform float soft_end = 0.06;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	float f = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float yy = mix(UV.y, 1.0 - UV.y, from_bottom);
	if (yy > grow) { discard; }
	float ends = smoothstep(0.0, soft_end, yy) * smoothstep(0.0, soft_end, grow - yy + 0.001);
	vec2 q = vec2(fract(UV.x + UV.y * twist) * 7.0, UV.y * 9.0 - TIME * scroll);
	float n = vnoise(q) * 0.6 + vnoise(q * 2.3 + 4.0) * 0.4;
	// body: coloured, streaked by the noise, falling off to transparent edges; core: a thin white-hot thread
	float body = pow(f, 2.6) * (0.35 + 0.9 * n);
	float streak = smoothstep(0.62, 0.9, n) * pow(f, 1.2) * 0.5;
	float hot = pow(f, 16.0) * core;
	vec3 c = color * (body + streak) * 0.55 + vec3(1.0, 0.96, 0.86) * hot * 1.6;
	ALBEDO = c * intensity * 0.45 * alpha * ends;
}
