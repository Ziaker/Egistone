
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D fx_tex : hint_default_black, filter_linear_mipmap_anisotropic;
uniform vec3 own_color : source_color = vec3(1.0, 0.6, 0.3);
uniform vec3 shade_tint : source_color = vec3(0.47, 0.40, 0.62);
uniform vec3 gold : source_color = vec3(1.0, 0.78, 0.36);
uniform vec3 sky_rim : source_color = vec3(0.66, 0.75, 1.0);
uniform float metal = 0.0;   // coin block: the flan outside the glass cell (fx.g) is struck gold
uniform float night = 0.0;   // Item 9 dusk: the painted faces keep their colour against the lapis wall
uniform float burn = 0.0;    // Anubis Duat Flames: charred blue-black burned block (material uniform)
uniform float wrap = 0.0;    // Anubis walking mummy: bandage cut recoloured to own_color (material uniform)
uniform float steel = 0.0;   // negative metal block: hammered face + cold steel frame (material uniform)
uniform float blaze = 0.0;   // boss curse: blue mummy on fire (material uniform)
uniform float fair = 0.0;    // blocks of the shop cards (material uniform): 1 eclipse, 2 spell vessel, 3 living ink

instance uniform float flash : instance_index(0) = 0.0;     // white-hot hit (impact)
instance uniform float heat : instance_index(1) = 0.0;      // matched: the glyph fills with light, the face warms in its own colour
instance uniform float glow : instance_index(2) = 0.0;      // soft glyph glow (hint, special)
instance uniform float hover : instance_index(3) = 0.0;     // held by the finger
instance uniform float dim : instance_index(4) = 0.0;
instance uniform float gilded : instance_index(5) = 0.0;    // gold special
instance uniform float wild : instance_index(6) = 0.0;      // wild special: prismatic glyph
instance uniform float crack : instance_index(7) = 0.0;     // Apep's scale breaking
instance uniform float dissolve : instance_index(8) = 0.0;  // crumbling away
instance uniform float seed : instance_index(10) = 0.0;
#ifndef GHOST
instance uniform float wrap_anim : instance_index(11) = 0.0;   // Anubis walking-mummy bandaging progress (0..1)
instance uniform float wrap_white : instance_index(12) = 0.0;  // 1 = pale linen bands (white universal mummy)
instance uniform float sand_film : instance_index(13) = 0.0;   // negative sand block: sand veil filter on the face (0/1)
instance uniform float sand_wear : instance_index(14) = 0.0;   // 0 intact veil, 1 gone (after SAND_MOVES swaps)
#endif

#ifdef GHOST
// Breaking fragment (Item 1): one style per block, all of them lose opacity gradually so the board stays readable.
instance uniform float fade : instance_index(11) = 0.0;      // 0 solid → 1 gone
instance uniform float gmode : instance_index(12) = 0.0;     // 0 plain, 1 sand (top-down), 2 vaporize (noise + colour edge), 3 cleave half
instance uniform vec4 cleave : instance_index(13) = vec4(0.0);  // cleave plane in object space (xyz normal, w side ±1)
instance uniform float prog : instance_index(14) = 0.0;      // 0 → 1 progress of the sand / vaporize eat
#endif
// coin block: glint band position (0 off, 0..1 sweep); a ghost uses 11-14, so the piece-only shine takes 15
instance uniform float shine : instance_index(15) = 0.0;
varying vec3 obj_pos;

// Noise comes from a tileable fbm texture baked in Blender (assets/art/vfx/vfx_erosion.png). Sin-hash value noise
// turns blocky on the Mobile renderer, so it is never used for edges, cracks or contours here.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
float vnoise(vec2 p) {
	return texture(noise_tex, p * 0.125).r;
}

// Special ink block (creator, 2026-12-21, option B "Pigmentos em Mancha"): wrap_anim = -2 marks the ink material,
// wrap_white = charge 0..1 (the last 0.4 s before the 8 s pulse). Splashes of 12 pigments drift, swell, shrink,
// change pigment and vanish at random paces. The cell hash is an integer hash (sin-hash noise is blocky on Mobile).
const vec3 INK_PIG[12] = vec3[12](
	vec3(0.30, 0.020, 0.030), vec3(0.020, 0.070, 0.30), vec3(0.020, 0.32, 0.12), vec3(0.70, 0.36, 0.035),
	vec3(0.03, 0.42, 0.46), vec3(0.80, 0.22, 0.02), vec3(0.26, 0.04, 0.32), vec3(0.90, 0.88, 0.80),
	vec3(0.72, 0.16, 0.30), vec3(0.82, 0.62, 0.02), vec3(0.34, 0.13, 0.05), vec3(0.03, 0.03, 0.04));

float ink_hash(vec2 p, float salt) {
	uvec2 q = uvec2(ivec2(floor(p))) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y ^ uint(salt * 7919.0)) * 1597334673u;
	n ^= n >> 15u;
	n *= 2246822519u;
	n ^= n >> 13u;
	return float(n & 0xFFFFFFu) / 16777215.0;
}

// One layer of drifting splashes: additively weighted Voronoi (the point with the smallest distance - radius wins),
// so big splashes push their borders into small ones and every splash stays round. Returns (mask, pigment index).
vec2 ink_layer(vec2 p, float scale, float t, float seedv, float rmax, float enable_above, float soft) {
	vec2 q = p * scale + vec2(seedv * 1.7, seedv * 0.9);
	vec2 cell0 = floor(q);
	float best = 9.0;
	float pig = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell0 + vec2(float(i), float(j));
			float h1 = ink_hash(c, 1.0 + seedv);
			float h2 = ink_hash(c, 2.0 + seedv);
			float h3 = ink_hash(c, 3.0 + seedv);
			float h4 = ink_hash(c, 4.0 + seedv);
			float h5 = ink_hash(c, 5.0 + seedv);
			float h6 = ink_hash(c, 6.0 + seedv);
			vec2 fp = c + vec2(0.5) + 0.42 * vec2(sin(t * (0.30 + 0.55 * h3) + h1 * 6.283), cos(t * (0.25 + 0.50 * h4) + h2 * 6.283));
			float life = 0.5 + 0.5 * sin(t * (0.22 + 0.45 * h5) + h6 * 6.283);   // 0 gone .. 1 full
			float r = rmax * (0.40 + 0.60 * h5) * (0.42 + 0.58 * smoothstep(0.0, 0.55, life));
			float on = step(enable_above, h1 * 0.5 + h6 * 0.5);
			float d = length(q - fp) - r;
			d = mix(9.0, d, on);
			if (d < best) {
				best = d;
				pig = floor(h2 * 11.999);
			}
		}
	}
	return vec2(1.0 - smoothstep(-soft, soft, best), pig);
}

// Negative metal block (creator, 2026-12-21, "Mix D"): the hammered face is a Voronoi of round dents (object space, integer
// hash). xy = offset from the nearest dent centre, z = random tone of that dent.
vec3 steel_dents(vec2 p) {
	vec2 c0 = floor(p);
	vec2 best = vec2(0.0);
	float bd = 99.0;
	float tone = 0.5;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = c0 + vec2(float(i), float(j));
			vec2 d = p - (c + vec2(0.12) + 0.76 * vec2(ink_hash(c, 21.0), ink_hash(c, 22.0)));
			float l = dot(d, d);
			if (l < bd) {
				bd = l;
				best = d;
				tone = ink_hash(c, 23.0);
			}
		}
	}
	return vec3(best, tone);
}

#ifdef CHAMELEON
#include "res://scripts/fx/chameleon_scales.gdshaderinc"
#endif

#ifdef SETFX   // blocks under a spell of Set (scripts/fx/set_piece.gdshader): nothing here is compiled for any other block
#ifdef SETCURSE
#include "res://scripts/fx/set_curse.gdshaderinc"
#else
#include "res://scripts/fx/set_skin.gdshaderinc"
#endif
#endif

#ifdef SETCRACK   // blocks cracked by the drum of the boss Set (scripts/fx/set_barrel_fx.gd); `crack` is his here, not Apep's
#include "res://scripts/fx/set_cracks.gdshaderinc"
varying vec3 crk_nrm;
#endif

#ifndef GHOST
#include "res://prototypes/egistone/radial_fracture.gdshaderinc"
#endif

// Shop blocks: the glyph mask blurred by its own mipmaps (four taps hide the texels of the small levels).
float glyph_halo(vec2 uv, float lod) {
	float d = exp2(lod) * 0.35 / 512.0;
	return 0.25 * (textureLod(fx_tex, uv + vec2(d, d), lod).r + textureLod(fx_tex, uv + vec2(-d, d), lod).r
		+ textureLod(fx_tex, uv + vec2(d, -d), lod).r + textureLod(fx_tex, uv - vec2(d, d), lod).r);
}

void vertex() {
	obj_pos = VERTEX;
#ifdef SETCRACK
	crk_nrm = NORMAL;
#endif
#ifdef CHAMELEON
	obj_nrm = NORMAL;
#endif
#ifdef SETFX
	set_nrm = NORMAL;
#ifndef SETCURSE
	vec3 set_v = VERTEX;
	vec3 set_n = NORMAL;
#ifdef SETSHEET
	set_face = set_sheet(set_v, set_n, CUSTOM0);
	set_edge = UV2.x;
#else
	set_v = set_waist(set_v, set_mode == 4 ? wrap_white : 0.0, set_mode == 4 ? max(0.0, -sand_film) : 0.0);
#endif
	VERTEX = set_v;
	NORMAL = set_n;
#endif
#endif
#ifndef GHOST
	// Negative seal block (creator's pick C "Bulla de Argila", 2026-12-19): wrap_anim = -1 marks the seal material and
	// wrap_white carries hits / 6 (0..1). The three stone pieces (vertex color r = piece id: 0 top, 0.25 bottom-left,
	// 0.5 bottom-right) slide apart and tilt as the block cracks, leaving real gaps through the block.
	if (wrap_anim < -3.5) {
		float rf_dead = 0.0;
		VERTEX = radial_fracture_vertex(VERTEX, COLOR, wrap_white, sand_wear, rf_dead);
	} else if (wrap_anim < -0.5 && wrap_anim > -1.5) {
		float h = clamp(wrap_white, 0.0, 1.0) * 6.0;
		float d = 0.030 * clamp(h, 0.0, 1.0) + 0.029 * clamp(h - 1.0, 0.0, 1.0)
			+ 0.037 * clamp(h - 2.0, 0.0, 1.0) + 0.042 * clamp(h - 3.0, 0.0, 1.0)
			+ 0.042 * clamp(h - 4.0, 0.0, 1.0);
		float r = 0.015 * clamp(h, 0.0, 1.0) + 0.015 * clamp(h - 1.0, 0.0, 1.0)
			+ 0.024 * clamp(h - 2.0, 0.0, 1.0) + 0.026 * clamp(h - 3.0, 0.0, 1.0)
			+ 0.026 * clamp(h - 4.0, 0.0, 1.0);
		float pid = COLOR.r;
		if (pid < 0.75) {
			vec2 c = vec2(0.0, 0.30);
			vec2 off = vec2(0.0, d);
			float sgn = 1.0;
			if (pid > 0.12 && pid < 0.38) { c = vec2(-0.26, -0.30); off = vec2(-0.8 * d, -0.6 * d); sgn = 0.8; }
			else if (pid >= 0.38) { c = vec2(0.26, -0.30); off = vec2(0.8 * d, -0.6 * d); sgn = -0.8; }
			float a = -r * sgn;
			float ca = cos(a);
			float sa = sin(a);
			vec2 q = VERTEX.xy - c;
			VERTEX.xy = c + vec2(q.x * ca - q.y * sa, q.x * sa + q.y * ca) + off;
		}
	}
#endif
}

void fragment() {
	vec4 fx = texture(fx_tex, UV);
	float glyph = fx.r;
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 face_nrm = texture(normal_tex, UV).rgb;
#ifdef SETCRACK
	Cracks crk = set_cracks(crack_point(obj_pos, crk_nrm), crack);
	{
		vec2 cu = UV + vec2(crk.slip.x, -crk.slip.y) * 0.60 * step(0.6, crk_nrm.z);   // each piece takes its paint with it
		fx = texture(fx_tex, cu);
		glyph = fx.r;
		base = texture(albedo_tex, cu).rgb;
		face_nrm = mix(texture(normal_tex, cu).rgb, vec3(0.5, 0.5, 1.0), crk.gap);
	}
#endif
#ifdef CHAMELEON
	vec2 cp = obj_pos.xy;   // the coat wraps over the arrises: the side faces continue the pattern of the front
	if (abs(obj_nrm.z) < 0.6) {
		float back = 0.23 - obj_pos.z;
		cp += abs(obj_nrm.y) > abs(obj_nrm.x) ? vec2(0.0, back * sign(obj_nrm.y)) : vec2(back * sign(obj_nrm.x), 0.0);
	}
	Coat ct = coat(cp);
	vec3 coat_e = vec3(0.0);
	{
		if (ct.turned < 0.5) {
			fx = texture(prev_fx, UV);
			base = texture(prev_albedo, UV).rgb;
			face_nrm = texture(prev_normal, UV).rgb;
		}
		glyph = fx.r;
		vec3 pt = mix(prev_paint, paint, ct.turned);
		float gk = smoothstep(0.25, 0.75, glyph);
		// chameleon skin: every scale has the paint of the symbol in its own tone
		vec3 skin = pt * (0.66 + 0.62 * ct.tone);
		skin = mix(skin, skin * vec3(1.10, 1.04, 0.80), ct.tone * 0.6);
		vec3 scale_c = mix(skin, base * (0.88 + 0.16 * ct.tone), gk);
		scale_c *= 1.0 - ct.rib * mix(0.42, 0.20, gk);
		scale_c *= 1.0 - ct.shade * mix(0.74, 0.46, gk);
		// bare stone: limestone with the sockets of the lost scales; the symbol stays on it in its own paint
		float n1 = vnoise(obj_pos.xy * 7.0 + seed * 2.0);
		float n2 = vnoise(obj_pos.xy * 31.0 + seed);
		vec3 rock = mix(vec3(0.30, 0.215, 0.125), vec3(0.56, 0.44, 0.29), clamp(n1 * 0.7 + n2 * 0.5 - 0.1, 0.0, 1.0));
		rock = mix(rock, pt * 0.55, 0.20) * (1.0 - 0.42 * ct.socket);
		rock = mix(rock, base * (0.90 - 0.22 * ct.socket), gk) * (1.0 - ct.shade * 0.62);
		float shed = step(7.5, wrap_white);   // tapped: under the coat there is a plain painted block
		base = mix(mix(rock, base * (1.0 - ct.shade * 0.6), shed), scale_c, ct.on);
		coat_e = mix(pt, vec3(0.95, 0.92, 0.80), 0.35) * ct.rim * ct.on * 0.42 * mix(1.0, 0.45, gk);
		// the sheen of the skin: moss that turns violet on the scales that open
		coat_e += mix(vec3(0.10, 0.26, 0.05), vec3(0.30, 0.10, 0.46), clamp(ct.lift * 1.3 - 0.2, 0.0, 1.0)) * ct.lift * ct.on * 0.22 * (1.0 - 0.6 * gk);
	}
#endif
#ifdef SETFX
	vec2 set_uv = UV;
#ifdef SETCRACK
	set_uv += vec2(crk.slip.x, -crk.slip.y) * 0.60 * step(0.6, crk_nrm.z);
#endif
	SetSkin sk = set_skin(obj_pos.xy, set_uv);
	fx = sk.fx;
	base = sk.base;
	face_nrm = sk.nrm;
	glyph = fx.r;
#endif
	float sand_cover = 0.0;
	vec2 sand_bump = vec2(0.0);
	float seal_on = 0.0;
	vec3 seal_col = vec3(0.6);
	vec3 seal_nrm = vec3(0.5, 0.5, 1.0);
	float seal_rough = 0.9;
	// Negative metal block: the painted face is beaten metal (the symbol and its colour stay readable through the dents);
	// the frame bars carry a black vertex colour and are cold dark steel with bright chamfers.
	float steel_k = steel;
	float steel_bar = 0.0;
	float steel_rough = 0.3;
	float steel_gl = 0.0;   // painted symbol on the beaten face: shallower dents and a lift, so it reads at board size
	vec2 steel_tilt = vec2(0.0);
	if (steel > 0.5) {
		steel_bar = 1.0 - step(0.5, COLOR.r);
		vec2 sp = obj_pos.xy;
		float sn1 = vnoise(sp * 9.0 + vec2(obj_pos.z * 5.0 + seed * 1.3, seed * 2.1));
		float sn2 = vnoise(sp * 34.0 + vec2(obj_pos.z * 21.0 + seed * 3.7, seed));
		if (steel_bar > 0.5) {
			// bluer than the approved render on purpose: the sun here is orange and the ambient violet
			base = mix(vec3(0.075, 0.115, 0.165), vec3(0.23, 0.32, 0.42), clamp(sn1 * 0.7 + sn2 * 0.3, 0.0, 1.0));
			fx = vec4(0.0, 0.0, 1.0, 1.0);
			glyph = 0.0;
			steel_tilt = vec2(sn1 - 0.5, sn2 - 0.5) * 0.34;
			steel_rough = mix(0.16, 0.34, sn2);
		} else {
			// hollow dents: the normal leans back to the centre of each one, so the light pools on its lower lip
			vec3 dn = steel_dents(sp * 8.5 + vec2(seed * 1.9, seed * 0.7));
			steel_gl = clamp(glyph, 0.0, 1.0);
			base = mix(base, vec3(0.05, 0.045, 0.045), mix(0.16, 0.02, steel_gl)) * mix(0.90 + 0.18 * dn.z, 0.98 + 0.04 * dn.z, steel_gl);
			steel_tilt = (-dn.xy * 0.52 + vec2(sn1 - 0.5, sn2 - 0.5) * 0.12) * mix(1.0, 0.36, steel_gl);
			steel_rough = 0.26 + 0.16 * dn.z;
		}
	}
	// Blocks of the shop cards: the stone itself is another matter, its own carving and maps stay.
	vec3 fair_e = vec3(0.0);
	float fair_rough = 0.85;
	float fair_wet = 0.0;       // specular and mirror strength
	vec2 fair_tilt = vec2(0.0);
	if (fair > 2.5) {
		// Living Ink: the carved figure is wet ink, whole and dark; from it thinner threads keep running down the face
		float thread = vnoise(vec2(UV.x * 24.0 + seed * 3.0, TIME * 0.20 + seed));
		float run = 0.150 * smoothstep(0.50, 0.86, thread);
		float fig = texture(fx_tex, UV).r;
		float drip = 0.0;
		for (int i = 1; i < 10; i++) {
			float k = float(i) / 9.0;
			drip = max(drip, texture(fx_tex, UV - vec2(0.0, run * k)).r * (1.0 - 0.55 * k));
		}
		float soak = glyph_halo(UV, 3.0);
		float grain = vnoise(UV * 46.0 + seed) - 0.5;
		float m = smoothstep(0.36, 0.60, fig + grain * 0.12);
		float wet = smoothstep(0.34, 0.60, drip + grain * 0.08) * (1.0 - m);
		float feather = smoothstep(0.12, 0.46, soak + grain * 0.30) * (1.0 - m);
		// the ground keeps the colour of the symbol, a little lighter: a dark figure reads on it and it still says what it matches
		vec3 field = mix(base, mix(own_color, vec3(1.0, 0.94, 0.82), 0.44), 0.62 * fx.g + 0.38 * fig);
		vec3 pig = mix(vec3(0.008, 0.011, 0.040), vec3(0.030, 0.052, 0.19), vnoise(UV * 9.0 + vec2(0.0, -TIME * 0.16)));
		vec3 ground = mix(field, field * vec3(0.46, 0.50, 0.68), feather * 0.50);
		base = mix(mix(ground, mix(field * 0.42, pig * 2.2, 0.62), wet * 0.86), pig, m);
		fair_wet = max(m, wet * 0.8);
		fair_rough = mix(0.80 - 0.25 * feather, 0.07, fair_wet);
		float up = smoothstep(0.36, 0.60, texture(fx_tex, UV - vec2(0.0, 0.012)).r);
		fair_tilt = vec2(vnoise(UV * 26.0 + vec2(0.0, -TIME * 0.35)) - 0.5, 0.25 * (m - up)) * fair_wet * 0.8;
		glyph *= 1.0 - m * 0.75;
	} else if (fair > 1.5) {
		// Spell Vessel: fired clay with a glazed field; the carved emblem still holds the heat of the spell
		float breath = 0.5 + 0.5 * sin(TIME * 1.9 + seed * 6.0);
		fair_wet = fx.g * 0.55 * (1.0 - glyph);
		fair_rough = mix(0.96, 0.24, fx.g * (1.0 - glyph));
		fair_e = mix(own_color, vec3(1.0, 0.74, 0.36), 0.6) * (glyph * (0.10 + 0.22 * breath) + (glyph_halo(UV, 3.6) * (1.0 - glyph)) * 0.16 * breath);
	} else if (fair > 0.5) {
		// Eclipse: polished black basalt; the sun is behind it and its corona leaks from the carving
		vec2 p = obj_pos.xy;
		float n1 = vnoise(p * 3.0 + seed * 1.7);
		float n2 = vnoise(p * 19.0 + seed * 3.1);
		base = mix(vec3(0.008, 0.009, 0.014), vec3(0.050, 0.050, 0.068), clamp(n1 * 0.7 + n2 * 0.3, 0.0, 1.0) * clamp(n1 * 0.7 + n2 * 0.3, 0.0, 1.0));
		float near = glyph_halo(UV, 3.0);
		float far = glyph_halo(UV, 5.0);
		float g = clamp(glyph, 0.0, 1.0);
		vec2 q = UV * 13.0;
		float ray = vnoise(q + vec2(TIME * 0.30, -TIME * 0.42) + seed) * 0.6 + vnoise(q * 2.3 - vec2(TIME * 0.5, TIME * 0.2)) * 0.4;
		ray = smoothstep(0.30, 0.78, ray);
		vec3 hot = mix(own_color, vec3(1.0, 0.80, 0.46), 0.55);
		vec3 lip = vec3(1.0, 0.90, 0.68) * clamp(g * (1.0 - g) * 4.0, 0.0, 1.0);
		float swell = 1.0 + heat * 1.6;
		fair_e = own_color * g * (0.62 + 0.16 * ray) + lip * 0.75;
		fair_e += hot * (1.0 - g) * fx.g * (near * near * (0.55 + 1.25 * ray) + far * (0.05 + 0.30 * ray)) * swell;
		base = mix(base, own_color * 0.5, g * 0.6);
		fair_wet = 1.0 - g;
		fair_rough = 0.13 + 0.10 * n2;
	}
#ifndef GHOST
	float wrap_edge = 0.0;
	// Negative seal block (creator's pick C "Bulla de Argila", 2026-12-19): the universal grey stone block (no glyph,
	// no symbol colour) tied with crossed hemp ropes and sealed by a lumpy terracotta bulla stamped with two pressed
	// rings + shen bar + boss; jagged cracks spread across the clay as it is tapped (wrap_white = hits / 6).
	if (wrap_anim < -0.5 && wrap_anim > -1.5) {
		float hits = clamp(wrap_white, 0.0, 1.0) * 6.0;
		float part = COLOR.g;
		vec2 p = obj_pos.xy;
		float n1 = vnoise(p * 3.2 + seed * 1.7);
		float n2 = vnoise(p * 15.0 + seed * 3.1);
		float n3 = vnoise(p * 42.0 + seed * 0.7);
		float grain = clamp(n1 * 0.55 + n2 * 0.30 + n3 * 0.15, 0.0, 1.0);
		if (part < 0.12) {
			// neutral grey limestone: no figure, no symbol colour
			seal_col = mix(vec3(0.30, 0.31, 0.32), vec3(0.60, 0.60, 0.59), grain);
			seal_col = mix(seal_col, vec3(0.19, 0.20, 0.21), smoothstep(0.58, 0.84, n2) * 0.55);
			seal_rough = 0.88;
		} else if (part < 0.38) {
			// lumpy terracotta clay slab pressed over the face
			seal_col = mix(vec3(0.34, 0.17, 0.07), vec3(0.76, 0.44, 0.20), grain);
			seal_col = mix(seal_col, vec3(0.22, 0.11, 0.045), smoothstep(0.60, 0.90, n2) * 0.62);
			seal_col = mix(seal_col, vec3(0.88, 0.58, 0.32), smoothstep(0.72, 0.92, n3) * 0.40);
			seal_rough = 0.96;
		} else if (part < 0.62) {
			// crossed hemp ropes: twisted strands
			float tw = 0.5 + 0.5 * sin((p.x + p.y) * 92.0 + (n1 - 0.5) * 4.0);
			seal_col = mix(vec3(0.22, 0.13, 0.055), vec3(0.62, 0.45, 0.24), clamp(tw * 0.72 + grain * 0.28, 0.0, 1.0));
			seal_rough = 0.93;
		} else {
			// stamped bulla impression: pressed rings + shen bar + boss (darker clay)
			seal_col = mix(vec3(0.15, 0.075, 0.03), vec3(0.37, 0.21, 0.09), grain);
			seal_rough = 0.95;
		}
		// jagged radial cracks across the clay and the stamp, growing with every tap (hits 1..5)
		if (part > 0.12) {
			float rad = length(p);
			float ang = atan(p.y, p.x);
			float jit = (vnoise(vec2(rad * 6.0 + seed, ang * 1.1)) - 0.5) * 0.85;
			float spokes = abs(fract(ang / TAU * 6.0 + jit + 0.085) - 0.5);
			float jag = 0.016 + 0.010 * sin(rad * 70.0 + seed * 2.0);
			float line = 1.0 - smoothstep(jag * 0.45, jag + 0.030, spokes);
			float k = clamp((hits - 0.6) / 4.4, 0.0, 1.0);
			float reach = mix(0.21, 0.345, k);
			float ck = line * smoothstep(0.10, 0.15, rad) * (1.0 - smoothstep(reach - 0.035, reach, rad));
			ck *= step(0.5, hits) * (0.55 + 0.45 * k);
			seal_col = mix(seal_col, vec3(0.03, 0.015, 0.008), clamp(ck, 0.0, 1.0) * 0.96);
		}
		seal_nrm = normalize(vec3(0.5 + (n2 - 0.5) * 0.42, 0.5 + (n1 - 0.5) * 0.42, 1.0));
		seal_on = 1.0;
	}
	// Special ink block: neutral limestone with drifting wet pigment splashes (see ink_layer).
	if (wrap_anim < -1.5 && wrap_anim > -2.5) {
		vec2 p = obj_pos.xy;
		float tt = TIME + seed * 5.0;
		float n1 = vnoise(p * 3.2 + seed * 1.7);
		float n2 = vnoise(p * 15.0 + seed * 3.1);
		float grain = clamp(n1 * 0.65 + n2 * 0.35, 0.0, 1.0);
		vec3 stone = mix(vec3(0.30, 0.31, 0.32), vec3(0.62, 0.62, 0.60), grain);
		float ripple = (vnoise(p * 9.0 + vec2(tt * 0.12, -tt * 0.09)) - 0.5) * 0.10;
		vec2 l1 = ink_layer(p + vec2(ripple), 1.57, tt, seed, 0.46, 0.12, 0.035);
		vec2 l2 = ink_layer(p + vec2(ripple * 0.5), 0.64, tt * 0.7, seed + 9.0, 0.44, 0.50, 0.030);
		vec3 col = mix(stone, INK_PIG[int(l1.y)], l1.x);
		col = mix(col, INK_PIG[int(l2.y)], l2.x);
		float m = max(l1.x, l2.x);
		seal_col = col;
		seal_rough = mix(0.84, 0.16, m);
		vec2 g = vec2(dFdx(m), dFdy(m));
		seal_nrm = normalize(vec3(0.5 + (n2 - 0.5) * 0.30 - g.x * 5.0, 0.5 + (n1 - 0.5) * 0.30 - g.y * 5.0, 1.0));
		seal_on = 1.0;
	}
	// Negative sand block (creator's pick, option A "Véu de Areia", 2026-12-19): wind-rippled sand veil over the
	// painted face; the colour and the glyph stay readable through it; the veil erodes from the top down as the
	// block is swapped (sand_wear 0 -> 1) and settles in the corners and along the foot.
	if (sand_film > 0.0) {
		float vy = UV.y;                              // 0 top of the face, 1 bottom
		float rip = 0.5 + 0.5 * sin(vy * 52.0 + (vnoise(UV * 3.0 + seed * 2.0) - 0.5) * 9.0 + UV.x * 4.0);
		float sn1 = vnoise(UV * 4.0 + seed * 3.0);
		float sn3 = vnoise(UV * 40.0 + seed);
		float edge = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;
		float cov = clamp(0.13 + 0.42 * edge * edge + 0.15 * vy + (sn1 - 0.5) * 0.32
			+ (rip - 0.5) * 0.13 + (sn3 - 0.5) * 0.15, 0.0, 1.0);
		float thr = sand_wear * 1.35 - 0.20;
		float mask = smoothstep(-0.07, 0.09, vy + (sn1 - 0.5) * 0.30 - thr);
		float thin = 1.0 - glyph * 0.60;
		sand_cover = clamp(mask * cov * thin, 0.0, 0.86);
		vec3 scol = mix(vec3(0.56, 0.28, 0.10), vec3(0.86, 0.52, 0.24), clamp(rip * 0.66 + sn1 * 0.34, 0.0, 1.0));
		scol = mix(scol, vec3(0.95, 0.66, 0.36), smoothstep(0.60, 0.85, sn3) * 0.55);
		base = mix(base, scol, sand_cover * sand_film);
		sand_bump = vec2(rip - 0.5, sn3 - 0.5) * sand_cover * sand_film;
	}
	// Anubis Wandering Mummy bandaging: linen binds the block itself as wrap_anim goes 0 -> 1 (base v3, horizontal
	// bands climbing bottom-up). wrap_anim above 1 selects the 3 visual prototypes (--mummy-fx=1|2|3):
	//   (1,2] "Casulo do Duat"    diagonal helix strips winding bottom-up
	//   (2,3] "Vórtice de Linho"  crossed bands whipping down from the top (criss-cross lattice)
	//   (3,4] "Marcha do Guardião" broad linen strips bound in 4 ritual pulses with gilded seams
	// The style is encoded in wrap_anim (wp = wrap_anim - style) so no new instance uniform is needed.
	if (wrap_anim > 0.0) {
		int wstyle = 0;
		float wp = wrap_anim;
		if (wrap_anim > 1.0) { wstyle = 1; wp = wrap_anim - 1.0; }
		if (wrap_anim > 2.0) { wstyle = 2; wp = wrap_anim - 2.0; }
		if (wrap_anim > 3.0) { wstyle = 3; wp = wrap_anim - 3.0; }
		wp = clamp(wp, 0.0, 1.0);
		float wby = UV.y;                             // 0 top of the face, ~0.88 bottom
		// Linen dyed in the block's own colour (dark, never washed-out/light: creator 2026-12-20 "não é pras faixas
		// serem claras"); only the white universal mummy wraps in pale cream linen.
		vec3 ownL = clamp(own_color * 0.88, 0.0, 1.0);
		vec3 lin = mix(ownL, vec3(0.84, 0.80, 0.72), clamp(wrap_white, 0.0, 1.0));
		lin = mix(lin, vec3(0.56, 0.045, 0.035), step(1.5, wrap_white));   // daily modifier 9: the linen of a red mummy
		vec3 band_col = lin;
		float reveal = 0.0;
		float edge_d = 99.0;
		if (wstyle == 0) {
			float wob = sin(wby * 16.0 + UV.x * 5.0 + seed * 4.0) * 0.035;
			reveal = smoothstep(1.0 - wp - 0.10, 1.0 - wp + 0.02, wby + wob * 0.5);
			float band = sin((wby + UV.x * 0.5 + wob) * 44.0);
			float ridge = smoothstep(-0.35, 0.35, band);
			band_col = mix(lin * 0.50, lin * 1.00, ridge);
			edge_d = abs(wby - (1.0 - wp));
		} else if (wstyle == 1) {
			// "Casulo do Duat": slanted helix strips climbing from the bottom corner; rounded linen strips with
			// dark seams and a woven thread streak, the front edge running diagonally across the face.
			float q = wby + (UV.x - 0.5) * 0.44;
			float wob = sin(q * 20.0 + seed * 5.0) * 0.018;
			float front = 1.20 - 1.52 * wp;
			float qq = q + wob;
			reveal = smoothstep(front - 0.05, front + 0.05, qq);
			float band = sin((qq + seed * 0.13) * 23.0);
			float ridge = smoothstep(-0.55, 0.55, band);
			float seam = smoothstep(0.20, 0.0, abs(band));
			float weave = 0.5 + 0.5 * sin((wby * 3.0 - UV.x * 7.0 + seed) * 15.0);
			vec3 strip = mix(lin * 0.50, lin * 1.02, ridge);
			strip *= 0.88 + 0.12 * weave;
			strip = mix(strip, lin * 0.22, seam * 0.60);
			band_col = strip;
			edge_d = abs(qq - front);
		} else if (wstyle == 2) {
			// "Vórtice de Linho": two crossed bandage layers (diagonals both ways over a dark bed) whipping down
			// from the top edge; whichever strip is higher catches the light.
			float wob = sin(wby * 14.0 + UV.x * 4.0 + seed * 3.0) * 0.028;
			float front = -0.06 + 1.08 * wp;
			reveal = 1.0 - smoothstep(front - 0.05, front + 0.05, wby + wob);
			float sa = sin((wby + (UV.x - 0.5) * 0.62) * 21.0 + seed * 0.9);
			float sb = sin((wby - (UV.x - 0.5) * 0.62) * 21.0 + 1.7 + seed * 0.5);
			float ra = smoothstep(-0.35, 0.30, sa);
			float rb = smoothstep(-0.35, 0.30, sb);
			float cov = max(ra, rb);
			float hi = max(sa * ra, sb * rb);
			vec3 strip = mix(lin * 0.48, lin * 1.02, smoothstep(0.10, 0.72, hi));
			strip = mix(lin * 0.22, strip, cov);
			band_col = strip;
			edge_d = abs(wby + wob - front);
		} else {
			// "Marcha do Guardião": broad flat linen strips bound in 4 discrete ritual pulses (each pulse reveals
			// in its first ~60% then holds); dark own-colour linen with dark seams and only a subtle gold thread.
			float cyc = min(wp, 0.9999) * 4.0;
			float seg = floor(cyc);
			float f = fract(cyc);
			float wr = (seg + smoothstep(0.0, 0.62, f)) / 4.0;
			float front = 1.04 - 1.20 * wr;
			float bpos = wby * 4.55 + 0.12 + (UV.x - 0.5) * 0.34;
			float bn = bpos / 4.55;
			float bid = floor(bpos);
			float bf = fract(bpos);
			float bulge = sin(clamp(bf, 0.0, 1.0) * 3.14159);
			float seam = smoothstep(0.11, 0.0, min(bf, 1.0 - bf));
			reveal = smoothstep(front - 0.04, front + 0.03, wby);
			vec3 strip = lin * (0.55 + 0.45 * bulge);
			strip *= 0.92 + 0.08 * sin(UV.x * 42.0 + bid * 2.3 + seed);
			strip = mix(strip, lin * 0.22, seam * 0.80);
			wrap_edge = max(wrap_edge, seam * seam * 0.12 * step(0.004, wp) * (1.0 - step(0.995, wp)));
			band_col = strip;
			edge_d = abs(bn - front);
		}
		base = mix(base, band_col, reveal * 0.94);
		steel_k *= 1.0 - reveal;   // linen covers the metal block being bandaged
		wrap_edge = max(wrap_edge, smoothstep(0.07, 0.0, edge_d) * step(0.004, wp) * (1.0 - step(0.995, wp)));
	}
#endif
	// Anubis walking mummy: the painted bandage cut tinted to the block's own colour (white for the universal one)
	if (wrap > 0.0) {
		float wlum = dot(base, vec3(0.299, 0.587, 0.114));
		vec3 tinted = own_color * (0.30 + wlum * 1.75);
		base = mix(base, tinted, 0.88 * wrap);
	}
	// Anubis Duat Flames: charred black-blue body + a low-opacity flame veil burning over the block face
	if (burn > 0.0) {
		float char_n = vnoise(UV * 6.0 + seed * 3.0);
		vec3 charred = vec3(0.006, 0.008, 0.02) + own_color * 0.05 * char_n
			+ vec3(0.01, 0.035, 0.12) * smoothstep(0.45, 0.9, char_n);
		base = mix(base, charred, 0.97 * burn);
		float frise = 1.0 - UV.y;   // 0 bottom of the face -> 1 top
		float fn1 = vnoise(vec2(UV.x * 5.0 + seed, frise * 2.6 - TIME * 1.9));
		float fn2 = vnoise(vec2(UV.x * 11.0 - seed * 2.0, frise * 5.2 - TIME * 2.8));
		float tongue = smoothstep(0.34, 0.92, frise * 0.82 + fn1 * 0.42 + fn2 * 0.22 - 0.26);
		vec3 fcol = mix(vec3(0.05, 0.16, 0.65), vec3(0.36, 0.64, 1.0), smoothstep(0.55, 0.95, tongue));
		base = mix(base, fcol, tongue * 0.40 * burn);
	}
	// Boss curses: fire on the block itself. A burning block (wrap_anim = -3, wrap_white = 0..1 of its 2 s) chars from the
	// edges inwards, the charred part cools into steel and the burning front glows; the symbol stays lit, so the player can
	// still match it in time. A blue mummy on fire (blaze) burns all over, forever.
	vec3 fire_e = vec3(0.0);
#ifndef GHOST
	float scorch_on = step(wrap_anim, -2.5) * step(-3.5, wrap_anim);
	float scorch_k = scorch_on * clamp(wrap_white, 0.0, 1.0);
	if (scorch_on > 0.5 || blaze > 0.0) {
		float rise = 1.0 - UV.y;
		float f1 = vnoise(vec2(UV.x * 7.0 + seed, UV.y * 4.0 + TIME * 2.6));
		float f2 = vnoise(vec2(UV.x * 15.0 - seed * 2.0, UV.y * 8.0 + TIME * 4.2));
		float lick = f1 * 0.65 + f2 * 0.35;
		if (scorch_on > 0.5) {
			float inward = 1.0 - max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;   // 0 at the rim, 1 in the centre
			float front = scorch_k * 1.25 - 0.10 - inward + (vnoise(UV * 6.0 + seed * 3.0) - 0.5) * 0.42;
			float burnt = smoothstep(-0.02, 0.06, front);
			float keep = clamp(glyph, 0.0, 1.0);
			vec3 cinder = mix(vec3(0.012, 0.014, 0.024), vec3(0.12, 0.17, 0.23), smoothstep(0.10, 0.75, front));
			base = mix(base, cinder, burnt * mix(0.95, 0.30, keep));
			fire_e += vec3(0.06, 0.30, 1.0) * exp(-front * front * 260.0) * (0.9 + 1.1 * f2);
			fire_e += mix(own_color, vec3(1.0, 0.86, 0.62), 0.45) * keep * (0.22 + 0.40 * scorch_k) * (0.75 + 0.25 * sin(TIME * (9.0 + 22.0 * scorch_k)));
		}
		float power = blaze * 0.9 + scorch_on * (0.45 + 0.35 * scorch_k);
		float tongue = smoothstep(0.58, 0.90, lick + (0.42 - rise) * 0.70) * clamp(power, 0.0, 1.0) * (1.0 - 0.7 * clamp(glyph, 0.0, 1.0) * scorch_on);
		vec3 flame = mix(vec3(0.01, 0.06, 0.50), vec3(0.10, 0.42, 1.0), smoothstep(0.45, 1.0, tongue));
		base = mix(base, flame * 0.5, tongue * 0.55);
		fire_e += flame * tongue * 0.62;
	}
#endif
	// gold special (creator 2026-12-20: the symbol must be clearly visible on it): the painted face becomes gold
	// leaf and the carved glyph turns dark bronze ink with a thin bright lip, so every symbol reads at a glance.
	if (gilded > 0.0) {
		float gf = clamp(gilded, 0.0, 1.0);
		float gm = clamp(glyph, 0.0, 1.0);
		vec3 leaf = base * 0.24 + gold * vec3(0.95, 0.72, 0.32) * (0.66 + fx.g * 0.34);
		base = mix(base, leaf, gf * fx.g);
		base = mix(base, vec3(0.050, 0.022, 0.009), gf * gm);
		base += gold * vec3(1.0, 0.90, 0.62) * gf * clamp(gm * (1.0 - gm) * 4.0, 0.0, 1.0) * 0.55;
	}
	// matched: the face warms in its own colour (no white wash)
	base = mix(base, base + own_color * 0.12 * fx.g, heat);
	base *= 1.0 - dim * 0.55;
	ALBEDO = mix(base, seal_col, seal_on);
	NORMAL_MAP = mix(face_nrm, seal_nrm, max(seal_on, steel_bar));
	float flan = metal * (1.0 - fx.g) * (1.0 - fx.r);   // glass (fx.g) and painted glyph (fx.r) stay dielectric
	ROUGHNESS = mix(mix(0.85, 0.35, gilded * fx.g), mix(0.3, 0.18, fx.g), metal);
#ifndef GHOST
	ROUGHNESS = mix(ROUGHNESS, 0.94, sand_cover * sand_film);
	ROUGHNESS = mix(ROUGHNESS, seal_rough, seal_on);
	NORMAL = normalize(NORMAL + vec3(sand_bump.x * 0.18, sand_bump.y * 0.22, 0.0));
#endif
	METALLIC = max(gilded * fx.g * 0.6, flan * 0.9);
	SPECULAR = 0.35;
#ifdef CHAMELEON
	NORMAL = normalize(NORMAL + vec3(ct.tilt * mix(1.0, 0.62, smoothstep(0.25, 0.75, glyph)) * max(ct.on, step(wrap_white, 7.5)), 0.0));
	ROUGHNESS = mix(ROUGHNESS, 0.46, ct.on);
	SPECULAR = mix(SPECULAR, 0.55, ct.on);
#endif
#ifdef SETFX
	NORMAL = normalize(NORMAL + vec3(sk.tilt, 0.0));
#endif
	if (steel > 0.5) {
		NORMAL = normalize(NORMAL + vec3(steel_tilt * steel_k, 0.0));
		ROUGHNESS = mix(ROUGHNESS, steel_rough, steel_k);
		METALLIC = mix(METALLIC, mix(mix(0.25, 0.04, steel_gl), 0.50, steel_bar), steel_k);
		SPECULAR = mix(0.35, 0.75, steel_k);
	}
	if (fair > 0.5) {
		NORMAL = normalize(NORMAL + vec3(fair_tilt, 0.0));
		ROUGHNESS = fair_rough;
		SPECULAR = mix(0.30, 0.80, fair_wet);
		vec3 fr = reflect(-VIEW, NORMAL);   // no reflection probe: the wet or polished parts mirror a dusk sky and the sun
		fair_e += (vec3(0.30, 0.26, 0.36) * smoothstep(0.05, 0.95, fr.y) * 0.22
			+ vec3(1.0, 0.90, 0.74) * smoothstep(0.90, 0.995, dot(fr, normalize(vec3(-0.42, 0.60, 0.68)))) * 0.42) * fair_wet;
	}
	AO = mix(mix(1.0, fx.b, 0.6), 1.0, seal_on);
	AO_LIGHT_AFFECT = 0.3;
	// light in the carving
	vec3 glyph_light = vec3(1.0, 0.78, 0.4) * glyph * (heat * 2.0 + glow * 1.4) * (1.0 - seal_on);
	if (wild > 0.0) {
		float h = fract(obj_pos.x * 0.8 + obj_pos.y * 0.6 + TIME * 0.35 + seed);
		vec3 rainbow = clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
		glyph_light += mix(vec3(1.0), rainbow, 0.75) * glyph * wild * 1.3;
	}
	// held: a gold rim on the arrises
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	// the sky catches the arrises that face up (cheap fresnel × up, as in the target frame)
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float sky = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5) * smoothstep(0.2, 0.8, wn.y);
	vec3 e = glyph_light + sky_rim * sky * 0.35 + mix(gold * 1.4, vec3(0.20, 0.27, 0.36), step(0.5, steel)) * rim * hover + vec3(1.0, 0.92, 0.75) * flash * 0.45;
	// Apep's scale breaking: red light leaks through growing cracks
#ifndef SETCRACK
	if (crack > 0.0) {
		vec2 q = UV * 9.0 + seed * 3.0;
		float n = abs(vnoise(q) - 0.5) + abs(vnoise(q * 2.1 + 7.0) - 0.5) * 0.5;
		float line = 1.0 - smoothstep(0.0, 0.03 + crack * 0.08, n);
		e += vec3(1.0, 0.25, 0.1) * line * crack * 4.0;
	}
#endif
	e += base * fx.g * night * 0.28 * (1.0 - seal_on);
	if (steel_k > 0.0) {
		// beaten metal mirrors a cold sky above it (there is no reflection probe): every dent and chamfer catches it
		vec3 rv = reflect(-VIEW, NORMAL);
		float up = smoothstep(-0.05, 0.80, rv.y);
		float hot = smoothstep(0.86, 0.99, dot(rv, normalize(vec3(-0.42, 0.60, 0.68))));
		vec3 cold = mix(base * mix(0.42, 0.20, steel_gl), vec3(0.30, 0.42, 0.56) * 0.50, steel_bar) * up
			+ vec3(0.84, 0.92, 1.0) * hot * mix(mix(0.18, 0.08, steel_gl), 0.42, steel_bar) + base * steel_gl * 0.10;
		e += cold * steel_k * (1.0 - dim * 0.7);
	}
	// coin block: a narrow glint crosses the struck gold diagonally (strong on the flan, soft on the glass);
	// gold special (sp = gold): the same shine uniform sweeps a warm glint over the gold leaf and its carved glyph
	if (shine > 0.0) {
		float d = (obj_pos.x + obj_pos.y) * 0.7071 - (shine * 1.6 - 0.8);
		float band = exp(-d * d * 90.0) * sin(shine * 3.14159);
		e += vec3(0.78, 0.89, 1.0) * band * steel_k * mix(0.55, 1.10, steel_bar);   // metal block: a cold white glint
		band *= 1.0 - step(0.5, steel);
		e += vec3(1.0, 0.86, 0.52) * band * (0.55 + 2.6 * (1.0 - fx.g) * (1.0 - fx.r));
		e += vec3(1.0, 0.88, 0.56) * band * gilded * (0.25 + 0.48 * fx.g);
	}
	EMISSION = e + fire_e + fair_e * (1.0 - dim * 0.6);
#ifdef CHAMELEON
	EMISSION += coat_e * (1.0 - dim * 0.7);
#endif
#ifdef SETFX
	EMISSION += sk.light * (1.0 - dim * 0.7);
#endif
#ifndef GHOST
	if (wrap_anim < -3.5) {
		float rf_chisel = step(1.001, sand_wear);
		float rf_kick = clamp(sand_wear - rf_chisel, 0.0, 1.0);
		if (COLOR.a > 0.5) {
			// Freshly split interior fracture face: high contrast inside radial cracks.
			float fn = vnoise(obj_pos.xy * 18.0 + obj_pos.z * 9.0 + seed);
			if (blaze > 0.5) {
				ALBEDO = mix(vec3(0.08, 0.34, 0.92), vec3(0.38, 0.84, 1.0), fn);
				EMISSION += vec3(0.14, 0.62, 1.0) * (1.8 + 2.8 * rf_kick);
			} else if (own_color.r > own_color.g + 0.12) {
				// Mummy: raw inner limestone + torn crimson linen
				ALBEDO = mix(vec3(0.11, 0.028, 0.022), vec3(0.52, 0.28, 0.20), fn);
			} else {
				// Stone: rough split granite core
				ALBEDO = mix(vec3(0.08, 0.08, 0.078), vec3(0.46, 0.45, 0.42), fn);
			}
			ROUGHNESS = 0.96;
			EMISSION += vec3(1.0, 0.82, 0.36) * rf_chisel * rf_kick * 2.2;
		} else if (rf_chisel > 0.5 && rf_kick > 0.01) {
			float rf_rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.8);
			EMISSION += vec3(1.0, 0.84, 0.42) * rf_rim * rf_kick * 1.4;
		}
	}
	if (wrap_anim < -1.5 && wrap_anim > -2.5) {
		// charging before the pulse: the whole face glows in its own splash colours
		EMISSION += seal_col * clamp(wrap_white, 0.0, 1.0) * (0.55 + 0.35 * sin(TIME * 30.0));
	}
	if (wrap_anim > 0.0) {
		EMISSION += vec3(1.0, 0.86, 0.6) * wrap_edge * 0.9;
	}
#endif
	// Anubis Duat Flames: blue embers flickering through the charred face + low-opacity flame tongues on top
	if (burn > 0.0) {
		float flick = 0.55 + 0.45 * sin(TIME * 5.2 + seed * 4.0);
		float en = vnoise(UV * 8.0 + seed) * 0.6 + vnoise(UV * 19.0 - TIME * 0.15) * 0.4;
		float veins = smoothstep(0.52, 0.90, en) * 0.45 + glyph * 0.85;
		EMISSION += (vec3(0.02, 0.10, 0.65) * (0.10 + veins * 1.1) + vec3(0.18, 0.42, 1.0) * pow(veins, 2.0) * 0.55) * flick * burn;
		float frise2 = 1.0 - UV.y;
		float fmask = smoothstep(0.34, 0.92, frise2 * 0.82
			+ vnoise(vec2(UV.x * 5.0 + seed, frise2 * 2.6 - TIME * 1.9)) * 0.42
			+ vnoise(vec2(UV.x * 11.0 - seed * 2.0, frise2 * 5.2 - TIME * 2.8)) * 0.22 - 0.26);
		EMISSION += vec3(0.10, 0.32, 1.0) * fmask * flick * 0.60 * burn;
	}
#ifdef SETCRACK
	ALBEDO = crack_paint(ALBEDO, crk, vnoise(obj_pos.xy * 21.0 + seed));
	NORMAL = normalize(NORMAL + vec3(crk.lean * (1.0 - crk.gap), 0.0));
	ROUGHNESS = mix(ROUGHNESS, 0.95, max(crk.gap, crk.edge));
	EMISSION = EMISSION * (1.0 - crk.gap) + vec3(1.0, 0.155, 0.022) * crk.fresh * 1.3;
#endif
	// crumbling: noise eats the stone from the arrises inward, ember edge
	if (dissolve > 0.0) {
		float n = vnoise(UV * 14.0 + seed * 5.0) * 0.7 + vnoise(UV * 41.0) * 0.3;
		float edge_d = 1.0 - fx.g * 0.4;
		float cut = n * 0.85 + edge_d * 0.15 - (1.0 - dissolve);
		if (cut > 0.0) {
			discard;
		}
		EMISSION += own_color * 3.0 * smoothstep(-0.08, 0.0, cut);
	}
#ifdef GHOST
	float a = 1.0 - fade;
	if (gmode > 2.5) {
		// one half of a cleaved stone: the other side of the plane is gone, the cut face glows
		float sd = dot(obj_pos, cleave.xyz) * cleave.w;
		if (sd < 0.0) { discard; }
		EMISSION += own_color * 2.5 * smoothstep(0.06, 0.0, sd) * (1.0 - fade);
	} else if (gmode > 1.5) {
		float n = vnoise(UV * 16.0 + seed * 5.0) * 0.65 + vnoise(UV * 47.0) * 0.35;
		float c = n - prog;
		if (c < 0.0) { discard; }
		EMISSION += own_color * 3.0 * smoothstep(0.08, 0.0, c);
	} else if (gmode > 0.5) {
		// sand: the stone runs away from the top down, a gold line at the edge
		float h = obj_pos.y + (vnoise(UV * 22.0 + seed) - 0.5) * 0.18;
		float line = mix(0.55, -0.6, prog);
		if (h > line) { discard; }
		EMISSION += vec3(1.0, 0.78, 0.4) * 2.2 * smoothstep(0.07, 0.0, line - h);
	}
	ALPHA = a;
#endif
}
