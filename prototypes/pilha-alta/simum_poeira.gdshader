shader_type canvas_item;
// A ball of dust of the storm: a real round body with lobes on lobes, that rolls. Tones and grain of the lithograph by Roberts and Haghe (1849),
// contour in ink like the painted Nile. One instance per ball: INSTANCE_CUSTOM = roll, seed, light of its place in the wall, how worn.
uniform sampler2D ball : repeat_disable, filter_linear_mipmap;      // rgb normal, a height; the square folds into a sphere
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D ridge : repeat_disable, filter_linear;            // r the hills, g the pyramids (y / height of the painting)
uniform vec4 paint = vec4(0.0, 0.0, 720.0, 1280.0);                 // where the painting lies on the screen
uniform float over = 0.0;                                           // 0 behind the hills, 1 they are gone, 2 the pyramids too
uniform float foot = 0.302;
uniform vec2 sun = vec2(359.0, 186.0);
uniform vec4 well = vec4(0.0);                                      // x0, x1, y0 of the field of stones: no dust there (front layer only)
uniform vec3 tint : source_color = vec3(1.0);
uniform float haze = 0.0;                                           // far away the dust takes the colour of the sky
uniform float near = 0.0;                                           // near, it hides the sun: wine and soot
varying vec4 life;
varying vec2 at;
varying vec2 q;
varying float px;

void vertex() {
	life = INSTANCE_CUSTOM;
	q = VERTEX * 1.30;
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	px = length(MODEL_MATRIX[0].xy) / 1.30;
}

mat3 about(vec3 a, float t) {
	float c = cos(t), s = sin(t), k = 1.0 - c;
	return mat3(vec3(a.x * a.x * k + c, a.y * a.x * k + a.z * s, a.z * a.x * k - a.y * s),
		vec3(a.x * a.y * k - a.z * s, a.y * a.y * k + c, a.z * a.y * k + a.x * s),
		vec3(a.x * a.z * k + a.y * s, a.y * a.z * k - a.x * s, a.z * a.z * k + c));
}

vec4 look(vec3 d, float lod) {
	d /= abs(d.x) + abs(d.y) + abs(d.z);
	vec2 u = d.z >= 0.0 ? d.xy : (1.0 - abs(d.yx)) * vec2(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0);
	return textureLod(ball, ((u * 0.5 + 0.5) * 496.0 + 8.0) / 512.0, lod);
}

float st(float a, float x) {
	return smoothstep(a - 0.022, a + 0.022, x);
}

// how much of the storm is seen at a point: it stands behind the hills, pours over them (over 0..1), then over the pyramids (1..2), and only
// then crosses the river
float seen(vec2 p) {
	if (over >= 2.0)
		return 1.0;
	vec2 y = paint.y + texture(ridge, vec2((p.x - paint.x) / paint.z, 0.5)).rg * paint.w;
	float lump = (sin(p.x * 0.047 + 0.6) + sin(p.x * 0.021 + 2.1) * 1.4 + sin(p.x * 0.103) * 0.5) * 9.0;
	float f = paint.y + foot * paint.w;
	if (p.y > f - 0.5) {
		float flood = f + lump + 2100.0 * max(0.0, over - 1.55);
		return over <= 1.55 ? 0.0 : 1.0 - smoothstep(flood - 0.8, flood + 0.8, p.y);
	}
	if (p.y > y.g) {                          // a pyramid drowns in patches, from the top
		float n = 0.5 + 0.22 * sin(p.x * 0.083 + p.y * 0.11) + 0.16 * sin(p.x * 0.047 - p.y * 0.17 + 2.0) + 0.12 * sin(p.x * 0.21 + p.y * 0.05);
		float thr = 0.10 + 0.45 * n + 0.32 * (p.y - y.g) / max(1.0, f - y.g);
		return smoothstep(thr - 0.03, thr + 0.03, (over - 1.0) * 1.05);
	}
	float hill = min(mix(y.r, f, clamp(over, 0.0, 1.0)) + lump * sin(PI * clamp(over, 0.0, 1.0)), f);
	return 1.0 - smoothstep(hill - 0.8, hill + 0.8, p.y);
}

void fragment() {
	float r = length(q);
	mat3 m = about(normalize(vec3(sin(life.y * 40.0), cos(life.y * 71.0), 0.4)), life.y * 25.0) * about(vec3(1.0, 0.0, 0.0), -life.x);
	float lod = clamp(log2(300.0 / (2.0 * px)), 0.0, 4.0);
	float h = 1.08;
	vec4 s;
	vec3 v;
	for (int i = 0; i < 3; i++) {
		v = vec3(q, sqrt(max(0.0, h * h - r * r)));
		s = look(m * normalize(v), lod);
		h = 0.80 + 0.50 * s.a;
	}
	float rim = (h - r) * px;
	float a = smoothstep(-0.6, 0.6, rim);
	vec3 n = normalize((s.rgb * 2.0 - 1.0) * m);
	vec3 l = normalize(vec3((sun.x - at.x) / 420.0, -0.85, 0.42));
	float big = dot(normalize(v), l);
	float light = 0.5 + 0.5 * (0.46 * dot(n, l) + 0.54 * big);
	light *= mix(0.60, 1.05, smoothstep(0.05, 0.55, s.a));
	light += life.z;
	float g = texture(grain, at / 150.0).g - 0.5;
	float tone = light + g * 0.34 - near * 0.11;
	vec3 c = vec3(0.165, 0.075, 0.115);
	c = mix(c, vec3(0.335, 0.165, 0.215), st(0.20, tone));
	c = mix(c, vec3(0.545, 0.275, 0.300), st(0.36, tone));
	c = mix(c, vec3(0.765, 0.400, 0.310), st(0.53, tone));
	c = mix(c, vec3(0.910, 0.610, 0.390), st(0.70, tone));
	c = mix(c, vec3(0.985, 0.815, 0.560), st(0.86, tone));
	// shade in strokes, contour in ink: thin on the side of the sun, thick in the shade
	float w = abs(fract((at.x * 0.72 + at.y) / 4.4) - 0.5) * 2.0;
	float dark = clamp((0.42 - light) / 0.30, 0.0, 1.0);
	c = mix(c, vec3(0.12, 0.05, 0.09), (1.0 - smoothstep(dark * 0.62 - 0.3, dark * 0.62 + 0.3, w)) * step(0.02, dark) * 0.42);
	float pen = mix(0.35, 1.7, smoothstep(0.75, 0.15, 0.5 + 0.5 * big)) * clamp(px / 34.0, 0.55, 1.25);
	c = mix(c, vec3(0.13, 0.055, 0.09), (1.0 - smoothstep(pen - 0.5, pen + 0.6, rim)) * 0.80);
	c = mix(c, vec3(0.93, 0.62, 0.44), haze);
	c *= mix(vec3(1.0), vec3(0.86, 0.57, 0.55), near);
	// worn out: it crumbles into grains, the hollows first
	float keep = s.a * 0.62 + (texture(grain, at / 71.0).r) * 0.55;
	float lost = life.w * 1.25 - 0.08;
	a *= smoothstep(lost - 0.05, lost + 0.05, keep);
	// behind the hills, until it pours over them
	a *= seen(at);
	// never over the field of the stones
	if (well.y > well.x) {
		float d = min(min(at.x - well.x, well.y - at.x), at.y - well.z);
		a *= smoothstep(0.0, -16.0, d + (keep - 0.5) * 18.0);
	}
	COLOR = vec4(c * tint, a);
}
