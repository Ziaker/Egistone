// Blue fire of the boss curses (GDD §8.4): flames that leave the silhouette of a burning block or of a blue mummy, and the
// heads of the comets the boss throws. INSTANCE_CUSTOM: x seed, y power 0..1, z 1 = comet (round head at the foot). Three flat tones, like the inked HUD.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec4 cd;

void vertex() {
	cd = INSTANCE_CUSTOM;
}

void fragment() {
	float h = 1.0 - UV.y;                 // 0 foot of the fire, 1 tip
	float cx = UV.x * 2.0 - 1.0;
	// noise stretched upwards: narrow tongues that split and rise at two speeds
	float n1 = texture(noise_tex, vec2(UV.x * 0.95 + cd.x, UV.y * 0.26 + TIME * 0.62)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 2.10 - cd.x + n1 * 0.12, UV.y * 0.50 + TIME * 1.25)).r;
	float lick = (n1 * 0.62 + n2 * 0.38 - 0.5) * 2.4;
	float fire = 1.02 - h * 1.30 - cx * cx * 0.34 * (0.4 + h) + lick * (0.22 + 0.80 * h);
	// comet: a round head at the foot and a tail that thins out
	float foot = sqrt(clamp(1.0 - pow(1.0 - clamp(h / 0.30, 0.0, 1.0), 2.0), 0.0, 1.0));
	float w = max(0.02, foot * mix(0.78, 0.04, h));
	float comet = (1.0 - smoothstep(w * 0.30, w, abs(cx + lick * 0.22 * h))) * (1.30 - h * 0.85) + lick * 0.16;
	float f = mix(fire, comet, cd.z);
	f *= smoothstep(1.0, 0.84, abs(cx)) * smoothstep(1.0, 0.86, h);
	f -= (1.0 - cd.y) * 0.40;
	float outer = smoothstep(0.26, 0.31, f);
	float mid = smoothstep(0.52, 0.57, f);
	float core = smoothstep(0.88, 0.95, f);
	vec3 c = mix(vec3(0.012, 0.035, 0.24), vec3(0.02, 0.17, 0.80), mid);
	ALBEDO = mix(c, vec3(0.30, 0.74, 1.0), core);
	ALPHA = outer * mix(0.78, 0.95, mid);
}
