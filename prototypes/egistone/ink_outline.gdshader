// Ink contour (inverted hull): the Moebius line around every stone (Sable: lines are the last readability layer).
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

uniform vec3 ink : source_color = vec3(0.165, 0.122, 0.102);
uniform float width = 0.014;
instance uniform float dissolve : instance_index(8) = 0.0;

void vertex() {
	VERTEX += NORMAL * width * (1.0 - dissolve);
}

void fragment() {
	if (dissolve > 0.6) {
		discard;
	}
	ALBEDO = ink;
}
