// The clear water over the bottom rows (Debaixo d'Agua, "O Aquario"): the stones bent and wet behind it, the net of light, slanted rays, the torn
// foam of the line. Film: docs/art-previews/debaixo-dagua-2026-12-30 (cenas/opt.py, kit.py).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_water.gdshaderinc"

uniform vec2 size = vec2(6.0, 4.3);     // the quad, in cells of the plane of the stones; y = 0 at the foot of the board
uniform float foot = -0.45;
uniform float level = 0.0;              // the line over the foot of the board
uniform vec4 stir[4];                   // a pair that moves pushes rings through the water: x, y, how much
uniform float secs = 0.0;
uniform float amp = 1.0;

void fragment() {
	float t = secs;
	float X = UV.x * size.x;
	float Y = foot + (1.0 - UV.y) * size.y;
	float d = level + amp * (sin(X * 2.1 + t * 2.2) * 0.034 + sin(X * 4.7 - t * 3.1) * 0.015) - Y;
	if (d < -0.004) { discard; }
	vec2 n = vec2(cos(X * 2.1 + t * 2.2) * 0.22 * exp(-1.6 * max(d, 0.0)), 0.0) * amp;
	for (int i = 0; i < 4; i++) {
		if (stir[i].z > 0.004) {
			vec2 v = vec2(X, Y) - stir[i].xy;
			float q = max(length(v), 0.05);
			n += v / q * sin(q * 8.0 - t * 7.5) * exp(-1.15 * q) * ss(0.10, 0.75, q) * stir[i].z * 0.5 * amp;
		}
	}
	float deep = clamp(d / 3.1, 0.0, 1.0);
	float fx = X - t * 0.10;
	float r1 = wn(vec2(fx * 1.5 + t * 0.35, Y * 2.0 - t * 0.5)) - 0.5;
	float r2 = wn(vec2(fx * 1.5 + 7.3 - t * 0.35, Y * 2.0 + t * 0.5 + 3.0)) - 0.5;
	vec2 u = vec2(n.x + r1 * 0.9, -(n.y * 0.56 + r2 * 0.5)) * 0.020;
	vec3 c = to_show(vec3(texture(screen_tex, SCREEN_UV + u * 1.10).r, texture(screen_tex, SCREEN_UV + u).g, texture(screen_tex, SCREEN_UV + u * 0.90).b));
	c = mix(c, c * vec3(0.60, 1.0, 1.02), deep * 0.40 + 0.40);
	c = mix(c, W_MID, deep * 0.09);
	// the net of light: two nets that cross
	float q1 = wn(vec2(fx, Y + t * 0.4)) - 0.5;
	float q2 = wn(vec2(fx + 4.0, Y + 9.0 - t * 0.4)) - 0.5;
	vec2 k = vec2(fx + q1 * 1.1 + n.x * 0.4, (Y + q2 * 1.1 + n.y * 0.4) * 1.35);
	float a = ss(0.24, 0.0, net(k * 1.5, t * 1.1));
	float b = ss(0.28, 0.0, net((k + vec2(3.7, 1.9)) * 1.25, 5.0 - t * 0.9));
	float fade = ss(0.38, 0.66, wn(vec2(fx * 0.8 + t * 0.25, Y * 0.8 + 20.0)));
	c += vec3(0.561, 0.902, 0.839) * clamp(a * b * 1.5 + a * a * a * 0.42, 0.0, 1.0) * (fade * 0.75 + 0.25) * 0.34;
	float ray = ss(0.50, 0.74, wn(vec2(((X - t * 0.15) * 2.2 + Y * 0.9), t * 0.5))) * ss(2.6, 0.1, d);
	c = mix(c, vec3(0.918, 1.0, 0.949), ray * 0.30);
	// the line
	float br = wn(vec2(X * 1.9 - t * 0.5, t * 0.5));
	float th = 0.030 + max(br - 0.45, 0.0) * 0.14;
	c = mix(c, W_AQUA, ss(0.30, 0.03, d) * 0.42);
	float q = wn(vec2(X * 1.6 - t * 0.25, Y * 1.6 + t * 0.6)) - 0.5;
	float hole = net(vec2(X - t * 0.25 + q * 0.8, Y * 1.6 + q * 0.8) * 2.6, t * 0.9);
	float thick = ss(0.17, 0.0, d);
	float lace = ss(thick * 0.30 + 0.015, thick * 0.30 - 0.015, hole) * ss(0.0, 0.012, d) * ss(0.17, 0.136, d);
	c = mix(c, W_FOAM, lace * ss(0.40, 0.52, br) * 0.75);
	c = mix(c, W_FOAM, ss(th + 0.012, th, d));
	c = mix(c, W_INK, ss(0.012, 0.002, d) * 0.85);
	ALBEDO = to_light(c);
	// below it ends in a soft uneven edge over the ground
	ALPHA = ss(-0.004, 0.006, d) * ss(0.02, 0.16, Y - foot + (wn(vec2(X * 1.7 - t * 0.3, t * 0.25)) - 0.5) * 0.16);
}
