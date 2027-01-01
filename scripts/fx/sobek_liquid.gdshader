// A body of water in flight: up to 24 drops that melt into one another (the block that lets go, the two streams, the ball). The quad is flat; the
// roundness is worked out from the distance to the edge.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_water.gdshaderinc"

uniform vec4 drops[24];                        // x, y (plane of the quad, in cells), radius, 1 = a rope to the next one
uniform int count = 0;
uniform float melt = 0.10;                     // how far two drops pull each other
uniform float round_to = 0.24;                 // depth from the edge at which the surface is flat
uniform float body = 0.30;                     // how much colour the water has of its own
uniform float torn = 0.0;                      // 1 = ragged, in threads
uniform vec2 flow = vec2(0.0, 2.0);
uniform vec3 ink_a : source_color = vec3(0.0);
uniform vec3 ink_b : source_color = vec3(0.0);
uniform float ink = 0.0;
uniform float foam = 0.0;                       // white threads drawn out along the flow
varying vec2 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy;
}

float field(vec2 p) {
	float s = 0.0;
	float k = 1.0 / melt;
	for (int i = 0; i < count; i++) {
		vec2 a = p - drops[i].xy;
		float r = drops[i].z;
		float d = length(a) - r;
		if (drops[i].w > 0.5 && i + 1 < count) {
			vec2 b = drops[i + 1].xy - drops[i].xy;
			float h = clamp(dot(a, b) / max(dot(b, b), 1e-6), 0.0, 1.0);
			d = length(a - b * h) - mix(r, drops[i + 1].z, h);
		}
		s += exp(-k * d);
	}
	return -log(max(s, 1e-9)) * melt;
}

void fragment() {
	float t = TIME;
	vec2 w = vec2(wn(pos * 1.9 - flow * t * 0.6), wn(pos * 1.9 + 3.7 - flow * t * 0.6)) - 0.5;
	vec2 p = pos + w * mix(0.07, 0.20, torn);
	float d = -field(p);
	float e = 0.02;
	vec2 g = vec2(-field(p + vec2(e, 0.0)) - d, -field(p + vec2(0.0, e)) - d) / e;
	float a = smoothstep(0.0, 0.016, d);
	if (a < 0.01) { discard; }
	float h = clamp(d / round_to, 0.0, 1.0);
	float nz = sqrt(clamp(1.0 - (1.0 - h) * (1.0 - h), 0.0, 1.0));
	vec2 n = -normalize(g + 1e-5) * (1.0 - h) + w * 0.55;
	vec3 c = through(SCREEN_UV, n, 0.55, 0.045);
	c = mix(c, vec3(0.32, 0.74, 0.70), body);
	c = mix(c, vec3(0.184, 0.604, 0.588), ss(0.80, 0.30, nz) * 0.35);
	float lace = ss(0.10, 0.0, net(pos * 2.1 + w * 2.4 - flow * t * 0.25, t * 1.6));
	c = mix(c, vec3(0.714, 0.949, 0.894), lace * 0.26);
	if (foam > 0.0) {
		vec2 along = normalize(flow + 1e-5);
		vec2 q = vec2(dot(pos, vec2(-along.y, along.x)) + w.x * 0.5, dot(pos, along));
		float th0 = wn(vec2(q.x * 4.2, q.y * 1.1 - t * 9.0));
		float fo = ss(0.085, 0.015, abs(th0 - 0.5)) * ss(0.42, 0.60, wn(vec2(q.x * 3.0 + 5.0, q.y * 1.5 - t * 9.0)));
		float hi = ss(0.58, 0.80, wn(vec2(q.x * 2.2 + 9.0, q.y * 1.0 - t * 9.0)));
		c = mix(c, vec3(0.56, 0.90, 0.84), hi * foam * 0.55);
		c = mix(c, vec3(0.918, 0.988, 0.957), fo * foam * 0.85);
	}
	float th = wn(pos * vec2(2.6, 1.0) + w * 5.0 - flow * t * 0.4);
	float th2 = wn(pos * vec2(2.6, 1.0) - w * 5.0 + 9.0 - flow * t * 0.4);
	c = mix(c, to_show(ink_a), ss(0.036, 0.010, abs(th - 0.52)) * ink * ss(-0.02, 0.12, w.x) * 0.62);
	c = mix(c, to_show(ink_b), ss(0.032, 0.010, abs(th2 - 0.50)) * ink * ss(-0.02, 0.12, w.y) * 0.50);
	float rim = ss(0.66, 0.26, nz);
	float up = dot(n, vec2(-0.62, 0.55));
	c = mix(c, W_DARK, rim * ss(0.10, -0.45, up) * 0.85);
	c = mix(c, vec3(0.788, 0.961, 0.918), rim * ss(0.05, 0.55, up) * 0.85);
	c = mix(c, W_INK, ss(0.30, 0.10, nz) * 0.55);
	float hl = dot(vec3(n, nz), vec3(-0.42, 0.60, 0.68));
	c = mix(c, vec3(1.0), ss(0.965, 0.995, hl) * ss(0.95, 0.84, nz) * ss(0.44, 0.60, wn(pos * 4.6 - flow * t * 0.5)) * 0.62);
	ALBEDO = to_light(c);
	ALPHA = a;
}
