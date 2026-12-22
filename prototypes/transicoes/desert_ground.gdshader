shader_type canvas_item;
render_mode unshaded;
#include "res://prototypes/transicoes/desert_common.gdshaderinc"
// Rows drawn from the horizon to the feet: each one hides what is behind it, so the ink lines need no hidden-line pass.
uniform float rows = 170.0;
varying vec2 v_world;       // ground position
varying vec2 v_pic;         // where this point is on the panel
varying float v_shade;      // 0 lit .. 1 in the shadow of the crest
varying float v_scale;      // perspective
varying float v_edge;       // rows since the crest line of this strip
varying float v_sand;       // short trip: sand carried by the passing dune
varying vec2 v_at;           // on the screen
varying float v_new;        // short trip: the dune has already passed

float height(vec2 w, float sc) {
	return dune(w + vec2(0.0, scroll)) * smoothstep(0.004, 0.10, sc);
}

// short trip: height of the passing dune at a point of the picture; d = distance to its crest (positive: already passed)
float passing(vec2 pic, out float d) {
	float lean = (pic.x - size.x * 0.5) * 0.16 + (vnoise(vec2(pic.x * 0.006, 3.0)) - 0.5) * 90.0;
	float crest = mix(size.y + 230.0, -330.0, pulse);
	d = pic.y + lean - crest;
	return d < 0.0 ? smoothstep(-150.0, 0.0, d) : 1.0 - smoothstep(0.0, 300.0, d);
}

void vertex() {
	float v = UV.y;                 // 0 far .. 1 near
	float x0 = UV.x * size.x;
	vec2 pic0 = vec2(x0, v * size.y);
	v_sand = 0.0;
	v_new = 0.0;
	if (pulse >= 0.0) {
		float d, d1, d2;
		float h = passing(pic0, d);
		float hu = passing(pic0 + vec2(0.0, 12.0), d1) - passing(pic0 - vec2(0.0, 12.0), d2);
		float n = vnoise(pic0 * 0.012) * 0.35 + 0.65;
		v_shade = clamp(0.36 + hu * 3.0, 0.0, 1.0) * smoothstep(0.0, 0.12, h);
		v_sand = h;
		v_new = d;
		v_pic = pic0;
		v_world = pic0 * 1.4;
		v_scale = 0.9;
		v_edge = v * rows;
		VERTEX = vec2(x0, pic0.y - h * 128.0 * n * smoothstep(1.0, 0.90, v));
	} else {
		float w = max(pow(v, 1.55), 0.012);
		float iw = 1.0 / mix(1.0, w, tilt);
		float sc = 1.0 / iw;
		float yd = horizon + (size.y * 1.34 - horizon) * pow(v, 1.55);
		float y = mix(v * size.y, yd, tilt);
		vec2 world = vec2((x0 - size.x * 0.5) * iw, 900.0 * (1.0 / w - 1.0));
		// the sand in front of the monument sinks as it comes up, so its foot is not lost behind a crest
		float dug = (x0 - size.x * 0.5) / (photo_box.z + 70.0);
		float pit = 1.0 - 0.58 * rise * (1.0 - leave) * exp(-dug * dug * dug * dug) * smoothstep(0.36, 0.45, v) * (1.0 - smoothstep(0.50, 0.66, v));
		// the panel bends with the ground under it but is never cut by a crest: only what the sand has swallowed gets the full relief
		float picx = size.x * 0.5 + (x0 - size.x * 0.5) * iw;
		float inpic = smoothstep(-80.0, 40.0, min(picx, size.x - picx));
		float lie = inpic * (1.0 - smoothstep(0.25, 0.95, buried));
		float h = height(world, sc) * pit * mix(1.0, 0.13, lie);
		float e = 26.0;
		float hx = height(world + vec2(e, 0.0), sc) - height(world - vec2(e, 0.0), sc);
		float hz = height(world + vec2(0.0, e), sc) - height(world - vec2(0.0, e), sc);
		// sun low and far, a little to the left: slopes that face the camera fall into shadow
		v_shade = mix(0.30, clamp(0.30 + hz * 4.6 + hx * 2.8, 0.0, 1.0), smoothstep(0.0, 0.85, tilt));
		y -= h * 215.0 * sc * tilt * smoothstep(0.0, 0.6, tilt);
		// the far edge of the ground is a line of dunes at every angle, never a ruled line
		float swell = smoothstep(0.0, 0.16, tilt) * (1.0 - smoothstep(0.60, 1.0, tilt)) * smoothstep(0.14, 0.0, v);
		y -= swell * (vnoise(vec2(x0 * 0.010, 4.0)) * 64.0 + vnoise(vec2(x0 * 0.033, 9.0)) * 18.0) * mix(1.0, 0.45, inpic);
		v_shade = mix(v_shade, 0.22, lie * 0.55);
		v_world = world + vec2(0.0, scroll);
		v_pic = vec2(size.x * 0.5 + (x0 - size.x * 0.5) * iw, v * size.y);
		v_scale = sc;
		v_edge = v * rows;
		VERTEX = vec2(x0, y);
	}
	v_at = VERTEX;
}

void fragment() {
	vec2 px = v_at;
	vec2 puv = v_pic / size;
	float sh = v_shade;
	float amt;          // how much of the drawing (ink, sand) is on
	vec3 pic;
	float keep;         // 1 the picture shows, 0 sand
	if (pulse >= 0.0) {
		float torn = v_new + (vnoise(v_pic * 0.05) - 0.5) * 46.0 + (vnoise(v_pic * 0.016) - 0.5) * 60.0;
		pic = torn > 34.0 ? texture(tex_b, puv).rgb : texture(tex_a, puv).rgb;
		amt = smoothstep(0.02, 0.30, v_sand);
		// the sand climbs over the old panel and thins out behind the crest, dot by dot
		float cov = smoothstep(-96.0, -30.0, torn) * (1.0 - smoothstep(70.0, 235.0, torn));
		vec2 qd = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * v_pic / 10.0;
		keep = smoothstep(-0.07, 0.07, length(fract(qd) - 0.5) - 0.80 * sqrt(cov)) * step(cov, 0.985);
	} else {
		pic = mix(texture(tex_a, puv).rgb, texture(tex_b, puv).rgb, use_b);
		// the panel lies on the sand and is swallowed from the edges inwards
		float side = min(min(v_pic.x, size.x - v_pic.x), 200.0) / 200.0;
		float drift = vnoise(v_pic * 0.013 + 3.0) * 0.6 + vnoise(v_pic * 0.05) * 0.4;
		keep = smoothstep(-0.02, 0.05, side * 0.55 + 0.45 - buried * 1.25 + (drift - 0.5) * 0.55) * step(0.0, v_pic.x) * step(v_pic.x, size.x);
		keep = mix(1.0, keep, smoothstep(0.0, 0.25, tilt));
		amt = smoothstep(0.03, 0.42, tilt);
	}
	if (rise > 0.0) {
		vec2 f = (px - vec2(photo_box.x + 40.0, foot + 14.0)) / vec2(photo_box.z * 1.25, 74.0);
		sh = max(sh, (1.0 - smoothstep(0.35, 1.15, length(f))) * 0.96 * rise * (1.0 - leave));
	}
	// sand: flat inks; halftone carries light into middle tone, hatching carries the middle tone into the shadow
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 8.0;
	float dt = length(fract(q) - 0.5);
	float haze = 1.0 - smoothstep(0.012, 0.16, v_scale);
	float t1 = clamp((sh - 0.10) / 0.24, 0.0, 1.0);
	float t2 = clamp((sh - 0.36) / 0.26, 0.0, 1.0);
	vec3 sand = mix(sand_hot, sand_lit, 1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(t1)));
	sand = mix(sand, sand_mid, 1.0 - smoothstep(-0.09, 0.09, dt - 0.74 * sqrt(t2)));
	float deep = smoothstep(0.60, 0.88, sh);
	sand = mix(sand, sand_dark, deep * 0.78);
	sand = mix(sand, sand_lit, haze * 0.55);
	vec3 pshade = pic * mix(vec3(1.0), vec3(0.62, 0.46, 0.64), smoothstep(0.42, 0.95, sh) * amt);
	vec3 col = mix(sand, pshade, keep);
	// hatching that hangs from the crests and follows the slope
	float hx = px.x / 5.0 + (vnoise(v_world * 0.02) - 0.5) * 2.4 + v_edge * 0.36;
	float rnd = h21(ivec2(int(floor(hx)), int(floor(v_edge / 5.0))));
	float hw = 0.32 * smoothstep(0.46 + rnd * 0.22, 0.95, sh);
	float hatch = (1.0 - smoothstep(hw - 0.12, hw + 0.12, abs(fract(hx) - 0.5))) * step(0.02, hw) * smoothstep(0.04, 0.14, v_scale);
	// one ink line per row: none in full light but a few broken ones, heavy in the shade, thin towards the horizon
	float r = fract(v_edge);
	float wpx = max(fwidth(v_edge), 1e-4);
	float row = floor(v_edge + 0.5);
	float broken = smoothstep(0.46, 0.60, vnoise(vec2(v_world.x * 0.010 + h11(uint(int(row) + 4000)) * 61.0, row * 7.31)));      // each stroke swells and thins out
	float light_row = step(mod(row, 4.0), 0.5) * step(0.01, broken);
	float weight = mix(light_row * 0.75, 1.0, smoothstep(0.16, 0.36, sh));
	float lw = mix(0.25, 1.75, clamp(v_scale * 1.3, 0.0, 1.0)) * mix(0.55, 1.75, smoothstep(0.1, 0.95, sh)) * (0.75 + 0.5 * vnoise(v_world * 0.03));
	lw *= mix(broken, 1.0, smoothstep(0.16, 0.36, sh));
	float line = 1.0 - smoothstep(lw - 0.6, lw + 0.6, min(r, 1.0 - r) / wpx);
	line *= weight * smoothstep(0.012, 0.09, v_scale);
	// while the picture falls or stands up its lines run across the screen: they stay light, and swell when it comes to rest
	float still = pulse >= 0.0 ? 1.0 : mix(0.34, 1.0, smoothstep(0.84, 1.0, tilt));
	float ink = max(line * 0.94, hatch * 0.86) * mix(1.0, amt, keep) * still;
	col = mix(col, ink_line, ink);
	COLOR = vec4(col, pulse >= 0.0 && v_new > 330.0 ? 0.0 : gust_keep(v_at));
}
