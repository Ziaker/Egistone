// Ink contour (inverted hull): the Moebius line around every stone (Sable: lines are the last readability layer).
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

uniform vec3 ink : source_color = vec3(0.165, 0.122, 0.102);
uniform float width = 0.014;
instance uniform float dissolve : instance_index(8) = 0.0;
instance uniform float wrap_anim : instance_index(11) = 0.0;
instance uniform float wrap_white : instance_index(12) = 0.0;
instance uniform float sand_wear : instance_index(14) = 0.0;

#include "res://prototypes/egistone/radial_fracture.gdshaderinc"

void vertex() {
	float rf_dead = 0.0;
	if (wrap_anim < -3.5) {
		VERTEX = radial_fracture_vertex(VERTEX, COLOR, wrap_white, sand_wear, rf_dead);
	}
	if (rf_dead > 0.5) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX += NORMAL * width * (1.0 - dissolve);
	}
}

void fragment() {
	if (dissolve > 0.6) {
		discard;
	}
	ALBEDO = ink;
}
