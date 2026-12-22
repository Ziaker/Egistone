shader_type canvas_item;
render_mode unshaded;
// Pylon: a temple doorway comes out of the masonry and its two stone leaves slide apart. Behind them, the blue ceiling with
// gold stars of the royal tombs, and the name in gold lit from inside. The leaves close at the end.
#include "wall_common.gdshaderinc"

const float CORNICE = 21.0;
const float JAMB = 10.0;

void fragment() {
	vec2 px = UV * size;
	vec3 rock = texture(screen_tex, SCREEN_UV).rgb;
	vec3 own = vec3(0.0);
	for (int k = 0; k < 8; k++) {
		float a = float(k) * 2.399963;
		own += texture(screen_tex, SCREEN_UV + vec2(cos(a), sin(a)) * (8.0 + 4.0 * float(k)) * SCREEN_PIXEL_SIZE).rgb;
	}
	own = mix(own / 8.0, vec3(0.82, 0.45, 0.30), 0.35);
	float grit = 0.90 + 0.14 * vn(px * vec2(0.35, 0.8)) + 0.08 * vn(px * 1.3);

	float built = smoothstep(0.0, 0.26, carve) * (1.0 - smoothstep(0.80, 1.0, heal));      // the frame stands out first, goes last
	float slide = smoothstep(0.24, 1.0, carve) * (1.0 - smoothstep(0.0, 0.72, heal));

	// frame: flared cavetto cornice with painted leaves, a torus under it, plain jambs, a threshold
	vec2 in0 = vec2(JAMB, CORNICE + 7.0), in1 = size - vec2(JAMB, 9.0);
	float cx = abs(px.x - size.x * 0.5);
	float flare = 5.0 * smoothstep(CORNICE, 2.0, px.y);
	float frame = step(cx, size.x * 0.5 - 5.5 + flare) * step(1.0, px.y) * step(px.y, size.y - 2.0);
	vec3 col = own * grit;
	if (px.y < CORNICE) {
		float leaf = fract(px.x / 9.0);
		float id = mod(floor(px.x / 9.0), 3.0);
		vec3 c = id < 0.5 ? vec3(0.72, 0.21, 0.13) : (id < 1.5 ? vec3(0.13, 0.34, 0.50) : vec3(0.88, 0.62, 0.22));
		c = mix(vec3(0.96, 0.88, 0.70), c, smoothstep(0.06, 0.16, leaf) * smoothstep(0.98, 0.88, leaf));
		float roll = px.y / CORNICE;
		col = c * mix(1.12, 0.52, roll * roll) * grit;                          // it leans out: light on the lip, shade underneath
		col = px.y < 4.0 ? own * 1.22 * grit : col;
	} else if (px.y < CORNICE + 6.0) {
		float r = (px.y - CORNICE) / 6.0;
		col = vec3(0.90, 0.66, 0.30) * (0.55 + 0.75 * sin(3.1416 * clamp(r + 0.12, 0.0, 1.0))) * (0.82 + 0.18 * step(0.5, fract((px.x + px.y) / 7.0)));
	} else {
		float edge = cx - (size.x * 0.5 - JAMB);
		col *= 0.88 + 0.26 * smoothstep(5.0, 0.0, abs(edge - 5.0));
		col *= mix(0.55, 1.0, smoothstep(0.0, 9.0, px.y - CORNICE - 6.0));      // shade of the cornice
	}

	// the leaves and what they hide
	if (px.x > in0.x && px.x < in1.x && px.y > in0.y && px.y < in1.y) {
		float half_w = (in1.x - in0.x) * 0.5;
		float gap = slide * (half_w - 1.0) + 0.6 * step(0.01, slide);
		float from_mid = cx;
		if (from_mid < gap) {
			// the room behind: night blue, stars, light that rises from the floor
			vec2 m = texture(mask, UV).rg;
			vec2 up = blur(UV - vec2(1.6, 1.8) / size, 1.3 / size), dn = blur(UV + vec2(1.6, 1.8) / size, 1.3 / size);
			float light = gold * (0.86 + 0.14 * sin(t * 3.3) * sin(t * 1.9));
			vec3 room = mix(vec3(0.030, 0.055, 0.155), vec3(0.065, 0.135, 0.330), 0.35 + 0.65 * light * smoothstep(0.0, 1.0, UV.y)) * (0.85 + 0.3 * fbm(px * 0.12));
			vec2 q = px / 13.0;
			q.x += 0.5 * mod(floor(q.y), 2.0);
			vec2 f = fract(q) - 0.5;
			float an = atan(f.y, f.x);
			float star = smoothstep(0.040, 0.0, length(f) - 0.115 - 0.065 * cos(an * 5.0 + 1.57));
			star *= 0.35 + 0.65 * smoothstep(0.25, 0.8, 0.5 + 0.5 * sin(t * 2.6 + hash(floor(q)) * 40.0));
			room += vec3(0.95, 0.72, 0.28) * star * (0.20 + 0.55 * light) * (1.0 - smoothstep(0.02, 0.30, blur(UV, 5.0 / size).r));
			room += vec3(0.95, 0.48, 0.14) * light * 0.30 * exp(-(in1.y - px.y) / 26.0);
			float halo = blur(UV, 4.5 / size).r;
			room += vec3(0.90, 0.50, 0.14) * halo * light * 0.40;
			vec3 word = gild(px, clamp(m.r - up.r, 0.0, 1.0), clamp(m.r - dn.r, 0.0, 1.0)) * mix(0.30, 1.0, light);
			room = mix(room, word, m.r);
			room *= mix(0.35, 1.0, smoothstep(0.0, 8.0, gap - from_mid));          // shade of the leaf's edge
			room *= mix(0.45, 1.0, smoothstep(0.0, 8.0, px.y - in0.y));
			col = room;
		} else {
			// a leaf: the pylon's own stone, sliding into the jamb, its inner edge catching the light
			float side = sign(px.x - size.x * 0.5);
			float lx = from_mid - gap;
			col = own * 0.80 * (0.88 + 0.16 * vn(vec2((px.x - side * gap) * 0.4, px.y * 0.9)));
			col *= 1.0 - 0.45 * smoothstep(1.4, 0.0, abs(fract((px.y - in0.y) / 34.0) * 34.0 - 1.0));
			col *= 1.0 - 0.35 * smoothstep(1.3, 0.0, abs(lx - 9.0));
			col += vec3(1.0, 0.62, 0.24) * exp(-lx / 3.0) * (0.30 + 0.70 * gold) * step(0.02, slide);
			col *= mix(0.5, 1.0, smoothstep(0.0, 9.0, px.y - in0.y));
		}
	}
	COLOR = vec4(mix(rock, col, built), frame * built * show);
}
