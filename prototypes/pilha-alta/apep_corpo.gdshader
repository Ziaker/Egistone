shader_type canvas_item;
// Apep's body: the painted skin of the serpent in the tomb of Inherkhau (MET 30.4.1), wrapped along a moving line, with the light, the
// engraver's strokes and the ink contour of the game. UV.x runs along the body, UV.y goes from the back (0) to the belly (1).
// Vertex colour: rg = direction of the belly on the screen, b = nape (the black widens near the head), a = how much of it is seen.
uniform sampler2D skin : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float body_w = 62.0;
uniform float period = 723.0;            // px of one turn of the skin
uniform vec3 ink : source_color = vec3(0.145, 0.100, 0.094);
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 shade : source_color = vec3(0.45, 0.33, 0.52);
uniform vec3 rim_col : source_color = vec3(1.0, 0.70, 0.42);
uniform vec2 light = vec2(-0.55, -0.60);
uniform float rim = 0.0;
uniform float cast = 0.0;                // 1: only the shadow it throws on the stone
uniform vec3 cast_col : source_color = vec3(0.24, 0.09, 0.16);
uniform vec3 night : source_color = vec3(0.067, 0.161, 0.22);
uniform float reach = 272.0;
varying vec4 data;
varying vec2 at;

// The serpent comes out of the dark at the top through the dots of the same dark (the grid of noite.gdshader).
float dusk(vec2 px) {
	float g = pow(1.0 - clamp(px.y / reach, 0.0, 1.0), 0.8);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / 9.0;
	float d = length(fract(q) - 0.5);
	float r = 0.8 * sqrt(g);
	float aa = fwidth(d) * 1.2;
	return 0.97 * (1.0 - smoothstep(r - aa, r + aa, d)) * step(0.001, g);
}

void vertex() {
	data = COLOR;
	at = VERTEX;
}

void fragment() {
	float v = clamp(UV.y, 0.0, 1.0);
	float s = v * 2.0 - 1.0;
	float px = (1.0 - abs(s)) * 0.5 * body_w;                       // distance to the contour
	float along = UV.x * period;
	float g = texture(grain, vec2(along, v * body_w) / 150.0).r;
	float cover = smoothstep(0.0, 1.3, px) * data.a;
	if (cast > 0.5) {
		float ln = abs(fract((at.x + at.y) / 7.0) - 0.5) * 2.0;
		float aa = fwidth((at.x + at.y) / 7.0) * 2.0;
		COLOR = vec4(cast_col, smoothstep(0.0, 9.0, px) * data.a * (0.34 + 0.30 * smoothstep(0.42 - aa, 0.42 + aa, ln)));
	} else {
		vec3 c = texture(skin, vec2(UV.x, clamp(v, 0.012, 0.988))).rgb;
		float nape = data.b;
		float band = mix(-0.05, 0.40, nape) + (g - 0.5) * 0.07;
		c = mix(c, ink * (0.75 + 0.6 * g), 1.0 - smoothstep(band - 0.018, band + 0.018, v));
		// a round body: light from one side, the shade closes in two steps like a wash, then the strokes follow the form
		vec2 belly = data.rg * 2.0 - 1.0;
		vec3 n = vec3(belly * s, sqrt(max(0.0, 1.0 - s * s)));
		float lam = dot(n, normalize(vec3(light, 0.62)));
		float dark = 0.40 - lam + (g - 0.5) * 0.22;
		c *= mix(vec3(1.0), shade, smoothstep(0.02, 0.10, dark) * 0.45 + smoothstep(0.42, 0.52, dark) * 0.40);
		float u = (along + s * s * 5.0 + (g - 0.5) * 2.5) / 6.2;
		float stroke = abs(fract(u) - 0.5) * 2.0;
		float aa = fwidth(u) * 2.0;
		float thick = clamp((dark - 0.12) * 0.95, 0.0, 0.62);
		c = mix(c, ink, (1.0 - smoothstep(thick - aa, thick + aa, stroke)) * step(0.02, thick) * 0.85);
		c += rim_col * rim * smoothstep(0.50, 0.95, lam) * smoothstep(2.0, 4.0, px) * (1.0 - smoothstep(7.0, 12.0, px));
		c *= tint;
		float line = 1.5 + 1.5 * g;
		c = mix(ink * mix(vec3(1.0), tint, 0.5), c, smoothstep(line - 0.8, line + 0.8, px));
		COLOR = vec4(mix(c, night, dusk(at)), cover);
	}
}
