// Drops, bubbles, rings of water and puffs of dust of the curses of Sobek: one draw call. INSTANCE_CUSTOM = kind, strength, seed, age 0..1.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_water.gdshaderinc"
varying flat vec4 look;
varying flat vec2 ax;
varying flat vec2 ay;
varying float at_x;

void vertex() {
	look = INSTANCE_CUSTOM;
	ax = normalize(MODEL_MATRIX[0].xy + vec2(1e-6, 0.0));
	ay = normalize(MODEL_MATRIX[1].xy + vec2(0.0, 1e-6));
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at_x = 3.0 + (w.x - 3.0) * 30.1 / (30.4 - w.z);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
	float r = length(p);
	vec3 c;
	float a;
	if (look.x < 0.5) {                          // a drop: round below, drawn out behind
		float tail = max(p.y, 0.0);
		float q = length(vec2(p.x * (1.0 + tail * 1.5), p.y));
		float nz = sqrt(max(0.0, 1.0 - min(q * q, 1.0)));
		c = through(SCREEN_UV, p, 0.5, 0.02);
		c = mix(c, vec3(0.361, 0.769, 0.722), 0.58);
		c = mix(c, W_DARK, ss(0.75, 0.30, nz) * ss(0.2, -0.4, p.y * 0.8 - p.x * 0.5) * 0.85);
		c = mix(c, vec3(0.788, 0.961, 0.918), ss(0.70, 0.30, nz) * ss(0.0, 0.6, p.y * 0.8 - p.x * 0.5) * 0.8);
		c = mix(c, vec3(1.0), ss(0.30, 0.18, length(p - vec2(-0.30, 0.30))));
		a = ss(1.0, 0.86, q);
	} else if (look.x < 1.5) {                   // a bubble
		c = mix(through(SCREEN_UV, p, 0.2, 0.012), vec3(0.749, 0.953, 0.902), 0.30);
		c = mix(c, vec3(0.914, 1.0, 0.965), ss(0.62, 0.86, r) * ss(-0.5, 0.7, p.y * 0.7 - p.x * 0.5) * 0.85);
		c = mix(c, vec3(1.0), ss(0.24, 0.16, length(p - vec2(-0.34, 0.36))));
		c = mix(c, vec3(1.0), ss(0.12, 0.06, length(p - vec2(0.34, -0.42))) * 0.7);
		c = mix(c, vec3(0.059, 0.310, 0.345), ss(0.83, 0.93, r) * 0.85);
		a = ss(1.0, 0.94, r) * max(smoothstep(0.0, 1.0, r), 0.55);
	} else if (look.x < 2.5) {                   // rings on still water
		float n = wn(p * 1.5 + look.z * 7.0 + TIME * 0.4);
		float q = r + (n - 0.5) * 0.16;
		float a1 = ss(0.09, 0.02, abs(q - 0.85)) * ss(0.40, 0.52, n);
		float a2 = ss(0.09, 0.02, abs(q - 0.50)) * ss(0.58, 0.46, n) * 0.7;
		float dk = ss(0.10, 0.02, abs(q - 0.74)) * 0.5;
		c = mix(vec3(0.047, 0.255, 0.322), vec3(0.663, 0.922, 0.863), clamp(a1 + a2, 0.0, 1.0));
		a = clamp(a1 + a2 + dk, 0.0, 1.0) * ss(1.0, 0.92, q);
	} else if (look.x > 3.5) {                   // a drop of glass: the board upside down in it
		vec2 q = vec2(p.x / (1.0 - 0.28 * max(p.y, 0.0)), p.y);
		float nz = sqrt(max(0.0, 1.0 - min(dot(q, q), 1.0)));
		vec2 n = ax * q.x + ay * q.y;
		vec2 u = vec2(-n.x, n.y * 0.56) * 0.075;
		vec3 b = vec3(texture(screen_tex, SCREEN_UV + u * 1.1).r, texture(screen_tex, SCREEN_UV + u).g, texture(screen_tex, SCREEN_UV + u * 0.9).b);
		b = mix(b, b * vec3(0.36, 1.0, 1.02), 0.52);
		b = mix(b, to_light(W_MID), 0.054);
		b = mix(b, to_light(W_AQUA), 0.22);
		b = mix(b, vec3(0.79, 0.96, 0.89), ss(0.86, 0.90, n.x * 0.5 - n.y * 0.62 + nz * 0.6) * 0.75);
		b = mix(b, to_light(vec3(0.231, 0.153, 0.114)), ss(0.40, 0.30, nz));
		c = to_show(mix(b, vec3(1.0), ss(0.955, 0.965, n.y * 0.60 - n.x * 0.40 + nz * 0.69)));
		a = ss(1.0, 0.93, length(q)) * step(-0.06, at_x) * step(at_x, 6.06);
	} else {                                     // dust
		float n = wn(p * 1.5 + look.z * 31.0 + look.w * 0.8);
		c = mix(vec3(0.659, 0.478, 0.345), vec3(0.933, 0.780, 0.612), ss(0.35, 0.60, n + p.y * 0.25));
		a = ss(0.80, 0.50, r + (n - 0.5) * 0.9);
	}
	ALBEDO = to_light(c);
	ALPHA = a * look.y;
}
