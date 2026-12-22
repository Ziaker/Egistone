shader_type canvas_item;
// Anubis Ankh of Return: dark halftone veil over the environment while the player chooses one of the destroyed
// blocks (drawn on a layer below the HUD so cards and the picker stay readable).
uniform vec4 ink : source_color = vec4(0.032, 0.028, 0.062, 0.92);
uniform float strength = 0.0;
uniform float cell = 10.5;
uniform float dot_radius = 0.455;
// Creator (2026-12-20): NO halftone over the block field at all while choosing - the blocks stay crisp and
// undimmed; only the environment around the board gets the dark halftone veil.
// Rect in 720x1280 design pixels: x, y, width, height. The board cells sit at x 120.7..599.3, y 211.4..1168.6
// at Z_PIECE (slightly smaller than the 120,210,480,960 board plane): the rect below leaves mask=1 over them.
uniform vec2 screen = vec2(720.0, 1280.0);   // the whole screen, taller than 1280 on 20:9 phones
uniform vec4 block_rect = vec4(116.0, 207.0, 488.0, 966.0);
uniform float block_opacity = 0.0;

float block_mask(vec2 px) {
	vec2 lo = smoothstep(block_rect.xy - 4.0, block_rect.xy + 4.0, px);
	vec2 hi = 1.0 - smoothstep(block_rect.xy + block_rect.zw - 4.0, block_rect.xy + block_rect.zw + 4.0, px);
	return lo.x * lo.y * hi.x * hi.y;
}

void fragment() {
	vec2 px = UV * screen;
	vec2 q = mat2(vec2(0.70710678, 0.70710678), vec2(-0.70710678, 0.70710678)) * px / cell;
	vec2 f = fract(q) - 0.5;
	float d = length(f);
	float aa = fwidth(d) * 1.15;
	float dot_a = 1.0 - smoothstep(dot_radius - aa, dot_radius + aa, d);
	float alpha = (dot_a * 0.88 + 0.12) * clamp(strength, 0.0, 1.0);
	alpha *= mix(1.0, block_opacity, block_mask(px));
	COLOR = vec4(ink.rgb, ink.a * alpha);
}
