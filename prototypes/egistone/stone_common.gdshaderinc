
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
}

void fragment() {
	vec4 fx = texture(fx_tex, UV);
	float glyph = fx.r;
	vec3 base = texture(albedo_tex, UV).rgb;
	// Anubis walking mummy: the painted bandage cut tinted to the block's own colour (white for the universal one)
	if (wrap > 0.0) {
		float wlum = dot(base, vec3(0.299, 0.587, 0.114));
		vec3 tinted = own_color * (0.30 + wlum * 1.75);
		base = mix(base, tinted, 0.88 * wrap);
	}
	// Anubis Duat Flames: charred black-blue body; the embers glow blue in EMISSION below
	if (burn > 0.0) {
		float char_n = vnoise(UV * 6.0 + seed * 3.0);
		vec3 charred = vec3(0.006, 0.008, 0.02) + own_color * 0.05 * char_n
			+ vec3(0.01, 0.035, 0.12) * smoothstep(0.45, 0.9, char_n);
		base = mix(base, charred, 0.97 * burn);
	}
	// gold special: the paint becomes gold leaf
	base = mix(base, base * 0.35 + gold * vec3(0.85, 0.7, 0.42) * (0.6 + fx.g * 0.4), gilded * fx.g);
	// matched: the face warms in its own colour (no white wash)
	base = mix(base, base + own_color * 0.12 * fx.g, heat);
	base *= 1.0 - dim * 0.55;
	ALBEDO = base;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	float flan = metal * (1.0 - fx.g) * (1.0 - fx.r);   // glass (fx.g) and painted glyph (fx.r) stay dielectric
	ROUGHNESS = mix(mix(0.85, 0.35, gilded * fx.g), mix(0.3, 0.18, fx.g), metal);
	METALLIC = max(gilded * fx.g * 0.6, flan * 0.9);
	SPECULAR = 0.35;
	AO = mix(1.0, fx.b, 0.6);
	AO_LIGHT_AFFECT = 0.3;
	// light in the carving
	vec3 glyph_light = vec3(1.0, 0.78, 0.4) * glyph * (heat * 2.0 + glow * 1.4);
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
	e += base * fx.g * night * 0.28;
	// coin block: a narrow glint crosses the struck gold diagonally (strong on the flan, soft on the glass)
	if (shine > 0.0) {
		float d = (obj_pos.x + obj_pos.y) * 0.7071 - (shine * 1.6 - 0.8);
		float band = exp(-d * d * 90.0) * sin(shine * 3.14159);
		e += vec3(1.0, 0.86, 0.52) * band * (0.55 + 2.6 * (1.0 - fx.g) * (1.0 - fx.r));
	}
	EMISSION = e;
	// Anubis Duat Flames: blue embers flickering through the charred face and its carved glyph
	if (burn > 0.0) {
		float flick = 0.55 + 0.45 * sin(TIME * 5.2 + seed * 4.0);
		float en = vnoise(UV * 8.0 + seed) * 0.6 + vnoise(UV * 19.0 - TIME * 0.15) * 0.4;
		float veins = smoothstep(0.52, 0.90, en) * 0.45 + glyph * 0.85;
		EMISSION += (vec3(0.02, 0.10, 0.65) * (0.10 + veins * 1.1) + vec3(0.18, 0.42, 1.0) * pow(veins, 2.0) * 0.55) * flick * burn;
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
