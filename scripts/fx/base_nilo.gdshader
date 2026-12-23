shader_type spatial;
render_mode cull_back, unshaded;
// 01 Nilo espelhado — approved surface (docs/art-previews/base-pilares-3d-2026-12-22).

#include "res://scripts/fx/base_surface.gdshaderinc"

uniform float wind = 1.0;
uniform float dusk = 0.0;
uniform float use_manual_t = 0.0;
uniform float manual_t = 0.0;

varying highp vec3 v_bl;     // Blender (x, y, z)
varying vec3 v_bn;           // Blender normal
varying float v_t;

void vertex() {
	float sec = mix(TIME * wind, manual_t, use_manual_t);
	float t = mod(sec, BASE_PERIOD) * (BASE_TAU / BASE_PERIOD);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float xb = w.x;
	float yb = -w.z;
	float zb = w.y;
	vec3 bn = vec3(0.0, 0.0, 1.0);
	// Deform top surface only; leave sealed skirt/bottom (zb <= -11.95) pinned at -12.01.
	if (zb > -11.95) {
		zb = bs_height(1, xb, yb, t);
		bn = bs_normal_blender(1, xb, yb, t);
		// Lock playable seam at -11.50 (Y_b >= -0.78) and clamp sides at -11.334.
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

	vec3 lo = bs_linear_from_srgb(vec3(0x0f, 0x43, 0x66) / 255.0);
	vec3 hi = bs_linear_from_srgb(vec3(0x2a, 0x62, 0x78) / 255.0);
	vec3 c = mix(lo, hi, tone);
	c = mix(c, bs_linear_from_srgb(vec3(0x85, 0xb1, 0xbd) / 255.0), bs_ramp(0.46, 0.56, tone) * 0.29);

	float glint = bs_ramp(0.51, 0.66, broken) * bs_ramp(0.12, 0.94, cap + ny * 2.0);
	c = mix(c, bs_linear_from_srgb(vec3(0xb8, 0xd8, 0xd5) / 255.0), glint * 0.58);

	float wave = dist * 11.0 - t * 3.0 + p * 2.0 + bend * 0.22;
	float arc = bs_ramp(0.93, 0.999, sin(wave)) * bs_ramp(2.35, 0.4, dist) * bs_ramp(0.24, 0.59, broken + p * 0.63);
	c = mix(c, bs_linear_from_srgb(vec3(0xf7, 0xec, 0xc7) / 255.0), arc * 0.77);

	float edge = bs_ramp(0.15, 0.035, abs(dist - 0.30 + p * 0.51 + 0.083 * sin(t * 3.0 + dist)));
	float foam = bs_ramp(0.72, 0.79, broken * 0.5 + tone * 0.39 + cap * 0.19) * bs_ramp(1.7, 0.3, dist);
	c = mix(c, bs_linear_from_srgb(vec3(0xff, 0xf0, 0xcc) / 255.0), clamp(foam + edge, 0.0, 1.0));

	float mist = bs_ramp(-1.65, -0.78, y + 0.12 * sin(3.0 * x + t) + p * 0.36) * (0.43 + 0.13 * sin(4.0 * x - t));
	c = mix(c, bs_linear_from_srgb(vec3(0xc4, 0xd5, 0xd9) / 255.0), mist);

	c = bs_foot_shadow(c, x, y, dist);
	c = bs_ink(c, grain);
	// Subtle dusk shift preserving matte pigment readability
	c = mix(c, c * vec3(0.74, 0.68, 0.92), smoothstep(0.0, 1.0, dusk) * 0.55);
	ALBEDO = c;
}
