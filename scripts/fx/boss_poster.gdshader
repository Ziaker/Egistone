shader_type canvas_item;
// One of the two torn posters that hide the board when a boss fight starts (scripts/ui/boss_intro.gd; decisions.md §63): ground with
// engraved rays, a disc, the god's figure, paper grain, the torn seam with its cream lip and a soft shadow. One quad, one pass.
uniform sampler2D figure : filter_linear, repeat_disable;
uniform sampler2D grain_tex : filter_linear, repeat_enable;
uniform vec2 size = vec2(960.0, 2600.0);
uniform vec2 origin = vec2(-120.0, -700.0);      // where the quad starts, in the 720 x 1280 layout
uniform float side = 1.0;                        // 1: the upper poster, -1: the lower one
uniform float rip[128];                          // the tear: px off the seam every 13 px
uniform vec4 ground : source_color = vec4(0.29, 0.15, 0.27, 1.0);
uniform vec4 disc : source_color = vec4(0.61, 0.33, 0.44, 1.0);
uniform vec4 ray : source_color = vec4(1.0, 0.83, 0.42, 0.13);
uniform vec4 lip : source_color = vec4(0.984, 0.925, 0.796, 1.0);
uniform vec2 disc_at = vec2(430.0, 250.0);
uniform vec3 fig = vec3(388.0, 14.0, 1.12);      // middle of the top of the figure and its scale
uniform float flip = 1.0;                        // -1: mirrored
uniform float has_figure = 0.0;
uniform vec3 flame = vec3(0.0);                  // where the light of the lantern is, and how strong
uniform float t = 0.0;

const float DISC = 250.0;

float tear(float x, float off) {
	float k = (x + 260.0) / 13.0 + off;
	int i = int(floor(k));
	return mix(rip[i & 127], rip[(i + 1) & 127], fract(k));
}

void fragment() {
	vec2 p = origin + UV * size;
	float seam = 690.0 - p.x * 0.2;
	float d = (p.y - seam - tear(p.x, 0.0)) * side;                            // < 0: on the poster
	float e = (p.y - seam - tear(p.x, 0.0)) * side - 11.0 - tear(p.x, 47.0) * 0.3;   // < 0: on its cream lip
	float shade = smoothstep(34.0, 0.0, e) * 0.5;
	if (shade <= 0.0) {
		discard;
	}
	vec3 c = ground.rgb;
	vec2 q = p - disc_at;
	float r = length(q);
	float a = atan(q.y, q.x) + t * 0.05;
	float step_a = TAU / 24.0;
	float w = abs(fract(a / step_a) - 0.5) * step_a;
	c = mix(c, ray.rgb, ray.a * smoothstep(0.9, -0.9, (w - 0.042) * r));
	c = mix(c, disc.rgb, smoothstep(0.9, -0.9, r - DISC));
	vec2 f = (p - fig.xy) / fig.z;
	vec2 uv = vec2(f.x * flip + 350.0, f.y) / vec2(700.0, 1068.0);
	vec4 g = texture(figure, uv);
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	c = mix(c, g.rgb, g.a * inside.x * inside.y * has_figure);
	float l = max(0.0, 1.0 - length(p - flame.xy) / 150.0);
	vec3 glow = (vec3(1.0, 0.56, 0.22) * l * l * 0.75 + vec3(1.0, 0.9, 0.6) * pow(l, 5.0)) * flame.z;
	c = 1.0 - (1.0 - c) * (1.0 - clamp(glow, 0.0, 1.0));
	vec3 paper = mix(vec3(1.0), texture(grain_tex, p / vec2(320.0, 128.0)).rgb, 0.34);
	c *= paper;
	vec3 edge = lip.rgb * mix(vec3(1.0), paper, 0.5);
	float on_lip = smoothstep(0.8, -0.8, e);
	c = mix(edge, c, smoothstep(0.8, -0.8, d));
	COLOR = vec4(mix(vec3(0.08, 0.03, 0.05), c, on_lip), mix(shade, 1.0, on_lip) * COLOR.a);
}
