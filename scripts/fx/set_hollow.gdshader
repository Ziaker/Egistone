// The inside of a block that opens as a drum (breaks 1 and 6): wooden walls, darker towards the bottom.
shader_type spatial;
render_mode cull_back, shadows_disabled;

uniform vec3 own : source_color = vec3(0.5);
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float m = max(abs(at.x), abs(at.y));
	float r = mix(m, length(at.xy) * 0.86, 0.5);
	vec3 wood = mix(vec3(0.169, 0.047, 0.033), own * 0.45, 0.35);                 // #723d33 and a little of the block
	vec3 c = mix(vec3(0.016, 0.005, 0.006), wood, smoothstep(0.10, 0.46, r));
	c *= 1.0 - 0.45 * smoothstep(-0.10, 0.45, at.y);                               // the upper edge throws its shadow in
	c = mix(c, vec3(0.90, 0.60, 0.36), smoothstep(0.395, 0.405, m) * (1.0 - smoothstep(0.425, 0.435, m)) * 0.55);   // the hoop that held the hide
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * 0.25;
}
