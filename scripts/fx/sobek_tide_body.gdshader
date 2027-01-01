// The crocodile of water (High Tide): the stones bend in its volume.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_tide.gdshaderinc"

varying vec2 bp;

void vertex() {
	VERTEX.z *= FLAT;
	bp = seen((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	if (in_well(bp.x) < 0.5) { discard; }
	vec3 n = normalize(NORMAL);
	float u = UV.x;
	float pl = step(u, -1.5);
	float e = 1.0 - abs(n.z);
	vec3 teal = L(0.114, 0.455, 0.475);
	vec3 deep = L(0.075, 0.302, 0.349);
	vec3 aqua = L(0.502, 0.804, 0.761);
	vec3 c = crystal(SCREEN_UV, bp, n.xy, 1.0, 0.050, 0.50, 0.62, 7.0);
	c = mix(c, teal, 0.20);
	c = mix(c, aqua, ss(0.40, 0.46, n.y) * 0.34);
	c = mix(c, deep, ss(-0.18, -0.24, n.y) * 0.30);
	c = mix(c, deep, ss(-0.62, -0.68, n.y) * 0.34);
	c = mix(c, deep, ss(0.50, 0.58, e) * (1.0 - ss(0.2, 0.3, n.y)) * 0.35);
	c = mix(c, L(0.176, 0.596, 0.584), pl * 0.42);
	c = mix(c, deep, pl * ss(-0.1, -0.2, n.x) * 0.45);
	c = mix(c, L(0.835, 0.949, 0.894), pl * ss(0.35, 0.42, n.x) * 0.55);
	ALBEDO = c;
	ALPHA = 1.0;
}
