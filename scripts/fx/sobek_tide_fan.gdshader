// The sheet of water that the tail throws up (High Tide).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_tide.gdshaderinc"

uniform float tall = 0.0;

varying vec2 bp;

void vertex() { bp = seen((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz); }

void fragment() {
	float t = f / 60.0;
	float a = UV.x;
	float r = UV.y;
	float n = wn(vec2(a * 7.0, 0.3)) - 0.5;
	float n2 = wn(vec2(a * 9.0, r * 2.0 + t * 1.5)) - 0.5;
	float w1 = fract((a + n * 0.16 + r * 0.02) * 6.0);
	float tongue = pow(max(cos((w1 - 0.5) * TAU) * 0.5 + 0.5, 0.001), 1.15);
	float d = tall * sqrt(max(sin(a * PI), 0.01)) * (0.40 + tongue * (0.42 + n)) - r;
	float m = ss(0.0, 0.008, d) * ss(0.10, 0.02, line_y(bp.x) - bp.y) * in_well(bp.x);
	if (m < 0.01) { discard; }
	vec3 c = crystal(SCREEN_UV, bp, vec2((w1 - 0.5) * 1.8, n2 * 2.0), 0.5, 0.05, 0.30, 0.40, 1.4);
	c = mix(c, L(0.502, 0.804, 0.761), ss(0.50, 0.54, w1) * 0.34 * ss(0.10, 0.25, r));
	c = mix(c, vec3(1.0), ss(0.035, 0.02, abs(w1 - 0.36)) * ss(0.06, 0.10, d) * ss(0.25, 0.32, r) * 0.8);
	c = mix(c, L(0.953, 0.918, 0.835), ss(0.075, 0.05, d));
	c = mix(c, L(0.231, 0.153, 0.114), ss(0.020, 0.012, d));
	ALBEDO = c;
	ALPHA = m;
}
