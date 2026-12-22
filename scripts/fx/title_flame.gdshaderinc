// The blue fire, shared by the background and by the lantern drawn over the menu.
uniform sampler2D flame_tex : filter_linear, repeat_disable;
uniform sampler2D flame_clean : filter_linear, repeat_disable;
uniform sampler2D flame_mask : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec4 flame_box = vec4(230.0, 1180.0, 510.0, 1500.0);
uniform float t = 0.0;
uniform float gust = 0.0;

float flame_flick() {
	return 1.0 + 0.13 * sin(t * 4.1) + 0.10 * sin(t * 6.7 + 1.3) + 0.08 * sin(t * 11.3 + 0.6) + 0.08 * sin(t * 1.7);
}

// rgb = the fire's own light at p, a = where it may show
vec4 flame_at(vec2 p) {
	vec2 bs = flame_box.zw - flame_box.xy;
	vec2 b = p - flame_box.xy;
	if (b.x <= 0.0 || b.y <= 0.0 || b.x >= bs.x || b.y >= bs.y) {
		return vec4(0.0);
	}
	vec2 fm = texture(flame_mask, b / bs).rb;   // r: where the fire may show, b: inside the lantern's window
	if (fm.x <= 0.004) {
		return vec4(0.0);
	}
	float rise = mix(0.75, clamp((262.0 - b.y) / 48.0, 0.0, 1.0), step(0.02, fm.y));
	vec2 n1 = texture(noise_tex, vec2(p.x * 0.0085, p.y * 0.0062 + t * 0.42)).rg - 0.5;
	float sway = sin(t * 3.1 + b.y * 0.055) + 0.6 * sin(t * 5.3 - b.y * 0.09);
	vec2 d = vec2(n1.x * 30.0 + sway * 2.6 + gust * 7.0 * (1.0 + 0.5 * sin(t * 9.0)), n1.y * 34.0) * rise;
	vec3 fl = texture(flame_tex, (b + d) / bs).rgb * flame_flick() * mix(1.35, 1.08, step(0.02, fm.y));
	return vec4(fl, fm.x);
}
