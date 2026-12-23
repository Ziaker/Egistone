shader_type spatial;
render_mode cull_back, unshaded;
// 02 Lótus e juncos — shallow turquoise water surface (docs/art-previews/base-pilares-3d-2026-12-22).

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
		zb = bs_height(2, xb, yb, t);
		bn = bs_normal_blender(2, xb, yb, t);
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

	float bend = sin(x * 3.2 + y * 2.0 + t * 2.0) * 0.43 + sin(y * 8.0 - x * 1.7 - t) * 0.48;
	float broken = bs_noise3(vec3(x * 0.68, y * 4.0, sin(t) * 0.55), 5.0);
	float cap = sin(17.0 * y + 2.0 * x + t * 3.0 + bend * 2.0 + p * 5.0);
	float tone = clamp(0.42 + ny * 1.4 - nx * 0.48 + cap * 0.1 + p * 0.7, 0.0, 1.0);

	vec3 lo = bs_linear_from_srgb(vec3(0x11, 0x59, 0x63) / 255.0);
	vec3 hi = bs_linear_from_srgb(vec3(0x43, 0xaa, 0x94) / 255.0);
	vec3 c = mix(lo, hi, tone);
	c = mix(c, bs_linear_from_srgb(vec3(0x97, 0xd0, 0xb7) / 255.0), bs_ramp(0.46, 0.56, tone) * 0.29);

	float glint = bs_ramp(0.51, 0.66, broken) * bs_ramp(0.12, 0.94, cap + ny * 2.0);
	c = mix(c, bs_linear_from_srgb(vec3(0xff, 0xd8, 0x84) / 255.0), glint * 0.88);

	float wave = dist * 8.0 - t * 2.0 + p * 2.0 + bend * 0.22;
	float arc = bs_ramp(0.93, 0.999, sin(wave)) * bs_ramp(2.35, 0.4, dist) * bs_ramp(0.24, 0.59, broken + p * 0.63);
	c = mix(c, bs_linear_from_srgb(vec3(0xbc, 0xe8, 0xce) / 255.0), arc * 0.77);

	float edge = bs_ramp(0.15, 0.035, abs(dist - 0.30 + p * 0.51 + 0.083 * sin(t * 3.0 + dist)));
	float foam = bs_ramp(0.72, 0.79, broken * 0.5 + tone * 0.39 + cap * 0.19) * bs_ramp(1.7, 0.3, dist);
	c = mix(c, bs_linear_from_srgb(vec3(0xff, 0xf0, 0xcc) / 255.0), clamp(foam + edge, 0.0, 1.0));

	c = bs_foot_shadow(c, x, y, dist);
	c = bs_ink(c, grain);
	c = mix(c, c * vec3(0.72, 0.68, 0.90), smoothstep(0.0, 1.0, dusk) * 0.55);
	ALBEDO = c;
}
