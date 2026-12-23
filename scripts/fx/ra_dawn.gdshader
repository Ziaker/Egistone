shader_type spatial;
// The dawn at the foot of the well (second curse of Ra, GDD §8.4) in the inked fire of his comets. Behind the stones the sun comes
// up with its rays and its burning rim; `front` = 1 is the row of flames that lick the lowest stones. One unit = one cell.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#define SUN_FIRE
#include "ink_fire.gdshaderinc"
uniform vec2 cells = vec2(6.0, 8.0);
uniform float front = 0.0;
uniform float rise = 0.0;        // 0 .. 1: the light grows
uniform float pop = 0.0;         // 1 at the lift, dies in half a second

float licks(vec2 p) {
	float n = texture(noise_tex, vec2(p.x * 0.150, p.y * 0.055 - t * 0.42)).r;
	float m = texture(noise_tex, vec2(p.x * 0.340 + n * 0.08, p.y * 0.110 - t * 0.80)).g;
	return n * 0.6 + m * 0.4 - 0.5;
}

void fragment() {
	vec2 p = vec2(UV.x * cells.x, (1.0 - UV.y) * cells.y - 0.6);     // y 0 = the floor of the well
	float lick = licks(p);
	float power = clamp(rise, 0.0, 1.0) + pop * 0.8;
	vec4 c = vec4(0.0);
	if (front > 0.5) {
		float h = min(power, 1.15) * 0.60;     // the symbols of the lowest row stay in sight over it
		float f = (h - p.y) * 1.05 + lick * (1.9 + 1.5 * p.y) - 0.16;
		f = min(f, 0.62 + lick * 0.8);
		f -= 1.5 * smoothstep(h + 0.20, h + 0.85, p.y);     // no loose spark in front of the disc
		c = fire_tones(f, 0.06);
	} else {
		vec2 sun = vec2(cells.x * 0.5, mix(-3.0, 0.15, smoothstep(0.0, 1.0, rise)) + pop * 1.4);
		vec2 e = p - sun;
		float d = length(e);
		float a = atan(e.y, e.x);
		float r = 2.15 + 0.35 * pop;
		// rays: wide and narrow blades that turn slowly and die far from the sun
		float blade = max(sin(a * 14.0 + t * 0.55), 0.85 * sin(a * 22.0 - t * 0.4) - 0.1);
		float reach = (3.2 + 2.6 * rise + 2.6 * pop) * (0.85 + lick * 0.7);
		float ray = smoothstep(0.10, 0.34, blade) * (1.0 - smoothstep(r, r + reach, d)) * power;
		vec3 ink = mix(DEEP, mix(BLUE, HOT, 0.25), 1.0 - smoothstep(r, r + reach * 0.75, d));
		c = vec4(ink, clamp(ray, 0.0, 1.0) * 0.62);
		// the burning rim: tongues bend upwards, longer at the top of the disc
		vec2 q = vec2(e.x, e.y - 0.55 * max(0.0, lick + 0.12) * (2.0 + 1.6 * pop));
		float f = 1.0 - (length(q) - r + 0.42) / 0.62 + lick * 0.9;
		// fire over the whole foot of the well
		float bed = (power * 1.25 - p.y) * 0.95 + lick * (1.4 + 0.8 * p.y);
		bed = min(bed, 0.56 + lick * 0.5);      // the heart of the light belongs to the sun
		vec4 fire = fire_tones(max(f, bed) * step(0.001, power), 0.05);
		// the disc is inked like the sun of the stones: two rings, and rays that turn between them
		float wob = lick * 0.10;
		float ring = smoothstep(0.075, 0.045, abs(d + wob - r * 0.80)) + smoothstep(0.060, 0.035, abs(d + wob - r * 0.42));
		float spoke = smoothstep(0.55, 0.80, sin(a * 18.0 + t * 0.9)) * step(r * 0.46, d) * step(d, r * 0.75);
		fire.rgb = mix(fire.rgb, BLUE, clamp(ring + spoke, 0.0, 1.0) * step(d, r) * 0.92);
		fire.rgb = mix(fire.rgb, DEEP, smoothstep(0.045, 0.02, abs(d + wob - r * 0.90)) * step(d, r) * 0.8);
		c = vec4(mix(c.rgb, fire.rgb, fire.a), max(c.a, fire.a));
	}
	c.a *= smoothstep(cells.y, cells.y * 0.72, p.y) * smoothstep(0.0, 0.12, power);
	ALBEDO = pow(c.rgb, vec3(2.2));
	ALPHA = c.a;
}
