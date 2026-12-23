shader_type canvas_item;
render_mode unshaded;
// One leaf of the gate of the Duat: a god's own painting in a bronze frame, hinged on the jamb. `lit` 0 = in the shade,
// 0.5 = nobody chosen yet, 1 = the light of the god is on; `open` 0..1 swings the leaf inwards.
uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);   // x, y, w, h of the painting, in uv
uniform vec2 size = vec2(310.0, 610.0);
uniform bool flip = false;       // the painting looks the other way
uniform bool right = false;      // the leaf hangs on the right jamb
uniform float lit = 0.5;
uniform float open = 0.0;
uniform float locked = 0.0;
uniform vec4 accent : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform vec3 lamp = vec3(0.5, 0.2, 0.2);          // where the god's own light is: uv of the painting, radius in widths
uniform float aspect = 1.777;    // height / width of the painting
uniform vec4 lamp_col : source_color = vec4(1.0, 0.7, 0.3, 1.0);
uniform float breath = 1.0;      // 0 with reduced motion

void fragment() {
	float s = (right ? 1.0 - UV.x : UV.x) * size.x;
	float th = open * 1.36;
	const float F = 820.0;
	float u = s * F / max(1.0, cos(th) * F - s * sin(th));
	float k = F / (F + u * sin(th));
	float v = (UV.y - 0.45) / k + 0.45;
	if (u > size.x || v < 0.0 || v > 1.0) {
		discard;
	}
	vec2 px = vec2(u, v * size.y);
	float x = right ? 1.0 - u / size.x : u / size.x;
	vec2 uv = region.xy + vec2(flip ? 1.0 - x : x, v) * region.zw;
	vec3 c = texture(art, uv).rgb;
	float grey = dot(c, vec3(0.30, 0.59, 0.11));

	vec3 shade = mix(vec3(grey), c, 0.55) * vec3(0.24, 0.25, 0.42);
	vec3 dusk = mix(vec3(grey), c, 0.86) * vec3(0.66, 0.63, 0.80);
	float beat = 1.0 + 0.10 * breath * sin(TIME * 2.1) * sin(TIME * 0.83 + 1.0);
	float d = length((uv - lamp.xy) * vec2(1.0, aspect)) / lamp.z;
	float glow = exp(-d * d * 1.6) * beat;
	vec3 day = c + lamp_col.rgb * glow * 0.26;
	c = lit < 0.5 ? mix(shade, dusk, lit * 2.0) : mix(dusk, day, lit * 2.0 - 1.0);
	c += lamp_col.rgb * glow * 0.10 * (1.0 - lit);        // the lamp still shows in the shade
	c = mix(c, vec3(grey) * vec3(0.30, 0.29, 0.38), locked);

	// the bronze frame, inked on both sides
	float inner = size.x - px.x;
	float e = min(min(px.x, inner), min(px.y, size.y - px.y));
	vec3 bronze = mix(vec3(0.20, 0.13, 0.17), vec3(0.62, 0.43, 0.28), smoothstep(0.0, 4.0, e) * smoothstep(9.0, 4.5, e));
	bronze *= mix(0.62, 1.12, lit) * (0.92 + 0.10 * sin(px.x * 0.31 + sin(px.y * 0.19) * 2.0) * sin(px.y * 0.23));
	bronze += accent.rgb * 0.45 * max(0.0, lit * 2.0 - 1.0) * smoothstep(9.0, 1.0, inner);    // light of the seam
	c = mix(bronze, c, smoothstep(7.2, 8.8, e));
	c = mix(c, vec3(0.06, 0.04, 0.09), max(smoothstep(1.6, 0.4, abs(e - 9.2)) * 0.9, smoothstep(1.6, 0.4, e) * 0.8));
	c *= 1.0 - 0.62 * smoothstep(0.0, 1.0, open);
	COLOR = vec4(c, 1.0);
}
