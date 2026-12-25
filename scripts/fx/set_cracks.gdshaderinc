// The block cracked by the sound of the boss's drum (scripts/fx/set_barrel_fx.gd; maps by tools/art/set_cracks.py). The pieces of the face
// come apart: each one slides a little, leans to its own side and takes its paint with it; the gaps are deep and have an edge.
// code = side the sound came from (0 left, 1 below, 2 right, 3 above, 4..7 the corners from the lower left on) * 10 + depth 0..3.
uniform sampler2D crack_lines : hint_default_white, filter_linear_mipmap;
uniform sampler2D crack_shards : hint_default_black, filter_linear_mipmap;

struct Cracks {
	float gap;      // 1 inside a gap
	float chip;     // 1 where a piece fell off
	float edge;     // 1 at the lip of a gap
	vec2 slip;      // how far the piece slid, in the units of the block
	vec2 lean;
	float worn;     // 0..1 paint gone dull
	float fresh;    // light that runs along a crack while it opens
};

vec4 crack_tap(vec2 q, float right_half) {
	q = clamp(q, vec2(-0.494), vec2(0.494));
	return texture(crack_lines, vec2(q.x * 0.5 + 0.25 + right_half * 0.5, 0.5 - q.y));
}

float crack_depth(vec4 l, vec3 w, float fall) {
	vec3 d = l.rgb * 0.12 - w;
	d += (1.0 - step(0.0001, w)) * 9.0;
	return min(min(d.x, min(d.y, d.z)), mix(0.05, -0.05, l.a) + (1.0 - fall) * 9.0);
}

Cracks set_cracks(vec2 p, float code) {
	float side = floor(code * 0.1 + 0.0001);
	float lv = code - side * 10.0;
	float right_half = step(3.5, side);
	float turns = mod(side, 4.0);
	vec2 cs = turns < 0.5 ? vec2(1.0, 0.0) : (turns < 1.5 ? vec2(0.0, 1.0) : (turns < 2.5 ? vec2(-1.0, 0.0) : vec2(0.0, -1.0)));
	mat2 back = mat2(vec2(cs.x, cs.y), vec2(-cs.y, cs.x));          // from the map to the block
	vec2 q = p * back;                                              // the transpose: from the block to the map
	vec3 open = clamp(vec3(lv, lv - 1.0, lv - 2.0), 0.0, 1.0);
	float r = length(q - mix(vec2(-0.6, 0.0), vec2(-0.56), right_half));
	vec3 ran = smoothstep(vec3(0.0), vec3(0.30), open * 1.75 - r);  // the crack runs away from the blow
	vec3 w = vec3(0.0150 + 0.007 * open.y + 0.006 * open.z, 0.0125 + 0.006 * open.z, 0.0100) * ran;
	vec4 l = crack_tap(q, right_half);
	float e = crack_depth(l, w, ran.z);
	float aa = max(fwidth(e), 0.002);
	aa = min(aa, 0.02);
	vec2 g = vec2(crack_depth(crack_tap(q + vec2(0.008, 0.0), right_half), w, ran.z), crack_depth(crack_tap(q + vec2(0.0, 0.008), right_half), w, ran.z)) - e;
	Cracks c;
	c.gap = 1.0 - smoothstep(-aa, aa, e);
	c.chip = smoothstep(0.4, 0.6, l.a) * ran.z;
	c.edge = (1.0 - smoothstep(0.0, 0.030, e)) * (1.0 - c.gap);
	vec4 s = texture(crack_shards, vec2(clamp(q.x, -0.494, 0.494) * 0.5 + 0.25 + right_half * 0.5, 0.5 - clamp(q.y, -0.494, 0.494))) * 2.0 - 1.0;
	c.slip = back * (s.rg * 0.010 * ran.x + s.ba * (0.010 * ran.y + 0.017 * ran.z));
	c.lean = back * (s.rg * 0.16 * ran.x + s.ba * (0.16 * ran.y + 0.22 * ran.z) - g * 90.0 * c.edge);
	c.worn = 0.06 * ran.x + 0.07 * ran.y + 0.08 * ran.z;
	float now = fract(lv);
	c.fresh = now * (1.0 - now) * 4.0 * exp(-pow((r - now * 1.75) * 3.0, 2.0)) * (c.edge + c.gap);
	return c;
}

// The point of the pattern under a point of the block: the sides go on with the lines of the face.
vec2 crack_point(vec3 v, vec3 n) {
	float deep = 0.23 - v.z;
	if (abs(n.z) > 0.6) { return v.xy; }
	return abs(n.y) > abs(n.x) ? vec2(v.x, sign(n.y) * (0.494 - deep)) : vec2(sign(n.x) * (0.494 - deep), v.y);
}

vec3 crack_paint(vec3 c, Cracks k, float grain) {
	float grey = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(c, vec3(grey) * vec3(1.02, 0.96, 0.88) + 0.012, k.worn);
	c = mix(c, vec3(0.56, 0.43, 0.29) * (0.7 + 0.5 * grain), k.edge * 0.45);                       // raw stone at the lip
	vec3 core = mix(vec3(0.020, 0.009, 0.010), vec3(0.150, 0.098, 0.064) * (0.55 + 0.9 * grain), k.chip);
	return mix(c, core, k.gap);
}
