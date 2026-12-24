shader_type canvas_item;
render_mode unshaded;
// Hemp cord: three strands laid round each other. UV.x runs along it (tiles), UV.y across.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float shadow = 0.0;
uniform float grow = 1.0;
uniform vec4 night : source_color = vec4(1.0);
varying float along;
void vertex() { along = UV.x; }
void fragment() {
	float v = UV.y * 2.0 - 1.0;
	float edge = 1.0 - abs(v);
	if (shadow > 0.5) {
		COLOR = vec4(0.09, 0.03, 0.03, 0.55 * smoothstep(0.0, 0.75, edge));
	} else {
		float s = fract(UV.x * 1.55 + v * 0.42);
		float ridge = sin(s * 3.14159);
		float lit = sqrt(max(0.0, 1.0 - v * v)) * 0.55 + 0.45 * (-v * 0.6 + 0.4);
		float fib = texture(noise_tex, vec2(UV.x * 0.62 + v * 0.20, v * 0.11 + UV.x * 0.05)).g;
		vec3 c = mix(vec3(0.25, 0.145, 0.075), vec3(0.86, 0.70, 0.45), clamp(ridge * (0.30 + 0.85 * lit) * (0.62 + 0.62 * fib), 0.0, 1.0));
		c *= mix(0.45, 1.0, smoothstep(0.0, 0.30, ridge));
		float hair = step(0.82, texture(noise_tex, vec2(UV.x * 2.3, 0.4)).r) * 0.10;
		COLOR = vec4(c * night.rgb, smoothstep(0.02 - hair, 0.20 - hair, edge));
	}
}
