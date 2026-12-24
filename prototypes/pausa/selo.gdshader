shader_type canvas_item;
render_mode unshaded;
// A lump of Nile mud pressed over the knot and stamped: an oval rope of eternity round the two strokes of the pause. `cut`: the pieces.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 box = vec2(260.0, 220.0);
uniform float stamp = 1.0;
uniform float crack = 0.0;
uniform float piece = -1.0;        // -1 whole, 0..2 one shard
uniform float heat = 0.0;
uniform vec2 sun = vec2(-0.45, -0.85);
uniform vec4 night : source_color = vec4(1.0);

vec4 nz(vec2 p) { return texture(noise_tex, p); }
float oval(vec2 q, vec2 r) { float k = length(q / r); return (k - 1.0) * min(r.x, r.y); }
float bar(vec2 q, vec2 h, float r) { vec2 d = abs(q) - h + r; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r; }

// The rim strays by direction only: a pressed lump has no hooks and no holes.
float shape(vec2 q) {
	vec2 u = q / max(length(q / vec2(106.0, 86.0)), 0.001);
	return oval(q, vec2(106.0, 86.0)) + (textureLod(noise_tex, u / 520.0 + 0.2, 3.0).r - 0.5) * 26.0 + (textureLod(noise_tex, u / 330.0, 3.0).g - 0.5) * 7.0;
}
float height(vec2 q) {
	float d = shape(q);
	float dome = clamp(-oval(q, vec2(116.0, 95.0)) / 70.0, 0.0, 1.0);
	float h = 13.0 * pow(clamp(-d / 26.0, 0.0, 1.0), 0.5) * 0.62 + 11.0 * sqrt(dome);
	h += (nz(q / 420.0).r - 0.5) * 9.0 + (nz(q / 34.0).g - 0.5) * 0.55 + (nz(q / 12.0).b - 0.5) * 0.35;
	float so = oval(q, vec2(74.0, 57.0));
	float s = stamp;
	h -= s * 6.0 * smoothstep(2.5, -2.5, so);                                       // the bezel of the ring sinks
	float an = atan(q.y / 57.0, q.x / 74.0);
	float rope = abs(so + 9.0) - 4.0;
	h += s * 4.4 * smoothstep(1.6, -2.2, rope) * (0.72 + 0.28 * sin(an * 30.0 + so * 0.8));
	float bars = min(bar(q - vec2(-15.0, 0.0), vec2(9.0, 27.0), 2.5), bar(q - vec2(15.0, 0.0), vec2(9.0, 27.0), 2.5));
	h += s * 7.0 * smoothstep(1.4, -1.8, bars);
	return h;
}
// Dry clay breaks in short straight runs. Each fault is a height over its own line, so it never loops nor leaves islands.
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
vec2 jag(float t, float seed) {
	float a = hash(floor(t) + seed), b = hash(floor(t) + 1.0 + seed);
	return vec2(mix(a, b, fract(t)) - 0.5, b - a);
}
float fault(vec2 q, vec2 n, float c, float seed) {
	float t = dot(q, vec2(-n.y, n.x));
	vec2 a = jag(t / 21.0, seed), b = jag(t / 6.5, seed + 50.0);
	float slope = 24.0 / 21.0 * a.y + 5.0 / 6.5 * b.y;
	return (dot(q, n) - c + 24.0 * a.x + 5.0 * b.x) / sqrt(1.0 + slope * slope);
}
// the two cracks that part it in three
vec2 cracks(vec2 q) { return vec2(fault(q, vec2(0.8645, 0.5026), 14.0, 3.0), fault(q, vec2(-0.3818, 0.9243), 4.0, 11.0)); }
void fragment() {
	vec2 q = UV * box - box * 0.5;
	float d = shape(q);
	vec2 k = cracks(q);
	float a = smoothstep(0.9, -0.9, d);
	if (piece > -0.5) {
		float r = smoothstep(-0.8, 0.8, k.x), u = smoothstep(-0.8, 0.8, k.y);
		float mine = piece < 0.5 ? r : (piece < 1.5 ? (1.0 - r) * u : (1.0 - r) * (1.0 - u));
		a *= mine;
	}
	vec2 e = vec2(1.3, 0.0);
	vec3 n = normalize(vec3(height(q - e) - height(q + e), height(q - e.yx) - height(q + e.yx), 2.7));
	vec3 l = normalize(vec3(sun, 0.95));
	float df = max(dot(n, l), 0.0);
	float sp = pow(max(dot(n, normalize(l + vec3(0.0, 0.0, 1.0))), 0.0), 26.0);
	vec3 c = mix(vec3(0.105, 0.060, 0.050), vec3(0.700, 0.500, 0.370), df);
	c *= 0.86 + 0.28 * nz(q / 33.0).r;
	c += vec3(1.0, 0.85, 0.66) * sp * 0.16;
	c += vec3(0.95, 0.42, 0.12) * heat * (0.20 + 0.55 * df);
	float line = min(abs(k.x), max(abs(k.y), k.x > 0.0 ? 99.0 : 0.0));
	float wide = 0.5 + 2.2 * crack;
	float ck = smoothstep(wide + 0.8, wide - 0.8, line) * smoothstep(0.0, 0.12, crack);
	c = mix(c, vec3(0.06, 0.02, 0.02), ck * 0.95);
	c += vec3(1.0, 0.75, 0.35) * smoothstep(9.0, 0.0, line) * crack * 0.30 * (1.0 - ck);
	if (piece > -0.5) {                                                             // the raw clay of the break
		float cut = piece < 0.5 ? k.x : min(-k.x, piece < 1.5 ? k.y : -k.y);
		c = mix(c, vec3(0.62, 0.38, 0.26) * (0.55 + 0.45 * nz(q / 21.0).b), smoothstep(5.5, 3.5, cut) * 0.85);
	}
	float sh = smoothstep(16.0, -14.0, shape(q - vec2(9.0, 14.0))) * 0.60 * step(piece, -0.5);
	vec4 o = vec4(0.09, 0.03, 0.03, sh * (1.0 - a));
	COLOR = vec4(mix(o.rgb, c * night.rgb, a / max(a + o.a, 0.001)), a + o.a);
}
