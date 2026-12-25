// The rim of Set's drum as a ring of sound (assets/art/set_fx/hoop.glb, a unit circle): it grows and keeps its section, then
// breaks along its own circle. Lit by the scene like the stones, with a little light of its own.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, shadows_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
instance uniform float radius : instance_index(0) = 1.0;
instance uniform float thick : instance_index(1) = 1.0;
instance uniform float gone : instance_index(2) = 0.0;
instance uniform float glow : instance_index(3) = 0.3;
instance uniform float wob : instance_index(4) = 0.0;
varying vec2 at;
varying float board_x;

void vertex() {
	float r = length(VERTEX.xy);
	vec2 d = VERTEX.xy / r;
	at = d;
	float a = atan(d.y, d.x);
	VERTEX.xy = d * (radius + (r - 1.0) * thick + wob * 0.05 * sin(a * 8.0 + TIME * 40.0));
	VERTEX.z = VERTEX.z * thick + wob * 0.06 * sin(a * 6.0 - TIME * 34.0);
	board_x = (MODEL_MATRIX * vec4(VERTEX, 1.0)).x;
}

void fragment() {
	vec3 c = texture(albedo_tex, vec2(UV.x, UV.y)).rgb;
	float n = texture(noise_tex, at * 0.55 + 0.5).r * 0.6 + texture(noise_tex, at * 1.7).r * 0.4;
	float wall = 1.0 - smoothstep(0.05, 0.50, min(board_x, 6.0 - board_x));      // it wears away before the rock at the sides
	float e = n - max(gone, wall) * 1.15 + 0.08;
	if (e < 0.0) {
		discard;
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
	EMISSION = c * glow + vec3(1.0, 0.72, 0.40) * (1.0 - smoothstep(0.0, 0.07, e)) * step(0.02, max(gone, wall)) * 0.18;
}
