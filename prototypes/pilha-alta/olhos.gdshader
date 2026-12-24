shader_type canvas_item;
// One eye of the coffin of Khnumnakht (MET 15.2.2) opening in the stone of a pillar. The stone is the pillar's own, read from the screen and
// folded back by the lids, so it works on any pillar. All lengths in px of the 720-wide screen; the pictures hold half the photograph.
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D curves : repeat_disable, filter_linear;          // r edge of the white above, g below, b top of the kohl, a inside
uniform sampler2D paint_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D brow_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D kohl_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D white_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D iris_t : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 box = vec2(116.0, 260.0);
uniform vec2 org = vec2(0.0);              // where the picture starts, in the box
uniform float k = 0.45;                    // px of the screen for each px of the picture
uniform vec2 tex = vec2(434.0, 388.0);
uniform vec2 rest = vec2(282.0, 136.0);    // centre of the iris in the picture
uniform vec2 corner = vec2(136.0, 375.0);  // the two corners of the eye in the picture
uniform float iris_r = 46.0;
uniform float bar_x = 60.0;                // middle of the falcon mark, where the sand falls
uniform float inner = 1.0;                 // the side of the tower: 1 right, -1 left
uniform float open = 0.0;                  // 0 shut, 1 as painted, 1.3 in fright
uniform float drawn = 0.0;                 // the line of kohl appears
uniform float marks = 0.0;                 // brow and falcon marks appear
uniform vec2 brow = vec2(0.0);             // how much the brow lifts at the inner and at the outer end
uniform vec2 gaze = vec2(0.0);
uniform float pupil = 0.4;
uniform float fire = 0.0;
uniform float shine = 0.0;                 // eyes that shine in the dark
uniform float fall_len = 110.0;             // how far the sand falls below the mark
uniform float worn = 0.0;                  // the rings of the Djed go past the box: there the paint wears off before its edge
uniform float tears = 0.0;                 // 0 dry, 1 the sand has reached the end of the marks
uniform float wave = 0.0;                  // the stone around ripples
uniform float t = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 sand : source_color = vec3(0.96, 0.78, 0.50);
const vec3 INK = vec3(0.075, 0.066, 0.075);

float shown(float amount, float g) {       // paint that comes through the grain of the stone
	return smoothstep(0.0, 0.16, amount * 1.16 - g);
}

vec3 ember(float x) {
	vec3 c = mix(vec3(0.10, 0.03, 0.02), vec3(0.72, 0.16, 0.05), smoothstep(0.0, 0.38, x));
	c = mix(c, vec3(1.0, 0.55, 0.12), smoothstep(0.32, 0.68, x));
	return mix(c, vec3(1.0, 0.93, 0.62), smoothstep(0.66, 1.0, x));
}

void fragment() {
	vec2 p = UV * box;
	vec2 size = tex * k;
	vec2 uv = (p - org) / size;
	vec4 cv = texture(curves, vec2(uv.x, 0.5));
	float in_x = smoothstep(corner.x, corner.x + 6.0, uv.x * tex.x) * (1.0 - smoothstep(corner.y - 6.0, corner.y, uv.x * tex.x));
	float up = org.y + cv.r * size.y;
	float low = org.y + cv.g * size.y;
	float top = org.y + cv.b * size.y;
	float o = open * in_x;
	float lid = low - (low - up) * open;                              // edge of the moving lid
	float band = max(0.0, up - top);
	float lid_top = lid - band;
	vec2 eye = org + rest * k;
	float g = texture(grain, p / 170.0).r;
	float g2 = texture(grain, p / 61.0 + 0.37).r;

	// the pillar's own stone: pushed up by the lid, and rippling around the eye when it is wide open
	float hold = min(top, lid_top) - 30.0;
	float src = p.y;
	if (p.y > hold && p.y < lid_top)
		src = hold + (p.y - hold) * (low - band - hold) / max(1.0, lid_top - hold);
	vec2 from = vec2(p.x, mix(p.y, src, in_x));
	vec2 d0 = p - eye;
	float rr = length(d0 * vec2(1.0, 1.35));
	float ring = sin(rr * 0.42 - t * 9.0);
	from += normalize(d0 + 0.001) * ring * wave * 2.6 * smoothstep(24.0, 50.0, rr) * (1.0 - smoothstep(70.0, 150.0, rr));
	vec2 step_uv = SCREEN_PIXEL_SIZE / vec2(max(1e-4, abs(dFdx(p.x))), max(1e-4, abs(dFdy(p.y))));
	vec3 c = texture(scr, SCREEN_UV + (from - p) * step_uv).rgb;
	float stone = clamp(dot(c, vec3(0.3, 0.55, 0.15)) * 1.9, 0.45, 1.25);

	// carved form: the ball of the eye swells under the lids, light from above, shade in engraver's strokes that thin out and break up
	float xk = clamp((uv.x * tex.x - corner.x) / (corner.y - corner.x), 0.0, 1.0);
	float arch = pow(max(0.0, sin(PI * xk)), 0.6);
	float form = smoothstep(0.0, 0.25, drawn);
	float a = lid_top - p.y;                                           // height above the lid
	float crease = 3.5 + 8.0 * arch * clamp(open, 0.25, 1.1);
	vec2 e = d0 / vec2(66.0, 36.0);
	float dome = clamp(1.0 - dot(e, e), 0.0, 1.0);
	c *= 1.0 + form * dome * (0.34 * smoothstep(8.0, -22.0, d0.y) - 0.30 * smoothstep(0.0, 26.0, d0.y));
	float bent = p.x * 0.9 - (p.y + 0.012 * d0.x * d0.x) * 0.62 * inner;
	float strokes = abs(fract(bent / 3.7) - 0.5) * 2.0;
	float aa = 0.55;
	float broken = 0.55 + 0.75 * g2;
	float sh = arch * smoothstep(crease, crease + 1.5, a) * (1.0 - smoothstep(crease + 1.0, crease + 12.0 * broken, a));
	float below = p.y - (low + band * 0.9);
	sh = max(sh, arch * 0.62 * smoothstep(0.0, 2.0, below) * (1.0 - smoothstep(1.0, 11.0 * broken, below)));
	sh *= form;
	c = mix(c, c * vec3(0.52, 0.36, 0.44), sh * 0.62);
	c = mix(c, vec3(0.17, 0.07, 0.11), (1.0 - smoothstep(sh * 0.70 - aa, sh * 0.70 + aa, strokes)) * smoothstep(0.04, 0.2, sh) * 0.66);
	float line = 0.35 + 1.2 * g2 * arch;
	c = mix(c, INK, form * arch * (1.0 - smoothstep(line, line + 1.0, abs(a - crease))) * 0.85);

	// the ball of the eye, a little under the paint on both sides
	float shut = smoothstep(0.02, 0.05, open) * step(0.5, cv.a);
	float ball = smoothstep(lid - 1.9, lid - 0.9, p.y) * (1.0 - smoothstep(low + 0.9, low + 1.9, p.y)) * shut;
	float glow = 0.0;
	if (ball > 0.0) {
		float wide = max(1.0, open);
		vec2 wuv = vec2(uv.x, (low - (low - p.y) / wide - org.y) / size.y);
		vec3 w = texture(white_t, wuv).rgb * (0.94 + 0.12 * g2);
		vec2 q = (p - eye - gaze) / (iris_r * k);
		float dq = length(q);
		float aq = fwidth(dq);
		vec3 ir = texture(iris_t, q * 0.47 + 0.5).rgb;
		float il = dot(ir, vec3(0.4, 0.45, 0.15));
		ir = mix(ir * 1.15, INK, smoothstep(0.80, 0.98, dq) * 0.75);
		float ang = atan(q.y, q.x);
		float ray = texture(grain, vec2(ang * 0.955, dq * 0.22 - t * 0.10)).r;
		float rings = 0.5 + 0.5 * sin(dq * 17.0 + ray * 2.2 + t * 8.0);              // rings that fall into the pupil
		float fibre = abs(fract(ang * 7.0 + ray * 1.4) - 0.5) * 2.0;
		float heat = (0.20 + il * 0.9 + rings * 0.62 + fibre * 0.16) * (1.18 - 0.62 * dq);
		vec3 em = ember(clamp(heat, 0.0, 1.0));
		em = mix(em, vec3(0.20, 0.03, 0.03), smoothstep(0.84, 0.97, dq));
		vec3 cat = mix(ir, mix(vec3(0.62, 0.20, 0.05), vec3(1.0, 0.72, 0.30), smoothstep(0.35, 0.95, il * 1.6 + fibre * 0.22)) * (1.12 - 0.5 * dq), 0.85);
		ir = mix(ir, cat, shine * (1.0 - smoothstep(0.80, 0.98, dq)));
		ir = mix(ir, em, fire);
		glow = max(fire, shine * 0.9) * (1.0 - smoothstep(0.9, 1.0, dq));
		ir = mix(INK * 0.6, ir, smoothstep(pupil - aq, pupil + aq, dq));
		// a glint, as on the obsidian of the inlaid eyes
		vec2 gl = q - vec2(-0.34, -0.36);
		ir = mix(ir, vec3(1.0, 0.95, 0.86), (1.0 - smoothstep(0.10, 0.10 + aq * 1.5, length(gl * vec2(1.0, 1.35)))) * 0.92);
		w = mix(w, INK, (1.0 - smoothstep(0.0, 0.16, dq - 1.0)) * 0.30);
		w = mix(w, w * vec3(1.0, 0.72, 0.52), fire * 0.55 * (1.0 - smoothstep(1.0, 2.1, dq)));
		w = mix(w, ir, 1.0 - smoothstep(1.0 - aq, 1.0 + aq, dq));
		// shade of the lid, in dots like the red ones of the painter
		float under = clamp(1.0 - (p.y - lid) / (7.0 + 5.0 * arch), 0.0, 1.0);
		vec2 h = fract(mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p / 3.1) - 0.5;
		float dots = 1.0 - smoothstep(under * 0.72 - 0.10, under * 0.72 + 0.10, length(h));
		w = mix(w, w * vec3(0.50, 0.36, 0.42), under * 0.55);
		w = mix(w, INK, dots * under * 0.55);
		c = mix(c, w, ball);
	}

	// paint on the stone: brow, tail and falcon marks, and the lower line of kohl
	float lift = mix(brow.y, brow.x, inner > 0.0 ? smoothstep(0.35, 1.0, uv.x) : smoothstep(0.65, 0.0, uv.x));
	vec4 bw = texture(brow_t, (p + vec2(0.0, lift) - org) / size);
	float far = clamp(abs(p.x - eye.x) / 110.0 + (p.y - eye.y) / 260.0, 0.0, 1.0);
	float show_m = shown(marks * 1.7 - far * 0.7, g2);
	bw.a *= show_m * step(uv.x, 1.0) * step(0.0, uv.x);
	c = mix(c, bw.rgb * mix(1.0, stone, 0.35), bw.a);
	vec4 pt = texture(paint_t, uv) * step(uv.x, 1.0) * step(0.0, uv.x) * step(uv.y, 1.0) * step(0.0, uv.y);
	float thick = mix(44.0 * k, band, step(0.5, cv.a));                  // past the corners the line is the beak and the tail
	float is_line = 1.0 - smoothstep(low + thick * 0.9, low + thick * 1.2, p.y);
	float show_l = shown(drawn * 1.6 - abs(p.x - eye.x) / 95.0 * 0.6, g);
	pt.a *= mix(show_m, show_l, is_line);
	vec3 mark = pt.rgb * mix(1.0, stone, 0.35);
	// tears: the marks fill with running sand, from the lid down, and it goes on falling along the pillar
	float strand = texture(grain, vec2(p.x / 58.0 + 0.11, p.y / 900.0 - t * 0.14)).r;
	float speck = texture(grain, vec2(p.x / 40.0 + 0.2, p.y / 90.0 - t * 1.25)).r;
	float body = smoothstep(0.15, 0.24, dot(pt.rgb, vec3(0.3, 0.55, 0.15))) * (1.0 - is_line) * step(0.5, cv.a);
	float front = low + 6.0 + tears * (org.y + size.y - low);
	float wet = body * step(0.01, tears) * smoothstep(front + 14.0 * strand, front - 4.0 + 14.0 * strand, p.y);
	float v = strand * 0.62 + speck * 0.68;
	vec3 flow = mix(vec3(0.74, 0.43, 0.20), sand, smoothstep(0.30, 0.62, v));
	flow = mix(flow, vec3(1.0, 0.92, 0.70), smoothstep(0.72, 0.95, v));
	flow *= mix(vec3(1.0), tint, 0.45) / max(tint, vec3(0.05));            // the sand keeps some of the light of the fire at night
	mark = mix(mark, flow, wet);
	c = mix(c, mark, pt.a);
	float fall = p.y - (org.y + size.y * 0.965);
	float half_w = 9.5 + fall * 0.05;
	float in_fall = (1.0 - smoothstep(half_w * 0.55, half_w, abs(p.x - bar_x) + (strand - 0.5) * 7.0)) * smoothstep(0.0, 3.0, fall);
	in_fall *= smoothstep(0.30, 0.42, v - fall / 260.0) * smoothstep(0.86, 1.0, tears) * (1.0 - smoothstep(fall_len * 0.55, fall_len, fall));
	c = mix(c, flow, in_fall);
	// the upper line of kohl, carried by the lid
	vec4 kh = texture(kohl_t, vec2(uv.x, (p.y + up - lid - org.y) / size.y));
	kh.a *= step(0.5, cv.a);
	kh.a *= show_l;
	c = mix(c, kh.rgb, kh.a);
	// the night falls on the paint as it does on the stone, but not on the fire
	float mine = max(max(ball * (1.0 - glow), kh.a), max(max(pt.a, bw.a), in_fall));
	c = mix(c, c * tint, mine * (1.0 - glow * (1.0 - kh.a)));
	c += vec3(1.0, 0.42, 0.12) * fire * 0.17 * (1.0 - smoothstep(20.0, 82.0, rr)) * (1.0 - ball) * (0.8 + 0.2 * ring);
	float rim = inner > 0.0 ? box.x - p.x : p.x;                         // from the edge on the side of the tower
	COLOR = vec4(c, mix(1.0, smoothstep(0.0, 2.0, rim - 1.0 - 11.0 * g2), worn));
}
