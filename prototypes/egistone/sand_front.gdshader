// Sand at the board's foot, modelled in Blender (tools/art/sand_front.blend): drifts banked on the rock bases at
// the angle of repose, sand heaped on the stone row, a light mesh (2.5k tris, 0.25 grid) over what the camera sees: the swells are ~2 m long,
// so that grid carries them; the fine ripples are per pixel.
// The MODEL moves: the vertex stage rolls swells of sand across the surface like waves, and the asymmetric wind
// ripples (long stoss, steep lee, Wikipedia "Ripple marks") ride on them and crawl downwind. The stones' foot
// only ever rises, so the buried next row stays covered. Mask (baked AO in G, drift slope in B).
// On top of the moving surface: wind streamers in gusts (veils that meander downwind) and Journey-style glints
// (GDC 2013, J. Edwards via A. Zucconi: rare, very bright grains).
shader_type spatial;
render_mode cull_back;

uniform sampler2D mask : filter_linear_mipmap, repeat_disable;
uniform vec3 crest : source_color = vec3(0.925, 0.725, 0.51);
uniform vec3 trough : source_color = vec3(0.82, 0.58, 0.39);
uniform vec3 drift_col : source_color = vec3(0.95, 0.78, 0.58);
uniform float dusk = 0.0;
uniform vec3 dusk_crest : source_color = vec3(0.431, 0.302, 0.51);
uniform vec3 dusk_trough : source_color = vec3(0.278, 0.18, 0.369);
uniform float wind = 1.0;                      // 0 = still sand
uniform vec2 wind_dir = vec2(0.86, -0.51);     // world xz, downwind: left to right, a little into the well
uniform float swell_amp = 0.11;               // height of the rolling sand waves
uniform float swell_len = 2.2;
uniform float swell_speed = 1.1;               // world units per second
uniform float ripple_amp = 0.03;
uniform float ripple_len = 0.3;
uniform float ripple_speed = 0.35;             // crests per second
uniform float glint = 1.0;
uniform float alpha = 1.0;                     // < 1 = translucent dune (sand option 1: backdrop shows through)

varying highp vec3 wpos;   // highp: world coords reach |y| ≈ 13, half precision stair-stepped every line drawn from them
varying float v_crest;

// highp: on the Mobile renderer half precision gave each side of a noise cell a different corner value and broke the ripples
float hash2(highp vec2 p) {
	highp vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float vnoise(highp vec2 p) {
	highp vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), u.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), u.x), u.y);
}
float fbm(highp vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 3; i++) { s += a * vnoise(p); p = p * 2.03 + 1.7; a *= 0.5; }
	return s;
}

// asymmetric profile: long convex stoss (78 %), short steep lee, rounded crest. 0 trough → 1 crest
float asym(float t) {
	if (t < 0.78) {
		return sin(t / 0.78 * 1.5708);
	}
	return 1.0 - pow((t - 0.78) / 0.22, 0.55);
}

// The rolling swells (geometry): height offset at world xz (x) and the swell's crest 0..1 (y).
vec2 sand_wave(vec2 p, float drift, float foot) {
	vec2 wd = normalize(wind_dir);
	float along = dot(p, wd);
	float across = dot(p, vec2(-wd.y, wd.x));
	float warp = fbm(p * 0.3) * 0.9;
	// a long swell train with gently bent crests, and a weaker shorter one at an angle, both rolling downwind
	float s1 = fract(along / swell_len + warp * 0.3 + sin(across * 0.7) * 0.12 - TIME * wind * swell_speed / swell_len);
	float s2 = fract((along * 0.85 + across * 0.5) / (swell_len * 0.6) + warp * 0.2 - TIME * wind * swell_speed * 1.25 / (swell_len * 0.6));
	float sw = asym(s1) * (0.75 + 0.25 * fbm(p * 0.5 + 9.0)) + asym(s2) * 0.22;
	float h = (sw - 0.55) * swell_amp * (1.0 + drift * 0.8);
	// at the stones' foot the sand may heave but never sink below the bake (the next row stays buried)
	h = mix(h, max(h, 0.0) * 0.6, foot);
	return vec2(h, asym(s1));
}

// The wind ripples (per pixel): crawl downwind; returns the slope (world xz) and the profile 0..1.
vec3 ripple_at(highp vec2 p, float drift) {
	vec2 wd = normalize(wind_dir);
	float along = dot(p, wd);
	highp float phase = along / ripple_len + fbm(p * 0.4) * 2.2 + fbm(p * 1.3 + 5.0) * 0.35 - TIME * wind * ripple_speed;
	float t = fract(phase);
	float dh = t < 0.78 ? cos(t / 0.78 * 1.5708) * 1.5708 / 0.78 : -0.55 * pow(max((t - 0.78) / 0.22, 0.02), -0.45) / 0.22;
	float amp = ripple_amp * (0.55 + 0.9 * clamp(fbm(p * 0.6 + 4.0), 0.0, 1.0)) * (1.0 - drift * 0.8);
	vec2 g = dh * amp / ripple_len * wd;
	return vec3(g, asym(t));
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos = w;
	v_crest = 0.5;
	// graphics option "wind and moving sand" off (wind = 0): the still drift shape, no wave maths
	if (wind >= 0.001) {
		vec3 m = textureLod(mask, UV, 0.0).rgb;
		float inboard = smoothstep(-0.6, 0.2, w.x) * smoothstep(6.6, 5.8, w.x);
		float foot = smoothstep(0.9, -0.05, w.z - 0.78) * inboard;
		vec2 hw = sand_wave(w.xz, m.b, foot);
		// normal of the moving surface by central differences
		float e = 0.08;
		float hx = sand_wave(w.xz + vec2(e, 0.0), m.b, foot).x - sand_wave(w.xz - vec2(e, 0.0), m.b, foot).x;
		float hz = sand_wave(w.xz + vec2(0.0, e), m.b, foot).x - sand_wave(w.xz - vec2(0.0, e), m.b, foot).x;
		vec3 base_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 n = normalize(base_n + vec3(-hx / (2.0 * e), 0.0, -hz / (2.0 * e)));
		VERTEX += (inverse(MODEL_MATRIX) * vec4(0.0, hw.x, 0.0, 0.0)).xyz;
		NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(n, 0.0)).xyz);
		wpos = w + vec3(0.0, hw.x, 0.0);
		v_crest = hw.y;
	}
}

void fragment() {
	vec3 m = texture(mask, UV).rgb;
	float d = smoothstep(0.0, 1.0, dusk);
	// wind streamers: gust envelope (slow, broad) × meandering veils (fast, stretched downwind)
	vec2 wd = normalize(wind_dir);
	vec2 q = vec2(dot(wpos.xz, wd), dot(wpos.xz, vec2(-wd.y, wd.x)));
	float gust = smoothstep(0.3, 0.75, vnoise(vec2(q.x * 0.35 - TIME * 0.7, q.y * 0.6 + 3.0)));
	float qy = q.y + sin(q.x * 1.1 - TIME * 1.1) * 0.18 + (vnoise(vec2(q.x * 0.6 - TIME * 0.9, q.y * 0.8)) - 0.5) * 0.5;
	float str = vnoise(vec2(q.x * 1.2 - TIME * 3.0, qy * 6.5)) * vnoise(vec2(q.x * 0.7 - TIME * 2.1 + 7.0, qy * 3.2));
	float streak = smoothstep(0.2, 0.55, str) * gust * wind;
	vec3 rp = ripple_at(wpos.xz, m.b);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	nw = normalize(nw + vec3(-rp.x, 0.0, -rp.y) * (1.0 - streak * 0.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	float smoke = streak * (0.45 + 0.55 * rp.z) + streak * m.b * 0.8;
	// swell crests catch fresh, paler sand; troughs hold the darker coarse grains
	vec3 c = mix(mix(trough, dusk_trough, d), mix(crest, dusk_crest, d), smoothstep(0.1, 0.9, v_crest * 0.5 + rp.z * 0.5));
	c = mix(c, mix(drift_col, dusk_crest * 1.1, d), m.b * 0.5);
	c *= mix(0.78, 1.0, m.g);
	c = mix(c, mix(drift_col * 1.12, dusk_crest * 1.3, d), clamp(smoke, 0.0, 1.0) * 0.6);
	ALBEDO = c;
	AO = m.g;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	// glints: one grain in many, flickering with the view; brighter on the crests
	vec2 cell = floor(UV * vec2(2048.0, 1536.0) * 0.5);
	float h = hash2(cell);
	float tw = 0.5 + 0.5 * sin(TIME * 1.7 + h * 40.0 + dot(VIEW, vec3(23.0, 17.0, 11.0)));
	float g = step(0.997, h) * smoothstep(0.6, 1.0, tw) * smoothstep(0.3, 0.9, rp.z) * m.g;
	EMISSION = vec3(1.0, 0.86, 0.62) * (g * 0.9 * glint + clamp(smoke, 0.0, 1.0) * 0.07) * (1.0 - d * 0.6);
	ALPHA = alpha;
}
