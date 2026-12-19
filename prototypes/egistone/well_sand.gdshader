// Wind-rippled sand, soft-lit (port of the target frame's sand material): banded ripples running across x with a
// distorted wave, bump from the ripple slope, an ink lee line on a few crests.
shader_type spatial;
render_mode cull_back;

uniform vec3 crest : source_color = vec3(0.914, 0.71, 0.498);
uniform vec3 trough : source_color = vec3(0.843, 0.604, 0.408);
uniform vec3 lee_ink : source_color = vec3(0.478, 0.306, 0.243);

uniform float dusk = 0.0;   // Item 9: the sand cools to violet as the sun sets
uniform vec3 dusk_crest : source_color = vec3(0.431, 0.302, 0.51);
uniform vec3 dusk_trough : source_color = vec3(0.278, 0.18, 0.369);

varying highp vec3 wpos;   // highp: world coords reach |y| ≈ 13, half precision stair-stepped every line drawn from them

float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), u.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), u.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}
float fbm3(vec3 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 3; i++) { s += a * vnoise3(p); p = p * 2.03 + 1.7; a *= 0.5; }
	return s;
}
float wave(vec3 p) {
	return 0.5 + 0.5 * sin(p.x * 3.2 * 6.2832 / 3.0 + fbm3(p * 0.9) * 6.0);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float w = wave(wpos);
	float d = smoothstep(0.0, 1.0, dusk);
	vec3 c = mix(mix(crest, dusk_crest, d), mix(trough, dusk_trough, d), w);
	float lee = smoothstep(0.93, 0.97, w) * smoothstep(0.5, 0.56, fbm3(wpos * 2.0)) * 0.55;
	ALBEDO = mix(c, lee_ink, lee);
	// ripple relief: slope of the wave along x
	float e = 0.02;
	float dx = (wave(wpos + vec3(e, 0, 0)) - wave(wpos - vec3(e, 0, 0))) / (2.0 * e);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-dx * 0.035, 0.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
