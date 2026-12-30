shader_type canvas_item;
render_mode unshaded;
// Set's living title. One pass over the creator's painting: at rest it is exactly the original art.
//   the sky drifts and is repainted in place, the sun breathes heat, his hand strikes the drum and the skin rings.
// Mask: R sky that moves, B Set and the rock (the wind-blown grains read it too). All positions in art px.
uniform sampler2D art : filter_linear, repeat_disable;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D sky_tex : filter_linear, repeat_disable;      // the painting without Set
uniform sampler2D hand_tex : filter_linear, repeat_disable;     // the hand alone
uniform sampler2D skin_tex : filter_linear, repeat_disable;     // the drum under the hand
uniform vec2 rect_size = vec2(720.0, 1280.0);
uniform vec2 art_size = vec2(941.0, 1672.0);
uniform float gust = 0.0;
uniform float cycle = 0.5;                       // 0.5 = the sky as painted
uniform bool clouds_on = true;
uniform bool heat_on = true;
uniform bool beat_on = true;
uniform float halo_amt = 1.0;
uniform vec2 beat_age = vec2(100.0);             // seconds since the last two strikes
uniform vec2 beat_amp = vec2(0.0);
uniform float lift = 0.0;                        // the arm: 1 in the air, 0 on the skin, a little below 0 as it lands
// sandstorm: the same gust as the grains (title_sand.gdshader), as sheets of dust behind and in front of him
uniform bool storm_on = true;
const vec2 SUN = vec2(690.0, 573.0);
const float SUN_R = 168.0;
const vec4 HAND = vec4(600.0, 820.0, 260.0, 220.0);
const vec2 ELBOW = vec2(792.0, 846.0);
uniform vec2 skin_c = vec2(633.5, 1018.0);
uniform vec2 skin_r = vec2(136.0, 198.0);
uniform float skin_a = 0.830;
const vec2 HIT = vec2(700.0, 985.0);

float soft(vec2 q) {
	vec2 w = q + vec2(60.0 * sin(q.y * 0.011 + 1.7), 50.0 * sin(q.x * 0.009 + 0.4));
	return (sin(w.x * 0.0121 + w.y * 0.0067) + sin(w.y * 0.0149 - w.x * 0.0073 + 2.1)) * 0.5;
}

vec3 sky(vec2 p) {
	p.x = art_size.x - 1.0 - abs(art_size.x - 1.0 - abs(p.x));     // past the edge of the paper the sky folds back
	return texture(sky_tex, p / art_size).rgb;
}

vec4 hand(vec2 p) {
	vec2 u = (p - HAND.xy) / HAND.zw;
	return u.x > 0.0 && u.x < 1.0 && u.y > 0.0 && u.y < 1.0 ? texture(hand_tex, u) : vec4(0.0);
}

// The arm comes off the skin towards the viewer: it grows, swings from the elbow and goes up. From where a pixel is now to
// where it was painted; the pull fades to nothing at the elbow, so the piece never comes apart from the arm.
vec2 arm_from(vec2 p) {
	vec2 q = p;
	for (int i = 0; i < 4; i++) {
		float w = smoothstep(826.0, 906.0, q.y + 1.3 * max(744.0 - q.x, 0.0)) * lift;
		float an = -0.17 * w;
		vec2 d = (p - ELBOW - vec2(-6.0, -36.0) * w) / (1.0 + 0.19 * w);
		q = ELBOW + vec2(cos(an) * d.x - sin(an) * d.y, sin(an) * d.x + cos(an) * d.y);
	}
	return q;
}

#include "title_storm.gdshaderinc"

void fragment() {
	float s = max(rect_size.x / art_size.x, rect_size.y / art_size.y);
	vec2 p = (UV * rect_size - rect_size * 0.5) / s + art_size * 0.5;
	vec3 col = texture(art, p / art_size).rgb;
	vec3 mk = texture(mask, p / art_size).rgb;
	float m = mk.r;
	if (m > 0.004) {
		vec2 dv = p - SUN;
		float r = length(dv);
		if (clouds_on) {
			// two copies half a cycle apart: each jumps back while the other shows, blot by blot
			float c1 = fract(cycle);
			float c2 = fract(cycle + 0.5);
			float blot = clamp((texture(noise_tex, p / 620.0).r * 0.7 + texture(noise_tex, p / 210.0 + 0.37).g * 0.3 - 0.5) * 1.7 + 0.5, 0.0, 1.0) * 0.55;
			float w1 = smoothstep(blot, blot + 0.45, 1.0 - abs(c1 * 2.0 - 1.0));
			vec2 reach = vec2(-58.0, 17.0) * smoothstep(SUN_R - 6.0, SUN_R + 110.0, r) * smoothstep(120.0, 330.0, p.y);
			vec2 bn = vec2(soft(p + vec2(t * 16.0, -t * 9.0)), soft(p.yx + vec2(t * 11.0, 400.0 + t * 13.0))) * vec2(8.0, 6.0) * smoothstep(SUN_R, SUN_R + 90.0, r);
			vec3 a = sky(p + bn - (c1 * 2.0 - 1.0) * reach);
			vec3 b = sky(p + bn - (c2 * 2.0 - 1.0) * reach);
			col += m * (mix(b, a, w1) - sky(p));
		}
		if (heat_on && r > SUN_R * 0.75 && r < SUN_R + 46.0) {
			float an = atan(dv.y, dv.x);
			float w = sin(an * 13.0 + t * 1.9) + 0.8 * sin(an * 21.0 - t * 2.6) + 0.6 * sin(an * 34.0 + t * 3.4);
			float k = exp(-pow((r - SUN_R) / 12.0, 2.0));
			col += m * (sky(p + dv / r * w * 1.5 * k) - sky(p));
		}
		float breathe = 0.5 + 0.5 * sin(t * 0.78);
		float paper = texture(noise_tex, p / 330.0).r;
		float out_r = max(r - SUN_R, 0.0);
		float h = exp(-out_r / mix(46.0, 105.0, breathe)) * mix(0.10, 0.44, breathe) * (0.72 + 0.56 * paper) * m * halo_amt;
		col = 1.0 - (1.0 - col) * (1.0 - vec3(1.0, 0.72, 0.30) * h * 0.62);
	}
	bool blowing = storm_on && gust_age < 6.5;
	float line = 0.0;
	if (blowing) {
		line = threads(p);
		float behind = 1.0 - mk.b;                                  // right up to his ink line, and over the ruins
		if (behind > 0.004) {
			vec2 w = storm(p, UV.x, 1.0, 1.0, 0.13);
			float paper = mix(0.42, 1.0, smoothstep(170.0, 420.0, p.y));           // the name stays readable
			vec3 c = mix(DUST_DARK, DUST_LIGHT, clamp((w.y - 0.20) * 1.45 + line * 0.16, 0.0, 1.0));
			c *= 1.0 - 0.16 * 4.0 * w.x * (1.0 - w.x);                          // the wash dries darker at its edge
			// on his ink line only the share of sky in the pixel turns to dust, so no light rim of the old sky is left
			vec3 was = mix(col, sky(p), smoothstep(0.0, 0.25, mk.b));
			col = max(col + (c - was) * w.x * behind * paper * mix(0.88, 1.0, smoothstep(0.0, 0.25, mk.b)), vec3(0.0));
		}
	}
	vec2 hu = (p - HAND.xy) / HAND.zw;
	bool near_hand = hu.x > 0.0 && hu.x < 1.0 && hu.y > 0.0 && hu.y < 1.0;
	vec2 d = p - skin_c;
	vec2 e = vec2(cos(skin_a) * d.x + sin(skin_a) * d.y, -sin(skin_a) * d.x + cos(skin_a) * d.y) / skin_r;
	float in_skin = 1.0 - smoothstep(0.93, 0.975, length(e));
	if (beat_on && (in_skin > 0.0 || near_hand) && (beat_age.x < 1.8 || abs(lift) > 0.002)) {
		vec2 hd = HIT - skin_c;
		vec2 eh = vec2(cos(skin_a) * hd.x + sin(skin_a) * hd.y, -sin(skin_a) * hd.x + cos(skin_a) * hd.y) / skin_r;
		vec2 ev = e - eh;
		float hr = length(ev) * 165.0 + 0.001;                   // art px measured on the skin itself: the rings lie on it, tilted
		vec2 hv = p - HIT;
		float ang = atan(ev.y, ev.x);
		float rough = texture(noise_tex, p / 340.0).g;
		float wob = 3.0 * sin(ang * 5.0 + 1.0) + 6.0 * (rough - 0.5);
		float wave = 0.0;
		float ink = 0.0;
		for (int i = 0; i < 2; i++) {
			float a = i == 0 ? beat_age.x : beat_age.y;
			float k = i == 0 ? beat_amp.x : beat_amp.y;
			if (a > 1.6) {
				continue;
			}
			float front = 34.0 + 560.0 * a * (1.0 - 0.30 * a);
			wave += k * smoothstep(front + 26.0, front - 20.0, hr) * sin(hr * 0.095 - a * 50.0) * exp(-a * 3.6);
			// three pen lines run out over the skin, thinner and more broken as they go
			for (int j = 0; j < 3; j++) {
				float at = front - 27.0 * float(j) - wob * smoothstep(40.0, 150.0, front);
				float wide = mix(3.4, 1.0, clamp(a * 1.9, 0.0, 1.0)) * (1.0 - 0.24 * float(j));
				float line = 1.0 - smoothstep(wide * 0.55, wide * 0.55 + 1.3, abs(hr - at));
				float dash = smoothstep(-0.25, 0.15, sin(ang * (7.0 + 2.0 * float(j)) + float(j) * 2.1 + rough * 5.0) + 0.75 - a * 1.5);
				ink = max(ink, k * line * dash * smoothstep(46.0, 62.0, at) * (1.0 - smoothstep(0.35, 0.85, a)));
			}
			// the slap: short strokes thrown out around the fingers
			float slot = ang * 2.0690 + 0.35;                       // 13 around, none like the next
			float id = floor(slot);
			float rnd = fract(sin(id * 12.9898 + 4.1) * 437.58);
			float ray = abs(fract(slot) - 0.35 - 0.3 * rnd);
			float hl = length(hv);
			float r0 = 98.0 + 26.0 * rnd + 260.0 * a;
			float len = (20.0 + 34.0 * rnd) * (1.0 - smoothstep(0.06, 0.20, a));
			float u = clamp((hl - r0) / max(len, 1.0), 0.0, 1.0);
			float px = ray * hl / 2.0690;                           // art px from the axis of the stroke: thick inside, a point outside
			ink = max(ink, k * step(r0, hl) * step(hl, r0 + len) * smoothstep(1.0, 0.0, px - 2.6 * (1.0 - u)) * (1.0 - smoothstep(0.12, 0.20, a)));
		}
		vec4 sk = near_hand ? texture(skin_tex, hu) : vec4(0.0);
		vec2 pd = p + hv / (length(hv) + 0.001) * wave * 5.0 * in_skin * (1.0 - sk.a);
		vec3 base = texture(art, pd / art_size).rgb;
		float clear = max(smoothstep(0.0, 0.30, lift), smoothstep(0.0, 0.05, -lift));     // the painted shadow and ink line leave the skin with the hand
		base = mix(base, sk.rgb, max(near_hand ? texture(hand_tex, hu).a : 0.0, sk.a * clear));
		base *= 1.0 + vec3(0.10, 0.12, 0.15) * wave * in_skin;
		base = mix(base, vec3(0.33, 0.15, 0.12), clamp(ink, 0.0, 0.88) * in_skin);
		// its shadow stays on the skin, lower and softer the higher the hand is
		vec2 away = vec2(7.0, 31.0) * max(lift, 0.0);
		float soft_r = 3.0 + 17.0 * max(lift, 0.0);
		float sh = 0.0;
		for (int i = 0; i < 12; i++) {
			float an = float(i) * 2.39996;
			sh += hand(p - away + vec2(cos(an), sin(an)) * soft_r * sqrt((float(i) + 0.5) / 12.0)).a;
		}
		base *= 1.0 - vec3(0.24, 0.35, 0.40) * (sh / 12.0) * clear * in_skin;
		vec4 h1 = hand(arm_from(p));
		// above the elbow line the painting itself is the arm
		vec3 done = mix(base, h1.rgb, h1.a);
		col = near_hand || in_skin > 0.0 ? mix(col, done, near_hand ? smoothstep(HAND.y + 1.0, HAND.y + 7.0, p.y) : 1.0) : col;
	}
	if (blowing) {
		// and in front of him: thin at the head, heavy at the feet
		vec2 w = storm(p + vec2(300.0, 60.0), UV.x, 1.6, 1.25, 0.57);
		float low = mix(0.16, 0.62, smoothstep(520.0, 1350.0, p.y)) * smoothstep(230.0, 480.0, p.y);
		col = mix(col, mix(DUST_DARK * 1.12, DUST_LIGHT, clamp((w.y - 0.15) * 1.3, 0.0, 1.0)), w.x * low * (0.55 + 0.45 * w.y));
		col = mix(col, DUST_LIGHT, line * w.x * 0.20 * smoothstep(230.0, 480.0, p.y));
	}
	COLOR = vec4(col, 1.0);
}
