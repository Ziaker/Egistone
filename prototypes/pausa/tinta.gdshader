shader_type canvas_item;
render_mode unshaded;
// The pause as marbled paper made of the game itself: a drop of ink falls where the pause was touched, pushes the picture aside and grows
// into the place of the words, while a comb drags what is left into feathers. Every stroke can be undone (Lu, Jaffer et al., Mathematical
// Marbling, 2012), so on the way back the picture recomposes itself without losing a stone, like a laminar flow run backwards.
uniform sampler2D full : filter_linear_mipmap, repeat_disable;
uniform sampler2D words : filter_linear, repeat_disable;       // r words, g small ones, b rules
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 size;
uniform vec2 origin;
uniform vec4 cam = vec4(0.0, 0.0, 720.0, 1280.0);     // what `full` shows
uniform vec2 at = vec2(686.0, 40.0);
uniform vec2 centre = vec2(360.0, 660.0);
uniform vec4 drops;                // how far each comes, 0..1: falls, travels, grows; w: rings of the rim
uniform vec2 body = vec2(292.0, 470.0);     // half size of the place of the words
uniform float comb_k = 0.0;
uniform float curl_k = 0.0;
uniform float petal_k = 0.0;
uniform float ink_k = 0.0;         // the words
uniform float flat_k = 0.0;        // 0 the picture, 1 flat inks with pen lines
uniform vec4 blob[6];              // drops of the finger: x, y, radius, which ink
uniform vec4 stroke[4];            // strokes of the finger: x, y, dx, dy
uniform vec4 touch;                // y, height, x of the finger, amount
uniform vec4 main_row;
uniform vec4 night_ink : source_color = vec4(0.055, 0.110, 0.175, 1.0);
uniform vec4 rim_a : source_color = vec4(0.98, 0.91, 0.80, 1.0);
uniform vec4 rim_b : source_color = vec4(0.72, 0.20, 0.12, 1.0);
uniform vec4 rim_c : source_color = vec4(0.96, 0.75, 0.39, 1.0);
uniform vec4 pen : source_color = vec4(0.13, 0.07, 0.09, 1.0);
uniform float t = 0.0;

const float PETALS = 15.0;
vec4 nz(vec2 p) { return texture(noise_tex, p); }
float sm(float x) { x = clamp(x, 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }

vec2 comb(vec2 p, vec2 dir, float gap, float off, float push, float soft) {
	float v = (dot(p, vec2(-dir.y, dir.x)) + off) / gap;
	float dd = abs(fract(v) - 0.5) * gap;              // 0 halfway, gap/2 under a tooth
	return p - dir * push * soft / (0.5 * gap - dd + soft);
}

// distance to the drop of the words, in units of a round drop: a superellipse that swims a little
float round_r(vec2 q) {
	vec2 e = q / body;
	float r = pow(pow(abs(e.x), 2.7) + pow(abs(e.y), 2.7), 1.0 / 2.7);
	return r;
}

float petal(float ang, float r) {
	float s = (ang / 6.2831853 + 0.5) * PETALS;
	float dd = abs(fract(s) - 0.5) * 2.0;
	return 0.150 * petal_k * (1.0 - dd) * (1.0 - dd) / (1.0 + 3.0 * dd) * (1.0 + 0.10 * sin(t * 0.9 + floor(s) * 1.7));
}

vec3 paint(vec2 g, float lod) { return textureLod(full, clamp((g - cam.xy) / cam.zw, 0.001, 0.999), lod).rgb; }
vec2 fold(vec2 g) { vec2 u = (g - cam.xy) / cam.zw; u = 1.0 - abs(mod(u, 2.0) - 1.0); return u * cam.zw + cam.xy; }

void fragment() {
	vec2 p = UV * size - origin;
	vec2 c = mix(at, centre, sm(drops.y));
	vec2 q = p - c;
	vec2 half_now = mix(vec2(46.0), body, sm(drops.z)) * sm(drops.x);
	vec2 e = q / max(half_now, vec2(1.0));
	float pw = mix(2.0, 2.7, sm(drops.z));
	float r = pow(pow(abs(e.x), pw) + pow(abs(e.y), pw), 1.0 / pw);
	float ang = atan(q.x, -q.y);
	float swim = 0.012 * sin(ang * 3.0 + t * 0.8) + 0.010 * sin(ang * 5.0 - t * 1.1);
	float rp = r - petal(ang, r) * smoothstep(0.80, 1.0, r) * (1.0 - smoothstep(1.05, 1.75, r)) + swim * petal_k;
	float px_r = min(half_now.x, half_now.y);                         // px in a unit of r, about

	// --- the picture round the drop, last stroke undone first ---
	vec2 g = p;
	for (int i = 3; i >= 0; i--) {                                     // strokes of the finger
		vec2 dv = stroke[i].zw;
		float l = length(dv);
		if (l > 0.5) {
			vec2 dir = dv / l;
			float dd = abs(dot(g - stroke[i].xy, vec2(-dir.y, dir.x)));
			float along = dot(g - stroke[i].xy, dir);
			g -= dir * min(l, 150.0) * 26.0 / (dd + 26.0) * smoothstep(-160.0, 0.0, along) * (1.0 - smoothstep(l, l + 220.0, along));
		}
	}
	if (rp > 1.0 && drops.x > 0.0) {
		// what the drop moved aside goes back to where it was: r' = sqrt(r^2 - 1)
		float back = sqrt(max(rp * rp - 1.0, 0.0)) / r;
		g = c + (g - c) * mix(1.0, back, smoothstep(0.0, 0.2, drops.x));
	}
	float wob = sin(t * 0.35) * 6.0;
	g.x += sin(g.y * 0.0105 + 0.7 + t * 0.10) * 40.0 * curl_k;
	g = comb(g, vec2(0.0, 1.0), 104.0, 12.0, 215.0 * comb_k + wob * comb_k, 17.0);
	g = comb(g, vec2(1.0, 0.0), 236.0, 40.0, -250.0 * curl_k, 46.0);
	g = comb(g, normalize(vec2(-0.16, 1.0)), 262.0, 60.0, 250.0 * comb_k, 58.0);
	g = fold(g);
	float k = clamp(comb_k, 0.0, 1.0);
	vec3 col = mix(paint(g, 0.0), paint(g, 1.6 + 1.6 * flat_k), smoothstep(0.02, 0.35, k));
	if (flat_k > 0.0) {
		// flat inks: the tone goes in steps, each colour a little richer, a pen line where one ink meets the next
		vec3 soft = paint(g, 3.2);
		float l = dot(soft, vec3(0.299, 0.587, 0.114));
		float st = floor(l * 7.0);
		vec3 hue = soft / max(l, 0.04);
		vec3 ink = hue * mix(0.10, 0.92, (st + 0.5) / 6.4);
		ink = mix(vec3(dot(ink, vec3(0.333))), ink, 1.45);
		float edge = abs(fract(l * 7.0) - 0.5) * 2.0;                   // 1 on the border of two steps
		float w = fwidth(l * 7.0);
		float ln = smoothstep(1.0 - w * 2.6, 1.0 - w * 0.7, edge) * smoothstep(0.85, 0.22, w);
		ink = mix(ink, pen.rgb, ln * 0.80);
		// engraved lines in the darker half of each feather
		float hv = fract((g.x * 0.55 + g.y) / 9.0);
		float hw = clamp((0.42 - l) * 0.9, 0.0, 0.34);
		float hf = fwidth((g.x * 0.55 + g.y) / 9.0);
		ink = mix(ink, pen.rgb, smoothstep(hw + hf, hw - hf, abs(hv - 0.5)) * smoothstep(0.45, 0.12, hf) * step(0.02, hw) * 0.55);
		col = mix(col, clamp(ink, 0.0, 1.0), flat_k);
	}

	// --- rings of the rim and the drop ---
	if (drops.x > 0.0) {
		float aa = fwidth(rp) * 1.1 + 0.0006;
		float w = drops.w;
		vec3 rc[4] = { rim_c.rgb, rim_b.rgb, rim_a.rgb, night_ink.rgb };
		float rr[4] = { 1.0, 1.0 - 0.030 * w, 1.0 - 0.066 * w, 1.0 - 0.098 * w };
		for (int i = 0; i < 4; i++) {
			col = mix(col, rc[i], smoothstep(rr[i] + aa, rr[i] - aa, rp));
			float lw = 1.7 / max(px_r, 1.0);
			col = mix(col, pen.rgb, smoothstep(lw + aa, lw - aa * 0.3, abs(rp - rr[i])) * 0.9 * step(0.02, w));
		}
		float in_d = smoothstep(rr[3], rr[3] - 0.02, rp);
		// suminagashi: rings of thinner ink that float on the dark one and drift
		vec2 sw = q + (nz(q / 760.0 + t * 0.004).rg - 0.5) * 300.0 + (nz(q / 260.0 - t * 0.006).gb - 0.5) * 60.0;
		float rg = length(sw * vec2(1.0, 0.78) + vec2(60.0, 90.0)) / 21.0 - t * 0.10;
		float rw = fwidth(rg);
		float rl = smoothstep(0.10 + rw, 0.10 - rw, abs(fract(rg) - 0.5)) * smoothstep(0.35, 0.60, nz(sw / 330.0 + 0.4).b);
		vec3 dk = night_ink.rgb * (0.86 + 0.30 * nz(sw / 700.0).r);
		dk += night_ink.rgb * rl * 0.75;
		vec2 q45 = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p / 8.0;
		float dt = length(fract(q45) - 0.5);
		float edge = smoothstep(rr[3] - 0.26, rr[3], rp);
		dk = mix(dk, rim_b.rgb * 0.62, smoothstep(0.09, -0.09, dt - 0.62 * sqrt(edge * 0.62)) * step(0.02, edge));
		col = mix(col, dk, in_d);
		// drops of the finger, one ink within another
		for (int i = 0; i < 6; i++) {
			if (blob[i].z > 0.5) {
				vec2 bq = p - blob[i].xy;
				float br = length(bq) + 5.0 * sin(atan(bq.y, bq.x) * 3.0 + float(i) + t) * smoothstep(20.0, 120.0, blob[i].z);
				float bw = blob[i].z;
				vec3 bc = blob[i].w < 0.5 ? rim_b.rgb : (blob[i].w < 1.5 ? rim_c.rgb : rim_a.rgb);
				col = mix(col, bc, smoothstep(1.2, -1.2, br - bw) * in_d * 0.95);
			}
		}
		// the ribbon of ink under the first choice and under the finger
		float yy = p.y - main_row.x - main_row.y * 0.5;
		float hw = 222.0 * smoothstep(0.35, 0.85, ink_k);
		float edge2 = 5.0 * sin(p.x * 0.021 + t * 0.7) + 3.0 * sin(p.x * 0.047 - t * 0.9);
		float rb = max(abs(p.x - 360.0) - hw + 16.0 * pow(abs(yy) / (main_row.y * 0.42), 2.0), abs(yy + edge2 * 0.6) - main_row.y * 0.40);
		col = mix(col, rim_a.rgb, smoothstep(6.0, 4.4, rb) * step(1.0, hw) * in_d);
		col = mix(col, rim_b.rgb, smoothstep(0.8, -0.8, rb) * step(1.0, hw) * in_d);
		if (touch.w > 0.0) {
			float ty = p.y - touch.x - touch.y * 0.5;
			float th = 250.0 * touch.w;
			float tb = max(abs(p.x - mix(touch.z, 360.0, touch.w)) - th + 18.0 * pow(abs(ty) / (touch.y * 0.44), 2.0), abs(ty + edge2 * 0.5) - touch.y * 0.42 * touch.w);
			col = mix(col, rim_a.rgb, smoothstep(5.6, 4.2, tb) * in_d);
			col = mix(col, rim_c.rgb, smoothstep(0.8, -0.8, tb) * in_d);
		}
		// words: ink that arrives as feathers and is combed straight
		float k2 = 1.0 - sm(ink_k);
		vec2 pw2 = comb(p, vec2(0.0, 1.0), 46.0, 9.0, 190.0 * k2, 9.0);
		pw2 = comb(pw2, vec2(1.0, 0.0), 92.0, 31.0, -160.0 * k2, 15.0);
		vec4 tx = texture(words, pw2 / vec2(720.0, 1280.0));
		float dark_on = 0.0;
		if (touch.w > 0.0) {
			dark_on = smoothstep(0.45, 0.8, touch.w) * step(abs(p.y - touch.x - touch.y * 0.5), touch.y * 0.5);
		}
		vec3 wc = mix(rim_a.rgb, night_ink.rgb, dark_on);
		col = mix(col, wc, max(tx.r, tx.g) * in_d * smoothstep(0.10, 0.60, ink_k));
		col = mix(col, rim_c.rgb, tx.b * in_d * smoothstep(0.30, 0.80, ink_k) * (1.0 - dark_on));
	}
	COLOR = vec4(col, 1.0);
}
