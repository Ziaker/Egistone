// Shared by every transition: the two panels, the clock, hashes without sin() (stable on mobile GPUs), inks and marks.
uniform sampler2D tex_a : filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_b : filter_linear_mipmap, repeat_disable;
uniform vec2 size = vec2(720.0, 1280.0);
uniform vec2 origin = vec2(360.0, 850.0);   // where the finger touched
uniform float ti = 0.0;                     // seconds since the old panel started to come apart
uniform float to = -1000.0;                 // seconds since the new panel started to build (negative: not yet)
uniform float clock = 0.0;
uniform vec3 ink_night : source_color = vec3(0.067, 0.145, 0.212);
uniform vec3 ink_line : source_color = vec3(0.251, 0.141, 0.200);
uniform vec3 ink_paper : source_color = vec3(1.0, 0.941, 0.792);
uniform vec3 ink_1 : source_color = vec3(1.0, 0.227, 0.071);     // the sun
uniform vec3 ink_2 : source_color = vec3(0.961, 0.749, 0.392);   // gold
uniform vec3 ink_3 : source_color = vec3(0.122, 0.710, 0.659);   // Nile
uniform vec3 ink_4 : source_color = vec3(0.294, 0.247, 0.561);   // violet of the ribbon
uniform vec3 ink_5 : source_color = vec3(0.780, 0.310, 0.420);   // rose of the dusk

// Way into the run: the approved entrance ("Vento do Nilo", scripts/ui/intro_wind.gd) carries the transition away. Same front
// line as its middle dune, so the edge is always under the sand.
uniform float gust_f = -100000.0;
uniform float gust_t = 0.0;
float gust_keep(vec2 px) {
	float b = gust_f + 70.0 + 48.0 * (sin(px.y * 0.0120 + 2.4 + gust_t * 1.7) + 0.34 * sin(px.y * 0.0324 + 4.56 - gust_t * 2.1));
	return step(b, px.x + 0.72 * (size.y - px.y));
}

uint uhash(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}
float h11(uint n) { return float(uhash(n) & 0xffffffu) / 16777215.0; }
float h21(ivec2 p) { return h11(uint(p.x + 7919) * 1597u + uint(p.y + 4217) * 51749u); }
vec2 h22(ivec2 p) {
	uint a = uhash(uint(p.x + 7919) * 1597u + uint(p.y + 4217) * 51749u);
	return vec2(float(a & 0xffffu), float((a >> 16u) & 0xffffu)) / 65535.0;
}
float vnoise(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h21(i), h21(i + ivec2(1, 0)), f.x), mix(h21(i + ivec2(0, 1)), h21(i + ivec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + 11.7;
		a *= 0.5;
	}
	return s;
}
// the marks are sized on a 720-wide layout; the picture of the panel has the pixels of the phone
float px_lod() { return log2(float(textureSize(tex_a, 0).x) / size.x); }
float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
float ease_out(float x) { x = clamp(x, 0.0, 1.0); return 1.0 - (1.0 - x) * (1.0 - x) * (1.0 - x); }
float ease_io(float x) { x = clamp(x, 0.0, 1.0); return x * x * x * (x * (x * 6.0 - 15.0) + 10.0); }
