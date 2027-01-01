// The water of High Tide, behind the animal. It is written in depth: in a hole of the last row the dune behind it stays behind.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_tide.gdshaderinc"

uniform float ring = 0.0;           // the rings that the tail leaves
uniform float ring_x = 4.5;

varying vec2 bp;

void vertex() { bp = seen((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz); }

void fragment() {
	float t = f / 60.0;
	float d = line_y(bp.x) - bp.y;
	if (d < -0.034 || in_well(bp.x) < 0.5) { discard; }
	float nx = cos((bp.x + 1.5) * 1.7 - t * 9.0) * 0.22;
	vec3 foam = L(0.953, 0.918, 0.835);
	vec3 c = crystal(SCREEN_UV, bp, vec2(nx, 0.0), clamp(d / (3.0 * s), 0.0, 1.0), 0.020, 0.42, 0.35, 1.4);
	c = mix(c, L(0.502, 0.804, 0.761), ss(0.0, 0.02, d) * ss(0.30, 0.06, d) * 0.5);
	float ray = ss(0.50, 0.72, wn(vec2((bp.x - t) * 2.2 + bp.y * 0.9, t * 0.5))) * ss(2.6, 0.1, d);
	c = mix(c, L(0.875, 0.953, 0.894), ray * 0.18);
	if (ring > 0.0) {
		vec2 e = vec2((bp.x - ring_x) / s, (d - 0.10) / (0.20 * s));
		float r = length(e);
		for (int i = 0; i < 3; i++) {
			float k = ring - 0.22 * float(i);
			c = mix(c, foam, ss(0.085, 0.05, abs(r - max(k, 0.0) * 4.6)) * step(0.01, k) * ss(0.75, 0.35, k) * 0.85);
		}
	}
	c = mix(c, foam, lace(bp, d, 0.30, 1.4) * 0.92);
	c = mix(c, foam, ss(0.0, 0.012, d) * ss(0.075, 0.05, d));
	c = mix(c, L(0.231, 0.153, 0.114), ss(0.012, 0.0, d));
	ALBEDO = c;
	// the ground covers the foot: there it ends in a soft uneven edge
	ALPHA = ss(-0.032, -0.020, d) * ss(0.0, 0.10, bp.y + 12.02 + (wn(vec2(bp.x * 1.7 - t * 0.3, t * 0.25)) - 0.5) * 0.12);
	if (ALPHA < 0.05) { discard; }
}
