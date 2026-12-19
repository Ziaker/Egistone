shader_type canvas_item;
// Woodcut option A, "Hachura": the light decides the mark. Cream paper, then 45-degree hatching, then a second
// crossing hatch, then solid ink; a bold contour keeps the glyphs. Lines break and shift per 40 px block.
#include "res://assets/shaders/filters/woodcut_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 ink : source_color = vec4(0.09, 0.07, 0.06, 1.0);
uniform vec4 cream : source_color = vec4(0.96, 0.93, 0.84, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 orig = texture(screen_tex, SCREEN_UV).rgb;
	float l = pow(luma(orig), 0.8);
	vec2 p = SCREEN_UV * VIRTUAL;
	ivec2 blk = ivec2(floor(p / 56.0));
	float off = h01(blk) * 6.0;
	float per = 7.0;
	float ph1 = hatch_phase(p, 0.7854, per, off);
	float ph2 = hatch_phase(p, -0.7854, per, off * 0.5 + 2.0);
	float ph3 = hatch_phase(p, 0.0, per * 0.8, off);
	float ink_m = 0.0;
	// width of each stroke grows as the light falls
	ink_m = max(ink_m, step(ph1, smoothstep(0.66, 0.30, l) * 0.58));
	ink_m = max(ink_m, step(ph2, smoothstep(0.36, 0.22, l) * 0.55));
	ink_m = max(ink_m, step(ph3, smoothstep(0.26, 0.2, l) * 0.6));
	ink_m = max(ink_m, step(l, 0.2));
	float e = edge_at(screen_tex, SCREEN_UV, px, 1.5);
	ink_m = max(ink_m, step(0.24, e));
	vec3 col = mix(cream.rgb, ink.rgb, ink_m);
	COLOR = vec4(mix(orig, col, intensity), 1.0);
}
