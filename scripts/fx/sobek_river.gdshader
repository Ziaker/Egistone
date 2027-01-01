// The river that fills one row (Correnteza): front = 0 what passes behind the pebbles, 1 the little that passes before them. Everything is measured
// in the plane of the stones: across from the left edge of the board, up from the middle of the row. Film: docs/art-previews/correnteza-bola-2026-12-30.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_water.gdshaderinc"

uniform int front = 0;
uniform vec2 size = vec2(6.5, 1.3);
uniform vec4 peb[6];                // x, y, how round it is by now, how much the current breaks on it
uniform float f = 38.0;             // picture of the film
uniform float cu = 1.0;             // 1 to the right, -1 to the left
uniform float head = 0.0;           // how far the snout of the flood has come
uniform float lv = 1.0;             // how full the row is
uniform float bed = -0.47;          // where it ends below: higher in the last row, which the ground covers
uniform float am = 1.0;             // how rough

void fragment() {
	float t = f / 60.0;
	vec2 p = vec2((UV.x - 0.5) * size.x + 3.0, (0.5 - UV.y) * size.y);
	float X = p.x;
	float Y = p.y;
	float psi = Y;
	float near = 9.0;
	float bow = 0.0;
	for (int i = 0; i < 6; i++) {
		vec2 d = p - peb[i].xy;
		float r2 = d.x * d.x * 0.85 + d.y * d.y;
		psi -= d.y * (0.165 / max(r2, 0.165)) * (0.20 + 0.52 * peb[i].z);
		float l = sqrt(r2);
		near = min(near, l);
		bow = max(bow, ss(0.030, 0.006, abs(l - 0.425)) * ss(0.45, 0.95, d.x / max(l, 0.05) * -cu + d.y * 0.5) * peb[i].w);
	}
	// the level
	float s = cu > 0.0 ? X + 0.05 : 6.05 - X;
	float w = (sin(X * 3.1 - t * 17.0 * cu) * 0.035 + sin(X * 7.3 - t * 26.0 * cu + 1.0) * 0.018 + (wn(vec2(X * 1.4 - t * 6.0 * cu, t * 2.0)) - 0.5) * 0.13) * am;
	float n = head - s + (wn(vec2(Y * 3.6, X * 0.8 + t * 6.0)) - 0.5) * 1.5 * ss(2.2, 0.2, head - s);
	float nose = clamp(n, 0.0, 1.0);
	float prof = pow(max(nose * (2.0 - nose), 0.0), 0.55);
	float d = -0.5 + lv * prof + w * ss(0.1, 0.8, nose) - Y;
	float x1 = X - t * 9.0 * cu;
	float inside = ss(0.0, 0.012, d) * ss(bed - 0.035, bed + 0.035, Y + (wn(vec2(X * 2.3 - t * 5.0 * cu, 3.0)) - 0.5) * 0.13) * ss(-0.06, 0.0, X) * ss(6.06, 6.0, X);
	vec3 col;
	float a;
	if (front == 0) {
		float q = wn(vec2(x1 * 0.9, psi * 2.6 + t)) - 0.5;
		float en = max(ss(0.48, 0.24, X), ss(5.40, 5.62, X));
		col = through(SCREEN_UV, vec2(q * 1.2, q * 0.5), 0.4, 0.02);
		col = mix(col, vec3(0.122, 0.529, 0.565), en * 0.50 + 0.50);
		float s1 = wn(vec2(x1 * 0.50, psi * 4.4 + t * 0.5));
		col = mix(col, vec3(0.071, 0.337, 0.416), ss(0.50, 0.28, s1) * 0.55);
		col = mix(col, vec3(0.271, 0.702, 0.667), ss(0.52, 0.76, s1) * 0.70);
		for (int i = 0; i < 3; i++) {
			float k = float(i);
			float th = wn(vec2(x1 * (0.34 + 0.07 * k) + 7.0 * k, psi * (5.6 + 0.8 * k) + t * 0.5 + 3.3 * k));
			float mk = ss(0.46, 0.60, wn(vec2(x1 * 0.8 + 7.0 * k, psi * 3.0 + k)));
			col = mix(col, i == 1 ? vec3(0.56, 0.87, 0.816) : vec3(0.90, 0.985, 0.95), ss(0.075, 0.012, abs(th - 0.5)) * mk * 0.62 * ss(0.38, 0.62, near));
		}
		col = mix(col, vec3(0.051, 0.267, 0.337), en * 0.30);
		col = mix(col, vec3(0.051, 0.267, 0.337), ss(0.60, 0.40, near) * 0.50);
		col = mix(col, vec3(0.059, 0.290, 0.353), ss(0.16, 0.06, d) * 0.5);
		float gl = ss(0.45, 0.66, wn(vec2(x1 * 1.4, t)));
		col = mix(col, vec3(0.749, 0.933, 0.886), ss(0.008 + gl * 0.046, 0.0, d - 0.004) * gl * 0.85);
		a = inside * ss(0.0, 0.02, n);
	} else {
		float run = 1.0 - smoothstep(60.0, 67.0, f);
		float low = smoothstep(60.0, 66.0, f);
		float ins = ss(0.34, 0.42, near);
		float q = wn(vec2(x1 * 0.9, psi * 2.2 + t)) - 0.5;
		a = 0.03;
		col = mix(vec3(0.247, 0.690, 0.659), vec3(0.561, 0.863, 0.812), q + 0.5);
		float sn = ss(1.25, 0.10, n);                                        // the snout: thicker, torn
		a = max(a, sn * clamp(0.62 + q * 0.9, 0.0, 1.0) * 0.78);
		col = mix(col, vec3(0.114, 0.486, 0.525), sn * ss(0.05, -0.15, q) * 0.8);
		float l1 = wn(vec2(X * 1.7 - t * 12.0 * cu + q * 1.5, Y * 2.6 + n * 0.5));
		float lace = max(ss(0.060, 0.008, abs(l1 - 0.5)) * 0.6, ss(0.64, 0.76, l1 + sn * 0.08) * 0.75) * ss(0.30, 0.90, sn);
		col = mix(col, vec3(0.918, 0.980, 0.949), lace);
		a = max(a, lace * 0.92);
		for (int i = 0; i < 2; i++) {
			float k = float(i);
			float th = wn(vec2(x1 * (0.36 + 0.06 * k) + 21.0 + 12.0 * k, psi * (5.0 + k) + t * 0.5));
			float mk = ss(0.50, 0.62, wn(vec2(x1 * 0.8 + 21.0 * k, psi * 3.0 + 4.0))) * (ins * 0.85 + 0.15) * run;
			float h = ss(0.060, 0.010, abs(th - 0.5)) * mk * max(ss(0.40, 0.60, near), 0.25);
			col = mix(col, vec3(0.914, 1.0, 0.973), h);
			a = max(a, h * 0.75);
		}
		float bw = bow * run * ss(0.40, 0.56, wn(p * 5.0 + t * 7.0));
		col = mix(col, vec3(0.957, 1.0, 0.984), bw);
		a = max(a, bw * 0.70);
		float lw = ss(0.42, 0.64, wn(vec2(x1 * 1.5, t * 1.5)));
		float ln = low * ss(95.0, 80.0, f) * 0.85 * ss(0.0, 0.010, d) * ss(0.010 + lw * 0.042, 0.004 + lw * 0.020, d) * lw * ss(0.15, 0.9, n);
		col = mix(col, vec3(0.941, 1.0, 0.976), ln);
		a = max(a, ln * 0.88);
		float dk = ss(0.030, 0.055, d) * ss(0.12, 0.06, d) * low;
		col = mix(col, vec3(0.102, 0.435, 0.478), dk * 0.8);
		a = max(a, dk * 0.32);
		a *= inside * ss(0.0, 0.10, n);
	}
	ALBEDO = to_light(col);
	ALPHA = clamp(a, 0.0, 1.0);
}
