shader_type canvas_item;
render_mode unshaded;
// Anubis: the name burns in the black glass. Blue fire climbs the tablet, the strokes catch as it passes and stay as white-blue
// embers rimmed with gold; at the end they go out from the top and leave a little smoke.
#include "res://scripts/fx/wall_common.gdshaderinc"
uniform float dusk = 0.0;

void fragment() {
	vec2 px = UV * size, one = 1.0 / size;
	vec3 glass = texture(screen_tex, SCREEN_UV).rgb;
	float up = 1.0 - UV.y;                                             // 0 at the foot
	float tongue = 0.10 * vn(vec2(px.x * 0.11, px.y * 0.05 + t * 3.0)) + 0.06 * vn(vec2(px.x * 0.26, px.y * 0.12 + t * 5.0));
	float front = carve * 1.30 - 0.12;
	float caught = smoothstep(0.0, 0.05, front - up);
	float dying = smoothstep(0.0, 0.10, heal * 1.25 - UV.y + 0.10 * (vn(px * 0.12) - 0.5));
	float alive = caught * (1.0 - dying);

	float body = texture(mask, UV).r;
	float fat = blur(UV, 2.0 * one).r;
	float wide = blur(UV, 6.0 * one).r;
	float rim = clamp(smoothstep(0.08, 0.50, fat) - body, 0.0, 1.0);

	vec3 col = glass;
	// the tablet darkens behind the words so that they read by day and by night
	float calm = smoothstep(0.0, 0.10, UV.x) * smoothstep(1.0, 0.90, UV.x) * smoothstep(0.0, 0.05, UV.y) * smoothstep(1.0, 0.95, UV.y);
	col = mix(col, vec3(0.045, 0.040, 0.120), alive * calm * 0.72);
	// light of the letters inside the glass
	float breath = 0.90 + 0.10 * sin(t * 3.1 + px.y * 0.05);
	col += vec3(0.05, 0.30, 0.85) * wide * alive * breath * (0.25 + 0.55 * gold);
	col = mix(col, mix(vec3(0.05, 0.22, 0.75), vec3(0.80, 0.52, 0.18), gold), rim * alive * 0.85);
	float heat = vn(vec2(px.x * 0.16, px.y * 0.10 + t * 1.6));
	vec3 ember = mix(vec3(0.25, 0.72, 1.0), vec3(0.93, 0.99, 1.0), clamp(0.35 + 0.65 * gold + 0.25 * (heat - 0.5), 0.0, 1.0));
	col = mix(col, ember, smoothstep(0.30, 0.65, body) * alive);

	// the fire that writes: a ragged band that climbs with the front
	float h = front + tongue - up;
	float band = smoothstep(0.0, 0.04, h) * smoothstep(0.24, 0.04, h) * (1.0 - smoothstep(0.90, 1.0, carve)) * step(0.001, carve) * calm;
	vec3 fire = mix(vec3(0.10, 0.28, 0.95), vec3(0.35, 0.85, 1.0), smoothstep(0.02, 0.10, h));
	fire = mix(fire, vec3(0.92, 1.0, 1.0), smoothstep(0.10, 0.17, h) * 0.8);
	col = mix(col, fire, band * 0.85);

	// smoke of the dying strokes
	float edge = exp(-pow((heal * 1.25 - UV.y) / 0.07, 2.0)) * step(0.001, heal);
	col += vec3(0.20, 0.26, 0.42) * edge * vn(vec2(px.x * 0.10, px.y * 0.07 + t * 1.5)) * 0.5 * calm;
	col += vec3(0.35, 0.55, 0.85) * exp(-pow((px.x * 0.55 + px.y - glint * (size.y + 126.0)) / 15.0, 2.0)) * (0.12 + 0.5 * body) * alive;
	COLOR = vec4(col, show * calm);
}
