shader_type canvas_item;
render_mode unshaded;
// Papyrus column: the name is painted on the bare shaft, between bands in the column's own red, blue and ochre. A brush
// goes back and forth down the shaft; at the end the paint flakes off.
#include "wall_common.gdshaderinc"

const vec3 RED = vec3(0.74, 0.20, 0.12);
const vec3 BLUE = vec3(0.10, 0.25, 0.36);
const vec3 OCHRE = vec3(0.90, 0.64, 0.22);

void fragment() {
	vec2 px = UV * size, one = 1.0 / size;
	vec3 rock = texture(screen_tex, SCREEN_UV).rgb;
	vec2 wob = (vec2(vn(px * 0.13), vn(px * 0.13 + 9.0)) - 0.5) * 2.2;      // a hand, not a ruler
	vec2 m = texture(mask, UV + wob * 0.45 * one).rg;

	// what is painted here
	float y = px.y + wob.y + 2.6 * (1.0 - pow(abs(UV.x - 0.5) * 2.0, 2.0));  // the bands follow the round shaft
	float d = min(y, size.y - y + 2.6);
	vec4 paint = vec4(0.0);
	paint = d < 6.0 ? vec4(RED, 1.0) : paint;
	paint = d >= 7.5 && d < 13.5 ? vec4(BLUE, 1.0) : paint;
	paint = d >= 15.0 && d < 18.5 ? vec4(OCHRE, 1.0) : paint;
	float wash = smoothstep(21.0, 23.0, d) * 0.62;                            // a pale ground under the words
	paint = d > 21.0 ? vec4(vec3(1.0, 0.93, 0.76), wash) : paint;
	vec3 word = UV.y < split ? RED : BLUE * 0.72;
	paint = mix(paint, vec4(word, 1.0), m.r);

	// the brush: rows about as tall as itself, one to the right, one to the left
	const float ROW = 21.0;
	float rows = size.y / ROW;
	float row = floor(px.y / ROW);
	float along = mod(row, 2.0) < 0.5 ? UV.x : 1.0 - UV.x;
	float bristle = 0.16 * (vn(vec2(px.y * 1.1, row * 7.0)) - 0.5) + 0.05 * (vn(px * 0.5) - 0.5);
	float head = carve * (rows + 0.6) - row - along + bristle;
	float laid = smoothstep(0.0, 0.05, head);
	float wet = laid * (1.0 - smoothstep(0.0, 1.6, head)) * (1.0 - smoothstep(0.6, 1.0, gold));
	float dry = 0.80 + 0.32 * vn(vec2(px.x * 0.09, px.y * 1.5));              // streaks of the bristles
	float worn = smoothstep(0.10, 0.30, fbm(px * 0.35 + 3.0));                // tiny gaps, as in the old bands

	// flakes
	float cell = fbm(px * 0.17) * 0.75 + 0.25 * hash(floor(px / 5.0 + wob));
	float gone = smoothstep(-0.02, 0.02, heal * 1.25 - cell - 0.10);
	float lift = (1.0 - gone) * smoothstep(0.0, 0.08, heal * 1.25 - cell + 0.02) * step(0.001, heal);

	float shade = dot(rock, vec3(0.3, 0.59, 0.11)) / 0.66;                    // the stems still model it
	vec3 col = paint.rgb * dry * mix(0.55, 1.08, clamp(shade, 0.0, 1.1));
	col = mix(col, col * 0.70, wet) + vec3(0.30, 0.28, 0.24) * wet * smoothstep(0.55, 0.9, vn(px * vec2(0.10, 0.5)));
	col += vec3(0.22, 0.17, 0.09) * exp(-pow((px.x * 0.55 + px.y - glint * (size.y + 126.0)) / 17.0, 2.0));
	col = mix(col, vec3(1.0, 0.94, 0.80), lift * 0.55);
	float a = paint.a * laid * mix(0.72, 1.0, worn) * (1.0 - gone);
	COLOR = vec4(col, a * show);
}
