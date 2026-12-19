shader_type canvas_item;
// Option A "Trama": a ring of printed halftone dots around the painted sun (300x300 ColorRect centred on the
// sun). Dots shrink with distance from the disc; `pulse` (0..1) breathes their size.
uniform float pulse = 0.5;
uniform float cell = 8.0;
uniform vec4 col_a : source_color = vec4(0.76, 0.27, 0.18, 1.0);  // carnelian
uniform vec4 col_b : source_color = vec4(0.94, 0.63, 0.30, 1.0);  // gold
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 p = (lp - vec2(150.0)) / 150.0;
	float d = length(p);
	float f = (d - 0.42) / 0.50;   // 0 at the sun rim .. 1 at the outer edge
	if (f < 0.0 || f > 1.0) {
		discard;
	}
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * (lp / cell);
	vec2 fr = fract(q) - 0.5;
	float dd = length(fr);
	float r = 0.52 * sqrt(max(0.0, 1.0 - f * f)) * (0.62 + 0.52 * pulse);
	float aa = fwidth(dd) * 1.3;
	float m = 1.0 - smoothstep(r - aa, r + aa, dd);
	float a = m * 0.74 * smoothstep(0.0, 0.06, 1.0 - f * 0.15); // hold near the rim, shrink to nothing outside
	vec3 col = mix(col_a.rgb, col_b.rgb, clamp(d * 0.55 + 0.15, 0.0, 1.0));
	COLOR = vec4(col, a);
	if (COLOR.a <= 0.001) {
		discard;
	}
}
