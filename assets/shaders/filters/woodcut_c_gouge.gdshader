shader_type canvas_item;
// Woodcut option C, "Entalhe": carved block. Highlights stay paper, midtones are bold parallel gouge lines whose
// direction snaps to one of four angles per 56 px block (irregular blocks, like a hand-carved plate), shadows are
// solid ink with thin white cuts. A heavy contour surrounds every shape.
#include "res://assets/shaders/filters/woodcut_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 ink : source_color = vec4(0.09, 0.07, 0.06, 1.0);
uniform vec4 cream : source_color = vec4(0.96, 0.93, 0.84, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 orig = texture(screen_tex, SCREEN_UV).rgb;
	float l = pow(luma(orig), 0.9);
	vec2 p = SCREEN_UV * VIRTUAL;
	ivec2 blk = ivec2(floor(p / 96.0));
	float hv = h01(blk);
	float ang = floor(hv * 2.0) * 0.7854 + 0.3927;     // two snapped directions
	float off = h01(blk + ivec2(31, 17)) * 9.0;
	float per = 10.0;
	float ph = hatch_phase(p, ang, per, off);
	float ink_m = 0.0;
	// midtones: bold gouge lines, wider as the light falls
	float w_mid = smoothstep(0.62, 0.30, l) * 0.6;
	ink_m = max(ink_m, step(ph, w_mid));
	// shadows: solid ink with thin white cuts that shrink as it gets darker
	float cut = smoothstep(0.10, 0.30, l) * 0.2;
	float shadow = step(l, 0.3);
	float cut_line = step(ph, cut) ;
	ink_m = mix(ink_m, 1.0 - cut_line, shadow);
	float e = edge_at(screen_tex, SCREEN_UV, px, 2.0);
	ink_m = max(ink_m, step(0.2, e));
	vec3 col = mix(cream.rgb, ink.rgb, ink_m);
	COLOR = vec4(mix(orig, col, intensity), 1.0);
}
