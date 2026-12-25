// Ink line round the whole drum: the line of prototypes/egistone/ink_outline.gdshader that follows its shape.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

#include "res://scripts/fx/set_barrel.gdshaderinc"
uniform vec3 ink : source_color = vec3(0.165, 0.122, 0.102);

void vertex() {
	barrel(VERTEX, NORMAL, UV, CUSTOM0, CUSTOM1);
	VERTEX += NORMAL * 0.012;
}

void fragment() {
	ALBEDO = ink;
}
