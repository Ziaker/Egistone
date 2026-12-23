shader_type canvas_item;
// The Eye of Ra: the eye of the stones drawn in burning ink. The almond opens on its axis, the sun is its iris and follows
// `look`. The shape is a distance picture (tools/art/make_ra_eye.py): R brow and marks, G almond.
#define SUN_FIRE
#include "ink_fire.gdshaderinc"
uniform sampler2D shape : filter_linear;
uniform float open = 1.0;        // 0 shut .. 1 wide open
uniform float show = 1.0;        // 0 .. 1: the lines catch fire from the brow down
uniform float marks = 1.0;       // 0: the marks under the almond are burnt away
uniform float anger = 0.0;       // 1 at a strike: the iris is white-hot
uniform vec2 look = vec2(0.0);   // place of the iris, in UV from the middle of the almond

const vec2 MID = vec2(0.458, 0.392);

void fragment() {
	float n = texture(noise_tex, vec2(UV.x * 0.9, UV.y * 0.7 + t * 0.30)).r;
	float m = texture(noise_tex, vec2(UV.x * 2.2 + 0.3, UV.y * 1.5 + t * 0.62)).g;
	float lick = n * 0.6 + m * 0.4 - 0.5;
	vec2 uv = UV + vec2(lick * 0.016, 0.0);
	// the tongues rise from the top edges: the shape read below, further where the noise is high
	float line = (texture(shape, uv).r - 0.5) * 2.3 + 0.20;
	float above = (texture(shape, uv + vec2(0.0, 0.020 + 0.120 * max(0.0, lick + 0.16))).r - 0.5) * 1.9 - 0.02;
	float f = max(line, above);

	float o = max(open, 0.03);
	vec2 q = vec2(UV.x, MID.y + (UV.y - MID.y) / o);
	float d = (texture(shape, q).g - 0.5) * 0.29 * mix(o, 1.0, 0.35);     // depth inside the almond, UV
	float lid = 1.0 - abs(d - 0.002) / 0.027;
	vec2 q2 = vec2(uv.x, MID.y + (uv.y + 0.030 + 0.10 * max(0.0, lick + 0.1) - MID.y) / o);
	float lid_up = 1.0 - abs((texture(shape, q2).g - 0.5) * 0.29) / 0.022;
	lid = max(lid * 1.05 + 0.12, UV.y < MID.y ? lid_up * 0.8 - 0.15 : -1.0);

	// the ball of the eye: night of ember, and the sun as its iris
	vec2 e = UV - MID - look;
	float r = length(e);
	float a = atan(e.y, e.x);
	vec3 ball = mix(vec3(0.10, 0.012, 0.010), vec3(0.42, 0.070, 0.014), clamp(smoothstep(0.30, 0.02, r) + lick * 0.4, 0.0, 1.0));
	float rays = 0.5 + 0.5 * sin(a * 16.0 + t * 1.6);
	vec3 iris = mix(DEEP, BLUE, smoothstep(0.082, 0.060, r));
	iris = mix(iris, mix(BLUE, HOT, 0.4 + 0.6 * glare), smoothstep(0.35, 0.65, rays) * smoothstep(0.072, 0.040, r));
	iris = mix(iris, NIGHT, smoothstep(0.033, 0.028, r) * (1.0 - anger));
	iris = mix(iris, HOT, anger * (0.35 + 0.65 * glare) * smoothstep(0.075, 0.045, r));
	ball = mix(ball, NIGHT, smoothstep(0.096, 0.090, r));
	ball = mix(ball, iris, smoothstep(0.085, 0.080, r));
	vec4 c = vec4(ball, smoothstep(-0.004, 0.004, d));
	vec4 l = fire_tones(max(f, lid), 0.05);
	c = vec4(mix(c.rgb, l.rgb, l.a), max(c.a, l.a));
	float gone = UV.y * 0.8 + 0.1 + lick * 0.45;
	c.a *= smoothstep(gone - 0.04, gone + 0.04, show * 1.35 - 0.1);
	c.a *= 1.0 - smoothstep(-0.03, 0.03, UV.y + lick * 0.12 - mix(0.535, 1.05, marks));
	COLOR = vec4(c.rgb, c.a * COLOR.a);
}
