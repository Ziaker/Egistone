// Ink line round the staves of the torn drum. The rags carry their own line in the paint: they are thrown away here.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

#define TORN
#include "res://scripts/fx/set_barrel.gdshaderinc"
uniform vec3 ink : source_color = vec3(0.165, 0.122, 0.102);

void vertex() {
	barrel(VERTEX, NORMAL, UV2, CUSTOM0, CUSTOM1);
	VERTEX = UV2.x > 1.5 ? vec3(0.0, 0.0, -2.0) : VERTEX + NORMAL * 0.010;
}

void fragment() {
	ALBEDO = ink;
}
