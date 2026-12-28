shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Anubis: obsidian, linen, aged brass and the blue fire of the Duat. The fire answers the HUD:
// each seal burns with the charge of the card under it and flares when it is ready; the lamps of the twelve hours light up as high
// as the raise handle stands; a raise sends a gust up the pillar. fx.r = fire, fx.g = lamps of the rail, fx.b = brass round each card.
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

float flick(float seed) {
	return 0.86 + 0.14 * sin(t * 7.1 + seed * 2.7) * sin(t * 4.3 + seed) + 0.06 * sin(t * 15.0 + seed * 5.0);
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

	// a seal and the card under it are one cell, 2.1 units high
	float k = (-wp.y - 0.84) / 2.1;
	int i = int(clamp(floor(k), 0.0, 3.0));
	float on = step(0.0, k) * step(k, 4.0) * left;
	float c = charge[i];
	float r = ready[i];
	float seal_y = -1.16 - 2.1 * float(i);

	// the fire in the seals, and the light it throws on linen, brass and glass
	float burn = mix(1.0, 0.16 + 0.50 * c + 0.75 * r, on);
	burn = mix(burn, 0.75 + 0.8 * push, right * step(wp.y, -8.9) * step(-9.4, wp.y));
	float f = flick(float(i) * 1.7 + right * 4.0 + floor(wp.y));
	col = mix(col, a.rgb * mix(vec3(0.20, 0.17, 0.34), vec3(1.0), clamp(burn, 0.0, 1.0)), fx.r);
	glow += fx.r * a.rgb * burn * f * 0.95;
	float d = length(vec2(x, (wp.y - seal_y) * 1.25));
	float halo = on * exp(-d * d / 0.16) * (0.20 * c + 0.55 * r) * f;
	halo += right * exp(-dot(vec2(x, wp.y + 9.14), vec2(x, wp.y + 9.14)) / 0.16) * (0.25 + 0.7 * push);
	glow += (1.0 - fx.r) * halo * (0.25 + col) * vec3(0.12, 0.50, 0.95);

	// brass round a ready card: a cold light runs along it
	float turn = 0.5 + 0.5 * sin(atan(x, wp.y - seal_y + 1.05) * 2.0 - t * 2.6);
	glow += fx.b * on * r * (0.12 + 0.55 * pow(turn, 6.0)) * vec3(0.42, 0.78, 1.0) * (0.4 + col);

	// the lamps of the hours: lit under the handle, asleep over it
	float hour_y = floor((wp.y + 6.80) / 0.725) * 0.725 - 6.80 + 0.22;
	float lit = right * smoothstep(level + 0.16, level - 0.10, hour_y);
	float near = right * exp(-pow((hour_y - level) / 0.42, 2.0));
	float lamp = clamp(lit + near * 0.6, 0.0, 1.25);
	vec3 asleep = vec3(0.035, 0.050, 0.150) * (0.5 + a.g);             // only a dark blue ember is left
	col = mix(col, mix(asleep, a.rgb, clamp(lamp, 0.0, 1.0)), fx.g);
	float gust = 1.0 + 1.2 * push;
	glow += fx.g * a.rgb * lamp * flick(hour_y * 3.1 + x) * 0.95 * gust;
	float strip = right * step(0.33, abs(x)) * step(wp.y, -2.5) * step(-6.95, wp.y);
	vec2 q = vec2(abs(x) - 0.545, (wp.y - hour_y) * 0.62);
	glow += strip * (1.0 - fx.g) * exp(-dot(q, q) / 0.030) * lamp * gust * (0.12 + col) * vec3(0.10, 0.42, 0.90);

	// volcanic glass: a slow cold sheen, and gold that keeps its shine
	float glass = (1.0 - a.a) * smoothstep(0.02, 0.16, a.b - max(a.r, a.g));
	float sheen = exp(-pow((fract(wp.y * 0.045 + x * 0.05 + t * 0.045) - 0.5) / 0.035, 2.0));
	glow += glass * sheen * vec3(0.16, 0.18, 0.42) * 0.6;
	// lantern light on the bust and on the shawl of the capital
	vec2 l0 = vec2(x + (right * 2.0 - 1.0) * 0.41, wp.y + 10.93);
	float foot = step(wp.y, -9.5) * exp(-dot(l0, l0) / 0.22);
	vec2 l1 = vec2(x, wp.y - 0.62);
	float head = step(0.0, wp.y) * exp(-dot(l1, l1) / 0.24);
	glow += (1.0 - fx.r) * (foot + head) * (0.05 + col) * vec3(0.14, 0.44, 0.85) * mix(0.30, 0.85, dusk) * flick(2.0);

	glow += a.rgb * vec3(0.80, 0.84, 1.0) * dusk * 0.30 * smoothstep(-9.35, -9.9, wp.y) * smoothstep(-11.35, -11.0, wp.y);
	ALBEDO = col * mix(vec3(1.0), mix(vec3(0.56, 0.52, 0.80), vec3(0.95, 0.72, 0.56), a.a * 0.9), dusk);
	EMISSION = glow;
	ROUGHNESS = mix(mix(0.90, 0.26, glass), 0.42, a.a);
	SPECULAR = mix(mix(0.22, 0.65, glass), 0.70, a.a);
}
