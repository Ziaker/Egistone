shader_type canvas_item;
// Option B "Rashura": reveals a canvas item behind a comb of diagonal pencil/rashura strokes sweeping across
// the screen (left -> right, slightly tilted). Share one material between a button/label and its icon children:
// `sp` is the logical 720x1280 canvas position from MODEL_MATRIX, so the comb lines up across items.
uniform float progress = 1.0;   // 0 hidden .. 1 fully drawn
uniform float tooth = 44.0;     // length of the comb teeth (px)
uniform float cell = 15.0;      // spacing between hatch strokes of the comb (px)
uniform float slope = 0.55;     // how much the front leans down to the right
varying vec2 sp;

void vertex() {
	sp = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = COLOR;
	if (progress >= 0.999) {
		COLOR = c;
	} else {
		float s = sp.x + sp.y * slope;
		float span = 720.0 + 1280.0 * slope;
		float t = sp.y - sp.x * 0.85;
		float comb = (fract(t / cell) - 0.5) * tooth;
		float front = -tooth * 0.6 + progress * (span + tooth * 1.2 + 140.0);
		float edge = front + comb;
		float m = 1.0 - smoothstep(edge - 1.6, edge + 1.6, s);
		if (progress <= 0.001) {
			m = 0.0;
		}
		c.a *= m;
		if (c.a <= 0.001) {
			discard;
		}
		COLOR = c;
	}
}
