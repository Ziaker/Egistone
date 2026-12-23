shader_type canvas_item;
render_mode unshaded;
// What is behind the gate of the Duat: a passage of stone doorways, one inside the other, drawn in ink, and at its far end
// the cold light of the Duat, which runs along the edges of the stones and lies on the floor with a low smoke.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 size = vec2(620.0, 610.0);
uniform float power = 0.5;       // 0 = asleep, 1 = the gate opens
uniform float speed = 1.0;

const float VANISH = 0.56;       // height of the far door
const float END = 0.17;          // its size, in halves of the opening

void fragment() {
	float t = TIME * speed;
	float glow = mix(0.22, 1.0, power);
	vec2 grain = texture(noise_tex, UV * size / 300.0).rg - 0.5;
	vec2 uv = UV + (texture(noise_tex, UV * size / 1400.0).rg - 0.5) * 0.012;       // the hand of the pen
	vec2 v = vec2((uv.x - 0.5) * 2.0, uv.y < VANISH ? (uv.y - VANISH) / VANISH : (uv.y - VANISH) / (1.0 - VANISH));
	float side = abs(v.x);
	float m = max(side, abs(v.y));
	bool wall = side >= abs(v.y);
	bool ground = !wall && v.y > 0.0;
	float z = 1.0 / max(m, END);
	float near = smoothstep(1.0, 1.0 / END, z);      // 0 at the threshold, 1 at the far door

	float s = (z - 1.0) * 1.15 + 0.12;
	float ring = fract(s);
	float w = clamp(fwidth(z) * 1.15, 0.002, 0.25);
	float jamb = 1.0 - smoothstep(0.50 - w, 0.50 + w, ring);
	float ink = max(smoothstep(w * 2.2, w * 0.6, abs(ring - 0.50)), smoothstep(w * 2.2, w * 0.6, min(ring, 1.0 - ring)));
	// courses of the wall and slabs of the floor, along the passage
	float along = wall ? v.y / max(side, 0.001) : v.x / max(abs(v.y), 0.001);
	float c0 = fract(along * (wall ? 3.0 : 2.5) + (jamb > 0.5 ? 0.0 : 0.5));
	float cw = clamp(fwidth(along) * 3.0, 0.004, 0.25);
	ink = max(ink, smoothstep(cw * 1.6, cw * 0.4, min(c0, 1.0 - c0)) * 0.55);

	vec3 stone = mix(vec3(0.115, 0.090, 0.215), vec3(0.22, 0.52, 0.86), pow(near, 0.75) * glow);
	float face = ground ? 0.95 : mix(0.42, 1.0, jamb);
	vec3 c = stone * face * (1.0 + grain.x * 0.30);
	// the light catches the edge of each doorway that looks at the far end
	if (!ground) {
		c += vec3(0.28, 0.66, 0.98) * smoothstep(0.30, 0.48, ring) * jamb * glow * (0.12 + 0.60 * near);
	}
	c = mix(c, vec3(0.030, 0.024, 0.085), ink * (0.85 - 0.45 * near * glow));

	float a = texture(noise_tex, UV * size / 420.0 * vec2(0.42, 0.20) + vec2(0.012 * t, 0.040 * t)).r;
	float b = texture(noise_tex, UV * size / 420.0 * vec2(0.90, 0.40) + vec2(0.31 - 0.016 * t, 0.070 * t)).g;
	float smoke = smoothstep(0.34, 0.78, a * 0.6 + b * 0.4);
	if (ground) {
		float beam = exp(-pow(v.x / (END * 0.9 + 0.55 * v.y), 2.0));
		c += vec3(0.20, 0.52, 0.86) * beam * glow * (0.35 + 0.65 * near);
	}
	float low = smoothstep(0.50, 1.0, UV.y);
	c += vec3(0.10, 0.30, 0.52) * smoke * low * glow * 0.55;
	// the far door
	float e = max(side, abs(v.y)) / END;
	float open = smoothstep(1.03, 0.97, e);
	c = mix(c, mix(vec3(0.16, 0.42, 0.78), vec3(0.80, 0.95, 1.0), clamp(0.35 + 0.65 * smoke + 0.3 * v.y / END, 0.0, 1.0)) * mix(0.35, 1.0, glow), open);
	c += vec3(0.22, 0.55, 0.90) * exp(-pow(max(0.0, length(v) - END * 0.8) * 2.6, 2.0) * 3.0) * (1.0 - open) * glow * 0.45;
	COLOR = vec4(c, COLOR.a);
}
