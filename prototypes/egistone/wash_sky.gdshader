// Golden-hour desert sky as a wet-in-wet wash. Port of the target frame's world (tools/art/target_frame.py world()):
// warm horizon → peach → lilac → blue zenith, pigment blooms whose back-run edges are darker (Arzach §1).
// Item 9: `hour` 0 → 1 runs afternoon → sunset → deep dusk. A visible sun disk sinks behind the far mesas,
// the horizon flares orange-red as it touches, then the wash cools to indigo. No stars (creator: no space look).
shader_type sky;

uniform float hour = 0.0;
uniform float danger = 0.0;   // Apep near: the wash bruises toward red-violet

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * vnoise(p); p = p * 2.03 + 1.7; a *= 0.5; }
	return s;
}
vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }

vec3 ramp(float z, vec3 c0, vec3 c1, vec3 c2, vec3 c3) {
	vec3 col = mix(c0, c1, smoothstep(0.0, 0.02, z));
	col = mix(col, c2, smoothstep(0.02, 0.08, z));
	return mix(col, c3, smoothstep(0.08, 0.22, z));
}

void sky() {
	vec3 d = EYEDIR;
	vec2 p = d.xz / max(0.2, d.y + 0.3) * 1.4;
	float n = fbm(p * 1.2);
	float z = clamp(d.y, 0.0, 1.0) + (n - 0.5) * 0.12;
	float h = clamp(hour, 0.0, 1.0);
	// three keyed washes: afternoon, sunset, dusk
	vec3 day = ramp(z, vec3(0.969, 0.788, 0.549), vec3(0.933, 0.682, 0.522), vec3(0.639, 0.651, 0.776), vec3(0.227, 0.353, 0.612));
	vec3 set = ramp(z, vec3(0.98, 0.56, 0.3), vec3(0.88, 0.42, 0.38), vec3(0.52, 0.38, 0.6), vec3(0.16, 0.19, 0.42));
	vec3 dusk = ramp(z, vec3(0.5, 0.27, 0.36), vec3(0.34, 0.2, 0.38), vec3(0.15, 0.13, 0.32), vec3(0.05, 0.06, 0.16));
	vec3 col = h < 0.5 ? mix(day, set, smoothstep(0.0, 0.5, h)) : mix(set, dusk, smoothstep(0.5, 1.0, h));
	// wash: blooms pool pigment, their back-run edges darken
	float bl = fbm(p * 0.9 + 3.0);
	float rim = smoothstep(0.03, 0.0, abs(bl - 0.52)) * 0.16;
	float pool = smoothstep(0.5, 0.66, bl) * 0.12;
	col = mix(col, col * vec3(0.49, 0.435, 0.651), rim + pool);
	col = srgb(col);
	// the sun, placed in screen space under Ra's nameplate: it sinks behind the well's back rim as the run goes
	// on (the rock occludes it, so it really sets). Skipped in the radiance pass.
	if (!AT_CUBEMAP_PASS) {
		vec2 px = SCREEN_UV * vec2(720.0, 1280.0);
		vec2 sc = vec2(360.0, mix(140.0, 240.0, smoothstep(0.0, 0.85, h)));
		float r = length(px - sc);
		vec3 sun_col = mix(vec3(1.0, 0.9, 0.62), vec3(1.0, 0.42, 0.18), smoothstep(0.15, 0.7, h));
		float vis = 1.0 - smoothstep(0.85, 1.0, h);
		float disk = smoothstep(27.0, 24.0, r);
		float halo = exp(-r / 70.0) * 0.5 + exp(-r / 22.0) * 0.4;
		float skyline = exp(-abs(px.y - 215.0) / 30.0) * exp(-abs(px.x - sc.x) / 260.0) * smoothstep(0.2, 0.65, h);
		col += srgb(sun_col) * (halo * 0.6 + skyline * 0.45) * vis;
		col = mix(col, srgb(sun_col) * 2.4, disk * vis);
	}
	col = mix(col, col * vec3(0.95, 0.55, 0.62), danger * 0.6);
	COLOR = col;
}
