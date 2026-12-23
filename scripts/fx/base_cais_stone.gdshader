shader_type spatial;
render_mode cull_back, unshaded;
// 05 Cais de pedra — rigid worn sandstone slabs (NEVER deformed) with rising/receding tide wetness.
// UV.x = material index / 4.0 (0..4 -> exact approved sandstone pigments).

#include "res://scripts/fx/base_surface.gdshaderinc"

uniform float wind = 1.0;
uniform float dusk = 0.0;
uniform float use_manual_t = 0.0;
uniform float manual_t = 0.0;

varying highp vec3 v_bl;
varying vec3 v_bn;
varying float v_mat;
varying float v_t;

void vertex() {
	float sec = mix(TIME * wind, manual_t, use_manual_t);
	v_t = mod(sec, BASE_PERIOD) * (BASE_TAU / BASE_PERIOD);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 nw = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_bl = vec3(w.x, -w.z, w.y);
	v_bn = vec3(nw.x, -nw.z, nw.y);
	v_mat = UV.x * 4.0;
}

void fragment() {
	vec3 h0 = bs_linear_from_srgb(vec3(0xdc, 0xb5, 0x81) / 255.0);
	vec3 h1 = bs_linear_from_srgb(vec3(0xc7, 0x92, 0x6b) / 255.0);
	vec3 h2 = bs_linear_from_srgb(vec3(0xe7, 0xcb, 0x98) / 255.0);
	vec3 h3 = bs_linear_from_srgb(vec3(0x80, 0x52, 0x55) / 255.0);
	vec3 h4 = bs_linear_from_srgb(vec3(0xf2, 0xd0, 0x9a) / 255.0);
	vec3 base = h0;
	if (v_mat > 3.5) {
		base = h4;
	} else if (v_mat > 2.5) {
		base = h3;
	} else if (v_mat > 1.5) {
		base = h2;
	} else if (v_mat > 0.5) {
		base = h1;
	}
	float x = v_bl.x;
	float y = v_bl.y;
	float z = v_bl.z;
	float r = bs_noise3(vec3(x, y * 2.0, z), 5.0);
	vec3 c = mix(base, bs_linear_from_srgb(vec3(0x95, 0x65, 0x51) / 255.0), bs_ramp(0.47, 0.78, r) * 0.37);

	float wet = bs_ramp(-11.55, -11.78, z - 0.058 * sin(v_t + 0.51 * x + 0.7 * y));
	float vein = bs_noise3(vec3(x * 1.8, y * 1.4, z * 0.2), 2.1);
	c = mix(c, bs_linear_from_srgb(vec3(0x71, 0x48, 0x52) / 255.0), bs_ramp(0.014, 0.003, abs(vein - 0.52)) * bs_ramp(0.48, 0.70, r) * 0.73);
	c = mix(c, bs_linear_from_srgb(vec3(0x36, 0x70, 0x7b) / 255.0), wet * 0.69);
	c = bs_ink(c, bs_noise3(vec3(x, y, z), 53.0));

	// Dual analytic matte sun light from src/build.py end(lit=True)
	float nx = v_bn.x;
	float ny = v_bn.y;
	float nz = v_bn.z;
	float key = clamp(nx * -0.424 + ny * -0.734 + nz * 0.53, 0.0, 1.0);
	float fill = clamp(nx * 0.723 - ny * 0.507 + nz * 0.469, 0.0, 1.0);
	vec3 light = mix(vec3(0.34, 0.27, 0.36), vec3(1.19, 0.95, 0.74), key) + fill * vec3(0.25, 0.30, 0.48);
	c *= light;
	c = mix(c, c * vec3(0.76, 0.70, 0.90), smoothstep(0.0, 1.0, dusk) * 0.50);
	ALBEDO = c;
}
