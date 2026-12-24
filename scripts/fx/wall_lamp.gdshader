shader_type canvas_item;
render_mode unshaded;
// Canopos: a wick is lit behind the alabaster. The name was painted on the inner face, so it only shows while the light burns,
// as on the calcite lamp of Tutankhamun. It comes through soft, then sharp; at the end the lamp dies down.
#include "res://scripts/fx/wall_common.gdshaderinc"

void fragment() {
	vec2 px = UV * size, one = 1.0 / size;
	vec3 stone = texture(screen_tex, SCREEN_UV).rgb;
	float burn = smoothstep(0.0, 1.0, carve) * (1.0 - smoothstep(0.15, 1.0, heal));
	float fl = 0.93 + 0.05 * sin(t * 7.3) * sin(t * 4.1 + 1.0) + 0.02 * sin(t * 17.0);
	// light spreads from the wick at the foot
	vec2 w = (UV - vec2(0.5, 0.86)) * vec2(0.80, 1.0);
	float reach = burn * 1.55;
	float light = smoothstep(reach + 0.02, reach - 0.55, length(w)) * burn * fl;
	float vein = fbm(vec2(px.x * 0.035 + 0.8 * fbm(px * 0.03), px.y * 0.075));
	vec3 warm = mix(vec3(1.0, 0.70, 0.32), vec3(1.0, 0.90, 0.64), smoothstep(0.75, 0.0, length(w)));
	warm = mix(warm, warm * vec3(0.94, 0.78, 0.55), smoothstep(0.42, 0.62, vein) * 0.55);
	vec3 col = mix(stone, warm, light * 0.88);

	// the paint behind the stone
	float soft = mix(5.5, 0.35, smoothstep(0.0, 1.0, gold)) + 4.0 * smoothstep(0.2, 0.9, heal);
	float m = blur(UV, soft * one).r;
	m = mix(m * 1.15, smoothstep(0.22, 0.62, m), smoothstep(0.2, 1.0, gold));
	float seen = m * smoothstep(0.10, 0.70, light) * mix(0.55, 1.0, gold);
	vec3 paint = UV.y < split ? vec3(0.60, 0.10, 0.05) : vec3(0.13, 0.09, 0.30);
	col = mix(col, paint, seen * 0.94);
	col += vec3(0.55, 0.34, 0.12) * light * exp(-dot(w, w) * 26.0) * 0.45 * (1.0 - seen);
	col += vec3(0.35, 0.26, 0.12) * exp(-pow((px.x * 0.55 + px.y - glint * (size.y + 126.0)) / 22.0, 2.0)) * light * (1.0 - seen);

	// the plaque's round corners
	vec2 q = abs(px - size * 0.5) - size * 0.5 + 7.0;
	float inside = 1.0 - smoothstep(6.0, 7.5, length(max(q, 0.0)));
	COLOR = vec4(col, inside * show * smoothstep(0.0, 0.03, burn));
}
