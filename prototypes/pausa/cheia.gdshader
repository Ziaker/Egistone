shader_type canvas_item;
render_mode unshaded;
// The pause as the flood of the Nile: the river climbs over the board, everything under it bends and turns to teal, and the words are
// light lying on the water (the language of the sequence's xN). Summed waves only: hash noise breaks into blocks on the Mobile renderer.
uniform sampler2D shot : filter_linear_mipmap, repeat_disable;     // the same without the notices of the game: the water washes them away
uniform sampler2D full : filter_linear_mipmap, repeat_disable;
uniform sampler2D words : filter_linear, repeat_disable;       // r words, g small words, b rules
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 size;
uniform vec2 origin;
uniform vec4 cam = vec4(0.0, 0.0, 720.0, 1280.0);     // what `full` shows
uniform float level = 1400.0;      // y of the surface
uniform float slosh = 0.0;         // how much it still swings
uniform float show_k = 0.0;        // the words gather
uniform float drain = 0.0;         // 1: the water leaves, the stones stay wet for a moment
uniform vec4 rings[6];             // x, y, age, strength
uniform vec4 touch;                // y, height, x of the finger, amount
uniform vec4 main_row;             // y, height of "Continue"
uniform vec4 accent : source_color;
uniform float night = 0.0;
uniform float t = 0.0;
uniform vec4 fish[4];              // x, y, heading, length
uniform vec4 swim;                 // phase of the tail of each one

float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec4 nz(vec2 p) { return texture(noise_tex, p); }

float surface(float x) {
	return level + 5.0 * sin(x * 0.0137 + t * 1.9) + 3.2 * sin(x * 0.031 - t * 2.7 + 1.0) + 1.6 * sin(x * 0.071 + t * 4.1)
		+ slosh * (34.0 * sin(x * 0.0072 + t * 7.4) + 13.0 * sin(x * 0.019 - t * 10.5));
}

vec2 swell(vec2 p) { return vec2(0.55 * sin(p.y * 0.013 + t * 1.15) + 0.35 * sin(p.x * 0.009 - t * 0.8), 0.60 * sin(p.x * 0.011 + t * 0.95) + 0.30 * sin(p.y * 0.017 + t * 1.4)); }

// the waves the finger makes
vec2 ripple(vec2 p) {
	vec2 a = vec2(0.0);
	for (int i = 0; i < 6; i++) {
		if (rings[i].w > 0.001) {
			vec2 q = p - rings[i].xy;
			float r = max(length(q), 1.0), at = rings[i].z * 430.0;
			float k = exp(-pow((r - at) / 46.0, 2.0)) * rings[i].w * exp(-rings[i].z * 1.5);
			a += q / r * k * 3.0 * cos((r - at) * 0.115);
		}
	}
	return a;
}

// slope of the water seen from above
vec2 slope(vec2 p) {
	return swell(p) * 0.55 + (nz(p / 330.0 + vec2(t * 0.021, -t * 0.033)).rg - 0.5) * 1.3 + (nz(p / 128.0 + vec2(-t * 0.055, t * 0.030)).gb - 0.5) * 0.6 + ripple(p);
}

// a Nile tilapia in profile, as the tomb painters always drew it. x: how much of it is here, y: light on its back, z: bars and eye
vec3 tilapia(vec2 p, vec4 f, float ph) {
	float dir = cos(f.z) < 0.0 ? -1.0 : 1.0;
	float an = clamp(sin(f.z) * dir, -0.6, 0.6) * 0.9;
	vec2 q = p - f.xy;
	q.x *= dir;
	q = vec2(q.x * cos(an) + q.y * sin(an) * dir, -q.x * sin(an) * dir + q.y * cos(an)) / max(f.w, 1.0);
	float u = 0.5 - q.x;                                             // 0 the mouth, 1 the end of the tail
	float beat = sin(ph - u * 2.4);
	u = u > 0.70 ? 0.70 + (u - 0.70) / (1.0 - 0.24 * (0.5 + 0.5 * beat)) : u;      // the tail turns away and shortens
	if (u < 0.0 || u > 1.0) { return vec3(0.0); }
	float y = q.y - 0.018 * beat * u;
	float body = 0.215 * pow(sin(3.1416 * pow(u / 0.86, 0.66)), 0.80) * step(u, 0.86) + 0.034 * smoothstep(0.70, 0.80, u) * step(u, 0.88);
	float back = body + (u > 0.24 && u < 0.76 ? 0.075 * smoothstep(0.24, 0.30, u) * (0.62 + 0.38 * smoothstep(0.35, 0.72, u)) * (0.72 + 0.28 * abs(sin(u * 62.0))) * smoothstep(0.76, 0.735, u) : 0.0);
	float belly = body * 0.92 + (u > 0.55 && u < 0.76 ? 0.075 * smoothstep(0.55, 0.63, u) * smoothstep(0.76, 0.72, u) : 0.0)
		+ (u > 0.30 && u < 0.43 ? 0.050 * smoothstep(0.30, 0.41, u) * smoothstep(0.43, 0.42, u) : 0.0);
	float fan = u > 0.82 ? 0.045 + (u - 0.82) * 0.82 : 0.0;
	float up = max(back, fan * step(u, 0.985 - 0.05 * (1.0 - smoothstep(0.0, 0.10, abs(y)))));
	float dn = max(belly, fan * step(u, 0.985 - 0.05 * (1.0 - smoothstep(0.0, 0.10, abs(y)))));
	float e = 1.7 / max(f.w, 1.0);
	float a = smoothstep(e, -e, -y - up) * smoothstep(e, -e, y - dn);
	float lit = a * smoothstep(-body + 0.105, -body - 0.01, y);
	float bars = a * step(abs(y), body) * (0.55 * smoothstep(0.45, 0.85, sin(u * 46.0 + 1.0)) * step(0.26, u) * step(u, 0.76) + smoothstep(e, -e, abs(u - 0.245 - 0.10 * abs(y)) - 0.006));
	bars = max(bars, a * smoothstep(e, -e, length(vec2(u - 0.125, (y + 0.035))) - 0.022));
	return vec3(a, lit, bars);
}

// bright net of light on the bottom (Dave Hoskins' iterated waves, which need no hash)
float net(vec2 p) {
	vec2 q = mod(p * 6.2831853 / 250.0, 6.2831853) - 250.0;
	vec2 i = q;
	float c = 1.0;
	float tt = t * 0.62 + 23.0;
	for (int n = 0; n < 4; n++) {
		float k = tt * (1.0 - 3.5 / float(n + 1));
		i = q + vec2(cos(k - i.x) + sin(k + i.y), sin(k - i.y) + cos(k + i.x));
		c += 1.0 / length(vec2(q.x / (sin(i.x + k) / 0.005), q.y / (cos(i.y + k) / 0.005)));
	}
	c = 1.17 - pow(c / 4.0, 1.4);
	return clamp(pow(abs(c), 8.0), 0.0, 1.0);
}

vec3 at_game(vec2 g, float lod) { return textureLod(full, clamp((g - cam.xy) / cam.zw, 0.001, 0.999), lod).rgb; }
vec3 at_bed(vec2 g, float lod, float wash) {
	vec2 u = clamp((g - cam.xy) / cam.zw, 0.001, 0.999);
	return mix(textureLod(full, u, lod).rgb, textureLod(shot, u, lod).rgb, wash);
}

void fragment() {
	vec2 p = UV * size - origin;
	float top = surface(p.x);
	float deep = p.y - top;
	vec3 dry_c = at_game(p, 0.0);
	if (deep < 0.0) {
		// above: the wet line and the mirror of light the water throws up
		float glow = exp(deep / 90.0) * net(vec2(p.x, p.y * 2.2 + t * 14.0));
		COLOR = vec4(dry_c + vec3(0.55, 0.62, 0.42) * glow * 0.75 * (1.0 - drain), 1.0);
	} else {
		float far = clamp(deep / 1050.0, 0.0, 1.0);
		vec2 s = slope(p);
		float bend = 9.0 * smoothstep(0.0, 90.0, deep);
		vec2 g = p + s * bend + vec2(sin(p.y * 0.021 + t * 1.7) * 3.4, 0.0);
		float blur = mix(0.4, 2.1, smoothstep(0.0, 260.0, deep));
		vec3 c;                                                       // red dies first under water
		float wash = smoothstep(4.0, 74.0, deep + 26.0 * s.x);
		c.r = at_bed(g + s * 2.4, blur, wash).r;
		c.g = at_bed(g, blur, wash).g;
		c.b = at_bed(g - s * 2.4, blur, wash).b;
		vec3 body = mix(vec3(0.070, 0.430, 0.440), vec3(0.028, 0.160, 0.270), smoothstep(0.0, 0.90, far));
		body = mix(body, body * vec3(0.72, 0.66, 1.05), night);
		float l = lum(c);
		vec3 w = mix(c * vec3(0.46, 0.84, 0.88), body * (0.45 + 1.50 * l), 0.50);
		w = mix(w, body, 0.14 + 0.30 * far);
		for (int i = 0; i < 4; i++) {
			if (fish[i].w > 1.0) {
				vec3 fk = tilapia(p + s * 5.0, fish[i], swim[i]);
				float fs = tilapia(p + s * 9.0 - vec2(20.0, 46.0), fish[i], swim[i]).x;
				w *= 1.0 - 0.26 * fs * (1.0 - fk.x);
				vec3 skin = mix(body * 0.72 + vec3(0.030, 0.060, 0.040), vec3(0.62, 0.66, 0.40), fk.y * 0.62);
				skin *= 1.0 - 0.42 * fk.z;
				w = mix(w, skin, fk.x * 0.93);
			}
		}
		// light: the net on the stones and slanted shafts from the surface
		float n1 = net(p + s * 26.0);
		w += vec3(0.55, 0.92, 0.74) * n1 * (0.10 + 0.55 * l) * mix(0.62, 0.18, far) * smoothstep(8.0, 120.0, deep);
		float sh = nz(vec2((p.x + p.y * 0.34) / 390.0 + t * 0.006, 0.30 + t * 0.011)).r * 0.6 + nz(vec2((p.x + p.y * 0.34) / 122.0 - t * 0.012, 0.7)).g * 0.4;
		w += vec3(0.42, 0.66, 0.50) * smoothstep(0.52, 0.80, sh) * 0.34 * (1.0 - smoothstep(0.0, 0.75, far)) * (1.0 - 0.45 * night);

		// the words: light on the surface; scattered in strokes until they gather, then they only rock with the swell
		float line = floor(p.y / 4.0);
		float order = clamp((p.y - 300.0) / 900.0, 0.0, 1.0);
		float sk = smoothstep(order * 0.52, order * 0.52 + 0.48, show_k) * (1.0 - smoothstep(0.0, 0.45, drain));
		float loose = (1.0 - sk) * (1.0 - sk);
		vec2 q = p + swell(p) * 2.6 + clamp(ripple(p), vec2(-1.0), vec2(1.0)) * 3.0 + s * 46.0 * loose;
		q.x += sin(line * 1.9 + t * 2.2) * 120.0 * loose * (nz(vec2(line / 61.0, 0.2)).r - 0.5);
		vec4 tx = texture(words, q / vec2(720.0, 1280.0));
		vec2 low = q + vec2(3.0, 10.0) + s * 5.0;                       // their shadow on the bottom
		float shade = 0.0;
		for (int i = 0; i < 6; i++) {
			float an = float(i) * 1.0472;
			vec4 sm = texture(words, (low + vec2(cos(an), sin(an)) * 4.5) / vec2(720.0, 1280.0));
			shade += max(sm.r, sm.g) / 6.0;
		}
		float hot = 0.0;
		if (touch.w > 0.0) {
			hot = touch.w * smoothstep(touch.y * 0.62, touch.y * 0.30, abs(p.y - touch.x - touch.y * 0.5)) * smoothstep(520.0, 40.0, abs(p.x - touch.z) - 480.0 * touch.w);
		}
		float is_main = smoothstep(main_row.y * 0.62, main_row.y * 0.40, abs(p.y - main_row.x - main_row.y * 0.5));
		vec3 gold = mix(vec3(1.0, 0.82, 0.44), vec3(1.0, 0.96, 0.80), 0.55 + 0.45 * max(hot, is_main * 0.4));
		gold = mix(gold, mix(gold, vec3(0.80, 0.84, 1.0), 0.45), night);
		// each choice lies on a path of glitter, as the sun leaves on the river
		float row = floor(p.y / 9.0), ry = abs(fract(p.y / 9.0) - 0.5) * 9.0;
		float glint = nz(vec2(p.x / 250.0 + row * 0.37 + t * 0.030, row / 17.0 + t * 0.021)).r;
		float gw = clamp((glint - 0.47 + 0.10 * hot + 0.05 * is_main) * 9.0, 0.0, 1.0) * 2.1;
		float road = tx.b * smoothstep(gw, gw - 1.2, ry) * step(0.05, gw) * (0.30 + 0.35 * is_main + 0.5 * hot);
		w = mix(w, body * 0.34, clamp(shade * 0.62 + tx.b * 0.10, 0.0, 0.8) * sk);
		w = mix(w, gold, clamp(road, 0.0, 1.0) * sk);
		float wd = max(tx.r, tx.g) * smoothstep(0.0, 0.55, sk);
		float low_light = 0.84 + 0.16 * smoothstep(0.42, 0.62, nz(vec2(p.x / 210.0 + t * 0.03, p.y / 34.0)).g);
		w = mix(w, gold * (low_light + 0.22 * n1 + 0.10 * hot), clamp(wd, 0.0, 1.0));

		// rings shine on the side of the sun
		w += vec3(0.62, 0.86, 0.70) * pow(clamp(dot(s, vec2(-0.42, -0.62)), 0.0, 1.25), 2.0) * 0.17;
		// foam at the edge, then the clear band just under it
		float foam = smoothstep(6.0, 2.0, deep) + 0.40 * smoothstep(30.0, 4.0, deep) * smoothstep(0.52, 0.70, nz(vec2(p.x / 170.0 + t * 0.05, p.y / 74.0)).g);
		w = mix(w, vec3(0.90, 0.97, 0.90), clamp(foam, 0.0, 1.0) * 0.90);
		w += vec3(0.10, 0.20, 0.17) * smoothstep(64.0, 0.0, deep);
		COLOR = vec4(w, 1.0);
	}
	// what the water left: a sheen that slides down and dries
	if (drain > 0.0 && deep < 0.0) {
		float run = smoothstep(0.55, 0.72, nz(vec2(p.x / 74.0, (p.y - drain * 260.0) / 420.0)).b);
		COLOR.rgb = mix(COLOR.rgb, COLOR.rgb * vec3(0.72, 0.84, 0.90) + vec3(0.10, 0.13, 0.12) * run, (1.0 - drain) * 0.8);
	}
}
