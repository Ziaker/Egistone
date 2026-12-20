// Painted aged-linen bandage wrap for Anubis spell 2 (Amarras de Linho). 3D cloth strips are modelled and
// exported in Blender (tools/art/linen_wrap_blender.py -> assets/art/well/linen_wrap_N.glb), the tiling
// cloth strip texture comes from tools/art/linen_wrap_strip.py. Same contract as mummy_cloth.gdshader
// (crimson bands): opaque, matte, unshaded, UV.x across the strip (0 = sun-caught rolled edge, 1 = shaded),
// UV.y along it; vertex COLOR.r = ink-edge mask (0 border -> ink contour, 1 cloth), COLOR.g = painted tone.
// pulse (0..1) warms the cloth during the last second of the wrap countdown.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform sampler2D cloth_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 ink_col = vec3(0.20, 0.125, 0.085);
uniform vec3 shade_col = vec3(0.62, 0.55, 0.47);
uniform float pulse = 0.0;

void fragment() {
	float edge = COLOR.r;
	float tone = COLOR.g;
	vec3 cloth = texture(cloth_tex, UV).rgb;
	// painted shading: low tone sinks toward the warm shade, full tone keeps the sunlit linen
	vec3 shaded = cloth * shade_col;
	cloth = mix(shaded, cloth, clamp(tone, 0.0, 1.0));
	cloth += cloth * max(0.0, tone - 1.0) * 0.7;
	// last-second pulse: a soft golden warmth breathing through the weave
	cloth += vec3(0.24, 0.15, 0.04) * pulse * (0.6 + 0.25 * sin(TIME * 14.0 + UV.y * 9.0));
	float m = smoothstep(0.58, 0.94, edge);
	ALBEDO = mix(ink_col, cloth, m);
}
