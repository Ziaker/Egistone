// An egistone: carved limestone block, painted face, sunk-relief glyph (maps baked by tools/art/stones_blender.py).
// Soft-lit style chosen by the creator (2026-12-07, filter 1): standard PBR light from the golden-hour sun and the
// violet sky, a cool sky rim on the arrises that face up, bloom on the glyph light. The glyph mask (fx.r) carries
// the gameplay light: a matched stone's carving fills with light before it breaks.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "stone_common.gdshaderinc"
