shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/grains_common.gdshaderinc"
// One grain per halftone cell. Everything is computed here from INSTANCE_ID and the clock: one draw call, nothing on the CPU.
varying vec3 v_col;
varying float v_flat;
varying float v_rad;
varying vec2 v_at;

// walks to the still line of the wave nearest to p; returns the point and the direction across the line
vec2 settle(vec2 p, int n, float k, float turn, out vec2 across) {
	vec2 g = vec2(1.0, 0.0);
	for (int i = 0; i < 6; i++) {
		float f = standing(p, n, k, turn, g);
		vec2 st = f * g / (dot(g, g) + k * k * 0.06);
		p -= st * min(1.0, 14.0 / max(length(st), 1e-4));
	}
	across = g / max(length(g), 1e-5);
	return p;
}

// out of the photograph and out of the place of the words, on to a ridge round them
float frame_sd(vec2 p) { return sd_box(p - photo_box.xy, photo_box.zw, 18.0); }
vec2 clear_frame(vec2 p, float k, float rnd) {
	float sd = frame_sd(p);
	float want = 3.0 + rnd * rnd * 21.0;
	vec2 g = vec2(frame_sd(p + vec2(1.0, 0.0)), frame_sd(p + vec2(0.0, 1.0))) - sd;
	return p + normalize(g + 1e-4) * max(want - sd, 0.0) * k;
}
vec2 clear_room(vec2 p, float k, float rnd) {
	// straight out by the shortest way; the edge is uneven, so the distance is corrected on the way
	float want = 1.0 + rnd * rnd * 24.0;
	vec2 o = p;
	for (int i = 0; i < 3; i++) {
		float b = sd_box(p - ROOM_AT, ROOM, 60.0);
		vec2 g = vec2(sd_box(p - ROOM_AT + vec2(1.0, 0.0), ROOM, 60.0), sd_box(p - ROOM_AT + vec2(0.0, 1.0), ROOM, 60.0)) - b;
		p += normalize(g + 1e-4) * max(want - room_sd(p), 0.0);
	}
	return mix(o, p, k);
}

void vertex() {
	int cols = int(ceil(size.x / cell));
	ivec2 ic = ivec2(INSTANCE_ID % cols, INSTANCE_ID / cols);
	vec2 home = (vec2(ic) + 0.5) * cell;
	float r = h21(ic);
	vec2 r2 = h22(ic + 311);
	vec2 r3 = h22(ic + 7753);
	float u = ti - t_in(home, r);
	float v = to - t_out(home, r);
	vec2 huv = home / size;
	float lod = log2(cell) - 0.4 + px_lod();
	vec3 ca = textureLod(tex_a, huv, lod).rgb;
	vec3 cb = textureLod(tex_b, huv, lod).rgb;
	float ku = clamp(u / (LAND * mix(0.95, 1.24, r3.x)), 0.0, 1.0);
	float kv = clamp(v / LAND, 0.0, 1.0);
	// where the sand sits while the panel is gone: a ridge along the still lines, dense in the middle, loose at the sides
	vec2 rest = home + (r2 - 0.5) * 26.0;
	float hop_m = 0.0;
	if (figure > 0.5) {
		vec2 seed = home - centre + (r2 - 0.5) * cell * 1.6;
		vec2 na, nb;
		vec2 qa = settle(seed, fold_a, wave_a, turn_a, na);
		vec2 qb = settle(seed, fold_b, wave_b, turn_b, nb);
		float side = (r3.x + r3.y - 1.0);
		side = sign(side) * pow(abs(side), 1.35) * mix(8.5, 30.0, step(0.90, r2.x));
		float mk = clamp(morph * 1.5 - r * 0.5, 0.0, 1.0);
		hop_m = 4.0 * mk * (1.0 - mk);
		rest = mix(qa + na * side, qb + nb * side, ease_io(mk)) + centre;
		// the plate never stops trembling
		rest += vec2(sin(clock * 61.0 + r * 80.0), cos(clock * 53.0 + r2.x * 80.0)) * 0.55;
	}
	// the photograph: the grains of its place become it, the others make room for it and for the words
	float kc = 0.0;
	bool mine = false;
	vec3 cph = vec3(0.0);
	if (card_t > 0.0 && figure > 0.5) {
		vec4 ph = photo_px(home, 2.3);
		float inside = -sd_box(home - photo_box.xy, photo_box.zw, 18.0);
		mine = inside > r2.x * r2.x * 26.0 && ph.a > 0.4;
		cph = ph.rgb;
		if (mine) {
			kc = clamp((card_t - card_delay(home, r)) / CARD_FLY, 0.0, 1.0);
			rest = mix(rest, home, ease_io(kc));
		} else {
			rest = clear_frame(rest, ease_io((card_t - r * 0.2) / 0.6), r3.y);
			rest = clear_room(rest, ease_out((hand_k(rest.x, 0.10) - r * 0.06) / 0.34), r3.y);
		}
	}
	// up from the old panel, down on the new one
	vec2 p = mix(home, rest, ease_out(ku));
	p = mix(p, home, ease_io(kv));
	float z = 4.0 * ku * (1.0 - ku) * mix(26.0, 92.0, r2.x * r2.x) * step(0.0, u) + hop_m * mix(8.0, 30.0, r2.y) * step(0.999, ku);
	z = mix(z, 0.0, step(0.0, v)) + 4.0 * kv * (1.0 - kv) * mix(22.0, 70.0, r2.y * r2.y);
	z += 4.0 * kc * (1.0 - kc) * mix(14.0, 74.0, r2.y) * step(v, 0.0);
	p.y -= z;
	if (gust_f > -90000.0) {
		// the gust pushes the sand ahead of it
		float ahead = p.x + 0.72 * (size.y - p.y) - gust_f - 330.0;
		p += vec2(0.812, -0.584) * (1.0 - smoothstep(-60.0, 300.0, ahead)) * mix(0.3, 1.0, r2.y) * 130.0 * smoothstep(0.0, 0.2, gust_t);
	}
	float home_k = smoothstep(0.1, 0.6, kv);
	vec3 col = mix(ca, cb, home_k);
	float grain = cell * mix(0.30, 0.46, lum(col)) * mix(0.86, 1.16, r3.x);
	float full = cell * 0.74;
	float rad = mix(full, grain, smoothstep(0.0, 0.16, u));
	rad = mix(rad, full, smoothstep(0.72, 1.0, kv));
	rad *= 1.0 + z * 0.009;
	rad *= step(0.0, u) * step(v, LAND);
	// dark paint still has to read as sand on the dark plate
	float air = figure * smoothstep(0.2, 0.9, ku) * (1.0 - smoothstep(0.0, 0.5, kv));
	vec3 sand = mix(ink_2, ink_paper, r3.y * 0.5) * mix(0.62, 0.86, r2.y);
	col = mix(col, mix(sand, col, smoothstep(0.18, 0.55, lum(col))), air);
	v_col = col * mix(1.0, mix(0.90, 1.08, r3.y), air);
	if (mine) {
		// first a halftone dot of the photograph; once its neighbours are down, the plate shows it whole
		float seen = smoothstep(0.10, 0.80, kc);
		v_col = mix(v_col, mix(cph, cb, home_k), seen);
		rad = mix(rad, mix(cell * mix(0.18, 0.54, lum(cph)), full, smoothstep(0.86, 1.0, kc)) * (1.0 + z * 0.009), seen * step(v, 0.0));
		rad *= 1.0 - step(1.0, kc) * step(v, 0.0) * (1.0 - blown(home, r));
	}
	v_flat = max(1.0 - smoothstep(0.0, 0.10, u), smoothstep(0.8, 1.0, kv));
	v_rad = rad;
	VERTEX = p + VERTEX * 2.0 * (rad + 0.8);
	v_at = VERTEX;
}

void fragment() {
	vec2 d = (UV - 0.5) * vec2(2.0, -2.0) * (v_rad + 0.8);      // in pixels, y down
	float l = length(d);
	float a = 1.0 - smoothstep(v_rad - 0.5, v_rad + 0.5, l);
	float lit = mix(0.82 + 0.36 * dot(d / max(v_rad, 0.5), vec2(-0.55, -0.83)), 1.0, v_flat);
	COLOR = vec4(v_col * lit, a * gust_keep(v_at));
}
