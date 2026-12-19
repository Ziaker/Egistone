// Eroded desert sandstone for the well (back wall, flanking rock, sand-buried ledges).
// Reference craft: Arzach's eroded rock (strata, stippled shade, warm ochre against a cool sky) and Sable's
// readability layers (light first, then distance haze, then ink lines). docs/art-references.md §1 and §10.
shader_type spatial;
render_mode cull_back, ambient_light_disabled;
uniform vec3 shade_col : source_color = vec3(0.47, 0.42, 0.62);

uniform vec3 sand_light : source_color = vec3(0.86, 0.62, 0.40);
uniform vec3 sand_dark : source_color = vec3(0.66, 0.40, 0.27);
uniform vec3 band_col : source_color = vec3(0.78, 0.48, 0.32);
uniform vec3 ink : source_color = vec3(0.165, 0.122, 0.102);
uniform vec3 haze_col : source_color = vec3(0.78, 0.70, 0.78);
uniform float strata = 2.2;       // bands per world unit
uniform float displace = 0.0;     // vertex relief (for subdivided planes)
uniform float haze_start = 6.0;
uniform float haze_end = 40.0;
uniform float stipple = 1.0;
uniform float sun_share = 1.0;    // how much direct sun reaches this surface (the well's back wall sits in the rim's shade)

varying vec3 wpos;
varying float vdist;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * vnoise(p); p = p * 2.03 + 1.7; a *= 0.5; }
	return s;
}
// strata profile: each band is a ledge with an undercut below it
float ledge(float y) {
	float f = fract(y);
	return smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.75, 1.0, f) * 0.6);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (displace > 0.0) {
		float y = w.y * strata + fbm(w.xz * 0.7) * 0.8;
		float d = ledge(y) * 0.6 + fbm(w.xy * 1.3) * 0.7;
		VERTEX += NORMAL * d * displace;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vdist = length((VIEW_MATRIX * vec4(wpos, 1.0)).xyz);
}

void fragment() {
	vec2 p = vec2(wpos.x + wpos.z * 0.7, wpos.y);
	float wob = fbm(p * vec2(0.6, 1.4)) * 0.9;
	float y = wpos.y * strata + wob;
	float band = fract(y);
	float bid = floor(y);
	// each stratum has its own tint; thin dark seams between them
	vec3 c = mix(sand_light, band_col, hash(vec2(bid, 3.0)) * 0.8);
	c = mix(c, sand_dark, smoothstep(0.82, 1.0, band) * 0.55);
	// desert varnish: dark streaks running down from the ledges
	float streak = smoothstep(0.62, 0.9, vnoise(vec2(p.x * 3.2, p.y * 0.35))) * smoothstep(0.0, 0.6, band);
	c = mix(c, sand_dark * 0.8, streak * 0.35);
	c *= 0.92 + 0.12 * fbm(p * 6.0);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// ink: seams along the strata, broken like a pen line
	float seam = smoothstep(0.035, 0.0, abs(band - 0.985)) * step(0.35, vnoise(p * vec2(2.5, 9.0)));
	ALBEDO = mix(ALBEDO, ink, seam * 0.75);
	// distance haze (Sable: the biggest single readability gain)
	float hz = smoothstep(haze_start, haze_end, vdist);
	ALBEDO = mix(ALBEDO, haze_col, hz * 0.85);
	EMISSION = haze_col * hz * 0.25;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.18, ndl) * ATTENUATION * sun_share;
	// Moebius stipple in the shade: dots get denser where the light falls off
	vec2 sp = FRAGCOORD.xy / 2.5;
	float dots = step(hash(floor(sp)), (1.0 - lit) * 0.38 * stipple);
	vec3 shade = shade_col * 0.9 * (1.0 - dots * 0.4);
	DIFFUSE_LIGHT += ALBEDO * mix(shade, LIGHT_COLOR, lit) / 3.14159 * 3.14159 * 0.5;
}
