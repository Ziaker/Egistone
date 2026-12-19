shader_type canvas_item;
// Woodcut option B, "Pontilhado": Obra Dinn style ordered dithering, but in chunky 4 px blocks so it reads at
// phone size. 2x2 Bayer threshold over the screen luminance, plus a bold contour that keeps the glyphs.
#include "res://assets/shaders/filters/woodcut_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 ink : source_color = vec4(0.09, 0.07, 0.06, 1.0);
uniform vec4 cream : source_color = vec4(0.96, 0.93, 0.84, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 1.0;
uniform float block = 4.0;

const float BAYER2[4] = float[4](0.0, 2.0, 3.0, 1.0);

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 p = SCREEN_UV * VIRTUAL;
	vec2 cell = floor(p / block);
	vec2 cuv = (cell + 0.5) * block / VIRTUAL;
	vec3 orig = texture(screen_tex, SCREEN_UV).rgb;
	float l = luma(texture(screen_tex, cuv).rgb);
	l = clamp((l - 0.15) * 1.25, 0.0, 1.0);
	int ix = int(mod(cell.x, 2.0));
	int iy = int(mod(cell.y, 2.0));
	float th = (BAYER2[iy * 2 + ix] + 0.5) / 4.0;
	float ink_m = step(l, th);
	ink_m = max(ink_m, step(l, 0.2));
	float e = edge_at(screen_tex, cuv, px, 2.0);
	ink_m = max(ink_m, step(0.18, e));
	vec3 col = mix(cream.rgb, ink.rgb, ink_m);
	COLOR = vec4(mix(orig, col, intensity), 1.0);
}
