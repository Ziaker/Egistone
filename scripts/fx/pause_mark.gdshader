shader_type canvas_item;
render_mode unshaded;
// What marks the choice that is on in the Settings of the pause. Plate: a wash of colour laid with a brush that runs dry at the end.
// Ink: a ribbon of ink with a pale rim. It grows from where the finger was.
uniform int look = 0;
uniform vec2 size = vec2(200.0, 64.0);
uniform float grow = 1.0;
uniform float from = 0.5;                     // x of the finger, 0..1
uniform float fade = 1.0;                     // the one that was on dries out
uniform float k = 1.0;                        // the way in
uniform vec2 seed = vec2(0.0);
uniform float t = 0.0;
uniform vec4 accent : source_color = vec4(0.72, 0.20, 0.12, 1.0);
uniform vec4 pale : source_color = vec4(0.98, 0.91, 0.80, 1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

vec4 nz(vec2 p) { return texture(noise_tex, p); }

void fragment() {
	vec2 p = UV * size, s = p + seed;
	float reach = grow * (max(from, 1.0 - from) * size.x + 40.0);
	if (look == 0) {
		vec2 w = (nz(s / 330.0).rg - 0.5) * 20.0 + (nz(s / 62.0 + 0.2).gb - 0.5) * 5.0;
		vec2 q = abs(p + w - size * 0.5) - (size * 0.5 - vec2(16.0, 15.0));
		float m = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 6.0;
		float grit = nz(s / 21.0).r * 0.6 + nz(s / 9.0 + 0.5).g * 0.4 - 0.5;
		float dry = smoothstep(size.x * 0.68, size.x * 0.96, p.x) * smoothstep(0.42, 0.56, nz(vec2(s.x / 330.0, s.y / 13.0)).b);
		float a = smoothstep(2.4, -2.4, m) * (1.0 - 0.80 * dry);
		a *= 0.74 + 0.26 * smoothstep(-11.0, -1.0, m) + 0.42 * grit * smoothstep(0.0, -20.0, m) + 0.18 * (nz(s / 190.0).b - 0.5);
		a *= smoothstep(reach, reach - 26.0, abs(p.x + w.x - from * size.x));
		COLOR = vec4(mix(vec3(1.0), accent.rgb * 1.35 + 0.10, 0.80) * vec3(0.980, 0.926, 0.838), clamp(a * 0.92, 0.0, 1.0) * fade * smoothstep(0.75, 1.0, k));
	} else {
		float yy = p.y - size.y * 0.5;
		float edge = 3.0 * sin(s.x * 0.030 + t * 0.7) + 2.0 * sin(s.x * 0.061 - t * 0.9);
		float hw = min(size.x * 0.5 - 6.0, reach);
		float c = mix(from * size.x, size.x * 0.5, smoothstep(0.3, 1.0, grow));
		float b = max(abs(p.x - c) - hw + 12.0 * pow(abs(yy) / (size.y * 0.5), 2.0), abs(yy + edge * 0.5) - size.y * 0.5 + 9.0);
		float aa = fwidth(b);
		COLOR = vec4(mix(pale.rgb, accent.rgb, smoothstep(aa, -aa, b)), smoothstep(3.6 + aa, 3.6 - aa, b) * fade * smoothstep(0.35, 0.80, k));
	}
}
