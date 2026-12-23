shader_type canvas_item;
// Deckled crayon paper of HUD B at any size: grain, torn edge, soft drop shadow, sienna ghost contour and, on demand, hatching
// or swallow-tail ends. The quad is the paper plus `pad` on every side.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D grain_tex : filter_linear, repeat_enable;
uniform sampler2D hatch_tex : filter_linear, repeat_enable;
uniform vec2 size = vec2(300.0, 200.0);
uniform float pad = 28.0;
uniform vec4 col : source_color = vec4(0.957, 0.863, 0.753, 1.0);
uniform vec4 ghost_col : source_color = vec4(0.753, 0.341, 0.227, 1.0);
uniform float seed = 0.0;
uniform float ghost = 0.7;
uniform float hatch = 0.0;
uniform float notch = 0.0;     // px: how deep the ribbon ends are cut
uniform float cast = 0.42;
uniform float lift = 0.0;      // 0..1: held above the sheet, its shadow falls further and softer
uniform float boil = 0.0;
uniform float open = 1.0;      // 0..1: unrolled from the left

float shape(vec2 p) {
	vec2 h = size * 0.5 - pad;
	float x = notch > 0.0 ? h.x - notch * (1.0 - abs(p.y) / h.y) : h.x;
	vec2 d = abs(p) - vec2(x, h.y);
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

void fragment() {
	vec2 px = UV * size;
	vec2 p = px - size * 0.5;
	vec2 at = px + seed * 37.0;
	vec2 w = (texture(noise_tex, at / 230.0).rg - 0.5) * 7.0 + (texture(noise_tex, at / 60.0 + 0.4).gb - 0.5) * 2.2;
	float d = shape(p + w);
	float a = smoothstep(0.7, -0.7, d);
	vec3 c = col.rgb * mix(vec3(1.0), texture(grain_tex, at / vec2(320.0, 128.0)).rgb, 0.55);
	c *= 1.0 - 0.10 * smoothstep(-7.0, 0.0, d);
	vec4 ha = texture(hatch_tex, at / 64.0);
	float diag = clamp((UV.x + UV.y) * 0.5 / 0.45 - 1.10, 0.0, 1.0);
	c = mix(c, ha.rgb, ha.a * hatch * diag);
	float sd = shape(p - vec2(7.0, 9.0) - vec2(6.0, 8.0) * lift + w);
	float soft = 7.0 + 2.0 * lift;
	float sh = smoothstep(soft, -soft, sd) * cast;
	vec2 at2 = at + boil * 61.0;
	vec2 w2 = (texture(noise_tex, at2 / 120.0 + 0.2).rg - 0.5) * 15.0;
	float gd = abs(shape(p + w2) - 6.5);
	float gate = smoothstep(0.42, 0.50, texture(noise_tex, at2 / 300.0 + 0.6).b);
	float g = smoothstep(1.6, 0.4, gd) * gate * ghost * (1.0 - a);
	vec4 o = vec4(0.27, 0.09, 0.16, sh);
	o = vec4(mix(o.rgb, ghost_col.rgb, g / max(g + o.a * (1.0 - g), 0.001)), g + o.a * (1.0 - g));
	o = vec4(mix(o.rgb, c, a / max(a + o.a * (1.0 - a), 0.001)), a + o.a * (1.0 - a));
	o.a *= smoothstep(-1.0, 1.0, open * (size.x + 40.0) - px.x - w.x * 2.0);
	COLOR = vec4(o.rgb, o.a * COLOR.a);
}
