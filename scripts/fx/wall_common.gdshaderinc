// Shared by the achievement announcements on the right pillar (scripts/ui/wall_carving.gd), one shader per pillar look.
// Every look answers the same clock: carve 0..1 it appears, gold 0..1 it lights up, heal 0..1 it leaves, glint sweeps.
// mask: r = the engraved / painted lines and words, g = the shape of the plate.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D mask : filter_linear;
uniform vec2 size = vec2(106.0, 204.0);
uniform float carve = 0.0;
uniform float gold = 0.0;
uniform float heal = 0.0;
uniform float glint = -1.0;
uniform float show = 1.0;
uniform float split = 0.3;      // the symbol is above this height, the words below
uniform float t = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return vn(p) * 0.55 + vn(p * 2.1 + 7.3) * 0.3 + vn(p * 4.3 + 1.7) * 0.15;
}

vec2 blur(vec2 uv, vec2 r) {
	vec2 s = texture(mask, uv).rg * 2.0;
	for (int k = 0; k < 8; k++) {
		float a = float(k) * 0.7854;
		s += texture(mask, uv + vec2(cos(a), sin(a)) * r).rg;
	}
	return s / 10.0;
}

vec3 gild(vec2 px, float lit, float dark) {
	vec3 g = mix(vec3(0.86, 0.50, 0.10), vec3(1.0, 0.82, 0.36), 0.45 + 0.55 * vn(px * vec2(0.05, 0.12)));
	g += vec3(0.55, 0.45, 0.25) * lit - vec3(0.30, 0.26, 0.10) * dark;           // rounded bead: bright on the light side
	return g + vec3(0.8, 0.75, 0.55) * exp(-pow((px.x * 0.55 + px.y - glint * (size.y + 126.0)) / 17.0, 2.0));
}
