// The clear water of the Nile in the curses of Sobek (scripts/fx/sobek_fx.gd). Everything here mixes in display colour, as it was painted in the
// approved films (docs/art-previews/troca-da-mare-2026-12-29, correnteza-bola-2026-12-30, debaixo-dagua-2026-12-30), and leaves in linear light.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

const vec3 W_MID = vec3(0.176, 0.596, 0.584);
const vec3 W_AQUA = vec3(0.502, 0.804, 0.761);
const vec3 W_FOAM = vec3(0.953, 0.918, 0.835);
const vec3 W_DARK = vec3(0.071, 0.369, 0.408);
const vec3 W_INK = vec3(0.071, 0.227, 0.267);

vec3 to_show(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }
vec3 to_light(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
float wn(vec2 p) { return texture(noise_tex, p * 0.125).r; }
float ss(float a, float b, float x) { return a < b ? smoothstep(a, b, x) : 1.0 - smoothstep(b, a, x); }

// 0 on the threads of the net of light, 1 inside its meshes
float net(vec2 p, float t) {
	vec2 c0 = floor(p);
	float d1 = 9.0;
	float d2 = 9.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = c0 + vec2(float(i), float(j));
			uvec2 q = uvec2(ivec2(c) + ivec2(4096)) * uvec2(1597334673u, 3812015801u);
			uint n = (q.x ^ q.y) * 1597334673u;
			n ^= n >> 15u;
			n *= 2246822519u;
			n ^= n >> 13u;
			vec2 h = vec2(float(n & 0xFFFFu), float(n >> 16u)) / 65535.0;
			vec2 o = c + 0.5 + 0.38 * sin(t * (0.7 + h.yx) + h * 6.283) - p;
			float d = length(o);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}

// what is behind, seen through the water: slope = how the surface leans, depth 0..1 = how much water
vec3 through(vec2 suv, vec2 slope, float depth, float bend) {
	vec2 u = suv + vec2(slope.x, -slope.y * 0.56) * bend;
	vec2 s = vec2(slope.x, -slope.y * 0.56) * bend * 0.10;
	vec3 c = vec3(texture(screen_tex, u + s).r, texture(screen_tex, u).g, texture(screen_tex, u - s).b);
	return mix(to_show(c), to_show(c) * vec3(0.60, 1.0, 1.02), depth * 0.40 + 0.40);
}
