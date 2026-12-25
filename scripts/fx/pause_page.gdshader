shader_type canvas_item;
render_mode unshaded;
// The way in of what is inside Powers and Settings of the pause (scripts/ui/pause_pages.gd), the same for text, lines and pictures.
// Plate: engraved line by line, from the top down. Ink: the letters come dragged by the comb and are combed straight.
uniform int look = 0;
uniform float k = 1.0;
uniform float off = 0.0;                      // y where the layout starts on the canvas
uniform vec2 field = vec2(262.0, 1138.0);     // y of the edges of the page
uniform vec2 more = vec2(0.0);                // 0..1: how much goes on beyond the top and the bottom edges
varying vec2 at;

float sm(float x) { x = clamp(x, 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }

vec2 comb(vec2 p, vec2 dir, float gap, float from, float push, float soft) {
	float v = (dot(p, vec2(-dir.y, dir.x)) + from) / gap;
	float dd = abs(fract(v) - 0.5) * gap;
	return dir * push * soft / (0.5 * gap - dd + soft);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy - vec2(0.0, off);
	if (look == 1 && k < 1.0) {
		float k2 = 1.0 - sm(k);
		vec2 d = comb(at, vec2(1.0, 0.0), 92.0, 31.0, -160.0 * k2, 15.0);
		VERTEX += d + comb(at + d, vec2(0.0, 1.0), 46.0, 9.0, 190.0 * k2, 9.0);
	}
}

void fragment() {
	float a = smoothstep(0.10, 0.60, k);
	if (look == 0) {
		float from = at.y / 1280.0 * 0.62 + at.x / 720.0 * 0.20 + 0.03 * sin(at.y * 0.05 + at.x * 0.013);
		a = smoothstep(from, from + 0.07, k);
	}
	a *= mix(1.0, smoothstep(field.x + 8.0, field.x + 30.0, at.y), more.x) * mix(1.0, smoothstep(field.y, field.y - 26.0, at.y), more.y);
	COLOR.a *= a;
}
