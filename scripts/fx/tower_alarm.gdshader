shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Tall tower: the pillars crack from the brim down under the weight, and carmine ink bleeds round the cracks and along the edge of
// the well in printed dots, like the sky of the board (scripts/fx/tower_alarm.gd).
// p = world position on the board plane: x 0..6 the six columns, y 0 the brim, one unit per cell.
uniform float level = 0.0;        // 0 at rest .. 1 the tower touches the brim
uniform float breath = 0.0;       // 0..1, slow swell; 0 without flashes or with reduced motion
uniform float night = 0.0;        // the ink is not lit by the sun: it sinks with the hour
uniform vec3 ink : source_color = vec3(0.66, 0.05, 0.12);
uniform vec3 line : source_color = vec3(0.15, 0.03, 0.10);

varying highp vec2 p;

const float KNOT = 0.42;          // height of one straight piece of a crack
// per crack: x from the inner arris onto the pillar, half width at the brim, length at level 1, seed
const vec4 CRACKS[3] = {vec4(0.30, 0.052, 5.2, 1.0), vec4(0.92, 0.040, 3.4, 5.0), vec4(1.30, 0.030, 2.0, 9.0)};

float rnd(float k, float s) {      // whole numbers only
	return fract(sin(k * 12.99 + s * 7.31) * 437.585);
}

float knot_x(float k, float s) {
	return (rnd(k, s) - 0.5) * 0.36;
}

// pointed at both ends
float thick(float w, float y, float len) {
	return w * (1.0 - y / len) * smoothstep(-0.05, 0.6, y);
}

float seg(vec2 q, vec2 a, vec2 b, float ra, float rb) {
	vec2 pa = q - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - mix(ra, rb, h);
}

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy;
}

void fragment() {
	float right = step(3.0, p.x);
	float out_x = mix(-p.x, p.x - 6.0, right);                // > 0 on a pillar
	float top = 0.55;                                         // just under the capital of the pillars
	float d = 9.0;
	for (int i = 0; i < 3; i++) {
		vec4 c = CRACKS[i];
		float s = c.w + right * 20.0;
		float len = top + c.z * (1.0 - 0.22 * right) * level * level;
		float y = top - p.y;
		float k0 = floor(y / KNOT);
		for (float k = k0 - 1.0; k <= k0 + 1.0; k += 1.0) {
			float ya = k * KNOT;
			if (k < 0.0 || ya >= len) {
				continue;
			}
			float yb = min(ya + KNOT, len);
			float xa = c.x + knot_x(k, s);
			float xb = mix(xa, c.x + knot_x(k + 1.0, s), (yb - ya) / KNOT);
			d = min(d, seg(vec2(out_x, y), vec2(xa, ya), vec2(xb, yb), thick(c.y, ya, len), thick(c.y, yb, len)));
			// a short branch from every other knot, opening as the crack goes past it
			float open = clamp((len - ya) / 0.9, 0.0, 1.0);
			float way = rnd(k, s + 3.0) - 0.5;
			if (abs(way) > 0.16 && k > 0.0) {
				vec2 e = vec2(xa, ya) + vec2(sign(way) * 0.34, 0.20 + 0.16 * abs(way)) * open;
				d = min(d, seg(vec2(out_x, y), vec2(xa, ya), e, c.y * 0.55 * open, 0.0));
			}
		}
	}
	float aa = fwidth(p.x) * 1.2;
	float on_pillar = smoothstep(0.0, 0.03, out_x) * (1.0 - smoothstep(1.9, 2.0, out_x));
	float crack = (1.0 - smoothstep(-aa * 0.5, aa, d)) * on_pillar;

	// the ink: round the cracks, and from the edge of the well down
	float halo = on_pillar * (1.0 - smoothstep(0.0, 0.20 + 0.16 * level + 0.05 * breath, d));
	float ends = 0.44 - 0.42 * level - 0.05 * breath;         // it stops at the brim: the symbols of the top row stay clear
	float brim = smoothstep(ends, ends + 0.75 - 0.33 * level, p.y) * (1.0 - smoothstep(0.75, 1.35, p.y));   // on a tall screen the pillars go on above it
	float amount = max(halo * 0.95, brim);
	vec2 g = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p * 10.0;
	float dr = 0.60 * amount;
	float da = fwidth(g.x) * 0.8;
	float dots = (1.0 - smoothstep(dr - da, dr + da, length(fract(g) - 0.5))) * smoothstep(0.06, 0.14, dr);
	float a = max(dots * (0.62 + 0.20 * breath), crack * 0.94);
	ALBEDO = mix(ink, line, crack) * (1.0 - 0.38 * night);
	ALPHA = a * smoothstep(0.0, 0.25, level);
}
