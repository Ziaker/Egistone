// Linen of Anubis's second curse (GDD §8.4): two bands bound across a row, one segment per block. The bands are drawn in
// world x, so neighbour segments join into one cloth and come apart when a block falls. The symbol stays visible between
// them. INSTANCE_CUSTOM: x = world x of the front (it winds from right to left), y = 0..1 tearing, z = seed, w = tug 0..1.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec4 cd;
varying float wx;

void vertex() {
	cd = INSTANCE_CUSTOM;
	wx = (MODEL_MATRIX * vec4(VERTEX, 1.0)).x;
}

// xy = cloth mask, position across the band (-1..1)
vec2 band(float y, float yc, float half_w, float seed) {
	float fray = (texture(noise_tex, vec2(wx * 0.9 + seed, seed * 3.1)).r - 0.5) * 0.070;
	float d = (y - yc) / (half_w + fray);
	return vec2(1.0 - smoothstep(0.93, 1.0, abs(d)), d);
}

void fragment() {
	float y = 0.5 - UV.y;
	float tug = cd.w * 0.05 * sin(TIME * 60.0 + wx * 5.0);
	vec2 a = band(y, 0.290 + 0.026 * sin(wx * 2.1 + cd.z) + tug, 0.135, cd.z);
	vec2 b = band(y, -0.280 + 0.030 * sin(wx * 1.7 + cd.z * 2.0 + 1.5) - tug, 0.150, cd.z + 4.0);
	vec2 m = a.x > b.x ? a : b;
	float weave = 0.5 + 0.5 * sin(wx * 95.0 + m.y * 5.0);
	float fold = texture(noise_tex, vec2(wx * 0.35 + cd.z, m.y * 0.12)).r;
	// a flat bandage wound in overlapping turns: each turn casts a slanted shadow on the one before it (linear values, no bloom)
	float turn = fract(wx * 0.85 + m.y * 0.22 + cd.z);
	float lap = smoothstep(0.0, 0.10, turn) * (1.0 - 0.30 * smoothstep(0.62, 1.0, turn));
	float thread = texture(noise_tex, vec2(wx * 0.25, m.y * 1.6 + cd.z)).r;
	vec3 linen = mix(vec3(0.17, 0.115, 0.070), vec3(0.62, 0.50, 0.33), clamp(1.0 - m.y * m.y * 0.55, 0.0, 1.0));
	linen *= mix(0.40, 1.0, lap) * (0.90 + 0.10 * weave) * (0.72 + 0.56 * thread) * (0.80 + 0.45 * fold);
	linen = mix(linen, vec3(0.022, 0.013, 0.013), smoothstep(0.84, 0.92, abs(m.y)));   // ink contour
	// the front of the cloth and the tearing edge smoulder in the boss's blue
	float lead = smoothstep(0.45, 0.0, wx - cd.x) * step(0.001, cd.x + 0.4);
	linen = mix(linen, vec3(0.30, 0.70, 1.0), lead * 0.75);
	float n = texture(noise_tex, vec2(wx * 0.8, y * 0.8 + cd.z)).r;
	float eat = cd.y * 1.3 - 0.15;
	float burn = smoothstep(eat + 0.14, eat, n) * step(0.001, cd.y);
	linen = mix(linen, vec3(0.20, 0.55, 1.0), burn);
	ALBEDO = linen;
	ALPHA = m.x * step(cd.x, wx) * (1.0 - step(n, eat) * step(0.001, cd.y));
}
