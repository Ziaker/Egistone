// What a block became when the water reached it: a block of clear water with its paint floating inside (Troca da Maré, scripts/fx/sobek_trade_fx.gd).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_water.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D fx_tex : hint_default_black, filter_linear_mipmap;
instance uniform float k_front : instance_index(0) = -9.0;
instance uniform float k_way : instance_index(1) = 1.0;
instance uniform float k_paint : instance_index(2) = 1.0;
instance uniform float k_loose : instance_index(3) = 0.0;      // 0 still a block, 1 round and swinging
instance uniform float k_seed : instance_index(4) = 0.0;
varying vec3 opos;

void vertex() {
	opos = VERTEX;
	float low = clamp(0.5 - VERTEX.y, 0.0, 1.0);
	float fr = TIME * 60.0;
	float r3 = pow(pow(abs(VERTEX.x), 3.0) + pow(abs(VERTEX.y), 3.0) + 1e-6, 1.0 / 3.0);
	float r2 = length(VERTEX.xy) + 1e-4;
	VERTEX.xy *= mix(1.0, r3 / r2, k_loose * 0.75);
	VERTEX.x += k_loose * (0.05 * sin(opos.y * 9.0 + fr * 0.45 + k_seed) * sign(opos.x) * step(0.3, abs(opos.x)) + 0.10 * pow(1.0 - low, 1.5) * sin(fr * 0.35 + k_seed));
	VERTEX.y += k_loose * (0.045 * sin(opos.x * 5.0 + 1.0 + fr * 0.40) * sign(opos.y) * step(0.3, abs(opos.y)) - 0.03 * (1.0 - low));
}

void fragment() {
	float t = TIME;
	float d = (k_front - opos.y) * k_way + (wn(vec2(opos.x * 3.0, k_seed + t * 2.0)) - 0.5) * 0.30 + sin(opos.x * 9.0 + t * 14.0) * 0.022;
	float a = smoothstep(-0.006, 0.010, d);
	if (a < 0.01) { discard; }
	vec2 q = vec2(wn(opos.xy * 2.2 + t * 0.8 + k_seed), wn(opos.xy * 2.2 + 7.0 - t * 0.8 + k_seed)) - 0.5;
	vec2 ex = max(abs(opos.xy) - 0.30, 0.0) * 4.0;
	vec2 n = ex * ex * sign(opos.xy) * 0.8 + q * 0.7;
	vec3 c = through(SCREEN_UV, n, 0.6, 0.035);
	c = mix(c, vec3(0.380, 0.740, 0.690), 0.44 + q.x * 0.5);
	float lost = 1.0 - k_paint;
	vec2 uv = UV + q * (0.03 + lost * 0.18);
	vec3 pc = to_show(texture(albedo_tex, uv).rgb);
	vec4 f = texture(fx_tex, uv);
	float wis = wn(vec2(opos.x * 2.0 + q.x * 2.0, opos.y * 5.0 - t * 1.5));
	c = mix(c, pc * vec3(0.80, 1.0, 0.95), f.g * (1.0 - f.r) * (ss(0.34, 0.62, wis) * 0.45 + 0.22) * clamp(k_paint * 1.9 - 0.75, 0.0, 1.0));
	c = mix(c, pc * vec3(0.86, 1.0, 1.0), f.r * (0.94 - ss(0.45, 0.75, wis) * lost * 0.8) * clamp(k_paint * 1.8, 0.0, 1.0));
	float r = pow(pow(abs(opos.x), 6.0) + pow(abs(opos.y), 6.0), 0.1667);
	c = mix(c, vec3(0.839, 0.984, 0.941), ss(0.018, 0.006, abs(r - 0.425 + q.x * 0.03)) * ss(-0.05, 0.45, opos.y - opos.x * 0.8) * 0.75);
	c = mix(c, W_DARK, ss(-0.05, 0.06, r - 0.43) * ss(-0.1, 0.5, opos.x * 0.8 - opos.y) * 0.6);
	c = mix(c, vec3(0.957, 1.0, 0.984), ss(0.020, 0.008, abs(opos.x + 0.30 + q.x * 0.06)) * ss(0.24, 0.16, abs(opos.y - 0.02)) * 0.75);
	float fo = ss(0.075, 0.03, d) * ss(0.18, 0.34, wn(opos.xy * vec2(7.0, 3.0) + t) - d * 3.0);
	c = mix(c, vec3(0.059, 0.290, 0.333), ss(0.13, 0.07, d) * (1.0 - fo) * 0.5);
	c = mix(c, W_FOAM, fo);
	ALBEDO = to_light(c);
	ALPHA = a;
}
