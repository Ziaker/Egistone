shader_type canvas_item;
// What the Codex has not met yet: the same picture as a shadow in brown ink, its relief barely readable.
uniform vec4 ink : source_color = vec4(0.23, 0.125, 0.14, 1.0);
uniform float relief = 0.30;   // how much of the light and dark of the picture is left
uniform float white_key = 0.0; // 1 = the picture sits on white (painted gods): the white becomes paper

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float l = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	float a = t.a;
	if (white_key > 0.5) {
		float low = min(t.r, min(t.g, t.b));
		a *= smoothstep(0.97, 0.86, low);
	}
	COLOR = vec4(ink.rgb * (1.0 - relief + 2.0 * relief * l), a * 0.94 * COLOR.a);
}
