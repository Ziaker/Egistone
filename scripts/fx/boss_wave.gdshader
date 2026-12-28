shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// A round wave of light that comes down the well from the portrait, one per drum of the boss notice (scripts/ui/boss_notice.gd).
// `ages`: how far each of the five waves went (0..1; outside of it there is none).

uniform vec2 origin;                       // of the quad, in the 720 x 1280 layout
uniform vec2 size;
uniform vec2 centre = vec2(360.0, 90.0);
uniform float ages[5];
uniform float glow = 0.0;                  // reduced motion: the whole well breathes instead

void fragment() {
	float d = distance(origin + UV * size, centre);
	vec3 lit = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float v = ages[i];
		if (v <= 0.0 || v >= 1.0) { continue; }
		float r = mix(60.0, 1190.0, 1.0 - pow(1.0 - v, 1.4));
		float back = max(0.0, r - 230.0);
		float k = (d - back) / (r + 30.0 - back);
		if (k <= 0.0 || k >= 1.0) { continue; }
		vec4 a = mix(vec4(0.635, 0.188, 0.122, 0.0), vec4(0.886, 0.376, 0.204, 0.40), smoothstep(0.0, 0.6, k));
		a = mix(a, vec4(1.0, 0.745, 0.392, 0.72), clamp((k - 0.6) / 0.26, 0.0, 1.0));
		a.a *= 1.0 - clamp((k - 0.86) / 0.14, 0.0, 1.0);
		vec3 c = a.rgb * a.a * (0.8 + 0.05 * float(i));
		lit = lit + c - lit * c;
	}
	lit += vec3(1.0, 0.62, 0.30) * glow;
	lit *= 1.0 - smoothstep(1055.0, 1122.0, origin.y + UV.y * size.y);      // nothing ever falls on the dunes
	COLOR = vec4(lit, dot(lit, vec3(0.3, 0.45, 0.25)));      // close to a screen blend
}
