// What is drawn on the crocodile of High Tide, over what it carries: scales, rim, shine, the collar of foam where it crosses the water line.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_tide.gdshaderinc"

varying vec2 bp;

void vertex() {
	VERTEX.z *= FLAT;
	bp = seen((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void lay(inout vec3 c, inout float a, vec3 k, float m) {
	c = mix(c, k, m);
	a = max(a, m);
}

void fragment() {
	if (in_well(bp.x) < 0.5) { discard; }
	float t = f / 60.0;
	vec3 n = normalize(NORMAL);
	float u = UV.x;
	float v = UV.y;
	float d = line_y(bp.x) - bp.y;
	vec3 deep = L(0.075, 0.302, 0.349);
	vec3 foam = L(0.953, 0.918, 0.835);
	float torso = ss(2.5, 3.1, u);
	float scale = ss(0.085, 0.045, net(vec2(u, v * 6.2) * 3.4, 0.0)) * step(0.0, u);
	float belly = ss(-0.35, -0.42, n.y) * torso;
	float band = ss(0.44, 0.47, abs(fract(u * 2.6) - 0.5)) * belly;
	float h = n.x * 0.30 + n.y * 0.76 + n.z * 0.57;
	float nn = wn(vec2(u * 1.5, v * 9.0));
	vec3 c = deep;
	float a = scale * (1.0 - belly) * 0.42 * (torso * 0.5 + 0.5);
	lay(c, a, L(0.231, 0.153, 0.114), band * 0.40);
	lay(c, a, foam, ss(0.46, 0.42, n.z) * ss(-0.1, 0.1, n.y) * 0.80);
	lay(c, a, L(0.502, 0.804, 0.761), ss(0.40, 0.36, n.z) * ss(-0.25, -0.45, n.y) * 0.75);
	lay(c, a, vec3(1.0), ss(0.968, 0.976, h) * ss(0.48, 0.51, nn) * 0.95);
	lay(c, a, vec3(1.0), ss(0.90, 0.91, h) * ss(0.935, 0.925, h) * ss(0.55, 0.58, nn) * 0.55);
	float br = wn(vec2((bp.x - t * 5.0) * 2.2, t));
	float th = max(br - 0.40, 0.0) * 0.22 * ss(1.6, 3.0, u);
	lay(c, a, foam, lace(bp, d, 0.20, 6.0) * ss(2.4, 3.2, u) * ss(0.42, 0.50, br) * 0.65);
	lay(c, a, foam, ss(0.006, -0.006, abs(d) - th) * step(0.004, th));
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0);
}
