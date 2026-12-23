shader_type spatial;
render_mode cull_back, unshaded;
// 06 Obsidiana do Duat: viscous indigo and plum mass, six folds out of step, gold and turquoise veins that part and mend.

#include "res://scripts/fx/base_revisao.gdshaderinc"

uniform float wind = 1.0;
uniform float dusk = 0.0;
uniform float use_manual_t = 0.0;
uniform float manual_t = 0.0;

// Pigments of the reviewed Blender materials (C_<sRGB hex>), already linear.
const vec3 C_130f2b = vec3(0.00651, 0.00478, 0.02416);
const vec3 C_201735 = vec3(0.01444, 0.00857, 0.03560);
const vec3 C_48224e = vec3(0.06480, 0.01600, 0.07619);
const vec3 C_382e63 = vec3(0.03955, 0.02732, 0.12477);
const vec3 C_644479 = vec3(0.12744, 0.05781, 0.19120);
const vec3 C_190f2b = vec3(0.00972, 0.00478, 0.02416);
const vec3 C_b3689d = vec3(0.45079, 0.13843, 0.33716);
const vec3 C_8072b2 = vec3(0.21586, 0.16827, 0.44520);
const vec3 C_164553 = vec3(0.00802, 0.05951, 0.08650);
const vec3 C_5bceb9 = vec3(0.10462, 0.61721, 0.48515);
const vec3 C_99e3ce = vec3(0.31855, 0.76815, 0.61721);
const vec3 C_cf9762 = vec3(0.62396, 0.30947, 0.12214);
const vec3 C_ffe19a = vec3(1.00000, 0.75294, 0.32314);
const vec3 C_e3ae78 = vec3(0.76815, 0.42327, 0.18782);
const vec3 C_6cb7b7 = vec3(0.14996, 0.47353, 0.47353);
const vec3 C_84729c = vec3(0.23074, 0.16827, 0.33245);
const vec3 C_524775 = vec3(0.08438, 0.06301, 0.17789);
const vec3 C_b497c1 = vec3(0.45641, 0.30947, 0.53328);
const vec3 C_281938 = vec3(0.02122, 0.00972, 0.03955);
const vec3 C_382846 = vec3(0.03955, 0.02122, 0.06125);

varying highp vec3 v_bl;     // Blender x, y and height over the seam
varying vec3 v_bn;           // Blender normal
varying float v_t;

vec3 place(float x, float y, float t) {
	return vec3(x, y, duat_height(x, y, t)) + duat_pull(x, y, t);
}

void vertex() {
	float sec = mix(TIME * wind, manual_t, use_manual_t);
	float t = mod(sec, BASE_PERIOD) * (BASE_TAU / BASE_PERIOD);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 b = vec3(w.x, -w.z, w.y - BASE_SEAM_Y);
	vec3 bn = vec3(0.0, 0.0, 1.0);
	// Only the top moves; the sealed skirt (Blender z -12.01) stays.
	if (w.y > -11.95) {
		b = place(w.x, -w.z, t);
		// Slope over one mesh cell, like the smooth normals of the Blender mesh.
		vec3 dx = place(w.x + 0.18, -w.z, t) - place(w.x - 0.18, -w.z, t);
		vec3 dy = place(w.x, -w.z + 0.18, t) - place(w.x, -w.z - 0.18, t);
		bn = normalize(cross(dx, dy));
		// Limits of the scene: never over the seam in front of the board, never into the pillars.
		b.z = min(b.z, w.x > -0.001 && w.x < 6.001 ? 0.0 : BASE_MAX_SIDE_Y - BASE_SEAM_Y);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(b.x, b.z + BASE_SEAM_Y, -b.y, 1.0)).xyz;
		NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(bn.x, bn.z, -bn.y, 0.0)).xyz);
	}
	v_bl = b;
	v_bn = bn;
	v_t = t;
}

// A band of half width w around q = 0. It is widened by the pixel footprint, so thin veins neither break up nor crawl.
float line(float q, float w, float soft) {
	float f = min(fwidth(q) * 0.6, 0.6);
	return bs_ramp(w + soft + f, w, abs(q)) * (w + soft) / (w + soft + f * 0.5);
}

void fragment() {
	float x = v_bl.x;
	float y = v_bl.y;
	float h = v_bl.z;
	float t = v_t;
	vec3 n = normalize(v_bn);
	float grain = tex_grain(vec2(x, y) * 22.0, h * 22.0);
	float fog = tex_turn(vec2(0.7 * x, 2.0 * y) * 2.32, 0.63 * sin(t * 2.0) + h * 2.32);
	// The long line of each vein is pinched at different times along its length.
	float a = sin(t + 0.54 * sin(t - 0.82) + 0.24 * sin(3.0 * t));
	float b = sin(2.0 * t + 3.4 + 0.56 * sin(2.0 * t + 2.58) + 0.24 * sin(3.0 * t - 0.7));
	float c = sin(3.0 * t + 1.3 + 0.56 * sin(3.0 * t + 0.48) + 0.24 * sin(3.0 * t - 1.4));
	float X = x + 0.232 * sin(2.35 * y + 1.34 * x + 0.73 * b) + 0.154 * a + 0.094 * h;
	float Y = y + 0.261 * sin(2.13 * X + 0.74 * a) + 0.104 * sin(3.04 * x + 0.62 * c) + 0.19 * h;
	float w = 1.06 * sin(1.7 * X + Y + 0.68 * b) + 0.53 * c;
	float p = 2.73 * X - 3.63 * Y + w + h * 1.9 + 0.24 * sin(6.7 * Y + 1.88 * X - a);
	float flow = p + 0.43 * sin(p + 0.38 * b) + 0.34 * sin(4.2 * X + 3.3 * Y + 0.67 * c) + 0.09 * (fog - 0.5);
	float shape = 0.44 * sin(flow) + 1.4 * (h + 0.2) - 0.45 * n.x - 0.51 * n.y;
	vec3 k = mix(C_130f2b, C_201735, bs_ramp(-0.68, -0.15, shape));
	k = mix(k, C_48224e, bs_ramp(-0.21, 0.24, shape));
	k = mix(k, C_382e63, bs_ramp(0.22, 0.55, shape));
	k = mix(k, C_644479, bs_ramp(0.47, 0.84, shape));
	float wave = sin(0.91 * x - 1.81 * y + t + 0.75 * sin(3.0 * x - t * 2.0));
	float stripe = flow * 1.5 + 0.47 * wave;
	// Nested laminae: narrow boundaries separate broad dark hollows.
	k = mix(k, C_190f2b, line(sin(stripe + 0.58), 0.13, 0.24) * 0.82);
	k = mix(k, C_b3689d, line(sin(stripe + 0.93), 0.01, 0.17) * bs_ramp(-0.49, 0.89, wave) * 0.64);
	k = mix(k, C_8072b2, line(sin(stripe + 0.17), 0.014, 0.16) * bs_ramp(0.8, -0.81, wave) * 0.73);
	float pinch = sin(3.08 * Y + 2.8 * X - 2.0 * t + 0.47 * sin(x * 4.0 + t));
	float fork = flow + 0.45 * pinch;
	float cool = bs_ramp(-0.83, 0.58, pinch);
	k = mix(k, C_164553, line(sin(fork), 0.17, 0.23) * cool);
	k = mix(k, C_5bceb9, line(sin(fork), 0.022, 0.127) * cool);
	k = mix(k, C_99e3ce, line(sin(fork - 0.32 - 0.25 * pinch), 0.008, 0.085) * cool * 0.63);
	float part = flow + 0.63 - 0.64 * wave + 0.315 * sin(flow * 2.0 + Y * 0.74 + b);
	k = mix(k, C_cf9762, line(sin(part), 0.017, 0.137) * bs_ramp(0.54, -0.77, pinch));
	k = mix(k, C_ffe19a, line(sin(part + 0.066), 0.005, 0.077) * bs_ramp(-0.31, -0.85, pinch));
	// Fine branching veins open in the valleys of the pulse.
	float part2 = part + 0.18 + 0.58 * sin(2.1 * X - 1.71 * Y + 0.92 * c) + 0.114 * sin(6.7 * x + 8.2 * y + 2.0 * t);
	k = mix(k, C_e3ae78, line(sin(part2), 0.019, 0.084) * bs_ramp(0.18, -0.88, pinch) * bs_ramp(-0.17, 0.93, wave) * 0.78);
	float tension = flow - 0.28 * wave + 0.29 * sin(3.24 * X + Y - 2.0 * t);
	k = mix(k, C_6cb7b7, line(sin(tension), 0.006, 0.118) * cool * bs_ramp(0.46, -0.67, wave) * 0.78);
	// Opaque bands of low mist hug the seam and thin out over the front folds.
	float rim = y + 1.27 + 0.067 * sin(x * 3.96 + 0.41 * a) + 0.23 * (fog - 0.5);
	k = mix(k, C_84729c, bs_ramp(-0.28, 0.18, rim) * (0.55 + fog * 0.39));
	k = mix(k, C_524775, bs_ramp(0.09, 0.23, rim + 0.033 * sin(4.0 * x - t * 2.0)) * 0.77);
	k = mix(k, C_b497c1, line(rim - 0.12, 0.004, 0.093) * 0.34);
	k = mix(k, C_281938, bs_ramp(-1.01, -0.7, y) * 0.75);
	k = mix(k, C_382846, bs_ramp(0.57, 0.78, grain) * 0.12);
	k *= rev_light(n);
	k = mix(k, k * vec3(0.78, 0.74, 0.98), smoothstep(0.0, 1.0, dusk) * 0.42);
	ALBEDO = k;
}
