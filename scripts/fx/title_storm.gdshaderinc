// Set's sandstorm, shared by the painting (title_set.gdshader) and the menu ribbons (title_drum.gdshader), so that one and the
// same cloud crosses both. All positions in art px.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D dust_tex : filter_linear, repeat_enable;
uniform float t = 0.0;
uniform float travel = 0.0;                      // way of the wind, in screen widths
uniform float gust_age = 100.0;                  // seconds since the storm began
const vec3 DUST_DARK = vec3(0.60, 0.31, 0.18);
const vec3 DUST_LIGHT = vec3(0.96, 0.73, 0.45);

// One storm: a wall of rolling dust comes in from the right, fills the air and thins out behind. x how thick, y how lit.
vec2 storm(vec2 p, float ux, float speed, float size, float seed) {
	float go = travel * 900.0 * speed;
	vec2 q = p + vec2(go, -go * 0.22);
	q += vec2(9.0 * sin(q.y * 0.013 + t * 1.1), 9.0 * sin(q.x * 0.011 - t * 0.9));      // it boils as it runs
	vec2 n = texture(dust_tex, q / (vec2(900.0, 780.0) * size) + seed).rg;
	float edge = (n.g - 0.5) * 0.9 + (n.r - 0.5) * 0.28;
	float come = gust_age * 0.95 - (1.0 - ux) - 0.12 + edge;
	float gone = (gust_age - 3.0) * 0.72 - (1.0 - ux) + edge * 1.1;
	return vec2(smoothstep(0.0, 0.11, come) * (1.0 - smoothstep(0.0, 0.42, gone)), n.r);
}

// long thin threads of sand inside it
float threads(vec2 p) {
	vec2 q = vec2(dot(p, vec2(-0.958, 0.287)), dot(p, vec2(0.287, 0.958)));
	q.y += 14.0 * sin(q.x * 0.006 + t * 0.8);
	float f = texture(noise_tex, vec2((q.x - travel * 1900.0) / 1500.0, q.y / 74.0)).b;
	return smoothstep(0.55, 0.78, f);
}
