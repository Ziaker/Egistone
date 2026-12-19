shader_type canvas_item;
// Unlockable Ink & Papyrus continuous visual filter (Chain x15).
// Derived from impact.gdshader without strobing or center-blocking radial lines,
// preserving crisp symbol contours so all 6 hieroglyph tiles remain readable.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 ink : source_color = vec4(0.165, 0.122, 0.102, 1.0);
uniform vec4 bone : source_color = vec4(0.953, 0.918, 0.839, 1.0);
uniform vec4 mid_tint : source_color = vec4(0.76, 0.68, 0.54, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 orig = texture(screen_tex, SCREEN_UV).rgb;
	float l = luma(orig);
	// Subtle Sobel edge detection to keep glyphs and tile edges legible in monochrome.
	float l_n = luma(texture(screen_tex, SCREEN_UV + vec2(0.0, -px.y)).rgb);
	float l_s = luma(texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)).rgb);
	float l_e = luma(texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb);
	float l_w = luma(texture(screen_tex, SCREEN_UV + vec2(-px.x, 0.0)).rgb);
	float edge = clamp(abs(l_n - l_s) + abs(l_e - l_w), 0.0, 1.0);
	float grain = (hash21(floor(SCREEN_UV / px * 0.5)) - 0.5) * 0.04;
	float q = smoothstep(0.22, 0.68, l + grain);
	vec3 paper = mix(ink.rgb, mid_tint.rgb, smoothstep(0.16, 0.45, l + grain));
	paper = mix(paper, bone.rgb, q);
	// Crisp ink outlines on contrast transitions.
	paper = mix(paper, ink.rgb, smoothstep(0.14, 0.34, edge) * 0.88);
	COLOR = vec4(mix(orig, paper, intensity), 1.0);
}
