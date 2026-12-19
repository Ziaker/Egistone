// Raw limestone inside a broken chunk, fading with the chunk (Item 1).
shader_type spatial;
render_mode cull_back, depth_draw_always;

uniform vec3 stone : source_color = vec3(0.7, 0.6, 0.47);
instance uniform float fade : instance_index(11) = 0.0;
instance uniform float heat : instance_index(1) = 0.0;
uniform vec3 own_color : source_color = vec3(1.0, 0.7, 0.4);

void fragment() {
	ALBEDO = stone;
	ROUGHNESS = 0.95;
	EMISSION = own_color * heat * 0.5;
	ALPHA = 1.0 - fade;
}
