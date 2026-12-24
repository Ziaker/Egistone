shader_type canvas_item;
render_mode unshaded;
// The pause as the doors of a gilded shrine (the shrines of Tutankhamun): gold leaf over red bole, glass and faience set in it, an ebony bolt.
// Each plate is two drawings: `high` r = how high (0.5 the plain plate), `tone` = colour of what is set in, black where it is gold.
uniform sampler2D high : filter_linear, repeat_disable;    // g: burnished (letters)
uniform sampler2D tone : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 size;
uniform vec2 origin;
uniform vec2 sheet = vec2(720.0, 1280.0);   // size of the drawings, px
uniform bool leaves = false;       // two leaves on hinges, or one flat plate
uniform float top = 0.0;           // where the leaves begin
uniform float swing = 1.9;
uniform vec2 sun = vec2(-0.42, -0.86);
uniform float sheen = -400.0;
uniform vec4 lamp;                 // the finger: x, y, radius, power
uniform vec4 walk;                 // an oil lamp that somebody carries past the doors
uniform vec4 press_r;
uniform float press_k = 0.0;
uniform float shut = 0.0;
uniform vec4 casts[2];             // x, y, w, h of what throws a shadow on this plate
uniform vec2 at;                   // place of a flat plate on the screen, for the grain and the lights
uniform vec4 night : source_color = vec4(1.0);
uniform float t = 0.0;

const vec2 EYE = vec2(360.0, 620.0);
const float FAR = 1150.0;

vec4 nz(vec2 p) { return texture(noise_tex, p); }
float hgt(vec2 p) { return texture(high, p / sheet).r; }

vec3 metal(float up) {
	vec3 c = mix(vec3(0.165, 0.062, 0.050), vec3(0.560, 0.300, 0.105), smoothstep(-1.0, -0.25, up));
	c = mix(c, vec3(0.835, 0.555, 0.215), smoothstep(-0.40, 0.12, up));
	c = mix(c, vec3(0.990, 0.835, 0.470), smoothstep(0.10, 0.56, up));
	return mix(c, vec3(1.0, 0.985, 0.875), smoothstep(0.52, 0.95, up));
}

vec3 plate(vec2 p, float turn) {
	vec2 w = p + at;
	const float e1 = 0.9, e2 = 2.6;
	vec2 g1 = vec2(hgt(p + vec2(e1, 0.0)) - hgt(p - vec2(e1, 0.0)), hgt(p + vec2(0.0, e1)) - hgt(p - vec2(0.0, e1)));
	vec2 g2 = vec2(hgt(p + vec2(e2, 0.0)) - hgt(p - vec2(e2, 0.0)), hgt(p + vec2(0.0, e2)) - hgt(p - vec2(0.0, e2)));
	vec2 slope = -(g1 * 0.95 + g2 * 0.95);
	float h = hgt(p);
	float shine = texture(high, p / sheet).g;
	vec3 tn = texture(tone, p / sheet).rgb;
	float set_in = smoothstep(0.030, 0.085, max(tn.r, max(tn.g, tn.b)));
	// leaf beaten by hand: broad soft waves, hardly any grain
	vec2 wave = (nz(w / 900.0).rg - 0.5) * 1.10 + (nz(w / 260.0 + 0.3).gb - 0.5) * 0.26;
	float grain = (nz(w / 13.0).r - 0.5) * 0.07;
	// the squares of leaf overlap a little: brighter joins
	vec2 lf = (w + (nz(w / 300.0 + 0.5).rg - 0.5) * 22.0 + vec2(30.0, 12.0)) / vec2(97.0, 101.0);
	vec2 jn = abs(fract(lf) - 0.5);
	float joins = smoothstep(0.485, 0.497, max(jn.x, jn.y)) * 0.13;
	vec2 ld = normalize(sun);
	float up = dot(slope, ld) * 1.25 + dot(wave, ld) * 0.62 + 0.06 + grain + joins + turn * 0.42 - 0.10 * smoothstep(200.0, 1280.0, w.y);
	float edge = clamp(length(g2) * 1.6, 0.0, 1.0);
	up = mix(up, 0.34 + 0.34 * dot(slope, ld) + 0.25 * dot(wave, ld), shine);
	float rub = smoothstep(0.56, 0.70, nz(w / 210.0 + 0.7).r * 0.80 + nz(w / 31.0).g * 0.20) * smoothstep(0.25, 0.75, edge) * (1.0 - shine);
	vec3 au = metal(clamp(up, -1.0, 1.0));
	au = mix(au, vec3(0.440, 0.125, 0.075) * (0.70 + 0.55 * clamp(up + 0.4, 0.0, 1.0)), rub * 0.70);
	// glass: the colour deep inside, a soft window of light on top, dark joints
	float win = smoothstep(0.34, 0.95, dot(slope * 0.6 + wave * 0.9, ld) * 0.8 + 0.42 + 0.22 * nz(w / 330.0 + 0.6).b);
	vec3 gl = tn * (0.86 + 0.28 * nz(w / 90.0).g) * (0.82 + 0.34 * nz(w / 240.0 + 0.2).r) + (tn * 0.55 + vec3(0.10, 0.13, 0.15)) * win * 0.62;
	vec3 c = mix(au, gl, set_in);
	float low = 0.0;
	for (int i = 0; i < 8; i++) {
		float an = float(i) * 0.7854 + 0.3;
		low += max(0.0, hgt(p + vec2(cos(an), sin(an)) * (4.0 + 5.0 * float(i % 2))) - h);
	}
	c *= 1.0 - 0.62 * clamp(low / 2.6, 0.0, 1.0);
	// what is raised throws its shadow away from the sun
	float sh = max(hgt(p + ld * 4.0), hgt(p + ld * 8.0)) - h;
	c *= 1.0 - 0.42 * smoothstep(0.08, 0.40, sh);
	for (int i = 0; i < 2; i++) {
		if (casts[i].z > 1.0) {
			vec2 q = abs(w - vec2(9.0, 17.0) - casts[i].xy - casts[i].zw * 0.5) - casts[i].zw * 0.5;
			c *= 1.0 - 0.60 * smoothstep(20.0, -12.0, max(q.x, q.y));
		}
	}
	if (leaves) {
		c *= mix(0.10, 1.0, smoothstep(0.0, 3.2, abs(p.x - 360.0))) * mix(0.62, 1.0, smoothstep(2.0, 16.0, abs(p.x - 360.0)));
	}
	float in_press = step(press_r.x, w.x) * step(w.x, press_r.x + press_r.z) * step(press_r.y, w.y) * step(w.y, press_r.y + press_r.w) * press_k;
	c += c * in_press * 0.55;
	float band = exp(-pow((w.y + (w.x - 360.0) * 0.32 - sheen) / 70.0, 2.0));
	c += c * band * 0.95 + vec3(1.0, 0.84, 0.52) * band * 0.12;
	c *= 1.0 - 0.17 * min(1.0, walk.w);
	for (int i = 0; i < 2; i++) {
		vec4 lp = i == 0 ? lamp : walk;
		if (lp.w > 0.0) {
			vec2 q = lp.xy - w;
			float r = length(q);
			float f = lp.w * exp(-r * r / (lp.z * lp.z));
			c += c * f * (0.65 + 1.5 * max(0.0, dot(slope, q / max(r, 1.0)))) * vec3(1.15, 0.94, 0.68);
		}
	}
	return c * night.rgb;
}

vec3 through(vec2 p, float hx, float dir) {
	float c = cos(swing), s = sin(swing);
	float sx = (p.x - EYE.x) * dir, h = (hx - EYE.x) * dir;
	float dn = FAR * c + sx * s;
	if (abs(dn) < 1e-3) { return vec3(0.0); }
	float a = FAR * (sx - h) / dn;
	float depth = FAR - a * s;
	if (a < 0.0 || a > 360.0 || depth < 60.0) { return vec3(0.0); }
	return vec3(hx + dir * a, EYE.y + (p.y - EYE.y) * depth / FAR, 1.0);
}

void fragment() {
	if (leaves) {
		vec2 p = UV * size - origin;
		vec4 o = vec4(0.05, 0.02, 0.05, shut);
		vec3 l = through(p, 0.0, 1.0);
		vec3 r = through(p, 720.0, -1.0);
		float k = sin(swing);
		float dark = mix(1.0, 0.60, k);
		if (l.z > 0.5 && l.y > top) {
			o = vec4(plate(vec2(l.x, min(l.y, 1276.0)), k) * dark, 1.0);
		} else if (r.z > 0.5 && r.y > top) {
			o = vec4(plate(vec2(r.x, min(r.y, 1276.0)), -k) * dark, 1.0);
		}
		COLOR = o;
	} else {
		vec2 p = UV * sheet;
		float a = texture(high, UV).a;
		COLOR = vec4(plate(p, 0.0), a);
	}
}
