shader_type canvas_item;
render_mode unshaded;
// Ra: a red sun rises behind the pale stone. Where its light has passed the words are cut and inlaid, the symbol in carnelian and the
// name in deep turquoise; the sun sets at the end and the stone closes.
#include "res://scripts/fx/wall_common.gdshaderinc"
uniform float dusk = 0.0;

void fragment() {
	vec2 px = UV * size, one = 1.0 / size;
	vec3 stone = texture(screen_tex, SCREEN_UV).rgb;
	float calm = smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.95, UV.x) * smoothstep(0.0, 0.03, UV.y) * smoothstep(1.0, 0.97, UV.y);
	// the sun climbs from the foot to the height of the symbol, and goes down again
	float rise = smoothstep(0.0, 1.0, carve) * (1.0 - smoothstep(0.25, 1.0, heal));
	vec2 s = vec2(size.x * 0.5, mix(size.y * 1.10, size.y * split * 0.56, rise));
	vec2 q = px - s;
	float d = length(q);
	float shown = smoothstep(0.02, 0.25, carve) * (1.0 - smoothstep(0.70, 1.0, heal));
	float dawn = smoothstep(size.y * 1.10, 0.0, d) * shown;

	vec3 col = stone;
	float night = smoothstep(0.35, 0.75, dusk);
	// warm light soaks the stone, rays turn slowly around the sun
	vec3 warm = mix(vec3(1.0, 0.62, 0.30), vec3(1.0, 0.90, 0.62), smoothstep(0.0, 0.7, d / size.y));
	col = mix(col, warm, max(dawn, 0.80 * night * shown * rise) * mix(0.55, 0.80, night));      // at night the light reaches the foot of the stone too
	float ray = smoothstep(0.35, 0.65, 0.5 + 0.5 * sin(atan(q.y, q.x) * 12.0 + t * 0.35));
	col = mix(col, col * vec3(1.0, 0.80, 0.58), ray * shown * 0.38 * smoothstep(20.0, 40.0, d) * smoothstep(size.y * 0.85, 40.0, d));
	// the disc itself, a brushed red like the one over his hat
	float rad = 27.0 + 0.8 * vn(vec2(atan(q.y, q.x) * 4.0, 2.0));
	float disc = smoothstep(rad + 0.8, rad - 0.8, d) * shown;
	vec3 red = mix(vec3(0.94, 0.20, 0.07), vec3(1.0, 0.36, 0.13), vn(px * 0.12));
	col = mix(col, red, disc * 0.95);

	// words: cut as the light reaches them, then inlaid
	float seen = smoothstep(0.0, 0.10, carve * 1.25 - 0.12 - (1.0 - UV.y)) * (1.0 - smoothstep(0.05, 0.75, heal));
	float body = texture(mask, UV).r;
	float hi = blur(UV - vec2(1.2, 1.4) * one, 1.0 * one).r, lo = blur(UV + vec2(1.2, 1.4) * one, 1.0 * one).r;
	float cut = smoothstep(0.25, 0.60, body) * seen;
	vec3 groove = col * vec3(0.42, 0.28, 0.24);
	vec3 inlay = mix(vec3(0.02, 0.27, 0.34), vec3(0.03, 0.38, 0.43), vn(px * 0.22));
	inlay += vec3(0.25, 0.45, 0.42) * clamp(lo - hi, 0.0, 1.0) * 0.5;
	vec3 pale = vec3(1.0, 0.93, 0.74);
	vec3 paint = UV.y < split ? mix(vec3(0.42, 0.05, 0.05), pale, disc) : inlay;
	float laid = smoothstep(0.0, 0.06, gold * 1.12 - UV.x);
	col = mix(col, mix(groove, paint, max(laid, disc)), cut);
	col += vec3(0.40, 0.30, 0.16) * clamp(hi - body, 0.0, 1.0) * seen * 0.6;                     // the far lip of the cut
	col += vec3(0.75, 0.55, 0.25) * exp(-pow((px.x * 0.55 + px.y - glint * (size.y + 126.0)) / 15.0, 2.0)) * 0.35 * (1.0 - 0.75 * cut) * shown;      // it passes behind the words
	COLOR = vec4(col, show * calm * smoothstep(0.0, 0.04, carve) * (1.0 - smoothstep(0.92, 1.0, heal)));
}
