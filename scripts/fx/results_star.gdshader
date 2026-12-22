shader_type canvas_item;
render_mode unshaded;
// A star of the results: struck gold drawn in ink and cut out in paper, with the round red heart of the stars on the tomb
// ceilings (Petrie, "Egyptian Decorative Art", 1895). `won` 0..1 turns the empty one into gold, `flash` is the instant it lands.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D hatch_tex : filter_linear, repeat_enable;
uniform float size = 220.0;
uniform float radius = 74.0;
uniform float won = 0.0;
uniform float flash = 0.0;
uniform float glint = -1.0;
uniform float seed = 0.0;
const float FAT = 0.47;
const float FIFTH = 1.2566371;
const vec2 FROM = vec2(-0.55, 0.835);

float star(vec2 p, float r) {
	const vec2 k1 = vec2(0.809016994, -0.587785252);
	const vec2 k2 = vec2(-0.809016994, -0.587785252);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= r;
	vec2 ba = FAT * vec2(0.587785252, 0.809016994) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

float lean(float s, float side) {
	vec2 e = FAT * vec2(0.587785252, 0.809016994) - vec2(0.0, 1.0);
	vec2 n = normalize(vec2(-e.y, e.x));
	n.x *= side;
	return dot(vec2(n.x * cos(s) + n.y * sin(s), -n.x * sin(s) + n.y * cos(s)), FROM);
}

// how much light the facet under p takes, -1..1; the ridges and valleys are one pixel soft
float facet(vec2 p) {
	float a = atan(p.x, p.y), l = length(p);
	float s = round(a / FIFTH) * FIFTH;
	float u = a - s;
	float side = u < 0.0 ? -1.0 : 1.0;
	float n = mix(lean(s, -1.0), lean(s, 1.0), smoothstep(-0.9, 0.9, l * sin(u)));
	return mix(n, lean(s + side * FIFTH, -side), 0.5 * (1.0 - smoothstep(0.0, 0.9, l * sin(FIFTH * 0.5 - abs(u)))));
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	p.y = -p.y;
	vec2 at = p + seed * 53.0;
	float n1 = texture(noise_tex, at / 190.0).r, n2 = texture(noise_tex, at / 61.0 + 0.3).g;
	float lit = facet(p);
	vec2 q = p + (vec2(n1, n2) - 0.5) * 5.0;
	float d = star(q, radius) - 5.0;
	float cut = smoothstep(0.8, -0.8, d - 11.0);
	float ink = smoothstep(0.8, -0.8, d - 2.4);
	float face = smoothstep(0.8, -0.8, d);
	float sh = smoothstep(6.0, -6.0, star(q + vec2(-6.0, 9.0), radius) - 17.0) * 0.45;

	vec3 gold = mix(vec3(0.80, 0.42, 0.10), vec3(1.0, 0.77, 0.25), smoothstep(-0.55, 0.75, lit));
	gold = mix(gold, vec3(1.0, 0.92, 0.60), smoothstep(0.70, 1.0, lit) * 0.8);
	gold *= 0.90 + 0.18 * n1;
	float ha = texture(hatch_tex, at / 58.0).a * smoothstep(0.05, -0.5, lit);
	gold = mix(gold, vec3(0.32, 0.12, 0.09), ha * 0.70);
	vec3 empty = mix(vec3(0.20, 0.20, 0.27), vec3(0.29, 0.29, 0.36), smoothstep(-0.4, 0.8, lit)) * (0.9 + 0.2 * n2);
	empty = mix(empty, vec3(0.08, 0.07, 0.12), ha * 0.55);

	float hd = length(p) - radius * 0.20;
	float ring = smoothstep(3.0, 1.6, hd);
	vec3 heart = mix(vec3(0.60, 0.10, 0.06), vec3(0.93, 0.27, 0.13), smoothstep(-1.0, 1.0, dot(p, FROM) / (radius * 0.2)));
	gold = mix(gold, vec3(0.23, 0.10, 0.09), ring);
	gold = mix(gold, heart, smoothstep(0.6, -0.6, hd));
	gold = mix(gold, vec3(1.0, 0.85, 0.7), smoothstep(3.2, 1.8, length(p - radius * vec2(-0.075, 0.08))));
	empty = mix(empty, vec3(0.10, 0.09, 0.14), ring * smoothstep(-0.8, 0.4, hd));
	gold += vec3(0.9, 0.8, 0.55) * 0.55 * exp(-pow((p.x * 0.6 - p.y - (glint * 2.6 - 1.3) * radius) / (radius * 0.13), 2.0));

	vec3 rim = mix(vec3(0.36, 0.35, 0.42), vec3(0.985, 0.915, 0.80) * (0.90 + 0.12 * n2), won);
	vec3 c = mix(mix(rim, vec3(0.20, 0.08, 0.08), ink), mix(empty, gold, won), face);
	float a = max(cut, sh);
	c = mix(vec3(0.15, 0.04, 0.09), c, cut / max(cut + sh * (1.0 - cut), 0.001));
	float burst = flash * exp(-pow(max(d, 0.0) / (radius * 0.35), 2.0));
	c = mix(c, vec3(1.0, 0.97, 0.86), flash * cut);
	float oa = a + burst * (1.0 - a);
	COLOR = vec4(mix(vec3(1.0, 0.90, 0.62), c, a / max(oa, 0.001)), oa * COLOR.a);
}
