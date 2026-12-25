// Ink line of a block squeezed by break 5: the line of prototypes/egistone/ink_outline.gdshader that follows the waist.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

#include "res://scripts/fx/set_waist.gdshaderinc"
uniform vec3 ink : source_color = vec3(0.165, 0.122, 0.102);
instance uniform float wrap_white : instance_index(12) = 0.0;
instance uniform float sand_film : instance_index(13) = 0.0;

void vertex() {
	VERTEX = set_waist(VERTEX, wrap_white, max(0.0, -sand_film)) + NORMAL * 0.014 * min(1.0, set_waist_width(VERTEX.y, wrap_white, max(0.0, -sand_film)) * 6.0) * (1.0 - smoothstep(0.6, 1.0, -sand_film));
}

void fragment() {
	ALBEDO = ink;
}
