shader_type canvas_item;
// Cloth of the missions ribbon on the title. The node is bigger than the cloth: `size` px of the node, `cloth` its rest box.
uniform vec2 size = vec2(230.0, 130.0);
uniform vec4 cloth = vec4(40.0, 34.0, 190.0, 62.0);
uniform vec3 dye : source_color = vec3(0.05, 0.55, 0.38);
uniform vec3 deep : source_color = vec3(0.02, 0.27, 0.2);
uniform vec3 thread : source_color = vec3(1.0, 0.86, 0.52);
uniform float clock = 0.0;
uniform float live = 1.0;      // 0 with reduced motion
uniform float glow = 0.0;      // a mission waits to be collected
uniform sampler2D face : filter_linear, repeat_disable;     // icon and word, drawn on the cloth

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float vnoise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }

// cloth space: q.x along the cloth from its held end (px), q.y across it (0 .. width)
void shape(vec2 p, out vec2 q, out float slope) {
	q = vec2(cloth.x + cloth.z - p.x, p.y - cloth.y);
	float s = clamp(q.x / cloth.z, 0.0, 1.3), ph = q.x * 0.050 - clock * 5.2;
	q.y -= live * (sin(ph) * 8.5 + sin(ph * 0.47 + 1.3) * 3.8) * s;
	slope = live * cos(ph) * s;
}

float cover(vec2 q) {
	float len = cloth.z, wid = cloth.w;
	float fray = (vnoise(vec2(q.x * 0.35, 3.0)) - 0.5) * 2.2;
	float d = min(q.y + fray, wid - q.y - fray);
	float notch = (0.5 - abs(q.y / wid - 0.5)) * wid * 0.78;          // swallow tail
	d = min(d, len - notch - q.x + (vnoise(vec2(q.y * 0.5, 9.0)) - 0.5) * 3.0);
	return min(d, q.x + 30.0);
}

void fragment() {
	vec2 p = UV * size;
	float len = cloth.z, wid = cloth.w;
	vec2 q; float sl;
	shape(p, q, sl);
	float d = cover(q);
	float a = smoothstep(-0.6, 0.6, d);
	// weave, folds, hems
	float weave = 0.5 + 0.5 * sin(q.x * 2.1) * sin(q.y * 2.1);
	vec3 col = mix(dye, deep, clamp(0.10 - sl * 0.55, 0.0, 0.85));
	col += dye * max(sl, 0.0) * 0.42;
	col *= 0.95 + 0.06 * weave + 0.07 * (vnoise(q * vec2(0.05, 0.6)) - 0.5);
	float hem = min(abs(q.y - 6.0), abs(wid - 6.0 - q.y));
	col = mix(col, thread, (1.0 - smoothstep(0.7, 1.7, hem)) * 0.95);
	float dash = step(0.5, fract(q.x / 9.0));
	float hem2 = min(abs(q.y - 10.5), abs(wid - 10.5 - q.y));
	col = mix(col, thread, (1.0 - smoothstep(0.5, 1.4, hem2)) * dash * 0.7);
	// the word follows the cloth
	vec2 fuv = vec2(1.0 - q.x / len, q.y / wid);
	if (fuv.x > 0.0 && fuv.x < 1.0 && fuv.y > 0.0 && fuv.y < 1.0) {
		vec4 sh = texture(face, fuv - vec2(0.0, 2.2) / vec2(len, wid));
		col = mix(col, deep * 0.5, sh.a * 0.55);
		vec4 f = texture(face, fuv);
		col = mix(col, f.rgb * (1.0 + 0.18 * sl), f.a);
	}
	// sheen that crosses the cloth
	float period = mix(4.2, 1.9, glow);
	float band = q.x + q.y * 0.6 - (1.0 - fract(clock / period)) * (len + 420.0) + 160.0;
	col += live * (0.20 + 0.18 * glow) * thread * exp(-band * band / 260.0);
	col = mix(deep * 0.45, col, smoothstep(0.6, 2.2, d));                 // ink rim
	// shadow on the painting
	vec2 qs; float s2;
	shape(p - vec2(3.0, 9.0), qs, s2);
	float sa = smoothstep(-7.0, 6.0, cover(qs)) * 0.34;
	COLOR = vec4(mix(vec3(0.10, 0.07, 0.10), col, a), max(a, sa * (1.0 - a)));
}
