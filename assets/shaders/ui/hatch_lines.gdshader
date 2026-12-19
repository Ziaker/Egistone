shader_type canvas_item;
// Option B "Rashura": fills a canvas item (a shadow polygon or a ghost wordmark) with parallel diagonal hatch
// lines. `phase` (tweened in small steps) makes the lines "boil" like hand-redrawn pencil hatching.
uniform float phase = 0.0;
uniform float cell = 5.4;
uniform float duty = 0.46;   // stroke thickness as a fraction of the cell
uniform vec4 tint : source_color = vec4(0.42, 0.24, 0.16, 1.0);
uniform float alpha = 1.0;
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float l = (lp.x + lp.y * 0.82) / cell + phase;
	float f = abs(fract(l) - 0.5);
	float aa = fwidth(l) * 1.3;
	float line = 1.0 - smoothstep(duty * 0.5 - aa, duty * 0.5 + aa, f);
	vec4 c = COLOR;
	COLOR = vec4(tint.rgb, c.a * line * alpha);
	if (COLOR.a <= 0.001) {
		discard;
	}
}
