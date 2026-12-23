shader_type canvas_item;
uniform float k = 0.0;
uniform vec3 col : source_color = vec3(0.02, 0.06, 0.30);
uniform vec2 at = vec2(0.67, 0.13);   // the boss's portrait
void fragment() {
	float d = length((UV - at) * vec2(0.75, 1.0));
	COLOR = vec4(col, k * mix(0.62, 0.30, smoothstep(0.0, 0.9, d)));
}
