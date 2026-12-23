shader_type canvas_item;
// Ra's twin of blue_comet.gdshader, in gold fire.
// A comet along a ribbon: UV.x 0 at the head, 1 at the end of the tail; UV.y across.
#define SUN_FIRE
#include "ink_fire.gdshaderinc"
uniform float seed = 0.0;
uniform float power = 1.0;

void fragment() {
	float u = UV.x;
	float v = UV.y * 2.0 - 1.0;
	float n = texture(noise_tex, vec2(u * 0.75 - t * 1.5 + seed, UV.y * 0.34 + seed)).r;
	float m = texture(noise_tex, vec2(u * 1.7 - t * 2.4 - seed, UV.y * 0.62 + seed * 2.0)).g;
	float lick = (n * 0.6 + m * 0.4 - 0.5) * 2.2;
	float head = sqrt(clamp(1.0 - pow(1.0 - clamp(u / 0.13, 0.0, 1.0), 2.0), 0.0, 1.0));
	float w = head * mix(0.80, 0.10, pow(u, 0.75)) * (1.0 + lick * 0.75 * smoothstep(0.06, 0.5, u));
	float f = 1.0 - abs(v + lick * 0.16 * u) / max(w, 0.001);
	f = f * mix(1.12, 0.62, u) - smoothstep(0.25, 1.0, u) * clamp(0.5 - lick, 0.0, 1.0) * 0.75 - (1.0 - power);
	COLOR = fire_tones(f, 0.05);
}
