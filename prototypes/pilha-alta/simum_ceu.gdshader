shader_type canvas_item;
// Behind the balls of dust: the sky of the lithograph comes in over the sky of the game, the body of the wall closes the gaps between the balls,
// the river loses its light.
uniform sampler2D litho : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D ridge : repeat_disable, filter_linear;
uniform vec4 paint = vec4(0.0, 0.0, 720.0, 1280.0);
uniform vec2 box = vec2(720.0, 1280.0);
uniform float over = 0.0;
uniform float foot = 0.302;
uniform float sky = 0.0;
uniform float body = 0.0;
uniform float top = 300.0;                 // top of the wall
uniform float base = 380.0;                // its foot
uniform float river = 0.0;
uniform float near = 0.0;
uniform float clear = 0.0;                 // the wind turns: the sky opens from the left
uniform float t = 0.0;
uniform vec2 sun = vec2(359.0, 186.0);
uniform float sun_r = 73.0;
uniform vec3 tint : source_color = vec3(1.0);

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
	vec2 p = UV * box;
	float g = texture(grain, p / 150.0).g - 0.5;
	float open = seen(p);
	float bank = paint.y + 0.318 * paint.w;

	// the sky of 1849: ochre above, wine at the horizon
	vec2 u = vec2((p.x + t * 9.0) / 880.0, clamp((p.y - bank + 560.0) / 560.0, 0.0, 0.995));
	vec3 c = texture(litho, u).rgb;
	c = mix(c, c * vec3(0.80, 0.52, 0.52), smoothstep(0.45, 1.0, sky) * 0.75);
	float d = length(p - sun);
	float bands = smoothstep(0.35, 0.65, texture(litho, vec2((p.x - p.y * 0.6 + t * 14.0) / 420.0, 0.62 + p.y / 2600.0)).g);
	vec3 disc = mix(vec3(0.52, 0.12, 0.11), vec3(0.94, 0.33, 0.16), bands);
	c = mix(c, vec3(0.90, 0.46, 0.28), 0.55 * (1.0 - smoothstep(sun_r, sun_r * 1.9, d)));
	c = mix(c, disc, 1.0 - smoothstep(sun_r - 0.7, sun_r + 0.7, d));
	float a = smoothstep(0.0, 0.34, sky * 1.34 - (1.0 - clamp((p.y - 40.0) / max(1.0, bank - 40.0), 0.0, 1.0)) * 0.9 * (1.0 - sky) - (g + 0.5) * 0.34) * open * (1.0 - smoothstep(bank - 10.0, bank, p.y + g * 8.0));

	// the body of the wall
	float lump = texture(litho, vec2(p.x / 260.0, 0.55)).g * 26.0;
	float in_wall = smoothstep(top + 6.0, top + 34.0, p.y + lump) * body * open;
	float depth = clamp((p.y - top) / max(1.0, base - top), 0.0, 1.0);
	vec3 w = mix(vec3(0.62, 0.32, 0.30), vec3(0.25, 0.115, 0.165), smoothstep(0.0, 0.9, depth + g * 0.5));
	w *= mix(vec3(1.0), vec3(0.80, 0.56, 0.60), near);
	c = mix(c, w, in_wall);
	float drag = texture(grain, vec2((p.x - t * 46.0) / 420.0, p.y / 30.0)).r - 0.5;          // its foot is dust dragged by the wind
	a = max(a, in_wall * (1.0 - smoothstep(base - 20.0, base + 16.0, p.y + drag * 60.0)));

	// the river goes dark: the wall is mirrored in it, in horizontal strokes
	float wet = smoothstep(bank - 2.0, bank + 2.0, p.y) * river;
	float fy = p.y + sin(p.x * 0.021 + t * 0.7) * 3.0 + sin(p.x * 0.007 - t * 0.5) * 5.0;
	float hatch = abs(fract(fy / 6.0) - 0.5) * 2.0;
	float deep = clamp((p.y - bank) / 300.0, 0.0, 1.0);
	float mirror = texture(litho, vec2((p.x + sin(p.y * 0.35 + t * 1.6) * 5.0) / 300.0, 0.62)).g;
	vec3 rc = mix(vec3(0.50, 0.22, 0.24) * (0.65 + mirror * 0.7), vec3(0.17, 0.10, 0.18), deep);
	float ra = wet * mix(0.70, 0.50, deep) * (0.80 + 0.45 * (1.0 - smoothstep(0.35 - g * 0.4, 0.75 - g * 0.4, hatch))) * (1.0 - a);
	c = mix(rc, c, step(0.001, a) * clamp(a / max(0.001, a + ra), 0.0, 1.0));
	a = min(1.0, a + ra);

	a *= smoothstep(clear * 1.5 - 0.35, clear * 1.5, UV.x + (g + 0.5) * 0.35 + 0.0001) * step(clear, 0.999);
	COLOR = vec4(c * tint, a);
}
