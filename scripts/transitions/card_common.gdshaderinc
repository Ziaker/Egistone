// The real photograph and its words, shared by the four transitions. Each one brings them in with its own material; here is
// only where they are and how to read them.
uniform sampler2D photo : filter_linear_mipmap, repeat_disable;
uniform sampler2D words : filter_linear, repeat_disable;
uniform vec4 photo_box = vec4(360.0, 430.0, 250.0, 290.0);     // centre and half size, in pixels
uniform vec4 words_box = vec4(360.0, 960.0, 300.0, 150.0);
uniform float cut_out = 0.0;        // 1: the piece is cut out of its background; 0: the whole photograph
uniform float card_t = -1.0;      // seconds since it started to come
uniform float load_card = 0.0;    // loading, 0..1
uniform float row_on = 1.0;       // 0: the strip under the buttons draws the dots instead (loading_controls.gd)

float sd_box(vec2 p, vec2 h, float r) {
	vec2 q = abs(p) - h + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
vec4 photo_px(vec2 px, float lod) {
	vec2 uv = (px - photo_box.xy) / photo_box.zw * 0.5 + 0.5;
	vec4 c = textureLod(photo, clamp(uv, 0.0, 1.0), lod);
	c.a *= step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	return c;
}
// words come premultiplied from their viewport
vec4 words_px(vec2 px) {
	vec2 uv = (px - words_box.xy) / words_box.zw * 0.5 + 0.5;
	vec4 c = textureLod(words, clamp(uv, 0.0, 1.0), 0.0);
	return c * step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
}
// the wait as a line of halftone: 21 dots that swell one after the other
float wait_dots(vec2 px, vec2 c, float k, out float on) {
	float pitch = 15.0;
	float x = (px.x - c.x) / pitch + 10.5;
	float i = floor(x);
	on = clamp(k * 21.0 - i, 0.0, 1.0);
	float r = mix(1.7, 5.0, on);
	float d = length(vec2((fract(x) - 0.5) * pitch, px.y - c.y));
	return (1.0 - smoothstep(r - 0.6, r + 0.6, d)) * step(0.0, i) * step(i, 20.0) * row_on;
}
