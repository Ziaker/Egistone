// The face of a block while a spell of Set works on it. The block itself changes: its paint, its relief, its light, its shape.
//   set_mode 0  copy beat: a wave crosses the face from the struck block; the paint comes loose in grains and settles as the new symbol
//   set_mode 1  drum: the zigzag of Set's drum round the face, a ripple from the middle at every beat
//               set_look 2: a frame drum with jingles instead, for the musical blocks of look A
//   set_mode 2  rhythm: set_look 0 lights the drum face at the right moment; in set_look 1 a light opens from the middle of the face
//               and reaches the zigzag border at the right moment (the border is as wide as the time a tap counts)
//   set_mode 3  lit drum: the face stays bare hide with the symbol in ink, the border walks round; the musical blocks of look B
//   set_mode 4  waist: the block is squeezed as a talking drum (break 5, set_waist.gdshaderinc)
//   set_mode 5  hide: the face alone, a thin sheet that swells, tears in petals and curls (break 1, set_sheet.gdshader)
//   set_mode 6  strings: the face alone, frayed into strings that ring and snap (match of the musical blocks of look B)
//   set_mode 7  bare: the paint leaves in grains and the hide under it shows (break 2)
// The per-block values travel in instance uniforms that stand still on these blocks (all 16 are taken): k1 = wrap_white,
// k2 = sand_wear, k3 = -sand_film (kept at zero or below, where the sand veil never starts).
#include "res://scripts/fx/set_waist.gdshaderinc"
uniform sampler2D prev_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D prev_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D prev_fx : hint_default_black, filter_linear_mipmap_anisotropic;
uniform sampler2D zigzag_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int set_mode = 0;
uniform int set_look = 0;
uniform float march = 0.0;
varying vec3 set_nrm;
varying float set_edge;                         // sheets: 0 at a torn edge
varying float set_face;                         // sheets: below 0 the underside shows

const vec3 SKIN = vec3(0.956, 0.701, 0.434);   // #fadab0
const vec3 ZIG = vec3(0.651, 0.105, 0.044);    // #d35b3b
const vec3 TINTA = vec3(0.023, 0.007, 0.006);
const float FACE_UV = 0.725;                   // the face takes this much of the map

struct SetSkin {
	vec4 fx;
	vec3 base;
	vec3 nrm;
	vec2 tilt;
	vec3 light;
};

// The rim of the drum painted round the face, wd wide. xyz colour, w cover.
vec4 set_band(vec2 p, float walk, float wd) {
	vec2 a = abs(p);
	float m = max(a.x, a.y);
	float u = a.x > a.y ? -p.y * sign(p.x) : p.x * sign(p.y);
	float v = (0.485 - m) / wd;
	float w = fwidth(m) * 1.2;
	return vec4(texture(zigzag_tex, vec2(u * 1.25 + 0.125 + walk, 1.0 - clamp(v, 0.02, 0.98))).rgb, smoothstep(-w, w, m - 0.485 + wd) * (1.0 - smoothstep(0.49, 0.51, m)));
}

// The rim of a frame drum: dark wood with brass jingles in pairs, that flutter at the beat. xyz colour, w cover; dome = its relief.
vec4 set_jingles(vec2 p, float shake, out vec2 dome, out float brass) {
	vec2 a = abs(p);
	float m = max(a.x, a.y);
	bool side = a.x > a.y;
	float u = side ? p.y : p.x;
	float n = clamp(floor(u / 0.27 + 0.5), -1.0, 1.0);
	vec2 q = vec2(u - n * 0.27, m - 0.425);
	float turn = abs(cos(TIME * 31.0 + n * 2.1 + (side ? 1.3 : 0.0) + sign(side ? p.x : p.y)));
	q.x /= mix(1.0, 0.35 + 0.65 * turn, shake);                                // a disc that spins shows its edge
	float r = length(q);
	float w = fwidth(m) * 1.2;
	float disc = 1.0 - smoothstep(0.060 - w, 0.060 + w, r);
	float slot = 1.0 - smoothstep(0.074, 0.074 + w * 1.5, r);
	vec2 lit_d = (side ? vec2(q.y * sign(p.x), q.x) : vec2(q.x, q.y * sign(p.y))) / 0.06;
	float light = clamp(0.55 + 0.55 * dot(lit_d, vec2(-0.55, 0.83)), 0.0, 1.0);
	vec3 coppery = mix(vec3(0.50, 0.17, 0.02), vec3(1.0, 0.74, 0.27), light);
	coppery = mix(coppery, vec3(0.30, 0.09, 0.02), 1.0 - smoothstep(0.012, 0.012 + w, r));
	float grain = vnoise(vec2(u * 9.0, m * 90.0) + seed);
	vec3 wood = mix(vec3(0.075, 0.020, 0.016), vec3(0.200, 0.060, 0.040), grain);
	vec3 c = mix(mix(wood, vec3(0.018, 0.005, 0.005), slot), coppery, disc);
	c = mix(c, SKIN * 0.9, (1.0 - smoothstep(0.012, 0.012 + w, abs(m - 0.352))) * 0.85);   // the lip of the hide
	brass = disc;
	dome = lit_d * disc * 0.45;
	return vec4(c, smoothstep(-w, w, m - 0.342) * (1.0 - smoothstep(0.49, 0.51, m)));
}

#ifdef SETSHEET
// A strip of hide that rolls up: s = way along it from where it still holds, turn = angle at each unit of way.
vec2 set_roll(float s, float turn) {
	return abs(turn) < 0.01 ? vec2(s, 0.0) : vec2(sin(s * turn), 1.0 - cos(s * turn)) / turn;
}

// set_mode 5: c = middle line of the petal (xy), where it holds (z), chance (w); k1 swell, k2 tear and curl, k3 let go.
// set_mode 6: c = height of the string (x), side it holds on (y), chance (zw); k1 thinner, k2 width of the swing, k3 snapped.
float set_sheet(inout vec3 v, inout vec3 n, vec4 c) {
	float k1 = wrap_white;
	float k2 = sand_wear;
	float k3 = max(0.0, -sand_film);
	float seen = 1.0;                               // below 0: the underside of the hide shows
	if (set_mode == 5) {
		vec2 q = clamp(v.xy * 2.0, -1.0, 1.0);
		vec2 f = 1.0 - q * q;
		float dome = f.x * f.y;
		v.xy *= 1.0 + 0.26 * k1 * dome;
		v.z += 0.42 * k1 * dome;
		n = normalize(vec3(2.6 * k1 * q.x * f.y, 2.6 * k1 * q.y * f.x, 1.0));
		float s = dot(v.xy, c.xy);
		vec2 rest = v.xy - c.xy * s;
		float l = max(0.0, c.z - s);
		float turn = k2 * (2.3 + 0.9 * c.w) / c.z;
		vec2 r = set_roll(l, turn);
		float bend = l * turn;
		v.xy = rest * (1.0 - 0.25 * k2 * l / c.z) + c.xy * (max(c.z, s) - r.x);
		v.z += r.y;
		n = normalize(mix(n, vec3(c.xy * sin(bend), cos(bend)), clamp(k2 * 3.0, 0.0, 1.0)));
		vec2 mid = c.xy * c.z * 0.92;
		v.xy = mid + (v.xy - mid) * (1.0 - k3);
		v.xy += c.xy * k3 * (0.10 + 0.14 * c.w);
		v.y -= k3 * k3 * 0.30;
		v.z = 0.20 + (v.z - 0.20) * (1.0 - k3);
		seen = cos(bend);
	} else {
		float side = c.y;
		float s = 0.47 + v.x * -side;                                          // way from the edge it holds on
		float across = (v.y - c.x) * mix(1.0, 0.36, k1);
		float swing = k2 * 0.085 * cos(clamp(v.x, -0.5, 0.5) * 3.14159) * sin(TIME * (62.0 + 26.0 * c.w) + c.z * 6.28);
		float gone = clamp((k3 - c.z * 0.35) / 0.65, 0.0, 1.0);
		float turn = gone * (c.w < 0.5 ? -1.0 : 1.0) * (9.0 + 9.0 * c.z);
		vec2 r = set_roll(s, turn);
		float a = s * turn;
		float shrink = 1.0 - smoothstep(0.55, 1.0, gone);
		v.x = side * (0.47 - (r.x - sin(a) * across) * shrink);
		v.y = c.x + swing * (1.0 - gone) + (r.y + cos(a) * across) * shrink - gone * gone * 0.18;
		v.z += 0.10 * k1 + 0.05 * c.w;
		n = normalize(vec3(0.0, (v.y - c.x) * 6.0 * k1, 1.0));
	}
	return seen;
}
#endif

vec2 face_shift(vec2 uv, vec2 d) {
	return uv + vec2(d.x, -d.y) * FACE_UV;
}

SetSkin set_skin(vec2 p, vec2 uv) {
	float k1 = wrap_white;
	float k2 = sand_wear;
	float k3 = max(0.0, -sand_film);
	float front_k = smoothstep(0.45, 0.8, set_nrm.z);
	float inner = front_k * (1.0 - smoothstep(0.40, 0.50, max(abs(p.x), abs(p.y))));
	SetSkin s;
	s.tilt = vec2(0.0);
	s.light = vec3(0.0);
	if (set_mode == 0) {
		vec2 q = p - vec2(cos(k3), sin(k3)) * 1.414;
		float r = length(q);
		vec2 n = q / r;
		float d = r - mix(0.45, 2.45, k1);
		float going = smoothstep(0.0, 0.06, k1) * (1.0 - smoothstep(0.86, 1.0, k1));
		float ridge = exp(-d * d * 55.0) * going;
		float after = sin(d * 24.0) * exp(min(d, 0.0) * 1.9) * step(d, 0.0) * (1.0 - k1) * going;
		vec2 g = mat2(vec2(0.88, 0.47), vec2(-0.47, 0.88)) * p * 17.0;       // a tilted net, each grain off its knot
		g.x += 0.5 * mod(floor(g.y), 2.0);
		vec2 cell = floor(g);
		float h = ink_hash(cell, 5.0 + floor(seed));
		float jag = d + (vnoise(p * 11.0 + seed * 3.0) - 0.5) * 0.30 + (h - 0.5) * 0.20 * going;
		float turned = 1.0 - smoothstep(-0.012, 0.012, jag);
		vec2 su = face_shift(uv, n * (ridge * 0.055 + after * 0.022) * inner);
		s.fx = mix(texture(prev_fx, su), texture(fx_tex, su), turned);
		s.base = mix(texture(prev_albedo, su).rgb, texture(albedo_tex, su).rgb, turned);
		s.nrm = mix(texture(prev_normal, su).rgb, texture(normal_tex, su).rgb, turned);
		// loose paint: grains of the two colours and of bare hide jump where the wave passes
		float zone = exp(-d * d * 20.0) * going * front_k;
		vec2 gp = fract(g) - 0.5 - (vec2(ink_hash(cell, 8.0), ink_hash(cell, 9.0)) - 0.5) * 0.55;
		float size = 0.20 + 0.20 * h;
		float gl = length(gp);
		float grain = (1.0 - smoothstep(size - 0.10, size, gl)) * step(0.30, h);
		vec3 tone = h > 0.72 ? SKIN : mix(texture(prev_albedo, su).rgb, texture(albedo_tex, su).rgb, step(0.5, ink_hash(cell, 10.0))) * 1.25;
		s.base = mix(s.base, tone * (0.72 + 0.9 * (gp.y / size) * 0.4), grain * zone);
		s.base *= 1.0 - (1.0 - grain) * zone * 0.45;
		s.tilt = n * (-d * 9.0 * ridge + after * 0.55) * inner;
		s.light = SKIN * (ridge * 0.40 + grain * zone * 0.10) * front_k;
		return s;
	}
#ifdef SETSHEET
	{
		s.fx = texture(fx_tex, uv);
		s.base = texture(albedo_tex, uv).rgb;
		s.nrm = texture(normal_tex, uv).rgb;
		float fibre = vnoise(vec2(p.x + p.y, p.x - p.y) * 26.0 + seed);
		vec3 hide = SKIN * (0.62 + 0.42 * fibre);
		if (set_mode == 5) {
			float under = 1.0 - smoothstep(-0.05, 0.10, set_face);
			s.base = mix(s.base, hide, under);
			s.fx.rg *= 1.0 - under;
			float torn = smoothstep(0.0, 0.10, k2);
			s.base = mix(s.base, SKIN, (1.0 - smoothstep(0.05, 0.09, set_edge)) * torn * (1.0 - under));     // the thickness of the hide
			s.base = mix(s.base, TINTA, (1.0 - smoothstep(0.010, 0.022, set_edge)) * torn);
			s.light = s.base * (0.10 + 0.22 * k1 * (1.0 - k2)) * smoothstep(0.0, 0.2, k1 + k2);
		} else {
			s.base = mix(s.base, hide * 1.15, 0.55 * k1 * (1.0 - s.fx.r));
			s.base = mix(s.base, TINTA, (1.0 - smoothstep(0.10, 0.22, set_edge)) * k1);
			s.fx.rg *= 1.0 - k1;
			s.light = s.base * 0.30 * k1;
		}
		return s;
	}
#endif
	if (set_mode == 4) {
		float rim = smoothstep(-0.006, 0.006, abs(p.y) - 0.335) * k2 * smoothstep(0.2, 0.5, set_nrm.z);
		s.fx = texture(fx_tex, uv);
		s.base = texture(albedo_tex, uv).rgb;
		s.nrm = texture(normal_tex, uv).rgb;
		// the cords of the drum, tied from one rim to the other; the symbol stays over them
		float cord = abs(abs(fract(p.x * 3.0 + 0.5) - 0.5) * 2.0 - clamp(p.y / 0.67 + 0.5, 0.0, 1.0));
		float on = (1.0 - smoothstep(0.045, 0.085, cord)) * front_k * k2 * (1.0 - smoothstep(0.3, 0.6, s.fx.r));
		s.base = mix(s.base, SKIN * 0.95, on);
		s.base = mix(s.base, texture(zigzag_tex, vec2(p.x * 1.25 + 0.125, 1.0 - clamp((0.485 - abs(p.y)) / 0.15, 0.02, 0.98))).rgb, rim);
		s.nrm = mix(s.nrm, vec3(0.5, 0.5, 1.0), rim);
		s.fx.rg *= 1.0 - rim;
		s.light = s.base * (0.12 * k2 + 0.20 * rim);
		return s;
	}
	if (set_mode == 7) {
		vec2 g = mat2(vec2(0.88, 0.47), vec2(-0.47, 0.88)) * p * 15.0;
		float h = ink_hash(floor(g), 5.0 + floor(seed));
		float bare = smoothstep(-0.10, 0.0, k1 * 1.12 - h) * front_k;
		s.fx = texture(fx_tex, uv);
		vec3 hide = SKIN * vec3(0.72, 0.68, 0.62) * (0.84 + 0.24 * vnoise(p * 9.0 + seed)) * (1.0 - 0.30 * smoothstep(0.25, 0.42, length(p)));
		s.base = mix(texture(albedo_tex, uv).rgb, hide, bare);
		s.nrm = mix(texture(normal_tex, uv).rgb, vec3(0.5, 0.5, 1.0), bare);
		vec4 b = set_band(p, 0.0, 0.088);
		float on = b.a * k2 * front_k;
		s.base = mix(s.base, b.rgb, on);
		s.fx.rg *= 1.0 - max(on, bare);
		s.light = s.base * max(on, bare) * 0.05;
		return s;
	}
	// drum faces: a ripple leaves the middle (k3 = how far it went, 0..1)
	float r = length(p);
	vec2 n = p / max(r, 0.001);
	float d = r - k3 * 0.80;
	float ridge = exp(-d * d * 420.0);
	float after = sin(d * 34.0) * exp(min(d, 0.0) * 3.0) * step(d, 0.0);
	float power = set_mode == 1 || set_mode == 3 ? k1 * smoothstep(0.10, 0.24, k3) : 0.0;
	vec2 su = face_shift(uv, n * (ridge * 0.030 + after * 0.012) * power * inner);
	s.fx = texture(fx_tex, su);
	s.base = texture(albedo_tex, su).rgb;
	s.nrm = texture(normal_tex, su).rgb;
	if (set_mode == 1 && set_look == 2) {
		vec2 dome;
		float brass;
		vec4 b = set_jingles(p, clamp(k1 * 1.6, 0.0, 1.0), dome, brass);
		float on = b.a * front_k * k2;
		s.base = mix(s.base, b.rgb, on);
		s.nrm = mix(s.nrm, vec3(0.5, 0.5, 1.0), on);
		s.fx.r *= 1.0 - on;
		s.tilt = mix(n * (-d * 26.0 * ridge + after * 0.45) * power * inner, dome, on);
		s.light = b.rgb * on * brass * (0.30 + 1.0 * k1) + s.base * (1.0 - on) * front_k * 0.22 * k1;
		return s;
	}
	const vec3 LUM = vec3(0.30, 0.59, 0.11);
	float gl = smoothstep(0.35, 0.65, s.fx.r);
	// the face as a lit hide: the symbol takes the darker of its two colours, so it stays readable
	vec3 swap_c = mix(SKIN, mix(own_color * 0.55, s.base * 0.8, step(dot(s.base, LUM), dot(own_color, LUM) * 0.75)), gl);
	if (set_mode == 1) {
		// k2 = how much of the border is drawn, clockwise from the top: it writes itself when the spell comes and runs out with it
		vec4 b = set_band(p, 0.0, 0.088);
		float way = fract(atan(p.x, p.y) / 6.28318);
		float on = b.a * (1.0 - smoothstep(k2 * 1.05 - 0.05, k2 * 1.05, way)) * front_k * mix(0.86, 1.0, clamp(k1 * 2.0, 0.0, 1.0));
		s.base = mix(s.base, b.rgb, on);
		s.nrm = mix(s.nrm, vec3(0.5, 0.5, 1.0), on);
		s.fx.r *= 1.0 - on;
		s.tilt = n * (-d * 26.0 * ridge + after * 0.45) * power * inner;
		s.light = b.rgb * on * 0.75 * k1 + s.base * (1.0 - on) * front_k * (0.30 * k1 + ridge * power * 0.35);
		return s;
	}
	if (set_mode == 3) {
		vec4 b = set_band(p, march * TIME, 0.115);
		float on = b.a * front_k;
		s.base = mix(s.base, swap_c, k2 * front_k);
		s.base = mix(s.base, b.rgb, on * k2);
		s.fx.rg *= 1.0 - k2 * front_k;
		s.tilt = n * (-d * 26.0 * ridge + after * 0.45) * power * inner;
		s.light = s.base * front_k * (0.12 + 0.24 * k1) * k2;
		return s;
	}
	// rhythm: k1 = 0..1 of the way to the moment, k2 = light of the moment, k3 = the light that is lost in a miss
	float lost = k3;
	float art = step(-0.5, k2);                        // k2 = -1: a missed block, bare of the marks of the game
	k2 = max(k2, 0.0);
	su = uv;
	s.fx = texture(fx_tex, su);
	s.base = texture(albedo_tex, su).rgb;
	s.nrm = texture(normal_tex, su).rgb;
	gl = smoothstep(0.35, 0.65, s.fx.r);
	swap_c = mix(SKIN, mix(own_color * 0.55, s.base * 0.8, step(dot(s.base, LUM), dot(own_color, LUM) * 0.75)), gl);
	if (set_look == 0) {
		vec4 b = set_band(p, 0.0, 0.125);
		float on = b.a * front_k * (1.0 - lost) * art;
		s.base = mix(s.base, swap_c, k2 * front_k * (1.0 - b.a));
		s.base = mix(s.base, b.rgb, on);
		s.fx.r *= 1.0 - max(on, k2);
		s.light = b.rgb * on * (0.18 + 0.35 * k1) + s.base * front_k * (1.0 - lost) * art * (0.16 + 0.12 * k1 + 0.20 * k2);
	} else {
		// The light opens from the middle. The border is the target: it is as wide as the time a tap counts, and the edge of the light
		// is in the middle of it at the exact moment (0.361 of the face in one beat, border from 0.36 to 0.485).
		float m = max(abs(p.x), abs(p.y));
		float aa = fwidth(m);
		// it leaves the middle round, as a sound does, and is as square as the border when it gets there; its edge trembles
		float square = mix(2.0, 9.0, smoothstep(0.35, 0.95, k1));
		float round_m = pow(pow(abs(p.x) + 0.0001, square) + pow(abs(p.y) + 0.0001, square), 1.0 / square);
		float e = round_m - (0.4225 + (k1 - 1.0) * 0.361) + 0.007 * (1.0 - k2) * sin(atan(p.y, p.x) * 14.0) * sin(TIME * 50.0);
		float keep = front_k * (1.0 - lost) * art;
		float open = (1.0 - smoothstep(-aa, aa, e)) * keep;
		vec4 b = set_band(p, 0.0, 0.125);
		float on = b.a * keep;
		s.base = mix(s.base, swap_c, open);
		s.base = mix(s.base, b.rgb * mix(0.80, 1.0, k2), on);
		s.base = mix(s.base, TINTA, (1.0 - smoothstep(0.004, 0.004 + aa, abs(m - 0.358))) * keep * 0.85);
		float ink = (1.0 - smoothstep(0.021, 0.021 + aa, abs(e))) * keep * step(m, 0.49);
		float line = (1.0 - smoothstep(0.013, 0.013 + aa, abs(e))) * keep * step(m, 0.49);
		s.base = mix(mix(s.base, TINTA, ink), vec3(1.0, 0.80, 0.42), line);
		s.fx.r *= 1.0 - max(open, max(on, ink));
		s.light = s.base * keep * (0.14 + 0.16 * open + 0.30 * k2) + vec3(1.0, 0.72, 0.34) * line * 0.35 + b.rgb * on * k2 * 0.5;
	}
	float grey = dot(s.base, vec3(0.30, 0.59, 0.11));
	s.base = mix(s.base, vec3(grey) * vec3(0.60, 0.56, 0.62), lost * 0.85);
	s.light *= 1.0 - lost;
	return s;
}
