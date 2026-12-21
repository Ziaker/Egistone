shader_type canvas_item;
render_mode unshaded;
// Background lab shader (prototype, 2026-12-20): animated warps + EarthBound/Mother 3-like filters.
// All parameters are driven by the sliders of prototypes/bg_lab/bg_lab.gd; every effect is optional (0 / neutral off).

uniform vec2 tex_size = vec2(941.0, 1672.0);
uniform vec2 out_size = vec2(720.0, 1280.0);
uniform float t = 0.0;

// ---- animated distortion ----
uniform float wave_x = 0.0;        // horizontal sine amplitude (UV)
uniform float wave_y = 0.0;        // vertical sine amplitude (UV)
uniform float wave_freq_x = 2.0;   // cycles per screen height
uniform float wave_freq_y = 2.0;   // cycles per screen width
uniform float wave_speed = 1.0;
uniform float wave_diag = 0.0;     // second harmonic for an organic wobble (0..1)
uniform float swirl = 0.0;         // swirl strength (radians)
uniform float swirl_radius = 0.55; // radius in screen heights
uniform float swirl_speed = 0.0;   // extra radians per second
uniform float ripple = 0.0;        // radial ripple amplitude (UV)
uniform float ripple_freq = 14.0;
uniform float ripple_speed = 1.0;
uniform float pixel = 1.0;         // mosaic block size in logical pixels (1 = off)
uniform float zoom = 1.0;
uniform vec2 pan = vec2(0.0, 0.0);
uniform float shake = 0.0;

// ---- color and filters ----
uniform float hue = 0.0;           // hue shift (0..1)
uniform float hue_cycle = 0.0;     // hue cycles per second
uniform float saturation = 1.0;
uniform float contrast = 1.0;
uniform float brightness = 0.0;
uniform float posterize = 0.0;     // 0 = off; else number of levels (2..16)
uniform float dither = 0.0;        // ordered dither strength (0..1)
uniform float dither_px = 1.0;     // dither / grain grid in logical pixels
uniform float tint_strength = 0.0; // duotone mix (0..1)
uniform float tint_hue = 0.09;     // duotone highlight hue (0..1)
uniform float invert = 0.0;

// ---- screen / CRT ----
uniform float scanlines = 0.0;
uniform float scan_density = 220.0;
uniform float scan_speed = 0.0;
uniform float curvature = 0.0;
uniform float chroma = 0.0;
uniform float noise = 0.0;
uniform float vignette = 0.0;

// ---- sand pattern layer (option 3: sand as a translucent pattern inside the filter) ----
uniform float sand_mix = 0.0;       // 0 = off, 1 = full sand
uniform float sand_scale = 1.0;     // ripple/swell size multiplier
uniform float sand_speed = 0.35;    // sand crawl speed
uniform float sand_angle = -0.535;  // wind direction in the screen plane (radians)
uniform float sand_strength = 1.0;
uniform vec3 sand_crest : source_color = vec3(0.925, 0.725, 0.51);
uniform vec3 sand_trough : source_color = vec3(0.82, 0.58, 0.39);
uniform vec3 sand_drift : source_color = vec3(0.95, 0.78, 0.58);

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec3 hue_rotate(vec3 c, float h) {
	vec3 hsv = rgb2hsv(c);
	hsv.x = fract(hsv.x + h);
	return hsv2rgb(hsv);
}

float bayer2(vec2 p) {
	vec2 q = mod(floor(p), 2.0);
	if (q.y < 0.5) {
		return q.x < 0.5 ? 0.0 : 2.0;
	}
	return q.x < 0.5 ? 3.0 : 1.0;
}

float bayer4(vec2 p) {
	return (4.0 * bayer2(mod(p, 2.0)) + bayer2(floor(p * 0.5))) / 16.0;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Cover fit (image fills the whole screen without stretching; the extra axis is cropped).
// Mirrors out-of-range coordinates back into the image: the distortion always fills the whole screen.
vec2 mirror_uv(vec2 p) {
	p = mod(p, 2.0);
	return 1.0 - abs(p - 1.0);
}

vec2 cover_uv(vec2 uv) {
	float ia = tex_size.x / max(tex_size.y, 1.0);
	float oa = out_size.x / max(out_size.y, 1.0);
	vec2 r = uv;
	if (oa > ia) {
		r.y = 0.5 + (uv.y - 0.5) * (ia / oa);
	} else {
		r.x = 0.5 + (uv.x - 0.5) * (oa / ia);
	}
	return r;
}

// Sand pattern from prototypes/egistone/sand_front.gdshader (rolling swells + wind ripples + streamers),
// computed in screen space so the filter can blend it over the warped image.
float shash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float svnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(shash2(i), shash2(i + vec2(1, 0)), u.x), mix(shash2(i + vec2(0, 1)), shash2(i + vec2(1, 1)), u.x), u.y);
}

float sfbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 3; i++) { s += a * svnoise(p); p = p * 2.03 + 1.7; a *= 0.5; }
	return s;
}

float sasym(float x) {
	if (x < 0.78) { return sin(x / 0.78 * 1.5708); }
	return 1.0 - pow((x - 0.78) / 0.22, 0.55);
}

vec3 sand_pattern(vec2 uv, float tt) {
	float asp = out_size.x / max(out_size.y, 1.0);
	vec2 p = vec2(uv.x * asp, uv.y) * 24.0 / max(sand_scale, 0.05);
	vec2 wd = normalize(vec2(cos(sand_angle), sin(sand_angle)));
	vec2 wn = vec2(-wd.y, wd.x);
	float along = dot(p, wd);
	float across = dot(p, wn);
	float warp = sfbm(p * 0.3) * 0.9;
	float s1 = fract(along / 2.2 + warp * 0.3 + sin(across * 0.7) * 0.12 - tt * sand_speed * 1.1 / 2.2);
	float s2 = fract((along * 0.85 + across * 0.5) / 1.32 + warp * 0.2 - tt * sand_speed * 1.25 / 1.32);
	float swell = sasym(s1) * (0.75 + 0.25 * sfbm(p * 0.5 + 9.0)) + sasym(s2) * 0.22;
	float phase = along / 0.42 + sfbm(p * 0.4) * 2.2 + sfbm(p * 1.3 + 5.0) * 0.35 - tt * sand_speed * 1.4;
	float rip = sasym(fract(phase));
	float gust = smoothstep(0.3, 0.75, svnoise(vec2(along * 0.35 - tt * 0.7, across * 0.6 + 3.0)));
	float qy = across + sin(along * 1.1 - tt * 1.1) * 0.18 + (svnoise(vec2(along * 0.6 - tt * 0.9, across * 0.8)) - 0.5) * 0.5;
	float str = svnoise(vec2(along * 1.2 - tt * 3.0, qy * 6.5)) * svnoise(vec2(along * 0.7 - tt * 2.1 + 7.0, qy * 3.2));
	float streak = smoothstep(0.2, 0.55, str) * gust;
	vec3 c = mix(sand_trough * 0.68, sand_crest * 1.06, smoothstep(0.1, 0.9, swell * 0.5 + rip * 0.5));
	c = mix(c, sand_drift * 1.05, clamp(streak * 0.7, 0.0, 1.0));
	return c;
}

vec2 apply_swirl(vec2 uv, float amt, float radius) {
	vec2 c = uv - 0.5;
	float asp = out_size.x / max(out_size.y, 1.0);
	c.x *= asp;
	float d = length(c);
	float a = amt * (1.0 - smoothstep(0.0, max(radius, 0.001), d));
	float s = sin(a);
	float co = cos(a);
	vec2 rc = vec2(c.x * co - c.y * s, c.x * s + c.y * co);
	rc.x /= asp;
	return rc + 0.5;
}

void fragment() {
	vec2 uv = UV;

	// CRT curvature (barrel); corners fall outside the image and turn black.
	if (curvature > 0.0001) {
		vec2 cc = uv * 2.0 - 1.0;
		float r2 = dot(cc, cc);
		cc *= 1.0 + curvature * 0.22 * r2;
		uv = cc * 0.5 + 0.5;
	}

	float tt = t;

	// screen shake
	if (shake > 0.0001) {
		uv += shake * 0.012 * vec2(sin(tt * 37.0) + 0.5 * sin(tt * 61.0), cos(tt * 43.0) + 0.5 * sin(tt * 71.0));
	}

	// sine wave warp (horizontal + vertical)
	if (wave_x > 0.00001 || wave_y > 0.00001) {
		float ws = tt * wave_speed;
		float wx = sin(uv.y * wave_freq_x * 6.28318 + ws * 1.7)
			+ wave_diag * 0.5 * sin(uv.y * wave_freq_x * 2.3 * 6.28318 - ws * 2.1 + uv.x * 2.0);
		float wy = sin(uv.x * wave_freq_y * 6.28318 + ws * 1.3)
			+ wave_diag * 0.5 * sin(uv.x * wave_freq_y * 2.7 * 6.28318 + ws * 1.9 + uv.y * 2.0);
		uv.x += wave_x * wx;
		uv.y += wave_y * wy;
	}

	// radial ripple
	if (ripple > 0.00001) {
		vec2 c = uv - 0.5;
		float asp = out_size.x / max(out_size.y, 1.0);
		c.x *= asp;
		float d = length(c);
		vec2 dir = d > 0.0001 ? c / d : vec2(0.0);
		float amp = ripple * sin(d * ripple_freq * 6.28318 - tt * ripple_speed * 6.28318)
			* (1.0 - smoothstep(0.15, 0.85, d));
		dir.x /= asp;
		uv += dir * amp;
	}

	// swirl / vortex
	if (swirl > 0.00001 || swirl_speed > 0.00001) {
		uv = apply_swirl(uv, swirl + swirl_speed * tt, swirl_radius);
	}

	// mosaic: quantize the warped screen to blocks of `pixel` logical pixels
	vec2 quv = uv;
	if (pixel > 1.01) {
		vec2 res = out_size / pixel;
		quv = (floor(uv * res) + 0.5) / res;
	}

	vec2 iuv = cover_uv(quv);
	iuv = (iuv - 0.5) / max(zoom, 0.05) + 0.5 + pan;

	// black outside the image after warps / pan / curvature

	vec3 col;
	if (chroma > 0.0001) {
		vec2 off = (iuv - 0.5) * chroma * 0.02 + vec2(chroma * 0.0025, 0.0);
		col.r = texture(TEXTURE, mirror_uv(iuv + off)).r;
		col.g = texture(TEXTURE, mirror_uv(iuv)).g;
		col.b = texture(TEXTURE, mirror_uv(iuv - off)).b;
	} else {
		col = texture(TEXTURE, mirror_uv(iuv)).rgb;
	}

	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation);

	float hue_total = hue + tt * hue_cycle;
	if (abs(hue_total) > 0.0001) {
		col = hue_rotate(col, hue_total);
	}

	// duotone: luminance mapped from a dark ink to a tint colour; the tint hue follows the hue cycle too,
	// so black-and-white photos get an EarthBound-like palette cycle.
	if (tint_strength > 0.0001) {
		vec3 tc = hsv2rgb(vec3(fract(tint_hue + hue_total), 0.6, 1.0));
		vec3 duo = mix(vec3(0.05, 0.04, 0.035), tc, clamp(luma * 1.2, 0.0, 1.0));
		col = mix(col, duo, tint_strength);
	}

	col = (col - 0.5) * contrast + 0.5 + brightness;
	col = mix(col, 1.0 - col, invert);

	// posterize + 4x4 ordered dither (grid in logical pixels, resolution independent)
	vec2 px = floor(UV * out_size / max(dither_px, 1.0));
	if (posterize >= 2.0) {
		float q = posterize - 1.0;
		float bval = bayer4(px);
		col = floor(col * q + (bval - 0.5) * dither + 0.5) / q;
	}

	col = clamp(col, 0.0, 1.0);

	// sand pattern layer (option 3): translucent sand ripples inside the filter, following the same warp;
	// blended after the colour transform so the sand keeps its own crest/trough palette over the filtered photo
	if (sand_mix > 0.0001) {
		vec3 sc = sand_pattern(uv, tt);
		col = mix(col, sc, clamp(sand_mix * sand_strength, 0.0, 1.0));
	}

	// scanlines following the curved screen
	if (scanlines > 0.0001) {
		float sl = 0.5 + 0.5 * sin((uv.y * scan_density + tt * scan_speed) * 6.28318);
		col *= 1.0 - scanlines * 0.5 * sl;
	}

	// animated grain
	if (noise > 0.0001) {
		float n = hash21(px + floor(tt * 24.0) * 1.37);
		col += (n - 0.5) * noise * 0.45;
	}

	// vignette
	if (vignette > 0.0001) {
		vec2 vc = (UV - 0.5) * vec2(1.0, 1.15);
		float v = 1.0 - smoothstep(0.35, 0.95, length(vc));
		col *= mix(1.0, v, vignette);
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
