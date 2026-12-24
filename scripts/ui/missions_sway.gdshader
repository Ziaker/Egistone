shader_type canvas_item;
// The papyrus of the marsh leans with the wind; the water at its foot does not.
uniform float clock = 0.0;
void fragment() {
	float up = smoothstep(0.78, 0.0, UV.y);
	COLOR = texture(TEXTURE, UV + vec2((sin(clock * 0.9 + UV.x * 9.0) * 0.006 + sin(clock * 0.37 + UV.x * 3.0) * 0.005) * up, 0.0));
}
