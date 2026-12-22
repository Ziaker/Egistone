shader_type canvas_item;
// The colour of the portrait is the clock: it drains and leaves the drawing in ink and halftone. A match floods it again.
#include "common.gdshaderinc"
varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec4 c = COLOR;
	float edge = mix(194.0, 34.0, frac);
	float run = 5.0 * waves(vec2(at.x * 0.075, t * 1.6)) + 2.0 * waves(vec2(at.x * 0.21, t * 2.7 + 4.0));
	float d = at.y - (edge + run);                 // > 0: still in colour
	float lum = dot(c.rgb, vec3(0.30, 0.59, 0.11));
	vec2 g = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * at / 4.6;
	float tone = smoothstep(0.12, 0.80, lum);
	float dots = 1.0 - smoothstep(-0.06, 0.06, length(fract(g) - 0.5) - 0.62 * (1.0 - tone));
	vec3 sepia = mix(vec3(0.95, 0.87, 0.74), vec3(0.20, 0.10, 0.10), max(dots * 0.85, 1.0 - smoothstep(0.10, 0.28, lum)));
	vec3 col = mix(c.rgb, sepia, (1.0 - smoothstep(-0.8, 0.8, d)) * vis);
	// the wet edge of the colour
	vec3 wet = mix(vec3(1.0, 0.80, 0.30), vec3(0.93, 0.16, 0.10), low());
	float on = vis * step(0.02, frac) * step(frac, 0.985);
	col = mix(col, vec3(0.20, 0.10, 0.10), (1.0 - smoothstep(4.0, 5.4, abs(d - 1.0))) * on * 0.85);
	col = mix(col, wet, (1.0 - smoothstep(2.2, 3.4, abs(d - 1.0))) * on);
	float paint = step(0.1, max(max(c.r, c.g), c.b));   // the cast shadow is pure black: it stays as it is
	COLOR = vec4(mix(c.rgb, col, paint), c.a);
}
