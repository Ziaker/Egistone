shader_type canvas_item;
// Ra's title: the wave of heat that leaves the sun (title_bg.gdshader) goes on over the menu ribbons. As it passes, their
// cloth warms up and its gold thread lights. Same clock and same front as the sky's.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 sun = vec2(360.0, 273.0);        // screen px
uniform float px_scale = 0.766;               // screen px per art px
uniform float star_r = 75.0;                  // art px, as everything the wave is made of
uniform float pulse = 0.0;
uniform float pulse_age = 100.0;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = COLOR;
	if (pulse > 0.002) {
		float r = length(at - sun) / px_scale;
		float front = star_r + 20.0 + pulse_age * 250.0;
		float n = texture(noise_tex, at / 620.0 + vec2(0.0, -pulse_age * 0.05)).r;
		float wave = exp(-pow((r - front + 26.0 * (n - 0.5)) / 95.0, 2.0));
		float after = smoothstep(front, front - 420.0, r) * 0.32;                  // the warmth it leaves behind
		float k = clamp((wave + after) * pulse * (0.88 + 0.24 * n), 0.0, 1.0);
		float lum = dot(c.rgb, vec3(0.3, 0.59, 0.11));
		float thread = smoothstep(0.24, 0.40, c.r - c.b) * smoothstep(0.50, 0.65, lum);
		vec3 hot = c.rgb * mix(vec3(1.15, 1.02, 0.90), vec3(1.05, 0.83, 0.58), smoothstep(0.35, 0.85, lum)) + vec3(0.27, 0.10, 0.02) * (1.0 - lum);     // amber on the pale cloth, an ember glow on the dark
		c.rgb = mix(c.rgb, min(hot, vec3(1.0, 0.98, 0.90)), k);
		c.rgb += vec3(0.35, 0.22, 0.06) * thread * wave * pulse;
	}
	COLOR = c;
}
