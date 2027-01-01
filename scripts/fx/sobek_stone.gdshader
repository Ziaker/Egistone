shader_type spatial;
render_mode cull_back, depth_draw_opaque;
#include "res://scripts/fx/sobek_stone.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;

void vertex() {
	opos = VERTEX;
	rim = 0.0;
	if (mode == 1) {
		vec3 a = worn(VERTEX, k_wear, k_seed);
		vec3 t = normalize(cross(NORMAL, abs(NORMAL.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 b = cross(NORMAL, t);
		vec3 pa = worn(VERTEX + t * 0.03, k_wear, k_seed) - a;
		vec3 pb = worn(VERTEX + b * 0.03, k_wear, k_seed) - a;
		vec3 n = cross(pa, pb);
		if (length(n) > 1e-6) { NORMAL = normalize(mix(NORMAL, normalize(n) * sign(dot(n, NORMAL) + 1e-5), k_wear)); }
		vec2 q = clamp(VERTEX.xy / 0.485, vec2(-1.0), vec2(1.0));
		rim = length(vec2(q.x * sqrt(1.0 - q.y * q.y * 0.5), q.y * sqrt(1.0 - q.x * q.x * 0.5)));
		VERTEX = a;
	}
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float n = vn(opos.xy * 5.0 + k_seed * 1.7);
	float n2 = vn(opos.xy * 16.0 + k_seed * 3.1 + opos.z * 7.0);
	float shine = 0.0;
	float rough = 0.85;
	if (mode == 0) {
		float d = melt_at(opos.xy, TIME);
		if (d > 0.004) { discard; }
		c *= mix(vec3(1.0), vec3(0.50, 0.60, 0.70), k_wet * (0.70 + n * 0.3));
		float px = opos.x - 0.10 - sin(opos.y * 9.0) * 0.012;
		float run = smoothstep(0.030, 0.012, abs(px)) * smoothstep(0.42, 0.37, opos.y) * k_wet;
		c *= mix(vec3(1.0), vec3(0.50, 0.66, 0.74), run * 0.8);
		shine = smoothstep(0.10, 0.0, abs(opos.x * 0.75 + opos.y - fract(TIME * 1.7) * 2.4 + 0.9 + (n - 0.5) * 0.25)) * k_wet * smoothstep(0.35, 0.60, n2) * 0.30;
		c *= mix(1.0, 0.55, smoothstep(-0.10, 0.0, d));
		rough = mix(0.85, 0.45, k_wet);
	} else {
		float m = smoothstep(0.965, 1.01, rim + (n - 0.5) * 0.34) * k_wear;
		vec3 raw = mix(vec3(0.296, 0.141, 0.069), vec3(0.672, 0.392, 0.202), smoothstep(0.32, 0.66, n2));
		c = mix(c, raw, m);
		c = mix(c, vec3(0.074, 0.030, 0.018), clamp(m * (1.0 - m) * 4.0, 0.0, 1.0) * 0.55);
		c = mix(c, pow(c, vec3(1.25)) * vec3(0.84, 0.90, 0.98), k_wet * 0.8);
		rough = 0.85 - k_wet * 0.45;
		shine = k_wet * k_wear * smoothstep(0.94, 0.985, dot(normalize(NORMAL), normalize(vec3(-0.46, 0.56, 0.69)))) * (0.15 + 0.45 * n);
	}
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.7, k_wear);
	ALBEDO = c * (1.0 - k_dim);
	ROUGHNESS = rough;
	SPECULAR = mix(0.35, 0.6, k_wet);
	EMISSION = vec3(0.80, 0.97, 1.0) * shine;
}
