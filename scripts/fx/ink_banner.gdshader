shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Wet ink of the ink-wave banner. The fluid itself is baked (tools/art/ink_banner_sim.py); this only turns its thickness into a crisp, lit, wet surface with a soft shadow.

uniform sampler2D tex : filter_linear, repeat_disable;
uniform float frame = 0.0;
uniform vec2 grid = vec2(6.0, 13.0);
uniform vec2 px = vec2(760.0, 400.0);           // size of the picture on screen
uniform float t = 0.0;
const vec3 NIGHT = vec3(0.072, 0.074, 0.165);

vec4 ink(vec2 uv) {
	vec2 half_px = 0.5 / (px * 0.5);
	vec2 cell = vec2(mod(floor(frame), grid.x), floor(floor(frame) / grid.x));
	return texture(tex, (cell + clamp(uv, half_px, 1.0 - half_px)) / grid);
}

float body(float a, float lo) {
	float w = max(fwidth(a), 0.02);
	return smoothstep(lo - w, lo + w, a);
}

void fragment() {
	vec4 c = ink(UV);
	float lo = 0.40 + 0.75 * smoothstep(0.90, 0.985, UV.y + 0.012 * sin(UV.x * 61.0) + 0.018 * sin(UV.x * 23.0 + 1.0));   // the ink runs out in points, never at the picture's edge
	// slope of the surface: two rings, a tight one for the rim and a wide one for the belly of the ink
	vec2 n = vec2(0.0);
	for (int i = 0; i < 8; i++) {
		float an = float(i) * 0.7853982;
		vec2 dir = vec2(cos(an), sin(an));
		float r1 = 5.0;
		float r2 = 13.0;
		float a1 = ink(UV + dir * r1 / px).a;
		float a2 = ink(UV + dir * r2 / px).a;
		n -= dir * (a1 * 0.55 + a2 * 0.75);
	}
	vec2 p = UV * px;
	// slow swell on the open surface, so the highlights travel
	vec2 swell = vec2(sin(p.x * 0.030 + p.y * 0.021 - t * 5.0) + 0.6 * sin(p.x * 0.071 - p.y * 0.034 + t * 3.1),
		sin(p.x * 0.024 - p.y * 0.055 + t * 4.2) + 0.6 * sin(p.x * 0.052 + p.y * 0.047 - t * 3.7));
	vec3 nn = normalize(vec3(n * 0.95 + swell * 0.055, 1.0));
	float a = body(c.a, lo);
	vec3 col = c.rgb;
	float lamb = dot(nn, normalize(vec3(-0.42, -0.72, 0.66)));
	col *= 0.62 + 0.52 * clamp(lamb, 0.0, 1.0);
	col = mix(NIGHT, col, smoothstep(lo, lo + 0.26, c.a) * 0.88 + 0.12);        // the rim is the darkest ink
	vec3 hv = normalize(vec3(-0.42, -0.72, 1.55));
	float spec = pow(max(dot(nn, hv), 0.0), 90.0);
	float sheen = pow(max(dot(nn, normalize(vec3(0.10, -0.95, 1.0))), 0.0), 16.0);
	float bounce = pow(max(dot(nn, normalize(vec3(0.35, 0.90, 0.75))), 0.0), 9.0);
	col += vec3(1.0, 0.97, 0.90) * spec * 0.95 + vec3(1.0, 0.72, 0.50) * sheen * 0.30 + vec3(0.95, 0.42, 0.24) * bounce * 0.22;   // sky above, red rock below
	float sh = smoothstep(lo - 0.22, lo + 0.25, ink(UV - vec2(5.0, 11.0) / px).a) * 0.42 * (1.0 - a);
	COLOR = vec4(clamp(col, 0.0, 1.0) * a + vec3(0.03, 0.02, 0.07) * sh, a + sh);
}
