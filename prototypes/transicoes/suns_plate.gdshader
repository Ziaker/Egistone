shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/suns_common.gdshaderinc"

void fragment() {
	vec2 px = UV * size;
	vec2 p = px - centre;
	float d = length(p);
	// the ground between the dots spreads from the finger; rings of ink run ahead of it
	float du = ti - d / 2600.0;
	vec3 col = textureLod(tex_a, UV, 0.0).rgb;
	float ahead = smoothstep(-0.02 - 0.08 * smoothstep(0.0, 0.16, ti), 0.0, du);
	float rk = abs(fract(d / 11.0 - ti * 3.0) - 0.5);
	col = mix(col, ink_line, (1.0 - smoothstep(0.10 * ahead, 0.10 * ahead + 0.10, rk)) * ahead * 0.8);
	// a short trip keeps the light of the panel between the dots, so the screen never blinks; a long one goes to the night
	// the panel stays behind the suns as an engraving: a single line that winds out from the finger and swells in the shadows
	vec3 near = textureLod(tex_a, UV, 3.0 + px_lod()).rgb;
	vec3 wash = textureLod(tex_a, UV, 7.0 + px_lod()).rgb;
	float turn = abs(fract(d / 8.0 - atan(p.y, p.x) / 6.2831853) - 0.5);
	float half_w = 0.40 * smoothstep(0.92, 0.10, lum(near));
	float cut = 1.0 - smoothstep(half_w - 0.07, half_w + 0.07, turn);
	vec3 print = mix(wash * vec3(0.92, 0.76, 0.84), mix(ink_line, near * 0.55, 0.45), cut);
	vec3 deep = long_trip > 0.5 ? mix(print * vec3(0.50, 0.42, 0.52), ink_night * 0.8, smoothstep(0.1, 0.6, ti)) : print;
	col = mix(col, deep, smoothstep(0.03, 0.07, du));
	float open = 0.0;
	if (hole > 0.0) {
		float e = length(px - centre_out) + (vnoise(px * 0.02) - 0.5) * 10.0;
		float k = 1.0 - smoothstep(hole - 1.0, hole + 1.0, e);
		// halftone lip round the opening
		vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 9.0;
		float lip = smoothstep(hole + 90.0, hole, e);
		float dt = 1.0 - smoothstep(-0.08, 0.08, length(fract(q) - 0.5) - 0.76 * sqrt(lip));
		col = mix(col, textureLod(tex_b, UV, 0.0).rgb, dt * step(0.01, lip));
		open = k;
	}
	COLOR = vec4(col, (1.0 - open) * gust_keep(px));
}
