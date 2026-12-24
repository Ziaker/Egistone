shader_type canvas_item;
render_mode unshaded;
// Nilometro: a sheet of water runs down the blank stela, and where it has passed the name is carved. Then the letters fill
// with the river from the foot up. At the end they drain and the stone dries smooth.
#include "res://scripts/fx/wall_common.gdshaderinc"
uniform float dusk = 0.0;

void fragment() {
	vec2 px = UV * size, one = 1.0 / size;
	float front = carve * 1.16 - 0.06 + 0.035 * sin(px.x * 0.13 + t * 2.0) + 0.05 * (vn(vec2(px.x * 0.10, 3.0)) - 0.5);
	float passed = smoothstep(0.0, 0.012, front - UV.y);
	float sheet = passed * exp(-max(front - UV.y, 0.0) / 0.13) * (1.0 - smoothstep(0.9, 1.0, carve));
	float bend = (vn(vec2(px.x * 0.22, px.y * 0.05 - t * 3.0)) - 0.5) * sheet;
	vec3 rock = texture(screen_tex, SCREEN_UV + vec2(bend * 5.0, bend * 2.0) * SCREEN_PIXEL_SIZE).rgb;

	float gone = smoothstep(0.55, 1.0, heal);
	vec2 m = texture(mask, UV).rg;
	float cut = m.r * passed * (1.0 - gone);
	float up = blur(UV - vec2(1.3, 1.5) * one, 1.1 * one).r, dn = blur(UV + vec2(1.3, 1.5) * one, 1.1 * one).r;

	// the empty groove: dark on the side of the sun, bright on the far lip
	vec3 groove = rock * mix(0.52, 0.34, clamp(m.r - dn, 0.0, 1.0));
	vec3 col = rock;
	col = mix(col, col * vec3(0.80, 0.90, 0.90), passed * (1.0 - smoothstep(0.2, 0.9, heal)) * 0.55);     // wet stone
	col += vec3(0.30, 0.26, 0.18) * clamp(up - m.r, 0.0, 1.0) * passed * (1.0 - gone) * 0.8;
	col = mix(col, groove, cut);

	// the river in the letters
	float rise = 1.06 - gold * 1.14 + 0.010 * sin(px.x * 0.30 + t * 4.0);
	float drain = heal * 1.5;
	float wet = smoothstep(0.0, 0.015, UV.y - rise) * smoothstep(0.0, 0.03, UV.y - drain + 0.05);
	float ripple = vn(vec2(px.x * 0.20 + t * 0.7, px.y * 0.34 - t * 1.3));
	vec3 water = mix(vec3(0.02, 0.22, 0.30), vec3(0.03, 0.42, 0.50), 0.35 + 0.65 * ripple);
	water += vec3(0.25, 0.62, 0.60) * smoothstep(0.62, 0.86, ripple) * 0.55;
	water *= mix(1.0, 0.62, clamp(m.r - dn, 0.0, 1.0));
	water += vec3(0.20, 0.34, 0.32) * exp(-pow((px.x * 0.55 + px.y - glint * (size.y + 126.0)) / 15.0, 2.0));
	float night = smoothstep(0.35, 0.75, dusk);      // by night the river holds the moon and the letters shine
	water = mix(water, vec3(0.34, 0.90, 0.86) + vec3(0.40, 0.25, 0.20) * ripple, night * 0.92);
	col = mix(col, water, cut * wet);
	// the sheet itself and its foam
	col = mix(col, vec3(0.20, 0.62, 0.66), sheet * 0.45);
	col += vec3(0.65, 0.85, 0.80) * sheet * smoothstep(0.55, 0.85, vn(vec2(px.x * 0.45, px.y * 0.09 - t * 5.0))) * 0.45;
	col = mix(col, vec3(0.93, 0.98, 0.93), smoothstep(0.018, 0.0, abs(front - UV.y - 0.008)) * step(carve, 0.995) * step(0.001, carve) * 0.8);

	// the stela has a round head: nothing is drawn outside it
	vec2 p = px - vec2(size.x * 0.5, 0.0);
	float r = 38.0;
	vec2 k = vec2(abs(p.x) - (size.x * 0.5 - r - 1.0), r + 1.0 - px.y);
	float inside = (k.x > 0.0 && k.y > 0.0) ? 1.0 - smoothstep(r - 1.5, r, length(k)) : 1.0;
	COLOR = vec4(col, inside * show * (passed * (1.0 - smoothstep(0.92, 1.0, heal)) + (1.0 - passed) * smoothstep(0.02, 0.0, UV.y - front)));
}
