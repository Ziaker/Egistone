// The ink line of a block under a curse of Sobek: it follows the worn shape and goes with what has melted.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;
#include "res://scripts/fx/sobek_stone.gdshaderinc"

void vertex() {
	opos = VERTEX;
	rim = 0.0;
	if (mode == 1) {
		vec3 a = worn(VERTEX, k_wear, k_seed);
		vec3 out_ = normalize(vec3(a.xy, a.z * 0.5) + 1e-5);
		VERTEX = a + mix(NORMAL, out_, k_wear) * 0.014;
	} else {
		VERTEX += NORMAL * 0.014;
	}
}

void fragment() {
	if (mode == 0 && melt_at(opos.xy, TIME) > 0.0) { discard; }
	ALBEDO = vec3(0.0231, 0.0137, 0.0103);
}
