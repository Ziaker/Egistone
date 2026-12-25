// Break 4: the zigzag of the drum lets go of the edge of the block. Each triangle leaps at every knock and falls back on the block,
// which is a size smaller; at the last one they all fly. One mesh of 16 low pyramids: CUSTOM0 = side (xy), place on the side, chance.
shader_type spatial;
render_mode cull_back, shadows_disabled;

uniform vec3 own : source_color = vec3(1.0);
uniform float knock = 0.15;
instance uniform float t : instance_index(0) = 0.0;
varying vec3 tone;

void vertex() {
	vec2 d = CUSTOM0.xy;
	vec2 side = vec2(-d.y, d.x);
	float h = CUSTOM0.w;
	float i = min(floor(t / knock), 3.0);
	float u = t - i * knock;
	float from = i < 0.5 ? 0.45 : (i < 1.5 ? 0.385 : (i < 2.5 ? 0.30 : 0.21));
	float to = i < 0.5 ? 0.385 : (i < 1.5 ? 0.30 : 0.21);
	float edge = i > 2.5 ? 0.21 : mix(from, to, smoothstep(0.0, 0.09, u));
	float jump = i > 2.5 ? 0.0 : smoothstep(0.0, 0.025, u) * exp(-u * 12.0) * 1.35;
	float leap = (0.03 + 0.055 * i) * jump * (0.75 + 0.5 * h);
	float fly = i > 2.5 ? u : 0.0;
	float size = (i > 2.5 ? 0.85 : 0.18 + 0.85 * jump) * (1.0 - smoothstep(0.05, 0.17, fly));
	float turn = fly * (h - 0.5) * 30.0;
	mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	vec2 v = spin * VERTEX.xy;
	vec2 nn = spin * NORMAL.xy;
	vec2 p = d * (edge + leap + fly * (1.3 + h) + v.y * size) + side * (CUSTOM0.z * edge * (1.0 + fly * 1.6) + v.x * size);
	VERTEX = vec3(p, VERTEX.z * size + 0.22 + leap * 1.5);
	NORMAL = vec3(d * nn.y + side * nn.x, NORMAL.z);
	tone = UV.x < 0.5 ? own : vec3(0.956, 0.701, 0.434);
}

void fragment() {
	ALBEDO = tone;
	ROUGHNESS = 0.9;
	EMISSION = tone * 0.30;
}
