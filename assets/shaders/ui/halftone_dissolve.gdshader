shader_type canvas_item;
// Option A "Trama": two-print halftone dissolve for screen transitions (full-screen 720x1280 ColorRect).
// progress 0 -> 1 grows a carnelian plate (offset, misregistered) and a key ink plate on a 45 degree dot
// screen until they merge solid; 1 -> 0 shrinks them away in a diagonal wave. dir = +/-1 mirrors the wave.
uniform float progress = 0.0;
uniform float dir = 1.0;
uniform vec4 ink : source_color = vec4(0.09, 0.071, 0.063, 1.0);
uniform vec4 fringe : source_color = vec4(0.714, 0.263, 0.196, 1.0);
uniform float cell = 12.0;
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 sp = lp;
	float qn = clamp(sp.x / 720.0, 0.0, 1.0);
	if (dir < 0.0) {
		qn = 1.0 - qn;
	}
	float wave = clamp(qn * 0.82 + (sp.y / 1280.0) * 0.18, 0.0, 1.0);
	// key ink plate
	float g1 = progress * 1.68 - wave * 0.68;
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * sp / cell;
	vec2 f = fract(q) - 0.5;
	float d = length(f);
	float r1 = clamp(g1 * 0.84, 0.0, 0.90);
	float aa = fwidth(d) * 1.25;
	float m1 = 1.0 - smoothstep(r1 - aa, r1 + aa, d);
	if (g1 <= 0.0) {
		m1 = 0.0;
	}
	if (progress >= 0.999) {
		m1 = 1.0;
	}
	// carnelian plate: slightly rotated/offset grid, dots a little larger than the ink ones (fringe)
	vec2 q2 = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * (sp + vec2(-5.0, 4.0)) / (cell * 1.07);
	vec2 f2 = fract(q2) - 0.5;
	float d2 = length(f2);
	float g2 = progress * 1.62 - wave * 0.60;
	float r2 = clamp(g2 * 0.92, 0.0, 0.90);
	float aa2 = fwidth(d2) * 1.25;
	float m2 = 1.0 - smoothstep(r2 - aa2, r2 + aa2, d2);
	if (g2 <= 0.0) {
		m2 = 0.0;
	}
	vec4 col = vec4(mix(fringe.rgb, ink.rgb, m1), max(m2, m1));
	if (col.a <= 0.001) {
		discard;
	}
	COLOR = col;
}
