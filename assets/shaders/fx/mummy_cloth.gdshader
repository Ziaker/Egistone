// Painted crimson linen band for the red mummy's bandage throw (VFX). Opaque, matte, unshaded:
// a hand-painted cloth strip texture with a dark ink contour driven by vertex data:
//   COLOR.r = cloth mask (0 at the silhouette edge -> ink contour, 1 inside -> cloth)
//   COLOR.g = painted tone (0..1 shade, above 1 sunlit warm)
//   COLOR.b = 1 for the blue linen of a mummy on fire (boss curse)
//   UV.x across the cloth, UV.y along it (repeats along world length).
// No additive glow and no orange: the palette matches the baked mummy tile (stone_mummy_albedo.png).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform sampler2D cloth_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 ink_col : source_color = vec3(0.165, 0.071, 0.059);

void fragment() {
	float edge = COLOR.r;
	float tone = COLOR.g;
	vec3 cloth = texture(cloth_tex, UV).rgb;
	cloth = mix(cloth, vec3(cloth.b * 0.75, cloth.g + cloth.r * 0.22, cloth.r * 1.15), COLOR.b);   // blue linen (mummy on fire)
	// painted shading: low tone sinks toward a plum-brown shade, above 1 warms toward sunlit crimson
	vec3 shaded = cloth * vec3(0.64, 0.54, 0.62);
	cloth = mix(shaded, cloth, clamp(tone, 0.0, 1.0));
	cloth += cloth * max(0.0, tone - 1.0) * 0.8;
	float m = smoothstep(0.58, 0.94, edge);
	ALBEDO = mix(ink_col, cloth, m);
}
