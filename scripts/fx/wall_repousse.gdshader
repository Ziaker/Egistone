shader_type canvas_item;
render_mode unshaded;
// Naos: the name is pressed out of the gold leaf from behind, then lapis is laid inside its raised rims. At the end the leaf
// springs back flat.
#include "res://scripts/fx/wall_common.gdshaderinc"
uniform float dusk = 0.0;

void fragment() {
	vec2 px = UV * size, one = 1.0 / size;
	vec3 leaf = texture(screen_tex, SCREEN_UV).rgb;
	// it comes out in blows, from the middle outwards
	float far = length((UV - 0.5) * vec2(0.7, 1.0)) * 1.5;
	float blows = floor(carve * 6.0 + 0.001) / 6.0 + smoothstep(0.0, 0.35, fract(carve * 6.0)) / 6.0;
	float lift = clamp((min(blows, 1.0) * 1.7 - far) * 2.2, 0.0, 1.0) * (1.0 - smoothstep(0.35, 1.0, heal));

	float body = texture(mask, UV).r;
	float fat = blur(UV, 2.1 * one).r;                         // the rim stands around the letter
	float up = blur(UV - vec2(1.8, 2.1) * one, 1.7 * one).r, dn = blur(UV + vec2(1.8, 2.1) * one, 1.7 * one).r;
	float rim = clamp(smoothstep(0.06, 0.45, fat) - body, 0.0, 1.0);

	vec3 col = leaf;
	col *= 1.0 - 0.42 * lift * clamp(up - fat * 0.6, 0.0, 1.0);                    // its shadow on the leaf
	vec3 g = mix(vec3(0.88, 0.55, 0.15), vec3(1.0, 0.84, 0.42), 0.4 + 0.6 * vn(px * vec2(0.05, 0.12)));
	g += vec3(0.42, 0.36, 0.22) * clamp(dn - up, 0.0, 1.0) * 1.6 - vec3(0.45, 0.36, 0.20) * clamp(up - dn, 0.0, 1.0) * 1.4;
	float night = smoothstep(0.35, 0.75, dusk);
	g = mix(g, vec3(0.13, 0.08, 0.07), night * 0.85 * clamp(rim * 1.4, 0.0, 1.0));      // by night the rim is the shade around the letter
	g = mix(g, g * 0.55, night * body);
	col = mix(col, g, clamp(rim + body, 0.0, 1.0) * lift);

	// lapis laid stroke by stroke, left to right
	float laid = smoothstep(0.0, 0.05, gold * 1.12 - UV.x - 0.05 * (vn(px * 0.3) - 0.5)) * (1.0 - smoothstep(0.0, 0.45, heal));
	vec3 lapis = mix(vec3(0.055, 0.100, 0.340), vec3(0.120, 0.215, 0.560), fbm(px * 0.16));
	lapis += vec3(0.30, 0.36, 0.55) * clamp(body - up, 0.0, 1.0) * 0.7;
	lapis = mix(lapis, vec3(1.0, 0.86, 0.50), night * 0.92);                       // by night the letters are left as bright gold
	col = mix(col, lapis, smoothstep(0.35, 0.65, body) * laid * lift);

	float sw = exp(-pow((px.x * 0.55 + px.y - glint * (size.y + 126.0)) / 16.0, 2.0));
	col += vec3(0.70, 0.55, 0.28) * sw * (0.35 + 0.65 * clamp(rim * lift, 0.0, 1.0));
	// the leaf shivers with light at every blow
	float hit = (1.0 - smoothstep(0.0, 0.5, fract(carve * 6.0))) * step(0.001, carve) * step(carve, 0.999);
	col += leaf * hit * 0.30 * exp(-far * 1.6);
	COLOR = vec4(col, show);
}
