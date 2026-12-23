shader_type spatial;
render_mode cull_back, unshaded;
// 04 Terra Vermelha: asymmetric dunes, cross beds, gusts of ochre dust and two ant-lion pits that open on the strike.

#include "res://scripts/fx/base_revisao.gdshaderinc"

uniform float wind = 1.0;
uniform float dusk = 0.0;
uniform float use_manual_t = 0.0;
uniform float manual_t = 0.0;

// Pigments of the reviewed Blender materials (C_<sRGB hex>), already linear.
const vec3 C_43243a = vec3(0.05613, 0.01764, 0.04231);
const vec3 C_993837 = vec3(0.31855, 0.03955, 0.03820);
const vec3 C_e27a40 = vec3(0.76052, 0.19462, 0.05127);
const vec3 C_5d2031 = vec3(0.10946, 0.01444, 0.03071);
const vec3 C_ffc36f = vec3(1.00000, 0.54572, 0.15896);
const vec3 C_ffac5a = vec3(1.00000, 0.41254, 0.10224);
const vec3 C_622536 = vec3(0.12214, 0.01850, 0.03689);
const vec3 C_ffbf70 = vec3(1.00000, 0.52100, 0.16203);
const vec3 C_36203a = vec3(0.03689, 0.01444, 0.04231);
const vec3 C_f7a956 = vec3(0.93011, 0.39676, 0.09306);
const vec3 C_792e31 = vec3(0.19120, 0.02732, 0.03071);
const vec3 C_ffd48a = vec3(1.00000, 0.65837, 0.25415);
const vec3 C_653046 = vec3(0.13014, 0.02956, 0.06125);
const vec3 C_9a3d2f = vec3(0.32314, 0.04667, 0.02843);
const vec3 C_c8623d = vec3(0.57758, 0.12214, 0.04667);
const vec3 C_e08d58 = vec3(0.74540, 0.26636, 0.09759);
const vec3 C_f5b972 = vec3(0.91310, 0.48515, 0.16827);
const vec3 C_6e2c36 = vec3(0.15593, 0.02519, 0.03689);
const vec3 C_ffd282 = vec3(1.00000, 0.64448, 0.22323);
const vec3 C_753540 = vec3(0.17789, 0.03560, 0.05127);
const vec3 C_ffcb81 = vec3(1.00000, 0.59720, 0.21953);
const vec3 C_ffcb79 = vec3(1.00000, 0.59720, 0.19120);
const vec3 C_ffdb92 = vec3(1.00000, 0.70838, 0.28744);
const vec3 C_6a2e3b = vec3(0.14413, 0.02732, 0.04374);
const vec3 C_ffde93 = vec3(1.00000, 0.73046, 0.29177);
const vec3 C_48253a = vec3(0.06480, 0.01850, 0.04231);

varying highp vec3 v_bl;     // Blender x, y and height over the seam
varying vec3 v_bn;           // Blender normal
varying float v_t;

vec3 place(float x, float y, float t) {
	return vec3(x, y, terra_height(x, y, t)) + terra_pull(x, y, t);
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
		vec3 dx = place(w.x + 0.2, -w.z, t) - place(w.x - 0.2, -w.z, t);
		vec3 dy = place(w.x, -w.z + 0.2, t) - place(w.x, -w.z - 0.2, t);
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

vec3 pit_colour(vec3 c, float x, float y, float t, float grit, float tint, vec4 p, float lean) {
	float dt = t - p.w;
	float a = x - p.x;
	float b = (y - p.y) * 1.08;
	float d = length(vec2(a, b)) / p.z;
	float theta = atan(b, a);
	float v = exp((cos(dt + 0.08) - 1.0) * 0.7972);
	d = d * (1.0 + 0.041 * sin(theta * 5.0 + 0.6) + 0.029 * sin(theta * 8.0) + 0.084 * (tint - 0.5)) + 0.108 * (1.0 - v);
	float roll = bs_ramp(0.46, 0.98, cos(dt - 0.065));
	float slope = clamp((d - 0.1) * 1.31 + 0.55 * (a + 0.39 * b) + 0.25 * (tint - 0.5), 0.0, 1.0);
	float q = d * 15.0 + 0.88 * sin(3.0 * theta - d * 2.0) + 0.61 * sin(5.0 * theta + dt) + 0.32 * sin(22.0 * theta) + 0.97 * (grit - 0.5) + 1.65 * roll;
	vec3 pit = mix(C_43243a, C_993837, bs_ramp(0.01, 0.42, slope));
	pit = mix(pit, C_e27a40, bs_ramp(0.39, 0.86, slope));
	pit = mix(pit, C_5d2031, line(sin(q), 0.01, 0.29) * 0.45);
	pit = mix(pit, C_ffc36f, line(sin(q - 0.47), 0.01, 0.27) * bs_ramp(0.13, 0.82, d) * 0.73);
	// Sand sliding down the inner wall after the strike.
	float slip = sin(theta * 6.0 + 3.0 * d + 0.34 * sin(theta * 13.0)) + sin(theta * 11.0 + 2.7 * d);
	float fall = exp((cos(dt - 0.85) - 1.0) * 6.0);
	pit = mix(pit, C_ffac5a, bs_ramp(0.76, 1.32, slip) * bs_ramp(0.22, 0.65, d) * fall * 0.83);
	float slide_x = a - b * lean;
	float run = fall * bs_ramp(-0.14, 0.19, b) * line(slide_x + 0.03 * sin(16.0 * b), 0.047, 0.125);
	float cascade = d - 0.58 + 0.48 * sin(dt - 0.68) + 0.13 * (grit - 0.5);
	pit = mix(pit, C_622536, run * 0.7);
	pit = mix(pit, C_ffbf70, run * line(cascade, 0.085, 0.18) * (0.6 + bs_ramp(0.36, 0.65, grit) * 0.4));
	pit = mix(pit, C_36203a, bs_ramp(0.44, 0.18, d) * (0.34 + 0.61 * v));
	pit = mix(pit, C_f7a956, bs_ramp(0.69, 0.98, d) * 0.58);
	c = mix(c, pit, bs_ramp(1.16, 0.74, d));
	c = mix(c, C_792e31, line(d - 0.93, 0.006, 0.035) * bs_ramp(0.38, 0.7, tint) * 0.60);
	return mix(c, C_ffd48a, line(d - 0.97, 0.008, 0.058) * bs_ramp(0.32, 0.72, tint) * 0.71);
}

void fragment() {
	float x = v_bl.x;
	float y = v_bl.y;
	float h = v_bl.z;
	float t = v_t;
	vec3 n = normalize(v_bn);
	float grit = tex_grain(vec2(x, y) * 26.0, h * 26.0);
	float tint = tex_fog(vec2(0.68 * x, y) * 2.67 + h);
	float p = 1.48 * x + 2.5 * y + 1.17 * sin(1.84 * y + 1.12 * x + 0.4 * sin(t)) + 0.37 * sin(2.4 * x + 3.0 * y);
	float relief = h * 4.7 + 0.16 - n.x * 0.56 - n.y * 1.03 + (tint - 0.5) * 0.68;
	vec3 c = mix(C_653046, C_9a3d2f, bs_ramp(-1.51, -0.91, relief));
	c = mix(c, C_c8623d, bs_ramp(-1.01, -0.42, relief));
	c = mix(c, C_e08d58, bs_ramp(-0.49, 0.04, relief));
	c = mix(c, C_f5b972, bs_ramp(0.07, 0.31, relief) * 0.71);
	// Cross beds and slip faces follow the relief instead of moving with the wind.
	float strata = h * 14.0 + p + 0.32 * sin(p * 2.6) + 0.39 * (grit - 0.5);
	c = mix(c, C_6e2c36, line(sin(strata * 2.24), 0.037, 0.18) * (0.1 + 0.21 * bs_ramp(0.35, 0.6, tint)));
	c = mix(c, C_ffd282, line(sin(strata * 2.24 + 0.33), 0.028, 0.16) * 0.19);
	c = mix(c, C_753540, line(relief + 0.39, 0.004, 0.04) * 0.39);
	c = mix(c, C_ffcb81, line(relief + 0.25, 0.006, 0.09) * 0.38);
	c = pit_colour(c, x, y, t, grit, tint, PIT_L, 0.49);
	c = pit_colour(c, x, y, t, grit, tint, PIT_R, -0.51);
	// Gusts of ochre dust.
	float gusty = tex_turn(vec2(0.48 * x - 0.46 * sin(t * 2.0 + y), 8.0 * y + 0.88 * sin(0.96 * x + t * 2.0)) * 1.72, 0.757 * sin(t * 3.0));
	float gust = bs_ramp(0.46, 0.95, sin(2.0 * t - 1.58 * x + 0.84 * sin(x + y * 3.0)));
	c = mix(c, C_ffcb79, bs_ramp(0.49, 0.7, gusty) * gust * 0.84);
	// Wind streaks lift and thin out above the two slip faces.
	float trail = y + 1.73 + 0.12 * sin(2.6 * x - 2.0 * t) + 0.31 * sin(0.83 * x - 2.0 * t) + 0.22 * sin(t * 3.0 - x * 0.4);
	float eddy = bs_ramp(0.32, 0.92, sin(3.0 * t - 1.38 * x + 0.7));
	float veil = line(trail, 0.01, 0.22) * 0.42 + line(trail + 0.11 + 0.1 * sin(x + t), 0.006, 0.04) * 0.38;
	c = mix(c, C_ffdb92, clamp(veil * eddy * (0.51 + gusty), 0.0, 1.0));
	c = mix(c, C_6a2e3b, bs_ramp(0.61, 0.74, grit) * 0.58);
	c = mix(c, C_ffde93, bs_ramp(0.39, 0.23, grit) * 0.37);
	c = mix(c, C_48253a, bs_ramp(-1.57, -0.79, y) * 0.38);
	c *= rev_light(n);
	c = mix(c, c * vec3(0.74, 0.66, 0.95), smoothstep(0.0, 1.0, dusk) * 0.52);
	ALBEDO = c;
}
