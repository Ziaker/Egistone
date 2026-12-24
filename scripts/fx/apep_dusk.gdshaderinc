// The night-blue halftone of the top of the screen (the same grid as the HUD band in game_3d.gd), `reach` px long: how much of it covers a point.
float dusk(vec2 px, float reach) {
	float g = pow(1.0 - clamp(px.y / reach, 0.0, 1.0), 0.8);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 9.0;
	float d = length(fract(q) - 0.5);
	float r = 0.8 * sqrt(g);
	float aa = fwidth(d) * 1.2;
	return 0.97 * (1.0 - smoothstep(r - aa, r + aa, d)) * step(0.001, g);
}
