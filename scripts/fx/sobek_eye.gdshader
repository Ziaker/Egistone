// The eye of the crocodile in the frieze (Troca da Maré).
shader_type spatial;
render_mode unshaded;
varying vec3 o;

void vertex() { o = VERTEX; }

void fragment() {
	float r = length(o.xy);
	vec3 c = mix(vec3(0.659, 0.353, 0.071), vec3(0.949, 0.663, 0.227), 1.0 - smoothstep(0.05, 0.19, r));
	c = mix(c, vec3(0.078, 0.055, 0.047), 1.0 - smoothstep(0.036, 0.046, abs(o.x) + abs(o.y) * 0.20));
	c = mix(c, vec3(1.0, 0.953, 0.847), (1.0 - smoothstep(0.018, 0.026, length(o.xy - vec2(-0.06, 0.05)))) * 0.9);
	ALBEDO = pow(c, vec3(2.2));
}
