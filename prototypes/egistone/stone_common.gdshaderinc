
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

instance uniform float flash : instance_index(0) = 0.0;     // white-hot hit (impact)
instance uniform float heat : instance_index(1) = 0.0;      // matched: the glyph fills with light, the face warms in its own colour
instance uniform float glow : instance_index(2) = 0.0;      // soft glyph glow (hint, special)
instance uniform float hover : instance_index(3) = 0.0;     // held by the finger
instance uniform float dim : instance_index(4) = 0.0;
instance uniform float gilded : instance_index(5) = 0.0;    // gold special
instance uniform float wild : instance_index(6) = 0.0;      // wild special: prismatic glyph
instance uniform float crack : instance_index(7) = 0.0;     // Apep's scale breaking
instance uniform float dissolve : instance_index(8) = 0.0;  // crumbling away
instance uniform float alarm : instance_index(9) = 0.0;     // danger rows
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

void vertex() {
	obj_pos = VERTEX;
#ifndef GHOST
	// Negative seal block (creator's pick C "Bulla de Argila", 2026-12-19): wrap_anim = -1 marks the seal material and
	// wrap_white carries hits / 6 (0..1). The three stone pieces (vertex color r = piece id: 0 top, 0.25 bottom-left,
	// 0.5 bottom-right) slide apart and tilt as the block cracks, leaving real gaps through the block.
	if (wrap_anim < -0.5) {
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
	float sand_cover = 0.0;
	vec2 sand_bump = vec2(0.0);
	float seal_on = 0.0;
	vec3 seal_col = vec3(0.6);
	vec3 seal_nrm = vec3(0.5, 0.5, 1.0);
	float seal_rough = 0.9;
#ifndef GHOST
	float wrap_edge = 0.0;
	// Negative seal block (creator's pick C "Bulla de Argila", 2026-12-19): the universal grey stone block (no glyph,
	// no symbol colour) tied with crossed hemp ropes and sealed by a lumpy terracotta bulla stamped with two pressed
	// rings + shen bar + boss; jagged cracks spread across the clay as it is tapped (wrap_white = hits / 6).
	if (wrap_anim < -0.5) {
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
		vec3 lin = mix(ownL, vec3(0.84, 0.80, 0.72), wrap_white);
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
	NORMAL_MAP = mix(texture(normal_tex, UV).rgb, seal_nrm, seal_on);
	float flan = metal * (1.0 - fx.g) * (1.0 - fx.r);   // glass (fx.g) and painted glyph (fx.r) stay dielectric
	ROUGHNESS = mix(mix(0.85, 0.35, gilded * fx.g), mix(0.3, 0.18, fx.g), metal);
#ifndef GHOST
	ROUGHNESS = mix(ROUGHNESS, 0.94, sand_cover * sand_film);
	ROUGHNESS = mix(ROUGHNESS, seal_rough, seal_on);
	NORMAL = normalize(NORMAL + vec3(sand_bump.x * 0.18, sand_bump.y * 0.22, 0.0));
#endif
	METALLIC = max(gilded * fx.g * 0.6, flan * 0.9);
	SPECULAR = 0.35;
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
	vec3 e = glyph_light + sky_rim * sky * 0.35 + gold * rim * hover * 1.4 + vec3(1.0, 0.92, 0.75) * flash * 0.45;
	e += vec3(1.0, 0.18, 0.08) * rim * alarm * (0.6 + 0.4 * sin(TIME * 9.0));
	// Apep's scale breaking: red light leaks through growing cracks
	if (crack > 0.0) {
		vec2 q = UV * 9.0 + seed * 3.0;
		float n = abs(vnoise(q) - 0.5) + abs(vnoise(q * 2.1 + 7.0) - 0.5) * 0.5;
		float line = 1.0 - smoothstep(0.0, 0.03 + crack * 0.08, n);
		e += vec3(1.0, 0.25, 0.1) * line * crack * 4.0;
	}
	e += base * fx.g * night * 0.28 * (1.0 - seal_on);
	// coin block: a narrow glint crosses the struck gold diagonally (strong on the flan, soft on the glass);
	// gold special (sp = gold): the same shine uniform sweeps a warm glint over the gold leaf and its carved glyph
	if (shine > 0.0) {
		float d = (obj_pos.x + obj_pos.y) * 0.7071 - (shine * 1.6 - 0.8);
		float band = exp(-d * d * 90.0) * sin(shine * 3.14159);
		e += vec3(1.0, 0.86, 0.52) * band * (0.55 + 2.6 * (1.0 - fx.g) * (1.0 - fx.r));
		e += vec3(1.0, 0.88, 0.56) * band * gilded * (0.25 + 0.48 * fx.g);
	}
	EMISSION = e;
#ifndef GHOST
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
