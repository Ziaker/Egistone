shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// The ink line around the pieces of the frieze: always at the upper and lower edge of the bar, and around a whole piece once it is loose.
#include "res://scripts/fx/brim_break.gdshaderinc"
uniform vec3 ink : source_color;

void vertex() {
	int id = int(CUSTOM0.z + 0.5);
	vec3 c = vec3(CUSTOM0.xy, 0.0);
	VERTEX = turned(VERTEX + NORMAL * 0.016 * max(CUSTOM0.w, shift[id].w) - c, spin[id]) + c + shift[id].xyz;
}

void fragment() {
	ALBEDO = ink;
}
