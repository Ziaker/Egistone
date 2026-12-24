shader_type canvas_item;
// The night-blue halftone of the top of the screen (the same grid as the HUD band in game_3d.gd) reaching further down.
uniform vec4 ink : source_color = vec4(0.067, 0.161, 0.22, 1.0);
uniform vec2 box = vec2(720.0, 600.0);
uniform float reach = 230.0;
uniform float cell = 9.0;
uniform vec2 clip_x = vec2(-1.0, 9999.0);

void fragment() {
	vec2 px = UV * box;
	float g = pow(1.0 - clamp(px.y / reach, 0.0, 1.0), 0.8);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / cell;
	float d = length(fract(q) - 0.5);
	float r = 0.8 * sqrt(g);
	float aa = fwidth(d) * 1.2;
	COLOR = vec4(ink.rgb, ink.a * 0.97 * (1.0 - smoothstep(r - aa, r + aa, d)) * step(0.001, g));
}
