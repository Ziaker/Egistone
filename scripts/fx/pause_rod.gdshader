shader_type canvas_item;
render_mode unshaded;
// A slider of the pause. Plate: the graduated edge of an Egyptian cubit rod, one remen long: 20 fingers in 5 palms, one finger for each step.
// As on the real rods, the last fifteen fingers are cut into 2, 3, 4 ... 14 and 16 parts. Ink: a thread of ink and a ringed drop on it.
uniform int look = 0;
uniform vec2 size = vec2(632.0, 52.0);
uniform float edge = 16.0;                     // room for the marker at both ends
uniform float v = 0.5;                        // the value, 0..1
uniform float hot = 0.0;                      // under the finger
uniform float k = 1.0;                        // the way in
uniform float y0 = 0.0;                       // where it is on the page: the way in goes from the top down
uniform float t = 0.0;
uniform vec4 accent : source_color = vec4(0.72, 0.20, 0.12, 1.0);
uniform vec4 ink : source_color = vec4(0.165, 0.102, 0.094, 1.0);
uniform vec4 pale : source_color = vec4(0.98, 0.91, 0.80, 1.0);
uniform vec4 gold : source_color = vec4(0.96, 0.75, 0.39, 1.0);
uniform vec4 deep : source_color = vec4(0.055, 0.110, 0.175, 1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;


vec4 over(vec4 a, vec3 c, float k_) { return vec4(mix(a.rgb, c, k_ / max(k_ + a.a * (1.0 - k_), 0.0001)), k_ + a.a * (1.0 - k_)); }
float bar(float d, float half_w, float aa) { return smoothstep(half_w + aa, half_w - aa, abs(d)); }

void fragment() {
	vec2 p = UV * size;
	float aa = max(fwidth(p.x), 0.0001) * 0.75;
	float len = size.x - edge * 2.0;
	float at = edge + v * len;
	float mid = size.y * 0.5;
	vec4 c = vec4(0.0);
	if (look == 0) {
		float top = mid - 15.0, low = mid + 15.0, cut = mid - 5.0;
		vec2 n = texture(noise_tex, vec2(p.x / 210.0, p.y / 170.0 + y0 * 0.013)).rg - 0.5;
		// colour laid by hand up to the value, a little out of its line
		float end = at + n.x * 16.0 + 3.0 * sin(p.y * 0.4);
		float d = min(min(end - p.x, p.x - edge + 5.0 + n.y * 8.0), min(p.y - top + 3.0 + n.x * 7.0, low + 3.0 + n.y * 7.0 - p.y));
		float wash = smoothstep(-1.6, 1.6, d);
		wash *= 0.62 + 0.24 * smoothstep(9.0, 0.0, d) + 0.30 * (texture(noise_tex, p / 23.0).g - 0.5) + 0.16 * hot;
		c = over(c, accent.rgb * 1.22 + 0.10, clamp(wash, 0.0, 1.0) * step(0.004, v));
		// the rod: its bevel, the palms, the fingers and the parts of a finger
		float f = (p.x - edge) / len * 20.0;
		float i = floor(f);
		float px = len / 20.0;
		float in_x = step(edge, p.x) * step(p.x, size.x - edge);
		float near = (f - floor(f + 0.5)) * px;
		float line = floor(f + 0.5);
		bool palm = mod(line, 4.0) < 0.5;
		float marks = bar(near, palm ? 0.85 : 0.60, aa) * step(palm ? top : cut, p.y) * step(p.y, low);
		float parts = i < 5.0 ? 1.0 : (i > 18.5 ? 16.0 : i - 3.0);
		float g = fract(f) * parts;
		float small = bar((g - floor(g + 0.5)) * px / parts, 0.34, aa) * step(cut, p.y) * step(p.y, cut + 9.0) * step(1.5, parts) * 0.80;
		float shade = bar(fract((p.y - top) / 3.4) * 3.4 - 1.7, 0.42, aa) * step(top, p.y) * step(p.y, cut) * 0.60;
		float rim = max(max(bar(p.y - top, 0.95, aa), bar(p.y - low, 0.95, aa)), bar(p.y - cut, 0.55, aa)) * in_x;
		float sides = max(bar(p.x - edge, 0.95, aa), bar(p.x - size.x + edge, 0.95, aa)) * step(top, p.y) * step(p.y, low);
		c = over(c, ink.rgb, clamp(max(max(marks, max(small, shade)) * in_x, max(rim, sides)), 0.0, 1.0));
		// the marker, a lozenge of solid ink
		vec2 q = abs(p - vec2(at, mid)) / (vec2(11.0, 24.0) * (1.0 + 0.12 * hot));
		float dm = (q.x + q.y - 1.0) * 10.0;
		c = over(c, pale.rgb, smoothstep(2.4 + aa, 2.4 - aa, dm));
		c = over(c, ink.rgb, smoothstep(aa, -aa, dm));
		float from = y0 / 1280.0 * 0.62 + p.x / 720.0 * 0.20;
		c.a *= smoothstep(from, from + 0.07, k);
	} else {
		float wave = mid + 2.6 * sin(p.x * 0.031 + t * 0.9 + y0) + 1.5 * sin(p.x * 0.073 - t * 0.7);
		float in_x = smoothstep(edge - 2.0, edge + 2.0, p.x) * smoothstep(size.x - edge + 2.0, size.x - edge - 2.0, p.x);
		float swell = 3.6 + 1.0 * sin(p.x * 0.05 + t * 1.1 + y0);
		c = over(c, pale.rgb, bar(p.y - wave, 0.9, aa) * in_x * 0.62);
		float run = in_x * step(p.x, at);
		c = over(c, ink.rgb, bar(p.y - wave, swell + 1.6, aa) * run);
		c = over(c, gold.rgb, bar(p.y - wave, swell, aa) * run);
		vec2 q = p - vec2(at, mid + 2.6 * sin(at * 0.031 + t * 0.9 + y0) + 1.5 * sin(at * 0.073 - t * 0.7));
		float r = length(q) + 0.7 * sin(atan(q.y, q.x + 0.0001) * 3.0 + t * 1.3 + y0);
		float big = 19.0 * (1.0 + 0.22 * hot);
		c = over(c, ink.rgb, smoothstep(big + 1.6 + aa, big + 1.6 - aa, r));
		c = over(c, gold.rgb, smoothstep(big + aa, big - aa, r));
		c = over(c, accent.rgb, smoothstep(big * 0.80 + aa, big * 0.80 - aa, r));
		c = over(c, pale.rgb, smoothstep(big * 0.56 + aa, big * 0.56 - aa, r));
		c = over(c, deep.rgb, smoothstep(big * 0.36 + aa, big * 0.36 - aa, r));
		c.a *= smoothstep(0.10, 0.60, k);
	}
	COLOR = c;
}
