shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// The three pillar pairs built around the HUD. One painted atlas per pair (colour + gold mask, world-space normal, fx mask).
// The stone answers what the HUD shows: `charge` / `ready` per spell card on the left, `level` = height of the raise handle.
// fx.r = living matter (water, gold, alabaster), fx.g = marks beside the rail, fx.b = trim of each opening.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D fx_tex : filter_linear_mipmap, repeat_disable;
uniform int kind = 0;              // 0 nilometro, 1 naos, 2 canopos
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

// 1 inside the cell of card i, and how high the point is on its card (0 foot, 1 head)
vec2 cell(out float c, out float r) {
	float k = (-wp.y - 1.05) / 2.1;
	int i = int(clamp(floor(k), 0.0, 3.0));
	c = charge[i];
	r = ready[i];
	float on = step(0.0, k) * step(k, 4.0) * step(wp.x, 3.0);
	float up = clamp((wp.y + 2.1 + 2.1 * float(i) + 0.62) / 1.24, 0.0, 1.0);
	return vec2(on, up);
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
	float c;
	float r;
	vec2 q = cell(c, r);
	float full = smoothstep(c + 0.02, c - 0.03, q.y) * step(0.01, c);       // the part of the opening the charge has reached
	float right = step(3.0, wp.x);
	float below = right * smoothstep(level + 0.05, level - 0.05, wp.y) * step(-8.1, wp.y);
	float edge = right * exp(-pow((wp.y - level) / 0.10, 2.0));
	float rough = 0.92;
	float spec = 0.25;

	if (kind == 0) {
		// water runs down the basin, round every card up to its charge, and wets the ruler as high as the handle stands
		float down = wp.y * 7.0 + t * 5.0 + sin(wp.x * 17.0) * 0.8;
		float wave = 0.5 + 0.5 * sin(down + 1.4 * sin(down * 0.41 + 1.7));
		float crest = smoothstep(0.80, 0.97, wave);
		float cap = step(0.0, wp.y);
		float live = max(cap, q.x * mix(0.18, 1.0, max(full, r)));
		live = max(live, right * 0.55);
		col = mix(col, mix(vec3(0.05, 0.27, 0.34), vec3(0.20, 0.72, 0.72), live) * (0.80 + 0.35 * wave), fx.r * 0.80);
		glow += fx.r * live * (0.10 + 0.55 * crest) * vec3(0.30, 0.82, 0.80) * 0.50;
		glow += fx.b * q.x * r * (0.10 + 0.05 * sin(t * 4.0)) * vec3(0.45, 0.95, 0.88);
		float strip = right * step(0.355, abs(wp.x - 6.775)) * step(abs(wp.x - 6.775), 0.71) * step(wp.y, -2.54) * step(-6.94, wp.y);
		col = mix(col, col * vec3(0.52, 0.86, 0.86), strip * below * 0.75);
		glow += strip * edge * vec3(0.35, 0.85, 0.80) * 0.35;
		glow += fx.g * below * vec3(0.10, 0.62, 0.66) * (0.55 + 0.6 * push);
		rough = mix(rough, 0.25, max(fx.r, strip * below * 0.6));
		spec = mix(spec, 0.6, fx.r);
	} else if (kind == 1) {
		// a slow blade of sun crosses the gold leaf; a ready card gilds its own shrine, the bolt wakes the amulets it passes
		float sweep = fract(t * 0.16 + 0.10) * 26.0 - 6.0;
		float blade = exp(-pow((wp.y * -1.0 + wp.x * 0.9 * (1.0 - 2.0 * right) + right * 6.0 - sweep + 2.0) / 0.42, 2.0));
		glow += a.a * a.rgb * blade * 0.75;
		glow += fx.b * q.x * a.rgb * (r * (0.34 + 0.12 * sin(t * 4.0)) + full * 0.10);
		glow += fx.g * a.rgb * (below * (0.40 + 0.6 * push) + edge * 0.8);
		rough = mix(rough, 0.38, a.a);
		spec = mix(spec, 0.75, a.a);
	} else {
		// a flame inside the alabaster: each jar fills with light up to its charge, the lamp up to the handle
		float fl = 0.88 + 0.12 * sin(t * 7.3) * sin(t * 4.1 + 1.0) + 0.05 * sin(t * 13.0);
		float cup = smoothstep(0.2, 1.1, wp.y);
		float jar = q.x * fx.b * max(full * 0.42, r * 0.62);
		float lamp = below * step(wp.y, -2.5) * step(-8.1, wp.y) * 0.50 + edge * step(-7.95, wp.y) * step(wp.y, -2.6) * 0.35;
		float thin = 0.55 + 0.45 * smoothstep(0.55, 0.95, dot(a.rgb, vec3(0.33)));
		float lit = fx.r * fl * (cup * (0.50 + 0.70 * dusk) + jar * (1.0 + 0.5 * dusk) + lamp * (1.0 + 0.6 * push));
		glow += a.rgb * vec3(1.0, 0.60, 0.24) * lit * thin;
		col = mix(col, vec3(1.0, 0.86, 0.60), fx.g * below * 0.0);
		glow += fx.g * below * vec3(0.10, 0.22, 0.75) * 0.45 * fl;
		rough = mix(rough, 0.42, fx.r);
		spec = mix(spec, 0.5, max(fx.r, a.a));
	}
	// the figure at the foot keeps a small oil lamp when the night comes
	glow += a.rgb * vec3(1.0, 0.84, 0.62) * dusk * 0.34 * smoothstep(-9.35, -9.9, wp.y) * smoothstep(-11.35, -11.0, wp.y);
	// night falls on the stone; the gold keeps some of its own warmth
	ALBEDO = col * mix(vec3(1.0), mix(vec3(0.52, 0.46, 0.70), vec3(0.95, 0.70, 0.52), a.a * 0.9), dusk);
	EMISSION = glow * mix(1.0, 0.85, dusk);
	ROUGHNESS = rough;
	SPECULAR = spec;
}
