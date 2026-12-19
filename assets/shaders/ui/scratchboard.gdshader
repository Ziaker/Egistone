shader_type canvas_item;
// Option B "Rashura": scratchboard board for the entrance and the screen transition (full-screen 720x1280).
// The board is dark ink covered in diagonal pencil hatching (rashura) + a looser cross-hatch.
//  cover   0..1  board sweeps in from the left behind a comb of hatch teeth
//  scratch 0..1  the board is scratched away from the left behind a comb of cream scratch lines
//  dir     +/-1  mirrors the sweep horizontally
uniform float cover = 1.0;
uniform float scratch = 0.0;
uniform float dir = 1.0;
uniform vec4 ink : source_color = vec4(0.086, 0.063, 0.055, 1.0);
uniform vec4 stroke : source_color = vec4(0.40, 0.255, 0.175, 1.0);
uniform vec4 gleam : source_color = vec4(1.0, 0.93, 0.80, 1.0);
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 sp = lp;
	if (dir < 0.0) {
		sp.x = 720.0 - sp.x;
	}
	float s = sp.x + sp.y * 0.32;
	float span = 720.0 + 1280.0 * 0.32;
	// board coverage: hatch-comb front sweeping in
	float t1 = sp.y - sp.x * 0.85;
	float tooth = 54.0;
	float comb = (fract(t1 / 18.0) - 0.5) * tooth;
	float front_c = -tooth * 0.6 + cover * (span + tooth * 1.3 + 110.0);
	float cov = 1.0 - smoothstep(front_c + comb - 2.0, front_c + comb + 2.0, s);
	if (cover >= 0.999) {
		cov = 1.0;
	}
	if (cover <= 0.001) {
		cov = 0.0;
	}
	// scratch front: the board remains to the right of th; left of it is already scratched away
	float t2 = sp.y + sp.x * 0.30;
	float comb2 = (fract(t2 / 23.0) - 0.5) * 68.0;
	float front_s = -68.0 + scratch * (span + 156.0);
	float th = front_s + comb2;
	float rem = smoothstep(th - 2.0, th + 2.0, s);
	if (scratch <= 0.001) {
		rem = 1.0;
	}
	if (scratch >= 0.999) {
		rem = 0.0;
	}
	float a = cov * rem;
	if (a <= 0.001) {
		discard;
	}
	// board: dark ink with dense diagonal hatching + a looser cross-hatch
	float l1 = (sp.x + sp.y * 0.9) / 11.0;
	float f1 = abs(fract(l1) - 0.5);
	float aa1 = fwidth(l1) * 1.25;
	float h1 = 1.0 - smoothstep(0.17 - aa1, 0.17 + aa1, f1);
	float l2 = (sp.x - sp.y * 0.9) / 15.0;
	float f2 = abs(fract(l2) - 0.5);
	float aa2 = fwidth(l2) * 1.25;
	float h2 = 1.0 - smoothstep(0.11 - aa2, 0.11 + aa2, f2);
	vec3 rgb = mix(ink.rgb, stroke.rgb, clamp(h1 * 0.82 + h2 * 0.45, 0.0, 1.0));
	// cream scratch glints on the teeth just ahead of the scratch front
	float d = s - th;
	float band = smoothstep(0.0, 8.0, d) * (1.0 - smoothstep(8.0, 46.0, d));
	float gfac = step(0.002, scratch) * (1.0 - smoothstep(0.80, 0.996, scratch));
	rgb = mix(rgb, gleam.rgb, band * 0.78 * gfac);
	COLOR = vec4(rgb, a);
}
