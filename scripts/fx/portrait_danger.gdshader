shader_type canvas_item;
void fragment() {
	// study data-pdanger: radial red toward the edges of the picture, clear in the middle
	float a = texture(TEXTURE, UV).a;
	float r = length((UV - vec2(0.5, 0.58)) * vec2(1.0, 1.25));
	COLOR = vec4(0.78, 0.2, 0.14, a * COLOR.a * smoothstep(0.3, 0.62, r) * 0.6);
}
