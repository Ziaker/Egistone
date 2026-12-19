shader_type canvas_item;
// Option C "Clichê": a Ben-Day halftone dot band (45 degree screen) — dense, merged dots along the centre row
// and smaller dots toward the top/bottom and the ends. Used on ColorRect strips that sweep/fade behind the
// title and ribbons during the entrance. The ColorRect's color is the ink; modulate.a fades the band.
uniform float cell = 9.0;
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float gy = clamp(1.0 - abs(UV.y - 0.5) * 2.05, 0.0, 1.0);
	float gx = smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.88, 1.0, UV.x));
	float g = gy * gx;
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * lp / cell;
	vec2 f = fract(q) - 0.5;
	float d = length(f);
	float r = clamp(0.86 * sqrt(g), 0.0, 0.86);
	float aa = fwidth(d) * 1.3;
	float m = 1.0 - smoothstep(r - aa, r + aa, d);
	if (g <= 0.001) {
		m = 0.0;
	}
	vec4 c = COLOR;
	COLOR = vec4(c.rgb, c.a * m);
	if (COLOR.a <= 0.001) {
		discard;
	}
}
