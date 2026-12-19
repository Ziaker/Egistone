// Transparent twin of stone_piece for breaking fragments only (live stones stay opaque).
shader_type spatial;
render_mode cull_back, depth_draw_always;

#define GHOST
#include "stone_common.gdshaderinc"
