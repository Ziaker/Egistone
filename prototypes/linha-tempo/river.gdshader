shader_type canvas_item;
// xN written by the sun on the Nile: strokes of light that sway more near the player. The light goes back to the far bank.
#include "common.gdshaderinc"
uniform sampler2D word : filter_linear;
uniform vec2 size;

float ink(vec2 p) {
	vec2 u = p / size;
	return (u.x < 0.0 || u.x > 1.0 || u.y < 0.0 || u.y > 1.0) ? 0.0 : texture(word, u).a;
}

void fragment() {
	vec2 p = UV * size;
	float near = p.y / size.y;                       // 0 at the far bank
	float line = floor(p.y / 5.0);                   // the light lies on the water in lines
	float sway = waves(vec2(line * 0.55, t * 2.3)) * mix(3.0, 9.0, near) * (1.0 + 1.6 * pop);
	vec2 q = vec2(p.x + sway, p.y);
	float a = ink(q);
	float dark = 0.0;
	for (int i = 0; i < 8; i++) {
		float an = float(i) * 0.7854;
		dark = max(dark, ink(q + vec2(cos(an), sin(an)) * 7.0));
	}
	// where the light ends: a ragged line that climbs to the far bank
	float edge = mix(40.0, size.y - 40.0, frac) + 9.0 * waves(vec2(p.x * 0.06, t * 1.8 + line));
	float lit = 1.0 - smoothstep(-2.0, 2.0, p.y - edge);
	// gaps between the strokes
	float gap = smoothstep(0.30, 0.44, abs(fract(p.y / 5.0) - 0.5)) * smoothstep(-0.35, 0.25, waves(vec2(p.x * 0.05 + line * 2.3, t * 1.3 + line)));
	vec3 gold = mix(vec3(1.0, 0.94, 0.70), vec3(1.0, 0.74, 0.30), near);
	gold = mix(gold, vec3(1.0, 0.34, 0.18), low() * 0.75);
	gold = mix(gold, vec3(1.0, 1.0, 0.93), pop * 0.7);
	vec3 deep = vec3(0.10, 0.06, 0.19);
	float shade = max(dark * 0.80, a * 0.88);
	float light = a * lit * (1.0 - 0.75 * gap);
	float spent = a * (1.0 - lit) * (1.0 - gap) * 0.30;
	vec3 col = mix(deep, gold, light);
	col = mix(col, vec3(0.62, 0.60, 0.74), spent);
	COLOR = vec4(col, max(shade, light) * vis);
}
