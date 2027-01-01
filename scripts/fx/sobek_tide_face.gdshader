// Teeth, eye and nostril of the crocodile of High Tide. The eye opens, half closes before the bite and stays heavy.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_tide.gdshaderinc"

uniform int part = 0;               // 0 teeth, 1 eye, 2 nostril
uniform float lid = 1.0;

varying vec2 bp;

void vertex() {
	VERTEX.z = VERTEX.z * FLAT + 0.03;
	bp = seen((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	if (in_well(bp.x) < 0.5) { discard; }
	vec3 ink = L(0.231, 0.153, 0.114);
	vec3 n = normalize(NORMAL);
	if (part == 0) {
		ALBEDO = mix(mix(L(0.984, 0.953, 0.875), L(0.847, 0.765, 0.604), ss(-0.2, -0.3, n.x)), ink, ss(0.30, 0.22, abs(n.z)));
		ALPHA = 1.0;
	} else if (part == 2) {
		ALBEDO = L(0.165, 0.141, 0.125);
		ALPHA = 1.0;
	} else {
		float x = (UV.x - 0.5) * 2.0;
		float y = (UV.y - 0.5) * 2.0;
		float ex = x + y * 0.18;
		float up = 0.74 - ex * ex * 0.86;
		float ed = min(up - y, y + 0.52 - ex * ex * 0.72);
		float lidy = up - lid * 1.15 - 0.12 + ex * 0.16;
		float r = length(vec2(x - 0.10, y - 0.06));
		vec3 c = mix(L(0.941, 0.776, 0.314), L(0.780, 0.522, 0.165), ss(0.42, 0.50, r));
		c = mix(c, L(0.984, 0.898, 0.604), ss(0.0, -0.03, y + 0.22) * ss(0.5, 0.46, r) * 0.8);
		c = mix(c, L(0.141, 0.082, 0.059), ss(0.135, 0.105, abs(x - 0.10) + abs(y - 0.06) * 0.20) * ss(0.66, 0.62, r));
		c = mix(c, L(0.553, 0.353, 0.133), ss(0.20, 0.17, lidy - y) * 0.55);
		c = mix(c, vec3(1.0), ss(0.115, 0.095, length(vec2(x + 0.10, y - 0.27))));
		c = mix(c, mix(L(0.247, 0.561, 0.553), L(0.075, 0.302, 0.349), ss(0.2, -0.6, x) * 0.4), ss(-0.01, 0.01, y - lidy));
		c = mix(c, ink, ss(0.075, 0.05, abs(y - lidy)));
		c = mix(c, ink, ss(0.12, 0.09, ed));
		ALBEDO = c;
		ALPHA = ss(-0.01, 0.02, ed);
	}
}
