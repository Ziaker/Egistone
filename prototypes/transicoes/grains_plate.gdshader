shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/grains_common.gdshaderinc"
uniform float load_k = 0.0;
uniform vec3 lobe_dot : source_color = vec3(0.12, 0.42, 0.44);     // inks of the two halves of the wave
uniform vec3 lobe_line : source_color = vec3(0.42, 0.32, 0.66);
uniform vec3 ground : source_color = vec3(0.050, 0.095, 0.150);

float dots(vec2 px, float pitch, float tone) {
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / pitch;
	float d = length(fract(q) - 0.5);
	float r = 0.70 * sqrt(clamp(tone, 0.0, 1.0));
	float aa = 0.75 / pitch;
	return (1.0 - smoothstep(r - aa, r + aa, d)) * step(0.004, tone);
}

vec3 plate(vec2 px) {
	vec2 g, g2;
	vec2 p = px - centre;
	float m = smoothstep(0.0, 1.0, morph);
	float fa = standing(p, fold_a, wave_a, turn_a, g);
	float fb = standing(p, fold_b, wave_b, turn_b, g2);
	float f = mix(fa / float(fold_a), fb / float(fold_b), m);
	float amp = clamp(abs(f) * 1.7, 0.0, 1.0);
	vec3 col = ground;
	float far = length(p) / length(size * 0.5);
	if (f > 0.0) {
		// half of the wave: halftone that swells towards the belly
		col = mix(ground, lobe_dot * mix(1.12, 0.72, far), dots(px, 9.0, amp * 0.86));
	} else {
		// the other half: hatching along the contours, like raked sand round a stone; heavier towards the belly
		float w = (vnoise(px * 0.045) - 0.5) * 0.34;
		float s = pow(amp, 0.72) * 7.0 + w - max(card_t, 0.0) * 0.55;      // while there is something to read, only the lines flow
		float fw = max(fwidth(s), 1e-4);
		float line = abs(fract(s) - 0.5);
		vec2 slope = mix(g / float(fold_a) / wave_a, g2 / float(fold_b) / wave_b, m);
		float heart = 1.0 - smoothstep(0.04, 0.15, length(slope));
		float th = mix(mix(0.10, 0.36, amp) * mix(0.75, 1.1, vnoise(px * 0.11 + 7.0)), 0.56, max(heart, smoothstep(0.90, 0.99, amp)));
		float ln = 1.0 - smoothstep(th - fw * 0.8, th + fw * 0.8, line);
		col = mix(ground, lobe_line * mix(1.08, 0.70, far), ln * smoothstep(0.03, 0.14, amp));
	}
	// the sun in the middle fills with the loading
	float sr = 0.62 * 3.14159 / max(mix(wave_a, wave_b, m), 1e-3);
	float sd = length(p) / sr;
	float body = 1.0 - smoothstep(0.96, 1.0, sd);
	float fill = clamp(load_k * 1.35 - sd * 0.35, 0.0, 1.0) * (1.0 - smoothstep(0.0, 0.4, card_t));      // under a photograph the row of dots tells it
	col = mix(col, mix(ground, ink_1, dots(px, 7.0, fill * 1.25)), body);
	return col;
}

// 1 where the sand of the photograph already lies (round, never square); its border ends in dots
float photo_lies(vec2 px, ivec2 ic) {
	float a = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 n = ic + ivec2(x, y);
			vec2 c = (vec2(n) + 0.5) * cell;
			float r = h21(n);
			if (card_t - card_delay(c, r) >= CARD_FLY && to - t_out(c, r) < 0.0 && blown(c, r) < 0.5) {
				a = max(a, 1.0 - smoothstep(cell * 0.87 - 0.7, cell * 0.87 + 0.3, length(px - c)));
			}
		}
	}
	float in_k = clamp(-sd_box(px - photo_box.xy, photo_box.zw, 18.0) / 26.0, 0.0, 1.0);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 8.0;
	return a * smoothstep(-0.08, 0.08, 0.80 * sqrt(in_k) - length(fract(q) - 0.5));
}

// photograph and words on the plate
vec3 lay_card(vec3 bed, vec2 px, ivec2 ic) {
	float leaving = smoothstep(-0.05, 0.10, to - t_out(px, vnoise(px * 0.035)));
	if (sd_box(px - photo_box.xy, photo_box.zw, 18.0) < 3.0) {
		vec4 ph = photo_px(px, 0.0);
		// the plate goes dark under it dot by dot, from the foot upwards
		float rim = clamp(-sd_box(px - photo_box.xy, photo_box.zw, 18.0) / 90.0, 0.0, 1.0);
		float shade = smoothstep(0.0, 0.45, card_t - (photo_box.y + photo_box.w - px.y) / 1700.0) * rim * (1.0 - leaving);
		bed = mix(bed, ground, dots(px, 9.0, shade * 1.1));
		// between the last grains there is the picture in shadow, not holes
		float soon = smoothstep(0.26, 0.62, card_t - card_delay(px, 0.6)) * (1.0 - smoothstep(0.0, 0.22, to - t_out(px, 0.3))) * (1.0 - blown(px, 0.7));
		bed = mix(bed, ph.rgb * vec3(0.56, 0.50, 0.54), ph.a * soon * smoothstep(0.0, 0.3, rim));
		bed = mix(bed, ph.rgb, ph.a * photo_lies(px, ic));
	}
	float sd = room_sd(px);
	if (sd < 3.0) {
		// bare plate, with the trail of the fingers along the rim
		float rim = smoothstep(-34.0, 0.0, sd);
		float rake = abs(fract(sd / 7.0 + (vnoise(px * 0.03) - 0.5) * 1.2) - 0.5);
		float trail = (1.0 - smoothstep(0.02 + 0.20 * rim, 0.12 + 0.20 * rim, rake)) * rim * smoothstep(0.30, 0.55, vnoise(px * 0.016 + 21.0));
		vec3 bare = mix(ground * 0.86, lobe_line, trail * 0.55);
		bed = mix(bed, bare, (1.0 - smoothstep(-2.0, 2.0, sd)) * smoothstep(0.0, 0.16, hand_k(px.x, 0.14)) * (1.0 - leaving));
		float line = (px.y - words_box.y + words_box.w) / (words_box.w * 2.0);
		vec4 w = words_px(px) * smoothstep(0.0, 0.22, hand_k(px.x, 0.34 + line * 0.34)) * (1.0 - leaving);
		bed = bed * (1.0 - w.a) + w.rgb;
		float on;
		float dt = wait_dots(px, words_box.xy + vec2(0.0, words_box.w + 26.0), load_card, on);
		bed = mix(bed, mix(mix(ground, ink_2, 0.38), ink_1, on), dt * smoothstep(0.0, 0.2, hand_k(px.x, 0.75)) * (1.0 - leaving));
	}
	return bed;
}

// 1 where any landed grain of the neighbourhood already covers this pixel (round, never square)
float landed(vec2 px, ivec2 ic) {
	float a = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 n = ic + ivec2(x, y);
			vec2 c = (vec2(n) + 0.5) * cell;
			if (to - t_out(c, h21(n)) > LAND) {
				a = max(a, 1.0 - smoothstep(cell * 0.87 - 0.7, cell * 0.87 + 0.3, length(px - c)));
			}
		}
	}
	return a;
}

void fragment() {
	vec2 px = UV * size;
	ivec2 ic = ivec2(floor(px / cell));
	vec2 c = (vec2(ic) + 0.5) * cell;
	float u = ti - t_in(c, h21(ic));
	// the wave bends the painting just ahead of the front and leaves raked rings of ink on it
	float od = length(px - origin);
	float du = ti - od / speed;
	float near = smoothstep(0.0, 60.0, od);
	float lead = 0.02 + 0.11 * smoothstep(0.0, 0.16, ti);      // it grows out of the finger
	float ahead = smoothstep(-lead, 0.0, du) * step(du, 0.12) * smoothstep(0.0, 0.03, ti);
	vec2 bend = normalize(px - origin + 1e-4) * sin(du * 95.0) * 7.0 * ahead * near;
	vec3 a = textureLod(tex_a, (px + bend) / size, 0.0).rgb;
	float rk = od / 9.0 + (vnoise(px * 0.05) - 0.5) * 0.8;
	float rl = abs(fract(rk) - 0.5);
	float ring = 1.0 - smoothstep(0.05 + 0.24 * ahead, 0.13 + 0.26 * ahead, rl);
	a = mix(a, a * mix(vec3(1.0), ink_line, 0.82), ring * smoothstep(0.02, 0.5, ahead));
	vec3 col;
	float wave_t = to - length(px - origin_out) / (speed * mix(1.12, 0.92, figure));
	float open = 0.0;
	if (wave_t > LAND + 0.13 + cell / speed * 2.0) {
		open = 1.0;
	} else {
		vec3 bed = plate(px);
		if (figure < 0.5) {
			// panel to panel: the sand jumps over the shadow of the panel that is coming, raked along the wave
			vec3 sh = mix(textureLod(tex_a, UV, 4.5 + px_lod()).rgb, textureLod(tex_b, UV, 4.5 + px_lod()).rgb, smoothstep(0.0, 0.2, wave_t)) * vec3(0.52, 0.38, 0.52);
			float rl2 = abs(fract(length(px - origin) / 8.0 + (vnoise(px * 0.05) - 0.5) * 0.8) - 0.5);
			bed = mix(sh, ink_line, (1.0 - smoothstep(0.12, 0.24, rl2)) * 0.55);
		}
		if (card_t > 0.0 && figure > 0.5) {
			bed = lay_card(bed, px, ic);
		}
		// the last gaps between the grains that land show the new panel in soft shadow, never the dark plate
		float dry = smoothstep(LAND - 0.12, LAND + 0.09, wave_t);
		bed = mix(bed, textureLod(tex_b, UV, 0.0).rgb * mix(vec3(0.62, 0.50, 0.58), vec3(0.95), dry), dry);
		col = u < 0.0 ? a : bed;
		if (wave_t > LAND - 0.02) {
			open = landed(px, ic);
		}
	}
	COLOR = vec4(col, (1.0 - open) * gust_keep(px));
}
