shader_type spatial;
// The pieces of the frieze of the brim (brim_break.gd): the painted face, and the plaster of the sides and of the crumbs in the colour of the vertex.
#include "res://scripts/fx/brim_break.gdshaderinc"
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void vertex() {
	int id = int(CUSTOM0.z + 0.5);
	vec3 c = vec3(CUSTOM0.xy, 0.0);
	VERTEX = turned(VERTEX - c, spin[id]) + c + shift[id].xyz;
	NORMAL = turned(NORMAL, spin[id]);
}

void fragment() {
	ALBEDO = mix(texture(paint, UV).rgb, COLOR.rgb, COLOR.a);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
