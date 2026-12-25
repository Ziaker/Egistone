// Break 2: the paint of the block as loose grains on its bare hide. UV = where the grain was on the face, UV2 and CUSTOM0.xy = where
// it stands in the first and in the second figure (the still lines of a beaten skin), CUSTOM0.zw = its own chance.
shader_type spatial;
render_mode cull_back, shadows_disabled;

uniform vec3 tone_a : source_color = vec3(0.5);
uniform vec3 tone_b : source_color = vec3(0.3);
instance uniform float t : instance_index(0) = 0.0;      // seconds since the block came loose
varying vec3 tone;

float settle(float x) {                                   // arrives and shakes a little
	return 1.0 - exp(-x * 9.0) * cos(x * 16.0);
}

void vertex() {
	vec2 h = CUSTOM0.zw;
	float t1 = max(0.0, t - 0.02 - h.x * 0.03);
	float t2 = max(0.0, t - 0.25 - h.y * 0.03);
	vec2 p = mix(UV * 0.80, UV2, settle(t1 * 1.8) * step(0.0001, t1));
	p = mix(p, CUSTOM0.xy, settle(t2 * 1.8) * step(0.0001, t2));
	float hop = 4.0 * max(0.0, t1 * 8.0 * (1.0 - t1 * 8.0)) * (0.35 + 0.65 * h.y) + 4.0 * max(0.0, t2 * 8.0 * (1.0 - t2 * 8.0)) * (0.35 + 0.65 * h.x);
	p += vec2(0.006 * sin(t * 95.0 + h.x * 40.0), 0.006 * cos(t * 88.0 + h.y * 40.0));
	float fall = max(0.0, t - 0.46);
	p += normalize(p + vec2(0.001)) * fall * (1.0 + 1.4 * h.y);
	p.y -= fall * fall * 5.0;
	float s = (0.80 + 0.45 * h.y) * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.50, 0.60, t));
	float turn = h.x * 6.28;
	mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	VERTEX = vec3(spin * VERTEX.xy * s + p, VERTEX.z * s + 0.225 + hop * 0.35);
	NORMAL.xy = spin * NORMAL.xy;
	tone = mix(tone_a, tone_b, step(0.62, h.x));
}

void fragment() {
	ALBEDO = tone;
	ROUGHNESS = 1.0;
	EMISSION = tone * 0.22;
}
