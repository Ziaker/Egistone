shader_type canvas_item;
// The cloth of the ribbon crosses the whole screen: the change between the title and the missions. `lead` and `tail` run 0..1.
uniform vec2 size = vec2(720.0, 1280.0);
uniform float lead = 0.0;
uniform float tail = 0.0;
uniform float clock = 0.0;
uniform bool flip = false;           // coming back
uniform vec3 dye : source_color = vec3(0.05, 0.55, 0.38);
uniform vec3 deep : source_color = vec3(0.02, 0.27, 0.2);
uniform vec3 thread : source_color = vec3(1.0, 0.86, 0.52);

void fragment() {
	vec2 p = UV * size;
	float L = size.x, C = size.y;
	float x = size.x - p.x;
	if (flip) x = L - x;
	float y = p.y;
	float wave = sin(y / C * 7.0 + clock * 9.0) * 26.0 + sin(y / C * 17.0 - clock * 13.0) * 9.0;
	float reach = L + 200.0;
	float f = lead * reach - 100.0 + wave - x, b = x - (tail * reach - 100.0 + sin(y / C * 6.0 + clock * 8.0 + 2.0) * 28.0);
	float d = min(f, b);
	float ph = x * 0.021 + sin(y * 0.006 + clock * 2.0) * 1.7 - clock * 7.0;
	float s = cos(ph) * 0.65 + cos(ph * 2.3 + y * 0.004) * 0.35;
	vec3 col = mix(dye, deep, clamp(0.16 - s * 0.55, 0.0, 0.8)) + dye * max(s, 0.0) * 0.35;
	col *= 0.96 + 0.05 * sin(p.x * 2.1) * sin(p.y * 2.1);
	col = mix(col, thread, smoothstep(2.4, 1.2, abs(d - 16.0)));
	col = mix(col, thread, smoothstep(1.8, 0.8, abs(d - 25.0)) * step(0.5, fract(y / 16.0)) * 0.8);
	col = mix(deep * 0.45, col, smoothstep(1.0, 3.5, d));
	float a = smoothstep(-0.8, 0.8, d);
	float sh = smoothstep(-46.0, 0.0, d) * 0.36 * (1.0 - a);
	COLOR = vec4(mix(vec3(0.05, 0.08, 0.07), col, a), max(a, sh));
}
