shader_type canvas_item;
// Announcement of a curse of Set (scripts/fx/set_banner.gd): the band of his war drum pulled across the sky. Hide, the zigzag of his drum above and
// below burning like a fuse from both ends to the middle, and the skin shakes at each beat. At the end it tears down the middle
// (set_banner_tear.gdshaderinc) and each half, drawn by a node of its own, is pulled to its side and curls up.
#include "res://scripts/fx/set_banner_tear.gdshaderinc"
uniform sampler2D zigzag_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 hide : source_color = vec3(0.17, 0.08, 0.09);
uniform vec3 lit : source_color = vec3(1.0, 0.42, 0.14);
uniform vec2 px = vec2(860.0, 190.0);
uniform float t = 0.0;
uniform float fuse = 0.0;      // 0..1 way of the fire
uniform float beat = 9.0;      // s since the last beat
uniform float gone = 0.0;      // 0..1 the half curls and goes

float bell(float x) {
	return exp(-x * x);
}

float noise(vec2 p) {
	return texture(noise_tex, p / 256.0).r;
}

// Distance inside the strip, in px (below 0 outside). y runs down.
float strip(vec2 q, float bend) {
	float side = min(q.x, px.x - q.x) - 16.0 - 34.0 * noise(vec2(q.y * 2.6 + (q.x > px.x * 0.5 ? 90.0 : 0.0), 20.0)) + 8.0 * sin(q.y * 0.16);
	float edge = 56.0 - abs(q.y - 86.0 - bend) + 3.0 * (noise(vec2(q.x * 1.4, 60.0 + step(q.y, 86.0) * 70.0)) - 0.5) * 2.0;
	return min(side, edge);
}

void fragment() {
	vec2 q = UV * px;
	float away = abs(q.x - px.x * 0.5);
	float ring = away - 1500.0 * beat;                                              // the shake runs from the middle to the ends
	float bend = 11.0 * exp(-beat * 5.0) * sin(ring * 0.045) * step(ring, 0.0) + 2.2 * sin(q.x * 0.012 + t * 3.0);
	float d = strip(q, bend);
	float s = strip(q - vec2(7.0, 11.0), bend);
	float open = half_ == 0.0 ? 999.0 : tear(q) * half_;                          // px from the torn edge
	float whole = kept(q);
	float a = smoothstep(-1.0, 1.0, d) * whole;
	float shade = smoothstep(-2.0, 2.0, s) * 0.42 * kept(q - vec2(7.0, 11.0) * step(half_, 0.0));
	float y = q.y - 86.0 - bend;                                                   // -56..56
	float grain = noise(q * vec2(0.7, 3.4)) * 0.6 + noise(q * 2.7) * 0.4;
	vec3 c = hide * (0.70 + 0.62 * grain) * (1.0 - 0.30 * smoothstep(8.0, 34.0, abs(y)));
	c += hide * 1.1 * bell((ring + 30.0) / 46.0) * exp(-beat * 5.0);
	float v = (abs(y) - 26.0) / 26.0;                                               // 0 inner line of the band, 1 the rim
	float band = smoothstep(-0.03, 0.03, v);
	vec3 z = texture(zigzag_tex, vec2(q.x / 104.0, clamp(1.0 - v * 0.78, 0.02, 0.98))).rgb;
	float zig = (1.0 - smoothstep(0.35, 0.58, z.g)) * smoothstep(0.45, 0.65, z.r);
	float ink = 1.0 - smoothstep(0.12, 0.30, max(z.r, z.g));
	float reach = 1.0 - away / (px.x * 0.5);                                         // 0 at the ends, 1 in the middle
	float burning = 1.0 - smoothstep(-0.01, 0.01, reach - fuse);
	float tip = bell((reach - fuse) * 26.0) * step(fuse, 0.995) * step(0.005, fuse);
	vec3 bz = mix(hide * 0.55 * (0.7 + 0.6 * z.b), mix(lit * 0.24, lit * 1.05, burning), zig);
	bz = mix(bz, vec3(0.04, 0.02, 0.03), ink);
	bz += mix(lit, vec3(1.0, 0.92, 0.75), 0.55) * tip * (zig * 0.9 + 0.10);
	c = mix(c, bz, band);
	c = mix(c, vec3(0.05, 0.025, 0.03), 1.0 - smoothstep(2.0, 4.0, d));                // ink line around it
	// the torn edge: raw hide, pale and hairy, that bends towards the light and leaves a shadow behind it
	float hair = noise(vec2(q.x * 0.6, q.y * 5.0)) * 10.0;
	float raw = 1.0 - smoothstep(9.0 + hair, 12.0 + hair, open);
	c = mix(c, vec3(0.93, 0.74, 0.52) * (0.62 + 0.55 * noise(q * vec2(2.0, 5.0))), raw * smoothstep(1.0, 3.5, open));
	c = mix(c, vec3(0.05, 0.025, 0.03), raw * (1.0 - smoothstep(1.0, 3.5, open)));
	c *= 1.0 - 0.55 * (1.0 - smoothstep(12.0 + hair, 60.0, open)) * (1.0 - raw) * step(0.001, gone);
	COLOR = vec4(mix(vec3(0.05, 0.02, 0.03), c, a), max(a, shade));
}
