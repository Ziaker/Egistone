// White vertical speed line of the falling metal block (creator, 2026-12-21: "riscos em pé"): one thin quad per streak,
// sharp at the lower end (near the block) and fading along the tail. COLOR.a = opacity.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float along = 1.0 - UV.y;                       // 0 lower end, 1 upper end
	float taper = mix(1.0, 0.25, along);
	float body = 1.0 - smoothstep(taper * 0.55, taper, across);
	float tail = smoothstep(0.0, 0.05, along) * (1.0 - smoothstep(0.35, 1.0, along));
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * body * tail;
}
