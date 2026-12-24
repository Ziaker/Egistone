shader_type canvas_item;
// On the maps built in 3D the storm also comes between the buildings and the stones: first the dust in the air, in the colours of the lithograph.
uniform sampler2D litho : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 box = vec2(720.0, 1280.0);
uniform float amount = 0.0;
uniform float near = 0.0;                  // 0 ochre, far away; 1 coal red, here
uniform float clear = 0.0;
uniform float t = 0.0;
uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	vec2 p = UV * box;
	float g = texture(grain, p / 150.0).g - 0.5;
	float cloud = texture(litho, vec2((p.x - t * 26.0 - p.y * 0.35) / 640.0, 0.30 + p.y / 2600.0)).g;
	float k = clamp(amount * (0.62 + 0.75 * cloud) + g * 0.45 * amount, 0.0, 0.95);
	float hatch = abs(fract((p.x * 0.72 + p.y) / 4.4) - 0.5) * 2.0;
	vec3 c = mix(vec3(0.80, 0.47, 0.32), vec3(0.34, 0.135, 0.165), near) * (0.74 + 0.55 * cloud);
	c *= 1.0 - 0.20 * (1.0 - smoothstep(k * 0.8 - 0.3, k * 0.8 + 0.3, hatch));
	k *= smoothstep(clear * 1.5 - 0.35, clear * 1.5, UV.x + (g + 0.5) * 0.35 + 0.0001) * step(clear, 0.999);
	COLOR = vec4(c * tint, k);
}
