shader_type canvas_item;
// Progress of a mission: a channel cut in the papyrus that fills with malachite water, drawn like the Egyptians drew it.
uniform vec2 size = vec2(300.0, 16.0);
uniform float k = 0.5;
uniform float clock = 0.0;
uniform float full = 0.0;
uniform vec3 deep : source_color = vec3(0.07, 0.27, 0.22);
uniform vec3 dye : source_color = vec3(0.11, 0.56, 0.42);
uniform vec3 bed : source_color = vec3(0.66, 0.72, 0.59);
uniform vec3 pale : source_color = vec3(0.75, 0.88, 0.79);

void fragment() {
	vec2 p = UV * size;
	float r = size.y * 0.5;
	float d = r - length(vec2(max(abs(p.x - size.x * 0.5) - size.x * 0.5 + r, 0.0), p.y - r));
	float a = smoothstep(0.0, 1.0, d);
	vec3 low = bed * mix(0.86, 1.06, UV.y);
	float front = k * size.x + sin(p.y * 0.7 + clock * 4.0) * 1.5 * step(0.001, k) * step(k, 0.999);
	float w = smoothstep(0.7, -0.7, p.x - front);
	float zig = abs(fract((p.x - clock * 9.0) / 11.0) - 0.5) * 2.0;
	float line = abs(p.y - r - (zig - 0.5) * 5.0);
	vec3 wat = mix(dye * 1.12, dye * 0.86, UV.y);
	wat = mix(wat, pale, smoothstep(1.5, 0.6, line) * 0.85);
	wat = mix(wat, vec3(1.0, 0.97, 0.85), exp(-pow((p.x - fract(clock * 0.45) * (size.x + 160.0) + 60.0) / 16.0, 2.0)) * 0.55 * full);
	vec3 col = mix(low, wat, w);
	col = mix(col, pale, smoothstep(2.2, 0.8, abs(p.x - front + 1.2)) * w * step(k, 0.999));
	col = mix(deep, col, smoothstep(1.2, 2.2, d));
	COLOR = vec4(col, a);
}
