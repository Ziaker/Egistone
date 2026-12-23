shader_type canvas_item;
render_mode unshaded;
// The emblem of a card as a cut-out sticker, made like the stars of the results (scripts/fx/results_star.gdshader): cream paper edge,
// ink line, a disc of the card's own ink with printed dots in its shade. `flash` is the instant it lands, `glint` a light that crosses it,
// `ink` the colour that floods it in growing dots over a sepia print: with full colour the card can be chosen.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D grain_tex : filter_linear, repeat_enable;
uniform sampler2D hatch_tex : filter_linear, repeat_enable;
uniform float size = 220.0;
uniform float radius = 74.0;
uniform vec4 col : source_color = vec4(0.87, 0.42, 0.24, 1.0);
uniform float ink : hint_range(0.0, 1.0) = 1.0;
uniform float flash = 0.0;
uniform float glint = -1.0;
uniform float seed = 0.0;
uniform float cast = 0.45;

void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 at = p + seed * 53.0;
	float n1 = texture(noise_tex, at / 190.0).r, n2 = texture(noise_tex, at / 61.0 + 0.3).g;
	vec2 q = p + (vec2(n1, n2) - 0.5) * 6.0;
	float d = length(q) - radius;
	float cut = smoothstep(0.8, -0.8, d - 11.0 - 2.5 * (n2 - 0.5));
	float line = smoothstep(0.8, -0.8, d - 2.6);
	float face = smoothstep(0.8, -0.8, d);
	float sh = smoothstep(6.0, -6.0, length(q - vec2(6.0, 9.0)) - radius - 12.0) * cast;
	// light from the upper left; the shade is printed in dots, then hatched
	float lit = dot(p / radius, vec2(-0.55, -0.835));
	vec2 gi = fract(mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p / 11.0) - 0.5;
	float ri = 1.02 * sqrt(clamp(ink * 1.9 - (0.5 - lit * 0.5) * 0.9, 0.0, 1.0)) - 0.10;   // from the lit side down
	vec3 base = mix(vec3(0.34, 0.21, 0.17), col.rgb, 1.0 - smoothstep(ri - 0.1, ri + 0.1, length(gi)));
	vec3 c = base * mix(vec3(1.0), texture(grain_tex, at / vec2(320.0, 128.0)).rgb, 0.45);
	c = mix(c, min(c * 1.25 + 0.06, vec3(1.0)), smoothstep(0.2, 1.0, lit));
	vec2 g = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p / 7.0;
	float rr = 0.70 * sqrt(clamp(0.15 - lit * 0.75, 0.0, 1.0));
	float dots = 1.0 - smoothstep(rr - 0.17, rr + 0.17, length(fract(g) - 0.5));
	c = mix(c, base * vec3(0.56, 0.50, 0.58), dots * 0.75);
	vec4 ha = texture(hatch_tex, at / 58.0);
	c = mix(c, vec3(0.20, 0.08, 0.08), ha.a * 0.34 * smoothstep(0.25, 0.95, -lit));
	c = mix(c, vec3(0.20, 0.08, 0.08), (1.0 - smoothstep(0.6, 1.7, abs(length(q) - radius * 0.885))) * 0.55);   // the inner rule
	c += vec3(0.9, 0.8, 0.55) * 0.55 * exp(-pow((p.x * 0.6 + p.y - (glint * 2.6 - 1.3) * radius) / (radius * 0.13), 2.0));
	vec3 rim = vec3(0.985, 0.915, 0.80) * (0.90 + 0.12 * n2);
	vec3 o = mix(mix(rim, vec3(0.20, 0.08, 0.08), line), c, face);
	o = mix(vec3(0.15, 0.04, 0.09), o, cut / max(cut + sh * (1.0 - cut), 0.001));
	o = mix(o, vec3(1.0, 0.97, 0.86), flash * cut);
	float burst = flash * exp(-pow(max(d, 0.0) / (radius * 0.35), 2.0));
	float a = max(cut, sh);
	float oa = a + burst * (1.0 - a);
	COLOR = vec4(mix(vec3(1.0, 0.90, 0.62), o, a / max(oa, 0.001)), oa * COLOR.a);
}
