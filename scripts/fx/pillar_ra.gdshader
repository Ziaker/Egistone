shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Ra: warm sandstone, feathers, turquoise and the red sun. The sun answers the HUD:
// over each card a half sun rises, its rays light one by one with the charge (like a sundial) and all of them shine when it is ready;
// the beads beside the rail warm up as high as the raise handle stands; a raise ruffles light up the feathers.
// fx.r = sun (1) and rays (.75), fx.g = beads of the rail, fx.b = cord round each card.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D fx_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 charge = vec4(0.0);   // 0..1 per spell card, top to bottom
uniform vec4 ready = vec4(0.0);    // eased 0..1
uniform float level = -7.6;        // world height of the raise handle
uniform float push = 0.0;          // 1 -> 0 after a raise
uniform float dusk = 0.0;
uniform float t = 0.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The atlas is painted down to world y -11.88; the bases of the Altar lie lower, so the plinth goes on mirrored.
	vec2 uv = vec2(UV.x, UV.y > 0.9935 ? 1.987 - UV.y : UV.y);
	vec4 a = texture(albedo_tex, uv);
	vec3 fx = texture(fx_tex, uv).rgb;
	vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 col = a.rgb;
	vec3 glow = vec3(0.0);
	float right = step(3.0, wp.x);
	float left = 1.0 - right;
	float x = wp.x - mix(-0.775, 6.775, right);

	float k = (-wp.y - 0.84) / 2.1;
	int i = int(clamp(floor(k), 0.0, 3.0));
	float on = step(0.0, k) * step(k, 4.0) * left;
	float c = charge[i];
	float r = ready[i];
	float foot = right * step(wp.y, -8.85) * step(-9.45, wp.y);       // the half sun under SUBIR
	c = mix(c, 1.0, foot);
	r = mix(r, 0.35 + 0.65 * push, foot);
	float in_sun = max(on, foot);
	float sun_y = mix(-1.385 - 2.1 * float(i), -9.365, foot);

	// the rays fill from sunrise (left) to sunset (right)
	vec2 p = vec2(x / 1.28, wp.y - sun_y);
	float ang = 1.0 - atan(max(p.y, 0.0), p.x) / PI;
	float is_ray = smoothstep(0.40, 0.60, fx.r) * (1.0 - smoothstep(0.82, 0.92, fx.r));
	float is_sun = smoothstep(0.86, 0.96, fx.r);
	float ray_on = smoothstep(ang - 0.02, ang + 0.05, c * 1.04) * step(0.01, c);
	float beat = 0.86 + 0.14 * sin(t * 3.2 - length(p) * 9.0);
	col = mix(col, a.rgb * mix(vec3(0.60, 0.42, 0.40), vec3(1.0, 0.94, 0.72), ray_on), is_ray * in_sun);
	float night = 1.0 + 0.9 * dusk;                                   // the suns are the lamps of the pillar after sunset
	glow += is_ray * in_sun * ray_on * vec3(1.0, 0.72, 0.28) * (0.12 + 0.42 * r * beat) * night;
	float free = 1.0 - in_sun;                                        // the discs of the capital and the niche always burn
	glow += is_sun * a.rgb * (free * (0.34 + 0.10 * sin(t * 1.4)) + in_sun * (0.06 + 0.22 * c + 0.38 * r * beat) * night);
	// its light on the cloth
	float d = length(vec2(x, (wp.y - sun_y) * 1.1));
	glow += in_sun * (1.0 - fx.r) * exp(-d * d / 0.14) * (0.10 * c + 0.42 * r * beat) * night * (0.10 + col) * vec3(1.0, 0.50, 0.16);
	// the cord of a ready card turns to light
	float run = 0.5 + 0.5 * sin((wp.y + x) * 5.0 - t * 3.0);
	glow += fx.b * on * r * col * vec3(1.0, 0.72, 0.34) * (0.16 + 0.42 * run * run);

	// beads: warm under the handle, plain over it
	float below = right * smoothstep(level + 0.06, level - 0.06, wp.y);
	float edge = right * exp(-pow((wp.y - level) / 0.16, 2.0));
	col = mix(col, col * mix(vec3(0.66, 0.62, 0.72), vec3(1.0), clamp(below + edge, 0.0, 1.0)), fx.g);
	float roll = exp(-pow((fract(wp.y * 0.20 - t * 0.22) - 0.5) / 0.10, 2.0));
	glow += fx.g * (0.15 + col) * mix(vec3(0.55, 0.85, 0.60), vec3(1.0, 0.70, 0.30), a.a) * (below * (0.20 + 0.22 * roll + 0.75 * push) + edge * 0.55);

	// feathers: a warm breath climbs them, stronger after a raise
	float plume = left * step(0.625, abs(x)) * step(wp.y, -1.4) * step(-9.4, wp.y) * (1.0 - a.a) * (1.0 - fx.b);
	float gust = exp(-pow((fract(wp.y * 0.09 - t * 0.10) - 0.5) / 0.05, 2.0));
	glow += plume * col * vec3(1.0, 0.74, 0.42) * gust * 0.30;
	glow += plume * col * vec3(1.0, 0.74, 0.42) * push * 0.35;
	// noon blade over the gold
	float blade = exp(-pow((fract(wp.y * 0.05 + x * 0.06 + t * 0.07) - 0.5) / 0.022, 2.0));
	glow += a.a * a.rgb * blade * 0.7;

	// the red sun lights the hat, the traveller keeps the last light of the day
	vec2 l1 = vec2(x, wp.y - 1.04);
	glow += step(0.0, wp.y) * (1.0 - fx.r) * exp(-dot(l1, l1) / 0.16) * col * vec3(1.0, 0.36, 0.14) * mix(0.25, 0.85, dusk);
	vec2 l2 = vec2(x, wp.y + 9.80);
	glow += step(wp.y, -9.5) * (1.0 - fx.r) * exp(-dot(l2, l2) / 0.20) * col * vec3(1.0, 0.44, 0.20) * mix(0.15, 0.70, dusk);
	glow += a.rgb * vec3(1.0, 0.82, 0.62) * dusk * 0.32 * smoothstep(-9.35, -9.9, wp.y) * smoothstep(-11.35, -11.0, wp.y);
	ALBEDO = col * mix(vec3(1.0), mix(vec3(0.54, 0.45, 0.68), vec3(0.95, 0.70, 0.52), a.a * 0.9), dusk);
	EMISSION = glow;
	ROUGHNESS = mix(mix(0.92, 0.35, fx.g), 0.38, a.a);
	SPECULAR = mix(mix(0.22, 0.6, fx.g), 0.72, a.a);
}
