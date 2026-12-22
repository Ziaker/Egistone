shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/desert_common.gdshaderinc"
// Sky: rings of heat that leave the sun and only ever travel outwards, with a halftone seam between the inks; the three
// pyramids of the game's own river painting stand on the horizon.
uniform vec3 sky_0 : source_color = vec3(1.000, 0.900, 0.660);
uniform vec3 sky_1 : source_color = vec3(0.985, 0.640, 0.340);
uniform vec3 sky_2 : source_color = vec3(0.880, 0.360, 0.330);
uniform vec3 sky_3 : source_color = vec3(0.500, 0.230, 0.460);
uniform vec3 sky_4 : source_color = vec3(0.150, 0.420, 0.480);
uniform vec3 star : source_color = vec3(1.0, 0.227, 0.071);
uniform float star_r = 74.0;

vec3 band(float i) {
	int k = int(mod(i, 5.0));
	return k == 0 ? sky_0 : (k == 1 ? sky_1 : (k == 2 ? sky_2 : (k == 3 ? sky_3 : sky_4)));
}

// one pyramid: x = centre, y = half base, z = height; returns coverage and which face
vec2 pyramid(vec2 px, vec3 p, float base) {
	float hh = base - px.y;
	float half_w = p.y * (1.0 - hh / p.z);
	float in_it = step(0.0, hh) * smoothstep(-1.0, 1.0, half_w - abs(px.x - p.x));
	float arris = p.x + p.y * 0.30 * (1.0 - hh / p.z);
	return vec2(in_it, step(arris, px.x));
}

void fragment() {
	vec2 px = UV * size;
	vec2 p = px - sun_at;
	float d = length(p * vec2(1.0, 1.08));
	float wob = (fbm(p * 0.006 + vec2(clock * 0.10, 0.0)) - 0.5) * 130.0 * smoothstep(60.0, 260.0, d);
	float r = (d + wob - star_r) / 92.0;
	float s = r - clock * 0.85;
	float i = floor(s);
	float f = fract(s);
	vec3 c0 = band(-i + 100.0);
	vec3 c1 = band(-i + 99.0);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 9.0;
	float dt = length(fract(q) - 0.5);
	float k = 1.0 - smoothstep(-0.08, 0.08, dt - 0.74 * sqrt(smoothstep(0.35, 1.0, f)));
	vec3 col = mix(c0, c1, k);
	// engraved sky: fine lines round the star, only where the ink is dark, swelling and breaking like a burin stroke
	float dark = 1.0 - lum(mix(c0, c1, smoothstep(0.35, 1.0, f)));
	float cut = r * 92.0 / 6.4 - clock * 0.85 * 92.0 / 6.4;
	float swell = smoothstep(0.30, 0.62, vnoise(p / max(d, 1.0) * 3.4 + vec2(floor(cut) * 0.37, 11.0)));
	float rw = 0.27 * smoothstep(0.38, 0.74, dark) * swell;
	float ln = 1.0 - smoothstep(rw - 0.10, rw + 0.10, abs(fract(cut) - 0.5));
	col = mix(col, col * vec3(0.46, 0.38, 0.52), ln * step(0.03, rw));
	float el = min(f, 1.0 - f) * 92.0;
	col = mix(col, ink_line, (1.0 - smoothstep(0.8, 2.0, el)) * step(0.35, vnoise(p * 0.02 + i)) * 0.8);
	// the star, with a pen contour
	float body = 1.0 - smoothstep(star_r - 1.0, star_r + 1.0, length(p));
	col = mix(col, star, body);
	col = mix(col, ink_line, (1.0 - smoothstep(0.8, 2.0, abs(length(p) - star_r))) * step(0.3, vnoise(p * 0.05 + 9.0)) * 0.7);
	// pyramids
	float base = horizon + 10.0;
	vec3 ps[3] = { vec3(150.0, 112.0, 104.0), vec3(566.0, 146.0, 138.0), vec3(676.0, 78.0, 70.0) };
	for (int n = 0; n < 3; n++) {
		vec2 y = pyramid(px, vec3(ps[n].x + (ps[n].x - 360.0) * tilt * 0.0, ps[n].yz), base);
		float hl = abs(fract((px.y * 1.0 + px.x * 0.55) / 5.2 + (vnoise(px * 0.08) - 0.5) * 0.5) - 0.5);
		vec3 face = mix(sand_lit, sand_mid * 0.82, y.y);
		face = mix(face, ink_line, y.y * (1.0 - smoothstep(0.16, 0.30, hl)) * 0.85);
		float edge = pyramid(px + vec2(0.0, 2.2), ps[n], base).x;
		col = mix(col, face, y.x);
	}
	COLOR = vec4(col, gust_keep(px));
}
