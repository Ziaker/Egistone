shader_type canvas_item;
// Ra's twin of blue_burst.gdshader, in gold fire.
// The splash of a comet: a ring of fire that opens, tears and goes out.
#define SUN_FIRE
#include "ink_fire.gdshaderinc"
uniform vec2 px = vec2(260.0, 260.0);
uniform float k = 0.0;           // 0 .. 1
uniform float seed = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * px;
	float r = length(p) / (px.x * 0.5);
	float a = atan(p.y, p.x);
	vec2 ring = vec2(cos(a), sin(a)) * 0.55 + seed;
	float n = texture(noise_tex, ring + vec2(0.0, k * 0.35)).r * 0.6 + texture(noise_tex, ring * 2.7 - vec2(k * 0.5, 0.0)).g * 0.4 - 0.5;
	float at = mix(0.06, 0.74, 1.0 - pow(1.0 - k, 3.0)) * (1.0 + n * 0.75);
	float w = mix(0.34, 0.13, k);
	float f = 1.0 - abs(r - at) / w + n * 0.9 - k * k * 1.25;
	f = max(f, max(0.0, 1.0 - r / 0.42) * max(0.0, 1.0 - k * 3.4) * 1.6 - 0.2 - k * 0.6);
	COLOR = fire_tones(f, 0.05);
	COLOR.a *= smoothstep(1.0, 0.94, r);
}
