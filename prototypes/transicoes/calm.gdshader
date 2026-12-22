shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/trans_common.gdshaderinc"
#include "res://prototypes/transicoes/card_common.gdshaderinc"
// Reduced motion: nothing travels and nothing pulses. Old panel, photograph with its words, next panel: three fades.
uniform float long_trip = 1.0;
uniform float rooted = 0.0;       // 1: a monument cut at the ground, its foot ends in dots

void fragment() {
	vec2 px = UV * size;
	vec3 col = textureLod(tex_a, UV, 0.0).rgb;
	if (long_trip > 0.5) {
		vec3 ground = ink_night * 0.8;
		vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 9.0;
		float tone = smoothstep(0.35, 0.75, length(px / size - vec2(0.5, 0.45))) * 0.5;
		ground = mix(ground, mix(ground, ink_4, 0.55), (1.0 - smoothstep(-0.09, 0.09, length(fract(q) - 0.5) - 0.74 * sqrt(tone))) * step(0.01, tone));
		col = mix(col, ground, clamp(ti / 0.20, 0.0, 1.0));
		float k = clamp(card_t / 0.30, 0.0, 1.0);
		vec4 ph = photo_px(px, 0.0);
		float foot = clamp((photo_box.y + photo_box.w - px.y) / (photo_box.w * 0.42), 0.0, 1.0);
		float sand = 1.0 - smoothstep(-0.09, 0.09, length(fract(q) - 0.5) - 0.80 * sqrt(foot));
		col = mix(col, ph.rgb, ph.a * k * (foot >= 1.0 ? 1.0 : mix(1.0, sand, rooted)));
		vec4 w = words_px(px) * k;
		col = col * (1.0 - w.a) + w.rgb;
		float on;
		float dt = wait_dots(px, words_box.xy + vec2(0.0, words_box.w + 26.0), load_card, on);
		col = mix(col, mix(mix(ground, ink_2, 0.38), ink_1, on), dt * k);
	}
	COLOR = vec4(col, 1.0 - clamp(to / 0.28, 0.0, 1.0));
}
