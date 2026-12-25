// The face of a block under two curses of the boss Set (scripts/fx/set_curses_fx.gd). The block itself changes: paint, relief and light.
//   set_mode 0  signal: the grey of the game's stone turns round the face like the hand of a clock; what still has paint is the time left
//   set_mode 1  order: the face becomes a gong, a round window in violet enamel; its light sinks with the time left
//               set_look 1: the same one burnt, for the blocks tapped in the wrong order; 2: rim and pegs of brass, for the ones won;
//               3: rim and pegs of brass on dark enamel, for the one tapped in its turn while the others wait
// Values per block, in the instance uniforms that set_skin.gdshaderinc uses: k1 = wrap_white, k2 = sand_wear, k3 = -sand_film.
//   signal  k1 way of the hand 0..1    k2 the call (1 = at its peak)    k3 the stone falling off
//   order   k1 height of the light     k2 the light of a blow           k3 the enamel leaving
uniform sampler2D prev_albedo : source_color, filter_linear_mipmap_anisotropic;    // the game's stone block
uniform sampler2D prev_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform int set_mode = 0;
uniform int set_look = 0;
varying vec3 set_nrm;

const vec3 CURSE_EMBER = vec3(1.0, 0.155, 0.022);
const vec3 CURSE_INK = vec3(0.023, 0.007, 0.006);

float bell(float x) {
	return exp(-x * x);
}

struct SetSkin {
	vec4 fx;
	vec3 base;
	vec3 nrm;
	vec2 tilt;
	vec3 light;
};

SetSkin set_skin(vec2 p, vec2 uv) {
	float k1 = wrap_white;
	float k2 = sand_wear;
	float k3 = max(0.0, -sand_film);
	float front_k = smoothstep(0.45, 0.8, set_nrm.z);
	float r = length(p);
	SetSkin s;
	s.fx = texture(fx_tex, uv);
	s.base = texture(albedo_tex, uv).rgb;
	s.nrm = texture(normal_tex, uv).rgb;
	s.tilt = vec2(0.0);
	s.light = vec3(0.0);
	if (set_mode == 0) {
		float ang = fract(atan(p.x, p.y) / 6.28318) * 6.28318;               // clockwise from the top
		float hand = k1 * 6.28318;
		float to_hand = r * sin(clamp(hand - ang, -1.5708, 1.5708));
		float to_top = r * sin(min(ang, 1.5708));
		float rough = ((vnoise(p * 8.0 + seed) - 0.5) * 0.15 + (vnoise(p * 25.0 + seed * 2.0) - 0.5) * 0.06) * min(1.0, hand * 1.3);
		float d = min(to_hand, to_top) + rough + 0.25 * smoothstep(0.93, 1.0, k1);
		d -= k3 * (0.25 + 1.5 * vnoise(p * 4.0 + seed * 3.0));
		float aa = clamp(fwidth(d), 0.006, 0.020);
		float stone = smoothstep(-aa, aa, d) * step(0.002, k1);
		float n1 = vnoise(p * 6.0 + seed);
		vec3 rock = max(texture(prev_albedo, uv).rgb, vec3(0.15)) * (0.74 + 0.52 * n1);
		float moving = smoothstep(-0.02, 0.03, to_top - to_hand) * step(0.002, k1);      // the hand glows, the line it left from does not
		float line = bell(d / 0.020) * front_k;
		float glow_w = bell(d / 0.070) * front_k * moving;
		s.base = mix(s.base, rock, stone);
		s.nrm = mix(s.nrm, texture(prev_normal, uv).rgb, stone);
		s.fx.rg *= 1.0 - stone;
		s.base = mix(s.base, CURSE_INK, line * (1.0 - 0.6 * moving) * 0.85);
		vec2 g = vec2(dFdx(d), -dFdy(d));
		s.tilt = -g / max(length(g), 0.0001) * bell((d - 0.022) / 0.024) * 0.75 * front_k * (1.0 - k3);
		s.light = s.base * (1.0 - stone) * (0.20 + 0.75 * k2) * mix(0.4, 1.0, front_k)
			+ (CURSE_EMBER * (glow_w * (0.55 + 0.9 * k2) + line * moving * 1.5) + vec3(1.0, 0.70, 0.28) * bell(d / 0.009) * moving * front_k * 0.9) * (1.0 - k3);
		return s;
	}
	const float R = 0.418;
	const float W = 0.034;
	float n = vnoise(p * 5.0 + seed * 2.0) * 0.7 + vnoise(p * 17.0 + seed) * 0.3;
	float left = k3 * 1.25 - 0.12 - n;                                       // above 0: the enamel is gone here
	float keep = (1.0 - smoothstep(-0.015, 0.015, left)) * front_k;
	float eaten = bell(left / 0.05) * step(0.01, k3) * front_k;
	float aa = fwidth(r);
	float wave = 0.010 * sin(p.x * 19.0 + TIME * 5.0) + 0.006 * sin(p.x * 31.0 - TIME * 8.0);
	float lit = 1.0 - smoothstep(-0.012, 0.012, p.y + wave - mix(-0.475, 0.54, k1));
	float line = (1.0 - smoothstep(0.004, 0.012, abs(p.y + wave - mix(-0.475, 0.54, k1)))) * step(k1, 0.97);
	vec3 deep = set_look == 1 ? vec3(0.050, 0.010, 0.012) : vec3(0.026, 0.009, 0.070);
	vec3 full = set_look == 1 ? vec3(0.42, 0.045, 0.012) : vec3(0.225, 0.080, 0.600);
	vec3 bright = set_look == 1 ? vec3(1.0, 0.36, 0.10) : (set_look >= 2 ? vec3(1.0, 0.56, 0.12) : vec3(0.800, 0.560, 1.0));
	if (set_look == 3) { full = vec3(0.060, 0.022, 0.150); }
	float corner = smoothstep(R - aa, R + aa, r);
	float rim = 1.0 - smoothstep(W - aa, W + aa, abs(r - R));
	float ink = 1.0 - smoothstep(W + 0.016 - aa, W + 0.016 + aa, abs(r - R));
	vec2 q = abs(p) - vec2(0.408);                                           // a peg of the drum in each corner
	float peg = 1.0 - smoothstep(0.050 - aa, 0.050 + aa, length(q));
	float peg_ink = 1.0 - smoothstep(0.068 - aa, 0.068 + aa, length(q));
	vec3 enamel = mix(deep, full, lit * (0.45 + 0.55 * k2)) * (0.75 + 0.5 * vnoise(p * 9.0 + seed));
	vec3 c = mix(s.base, enamel, corner);
	c = mix(c, CURSE_INK, max(ink, peg_ink));
	vec3 brass = mix(deep * 2.2, bright, lit);
	c = mix(c, brass * (0.80 + 0.35 * dot(p / max(r, 0.001) * (r - R) / W, vec2(-0.55, 0.83))), rim);
	c = mix(c, brass, peg);
	float on = max(corner, max(ink, peg_ink)) * keep;
	s.base = mix(s.base, c, on);
	s.nrm = mix(s.nrm, vec3(0.5, 0.5, 1.0), on);
	s.fx.rg *= 1.0 - on;
	s.tilt = (p / max(r, 0.001) * (r - R) / W * 0.55 * rim + sign(p) * q / 0.05 * 0.5 * peg) * keep;
	s.light = (bright * (max(rim, peg) * lit * (0.42 + 0.85 * k2) + line * corner * 0.8) + full * corner * (1.0 - ink) * lit * (0.16 + 0.75 * k2)) * keep
		+ s.base * (1.0 - on) * (0.10 + 0.50 * k2) * front_k * (1.0 - k3)
		+ bright * eaten * max(corner, ink) * 0.7;
	return s;
}
