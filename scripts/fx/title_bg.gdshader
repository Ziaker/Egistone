shader_type canvas_item;
render_mode unshaded;
// Living title background. One full-screen pass over the untouched painting:
//   out = painting + mask * (moved layer - still layer)
// so at rest, and everywhere outside the masks, the result is exactly the original art.
// Mask channels: R sky, G water (fades to 0 near every still edge), B glints in the water / character elsewhere.
// Movement noise comes from a small tileable texture and summed sines (no sin-hash).

uniform sampler2D art : filter_linear, repeat_disable;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D far_tex : filter_linear, repeat_enable;
uniform sampler2D near_tex : filter_linear, repeat_enable;
uniform sampler2D water_tex : filter_linear, repeat_disable;   // Ra: his water with the hull taken out, from y = water_y0 down
uniform sampler2D sway_tex : filter_linear, repeat_disable;    // Anubis: how much the palm and the reeds follow the wind
#include "title_flame.gdshaderinc"

uniform vec2 rect_size = vec2(720.0, 1280.0);
uniform vec2 art_size = vec2(941.0, 1672.0);
uniform vec2 far_size = vec2(1881.0, 660.0);
uniform vec2 near_size = vec2(2100.0, 371.0);
uniform float far_y = 440.0;
uniform float near_y = 440.0;
uniform vec2 cloud_top = vec2(445.0, 475.0);   // the drift fades in below this band
uniform float far_off = 0.0;                    // art px, wrapped by the script
uniform float near_off = 0.0;
// Anubis: his sky is mostly hidden, so instead of travelling for ever each layer moves a short way (swing, art px) and is
// repainted in place, blot by blot, by a second copy half a cycle behind. The sky always stays the painted one.
uniform bool repaint = false;
uniform vec2 swing = vec2(26.0, 60.0);          // far, near
uniform float cycle = 0.5;                      // 0..1; 0.5 = the painting itself
uniform vec2 pad = vec2(0.0);                   // plate columns left of the art's x = 0
uniform bool night = false;
uniform vec2 star_pos = vec2(467.0, 357.0);     // sun / moon
uniform float star_r = 75.0;
uniform float water_top = 1110.0;
uniform float water_y0 = 0.0;                   // 0 = no water plate
const vec4 SWAY_BOX = vec4(0.0, 660.0, 240.0, 680.0);
// Ra's heat: now and then the sun gives off a warm wave
uniform float pulse = 0.0;                      // 0..1, how strong the current one is
uniform float pulse_age = 100.0;
// switches (Settings.reduce_motion / gfx_quality)
uniform bool clouds_on = true;
uniform bool water_on = true;
uniform bool rings_on = true;
uniform bool heat_on = true;
uniform bool flame_on = false;
uniform bool sway_on = false;
uniform bool detail_on = true;
uniform float halo_amt = 1.0;

vec3 layer(vec2 p, float off_far, float off_near) {
	vec3 f = texture(far_tex, vec2((p.x + off_far + pad.x) / far_size.x, clamp((p.y - far_y) / far_size.y, 0.001, 0.999))).rgb;
	float ny = (p.y - near_y) / near_size.y;
	if (ny <= 0.0 || ny >= 1.0) {
		return f;
	}
	vec4 n = texture(near_tex, vec2((p.x + off_near + pad.y) / near_size.x, ny));
	return mix(f, n.rgb, n.a);
}

// Long soft waves only, about -1..1: nothing in it is finer than a painted cloud, so it never shreds the brushwork.
float soft(vec2 q) {
	vec2 w = q + vec2(60.0 * sin(q.y * 0.011 + 1.7), 50.0 * sin(q.x * 0.009 + 0.4));
	return (sin(w.x * 0.0121 + w.y * 0.0067) + sin(w.y * 0.0149 - w.x * 0.0073 + 2.1) + 0.7 * sin(w.x * 0.0193 - w.y * 0.0111 + 4.0)) / 2.7;
}

void fragment() {
	float s = max(rect_size.x / art_size.x, rect_size.y / art_size.y);
	vec2 p = (UV * rect_size - rect_size * 0.5) / s + art_size * 0.5;
	vec2 p0 = p;                                 // the still picture is read here
	if (sway_on && p.x < SWAY_BOX.z && p.y > SWAY_BOX.y && p.y < SWAY_BOX.y + SWAY_BOX.w) {
		float sw = texture(sway_tex, (p - SWAY_BOX.xy) / SWAY_BOX.zw).r;
		if (sw > 0.004) {
			float reeds = smoothstep(1080.0, 1150.0, p.y);
			vec2 arm = p - vec2(-70.0, 905.0);
			float wind = 0.030 * sin(t * 1.25 + p.y * 0.012) + 0.016 * sin(t * 2.3 + p.x * 0.03) + gust * (0.050 + 0.022 * sin(t * 5.2 + p.y * 0.03));
			float bend = clamp((1330.0 - p.y) / 200.0, 0.0, 1.2);
			float push = 7.0 * sin(t * 1.5 + p.x * 0.02) + 3.0 * sin(t * 2.9 + p.x * 0.05) + gust * (13.0 + 4.0 * sin(t * 6.0));
			p0 += mix(vec2(-arm.y, arm.x) * wind, vec2(push * bend * bend, 0.0), reeds) * sw;
		}
	}
	vec3 m = texture(mask, p0 / art_size).rgb;
	vec2 star_d = p - star_pos;
	float star_l = length(star_d);
	float front = star_r + 20.0 + pulse_age * 250.0;
	float wave = exp(-pow((star_l - front) / 85.0, 2.0)) * smoothstep(1050.0, 500.0, front);
	if (!night && pulse > 0.002 && m.r > 0.01 && star_l > star_r) {
		// the air bends where the heat passes; never reaches for the character
		vec2 d = star_d / star_l * sin((star_l - front) * 0.055) * wave * 13.0;
		d += vec2(sin(p.y * 0.075 + t * 5.0), 0.6 * sin(p.x * 0.06 + t * 4.0)) * 2.2 * pulse * smoothstep(420.0, 90.0, star_l - star_r);
		p0 += d * m.r * texture(mask, (p + d) / art_size).r;
	}
	vec3 col = texture(art, p0 / art_size).rgb;

	// clouds
	float cm = m.r * smoothstep(cloud_top.x, cloud_top.y, p.y) * step(p.y, far_y + far_size.y);
	if (clouds_on && cm > 0.003) {
		vec3 moved;
		vec2 bn = vec2(soft(p + vec2(t * 16.0, -t * 9.0)), soft(p.yx + vec2(t * 11.0, 400.0 + t * 13.0)));   // the clouds billow
		vec2 pc = p + bn * vec2(15.0, 11.0) * smoothstep(cloud_top.x, cloud_top.y + (night ? 330.0 : 60.0), p.y);
		if (repaint) {
			float c1 = fract(cycle);
			float c2 = fract(cycle + 0.5);
			float blot = texture(noise_tex, p / 620.0).r * 0.7 + texture(noise_tex, p / 210.0 + 0.37).g * 0.3;
			blot = clamp((blot - 0.5) * 1.7 + 0.5, 0.0, 1.0) * 0.55;
			float w1 = smoothstep(blot, blot + 0.45, 1.0 - abs(c1 * 2.0 - 1.0));   // 0 when copy 1 jumps back, 1 when copy 2 does
			vec2 reach = swing * mix(0.12, 1.0, smoothstep(330.0, 760.0, p.y));   // the ragged tops against the pale paper hardly travel
			vec2 o1 = (c1 * 2.0 - 1.0) * reach;
			vec2 o2 = (c2 * 2.0 - 1.0) * reach;
			moved = mix(layer(pc, o2.x, o2.y), layer(pc, o1.x, o1.y), w1);
		} else {
			moved = layer(pc, far_off, near_off);
		}
		col += cm * (moved - layer(p0, 0.0, 0.0));
		float pass = 0.32 * soft(p * vec2(0.8, 1.1) + vec2(t * 34.0, t * 8.0));
		float lum0 = dot(col, vec3(0.3, 0.59, 0.11));
		if (night) {
			col *= 1.0 + cm * pass * smoothstep(430.0, 760.0, p.y) * mix(0.5, 1.15, smoothstep(0.25, 0.6, lum0)) * (1.0 - smoothstep(0.72, 0.92, lum0));   // moonlight crossing the clouds
		} else {
			col = mix(col, col * vec3(1.0, 0.86, 0.74), clamp(cm * (0.5 + pass * 2.4), 0.0, 1.0) * 0.38);
		}
	}
	if (clouds_on && !night && m.r > 0.003) {
		// pale washes crossing the blank paper above the clouds
		float wash = 0.5 + 0.5 * soft(vec2(p.x * 0.55 + t * 24.0 + p.y * 0.5, p.y * 1.5));
		col = mix(col, col * vec3(0.995, 0.925, 0.835), smoothstep(0.35, 0.95, wash) * 0.60 * m.r * (1.0 - smoothstep(cloud_top.y, cloud_top.y + 120.0, p.y)));
	}
	if (detail_on && night && p.y > 1470.0 && p.y < 1655.0 && m.b < 0.02) {
		// the torches of the far bank and the lamp on the stones
		float warm = smoothstep(0.22, 0.45, col.r - col.b) * smoothstep(0.42, 0.62, col.r);
		float n = texture(noise_tex, vec2(floor(p.x / 26.0) * 0.137, t * 0.33)).b;
		col *= 1.0 + warm * (n - 0.42) * 2.6 * (p.x < 140.0 || p.y < 1600.0 ? 1.0 : 0.0);
	}

	// sun / moon
	vec2 dv = p - star_pos;
	float r = length(dv);
	float breathe = 0.5 + 0.5 * sin(t * 0.78);
	float paper = texture(noise_tex, p / 330.0).r;
	if (!night) {
		if (heat_on && r < star_r + 14.0) {
			// heat on the rim: summed sines around the circle, zero at the centre and next to the hat
			float a = atan(dv.y, dv.x);
			float w = sin(a * 13.0 + t * 1.9) + 0.8 * sin(a * 21.0 - t * 2.6) + 0.6 * sin(a * 34.0 + t * 3.4);
			float k = exp(-pow((r - star_r) / 8.0, 2.0)) * (1.0 - smoothstep(420.0, 431.0, p.y));
			col = texture(art, (p + dv / max(r, 1.0) * w * (0.55 + 0.5 * pulse) * k) / art_size).rgb;
		}
		if (pulse > 0.002) {
			// the disc itself heats up: a yellow core that breathes through the red paint
			if (r < star_r + 3.0 && m.b < 0.5) {
				float core = exp(-pow(r / (star_r * 0.85), 2.0)) * (0.75 + 0.5 * paper);
				col = mix(col, vec3(1.0, 0.72, 0.26), clamp(core * pulse * 0.85, 0.0, 0.9) * smoothstep(star_r + 3.0, star_r - 6.0, r));
			}
			float grain = 0.70 + 0.60 * texture(noise_tex, p / 210.0 + 0.2).g;
			vec3 hot = vec3(1.0, 0.70, 0.38);
			float inner = smoothstep(front + 40.0, star_r, r) * 0.42 + wave * 0.62;
			col = mix(col, col * hot, clamp(inner * pulse * grain, 0.0, 0.85) * m.r);
		}
		if (m.r > 0.003 && r < 330.0) {
			float out_r = max(r - star_r, 0.0);
			float h = exp(-out_r / mix(34.0, 62.0, breathe)) * mix(0.30, 0.62, breathe) * (0.72 + 0.56 * paper);
			h *= smoothstep(330.0, 230.0, r);
			col = mix(col, col * vec3(1.0, 0.66, 0.46), clamp(h, 0.0, 0.7) * m.r * halo_amt);
			if (rings_on) {
				float ring = 0.0;
				for (int i = 0; i < 3; i++) {
					float q = fract(t / 9.0 + float(i) / 3.0);
					float d = (r - (star_r + 10.0 + q * 185.0)) / (3.6 + q * 3.0);
					ring += exp(-d * d) * smoothstep(0.0, 0.14, q) * (1.0 - q) * (1.0 - q * 0.35);
				}
				// halftone: dot size carries the ring's strength
				vec2 g = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p / 6.0;
				float dd = length(fract(g) - 0.5);
				float rad = 0.52 * sqrt(clamp(ring, 0.0, 1.0));
				float ink = smoothstep(rad + 0.10, rad - 0.10, dd) * step(0.03, ring);
				col = mix(col, vec3(0.93, 0.30, 0.15), ink * (0.55 + 0.25 * pulse) * m.r);
			}
		}
	} else if (m.r > 0.003 && r > star_r - 4.0) {
		float out_r = max(r - star_r, 0.0);
		float h = exp(-out_r / mix(46.0, 92.0, breathe)) * mix(0.24, 0.74, breathe) * (0.74 + 0.52 * paper) * m.r * halo_amt;
		vec3 silver = vec3(0.80, 0.86, 1.0);
		float lum = dot(col, vec3(0.3, 0.59, 0.11));
		col = 1.0 - (1.0 - col) * (1.0 - silver * h * 0.62);
		col = mix(col, vec3(0.845, 0.868, 0.925), h * 0.62 * smoothstep(0.62, 0.92, lum));   // on the pale paper silver reads as a cool wash
	}

	// water
	if (water_on && m.g > 0.004) {
		float depth = clamp((p.y - water_top) / (art_size.y - water_top), 0.0, 1.0);
		float k = mix(0.20, 0.050, sqrt(depth));
		vec2 n = texture(noise_tex, vec2(p.x * 0.0011 + t * 0.012, p.y * 0.0034)).rg - 0.5;
		float dx = sin(p.y * k + t * 1.7 + n.x * 9.0) + 0.6 * sin(p.y * k * 1.7 - t * 1.2 + p.x * 0.013 + n.y * 6.0);
		float dy = 0.42 * sin(p.x * 0.021 + p.y * k * 0.6 + t * 1.4 + n.y * 8.0);
		float stir = 1.0 + 0.6 * gust;
		vec3 w;
		float g;
		if (water_y0 > 0.0 && p.y > water_y0) {
			// the river runs: two copies of the painted water carried downstream, each repainted while the other shows
			float near_d = clamp((p.y - water_y0) / (art_size.y - water_y0), 0.0, 1.0);
			float run = mix(34.0, 120.0, near_d);                  // art px each copy travels
			vec2 h = p + vec2(dx * mix(2.0, 6.5, near_d), dy * mix(3.0, 11.0, near_d)) * stir;
			float c1 = fract(t * 0.36);
			float c2 = fract(t * 0.36 + 0.5);
			float blot = texture(noise_tex, vec2(p.x / 460.0, p.y / 150.0)).r;
			float w1 = smoothstep(blot * 0.5, blot * 0.5 + 0.42, 1.0 - abs(c1 * 2.0 - 1.0));
			vec2 q1 = h + vec2((c1 - 0.5) * run, 0.0);
			vec2 q2 = h + vec2((c2 - 0.5) * run, 0.0);
			q1.x = art_size.x - 1.0 - abs(art_size.x - 1.0 - abs(q1.x));   // past the paper's edge the water folds back
			q2.x = art_size.x - 1.0 - abs(art_size.x - 1.0 - abs(q2.x));
			vec2 wsz = vec2(art_size.x, art_size.y - water_y0);
			vec3 a1 = texture(water_tex, vec2(q1.x, clamp(q1.y - water_y0, 1.0, wsz.y - 1.0)) / wsz).rgb;
			vec3 a2 = texture(water_tex, vec2(q2.x, clamp(q2.y - water_y0, 1.0, wsz.y - 1.0)) / wsz).rgb;
			w = mix(a2, a1, w1);
			g = smoothstep(0.10, 0.36, w.r - w.b + 0.12) * smoothstep(0.40, 0.62, w.r);     // the sun's reflections, wherever they are now
			float crest = texture(noise_tex, vec2(p.x / 520.0 + t * 0.075, p.y / 120.0 + dy * 0.10 - t * 0.02)).g;
			w *= 1.0 + (smoothstep(0.35, 0.75, crest) - 0.42) * 0.55;
		} else {
			vec2 q = (p + vec2(dx, dy) * mix(1.8, 6.0, depth) * m.g * stir) / art_size;
			w = texture(art, q).rgb;
			g = texture(mask, q).b * smoothstep(0.0, 0.25, m.g);
			float crest = texture(noise_tex, vec2(p.x / 300.0 + t * 0.06, p.y / 46.0 - t * 0.03)).g;
			w *= 1.0 + (smoothstep(0.35, 0.75, crest) - 0.42) * 0.42;
		}
		if (detail_on || g > 0.02) {
			float a1 = texture(noise_tex, vec2(p.x * 0.0050 + t * 0.050, p.y * 0.017 - t * 0.020)).b;
			float a2 = texture(noise_tex, vec2(p.x * 0.0083 - t * 0.041, p.y * 0.026 + t * 0.027)).b;
			float tw = smoothstep(0.42, 0.68, a1 * 0.55 + a2 * 0.55);
			vec3 light = night ? vec3(0.70, 0.70, 0.66) : vec3(0.86, 0.60, 0.26);
			w *= 1.0 - 0.34 * g * (1.0 - tw);
			w = 1.0 - (1.0 - w) * (1.0 - light * g * tw * (0.80 + 0.5 * pulse));
		}
		col = mix(col, w, water_y0 > 0.0 && p.y > water_y0 ? smoothstep(0.0, 0.45, m.g) : 1.0);
	}

	// blue flame (Anubis): only the fire's own light moves; the cape and the brass below it are a still plate
	if (flame_on) {
		vec4 f = flame_at(p);
		if (f.a > 0.0) {
			col = mix(col, texture(flame_clean, (p - flame_box.xy) / (flame_box.zw - flame_box.xy)).rgb + f.rgb, f.a);
		}
	}
	COLOR = vec4(col, 1.0);
}
