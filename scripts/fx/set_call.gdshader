// Ring of the curses of Set (scripts/fx/set_curses_fx.gd, set_barrel_fx.gd): the ridge of set_ripple.gdshader, seen whole. It passes in front
// of the rock and of the sand, so it is never cut by them, and it can leave from the outline of a block (square 1: it opens as a square with
// soft corners around the block and is round by the time it goes).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

uniform vec3 lit : source_color = vec3(1.0, 0.90, 0.74);
uniform vec3 body_c : source_color = vec3(0.90, 0.66, 0.42);
uniform vec3 shade : source_color = vec3(0.20, 0.08, 0.09);
instance uniform float front : instance_index(0) = 0.0;    // radius of the first ridge (half a side while it is square)
instance uniform float power : instance_index(1) = 1.0;
instance uniform float ridges : instance_index(2) = 1.0;
instance uniform float gap : instance_index(3) = 0.24;
instance uniform float wide : instance_index(4) = 1.0;
instance uniform float square : instance_index(5) = 0.0;
instance uniform float inner : instance_index(6) = 0.0;    // no ridge is drawn inside this radius: the block that calls stays clean
varying vec2 pos;

void vertex() {
	pos = VERTEX.xy;
}

void fragment() {
	float n = mix(2.0, 7.0, square);
	vec2 q = max(abs(pos), vec2(0.0001));
	float r = pow(pow(q.x, n) + pow(q.y, n), 1.0 / n);
	vec2 dir = pos / max(length(pos), 0.001);
	float ang = atan(dir.y, dir.x);
	float side = dot(dir, vec2(-0.55, 0.83));             // the sun of the board is high on the left
	float aa = fwidth(r);
	vec3 col = vec3(0.0);
	float a = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		if (k >= ridges) { break; }
		float c = front - k * gap;
		if (c <= inner) { continue; }
		float tremble = 0.017 * power * min(1.0, c) * sin(ang * (18.0 + 6.0 * k)) * sin(TIME * 52.0 + k * 1.7) * (1.0 - square);
		float w = (0.066 - 0.018 * k) * wide * mix(0.35, 1.0, power) * smoothstep(0.0, 0.10, c - inner);
		float d = r - c - tremble;
		float body = 1.0 - smoothstep(w - aa, w + aa, abs(d));
		float ink = (1.0 - smoothstep(w + 0.018 - aa, w + 0.018 + aa, abs(d))) * 0.80;
		vec3 paint = mix(body_c, lit, smoothstep(-0.5, 0.6, d / max(w, 0.001) * side));
		vec3 layer = mix(shade, paint, body);
		float la = max(body, ink) * smoothstep(0.0, 0.35, power) * (1.0 - 0.22 * k) * smoothstep(0.0, 0.04, c - inner);
		col += layer * la * (1.0 - a);
		a = a + la * (1.0 - a);
	}
	ALBEDO = col;
	ALPHA = a;
}
