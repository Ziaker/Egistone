shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/suns_common.gdshaderinc"
// One quad per dot, from the middle outwards. Small it is a halftone dot; close to the camera it is the sun sign of the
// red stone (a disc with its heart), printed flat: halftone on the lit side, engraved rays on the shaded rim.
varying flat vec3 v_col;
varying flat vec3 v_heart;
varying flat vec3 v_ink;
varying flat float v_rad;
varying flat float v_kind;
varying flat float v_seed;
varying vec2 v_at;

vec3 pal(int k) {
	k = k % 6;
	return k == 0 ? ink_2 : (k == 1 ? ink_1 : (k == 2 ? ink_4 : (k == 3 ? ink_paper : (k == 4 ? ink_3 : ink_5))));
}
vec3 pal_heart(int k) {
	k = k % 6;
	return k == 0 ? ink_1 : (k == 1 ? ink_paper : (k == 2 ? ink_2 : (k == 3 ? ink_5 : (k == 4 ? ink_paper : ink_2))));
}

void vertex() {
	float slide = fract(travel);
	int id = INSTANCE_ID - int(floor(travel));
	float n = float(INSTANCE_ID) + slide;
	float r = R0 * exp(growth * n);
	float an = float(id) * GOLDEN;
	vec2 pos = centre + r * vec2(cos(an), sin(an));      // the sunflower stays where the finger was: moving it all would flicker
	float full = sqrt(1.81 * growth) * r * 1.07;
	// each dot pops when the wave of the tap reaches it
	float u = ti - length(pos - origin) / 2600.0 - 0.02;
	float k = clamp(u / 0.26, 0.0, 1.0);
	float q = k - 1.0;      // pow() of a negative number is undefined on some phones
	float pop = k <= 0.0 ? 0.0 : 1.0 + 2.2 * q * q * q + 1.2 * q * q;
	float rad = full * pop;
	// thrown outwards by the opening of the next panel
	if (hole > 0.0) {
		float e = length(pos - centre_out);
		float push = smoothstep(hole + full * 3.0, hole - full, e) * hole_k;
		rad *= 1.0 - push;
		pos += normalize(pos - centre_out + 1e-4) * push * full;
	}
	float lod = clamp(log2(full * 1.3) + px_lod(), 0.0, 9.0);
	vec3 a = textureLod(tex_a, pos / size, lod).rgb;
	// dots that came out of the middle after the start never belonged to the panel
	float own = max(long_trip * smoothstep(0.35, 1.1, ti), id < 0 ? long_trip : 0.0);
	int arm = ((id % 13) + 13) % 13;
	v_col = mix(a, pal(arm / 2 + 6), own);
	v_heart = mix(mix(a * 1.25, ink_paper, 0.25), pal_heart(arm / 2 + 6), own);
	if (to > -900.0) {
		vec3 b = textureLod(tex_b, pos / size, lod).rgb;
		float kb = long_trip > 0.5 ? smoothstep(0.0, 0.30, to) : smoothstep(-0.35, 0.1, to);
		v_col = mix(v_col, b, kb);
		v_heart = mix(v_heart, mix(b * 1.25, ink_paper, 0.25), kb);
	}
	v_ink = lum(v_col) < 0.22 ? mix(ink_paper, v_col, 0.45) : ink_line;
	v_rad = rad;
	v_kind = smoothstep(7.0, 20.0, full);
	v_seed = h11(uint(id + 100000));
	VERTEX = pos + VERTEX * 2.0 * (rad + 1.5) * step(0.2, rad);
	v_at = VERTEX;
}

void fragment() {
	vec2 d = (UV - 0.5) * vec2(2.0, -2.0) * (v_rad + 1.5);
	float l = length(d);
	float wob = (vnoise(d * 0.05 + v_seed * 60.0) - 0.5) * min(v_rad * 0.05, 3.0);
	float a = 1.0 - smoothstep(v_rad - 0.6, v_rad + 0.6, l);
	vec3 col = v_col;
	if (v_kind > 0.01) {
		vec2 dir = d / max(l, 0.5);
		float side = dot(d / max(v_rad, 0.5), vec2(0.52, 0.85));       // -1 lit .. 1 shaded
		float rl = (l + wob) / max(v_rad, 0.5);
		// lit side of the disc: halftone of paper
		vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * d / 6.5;
		float hi = smoothstep(-0.10, -0.95, side) * 0.85;
		float dots = 1.0 - smoothstep(-0.10, 0.10, length(fract(q) - 0.5) - 0.72 * sqrt(hi));
		col = mix(col, mix(col, ink_paper, 0.72), dots * step(0.01, hi));
		// shaded rim: engraved rays
		float turns = floor(clamp(v_rad * 1.15, 24.0, 110.0));
		float ang = atan(d.y, d.x) / 6.2831853 * turns + (vnoise(dir * 9.0 + v_seed * 20.0) - 0.5) * 0.8;
		float depth = mix(0.98, 0.70, smoothstep(-0.25, 0.75, side)) + (vnoise(vec2(floor(ang) * 3.7, v_seed * 90.0)) - 0.5) * 0.10;
		float hw = 0.34 * smoothstep(min(depth, 0.95), 1.0, rl);
		float aa = turns / 6.2831853 / max(l, 1.0);
		float ray = (1.0 - smoothstep(hw - aa * 0.7, hw + aa * 0.7, abs(fract(ang) - 0.5))) * step(0.02, hw);
		col = mix(col, v_ink, ray * 0.92);
		// ring and heart of the sign
		float w = 1.0 / max(v_rad, 1.0);
		float ring = (1.0 - smoothstep(0.045, 0.045 + w * 1.4, abs(rl - 0.52)));
		float heart = 1.0 - smoothstep(0.27, 0.27 + w * 1.4, rl);
		col = mix(col, v_heart, max(ring, heart));
		float cut = (1.0 - smoothstep(w * 0.9, w * 2.0, min(abs(rl - 0.27), min(abs(rl - 0.475), abs(rl - 0.565))))) * step(0.22, vnoise(d * 0.07 + v_seed * 31.0));
		col = mix(col, v_ink, cut * 0.9);
		float rim = smoothstep(v_rad - 2.6, v_rad - 1.0, l);
		col = mix(col, v_ink, rim * 0.95);
		col = mix(v_col, col, v_kind);
	}
	COLOR = vec4(col, a * gust_keep(v_at));
}
