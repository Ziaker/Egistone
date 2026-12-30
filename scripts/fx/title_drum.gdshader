shader_type canvas_item;
// Set's title, on the menu ribbons: cloth, icon and words move as one piece.
//   the drum   every strike shakes them; the jolt enters by the end next to the drum and runs to the other, one ribbon after another
//   the storm  (creator, 2026-12-29) they wave in the wind, the dust passes in front, sand heaps up on the top edge and runs off
// The wave bends letters through their own corners; the cloth is one big quad, so what is missing there is bent per pixel.
#include "title_storm.gdshaderinc"
uniform vec2 beat_age = vec2(100.0);
uniform vec2 beat_amp = vec2(0.0);
uniform float wait = 0.0;                        // seconds the jolt takes to reach this ribbon
uniform float left = 0.0;                        // screen px of the two ends of the ribbon
uniform float right = 438.0;
uniform float high = 87.0;                       // its height
uniform float seed = 0.0;
uniform bool wind_on = true;
uniform bool storm_on = true;                    // the dust in front
uniform vec4 stage = vec4(0.0, 0.0, 720.0, 1280.0);      // the painting on the screen
uniform vec2 art_size = vec2(941.0, 1672.0);
const vec2 SLAB = vec2(408.0, 246.0);            // the cloth texture and its 9-slice (stone_ui.gd style())
const vec4 CUT = vec4(22.0, 22.0, 22.0, 58.0);   // left, top, right, bottom
const vec4 OUT = vec4(4.0, 4.0, 4.0, 42.0);      // how far it is drawn out of the button
varying vec4 v_col;
varying vec2 v_local;
varying vec2 v_screen;
varying float v_bent;

float jolt(float a) {
	return a <= 0.0 ? 0.0 : sin(a * 47.0) * exp(-a * 5.2);
}

float blow(float x) {                            // the wind here: the storm comes in from the right
	float a = gust_age - 0.35 - (1.0 - x / stage.z) * 0.8;
	return wind_on ? smoothstep(0.0, 1.1, a) * (1.0 - smoothstep(2.3, 4.7, a)) : 0.0;
}

// x: px down, y: slope of the cloth. The loose end is the left one, where the wind goes.
vec2 wave(float x) {
	float k = blow(x) * mix(1.0, 0.55, clamp((x - left) / max(right - left, 1.0), 0.0, 1.0));
	float a = x * 0.022 + t * 7.4 + seed;
	float b = x * 0.047 + t * 11.3 + seed * 2.3;
	return k * vec2(5.6 * sin(a) + 2.2 * sin(b), 5.6 * 0.022 * cos(a) + 2.2 * 0.047 * cos(b));
}

float heap(float a) {
	return wind_on ? smoothstep(1.0, 3.3, a) * (1.0 - smoothstep(3.9, 5.4, a)) : 0.0;
}

// low dunes, long on the side of the wind and short behind, 0..1
float dune(float x) {
	float a = x * 0.041 + seed * 2.1;
	float b = x * 0.093 + seed * 5.3;
	float big = 0.5 + 0.5 * sin(a + 0.55 * sin(a));
	float small = 0.5 + 0.5 * sin(b + 0.5 * sin(b));
	return big * (0.55 + 0.45 * sin(x * 0.0137 + seed * 3.0)) * 0.78 + small * 0.22;
}

float slice(float v, float len, float a, float b, float tex) {
	return v < a ? v : (v > len - b ? tex - (len - v) : a + (v - a) * (tex - a - b) / max(len - a - b, 1.0));
}

vec2 slab_uv(vec2 q) {
	vec2 len = vec2(right - left, high) + OUT.xy + OUT.zw;
	vec2 v = q + OUT.xy;
	return vec2(slice(v.x, len.x, CUT.x, CUT.z, SLAB.x), slice(v.y, len.y, CUT.y, CUT.w, SLAB.y)) / SLAB;
}

void vertex() {
	vec2 at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	v_col = COLOR;
	v_local = VERTEX;
	float u = (at.x - left) / max(right - left, 1.0);
	float near_end = beat_amp.x * jolt(beat_age.x - wait) + beat_amp.y * jolt(beat_age.y - wait);
	float far_end = beat_amp.x * jolt(beat_age.x - wait - 0.055) + beat_amp.y * jolt(beat_age.y - wait - 0.055);
	v_bent = wave(at.x).x;
	VERTEX.y += mix(far_end * 6.0, near_end * 13.0, u) + v_bent;
	VERTEX.x -= near_end * 5.0 + blow(mix(left, right, 0.5)) * (6.0 + 2.5 * sin(t * 5.3 + seed));      // pulled along, one piece
	v_screen = at;
}

void fragment() {
	bool cloth = abs(1.0 / TEXTURE_PIXEL_SIZE.x - SLAB.x) < 0.5 && abs(1.0 / TEXTURE_PIXEL_SIZE.y - SLAB.y) < 0.5;
	bool blowing = wind_on && gust_age < 6.5;
	if (blowing) {
		vec2 w = wave(v_screen.x);
		if (cloth) {
			vec2 q = v_local - vec2(0.0, w.x - v_bent);
			COLOR = v_col * texture(TEXTURE, slab_uv(q));
		}
		COLOR.rgb *= 1.0 + 1.25 * w.y;                                // the folds catch the light
		if (storm_on) {
			// the same cloud that passes in front of him, thinner on the words
			float s = max(stage.z / art_size.x, stage.w / art_size.y);
			vec2 p = (v_screen - stage.xy - stage.zw * 0.5) / s + art_size * 0.5;
			float ux = (v_screen.x - stage.x) / stage.z;
			vec2 d = storm(p + vec2(300.0, 60.0), ux, 1.6, 1.25, 0.57);
			vec3 dust = mix(DUST_DARK * 1.12, DUST_LIGHT, clamp((d.y - 0.15) * 1.3, 0.0, 1.0));
			float line = threads(p) * d.x;
			COLOR.rgb = mix(COLOR.rgb, dust, d.x * (cloth ? 0.46 : 0.16) * (0.45 + 0.55 * d.y));
			COLOR.rgb = mix(COLOR.rgb, DUST_LIGHT, line * (cloth ? 0.30 : 0.10));
		}
		float full = heap(gust_age);
		if (cloth && full > 0.01 && v_local.y < 34.0) {
			vec2 q = v_local - vec2(0.0, w.x - v_bent);
			float x = v_local.x;
			float h0 = dune(x);
			float lean = dune(x + 5.0) - h0;                            // > 0: the slope that looks at the wind
			float ends = smoothstep(0.0, 46.0, x) * smoothstep(0.0, 46.0, right - left - x);
			float up = full * mix(1.0, 2.0 + 11.0 * h0, ends);          // over the edge
			float down = full * (2.0 + 4.5 * dune(x * 1.3 + 90.0));     // and spilt on the cloth
			float here = texture(TEXTURE, slab_uv(q)).a;
			float below = texture(TEXTURE, slab_uv(q + vec2(0.0, up))).a;
			float crest = texture(TEXTURE, slab_uv(q + vec2(0.0, max(up - 1.5, 0.0)))).a;
			float above = texture(TEXTURE, slab_uv(q - vec2(0.0, down))).a;
			float over = below * (1.0 - here);
			float on_it = here * (1.0 - above);
			float grit = texture(noise_tex, vec2(v_local.x + q.y * 0.8, q.y * 2.0) / 90.0 + seed).b - 0.5;
			vec3 sand = mix(vec3(0.76, 0.47, 0.23), vec3(0.94, 0.74, 0.46), clamp(0.55 + lean * 3.2 + grit * 0.7, 0.0, 1.0));
			sand = mix(vec3(0.45, 0.22, 0.12), sand, mix(smoothstep(0.2, 0.8, crest), 1.0, here));      // the ink line of the heap
			float amt = clamp(over + on_it, 0.0, 1.0) * smoothstep(0.0, 0.12, full);
			COLOR = vec4(mix(COLOR.rgb, sand, amt), max(COLOR.a, amt * v_col.a));
		}
	}
}
