shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/desert_common.gdshaderinc"
uniform float rooted = 0.0;
// The photographed monument between the far dunes and the near ones: it comes up through the sand, which runs off it.

void fragment() {
	vec2 px = UV * size;
	float down = (1.0 - rise) * (photo_box.w * 2.0 + 60.0) + leave * (photo_box.w * 2.0 + 60.0);
	vec2 at = px - vec2(0.0, down);
	vec4 ph = photo_px(at, 0.0);
	float top = at.y - photo_box.y + photo_box.w;
	// contact shadow and warm light bounced by the sand
	vec3 col = ph.rgb * mix(vec3(1.0), mix(ink_line, sand_mid, 0.55) * 1.5, 0.55 * smoothstep(foot - 150.0, foot + 10.0, px.y));
	// sand still lying on it: a sheet that slides down and breaks into threads
	float wash = card_t * 620.0 - 120.0 - leave * 900.0;
	float thread = vnoise(vec2(at.x * 0.16, at.y * 0.006 - clock * 3.4));
	float fine = vnoise(vec2(at.x * 0.55, at.y * 0.02 - clock * 7.0));
	float left = 1.0 - smoothstep(-90.0, 260.0, wash - top + (thread - 0.5) * 420.0);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 7.0;
	float dt = length(fract(q) - 0.5);
	float on = 1.0 - smoothstep(-0.08, 0.08, dt - 0.80 * sqrt(clamp(left * (0.55 + fine * 0.9), 0.0, 1.0)));
	vec3 sand = mix(sand_lit, sand_mid, 1.0 - smoothstep(-0.10, 0.10, dt - 0.74 * sqrt(clamp(0.95 - lum(ph.rgb) * 1.3 + (fine - 0.5) * 0.5, 0.0, 1.0))));
	sand = mix(sand, sand_hot, smoothstep(0.60, 0.80, thread) * 0.7);
	col = mix(col, sand, on);
	// the sand that came with the photograph thins out in dots
	float low = smoothstep(photo_box.y, photo_box.y + photo_box.w * 0.3, at.y);
	float a = mix(ph.a, ph.a > 0.985 ? 1.0 : 1.0 - smoothstep(-0.09, 0.09, dt - 0.80 * sqrt(ph.a)), low * rooted);
	// dust thrown up at the foot, in dots
	float stir = smoothstep(0.0, 0.12, rise) * (1.0 - smoothstep(0.78, 1.0, rise)) + smoothstep(0.0, 0.15, leave) * (1.0 - leave);
	vec2 d = (px - vec2(photo_box.x, foot - 18.0)) / vec2(photo_box.z * 1.35, 105.0);
	float puff = clamp((1.0 - length(d)) * 1.5, 0.0, 1.0) * (0.45 + fbm(px * 0.016 + vec2(0.0, clock * 1.5))) * stir;
	float cloud = 1.0 - smoothstep(-0.08, 0.08, dt - 0.76 * sqrt(clamp(puff, 0.0, 1.0)));
	col = mix(col, mix(sand_hot, sand_lit, smoothstep(0.2, 0.8, d.y + 0.5)), cloud * step(0.02, puff));
	a = max(a, cloud * step(0.02, puff));
	COLOR = vec4(col, a * gust_keep(px));
}
