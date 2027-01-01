// A negative block that the crocodile of High Tide tears out, with its own face (a photo of the rows, taken as the spell starts): sand runs
// out in grains, the seal melts, the mummy comes undone in strips, stone and metal break and are worn into pebbles. The mesh of each kind is made in
// scripts/fx/sobek_tide_fx.gd; all the motion is here.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_tide.gdshaderinc"

uniform sampler2D photo : source_color, filter_linear, repeat_disable;
uniform int kind = 0;               // 0 sand, 1 seal, 2 mummy, 3 stone, 4 metal
instance uniform float since = 0.0; // pictures since it left
instance uniform vec2 home;         // the middle of its cell
instance uniform vec4 cut;          // where it is in the photo: corner and size
instance uniform float dice = 0.0;

varying vec2 bp;
varying vec2 q;                     // the face of the block, 0..1, y up
varying vec2 extra;                 // mummy: across the strip; stone: rim and light

float ease(float x, float a, float b) { return smoothstep(a, b, x); }
float rnd(float i) { return fract(sin(i * 12.9898 + dice * 78.233) * 43758.5453); }

// torn loose, dragged, rolled by the current
vec2 ride(float t, float ph, float sw, float spd, float to) {
	float k = 1.0 - exp(-t / 9.0);
	float y = -12.0 + s * (to - 0.625);
	return vec2(home.x + spd * (t - 6.5 * (1.0 - exp(-t / 6.5))), home.y + (y - home.y) * k * 0.9 + sw * k * sin(t * 0.27 + ph));
}

void vertex() {
	float t = since;
	vec2 v = VERTEX.xy;
	vec2 at;
	float a = 0.0;
	vec2 size = vec2(1.05, 1.07);
	q = UV;
	extra = UV2;
	if (kind == 0) {
		at = ride(t, dice * 6.0, 0.16, 0.245, 2.35);
		float w = 1.05 + 1.5 * ease(t, 2.0, 20.0);
		at.x -= (w - 1.05) * 0.30;
		size = vec2(w, 1.07 + 0.35 * ease(t, 2.0, 20.0));
		a = -0.25 * ease(t, 0.0, 14.0) + 0.15 * sin(t * 0.2);
	} else if (kind == 1) {
		at = ride(t, 1.0, 0.16, 0.245, 2.35);
		size = vec2(1.05 - 0.45 * ease(t, 12.0, 34.0), 1.07 - 0.35 * ease(t, 14.0, 34.0));
		a = -0.9 * ease(t, 4.0, 30.0);
	} else if (kind == 2) {
		float i = UV2.y;
		t = max(t - (4.5 - abs(i - 2.5) * 1.6) * 0.8, 0.0);
		float am = ease(t, 0.0, 10.0);
		v.y += am * (0.25 + 0.75 * (1.0 - UV.x)) * 0.20 * sin(UV.x * 6.5 + t * 0.42 + i);
		at = ride(t, i * 1.3, 0.08 + 0.025 * i, 0.225 + 0.012 * i, 1.95 + 0.13 * i);
		at.y += ((i + 0.5) / 6.0 - 0.5) * (1.0 + 0.35 * am) * 1.07;
		size = vec2(1.05 + (0.9 + 0.15 * i) * ease(t, 0.0, 18.0), 1.07 - 0.18 * am);
		a = am * 0.35 * sin(t * 0.13 + i * 1.7);
	} else {
		float i = CUSTOM0.w;
		vec2 c = CUSTOM0.xy;
		t = max(t - (2.0 - mod(i, 3.0)) * 1.2 - 2.0 * rnd(i), 0.0);
		float o = ease(t, 0.0, 10.0);
		float size_ = 0.10 + 0.07 * rnd(i + 20.0);
		v = mix(v, vec2(CUSTOM1.x * 1.2, CUSTOM1.y * 0.85) * size_, ease(t, 1.0, 11.0));
		at = ride(t, 6.28 * rnd(i + 40.0), mix(0.06, 0.18, rnd(i + 60.0)), mix(0.215, 0.262, rnd(i + 80.0)), mix(1.95, 2.75, rnd(i + 100.0)));
		at += (c - 0.5) * vec2(1.05 + 0.5 * o, 1.07 + 0.3 * o);
		size *= 1.0 - 0.35 * ease(t, 12.0, 34.0);
		a = (rnd(i + 120.0) < 0.5 ? -1.0 : 1.0) * mix(0.05, 0.10, rnd(i + 140.0)) * t;
	}
	v *= size;
	v = vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
	VERTEX = vec3(at + v, 0.0);
	bp = at + v;
}

vec4 face(vec2 p) {
	vec2 k = clamp(p, vec2(0.004), vec2(0.996));
	vec4 c = texture(photo, cut.xy + vec2(k.x, 1.0 - k.y) * cut.zw);
	return vec4(c.rgb, ss(0.4, 0.8, c.a) * step(0.0, p.x) * step(p.x, 1.0) * step(0.0, p.y) * step(p.y, 1.0));
}

void fragment() {
	if (in_well(bp.x) < 0.5) { discard; }
	float t = since / 60.0;
	vec3 ink = L(0.231, 0.153, 0.114);
	vec3 c;
	float a;
	if (kind == 0) {
		float k = since < 5.0 ? 0.18 * ease(since, 0.0, 5.0) : mix(mix(0.18, 0.55, ease(since, 5.0, 14.0)), 1.0, ease(since, 14.0, 34.0));
		float n = wn(vec2(q.x * 2.2 + t * 1.9, q.y * 8.0) + dice * 7.0);
		float m = (n - 0.5) * k;
		vec4 b = face(q + vec2(m * 1.1, m * 0.5));
		vec2 g = vec2(q.x * 26.0 + t * 6.0, q.y * 13.0);
		vec2 gi = floor(g);
		uvec2 gq = uvec2(ivec2(gi) + ivec2(4096)) * uvec2(1597334673u, 3812015801u);
		uint gn = (gq.x ^ gq.y) * 1597334673u;
		gn ^= gn >> 15u;
		gn *= 2246822519u;
		gn ^= gn >> 13u;
		vec2 go = vec2(float(gn & 0xFFFFu), float(gn >> 16u)) / 65535.0;
		float dots = length(fract(g) - 0.22 - 0.56 * go) + step(0.72, fract(go.x * 7.0 + go.y * 3.0));
		c = mix(b.rgb, b.rgb * vec3(0.62, 1.0, 1.0), 0.55);
		c = mix(c, L(0.863, 0.635, 0.353), ease(k, 0.08, 0.45) * 0.9);
		c = mix(c, L(0.953, 0.831, 0.604), ss(0.52, 0.55, n) * ease(k, 0.1, 0.4) * 0.85);
		c = mix(c, L(0.659, 0.412, 0.227), ss(0.44, 0.40, n) * ease(k, 0.1, 0.4) * 0.8);
		float ex = max(abs(q.x - 0.5), abs(q.y - 0.5)) * 2.0;
		float solid = ss(0.0, 0.03, 1.02 - ex * (k * 0.65 + 0.98) + (n - 0.5) * k * 2.2 - k * 0.42);
		float grain = ss(0.30, 0.22, dots) * ss(0.0, 0.1, 1.05 - ex + (n - 0.5) * 0.8) * ease(k, 0.15, 0.4) * ss(1.0, 0.8, k);
		a = max(b.a * solid, grain);
	} else if (kind == 1) {
		float k = since < 6.0 ? 0.16 * ease(since, 0.0, 6.0) : mix(mix(0.16, 0.62, ease(since, 6.0, 18.0)), 1.0, ease(since, 18.0, 30.0));
		float v = q.y;
		float n = wn(vec2(q.x * 4.5, 2.0 + dice * 7.0));
		float wv = sin(v * 9.0 + t * 8.0) * 0.03 * k;
		float dr = k * (0.25 + max(n - 0.3, 0.0) * 2.6);
		float sv = (v * 2.0 - 1.0 + k * 0.50) / (1.0 + dr * 1.6) + dr * 0.42;
		vec4 b = face(vec2(q.x + wv, max(sv, 0.02)));
		float lt = wn(vec2(q.x * 5.0, v * 3.0 - k * 2.0));
		c = mix(b.rgb, b.rgb * vec3(0.62, 1.0, 1.0), 0.55);
		c = mix(c, L(0.788, 0.561, 0.333), ease(k, 0.1, 0.5) * 0.85);
		c = mix(c, L(0.937, 0.788, 0.553), ss(0.54, 0.57, lt) * ease(k, 0.1, 0.4) * 0.9);
		c = mix(c, L(0.541, 0.333, 0.188), ss(0.42, 0.39, lt) * ease(k, 0.1, 0.4) * 0.7);
		float wd = 0.5 - k * 0.26 * (1.0 + sin(v * 7.0 + t * 6.0) * 0.3) - abs(q.x + wv - 0.5);
		float e = min(min(wd, sv - 0.02 - k * abs(n - 0.25) * 0.5), 0.99 - sv);
		c = mix(c, ink, ss(0.05, 0.025, e) * ease(k, 0.05, 0.2));
		a = ss(0.0, 0.012, e) * max(b.a, ease(k, 0.05, 0.2));
	} else if (kind == 2) {
		float k = ease(since, 0.0, 7.0);
		vec4 b = face(q);
		c = mix(b.rgb, b.rgb * vec3(0.62, 1.0, 1.0), 0.55);
		c = mix(c, L(0.761, 0.227, 0.157), k * 0.35);
		c = mix(c, L(0.941, 0.710, 0.549), ss(0.0, 0.04, extra.x - 0.78) * k * 0.55);
		c = mix(c, ink, ss(0.40, 0.44, abs(extra.x - 0.5)) * k);
		a = b.a * (1.0 - ss(0.47, 0.495, abs(q.x - 0.5)) * k);
	} else {
		float k = since < 4.0 ? 0.35 * ease(since, 0.0, 4.0) : mix(0.35, 1.0, ease(since, 4.0, 14.0));
		vec4 b = face(q);
		c = mix(b.rgb, b.rgb * vec3(0.62, 1.0, 1.0), 0.55);
		c = mix(c, kind == 3 ? L(0.561, 0.541, 0.573) : L(0.310, 0.561, 0.525), k * 0.75);
		c = mix(c, kind == 3 ? L(0.788, 0.765, 0.753) : L(0.812, 0.902, 0.784), ss(0.30, 0.36, extra.y) * k * 0.9);
		c = mix(c, kind == 3 ? L(0.337, 0.329, 0.400) : L(0.137, 0.314, 0.353), ss(-0.25, -0.31, extra.y) * k * 0.85);
		c = mix(c, ink, ss(0.78, 0.84, extra.x) * ease(k, 0.0, 0.3));
		a = max(b.a, ease(k, 0.2, 0.4));
	}
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0);
}
