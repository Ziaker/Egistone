// The ink contour of the crocodile of High Tide: the same body, a little fatter, seen from inside.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_front, shadows_disabled, fog_disabled;
#include "res://scripts/fx/sobek_tide.gdshaderinc"

uniform float fat = 0.033;

varying vec2 bp;

void vertex() {
	VERTEX += NORMAL * fat;
	VERTEX.z *= FLAT;
	bp = seen((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	if (in_well(bp.x) < 0.5) { discard; }
	ALBEDO = L(0.231, 0.153, 0.114);
	ALPHA = 1.0;
}
