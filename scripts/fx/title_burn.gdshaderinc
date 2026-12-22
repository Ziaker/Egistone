// Cloth eaten by Anubis's blue fire (creator, 2026-12-22): ragged hole, charred rim, embers running along it, scorched cloth
// beyond. Shared by the ribbons of his title (title_burn) and by the banner of his blue mummies (burn_banner).
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float t = 0.0;

// the way the rim crawls
vec2 burn_crawl(vec2 at) {
	return vec2(5.0 * sin(t * 0.7 + at.y * 0.03), t * 21.0);
}

// how ragged the rim is, both round 0: x broad tongues, y small bites
vec2 burn_rag(vec2 at, vec2 up) {
	float n = texture(noise_tex, at / 260.0).r * 0.44 + texture(noise_tex, (at + up) / 135.0 + 0.3).g * 0.38 + texture(noise_tex, (at + up * 1.9) / 62.0 + 0.1).r * 0.18 - 0.5;
	float bite = texture(noise_tex, (at + up * 1.4) / 34.0 + 0.7).b - 0.5;
	return vec2(n, bite);
}

// the cloth c at d px from the hole (less than 0: burnt away)
vec4 burn_cloth(vec4 c, vec2 at, vec2 up, float d, float bite) {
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
	return c;
}
