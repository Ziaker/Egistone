shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/trans_common.gdshaderinc"
#include "res://prototypes/transicoes/card_common.gdshaderinc"
// "Ebru": the painting becomes ink floating on water and a comb is dragged through it. A stroke only pushes along its own
// direction, by an amount that depends on the distance across it (Lu, Jaffer et al., Mathematical Marbling, 2012), so it
// can be undone: the panel is combed into feathers and combed back without losing a pixel.
uniform float long_trip = 1.0;
uniform float drift = 0.0;   // the inks slide along the feathers, always the same way
uniform float inked = 0.0;   // 0 the painting, 1 flat inks
uniform float swap = 0.0;    // 0 old panel, 1 new one
uniform float load_k = 0.0;
uniform float eye = 0.0;     // the whirl in the middle, 0..1
uniform vec2 eye_at = vec2(360.0, 640.0);
uniform float rush = 0.0;    // 1 while the comb moves: the pen lines stay light, so nothing flickers
// The photograph opens inside drops of ink let fall one within the other; a needle pulls them into petals, one by one, as the
// game loads ("hatip" ebru, Istanbul, 18th century). Photograph and words arrive as feathers and are combed straight.
uniform float rings[6];      // radius of each drop, from the window outwards
uniform float needle = 0.0;  // petals already drawn
uniform float tangle = 1.0;  // photograph: 1 feathers, 0 straight
uniform float knot = 1.0;    // words: the same
uniform float slip = 0.0;    // the paper label, 0..1
const float PETALS = 18.0;

float sm(float x) { x = clamp(x, 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }

// progress of a stroke at a point: the comb reaches it `along` px after it starts; `a` in, `b` out
float pass_k(float along, float a, float b, float dur, float speed) {
	return sm((ti - a - along / speed) / dur) * (1.0 - sm((to - b - along / speed) / dur));
}
float tine(vec2 p, vec2 n, float spacing, float off) {
	return abs(fract((dot(p, n) + off) / spacing) - 0.5) * spacing;
}
vec2 comb(vec2 p, vec2 dir, float spacing, float off, float push, float soft) {
	float d = 0.5 * spacing - tine(p, vec2(-dir.y, dir.x), spacing, off);
	return p - dir * push * soft / (d + soft);
}
vec2 stir(vec2 p, vec2 c, float r, float push, float soft) {
	vec2 q = p - c;
	float l = length(q);
	float a = -push * soft / (abs(l - r) + soft) / max(l, 60.0);
	float s = sin(a), k = cos(a);
	return c + vec2(q.x * k - q.y * s, q.x * s + q.y * k);
}
// how far the needle has pulled the ink outwards here
float petal(vec2 q, float r) {
	float s = fract(atan(q.x, -q.y) / 6.2831853 + 1.0) * PETALS;
	float on = sm(needle - floor(s));
	float d = abs(fract(s) - 0.5) * 2.0;             // 0 under the needle, 1 halfway to the next petal
	return 42.0 * (1.0 - d) * (1.0 - d) / (1.0 + 3.2 * d) * on * smoothstep(0.84, 1.02, r / max(rings[0], 1.0)) * (1.0 - smoothstep(10.0, 90.0, r - rings[5]));
}
// a drop pushes everything round it outwards and keeps its area
vec2 before_drop(vec2 p) {
	vec2 q = p - photo_box.xy;
	float r = max(length(q), 1e-3);
	float rp = max(r - petal(q, r), rings[5]);
	return photo_box.xy + q / r * sqrt(max(rp * rp - rings[5] * rings[5], 0.0));
}
vec2 undo(vec2 p, out float stirred) {
	float up = size.y - p.y + (p.x - size.x * 0.5) * 0.25;
	if (long_trip < 0.5) {
		// one comb crosses the picture and the next panel follows it
		float k = sm((ti - up / 2900.0) / 0.17) * (1.0 - sm((ti - 0.19 - up / 2900.0) / 0.24));
		stirred = k;
		p.x += sin(p.y * 0.016) * 22.0 * k;
		return comb(p, normalize(vec2(-0.12, -1.0)), 92.0, 20.0, 330.0 * k, 13.0);
	}
	float down = p.y;
	float k1 = pass_k(up, 0.00, 0.62, 0.26, 4200.0);
	float k2 = pass_k(p.x, 0.20, 0.36, 0.30, 3400.0);
	float k3 = pass_k(size.x - p.x, 0.34, 0.36, 0.30, 3400.0);
	float k4 = pass_k(down, 0.50, 0.12, 0.28, 4200.0);
	stirred = clamp(k1 + k2 + k3 + k4, 0.0, 1.0);
	// last stroke first
	if (rings[5] > 0.5) {
		p = before_drop(p);
	}
	p = stir(p, eye_at, 190.0, 430.0 * eye, 74.0);
	p.x += sin(p.y * 0.0098 + 0.6) * 50.0 * k4;
	p = comb(p, vec2(0.0, 1.0), 102.0, 9.0, 190.0 * k4, 19.0);
	p = comb(p, vec2(1.0, 0.0), 250.0, 40.0, -280.0 * k3, 52.0);
	p = comb(p, vec2(1.0, 0.0), 250.0, 165.0, 280.0 * k2, 52.0);
	p = comb(p, normalize(vec2(-0.18, 1.0)), 270.0, 60.0, 280.0 * k1, 62.0);
	return p;
}
vec2 fold(vec2 uv) { return 1.0 - abs(mod(uv, 2.0) - 1.0); }

vec3 ink_of(float i) {
	int k = int(mod(i, 6.0));
	return k == 0 ? ink_paper : (k == 1 ? ink_2 : (k == 2 ? ink_1 : (k == 3 ? ink_5 : (k == 4 ? ink_4 : ink_3))));
}

vec3 lay_card(vec3 col, vec2 px) {
	vec2 q45 = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 7.0;
	float dt = length(fract(q45) - 0.5);
	vec2 q = px - photo_box.xy;
	float r = length(q);
	float rp = r - petal(q, r);
	if (rings[5] > 0.5 && rp < rings[5] + 4.0) {
		vec3 inks[6] = { ink_paper, ink_line, ink_2, ink_1, ink_paper, ink_3 };
		for (int i = 5; i >= 0; i--) {
			col = mix(col, inks[i], 1.0 - smoothstep(rings[i] - 0.7, rings[i] + 0.7, rp));
			// a pen line on every edge, engraved lines inside the two wide drops
			float pw = mix(0.35, 1.25, vnoise(px * 0.03 + float(i) * 9.0));
			col = mix(col, ink_line, (1.0 - smoothstep(pw - 0.5, pw + 0.7, abs(rp - rings[i]))) * step(1.0, rings[i]) * 0.88);
			if (i == 5 || i == 3) {
				float band = step(rp, rings[i]) * step(rings[i - 1], rp);
				float cutk = smoothstep(rings[i - 1], rings[i], rp);
				float ln = abs(fract((rings[i] - rp) / 4.4) - 0.5);
				float lw = 0.30 * cutk * smoothstep(0.35, 0.60, vnoise(vec2(atan(q.y, q.x) * 7.0, float(i))));
				col = mix(col, ink_line, band * (1.0 - smoothstep(lw - 0.10, lw + 0.10, ln)) * step(0.03, lw) * 0.75);
			}
		}
		// paper of the window, warmer towards its rim
		float win = 1.0 - smoothstep(rings[0] - 1.6, rings[0], rp);
		float warm = smoothstep(rings[0] - 84.0, rings[0], rp) * 0.62;
		col = mix(col, ink_2, win * (1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(warm))) * step(0.01, warm));
	}
	if (tangle < 0.999) {
		vec2 pc = comb(px, vec2(0.0, 1.0), 64.0, 9.0, 260.0 * tangle, 12.0);
		pc = comb(pc, vec2(1.0, 0.0), 88.0, 31.0, -220.0 * tangle, 18.0);
		float win = 1.0 - smoothstep(rings[0] - 1.6, rings[0], rp);
		float come = smoothstep(1.0, 0.80, tangle);
		// a cut-out piece throws a shadow of dots on the paper, and once straight it steps over the rim
		float shade = photo_px(pc - vec2(12.0, 20.0), 4.0).a * cut_out * 0.62 * come;
		col = mix(col, mix(ink_line, ink_5, 0.35), win * (1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(shade))) * step(0.01, shade) * 0.85);
		vec4 ph = photo_px(pc, tangle * 2.0);
		float over = clamp((0.62 - tangle) / 0.42, 0.0, 1.0);      // what steps over the rim comes in dots, never see-through
		float lies = max(win, cut_out * (over >= 1.0 ? 1.0 : smoothstep(-0.10, 0.10, 0.80 * sqrt(over) - dt) * step(0.01, over)));
		float grain = smoothstep(-0.10, 0.10, 0.80 * sqrt(come) - dt);
		col = mix(col, ph.rgb, ph.a * lies * (come >= 1.0 ? 1.0 : grain));
	}
	// the needle, at the petal it is drawing
	if (needle > 0.01 && needle < PETALS - 0.01 && rings[5] > 0.5) {
		float a = (floor(needle) + 0.5) / PETALS * 6.2831853;
		vec2 tip = photo_box.xy + vec2(sin(a), -cos(a)) * (rings[5] - 26.0 + 64.0 * sm(fract(needle)));
		float nd = length(px - tip);
		col = mix(col, ink_paper, 1.0 - smoothstep(6.0, 7.4, nd));
		col = mix(col, ink_line, 1.0 - smoothstep(3.6, 5.0, nd));
	}
	if (slip > 0.001) {
		// label of an old marbled book: cream paper, double rule, words
		vec2 pl = px + vec2(0.0, sin((px.x + 20.0) * 0.0413) * 54.0 * knot);
		pl.x += sin(px.y * 0.030) * 22.0 * knot;
		vec2 at = words_box.xy + vec2(0.0, 12.0);
		vec2 hs = vec2(words_box.z + 26.0, (words_box.w + 46.0) * slip);
		float torn = (vnoise(pl * 0.07) - 0.5) * 3.4;
		float sd = sd_box(pl - at, hs, 9.0) + torn;
		float under = sd_box(pl - at - vec2(9.0, 12.0), hs, 9.0) + torn;
		float hl = abs(fract((px.x + px.y) / 5.0) - 0.5);
		col = mix(col, ink_line, (1.0 - smoothstep(-0.7, 0.7, under)) * (1.0 - smoothstep(0.22, 0.38, hl)) * 0.9);
		vec3 paper = mix(ink_paper, ink_2, 0.10 + 0.10 * vnoise(pl * 0.02));
		paper = mix(paper, ink_1, (1.0 - smoothstep(0.9, 2.0, abs(sd + 11.0))) * 0.9);
		paper = mix(paper, ink_1, (1.0 - smoothstep(0.2, 1.1, abs(sd + 17.0))) * 0.8);
		vec4 w = words_px(pl) * smoothstep(0.9, 1.0, slip);
		paper = paper * (1.0 - w.a) + w.rgb;
		float on;
		float ds = wait_dots(px, words_box.xy + vec2(0.0, words_box.w + 24.0), load_card, on);
		paper = mix(paper, mix(mix(ink_paper, ink_line, 0.45), ink_1, on), ds * smoothstep(0.25, 0.0, knot));
		col = mix(col, paper, 1.0 - smoothstep(-0.7, 0.7, sd));
		col = mix(col, ink_line, (1.0 - smoothstep(0.6, 1.7, abs(sd))) * 0.9);
	}
	return col;
}

// which ink: the tone of the paint and the place on the water
float band_at(vec2 p, float who) {
	vec2 uv = fold((p + vec2(0.0, drift)) / size);
	float tone = lum(textureLod(tex_a, uv, 5.0 + px_lod()).rgb);
	if (swap > 0.0) {
		tone = mix(tone, lum(textureLod(tex_b, uv, 5.0 + px_lod()).rgb), who);
	}
	return (1.0 - tone) * 3.0 + (p.y + drift) / 176.0;
}

// the drawing on the water at one point: flat inks and the pen lines that the tines turn into feathers. `w`, `fw` = how fast
// the bands and the lines change across the sample; `wet` = how much of it is flat ink
vec3 drawn(float s, vec2 p, vec2 px, vec3 pic, float w, float fw, float stirred, float wet) {
	vec3 col = pic;
	if (wet > 0.001) {
		// the edge between two inks is a halftone seam where there is room for dots, a clean edge where the comb packs them, and
		// their mean where they get thinner than a pixel
		float n = floor(s), f = fract(s);
		vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 7.0;
		float dt = length(fract(q) - 0.5);
		float dots = 1.0 - smoothstep(-0.10, 0.10, dt - 0.74 * sqrt(smoothstep(0.42, 1.0, f)));
		vec3 i0 = ink_of(n), i1 = ink_of(n + 1.0), im = ink_of(n - 1.0);
		vec3 edge = mix(i0, i1, clamp((f + 0.5 * w - 1.0) / w, 0.0, 1.0));      // box filter of the bands over the sample
		edge = mix(edge, im, clamp((0.5 * w - f) / w, 0.0, 1.0));
		vec3 fl = mix(mix(i0, i1, dots), edge, smoothstep(0.006, 0.013, w));
		vec3 mean = mix((i0 + i1 + im) / 3.0, vec3(0.72, 0.48, 0.43), smoothstep(0.8, 1.8, w));
		col = mix(pic, mix(fl, mean, smoothstep(0.55, 1.1, w)), wet);
	}
	float h = (p.y + drift) / 22.0;
	float dens = 1.0 - smoothstep(0.16, 0.42, fw);
	float nz = vnoise(p * 0.02 + 5.0);
	float th = min(mix(0.045, 0.15, nz), mix(0.7, 1.7, nz) * fw);
	float ln = 1.0 - smoothstep(th - fw * 0.8, th + fw * 0.8, abs(fract(h) - 0.5));
	return mix(col, ink_line, ln * dens * mix(0.90, 0.22, rush) * smoothstep(0.05, 0.55, stirred));
}

void fragment() {
	vec2 px = UV * size;
	float stirred;
	vec2 p = undo(px, stirred);
	vec2 gx = dFdx(p) / size, gy = dFdy(p) / size;
	vec2 uv = fold((p + vec2(0.0, drift)) / size);
	vec3 a = textureGrad(tex_a, uv, gx, gy).rgb;
	vec3 b = textureGrad(tex_b, uv, gx, gy).rgb;
	float up = size.y - px.y + (px.x - size.x * 0.5) * 0.25;
	float who = long_trip > 0.5 ? swap - (vnoise(p * 0.010 + 31.0) * 0.9 + 0.05) : ti - 0.18 - up / 2900.0 - (vnoise(p * 0.02) - 0.5) * 0.05;
	who = clamp(who / max(fwidth(who), 1e-5) + 0.5, 0.0, 1.0);      // the border between the two panels is as smooth as the ink
	vec3 pic = mix(a, b, who);
	// past the edge of the painting there is only ink on the water
	vec2 beyond = abs(p + vec2(0.0, drift) - size * 0.5) - size * 0.5;
	float wet = long_trip > 0.5 ? max(inked, smoothstep(-6.0, 6.0, max(beyond.x, beyond.y)) * smoothstep(0.02, 0.10, stirred)) : inked;
	float s0 = band_at(p, who);
	float blur = 1.0 + 5.0 * rush;      // thin threads of ink blur while the comb runs
	float w = clamp(length(vec2(dFdx(s0), dFdy(s0))) * 1.25 * blur, 1e-4, 4.0);
	float fw = max(length(vec2(dFdx(p.y), dFdy(p.y))) / 22.0, 1e-4);
	vec3 col = vec3(0.0);
	if (max(w * 2.0, fw) < 0.09) {
		col = drawn(s0, p, px, pic, w, fw, stirred, wet);
	} else {
		// where the comb packs the inks into a few pixels, four points of the pixel instead of one
		vec2 at[4] = { vec2(-0.125, -0.375), vec2(0.375, -0.125), vec2(0.125, 0.375), vec2(-0.375, 0.125) };
		vec2 ps[4];
		float ss[4], st[4];
		vec2 sr = vec2(1e9, -1e9), hr = vec2(1e9, -1e9);
		for (int i = 0; i < 4; i++) {
			ps[i] = undo(px + at[i], st[i]);
			ss[i] = band_at(ps[i], who);
			sr = vec2(min(sr.x, ss[i]), max(sr.y, ss[i]));
			hr = vec2(min(hr.x, ps[i].y), max(hr.y, ps[i].y));
		}
		float ws = clamp((sr.y - sr.x) * 0.66 * blur, 1e-4, 4.0);
		float hs = max((hr.y - hr.x) / 22.0 * 0.66, 1e-4);
		for (int i = 0; i < 4; i++) {
			col += drawn(ss[i], ps[i], px, pic, ws, hs, st[i], wet) * 0.25;
		}
	}
	if (card_t > -0.5) {
		col = lay_card(col, px);
	} else if (eye > 0.01) {
		// the sun in the eye of the whirl opens with the loading
		vec2 c = px - size * 0.5;
		float an = atan(c.y, c.x);
		float sr = mix(20.0, 78.0, load_k * (2.0 - load_k)) * smoothstep(0.35, 1.0, eye);
		float r = length(c) + (sin(an * 3.0 + 0.7) * 1.6 + sin(an * 5.0 - 1.1) * 1.1) * sr / 78.0;
		float ringk = smoothstep(sr + 30.0, sr, r);
		vec2 qs = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 6.0;
		float halo = 1.0 - smoothstep(-0.1, 0.1, length(fract(qs) - 0.5) - 0.74 * sqrt(ringk));
		col = mix(col, ink_paper, halo);
		col = mix(col, ink_line, 1.0 - smoothstep(sr + 1.6, sr + 3.0, r));
		col = mix(col, ink_1, 1.0 - smoothstep(sr - 0.8, sr + 0.6, r));
	}
	COLOR = vec4(col, long_trip < 0.5 && who > 0.5 ? smoothstep(0.0, 0.004, stirred) : gust_keep(px));
}
