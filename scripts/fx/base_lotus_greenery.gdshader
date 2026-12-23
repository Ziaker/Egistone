shader_type spatial;
render_mode cull_disabled, unshaded;
// 02 Lótus e juncos — outer lotus leaves and swaying reeds driven in GPU vertex shader.
// UV.x = material index / 4.0, UV.y = is_reed (0 leaf, 1 reed); UV2.x = phase / TAU, UV2.y = reed height d (0..1).

#include "res://scripts/fx/base_surface.gdshaderinc"

uniform float wind = 1.0;
uniform float dusk = 0.0;
uniform float use_manual_t = 0.0;
uniform float manual_t = 0.0;

varying float v_mat;
varying float v_zb;

void vertex() {
	float sec = mix(TIME * wind, manual_t, use_manual_t);
	float t = mod(sec, BASE_PERIOD) * (BASE_TAU / BASE_PERIOD);
	float ang = UV2.x * BASE_TAU;
	float is_reed = UV.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float xb = w.x;
	float yb = -w.z;
	float zb = w.y;

	if (is_reed > 0.5) {
		float d = UV2.y;
		xb += d * d * 0.09 * sin(t + ang);
		yb += 0.08 * d * (cos(ang + t) - cos(ang));
		zb += 0.029 * d * (sin(ang + t) - sin(ang));
	} else {
		xb += 0.033 * (sin(t + ang) - sin(ang));
		yb += 0.04 * (cos(t + ang) - cos(ang));
		float z0 = bs_height(2, w.x, -w.z, 0.0);
		float zt = bs_height(2, xb, yb, t);
		zb += (zt - z0) + 0.008 * sin(t + ang);
	}
	// Hard clamp outside columns at Blender Z <= -11.335
	zb = min(zb, -11.335);
	vec3 nw = vec3(xb, zb, -yb);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(nw, 1.0)).xyz;
	v_mat = UV.x * 4.0;
	v_zb = zb;
}

void fragment() {
	vec3 h0 = bs_linear_from_srgb(vec3(0x60, 0x9e, 0x52) / 255.0);
	vec3 h1 = bs_linear_from_srgb(vec3(0xca, 0xba, 0x62) / 255.0);
	vec3 h2 = bs_linear_from_srgb(vec3(0x47, 0x89, 0x51) / 255.0);
	vec3 h3 = bs_linear_from_srgb(vec3(0xdd, 0xae, 0x56) / 255.0);
	vec3 base = h0;
	if (v_mat > 2.5) {
		base = h3;
	} else if (v_mat > 1.5) {
		base = h2;
	} else if (v_mat > 0.5) {
		base = h1;
	}
	vec3 tip = bs_linear_from_srgb(vec3(0xc4, 0xd6, 0x68) / 255.0);
	vec3 sub = bs_linear_from_srgb(vec3(0x21, 0x4a, 0x50) / 255.0);
	vec3 c = mix(base, tip, bs_ramp(-11.55, -11.36, v_zb) * 0.76);
	c = mix(c, sub, bs_ramp(-11.51, -11.565, v_zb));
	c = mix(c, c * vec3(0.72, 0.68, 0.88), smoothstep(0.0, 1.0, dusk) * 0.55);
	ALBEDO = c;
}
