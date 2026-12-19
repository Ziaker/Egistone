// Sandstone of the well, soft-lit (creator's filter 1). Port of the target frame's rock material
// (tools/art/target_frame.py rock_material): per-stratum tint (vertex colour R on the side walls, hashed strata
// on the back wall), darker foot under each ledge, broken ink seams, faint stipple, sand settled on every ledge
// top, shadow-dark undersides. Standard PBR light (sun + violet ambient) does the rest.
shader_type spatial;
render_mode cull_back;

uniform vec3 light_col : source_color = vec3(0.77, 0.54, 0.39);
uniform vec3 band_col : source_color = vec3(0.69, 0.47, 0.34);
uniform vec3 dark_col : source_color = vec3(0.42, 0.27, 0.22);
uniform vec3 seam_col : source_color = vec3(0.23, 0.16, 0.13);
uniform vec3 ledge_col : source_color = vec3(0.91, 0.74, 0.53);
uniform vec3 under_col : source_color = vec3(0.23, 0.16, 0.15);
uniform bool vertex_tint = true;
uniform float stipple = 0.3;
// Item 9 dusk: side walls sink to deep umber, the board's back wall turns a glinting lapis blue.
uniform float dusk = 0.0;
uniform bool is_back = false;
uniform vec3 dusk_light : source_color = vec3(0.56, 0.36, 0.24);
uniform vec3 dusk_dark : source_color = vec3(0.36, 0.22, 0.15);
uniform vec3 night_back : source_color = vec3(0.067, 0.133, 0.29);
uniform vec3 night_sheen : source_color = vec3(0.35, 0.55, 1.0);

// Low-poly walls (< 1,500 tris, creator's cap): the slab relief is baked into a tangent-space normal map
// (tools/art/well_lowpoly.blend) and drives both the light and the ledge/underside colouring.
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform bool use_nmap = false;

varying highp vec3 wpos;   // highp: world coords reach |y| ≈ 13, half precision stair-stepped every line drawn from them
varying vec3 wnrm;
varying float tint;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), u.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), u.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}
float fbm3(vec3 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * vnoise3(p); p = p * 2.03 + 1.7; a *= 0.5; }
	return s;
}

// Strata warp read from a tileable fbm texture (assets/art/well/strata_noise.png, spectral synthesis): organic
// like the original procedural noise, but continuous at every pixel — the sin-hash value noise came out in
// blocks on this renderer (reduced precision in the hash) and stair-stepped every line drawn from it.
uniform sampler2D strata_noise : filter_linear_mipmap, repeat_enable;
float nz(vec2 p) {
	return texture(strata_noise, p).r;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	tint = COLOR.r;
}

void fragment() {
	vec3 wn = wnrm;
	if (use_nmap) {
		// normal-map compression keeps only RG: rebuild Z
		vec3 tn = vec3(texture(normal_tex, UV).rg * 2.0 - 1.0, 0.0);
		tn.z = sqrt(max(0.0, 1.0 - dot(tn.xy, tn.xy)));
		vec3 vn = normalize(TANGENT * tn.x + BINORMAL * tn.y + NORMAL * tn.z);
		NORMAL = vn;
		wn = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	}
	// the back wall's strata ignore its depth: its relief is stepped, and a 3D noise jumped at every step
	vec2 sp = is_back ? wpos.xy : vec2(wpos.x + wpos.z * 0.8, wpos.y);
	float zz = wpos.y * 0.9 + nz(sp * 0.8 / 6.0) * 1.4;
	float band = fract(zz);
	// anti-aliasing: lines are drawn from their distance to the line centre measured in pixels (fwidth), so
	// they stay smooth at any scale; the band edge fades over one pixel instead of snapping
	float fw = max(fwidth(zz), 1e-4);
	float wrap = clamp((1.0 - band) / fw, 0.0, 1.0);
	float t = vertex_tint ? tint : mix(hash(vec2(floor(zz) + 1.0, 3.0)), hash(vec2(floor(zz), 3.0)), wrap);
	vec3 c = mix(light_col, band_col, t);
	c = mix(c, dark_col, smoothstep(0.8, 1.0, band) * wrap * 0.6);
	float sn = nz(sp * 6.0 / 6.0 + 0.37);
	float ds = abs(fract(zz - 0.97 + 0.5) - 0.5);          // distance (in strata) to the seam centre
	float seam = (1.0 - smoothstep(0.012, 0.012 + fw * 1.2, ds)) * mix(0.3, 1.0, smoothstep(0.35, 0.65, sn));
	c = mix(c, seam_col, seam);
	// stipple specks: round dots a few pixels wide, faded out where they would shrink below a pixel
	vec3 cp = wpos * 30.0;
	vec3 cell = floor(cp);
	float r = length(fract(cp) - 0.5);
	float pw = max(length(fwidth(cp)), 1e-4);
	float dots = step(0.93, hash3(cell)) * (1.0 - smoothstep(0.22 - pw, 0.22 + pw, r)) * stipple * (1.0 - smoothstep(0.35, 0.8, pw));
	c *= 1.0 - dots;
	// sand settled on every ledge, shadow-dark undersides
	c = mix(c, ledge_col, smoothstep(0.55, 0.8, wn.y));
	c = mix(c, under_col, smoothstep(-0.3, -0.7, wn.y));
	float d = smoothstep(0.0, 1.0, dusk);
	if (is_back) {
		// polished lapis at night: deep blue strata with a soft sheen that slowly climbs the wall (no point
		// sparkles: they read as a starfield, which the creator rejected)
		vec3 nb = night_back * mix(0.85, 1.2, t) * (1.0 - seam * 0.5);
		c = mix(c, nb, d);
		float sweep = exp(-pow((fract(wpos.y * 0.07 - TIME * 0.035) - 0.5) * 5.0, 2.0));
		float strata = 0.55 + 0.45 * smoothstep(0.2, 0.0, abs(band - 0.5));
		EMISSION = night_sheen * (0.05 + 0.09 * sweep * strata) * d;
		ROUGHNESS = mix(1.0, 0.45, d);
		SPECULAR = mix(0.1, 0.5, d);
	} else {
		vec3 dc = mix(dusk_light, dusk_dark, clamp(t + smoothstep(0.8, 1.0, band) * 0.6, 0.0, 1.0));
		c = mix(c, dc * (1.0 - dots) * mix(1.0, 0.6, seam), d);
		ROUGHNESS = 1.0;
		SPECULAR = 0.1;
	}
	ALBEDO = c;
}
