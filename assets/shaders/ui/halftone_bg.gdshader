shader_type canvas_item;
// Option A "Trama": the opening painting prints onto cream paper through a growing halftone dot screen.
// Applied to the full-rect title painting during the entrance only (progress 0 -> 1, then material = null).
uniform float progress = 0.0;
uniform vec4 paper : source_color = vec4(0.985, 0.945, 0.87, 1.0);
uniform float cell = 12.0;
varying vec2 sp;

void vertex() {
	sp = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = COLOR;
	if (progress >= 0.999) {
		COLOR = vec4(c.rgb, 1.0);
	} else {
		float qn = clamp((sp.x + sp.y * 0.22) / (720.0 + 1280.0 * 0.22), 0.0, 1.0);
		float g = progress * 1.65 - qn * 0.65;
		vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * sp / cell;
		vec2 f = fract(q) - 0.5;
		float d = length(f);
		float r = clamp(g * 0.86, 0.0, 0.86);
		float aa = fwidth(d) * 1.25;
		float m = 1.0 - smoothstep(r - aa, r + aa, d);
		if (g <= 0.0) {
			m = 0.0;
		}
		COLOR = vec4(mix(paper.rgb, c.rgb, m), 1.0);
	}
}
