// High Tide, spell of Sobek ("O Dorso", docs/art-previews/efeitos-sobek-2026-12-28, cenas/opt_B.py and kit.py): what the water, the animal and what it
// carries share. Cells of the plane of the stones: x from the left edge of the board, y = -12 at its foot. This film mixes its colours in linear light.
#include "res://scripts/fx/sobek_water.gdshaderinc"

const float FLAT = 0.04;            // the animal is pressed against the stones, so that the sand in front of them covers it too

uniform float f = 0.0;              // picture of the film, 60 a second
uniform float s = 1.0;              // size: 1 = the three rows of the film
uniform float head_x = 0.0;         // the snout
uniform float lev = 0.0;            // the water line over the foot, in the scale of the film
uniform float bia = 0.0;
uniform float bow = 0.0;
uniform float rip = 0.5;

// the place of the stones that a point of the world hides
vec2 seen(vec3 w) {
	float k = (30.4 - w.z) / 30.1;
	return vec2(3.0 + (w.x - 3.0) / k, -1.6 + (w.y + 1.6) / k);
}

float in_well(float x) { return step(-0.06, x) * step(x, 6.06); }

float line_y(float x) {
	float t = f / 60.0;
	float q = (x - head_x + 0.25 * s) / (0.85 * s);
	float X = x + 1.5;
	return -12.0 + s * (lev + bia * exp(-0.8 * x) + bow * exp(-q * q) + rip * (sin(X * 1.7 - t * 9.0) * 0.035 + sin(X * 3.7 + t * 7.0) * 0.018));
}

vec3 L(float r, float g, float b) { return to_light(vec3(r, g, b)); }

// the board seen through clear water: n = how the surface leans, depth 0..1 = how much water
vec3 crystal(vec2 suv, vec2 p, vec2 n, float depth, float bend, float caustic, float tint, float flow) {
	float t = f / 60.0;
	float x = p.x - t * flow;
	float r1 = wn(vec2(x * 1.3 + t * 0.5, p.y * 1.95)) - 0.5;
	float r2 = wn(vec2(x * 1.3 + 9.5, p.y * 1.95 - t * 0.5)) - 0.5;
	vec2 u = vec2(n.x * bend + r1 * bend * 0.9, -(n.y * bend * 0.56 + r2 * bend * 0.5));
	vec3 c = vec3(texture(screen_tex, suv + u * 1.10).r, texture(screen_tex, suv + u).g, texture(screen_tex, suv + u * 0.90).b);
	c = mix(c, c * vec3(0.36, 1.0, 1.02), depth * 0.45 + 0.34);
	c = mix(c, L(0.176, 0.596, 0.584), depth * tint * 0.45);
	float q1 = wn(vec2(x * 0.9, p.y * 0.9 + t * 0.4)) - 0.5;
	float q2 = wn(vec2(x * 0.9 + 4.0, p.y * 0.9 + 9.0 - t * 0.4)) - 0.5;
	vec2 k = vec2(x + q1 * 1.3 + n.x * 0.4, (p.y + q2 * 1.3 + n.y * 0.4) * 1.35);
	float a = ss(0.30, 0.0, net(k * 1.5, t * 1.2));
	float b = ss(0.35, 0.0, net((k + vec2(3.7, 1.9)) * 1.25, 5.0 - t));
	float fade = ss(0.40, 0.66, wn(vec2(x * 0.7 + t * 0.25, p.y * 0.7 + 20.0)));
	return c + L(0.561, 0.902, 0.839) * clamp(a * b * 1.5 + a * a * a * 0.42, 0.0, 1.0) * (fade * 0.75 + 0.25) * caustic;
}

// the torn lace of foam that hangs under a water line; d = depth under it
float lace(vec2 p, float d, float wide, float flow) {
	float t = f / 60.0;
	vec2 q = vec2(p.x - t * flow, p.y);
	float w = wn(q * 1.6 + t * 0.3) - 0.5;
	float hole = net(vec2(q.x + w * 0.8, q.y * 1.6 + w * 0.8) * 2.6, t);
	float thick = ss(wide, 0.0, d);
	return ss(thick * 0.44 + 0.022, thick * 0.44 - 0.022, hole) * ss(0.0, 0.012, d) * ss(wide, wide * 0.8, d);
}
