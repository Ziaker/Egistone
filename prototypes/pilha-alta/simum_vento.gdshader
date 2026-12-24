shader_type canvas_item;
// The lines of the wind, in ink and in light, as engravers draw it: they run along the wall of dust, behind the stones.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 box = vec2(720.0, 1280.0);
uniform float from = 60.0;
uniform float to = 700.0;
uniform float wind = 0.0;
uniform float t = 0.0;
uniform vec3 tint : source_color = vec3(1.0);

vec4 lines(vec2 p, float gap, float speed, float seed) {
	float y = p.y + sin(p.x * 0.011 + t * 1.1 + seed) * 7.0 + sin(p.x * 0.027 - t * 0.8) * 2.5;
	float lane = floor(y / gap);
	float r = fract(sin(lane * 91.7 + seed * 13.1) * 4375.5);
	float r2 = fract(r * 57.3);
	float far = 620.0 + 420.0 * r2;
	float s = fract((p.x - t * speed * (0.75 + 0.6 * r)) / far + r * 7.0);
	float len = 0.16 + 0.26 * r2;
	float body = smoothstep(0.0, len * 0.75, s) * (1.0 - smoothstep(len * 0.86, len, s)) * step(0.45, fract(r * 23.0));
	float d = abs(fract(y / gap) - 0.5) * gap;
	float w = body * mix(0.5, 1.15, r);
	float a = (1.0 - smoothstep(w, w + 0.8, d)) * step(0.05, body);
	return vec4(r2 > 0.36 ? vec3(0.99, 0.83, 0.58) : vec3(0.16, 0.06, 0.10), a);
}

void fragment() {
	vec2 p = UV * box;
	vec4 a = lines(p, 13.0, 640.0, 1.0);
	vec4 b = lines(p, 21.0, 980.0, 4.0);
	vec3 c = mix(a.rgb, b.rgb, b.a);
	float al = max(a.a, b.a) * wind * smoothstep(from, from + 60.0, p.y) * (1.0 - smoothstep(to - 120.0, to, p.y));
	COLOR = vec4(c * tint, al * 0.9);
}
