// Shared analytical math ported 1:1 from docs/art-previews/base-pilares-3d-2026-12-22/src/build.py.
// Coordinate conversion: Blender (X_b, Y_b, Z_b) <-> Godot (X_g = X_b, Y_g = Z_b, Z_g = -Y_b).
// Periodic 4.0 s loop: t = mod(time, 4.0) * TAU / 4.0 (frame 120 == frame 0 identically).

const float BASE_TAU = 6.28318530718;
const float BASE_PERIOD = 4.0;
const float BASE_SEAM_Y = -11.50;
const float BASE_MAX_SIDE_Y = -11.334;
const float BASE_BOTTOM_Y = -12.01;

float bs_falling(float a, float b, float q) {
	float r = clamp((q - a) / (b - a), 0.0, 1.0);
	return r * r * (3.0 - 2.0 * r);
}

float bs_ramp(float a, float b, float q) {
	return clamp((q - a) / (b - a), 0.0, 1.0);
}

// High-precision hash & 3D value noise matching Blender TexNoise character on Mobile renderer.
float bs_hash3(highp vec3 p) {
	highp vec3 q = fract(p * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float bs_vnoise3(highp vec3 p) {
	highp vec3 i = floor(p);
	highp vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = bs_hash3(i + vec3(0.0, 0.0, 0.0));
	float n100 = bs_hash3(i + vec3(1.0, 0.0, 0.0));
	float n010 = bs_hash3(i + vec3(0.0, 1.0, 0.0));
	float n110 = bs_hash3(i + vec3(1.0, 1.0, 0.0));
	float n001 = bs_hash3(i + vec3(0.0, 0.0, 1.0));
	float n101 = bs_hash3(i + vec3(1.0, 0.0, 1.0));
	float n011 = bs_hash3(i + vec3(0.0, 1.0, 1.0));
	float n111 = bs_hash3(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	float nxy0 = mix(nx00, nx10, u.y);
	float nxy1 = mix(nx01, nx11, u.y);
	return mix(nxy0, nxy1, u.z);
}

float bs_noise3(highp vec3 p, float scale) {
	highp vec3 q = p * scale;
	return bs_vnoise3(q) * 0.65 + bs_vnoise3(q * 2.03 + 11.7) * 0.35;
}

vec3 bs_ink(vec3 c, float grain) {
	return mix(c, vec3(0.0395, 0.0212, 0.0612), bs_ramp(0.57, 0.78, grain) * 0.12);
}

vec3 bs_foot_shadow(vec3 c, float xb, float yb, float dist) {
	float u = abs(xb - 3.0);
	float side = bs_ramp(2.3, 3.5, u);
	float shadefoot = bs_ramp(-1.18, -0.53, yb) * bs_ramp(3.23, 2.96, u);
	return mix(c, vec3(0.0212, 0.0137, 0.0482), clamp(shadefoot * 0.76 + side * 0.12 + bs_ramp(0.54, 0.14, dist) * 0.41, 0.0, 1.0));
}

// Blender-axis surface height (exact port of height(k, x, y, t) for approved k in {1, 2, 3, 5}).
float bs_height(int kind, float x, float y, float t) {
	float u = abs(x - 3.0);
	float outside = bs_falling(3.0, 3.46, u);
	float d = length(vec2(u - 3.18, y + 0.86));
	float mask = bs_falling(-0.98, -1.66, y);
	float bank = exp(-d * d * 0.96) * outside;
	float h = 0.0;
	if (kind == 1) {
		h = -0.102 + 0.062 * sin(y * 5.2 + x * 0.9 + t * 2.0 + 0.6 * sin(x * 2.0 + t))
			+ 0.028 * sin(4.0 * x - 2.0 * y - t * 3.0);
		h += 0.049 * sin(d * 9.0 - 3.0 * t) * exp(-d * 0.75);
		h += bank * (0.19 + 0.06 * sin(t * 3.0));
	} else if (kind == 2) {
		h = -0.071 + 0.026 * sin(3.0 * y + 2.0 * x + t)
			+ 0.038 * sin(7.0 * d - t * 2.0) * exp(-0.35 * d);
		h += 0.075 * bank;
	} else if (kind == 3) {
		float a = x * 5.3 - y * 2.0 + 0.78 * sin(y * 3.0 + x + t) - t * 3.0;
		h = -0.135 + 0.072 * sin(a + 0.54 * sin(a)) + 0.042 * sin(3.0 * y + 1.65 * x + t) + bank * 0.18;
	} else {
		// kind == 5: quay water
		h = -0.196 + 0.106 * sin(t + 0.51 * x + 0.7 * y) + 0.02 * cos(x * 3.0 - y * 4.0 - t * 2.0);
	}
	float lim = 0.166 * outside;
	float top_y = BASE_SEAM_Y + clamp(h * (mask + (1.0 - mask) * outside), -0.50, lim);
	return top_y;
}

vec3 bs_normal_blender(int kind, float x, float y, float t) {
	float e = 0.08;
	float hx = bs_height(kind, x + e, y, t) - bs_height(kind, x - e, y, t);
	float hy = bs_height(kind, x, y + e, t) - bs_height(kind, x, y - e, t);
	return normalize(vec3(-hx / (2.0 * e), -hy / (2.0 * e), 1.0));
}

vec3 bs_linear_from_srgb(vec3 s) {
	return pow(max(s, vec3(0.0)), vec3(2.2));
}
