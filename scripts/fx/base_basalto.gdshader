shader_type spatial;
render_mode cull_back, unshaded;
// 03 Areia basáltica — dark basalt ridges, silver dust gusts, rare cold mica sparkles.

#include "res://scripts/fx/base_surface.gdshaderinc"

uniform float wind = 1.0;
uniform float dusk = 0.0;
uniform float use_manual_t = 0.0;
uniform float manual_t = 0.0;

varying highp vec3 v_bl;
varying vec3 v_bn;
varying float v_t;

void vertex() {
	float sec = mix(TIME * wind, manual_t, use_manual_t);
	float t = mod(sec, BASE_PERIOD) * (BASE_TAU / BASE_PERIOD);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float xb = w.x;
	float yb = -w.z;
	float zb = w.y;
	vec3 bn = vec3(0.0, 0.0, 1.0);
	if (zb > -11.95) {
		zb = bs_height(3, xb, yb, t);
		bn = bs_normal_blender(3, xb, yb, t);
		float inboard = smoothstep(-0.02, 0.02, xb) * smoothstep(6.02, 5.98, xb);
		if (yb >= -0.78 && inboard > 0.5) {
			zb = BASE_SEAM_Y;
		}
		zb = min(zb, mix(BASE_MAX_SIDE_Y, BASE_SEAM_Y, inboard));
		vec3 nw = vec3(xb, zb, -yb);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(nw, 1.0)).xyz;
		NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(vec3(bn.x, bn.z, -bn.y), 0.0)).xyz);
	}
	v_bl = vec3(xb, yb, zb);
	v_bn = bn;
	v_t = t;
}

void fragment() {
	float x = v_bl.x;
	float y = v_bl.y;
	float z = v_bl.z;
	float t = v_t;
	float nx = v_bn.x;
	float ny = v_bn.y;
	float u = abs(x - 3.0);
	float p = bs_noise3(vec3(x, y, 0.0), 2.6) - 0.5;
	float grain = bs_noise3(vec3(x, y, z), 83.0);
	float dist = length(vec2(u - 3.18, y + 0.86));

	float phase = x * 6.0 - y * 2.0 + sin(3.0 * y + x + t) * 0.77 + p * 1.2 - t * 3.0;
	float ridge = sin(phase + 0.42 * sin(phase));
	float line = sin(phase * 3.0 + 2.0 * sin(x * 3.0 + y * 5.0 + t) + p * 4.0 + t * 2.0);
	float shade = clamp(0.48 - nx * 1.1 - ny * 0.9 + ridge * 0.2 + line * 0.066 + p * 0.3, 0.0, 1.0);

	vec3 c = mix(bs_linear_from_srgb(vec3(0x2d, 0x33, 0x40) / 255.0),
		bs_linear_from_srgb(vec3(0x49, 0x52, 0x64) / 255.0), bs_ramp(0.08, 0.65, shade));
	c = mix(c, bs_linear_from_srgb(vec3(0x69, 0x75, 0x91) / 255.0), bs_ramp(0.55, 0.96, shade));
	c = mix(c, bs_linear_from_srgb(vec3(0x20, 0x21, 0x38) / 255.0), bs_ramp(0.82, 0.99, line) * 0.46);

	float fine = sin(phase * 5.0 + 3.0 * sin(y * 3.1 + x - t) + 0.8 * ridge + p * 4.0);
	c = mix(c, bs_linear_from_srgb(vec3(0x9f, 0xb1, 0xc9) / 255.0), bs_ramp(0.82, 1.0, fine) * 0.22 * bs_ramp(0.25, 0.65, grain));

	float stream = y + 0.16 * sin(x * 2.0 - t * 2.0) + 0.07 * sin(4.0 * x + t);
	float veil = bs_noise3(vec3(x * 0.35, stream * 5.0, sin(t)), 3.0);
	float gust = bs_ramp(0.06, 0.9, sin(x * 2.8 + y - t * 4.0) + p);
	c = mix(c, bs_linear_from_srgb(vec3(0xd6, 0xe3, 0xf3) / 255.0), bs_ramp(0.49, 0.75, veil) * gust * 0.46);

	// Rare cold mica glints
	c = mix(c, bs_linear_from_srgb(vec3(0xef, 0xfa, 0xff) / 255.0), bs_ramp(0.705, 0.775, grain) * bs_ramp(0.78, 1.0, sin(x * 5.0 + y * 8.0 + 3.0 * t)));

	c = bs_foot_shadow(c, x, y, dist);
	c = bs_ink(c, grain);
	c = mix(c, c * vec3(0.78, 0.76, 0.95), smoothstep(0.0, 1.0, dusk) * 0.45);
	ALBEDO = c;
}
