shader_type canvas_item;
// A rim of molten gold around the pile. It burns from both walls to the middle.
#include "common.gdshaderinc"
varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float half_w = 256.0 * frac + 4.0 * waves(vec2(at.y * 0.09, t * 3.1));
	float d = half_w - abs(at.x - 360.0);            // > 0: still gold
	float on = smoothstep(-1.0, 1.0, d);
	float flow = waves(at * 0.05 + vec2(t * 1.9 * sign(360.0 - at.x), -t)) * 0.5 + 0.5;
	vec3 gold = mix(vec3(1.0, 0.66, 0.16), vec3(1.0, 0.92, 0.50), flow);
	gold = mix(gold, vec3(1.0, 0.20, 0.10), low() * 0.85);
	gold = mix(gold, vec3(1.0, 1.0, 0.88), max(exp(-max(d, 0.0) / 16.0), pop * 0.85));
	vec3 ink = vec3(0.16, 0.06, 0.08);
	float is_gold = COLOR.r;                         // two passes: ink (0) under gold (1)
	COLOR = vec4(mix(ink, gold, is_gold), vis * on);
}
