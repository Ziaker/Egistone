// The eyes of the shadow of Tocaia: holes, only on the side that is up (see sobek_croc.gdshader).
// CUSTOM0 = bone, bone, weight of the first, how near the light the part is.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform mat4 bones[18];
uniform vec3 col : source_color = vec3(1.0);

void vertex() {
	vec4 p = vec4(VERTEX, 1.0);
	VERTEX = mix((bones[int(CUSTOM0.y)] * p).xyz, (bones[int(CUSTOM0.x)] * p).xyz, CUSTOM0.z) + vec3(0.0, 0.0, CUSTOM0.w);
}

void fragment() { ALBEDO = col; }
