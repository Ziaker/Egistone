shader_type spatial;
render_mode cull_disabled, unshaded;
// 04 Terra Vermelha: heads and jaws of the two ant lions. The mesh holds the raised pose; outside its instant (frames 31
// and 89) the strike squashes it into the bottom of the pit, with the wind-up, the flick and the recoil of the armature.
// UV.x = pigment (0..5), UV.y = pit (0 left, 1 right), UV2.x = how far this vertex closes with the bite.

#include "res://scripts/fx/base_revisao.gdshaderinc"

uniform float wind = 1.0;
uniform float dusk = 0.0;
uniform float use_manual_t = 0.0;
uniform float manual_t = 0.0;

// Pigments of the reviewed Blender materials (C_<sRGB hex>), already linear.
const vec3 C_342239 = vec3(0.03434, 0.01600, 0.04092);
const vec3 C_bc5b39 = vec3(0.50289, 0.10462, 0.04092);
const vec3 C_231a31 = vec3(0.01681, 0.01033, 0.03071);
const vec3 C_ffca73 = vec3(1.00000, 0.59062, 0.17144);
const vec3 C_e08848 = vec3(0.74540, 0.24620, 0.06480);
const vec3 C_834034 = vec3(0.22697, 0.05127, 0.03434);

varying float v_mat;
varying vec3 v_bn;

void vertex() {
	float sec = mix(TIME * wind, manual_t, use_manual_t);
	float t = mod(sec, BASE_PERIOD) * (BASE_TAU / BASE_PERIOD);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float side = step(0.5, UV.y);
	float f = mix(PIT_L.w, PIT_R.w, side);
	float s = strike_at(t, f);
	w.x -= UV2.x * bell(t, f + 0.15708, 0.18);
	w.y -= max(0.0, w.y + 11.951) * 0.91 * (1.0 - s);
	w += vec3(0.018 * s * (1.0 - 2.0 * side), 0.179 * s + 0.025 * bell(t, f - 0.5, 0.24), -0.042 * sin(t - f) * s);
	w.y = min(w.y, BASE_SEAM_Y);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_bn = vec3(n.x, -n.z, n.y);
	v_mat = UV.x;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec3 c = C_342239;
	if (v_mat > 4.5) {
		c = C_bc5b39;
	} else if (v_mat > 3.5) {
		c = C_231a31;
	} else if (v_mat > 2.5) {
		c = C_ffca73;
	} else if (v_mat > 1.5) {
		c = C_e08848;
	} else if (v_mat > 0.5) {
		c = C_834034;
	}
	c *= rev_light(normalize(v_bn));
	ALBEDO = mix(c, c * vec3(0.74, 0.66, 0.95), smoothstep(0.0, 1.0, dusk) * 0.52);
}
