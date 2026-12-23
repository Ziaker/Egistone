shader_type spatial;
render_mode cull_disabled, unshaded, blend_mix, depth_draw_never;
// Soft matte unshaded overlay for the Blender-authored secondary dynamic FX of the 4 bases
// (foam surges, mist ribbons, lotus blossoms, ripple rings, silver dust gusts, quay joint foam).

uniform vec3 tint : source_color = vec3(1.0, 0.94, 0.80);
uniform float alpha = 0.72;
uniform float dusk = 0.0;
uniform float wind = 1.0;
// 0.0 = solid painted mesh (lotus blossoms & rings)
// 1.0 = soft oval feathered patch (Nile mist & foam collars, quay joint foam)
// 2.0 = wispy tapered streak (basalt silver dust gusts)
uniform float feather_mode = 0.0;
uniform float phase = 0.0;

void fragment() {
	vec3 col = mix(tint, tint * vec3(0.72, 0.70, 0.92), smoothstep(0.0, 1.0, dusk) * 0.50);
	float mask = 1.0;
	if (feather_mode > 0.5 && feather_mode < 1.5) {
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float wob = 0.09 * sin(p.x * 5.0 + phase) + 0.06 * cos(p.y * 4.0 - phase * 0.7);
		float r = length(p * vec2(1.0, 1.08)) + wob;
		mask = 1.0 - smoothstep(0.28, 0.96, r);
		mask *= mask;
	} else if (feather_mode >= 1.5) {
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float r2 = clamp(dot(p * vec2(1.0, 1.15), p * vec2(1.0, 1.15)), 0.0, 1.0);
		float wisp = 0.78 + 0.22 * sin(p.x * 7.0 - phase * 2.0);
		mask = pow(1.0 - r2, 1.65) * wisp;
	}
	ALBEDO = col;
	ALPHA = clamp(alpha * mask * mix(0.35, 1.0, wind), 0.0, 1.0);
}
