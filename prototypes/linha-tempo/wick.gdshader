shader_type canvas_item;
// A linen wick on the wall of the well. Above the flame only the charred thread is left.
#include "common.gdshaderinc"
uniform vec2 size;
uniform float side = 1.0;

void fragment() {
	vec2 p = UV * size;
	float x = p.x - size.x * 0.5 + 1.3 * sin(p.y * 0.021 + side);
	float y0 = 62.0;                              // top of the wick
	float y1 = size.y - 4.0;
	float fy = mix(y1, y0, frac);                 // the flame
	vec4 c = vec4(0.0);
	vec3 ink = vec3(0.17, 0.07, 0.06);
	float hang = step(y0 - 4.0, p.y) * step(p.y, y1);
	// charred part: thin, with embers going out behind the flame
	float burnt = step(p.y, fy) * hang;
	float ember = exp(-(fy - p.y) / 70.0) * (0.55 + 0.45 * waves(vec2(p.y * 0.35, t * 5.0)));
	float th = 1.0 - smoothstep(1.6, 2.6, abs(x + 1.1 * waves(vec2(p.y * 0.09, 3.0))));
	c = mix(c, vec4(mix(ink, vec3(1.0, 0.42, 0.12), clamp(ember, 0.0, 1.0)), 0.85), th * burnt);
	// linen part: a twisted cord with an ink contour; a match runs along it as a glint
	float cord = step(fy, p.y) * hang;
	float w = 5.4 + 0.5 * sin(p.y * 0.52);
	float body = 1.0 - smoothstep(w - 0.7, w + 0.5, abs(x));
	float rim = 1.0 - smoothstep(w + 1.8, w + 3.0, abs(x));
	float ply = fract(p.y / 11.0 + x * 0.085);
	vec3 linen = mix(vec3(0.95, 0.83, 0.62), vec3(0.99, 0.94, 0.80), smoothstep(0.2, 0.6, ply));
	linen = mix(linen, vec3(0.63, 0.36, 0.22), smoothstep(0.80, 0.90, ply));
	linen = mix(linen, vec3(1.0, 0.62, 0.20), exp(-(p.y - fy) / 46.0) * 0.8);
	float gl = (p.y - mix(y1, y0, pop)) / 90.0;
	linen = mix(linen, vec3(1.0, 0.97, 0.76), pop * exp(-gl * gl));
	c = mix(c, vec4(ink, 0.95), rim * cord);
	c = mix(c, vec4(linen, 1.0), body * cord);
	// the flame: three flat tones with an ink contour, redrawn 12 times a second like the rest of the paper HUD
	float tt = floor(t * 12.0) / 12.0;
	float grow = 1.0 + 0.35 * power + 0.3 * pop + 0.25 * low();
	vec2 f = vec2(x, fy + 9.0 - p.y) / grow;      // f.y goes up
	float h = f.y / 50.0;
	f.x += 5.0 * waves(vec2(h * 3.4 - tt * 9.0, tt * 1.7 + side * 3.0)) * h;
	float inside = step(0.0, h) * step(h, 1.0);
	float d = 22.0 * sqrt(clamp(h, 0.0, 1.0)) * pow(clamp(1.0 - h, 0.0, 1.0), 0.72) - abs(f.x);
	vec3 hot = mix(vec3(0.95, 0.36, 0.13), vec3(0.86, 0.12, 0.10), low());
	c = mix(c, vec4(ink, 0.95), inside * smoothstep(-0.6, 0.4, d));
	c = mix(c, vec4(hot, 1.0), inside * smoothstep(1.8, 2.8, d));
	float h2 = h * 1.35 - 0.04;
	float d2 = 15.0 * sqrt(clamp(h2, 0.0, 1.0)) * pow(clamp(1.0 - h2, 0.0, 1.0), 0.8) - abs(f.x);
	c = mix(c, vec4(1.0, 0.72, 0.22, 1.0), inside * step(0.0, h2) * step(h2, 1.0) * smoothstep(0.0, 1.0, d2));
	float h3 = h * 2.0 - 0.10;
	float d3 = 8.8 * sqrt(clamp(h3, 0.0, 1.0)) * pow(clamp(1.0 - h3, 0.0, 1.0), 0.8) - abs(f.x);
	c = mix(c, vec4(1.0, 0.96, 0.78, 1.0), inside * step(0.0, h3) * step(h3, 1.0) * smoothstep(0.0, 1.0, d3));
	COLOR = vec4(c.rgb, c.a * vis);
}
