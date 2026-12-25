shader_type canvas_item;
render_mode unshaded;
// The pause as a copper plate of the "Description de l'Égypte" (1809-1828): Conté's ruling machine crosses the game and turns it into lines
// whose thickness is the shade, the picture draws back into its frame and the words are engraved under it. Colour comes back as a wash.
uniform sampler2D shot : filter_linear_mipmap, repeat_disable;     // the scene
uniform sampler2D full : filter_linear, repeat_disable;            // the same with the HUD
uniform sampler2D words : filter_linear, repeat_disable;           // r letters and rules, g title
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 size;
uniform vec2 origin;
uniform vec4 cam = vec4(0.0, 0.0, 720.0, 1280.0);     // what `shot` and `full` show
uniform vec4 pic = vec4(44.0, 132.0, 632.0, 592.0);   // the frame: the picture of the choices, or the band over a page
uniform float src_y = 150.0;       // first row of the game in the frame
uniform float river_y = 417.0;     // where the river begins
uniform vec2 head_row;             // the line that is always coloured: y, height
uniform float head_k = 1.0;
uniform float hud = 1.0;
uniform float expo = 1.0;          // the plate is bitten less deep at night, or it would be all ink
uniform float rule_k = 0.0;
uniform float plate_k = 0.0;
uniform float ink_k = 0.0;         // the words, line by line from the top
uniform float dry = 0.0;           // the wash left by the machine dries out
uniform float alive = 1.0;         // 0: reduced motion
uniform float back_k = 0.0;        // the colour comes back from where the finger was
uniform vec2 back_at = vec2(360.0, 640.0);
uniform vec4 touch;                // x, y, radius of the wash, amount
uniform vec2 touch_row;            // y, height of the line under the finger
uniform vec4 accent : source_color;
uniform vec4 paper : source_color = vec4(0.980, 0.926, 0.838, 1.0);
uniform vec4 ink : source_color = vec4(0.165, 0.102, 0.094, 1.0);
uniform float t = 0.0;
uniform float stack[6];            // y of the highest stone of each column

float stack_at(float x) {
	int c = int(clamp((x - 120.0) / 80.0, 0.0, 5.0));
	return stack[c];
}

float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec3 game(vec2 g, float lod) { return textureLod(shot, (g - cam.xy) / cam.zw, lod).rgb; }
vec4 nz(vec2 p) { return texture(noise_tex, p); }
// one family of parallel cuts: `v` in cuts, `w` 0..1 how wide the graver opened, `s` px between two
float cut(float v, float w, float s) {
	float a = 1.15 / s;
	return smoothstep(w + a, w - a, abs(fract(v) - 0.5) * 2.0) * smoothstep(0.02, 0.10, w);
}

vec3 sheet(vec2 p) {                                                  // laid paper: the marks of the wires of the mould
	float f = nz(p / 420.0).r * 0.65 + nz(p / 31.0 + 0.3).g * 0.35;
	float wire = 0.5 + 0.5 * sin(p.x * 2.35 + 0.6 * sin(p.y * 0.013));
	float chain = smoothstep(1.6, 0.0, abs(fract(p.y / 74.0) * 74.0 - 37.0));
	vec3 c = paper.rgb * (0.975 + 0.045 * (f - 0.5) - 0.016 * wire - 0.018 * chain);
	return c * (1.0 - 0.07 * smoothstep(300.0, 760.0, length((p - vec2(360.0, 640.0)) * vec2(1.25, 0.86))));
}

// the drawing of the place `g` of the game at the place `p` of the sheet; a: how much ink. `still`: the hand of the engraver
float engrave(vec2 p, vec2 g, float thin, float still) {
	vec3 c1 = game(g, 1.6);
	float l0 = lum(game(g, 0.6)), l1 = lum(c1), l3 = lum(game(g, 3.2));
	float l = mix(l1, l0, 0.45);
	l = clamp(((l - l3) * 1.35 + l3) * expo + 0.05 * (expo - 1.0), 0.0, 1.0);                       // each stone keeps its own contrast
	l = pow(clamp((l - 0.05) / 0.80, 0.0, 1.0), 0.86);
	float relief = (l1 - l3) * 2.6 * expo;                                  // the cut climbs over the relief, as in engraved medals
	// the river goes on moving in the picture
	float river = smoothstep(river_y - 13.0, river_y + 13.0, g.y) * smoothstep(138.0, 150.0, g.x) * smoothstep(584.0, 572.0, g.x) * step(g.y, stack_at(g.x) - 6.0);
	relief += river * (0.30 * sin(g.x * 0.043 + t * 1.5 + g.y * 0.17) + 0.18 * sin(g.x * 0.091 - t * 2.1 + g.y * 0.31));
	float s = 4.3;
	float a = cut(p.y / s + relief + still * 0.10, (0.93 - l) * 0.86 - thin, s);
	float s2 = 4.9;
	a = max(a, cut((p.x + p.y) * 0.7071 / s2 - relief * 0.6, (0.50 - l) * 1.45 - thin, s2));
	a = max(a, cut((p.x - p.y) * 0.7071 / 5.3 + 0.2, (0.27 - l) * 1.9 - thin, 5.3));
	// contours, where one colour ends
	vec2 e = vec2(1.6, 0.0);
	float k = length(game(g + e, 0.7) - game(g - e, 0.7)) + length(game(g + e.yx, 0.7) - game(g - e.yx, 0.7));
	a = max(a, smoothstep(0.30 + thin, 0.62 + thin, k * expo) * 0.95);
	return a;
}

void fragment() {
	vec2 p = UV * size - origin;
	vec4 r = mix(vec4(cam.xy, cam.zw), pic, plate_k);
	float sc = 720.0 / r.z;
	// the lines stay on the sheet and the picture glides under them: every cut swells and thins as it passes
	float glide = plate_k * plate_k * alive;
	sc *= 1.0 - 0.022 * glide * (1.0 - cos(t * 0.31));
	vec2 g = vec2(360.0 + (p.x - r.x - r.z * 0.5) * sc, mix(cam.y, src_y, plate_k) + (p.y - r.y) * sc + glide * 26.0 * min(1.0, pic.w / 592.0) * sin(t * 0.43));
	vec3 out_c = sheet(p);

	// --- the picture ---
	float in_x = min(p.x - r.x, r.x + r.z - p.x), in_y = min(p.y - r.y, r.y + r.w - p.y);
	float inside = clamp(mix(1.0e4, min(in_x, in_y), smoothstep(0.0, 0.02, plate_k)) + 0.5, 0.0, 1.0);
	vec4 tex = texture(words, p / vec2(720.0, 1280.0));
	// noise is read out here: inside the branch its mipmap would be undefined along the edge of the frame
	float row = floor(p.y / 4.3);
	float late = fract(row * 0.618) * 0.20 + nz(vec2(row / 97.0, 0.4)).r * 0.14;
	float reach = length((p - back_at) * vec2(1.0, 0.92)) + (nz(p / 160.0).r - 0.5) * 150.0 + (nz(p / 44.0).g - 0.5) * 34.0;
	float still = nz(p / 90.0).g - 0.5;
	if (inside > 0.0) {
		vec3 col = mix(game(g, 0.0), textureLod(full, (g - cam.xy) / cam.zw, 0.0).rgb, hud);
		// the machine: every cut starts a little before or after its neighbour
		float x = p.x / 720.0 * 0.62 + late;
		float done = smoothstep(x, x + 0.030, rule_k);
		float flood = back_k <= 0.0 ? 0.0 : smoothstep(0.0, 110.0, back_k * 1560.0 - reach);
		vec3 pap = out_c;
		vec3 tint = col / max(max(col.r, max(col.g, col.b)), 0.12);
		vec3 wet = pap * mix(vec3(1.0), tint, 0.62);
		vec3 base = mix(wet, mix(pap, wet, 0.40), dry);
		float a = engrave(p, g, flood * 0.9, still) * (1.0 - flood);
		// a bright burr runs ahead of the graver
		float tip = smoothstep(x + 0.030, x + 0.012, rule_k) * done * step(0.001, rule_k) * step(rule_k, 0.999);
		vec3 eng = mix(base, ink.rgb, a);
		eng = mix(eng, vec3(1.0, 0.97, 0.88), tip * 0.55);
		vec3 pc = mix(col, eng, done);
		pc = mix(pc, col, flood);
		float rim = flood * (1.0 - flood) * 4.0;
		pc *= 1.0 - rim * 0.16 * step(0.0001, back_k);                // a wash is darker where it dries last
		out_c = mix(out_c, pc, inside);
	}

	// --- frame of the picture and plate mark ---
	float fr = smoothstep(0.30, 1.0, plate_k) * (1.0 - smoothstep(0.0, 0.35, back_k));
	if (fr > 0.0) {
		float d = -min(in_x, in_y);
		float ln = smoothstep(1.0, 0.0, abs(d - 1.2) - 0.7) + smoothstep(1.0, 0.0, abs(d - 7.0) - 1.6);
		out_c = mix(out_c, ink.rgb, clamp(ln, 0.0, 1.0) * fr);
		vec2 h = vec2(338.0, 618.0), q = abs(p - vec2(360.0, 640.0)) - h;
		float m = max(q.x, q.y);
		vec2 nrm = q.x > q.y ? vec2(sign(p.x - 360.0), 0.0) : vec2(0.0, sign(p.y - 640.0));
		float bev = smoothstep(4.5, 0.0, abs(m)) * dot(nrm, vec2(-0.6, -0.8));
		out_c *= 1.0 + 0.17 * bev * fr;
		out_c *= 1.0 - 0.030 * smoothstep(0.0, -2.0, m) * fr;
	}

	// --- colour laid by hand ---
	float off = 1.0 - smoothstep(0.0, 0.30, back_k);
	vec2 w = (nz(p / 330.0).rg - 0.5) * 26.0 + (nz(p / 62.0 + 0.2).gb - 0.5) * 5.0;
	float grit = nz(p / 21.0).r * 0.6 + nz(p / 9.0 + 0.5).g * 0.4 - 0.5;
	float lay = 0.0;
	if (head_k > 0.0) {
		vec2 q = abs(p + w - vec2(360.0, head_row.x + head_row.y * 0.5)) - vec2(300.0, head_row.y * 0.5 - 15.0);
		float m = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 7.0;
		float grow = head_k * 720.0 - (p.x - 30.0 + w.x);
		float dryend = smoothstep(470.0, 660.0, p.x) * smoothstep(0.42, 0.56, nz(vec2(p.x / 330.0, p.y / 13.0)).b);
		lay = smoothstep(2.4, -2.4, m) * smoothstep(0.0, 30.0, grow) * (1.0 - 0.80 * dryend);
		lay *= 0.74 + 0.26 * smoothstep(-11.0, -1.0, m) + 0.42 * grit * smoothstep(0.0, -20.0, m) + 0.18 * (nz(p / 190.0).b - 0.5);
	}
	float tch = 0.0;
	if (touch.w > 0.0) {
		vec2 q = abs(p + w - vec2(360.0, touch_row.x + touch_row.y * 0.5)) - vec2(296.0, touch_row.y * 0.5 - 11.0);
		float m = max(q.x, q.y), far = length(p + w - touch.xy);
		tch = smoothstep(2.6, -2.6, m) * smoothstep(touch.z, touch.z - 60.0, far) * touch.w;
		tch *= 0.82 + 0.35 * smoothstep(touch.z - 70.0, touch.z, far);
	}
	vec3 pale = mix(vec3(1.0), accent.rgb * 1.35 + 0.10, 0.80);
	out_c *= mix(vec3(1.0), pale, clamp(max(lay * 0.92, tch), 0.0, 1.0) * off);

	// --- words ---
	float at = p.y / 1280.0 * 0.62 + p.x / 720.0 * 0.20 + 0.10 * nz(p / 300.0).r;
	float seen = smoothstep(at, at + 0.07, ink_k) * off;
	float wd = tex.r;
	if (tex.g > 0.01 || tex.b > 0.01) {
		vec2 u = vec2(1.0) / vec2(720.0, 1280.0);
		float lo = 1.0;
		for (int i = 0; i < 8; i++) {
			float an = float(i) * 0.7854;
			lo = min(lo, texture(words, (p + vec2(cos(an), sin(an)) * 2.1) * u).g);
		}
		float line = clamp(tex.g - lo, 0.0, 1.0);
		float v = clamp((p.y - 52.0) / 60.0, 0.0, 1.0);
		float hat = cut(p.y / 3.3, 0.20 + 0.66 * v, 3.3) * lo;
		wd = max(wd, max(line, hat));
	}
	out_c = mix(out_c, ink.rgb, wd * seen);
	COLOR = vec4(out_c, 1.0);
}
