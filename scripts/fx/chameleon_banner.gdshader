shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The ribbon of the chameleon wave: a strip of skin made only of overlapping scales, so its edge is the edge of the scales. They
// open one after another from the left, a wave turns them from moss green to violet, and they fall off at the end.

uniform vec2 px = vec2(800.0, 260.0);   // size of the picture on screen
uniform float t = 0.0;
uniform float still = 0.0;              // 1 with "reduce motion": no wave, no fall
const vec2 CELL = vec2(58.0, 33.0);     // width of a scale, height of a row
const float LEN = 74.0;                 // length of a scale
const float FIRST = 62.0;               // y of the root of the first row
const float ROWS = 4.0;
const vec3 MOSS = vec3(0.372, 0.500, 0.230);
const vec3 VIOLET = vec3(0.435, 0.290, 0.612);
const vec3 INK = vec3(0.110, 0.095, 0.130);

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p) + 64) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 15u;
	n *= 2246822519u;
	n ^= n >> 13u;
	return float(n & 0xFFFFFFu) / 16777215.0;
}

// The scale of row j, column i as it hangs now. Returns (distance inside its tip, how open it is, colour 0 moss .. 1 violet,
// half width used); x < 0 outside.
// `rest` = the same distance with the scale closed: where the skin under it shows while it turns.
vec4 scale_at(vec2 p, float j, float i, float odd, out vec2 uv, out float rest) {
	rest = -99.0;
	float h = hash(vec2(i, j));
	vec2 root = vec2((i + 0.5 - odd) * CELL.x, FIRST + j * CELL.y + (j < 0.5 ? (h - 0.5) * 13.0 : 0.0));   // the back is uneven
	uv = vec2(9.0);
	// torn ends: each row starts and stops at its own scale
	float ends = 14.0 + 46.0 * hash(vec2(j, 7.0));
	float ende = px.x - 14.0 - 46.0 * hash(vec2(j, 13.0));
	if (j < 0.0 || j > ROWS - 0.5 || root.x < ends || root.x > ende) { return vec4(-99.0, 0.0, 0.0, 0.0); }
	float way = root.x / px.x;
	float born = clamp((t - way * 0.26 - h * 0.06) / 0.20, 0.0, 1.0);          // unrolls from the left
	if (born <= 0.0) { return vec4(-99.0, 0.0, 0.0, 0.0); }
	float over = 1.0 + 0.22 * sin(born * 3.14159) * (1.0 - still);
	float turn = clamp((t - 0.46 - way * 0.62 - j * 0.045 - h * 0.05) / 0.34, 0.0, 1.0);
	float wind = (1.0 - still) * 0.06 * sin(t * 5.0 - way * 9.0 + j * 0.8);
	float off = (1.0 - still) * max(0.0, t - 1.62 - way * 0.26 - h * 0.12);    // falls
	float size = born * over;
	p.y -= off * off * 1500.0;
	p.x -= off * (h - 0.5) * 190.0;
	vec2 d = p - root;
	float a = off * (h - 0.5) * 7.0;
	d = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * d;
	float flip = abs(cos(turn * 3.14159)) * (1.0 + wind);
	float u = d.x / CELL.x * 2.0 / max(0.05, min(1.0, 0.55 + 0.45 * size));
	float au = abs(u);
	uv = vec2(u, d.y / LEN);
	if (d.y < 0.0 || au >= 1.0) { return vec4(-99.0, 0.0, 0.0, 0.0); }
	float cap = max(0.0, 1.0 - d.y / (LEN * 0.27));   // a scale is round at the root too: the upper edge of the strip is a row of them
	if (au > sqrt(max(0.0, 1.0 - cap * cap))) { return vec4(-99.0, 0.0, 0.0, 0.0); }
	float tip = au * au * 0.72 + pow(au, 6.0) * 0.4;
	float full = (LEN * (1.0 + (h - 0.5) * 0.10) - tip * CELL.x * 0.60) * size;
	float len = full * flip;
	rest = full - d.y;
	return vec4(len - d.y, sin(turn * 3.14159), step(0.5, turn), h);
}

void fragment() {
	vec2 p = UV * px;
	float shadow = 0.0;
	vec4 out_c = vec4(0.0);
	float under = 0.0;
	float gone = max(0.0, t - 1.62) * (1.0 - still);
	float top = floor((p.y - FIRST) / CELL.y);
	// the upper row lies over the lower one; once they fall, look at every row
	for (float j = 0.0; j < ROWS; j += 1.0) {
		if (gone <= 0.0 && (j > top || j < top - 2.5)) { continue; }
		float odd = mod(j, 2.0) * 0.5;
		float ci = floor(p.x / CELL.x + odd);
		for (float k = -1.0; k <= 1.0; k += 1.0) {
			if (gone <= 0.0 && k != 0.0) { continue; }
			vec2 uv;
			float rest;
			vec4 s = scale_at(p, j, ci + k, odd, uv, rest);
			under = max(under, smoothstep(0.0, 3.0, rest));
			if (s.x < -90.0) { continue; }
			float w = 0.9;
			if (s.x < -w) {
				shadow = max(shadow, 1.0 - smoothstep(0.0, 13.0 + 12.0 * s.y, -s.x));
				continue;
			}
			float au = abs(uv.x);
			vec3 base = mix(MOSS, VIOLET, s.z);
			base *= 0.74 + 0.46 * s.w;
			base = mix(base, base * vec3(1.18, 1.05, 0.70), (1.0 - s.z) * s.w * 0.7);
			// lit from above: the belly of the scale catches the light, the lip is pale, the shaft and barbs are carved
			float belly = clamp(1.0 - au * au, 0.0, 1.0);
			float lit = 0.52 + 0.50 * belly * smoothstep(0.05, 0.75, uv.y) + 0.55 * s.y;
			vec3 c = base * lit;
			float drop = uv.y * LEN;
			// skin, not a leaf: small round grains over the belly and a soft keel that catches the light on one side
			vec2 gr = vec2(uv.x * CELL.x * 0.5, drop) / 7.5;
			gr.x += mod(floor(gr.y), 2.0) * 0.5;
			float grain = 1.0 - smoothstep(0.20, 0.52, length(fract(gr) - 0.5));
			c *= 0.90 + 0.20 * grain * smoothstep(0.95, 0.55, au);
			c *= 1.0 + 0.16 * smoothstep(0.30, 0.0, abs(uv.x + 0.16)) - 0.20 * smoothstep(0.30, 0.0, abs(uv.x - 0.14));
			c = mix(c, base * 1.25 + vec3(0.34, 0.33, 0.26), (1.0 - smoothstep(1.2, 4.2, abs(s.x - 5.0))) * (0.55 + 0.4 * s.y));
			c = mix(INK, c, smoothstep(1.2, 3.2, s.x) * (1.0 - smoothstep(0.93, 1.0, au) * 0.8));   // Moebius line around each scale
			c = mix(c, INK * 0.6, shadow * 0.62 * (1.0 - gone));
			float a = smoothstep(-w, w, s.x);
			out_c = vec4(c * a, a);
			break;
		}
		if (out_c.a > 0.5) { break; }
	}
	// the bare skin under the scales, so the words never float over the landscape
	vec3 skin = mix(vec3(0.150, 0.155, 0.110), vec3(0.060, 0.050, 0.075), shadow);
	out_c += vec4(skin * under, under) * (1.0 - out_c.a);
	float sh = shadow * 0.45 * (1.0 - out_c.a);
	COLOR = vec4(out_c.rgb + vec3(0.03, 0.02, 0.05) * sh, out_c.a + sh);
}
