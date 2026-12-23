shader_type canvas_item;
// Ra's falcon: the inlays of a real pectoral (tools/art/make_ra_falcon.py) read as the inks of the fire, and flames that
// stream back from the edge of every feather.
#define SUN_FIRE
#include "ink_fire.gdshaderinc"
uniform vec2 back = vec2(0.0, 0.3);   // where the fire streams, in UV
uniform float heat = 0.0;             // 1: white-hot (birth and strike)
uniform float seed = 0.0;

// alpha of the picture, 0 outside of it (a macro: the built-in TEXTURE cannot be handed to a function in every renderer)
#define SHAPE_AT(uv) (texture(TEXTURE, uv).a * step(0.004, (uv).x) * step(0.004, (uv).y) * step((uv).x, 0.996) * step((uv).y, 0.996))

void fragment() {
	vec4 tx = texture(TEXTURE, UV);
	float bird = SHAPE_AT(UV);
	vec2 along = normalize(back);
	vec2 q = vec2(dot(UV, vec2(-along.y, along.x)), dot(UV, along));
	float n = texture(noise_tex, vec2(q.x * 1.7 + seed, q.y * 0.5 - t * 1.1)).r;
	float m = texture(noise_tex, vec2(q.x * 3.9 - seed, q.y * 1.1 - t * 1.9)).g;
	float lick = n * 0.6 + m * 0.4;
	float f = 0.0;
	for (int i = 0; i < 9; i++) {
		float k = float(i) / 8.0;
		f = max(f, SHAPE_AT(UV - back * k) * (1.0 - k * mix(3.4, 0.75, smoothstep(0.30, 0.68, lick))));
	}
	vec4 c = fire_tones(f * 1.15 - 0.10, 0.05);
	vec3 ink = mix(NIGHT, DEEP, smoothstep(0.08, 0.20, tx.r));
	ink = mix(ink, BLUE, smoothstep(0.34, 0.46, tx.r));
	ink = mix(ink, HOT, smoothstep(0.66, 0.86, tx.r));
	ink = mix(ink, mix(BLUE, HOT, 0.4 + 0.6 * glare), heat * smoothstep(0.08, 0.20, tx.r));
	COLOR = vec4(mix(c.rgb, ink, bird), max(c.a, bird) * COLOR.a);
}
