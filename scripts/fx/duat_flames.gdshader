shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
// Anubis spell 4 (Chamas do Duat): low-opacity field of dark blue-black flames at the foot of the well,
// placed in front of the lowest blocks but behind the front sand dune. `amount` fades it in and out.
uniform float amount = 0.0;
uniform float opacity = 0.58;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 3.7);
		a *= 0.5;
	}
	return v;
}

// One licking flame tongue rooted at the bottom edge, `cx` in 0..1, `h` reach in screen heights.
float tongue(vec2 p, float cx, float w, float h, float seed, float speed) {
	float yy = clamp(p.y / h, 0.0, 1.0);
	float sway = (fbm(vec2(p.y * 3.2 + seed, TIME * speed * 0.35 + seed)) - 0.5) * 0.17 * yy
		+ (fbm(vec2(p.y * 7.5 - TIME * speed * 1.4, seed + 4.7)) - 0.5) * 0.06 * yy;
	float dx = abs(p.x - cx - sway);
	float breath = 0.85 + 0.30 * fbm(vec2(p.y * 5.0 - TIME * speed * 1.2, seed * 1.7));
	float width = w * (1.0 - yy * 0.9) * breath;
	float body = smoothstep(width, width * 0.15, dx) * smoothstep(0.0, 0.12, 1.0 - yy);
	float lick = fbm(vec2(p.x * 9.0 + seed, p.y * 6.5 - TIME * speed * 1.6));
	float burn = smoothstep(0.18, 0.75, body + (lick - 0.5) * 0.6 * (0.35 + yy));
	return burn * (1.0 - smoothstep(h * 0.68, h, p.y));
}

void fragment() {
	// p: x 0..1 across, y 0 at the bottom edge rising to 1 at the top of the quad
	vec2 p = vec2(UV.x, 1.0 - UV.y);
	float mask = 0.0;
	float cx[5] = float[5](0.10, 0.30, 0.50, 0.70, 0.90);
	float hh[5] = float[5](0.92, 1.04, 0.98, 1.06, 0.88);
	for (int i = 0; i < 5; i++) {
		float s = float(i) * 3.7 + 1.3;
		float cxw = cx[i] + (fbm(vec2(p.y * 1.7 + TIME * 0.18, s)) - 0.5) * 0.07;
		mask = max(mask, tongue(p, cxw, 0.16, hh[i], s, 0.75 + 0.08 * float(i)));
	}
	float cx2[4] = float[4](0.20, 0.40, 0.60, 0.80);
	for (int j = 0; j < 4; j++) {
		float s2 = float(j) * 5.1 + 11.0;
		float cxw2 = cx2[j] + (fbm(vec2(p.y * 2.4 + TIME * 0.24, s2)) - 0.5) * 0.06;
		mask = max(mask, tongue(p, cxw2, 0.085, 0.62, s2, 1.15));
	}
	float n = fbm(vec2(UV.x * 4.6, (1.0 - UV.y) * 2.6 - TIME * 0.45));
	float wash = smoothstep(0.0, 0.95, mask * 0.85 + n * 0.42 + (1.0 - UV.y) * 0.55 - 0.78);
	mask = clamp(max(mask, wash * 0.85), 0.0, 1.0);
	float glow = fbm(vec2(UV.x * 7.5 + n * 1.4, (1.0 - UV.y) * 5.0 - TIME * 0.85));
	vec3 black_blue = vec3(0.004, 0.006, 0.016);
	vec3 deep_blue = vec3(0.012, 0.032, 0.115);
	vec3 flame_blue = vec3(0.03, 0.10, 0.44);
	vec3 hot_blue = vec3(0.20, 0.48, 1.0);
	vec3 col = mix(deep_blue, black_blue, smoothstep(0.15, 0.65, mask));
	col = mix(col, flame_blue, smoothstep(0.55, 0.98, mask * (0.5 + glow * 0.75)));
	col += hot_blue * pow(clamp(mask * (0.35 + glow * 0.85), 0.0, 1.0), 4.0) * 0.60;
	// black ink / soot tones inside the flames (creator: "falta os tons ... de preto")
	float soot = fbm(vec2(UV.x * 11.0 + TIME * 0.10, (1.0 - UV.y) * 6.0 - TIME * 0.55));
	float ink = smoothstep(0.50, 0.78, soot * 0.72 + mask * 0.44);
	col = mix(col, vec3(0.0), ink * 0.88);
	ALBEDO = col;
	ALPHA = clamp(mask, 0.0, 0.95) * amount * opacity;
}
