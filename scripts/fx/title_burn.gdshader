shader_type canvas_item;
// Menu ribbon eaten by Anubis's blue fire: a ragged hole round the flame, a charred rim, scorched cloth beyond
// it. Once the hole is as wide as it gets it never grows again, but its rim goes on burning: it crawls upwards like a flame
// and embers run along it, blue as the fire of the lantern (creator, 2026-12-22). Works on any ribbon, words included: everything is measured on the screen, from the fire.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 heart = vec2(240.0, 901.0);       // the fire, screen px
uniform float reach = 72.0;
uniform float grow = 1.0;                      // 0 whole ribbon .. 1 burnt as far as it goes
uniform float t = 0.0;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 p = at - heart;
	p.y -= clamp(p.y, -56.0, 34.0);            // the lantern is taller than wide: a capsule, not a circle
	vec2 up = vec2(5.0 * sin(t * 0.7 + at.y * 0.03), t * 21.0);                       // the way the rim crawls
	float n = texture(noise_tex, at / 260.0).r * 0.44 + texture(noise_tex, (at + up) / 135.0 + 0.3).g * 0.38 + texture(noise_tex, (at + up * 1.9) / 62.0 + 0.1).r * 0.18 - 0.5;
	float bite = texture(noise_tex, (at + up * 1.4) / 34.0 + 0.7).b - 0.5;
	float d = length(p) - (reach + 58.0 * n + 9.0 * bite) * grow - 16.0 * (grow - 1.0);
	vec4 c = COLOR;
	float run = texture(noise_tex, vec2(at.x / 120.0 - t * 0.05, at.y / 88.0 + t * 0.42)).g;      // embers running along the rim
	float pulse = 0.35 + 0.90 * smoothstep(0.36, 0.66, run) + 0.12 * sin(t * 6.3 + at.y * 0.09);
	float scorch = smoothstep(58.0, 12.0, d + 16.0 * bite);
	c.rgb = mix(c.rgb, c.rgb * vec3(0.38, 0.22, 0.15), scorch * 0.90);
	float charred = smoothstep(21.0, 11.0, d + 12.0 * bite);
	c.rgb = mix(c.rgb, vec3(0.022, 0.024, 0.050), charred);
	float ember = exp(-pow((d - 2.6) / (2.0 + 1.9 * smoothstep(0.40, 0.65, run)), 2.0)) * (0.55 + 0.45 * smoothstep(0.30, 0.55, run));
	c.rgb = mix(c.rgb, mix(vec3(0.07, 0.17, 0.98), vec3(0.66, 0.90, 1.0), clamp(pulse * ember, 0.0, 1.0)), clamp(ember * (0.75 + 0.60 * pulse), 0.0, 1.0));
	float veins = smoothstep(0.045, 0.0, abs(texture(noise_tex, (at + up * 0.5) / 70.0 + 0.45).r - 0.5)) * charred * smoothstep(18.0, 5.0, d);   // cracks that still glow in the char
	c.rgb += vec3(0.10, 0.30, 1.0) * veins * pulse * 0.8;
	c.a *= smoothstep(-0.6, 0.9, d);
	COLOR = c;
}
