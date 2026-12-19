shader_type canvas_item;
// Option A "Trama": reveals a canvas item through growing halftone dots that sweep across the screen.
// Share ONE material between a button (or label) and its icon children so they print in together: `sp` is
// the canvas (logical 720x1280) position from MODEL_MATRIX, so the dot grid and the wave line up across items
// on every window resolution.
uniform float progress = 1.0;   // 0 hidden .. 1 fully printed (dots merge solid)
uniform float cell = 10.0;      // dot grid spacing in logical px (45 degree screen, like the HUD B band)
uniform vec2 wave = vec2(1.0, 0.28); // direction weights of the print wave across the 720x1280 screen
varying vec2 sp;

void vertex() {
	sp = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = COLOR;
	if (progress >= 0.999) {
		COLOR = c;
	} else {
		float qn = clamp(dot(sp, wave) / (wave.x * 720.0 + wave.y * 1280.0), 0.0, 1.0);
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
		c.a *= m;
		if (c.a <= 0.001) {
			discard;
		}
		COLOR = c;
	}
}
