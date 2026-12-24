shader_type canvas_item;
render_mode unshaded;
// The dark strip under the buttons of the loading (docs/decisions.md §23, creator 2026-12-24): a piece of the drawing in its own
// dark ink, cut by its own stroke. Lies over the last `area.y` pixels of the screen; heights are counted from the bottom.
uniform int kind = 0;        // 0 a hatched dune, 1 a heap of grains, 2 combed waves, 3 rays, 4 dots (reduced motion)
uniform vec2 area = vec2(720.0, 128.0);
uniform vec4 ink : source_color = vec4(0.25, 0.14, 0.2, 1.0);
uniform vec4 trim : source_color = vec4(0.95, 0.72, 0.29, 1.0);
uniform vec4 lit : source_color = vec4(1.0, 0.23, 0.07, 1.0);
uniform float row_y = -1.0;  // height of the drawing's own dots when they come down here, -1 when they do not
uniform float row_a = 1.0;
uniform float load_k = 0.0;

const float CAP = 77.0;      // the words of the curiosity end above this (fx_base.gd WORDS_FOOT)
const float FLOOR = 62.0;    // and the icons under this
const float SIDE = 27.0;

float h1(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float side(float x) {
	return smoothstep(0.27, 0.5, abs(x / area.x - 0.5));
}

float crest(float x) {
	float foot = FLOOR + SIDE * side(x);
	if (kind == 0) return foot + 3.0 + 1.8 * sin(x * 0.019 + 0.6) + 1.0 * sin(x * 0.047);
	if (kind == 1) return foot + 3.0 + 2.5 * sin(x * 0.026 + 1.0);
	if (kind == 2) return foot + 12.0 * (1.0 - sqrt(abs(fract(x / 40.0) * 2.0 - 1.0)));
	float n = x / 18.0;      // long and short rays, as round the photograph
	return foot + (mod(floor(n), 2.0) < 0.5 ? 11.0 : 6.0) * pow(1.0 - abs(fract(n) * 2.0 - 1.0), 1.35);
}

float halftone(vec2 p) {
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p / 8.0;
	vec2 c = floor(q) + 0.5;
	vec2 back = mat2(vec2(0.7071, -0.7071), vec2(0.7071, 0.7071)) * c * 8.0;
	float g = clamp((CAP + SIDE * side(p.x) + 6.0 - back.y) / 24.0, 0.0, 1.0);
	return (1.0 - smoothstep(g * 0.76 - 0.09, g * 0.76 + 0.09, length(q - c))) * step(0.03, g);
}

void fragment() {
	vec2 p = vec2(UV.x * area.x, (1.0 - UV.y) * area.y);
	float s = side(p.x);
	float cap = CAP + SIDE * s;
	float cover;
	vec3 col = ink.rgb;
	if (kind == 4) {
		cover = max(halftone(p), 1.0 - smoothstep(FLOOR - 3.0, FLOOR - 1.0, p.y));
	} else {
		float e = crest(p.x);
		float d = e - p.y;
		cover = smoothstep(-0.7, 0.7, d);
		if (kind == 0) {
			float x = p.x + (p.y - e) * 0.75;      // hatching that stands on the crest, as on the dune above
			float len = min(5.0 + 9.0 * h1(vec2(floor(x / 5.0), 3.0)) + 10.0 * s, cap - e);
			float t = (p.y - e) / max(len, 1.0);
			float w = 0.34 * (1.0 - clamp(t, 0.0, 1.0));
			cover = max(cover, (1.0 - smoothstep(w - 0.1, w + 0.1, abs(fract(x / 5.0) - 0.5))) * step(t, 1.0) * step(-0.2, t));
			float ln = 1.0 - smoothstep(0.5, 1.4, abs(d - 6.0 - 2.0 * sin(p.x * 0.03)));
			ln *= smoothstep(0.1, 0.5, sin(p.x * 0.017 + 2.0) * 0.5 + 0.5) * smoothstep(0.35, 0.9, s);
			col = mix(col, trim.rgb, ln * 0.55);
		} else if (kind == 1) {
			vec2 c0 = floor(p / 6.0);
			for (int i = -1; i <= 1; i++) {
				for (int j = -1; j <= 1; j++) {
					vec2 c = c0 + vec2(float(i), float(j));
					vec2 at = (c + 0.5 + 0.55 * (vec2(h1(c), h1(c + 17.0)) - 0.5)) * 6.0;
					float off = at.y - crest(at.x);
					float on = step(off, 11.0 * h1(c + 41.0) - 3.0) * step(-7.0, off) * step(at.y + 3.0, cap);
					float r = 2.3 + 1.3 * h1(c + 7.0);
					float m = (1.0 - smoothstep(r - 0.6, r + 0.6, length(p - at))) * on;
					cover = max(cover, m);
					col = mix(col, trim.rgb * clamp(0.62 + 0.5 * dot(p - at, vec2(-0.6, 0.8)) / r, 0.25, 1.15), m);
				}
			}
		} else {
			float ln = 1.0 - smoothstep(0.5, 1.4, abs(d - 5.0));
			if (kind == 2) ln = max(ln, 0.7 * (1.0 - smoothstep(0.4, 1.2, abs(d - 10.0))));
			col = mix(col, trim.rgb, ln);
		}
	}
	if (row_y > 0.0) {
		float x = (p.x - area.x * 0.5) / 15.0 + 10.5;
		float i = floor(x);
		float on = clamp(load_k * 21.0 - i, 0.0, 1.0);
		float r = mix(1.7, 5.0, on);
		float m = (1.0 - smoothstep(r - 0.6, r + 0.6, length(vec2((fract(x) - 0.5) * 15.0, p.y - row_y)))) * step(0.0, i) * step(i, 20.0);
		col = mix(col, mix(trim.rgb, lit.rgb, on), m * row_a);
	}
	COLOR = vec4(col, cover * COLOR.a);
}
