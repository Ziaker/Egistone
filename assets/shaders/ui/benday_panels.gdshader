shader_type canvas_item;
// Option C "Clichê": two comic-print panels (cream paper + Ben-Day halftone gradients: carnelian on top,
// lapis on the bottom) with ink + cross-hatch borders along their inner edges. They slam shut (close 0 -> 1)
// along a slightly diagonal seam, take a 2-frame cream impact burst (`impact` = 0..1, scaled by the flash
// setting) and snap open to reveal the next screen. Full-screen 720x1280 ColorRect.
uniform float close = 0.0;     // 0 open (off screen) .. 1 closed (covers everything)
uniform float impact = 0.0;    // 0..1 cream radial hatch burst (2 frames at the cut)
uniform float dir = 1.0;       // +/-1 mirrors the seam horizontally
uniform vec4 paper : source_color = vec4(0.96, 0.905, 0.80, 1.0);
uniform vec4 red : source_color = vec4(0.75, 0.24, 0.17, 1.0);
uniform vec4 blue : source_color = vec4(0.13, 0.25, 0.48, 1.0);
uniform vec4 ink : source_color = vec4(0.25, 0.14, 0.20, 1.0);
uniform vec4 gold : source_color = vec4(0.96, 0.75, 0.39, 1.0);
uniform vec4 cream : source_color = vec4(1.0, 0.97, 0.89, 1.0);
uniform float cell = 12.0;
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

vec4 panel_top(vec2 sp, float yt, float d, float aa) {
	float g = clamp(1.0 - (yt - sp.y) / 560.0, 0.0, 1.0);
	float r = 0.80 * sqrt(g);
	float m = 1.0 - smoothstep(r - aa, r + aa, d);
	vec3 col = mix(paper.rgb, red.rgb, m);
	float dy = yt - sp.y;
	float l = (sp.x + sp.y * 0.9) / 9.0;
	float fh = abs(fract(l) - 0.5);
	float aah = fwidth(l) * 1.2;
	float hatch = 1.0 - smoothstep(0.16 - aah, 0.16 + aah, fh);
	float band = (1.0 - smoothstep(36.0, 38.0, dy)) * smoothstep(6.0, 8.0, dy);
	col = mix(col, ink.rgb, hatch * band * 0.92);
	col = mix(col, ink.rgb, (1.0 - smoothstep(5.0, 6.5, dy)) * 0.95);
	col = mix(col, gold.rgb, (1.0 - smoothstep(39.5, 41.0, dy)) * smoothstep(36.0, 37.5, dy) * 0.95);
	return vec4(col, 1.0);
}

vec4 panel_bot(vec2 sp, float yb, float d, float aa) {
	float g = clamp(1.0 - (sp.y - yb) / 560.0, 0.0, 1.0);
	float r = 0.80 * sqrt(g);
	float m = 1.0 - smoothstep(r - aa, r + aa, d);
	vec3 col = mix(paper.rgb, blue.rgb, m);
	float dy = sp.y - yb;
	float l = (sp.x - sp.y * 0.9) / 9.0;
	float fh = abs(fract(l) - 0.5);
	float aah = fwidth(l) * 1.2;
	float hatch = 1.0 - smoothstep(0.16 - aah, 0.16 + aah, fh);
	float band = (1.0 - smoothstep(36.0, 38.0, dy)) * smoothstep(6.0, 8.0, dy);
	col = mix(col, ink.rgb, hatch * band * 0.92);
	col = mix(col, ink.rgb, (1.0 - smoothstep(5.0, 6.5, dy)) * 0.95);
	col = mix(col, gold.rgb, (1.0 - smoothstep(39.5, 41.0, dy)) * smoothstep(36.0, 37.5, dy) * 0.95);
	return vec4(col, 1.0);
}

void fragment() {
	if (close <= 0.001) {
		discard;
	}
	vec2 sp = lp;
	if (dir < 0.0) {
		sp.x = 720.0 - sp.x;
	}
	float seam = 640.0 - 0.11 * (sp.x - 360.0);
	float yt = mix(-90.0, seam + 30.0, close);
	float yb = mix(1370.0, seam - 30.0, close);
	bool in_top = sp.y <= yt;
	bool in_bot = sp.y >= yb;
	if (!in_top && !in_bot) {
		discard;
	}
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * sp / cell;
	vec2 f = fract(q) - 0.5;
	float d = length(f);
	float aa = fwidth(d) * 1.25;
	vec4 col = vec4(0.0);
	if (in_bot) {
		col = panel_bot(sp, yb, d, aa);
	}
	if (in_top) {
		col = panel_top(sp, yt, d, aa);
	}
	if (impact > 0.001) {
		vec2 c = sp - vec2(360.0, 640.0);
		float rad = length(c);
		float ang = atan(c.y, c.x);
		float u = (ang + 3.14159265) / 6.2831853 * 30.0;
		float spoke = floor(u);
		float dsp = abs(fract(u) - 0.5);
		float fuw = fwidth(u);
		float line = 1.0 - smoothstep(0.17 - fuw, 0.17 + fuw, dsp);
		float rmax = 700.0;
		if (mod(spoke, 2.0) < 0.5) {
			rmax = 380.0;
		}
		float ray = line * (1.0 - smoothstep(rmax - 24.0, rmax, rad)) * smoothstep(46.0, 74.0, rad);
		col.rgb = mix(col.rgb, cream.rgb, clamp(ray * impact, 0.0, 1.0));
	}
	COLOR = col;
}
