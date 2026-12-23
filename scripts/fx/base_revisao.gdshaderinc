// Shared math of the two bases reviewed on 2026-12-22 (04 and 06), ported from
// docs/art-previews/base-pilares-3d-2026-12-22/revisao-04-06/src/build.py (terrain(), rig_and_lens(), surface()).
// Blender axes: x, y (towards the back), h = height over the seam (-11.50). t = 0..TAU, one turn = 4.0 s, and every
// time term is a whole harmonic of t, so frame 120 is frame 0. The armature curves are added on top of the shape keys.

#include "res://scripts/fx/base_surface.gdshaderinc"

// Tiling Perlin fBm (32 cells per side): R and G = 4 octaves, two independent slices; B = 3 octaves.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;

// Ant-lion pits: centre x, centre y, radius, phase of the strike (frames 31 and 89 of 120).
const vec4 PIT_L = vec4(1.18, -1.95, 0.815, 1.62316);
const vec4 PIT_R = vec4(4.67, -2.095, 0.74, 4.66003);

float bell(float t, float c, float s) {
	return exp((cos(t - c) - 1.0) / (s * s));
}

float strike_at(float t, float f) {
	return bell(t - f, 0.0, 0.33);
}

float pit_open(float t, float f) {
	return 0.2 + 0.8 * bell(t - f, -0.08, 1.12);
}

float breath(float t, float speed, float shift, float j) {
	float a = t * speed + shift;
	return sin(a + 0.56 * sin(a - 0.82) + 0.24 * sin(3.0 * t - j * 0.7));
}

// Rate and phase of the six folds of 06, out of step with one another.
float fold_breath(float t, int j) {
	if (j == 0) return breath(t, 1.0, 0.75, 0.0);
	if (j == 1) return breath(t, 2.0, 3.4, 1.0);
	if (j == 2) return breath(t, 3.0, 1.3, 2.0);
	if (j == 3) return breath(t, 1.0, 2.4, 3.0);
	if (j == 4) return breath(t, 2.0, 4.3, 4.0);
	if (j == 5) return breath(t, 3.0, 0.3, 5.0);
	return breath(t, 3.0, 0.3, -1.0);
}

float rev_base(float h, float x, float y) {
	float edge = bs_falling(3.0, 3.48, abs(x - 3.0));
	float m = bs_falling(-0.98, -1.5, y);
	return m * min(-0.049 + 0.155 * edge, max(h, -0.422));
}

float rev_bank(float x, float y) {
	float u = abs(x - 3.0);
	return exp(-0.77 * ((u - 3.38) * (u - 3.38) + (y + 1.46) * (y + 1.46))) * bs_falling(3.0, 3.48, u);
}

float pit_radius(float x, float y, vec4 p) {
	return length(vec2(x - p.x, (y - p.y) * 1.08)) / p.z;
}

float dig(float h, float x, float y, float t, vec4 p, float lean) {
	float d = pit_radius(x, y, p) * (1.0 + 0.042 * sin(x * 9.0 + y * 3.0) + 0.03 * sin(y * 12.0 - x * 6.0));
	float v = pit_open(t, p.w);
	// A shallow front lip keeps the head visible from the very low camera.
	float lip = bs_falling(p.y - 0.53, p.y + 0.44, y);
	d += 0.135 * (1.0 - v);
	float ring = (d - 0.94) / 0.24;
	float pit = -0.116 - 0.227 * v * bs_falling(1.03, 0.02, d) + (0.057 * lip - 0.063 * (1.0 - lip)) * exp(-ring * ring);
	// A narrow failure travels down the back wall during the recoil.
	float slip = bell(t, p.w + 0.68068, 0.38);
	float slope = (x - p.x) - lean * (y - p.y);
	float front = (d - (0.57 - 0.36 * sin(t - p.w - 0.68068))) / 0.27;
	pit -= slip * 0.078 * bs_falling(0.38, 0.08, abs(slope)) * exp(-front * front) * bs_falling(-0.12, 0.1, y - p.y);
	return mix(h, pit, bs_falling(1.39, 0.87, d));
}

float terra_height(float x, float y, float t) {
	float a = 2.95 * x + 1.92 * y + 1.22 * sin(2.32 * y + 0.69 * x + 0.25 * sin(2.0 * t)) - 0.45 * sin(t);
	float ridge = sin(a + 0.65 * sin(a - 0.72));
	float h = -0.182 + 0.088 * ridge + 0.04 * cos(2.0 * x - 2.45 * y + 0.82 * sin(t * 2.0)) + 0.013 * sin(a * 2.3 + 0.69 * sin(t * 3.0));
	h = dig(h, x, y, t, PIT_L, 0.53);
	h = dig(h, x, y, t, PIT_R, -0.55);
	h = min(-0.044, h) + 0.305 * rev_bank(x, y) + 0.073 * bs_falling(3.0, 3.48, abs(x - 3.0));
	return rev_base(h, x, y);
}

float duat_height(float x, float y, float t) {
	// Off-axis compression ridges with a slower return stroke than the contraction.
	float a = fold_breath(t, 1);
	float b = fold_breath(t, 3);
	float c = fold_breath(t, 5);
	float xx = x + 0.147 * sin(2.25 * y + 0.99 * x + b * 0.81) + 0.096 * a;
	float yy = y + 0.204 * sin(1.91 * xx + 0.52 * a) + 0.063 * sin(2.87 * x + 0.5 * c);
	float p = 2.55 * xx - 3.66 * yy + 0.74 * sin(1.72 * xx + yy + 0.71 * b) + 0.46 * c;
	float h = -0.22 + 0.094 * sin(p + 0.34 * sin(p)) + 0.061 * cos(3.2 * yy + 1.73 * xx + 0.91 * a) + 0.015 * sin(p * 2.0 + 0.37 * c);
	h += 0.263 * rev_bank(x, y) + 0.072 * bs_falling(3.0, 3.48, abs(x - 3.0));
	return rev_base(h, x, y);
}

// How far the armature may pull a vertex: nothing at the seam, at the pillar faces and at the front edge.
float rev_reach(float x, float y) {
	float u = abs(x - 3.0);
	return bs_falling(-0.98, -1.49, y) * bs_falling(5.0, 4.46, u) * bs_falling(-6.5, -5.2, y) * bs_falling(0.0, 0.2, abs(u - 3.0));
}

float bone_weight(float x, float y, vec2 c, float r) {
	float dx = (x - c.x) / r;
	float dy = (y - c.y) * 0.86;
	return exp(-dx * dx - dy * dy);
}

vec3 terra_pull(float x, float y, float t) {
	float g = 0.58 * rev_reach(x, y) * bs_falling(0.52, 1.38, pit_radius(x, y, PIT_L)) * bs_falling(0.52, 1.38, pit_radius(x, y, PIT_R));
	vec3 v = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float j = float(i + 2);
		vec2 c = i == 0 ? vec2(-0.32, -1.76) : (i == 1 ? vec2(2.86, -1.85) : vec2(6.45, -1.83));
		v += bone_weight(x, y, c, 1.25) * vec3(0.029 * sin(t * 2.0 - j * 1.2), 0.041 * sin(t * 2.0 - 0.87 * j),
			0.045 * sin(t * 2.0 - j * 1.24) + 0.012 * cos(t * 3.0 + j));
	}
	return v * g;
}

vec3 duat_pull(float x, float y, float t) {
	float g = 0.58 * rev_reach(x, y);
	vec3 v = vec3(0.0);
	float before = fold_breath(t, -1);
	for (int i = 0; i < 6; i++) {
		vec2 c = i == 0 ? vec2(-0.3, -1.9) : (i == 1 ? vec2(1.05, -2.2) : (i == 2 ? vec2(2.3, -1.7) : (i == 3 ? vec2(3.6, -2.43)
			: (i == 4 ? vec2(4.78, -2.07) : vec2(6.18, -1.88)))));
		float now = fold_breath(t, i);
		v += bone_weight(x, y, c, 0.72) * vec3(0.057 * before, 0.045 * sin(2.0 * t - float(i)), 0.074 * now);
		before = now;
	}
	return v * g;
}

// ---- colour helpers (the node helpers of build.py) ----

float tex_fog(vec2 p) {
	return texture(noise_tex, p / 32.0).r;
}

// Noise that also changes with a third coordinate: it crosses from one slice to the other.
float tex_turn(vec2 p, float z) {
	vec2 n = texture(noise_tex, p / 32.0).rg;
	return mix(n.x, n.y, smoothstep(-0.8, 0.8, z));
}

float tex_grain(vec2 p, float z) {
	return texture(noise_tex, (p + z * vec2(0.62, 0.78)) / 32.0, -1.3).b;   // sharper mip: the specks must survive the low camera
}

// Two analytic matte suns of end(lit=True).
vec3 rev_light(vec3 n) {
	float key = clamp(dot(n, vec3(-0.424, -0.734, 0.53)), 0.0, 1.0);
	float fill = clamp(dot(n, vec3(0.723, -0.507, 0.469)), 0.0, 1.0);
	return mix(vec3(0.34, 0.27, 0.36), vec3(1.19, 0.95, 0.74), key) + fill * vec3(0.25, 0.30, 0.48);
}
