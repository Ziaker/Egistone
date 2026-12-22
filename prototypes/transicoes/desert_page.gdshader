shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/desert_common.gdshaderinc"
// The nearest dune: smooth, in full light, so that words can be written on it. The wind uncovers them from left to right.
uniform float page = 0.0;           // 0 below the screen, 1 in place

void fragment() {
	vec2 px = UV * size;
	float sink = (1.0 - page) * (size.y - page_y + 90.0);
	vec2 at = px - vec2(0.0, sink);
	float crest = page_crest(at.x);
	float d = at.y - crest;
	vec3 col = mix(sand_hot, ink_paper, 0.45);
	// light of the crest, then ripples of the wind drawn with the pen; none behind the words
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * at / 8.0;
	float dt = length(fract(q) - 0.5);
	float words_k = 1.0 - smoothstep(-10.0, 34.0, sd_box(at - words_box.xy - vec2(0.0, 12.0), words_box.zw + vec2(4.0, 20.0), 30.0) + (vnoise(at * 0.02) - 0.5) * 24.0);
	float far = smoothstep(200.0, 420.0, d) * 0.55 + smoothstep(300.0, 370.0, abs(at.x - size.x * 0.5)) * 0.35 + (vnoise(at * 0.008 + 2.0) - 0.5) * 0.25;
	col = mix(col, sand_lit, (1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(clamp(far - words_k * 1.2, 0.0, 1.0)))));
	float row = d / 13.0 + (vnoise(at * vec2(0.010, 0.03) + 3.0) - 0.5) * 2.6;
	float lw = 0.10 * smoothstep(0.42, 0.75, vnoise(vec2(at.x * 0.012, floor(row) * 5.7))) * step(1.0, row) * (1.0 - words_k);
	float ln = 1.0 - smoothstep(lw, lw + 0.09, abs(fract(row) - 0.5));
	col = mix(col, mix(sand_mid, ink_line, 0.4), ln * step(0.012, lw) * 0.8);
	// the lee of the crest is hatched, like every dune behind it
	float hx = at.x / 6.0 + d * 0.10 + (vnoise(at * 0.03) - 0.5) * 1.6;
	float len = 12.0 + 26.0 * vnoise(vec2(floor(hx) * 0.71, 5.0));
	float hw = 0.34 * (1.0 - smoothstep(0.0, len, d));
	col = mix(col, ink_line, (1.0 - smoothstep(hw - 0.10, hw + 0.10, abs(fract(hx) - 0.5))) * step(0.02, hw) * 0.85);
	col = mix(col, ink_line, 1.0 - smoothstep(1.2, 2.6, abs(d)));
	// words
	float line = (at.y - words_box.y + words_box.w) / (words_box.w * 2.0);
	float k = clamp((card_t - 0.62 - at.x / size.x * 0.40 - line * 0.30) / 0.30, 0.0, 1.0);
	k *= 1.0 - clamp(to / 0.16, 0.0, 1.0);      // they go out where they are; the dune sinks empty
	float bare = 1.0 - smoothstep(-0.10, 0.10, dt - 0.80 * sqrt(k));
	vec4 w = words_px(at) * (k >= 1.0 ? 1.0 : bare);
	col = col * (1.0 - w.a) + w.rgb;
	float on;
	float ds = wait_dots(at, words_box.xy + vec2(0.0, words_box.w + 20.0), load_card, on);
	col = mix(col, mix(sand_mid, ink_1, on), ds * smoothstep(1.2, 1.5, card_t) * (1.0 - clamp(to / 0.10, 0.0, 1.0)));
	COLOR = vec4(col, smoothstep(-1.0, 1.0, d) * gust_keep(px));
}
