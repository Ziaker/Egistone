shader_type canvas_item;
// Option A "Trama": a colour plate of the wordmark rendered as a halftone dot screen (carnelian / gold ghost
// copies behind the key wordmark). `phase` shifts the dots a little for the slow ink breathing; `duty` is the
// dot radius as a fraction of the cell (0.5 = 50% print screen).
uniform float phase = 0.0;
uniform float duty = 0.47;
uniform float cell = 5.6;
uniform vec2 origin = vec2(0.0);
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec4 c = COLOR;
	vec2 sp = lp + origin;
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * sp / cell;
	vec2 f = fract(q + vec2(phase)) - 0.5;
	float d = length(f);
	float r = clamp(duty + phase * 0.05, 0.0, 0.68);
	float aa = fwidth(d) * 1.35;
	float m = 1.0 - smoothstep(r - aa, r + aa, d);
	c.a *= m;
	if (c.a <= 0.001) {
		discard;
	}
	COLOR = c;
}
