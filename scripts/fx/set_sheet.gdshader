// The painted face of a block as a thin hide of its own: it swells, tears and curls (set_mode 5) or frays into strings (set_mode 6).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#define SETFX
#define SETSHEET
#include "res://prototypes/egistone/stone_common.gdshaderinc"
