shader_type canvas_item;
// Feira do Nilo selection focus (scripts/ui/shop_feira_fx.gd): a halftone ink screen that veils everything
// outside the chosen card's focus rectangle. Dot size grows with distance from the card, so the tally and
// neighbours next to the card stay readable while the edges of the screen go dark. Dots near the card carry
// the card's category pigment and turn to dark ink further out. Full-rect 720x1280 ColorRect above ShopUi,
// below the FX ink layer. lp = VERTEX keeps the screen in logical 720x1280 canvas px at any window size.
uniform vec4 hole = vec4(0.0, 0.0, 100.0, 100.0);   // x, y, w, h
uniform float amount = 0.0;
uniform vec4 ink : source_color = vec4(0.169, 0.09, 0.063, 1.0);
uniform vec4 tint : source_color = vec4(0.88, 0.48, 0.18, 1.0);
uniform float cell = 10.0;
uniform float falloff = 200.0;
uniform float phase = 0.0;      // FX clock: makes the dots twinkle softly
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	if (amount <= 0.001) {
		discard;
	}
	vec2 hmin = hole.xy;
	vec2 hmax = hole.xy + hole.zw;
	float dist = length(max(max(hmin - lp, lp - hmax), vec2(0.0)));
	if (dist <= 0.001) {
		discard;
	}
	float k = clamp(dist / falloff, 0.0, 1.0);
	float kk = smoothstep(0.0, 1.0, k);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * lp / cell;
	vec2 f = fract(q) - 0.5;
	float d = length(f);
	float r = 0.54 * pow(kk, 0.92);
	float aa = fwidth(d) * 1.2;
	float m = 1.0 - smoothstep(r - aa, r + aa, d);
	vec3 col = mix(tint.rgb * 0.78, ink.rgb, smoothstep(0.0, 0.42, k));
	float twinkle = 0.80 + 0.20 * sin(phase * 1.7 + q.x * 2.3 + q.y * 1.9);
	float dot_a = m * (0.28 + 0.24 * kk) * twinkle;
	float wash = 0.11 * smoothstep(0.45, 0.95, k);
	float a = amount * max(dot_a, wash);
	if (a <= 0.002) {
		discard;
	}
	COLOR = vec4(col, a);
}
