// Ring of sound of look A: the ridge a struck skin sends out. A clean rounded line of hide with an ink edge, that trembles along its
// circle as a string does. It thins and fades before the rock at the sides of the board (x 0..6). One quad.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 lit : source_color = vec3(1.0, 0.90, 0.74);
uniform vec3 body_c : source_color = vec3(0.90, 0.66, 0.42);
uniform vec3 shade : source_color = vec3(0.20, 0.08, 0.09);
instance uniform float front : instance_index(0) = 0.0;    // radius of the first ridge
instance uniform float power : instance_index(1) = 1.0;
instance uniform float ridges : instance_index(2) = 3.0;
instance uniform float gap : instance_index(3) = 0.34;
instance uniform float wide : instance_index(4) = 1.0;
varying vec2 pos;
varying float board_x;

void vertex() {
	pos = VERTEX.xy;
	board_x = (MODEL_MATRIX * vec4(VERTEX, 1.0)).x;
}

void fragment() {
	float r = length(pos);
	vec2 dir = pos / max(r, 0.001);
	float ang = atan(dir.y, dir.x);
	float side = dot(dir, vec2(-0.55, 0.83));             // the sun of the board is high on the left
	float air = smoothstep(0.02, 0.55, min(board_x, 6.0 - board_x));
	float aa = fwidth(r);
	vec3 col = vec3(0.0);
	float a = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		if (k >= ridges) { break; }
		float c = front - k * gap;
		if (c < 0.12) { continue; }
		float tremble = 0.017 * power * min(1.0, c) * sin(ang * (18.0 + 6.0 * k)) * sin(TIME * 52.0 + k * 1.7);
		float w = (0.066 - 0.018 * k) * wide * mix(0.35, 1.0, power) * mix(0.2, 1.0, air);
		float d = r - c - tremble;
		float body = 1.0 - smoothstep(w - aa, w + aa, abs(d));
		float ink = (1.0 - smoothstep(w + 0.018 - aa, w + 0.018 + aa, abs(d))) * 0.80;
		vec3 paint = mix(body_c, lit, smoothstep(-0.5, 0.6, d / w * side));
		vec3 layer = mix(shade, paint, body);
		float la = max(body, ink) * smoothstep(0.0, 0.35, power) * air * (1.0 - 0.22 * k);
		col += layer * la * (1.0 - a);
		a = a + la * (1.0 - a);
	}
	ALBEDO = col;
	ALPHA = a;
}
