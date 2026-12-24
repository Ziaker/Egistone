shader_type canvas_item;
render_mode unshaded;
// The pause as the sundial of the Valley of the Kings (limestone flake, about 1250 BC): the board stops and the sun is in the player's hand.
// The peg's shadow points at the choice; the same sun rakes over the chisel marks of the stone.
uniform sampler2D stone_n : filter_linear_mipmap, repeat_disable;     // r height, g normal y, b normal x, a outline
uniform sampler2D stone_c : filter_linear_mipmap, repeat_disable;
uniform sampler2D ink : filter_linear, repeat_disable;                // r carbon black, g red ochre, b words (black)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 box = vec2(720.0, 560.0);
uniform vec2 peg = vec2(360.0, 200.0);     // foot of the peg, in the slab
uniform float reach = 322.0;               // radius of the dial
uniform float angle = 0.0;                 // of the shadow, 0 straight down, + to the right
uniform float len = 1.0;                   // of the shadow
uniform float seen = 3.0;                  // the drawing appears up to this angle
uniform float word_k = 1.0;                // title and notes
uniform float heat[5];                     // each sector, from the left
uniform vec4 accent : source_color = vec4(0.72, 0.20, 0.12, 1.0);
uniform vec4 night : source_color = vec4(1.0);
uniform float sunset = 0.0;                // 0 white light, 1 low red light
uniform float t = 0.0;

vec4 nz(vec2 p) { return texture(noise_tex, p); }
const float CUTS[6] = { -1.5708, -0.9774, -0.4712, 0.4712, 0.9774, 1.5708 };

void fragment() {
	vec2 p = UV * box;
	vec4 s = texture(stone_n, UV);
	float outline = smoothstep(0.35, 0.65, s.a);
	vec3 n = vec3(s.b * 2.0 - 1.0, s.g * 2.0 - 1.0, 0.0);
	n.xy *= 1.7;
	n.xy /= max(1.0, length(n.xy) * 1.16);
	n.z = sqrt(max(0.05, 1.0 - dot(n.xy, n.xy)));
	vec2 to_sun = -vec2(sin(angle), cos(angle));
	float low = abs(angle) / 1.5708;                                  // near the horizon the light rakes
	vec3 l = normalize(vec3(to_sun, mix(1.05, 0.60, low * low)));
	float df = max(dot(n, l), 0.0);
	vec3 lamp = mix(vec3(1.16, 1.09, 0.96), vec3(1.24, 0.86, 0.60), clamp(low * 0.85 + sunset, 0.0, 1.0));
	vec3 sky = vec3(0.40, 0.40, 0.58);
	vec3 base = texture(stone_c, UV).rgb;

	// --- drawn with a reed brush: it skips on the rough places ---
	vec2 q = p - peg;
	float an = atan(q.x, q.y);                                        // 0 down, + right
	float r = length(q);
	vec2 wob = (nz(p / 60.0).rg - 0.5) * 2.2;
	vec4 ik = texture(ink, (p + wob) / box);
	float dry = 1.0 - 0.62 * smoothstep(0.56, 0.74, nz(p / vec2(34.0, 20.0)).r * 0.6 + (1.0 - s.r) * 0.62 - 0.06);
	float out_k = smoothstep(an - 0.10, an + 0.02, seen);
	float below = step(0.0, q.y - 4.0);
	float vis = mix(word_k, out_k, below);
	float solid = 1.0 - 0.30 * smoothstep(0.60, 0.80, nz(p / 26.0).r);
	// a wash of ochre in the sector under the finger
	float wash = 0.0;
	for (int i = 0; i < 5; i++) {
		float inside = smoothstep(0.0, 0.016, an - CUTS[i]) * smoothstep(0.0, 0.016, CUTS[i + 1] - an);
		wash += inside * heat[i];
	}
	float ed = reach - 5.0 + (nz(p / 40.0).g - 0.5) * 7.0;
	wash *= smoothstep(ed, ed - 3.0, r) * smoothstep(20.0, 34.0, r) * below;
	base = mix(base, base * mix(vec3(1.0), accent.rgb * 1.25 + 0.16, 0.86), wash * (0.84 + 0.22 * (nz(p / vec2(150.0, 46.0)).b - 0.5) * 2.0));
	base = mix(base, vec3(0.500, 0.130, 0.065), clamp(ik.g * dry * vis, 0.0, 1.0) * 0.90);
	base = mix(base, vec3(0.105, 0.075, 0.072), clamp(max(ik.r * dry, texture(ink, UV).b * solid) * vis, 0.0, 1.0) * 0.95);

	// --- the hole and the shadow of the peg ---
	float hole = smoothstep(15.0, 11.5, length(q * vec2(1.0, 1.12)));
	vec2 dir = vec2(sin(angle), cos(angle));
	float along = dot(q, dir), across = abs(dot(q, vec2(dir.y, -dir.x)));
	float ln = (reach + 34.0) * len;
	float half_w = mix(7.0, 9.5, clamp(along / 330.0, 0.0, 1.0)) * smoothstep(ln + 16.0, ln - 34.0, along);
	float soft = mix(1.2, 8.0, clamp(along / 340.0, 0.0, 1.0));
	float sh = smoothstep(half_w + soft, half_w - soft, across) * smoothstep(-3.0, 6.0, along) * smoothstep(ln + soft, ln - soft, along) * step(0.02, len);
	// thin clouds pass
	float cloud = smoothstep(0.46, 0.70, nz(p / 1300.0 + vec2(t * 0.012, t * 0.004)).r) * 0.20;
	float lit = df * (1.0 - (0.80 - 0.34 * wash) * sh) * (1.0 - cloud);      // the word that was chosen is read through the shadow
	vec3 c = base * (sky * 0.60 * (0.75 + 0.25 * n.z) + lamp * lit * 0.96);
	c *= 0.80 + 0.26 * smoothstep(0.05, 0.62, s.r);
	c *= 1.0 + 0.24 * wash * low;                                    // the raking light is dim: the chosen hour stays bright
	c = mix(c, vec3(0.05, 0.03, 0.03), hole * 0.92);
	// the thickness of the flake: a lit lip above, dark below
	float rim = smoothstep(0.98, 0.62, s.a) * outline;
	c *= 1.0 - 0.45 * rim;
	COLOR = vec4(c * night.rgb, outline);
}
