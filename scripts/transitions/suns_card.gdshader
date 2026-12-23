shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/transitions/suns_common.gdshaderinc"
#include "res://scripts/transitions/card_common.gdshaderinc"
// One of the suns comes forward and opens: the photograph is inside its disc and its rays light up one by one as the game
// loads. A second one stretches into a cartouche, the rope ring that holds a royal name; the words are inside.
uniform float win = 0.0;         // radius of the window
uniform float shown = 0.0;       // photograph: 0 dots .. 1 whole
uniform float gone = 0.0;        // photograph giving way to the next panel, 0..1
uniform vec2 loop_half = vec2(0.0);      // half size of the cartouche
uniform float loop_dy = 8.0;             // how far its middle is below the middle of the words
uniform float loop_r = 0.0;              // its corner radius
uniform float written = 0.0;     // words, 0..1 from the middle outwards
uniform vec3 deep : source_color = vec3(0.055, 0.105, 0.180);
const float RAYS = 36.0;

float hatch_at(vec2 px, float pitch, float width) {
	return 1.0 - smoothstep(width - 0.11, width + 0.11, abs(fract((px.x + px.y) / pitch) - 0.5));
}

void fragment() {
	vec2 px = UV * size;
	vec4 o = vec4(0.0);
	vec2 q45 = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 7.0;
	float dt = length(fract(q45) - 0.5);
	vec2 q = px - photo_box.xy;
	float r = length(q);
	float s = win / 240.0;                // everything on the rim keeps its proportion while the sun grows
	float sc = min(s, 1.6);
	float ring_o = win + 30.0 * sc;
	if (win > 0.5 && r < ring_o + 150.0 * sc) {
		// night between it and the other suns, in dots
		float far = (r - ring_o) / (128.0 * sc);
		float veil = (1.0 - smoothstep(0.25, 1.0, far)) * 0.96;
		o = vec4(deep * 0.8, (veil > 0.93 ? 1.0 : 1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(max(veil, 0.0)))) * step(0.01, veil));
		// rays: long wavy ones between short straight ones; the lit ones are red and gold
		float turn = fract(atan(q.x, -q.y) / 6.2831853 + 1.0);
		float t = turn * RAYS;
		float i = floor(t);
		float longer = step(mod(i, 2.0), 0.5);
		float len = mix(40.0, 76.0, longer) * sc;
		float h = (r - ring_o + 2.0) / len;
		float bend = longer * sin(h * 6.2831853 + clock * 1.1) * 0.085 * h;
		float f = fract(t) - 0.5 + bend;
		float half_w = mix(0.38, 0.47, longer) * (1.0 - h);
		float arc = r * 6.2831853 / RAYS;
		float d = (half_w - abs(f)) * arc;
		if (h > -0.1 && h < 1.0 && d > -1.0) {
			float lit = clamp(load_card * (RAYS + 1.0) - i, 0.0, 1.0);
			vec3 day = mix(ink_2, ink_1, longer);
			vec3 c = mix(mix(deep, ink_4, 0.62), day, lit);
			// each ray is engraved on its shaded side
			float eng = abs(fract((r + abs(f) * arc * 0.8) / 4.6) - 0.5);
			float ew = 0.30 * step(0.0, f) * smoothstep(1.0, 0.1, h);
			c = mix(c, mix(ink_line, deep, 1.0 - lit), (1.0 - smoothstep(ew - 0.1, ew + 0.1, eng)) * step(0.02, ew) * 0.8);
			c = mix(c, ink_line, 1.0 - smoothstep(1.0, 2.4, d));
			float a = smoothstep(-0.6, 0.6, d) * smoothstep(1.0, 0.97, h);
			o = vec4(mix(o.rgb * o.a, c, a) / max(mix(o.a, 1.0, a), 1e-3), mix(o.a, 1.0, a));
		}
		// ring of the sign: red with engraved light, gold lip
		float ring = smoothstep(ring_o + 0.7, ring_o - 0.7, r);
		if (ring > 0.0) {
			float k = (r - win) / (30.0 * sc);
			float side = dot(q / max(r, 1.0), vec2(0.52, 0.85));
			vec3 c = mix(ink_paper, ink_1, step(0.30, k));
			float tick = abs(fract(turn * 220.0) - 0.5);
			float tw = 0.32 * smoothstep(-0.2, 0.9, side) * step(0.34, k);
			c = mix(c, ink_line, (1.0 - smoothstep(tw - 0.12, tw + 0.12, tick)) * step(0.02, tw) * 0.8);
			float glow = smoothstep(0.1, -0.9, side) * step(0.34, k) * 0.8;
			c = mix(c, ink_2, (1.0 - smoothstep(-0.09, 0.09, length(fract(q45 * 1.5) - 0.5) - 0.72 * sqrt(glow))) * step(0.01, glow));
			float w = 1.0 / (30.0 * sc);
			float pen = min(min(abs(k), abs(k - 0.30)), abs(k - 1.0));
			c = mix(c, ink_line, 1.0 - smoothstep(w * 0.9, w * 2.2, pen));
			o.rgb = mix(o.rgb, c, ring);
			o.a = max(o.a, ring);
		}
		// window: the photograph comes out of the dots; a cut-out piece shines on the night
		float inside = smoothstep(win + 0.7, win - 0.7, r);
		if (inside > 0.0) {
			vec3 c = deep;
			float glow = (1.0 - smoothstep(0.0, 1.0, r / win)) * 0.62;
			c = mix(c, mix(ink_4, ink_3, 0.25), (1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(glow))) * step(0.01, glow) * 0.8);
			float beam = abs(fract(turn * 72.0 + 0.5) - 0.5);
			c = mix(c, ink_2, (1.0 - smoothstep(0.05, 0.16, beam)) * smoothstep(0.55, 1.0, r / win) * 0.55 * cut_out);
			vec4 ph = photo_px(px, 0.0);
			float tone = shown >= 1.0 ? 1.0 : 1.0 - smoothstep(-0.08, 0.08, dt - 0.80 * sqrt(clamp(shown * 1.25 - r / win * 0.25, 0.0, 1.0)));
			c = mix(c, ph.rgb, ph.a * tone * (1.0 - cut_out));      // a cut-out piece is laid at the end, whole, over the rim too
			// shadow of the rim on the photograph, hatched
			float rim = smoothstep(win - 26.0, win, length(q - vec2(-9.0, -12.0)));
			c = mix(c, ink_line, hatch_at(px, 5.0, 0.42 * rim) * step(0.03, rim) * 0.75 * (1.0 - cut_out));
			float open = gone <= 0.0 ? 0.0 : (gone >= 1.0 ? 1.0 : 1.0 - smoothstep(-0.08, 0.08, dt - 0.80 * sqrt(clamp(gone * 1.6 - r / win * 0.6, 0.0, 1.0))));
			o = vec4(mix(o.rgb, c, inside), mix(o.a, 1.0 - open, inside));
		}
		// a cut-out piece steps over the rim
		if (cut_out > 0.5 && shown > 0.0) {
			vec4 ph = photo_px(px, 0.0);
			float k = clamp(shown * 1.45 - r / win * 0.35, 0.0, 1.0) * (1.0 - clamp(gone * 1.6 - r / win * 0.6, 0.0, 1.0));
			float a = ph.a * (k >= 1.0 ? 1.0 : (1.0 - smoothstep(-0.08, 0.08, dt - 0.80 * sqrt(k))) * step(0.004, k));
			o = vec4(mix(o.rgb, ph.rgb, a), max(o.a, a));
		}
	}
	if (loop_half.y > 0.5) {
		vec2 at = px - words_box.xy - vec2(0.0, loop_dy);
		float sd = sd_box(at, loop_half, loop_r);
		// the bar that closes the rope, under it; it fills with the loading
		float bw = min(loop_half.x, loop_half.y * 1.35) * smoothstep(loop_half.y * 1.05, loop_half.y * 1.6, loop_half.x);
		vec2 bar_at = at - vec2(0.0, loop_half.y + 25.0);
		float bar = bw > 1.0 ? sd_box(bar_at, vec2(bw, 7.0), 7.0) : 1e4;
		float dark = min(sd, bar) - 14.0;
		float veil = (1.0 - smoothstep(0.0, 44.0, dark)) * 0.96;
		float va = (veil > 0.93 ? 1.0 : 1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(max(veil, 0.0)))) * step(0.01, veil);
		o = vec4(mix(o.rgb, deep * 0.8, va), max(o.a, va));
		// rope: twisted strands
		if (sd < 15.0) {
			vec3 c = deep;
			float inner = -sd;
			float glow = smoothstep(70.0, 0.0, inner) * 0.34;
			c = mix(c, mix(deep, ink_4, 0.75), (1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(glow))) * step(0.01, glow));
			vec4 w = words_px(px);
			float k = clamp(written * 1.5 - abs(at.x) / (size.x * 0.5) * 0.5, 0.0, 1.0);
			w *= k >= 1.0 ? 1.0 : 1.0 - smoothstep(-0.10, 0.10, dt - 0.80 * sqrt(k));
			c = c * (1.0 - w.a) + w.rgb;
			float rope = smoothstep(-1.2, 0.2, sd);
			// length along the rope, from the middle of the top and of the bottom; the pitch is fitted so that the strands always meet
			vec2 st = max(loop_half - loop_r, 0.0), ab = abs(at);
			float arc = loop_r * 1.5707963;
			float run = ab.x < st.x && ab.y >= st.y ? ab.x : (ab.y < st.y ? st.x + arc + st.y - ab.y : st.x + loop_r * atan(ab.x - st.x, ab.y - st.y));
			float all_run = st.x + arc + st.y;
			float pitch = 2.0 * all_run / max(floor(2.0 * all_run / 13.0 + 0.5), 1.0);
			float strand = fract((run * sign(at.x * at.y) + sd * 0.9) / pitch);
			vec3 rc = mix(ink_2, ink_paper, (1.0 - smoothstep(0.10, 0.40, abs(strand - 0.42))) * 0.75);
			rc = mix(rc, ink_line, 1.0 - smoothstep(0.06, 0.16, min(strand, 1.0 - strand)));
			rc = mix(rc, ink_line, (1.0 - smoothstep(0.8, 2.2, min(abs(sd), abs(sd - 13.5)))));
			c = mix(c, rc, rope);
			float a = smoothstep(14.6, 13.4, sd);
			o = vec4(mix(o.rgb, c, a), max(o.a, a));
		}
		if (bar < 1.0) {
			float fill = step((bar_at.x + bw) / (2.0 * bw), load_card);
			vec3 c = mix(mix(deep, ink_4, 0.75), ink_1, fill);
			float st = abs(fract((bar_at.x + bar_at.y) / 9.0) - 0.5);
			c = mix(c, mix(ink_2, ink_paper, 0.4), (1.0 - smoothstep(0.10, 0.22, st)) * fill * 0.55);
			c = mix(c, ink_line, 1.0 - smoothstep(0.8, 2.2, abs(bar)));
			float a = smoothstep(0.7, -0.7, bar);
			o = vec4(mix(o.rgb, c, a), max(o.a, a));
		}
	}
	COLOR = vec4(o.rgb, o.a * gust_keep(px));
}
