shader_type canvas_item;
// Impact frame (anime / Tartakovsky): the whole screen collapses to ink and bone for a couple of frames,
// with the accent bleeding through the mid tones. `mode` 1 = positive, 2 = negative (inverted).
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float mode = 0.0;
uniform vec4 ink : source_color = vec4(0.165, 0.122, 0.102, 1.0);
uniform vec4 bone : source_color = vec4(0.953, 0.918, 0.839, 1.0);
uniform vec4 accent : source_color = vec4(0.62, 0.133, 0.133, 1.0);
uniform vec2 center = vec2(0.5, 0.5);

void fragment() {
	vec3 s = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(s, vec3(0.3, 0.59, 0.11));
	float hi = step(0.55, l);
	float mid = step(0.3, l) * (1.0 - hi);
	vec3 c = mix(ink.rgb, bone.rgb, hi);
	c = mix(c, accent.rgb, mid * 0.85);
	if (mode > 1.5) {
		c = mix(bone.rgb, ink.rgb, hi);
	}
	// radial speed lines
	vec2 d = SCREEN_UV - center;
	float a = atan(d.y, d.x);
	float lines = step(0.92, fract(sin(floor(a * 60.0) * 91.7) * 4375.0)) * smoothstep(0.15, 0.6, length(d));
	c = mix(c, mode > 1.5 ? ink.rgb : bone.rgb, lines * 0.85);
	COLOR = vec4(c, step(0.5, mode));
}
