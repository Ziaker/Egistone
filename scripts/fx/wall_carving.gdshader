shader_type canvas_item;
render_mode unshaded;
// Rock wall: the name is chiselled in and gold runs into the cut (the look the creator picked). The stone is whatever is on the screen behind
// the plate, so the cut takes the colour, light and hour of any pillar; the gold that runs in is always the same.
#include "wall_common.gdshaderinc"

void fragment() {
	vec2 px = UV * size, one = 1.0 / size;
	float n = fbm(px * 0.11);
	float grain = vn(px * 0.9);
	// the chisel works its way down, the sand closes it from the top
	float open = smoothstep(0.0, 0.05, carve * 1.35 - UV.y - 0.30 * n);
	open *= 1.0 - smoothstep(0.0, 0.10, heal * 1.5 - UV.y * 0.75 - 0.5 * n);
	vec2 chip = (vec2(vn(px * 0.22), vn(px * 0.22 + 11.0)) - 0.5) * 3.4 * one;
	vec2 m = vec2(texture(mask, UV).r, texture(mask, UV + chip).g);
	float deep = blur(UV + chip - vec2(5.0, 7.0) * one, 4.5 * one).g;
	float stroke = vn(vec2(px.x * 0.75 + px.y * 0.38, px.y * 0.10 - px.x * 0.05));
	vec2 up = blur(UV - vec2(2.2, 2.6) * one, 1.6 * one), dn = blur(UV + vec2(2.2, 2.6) * one, 1.6 * one);
	vec3 rock = texture(screen_tex, SCREEN_UV).rgb;
	// the pillar's own colour under its paint and joints: a wide average, brought to the same depth on pale and dark stone
	vec3 own = vec3(0.0);
	for (int k = 0; k < 10; k++) {
		float a = float(k) * 2.399963;
		own += texture(screen_tex, SCREEN_UV + vec2(cos(a), sin(a)) * (6.0 + 3.6 * float(k)) * SCREEN_PIXEL_SIZE).rgb;
	}
	own /= 10.0;
	vec3 flat_rock = own * (0.34 / max(dot(own, vec3(0.3, 0.59, 0.11)), 0.05));
	flat_rock = mix(flat_rock, vec3(0.60, 0.245, 0.150), 0.18) * (0.86 + 0.22 * n + 0.10 * grain);
	float niche = m.g * open;
	// recessed niche: dark at the top-left lip, lit at the bottom-right lip
	float lip = m.g - up.g, sill = m.g - dn.g;
	vec3 floor_rock = flat_rock * vec3(0.52, 0.47, 0.48) * (0.72 + 0.50 * stroke) + flat_rock * 0.16 * smoothstep(0.62, 0.86, stroke);
	floor_rock *= mix(0.42, 1.0, deep);
	vec3 col = mix(rock, floor_rock, niche);
	col *= 1.0 - 0.75 * clamp(lip, 0.0, 1.0) * open;
	col += (flat_rock * 0.9 + 0.12) * clamp(sill, 0.0, 1.0) * open * 0.8;
	// engraved lines, then the metal that ran into them
	float line = m.r * open;
	float cut_dark = clamp(m.r - up.r, 0.0, 1.0), cut_lit = clamp(m.r - dn.r, 0.0, 1.0);
	col = mix(col, flat_rock * 0.24, line);
	float run = gold * 1.45 - UV.y - 0.26 * vn(vec2(px.x * 0.16, 3.0));
	float metal = line * smoothstep(0.0, 0.03, run);
	vec3 g = gild(px, cut_dark, cut_lit);
	g = mix(g, vec3(1.0, 0.93, 0.62) * 1.35, 1.0 - smoothstep(0.0, 0.16, run));   // hot leading edge
	col = mix(col, g, metal);
	COLOR = vec4(col, smoothstep(0.02, 0.5, niche) * show);
}
