shader_type canvas_item;
// Halftone panel BEHIND the blocks for the bare showcase layout: a 45-degree halftone dot screen over the whole
// block field (the 6x12 board, board_pos/board_size + padding), rounded on all corners. Drawn on a canvas layer
// below the 3D world (layer -5: above the animated backdrop at -10, behind the blocks and the sand), so the
// blocks are never touched and the top edge of the panel marks where the top of the board is.
uniform vec4 ink : source_color = vec4(0.055, 0.042, 0.034, 0.86);
uniform vec2 board_pos = vec2(120.0, 210.0);
uniform vec2 board_size = vec2(480.0, 960.0);
uniform float pad = 12.0;
uniform float feather = 16.0;
uniform float radius = 22.0;
uniform float cell = 10.0;
uniform float dot_max = 0.47;
uniform float dot_min = 0.30;

void fragment() {
	vec2 px = UV * vec2(720.0, 1280.0);
	// rounded rect mask over the block field (board + padding), soft feathered edges on all four sides
	vec2 lo = board_pos - vec2(pad);
	vec2 hi = board_pos + board_size + vec2(pad);
	vec2 c = clamp(px, lo + vec2(radius), hi - vec2(radius));
	float sd = length(px - c) - radius;
	float mask = 1.0 - smoothstep(-feather, 0.0, sd);
	// 45-degree halftone dots: bigger toward the board center, smaller at the edges
	vec2 q = mat2(vec2(0.70710678, 0.70710678), vec2(-0.70710678, 0.70710678)) * px / cell;
	vec2 f = fract(q) - 0.5;
	float d = length(f);
	vec2 n = (px - (board_pos + board_size * 0.5)) / (board_size * 0.5);
	float g = clamp(1.0 - dot(n, n) * 0.55, 0.0, 1.0);
	float r = mix(dot_min, dot_max, g);
	float aa = fwidth(d) * 1.15;
	float dot_a = 1.0 - smoothstep(r - aa, r + aa, d);
	COLOR = vec4(ink.rgb, ink.a * mask * dot_a);
}
