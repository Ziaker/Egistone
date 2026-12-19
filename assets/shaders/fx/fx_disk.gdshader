// Ra's sun as a billboard (Item 14): mode 0 royal disk with turning rays, 1 the Eye of Ra lens (iris + pupil that
// focuses), 2 burning eclipse (dark core, gold corona). `charge` 0 → 1 contracts and brightens it (anticipation).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float mode = 0.0;
uniform float charge = 0.0;
uniform float alpha = 1.0;
uniform float spin = 0.0;
uniform vec3 gold : source_color = vec3(1.0, 0.74, 0.32);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float R = mix(0.34, 0.26, charge);
	vec3 c = vec3(0.0);
	float m = 0.0;
	float glow = exp(-max(r - R, 0.0) * mix(7.0, 5.0, charge)) * (1.0 - smoothstep(0.85, 1.0, r));
	if (mode < 0.5) {
		float rays = pow(0.5 + 0.5 * cos(a * 12.0 + spin), 6.0) * smoothstep(1.0, R, r) * step(R, r);
		float disk = smoothstep(R + 0.015, R, r);
		c = mix(gold * (glow * 2.0 + rays * 2.5), vec3(1.0, 0.95, 0.8) * (3.0 + charge * 3.0), disk);
		m = max(disk, max(glow * 0.75, rays * 0.9));
	} else if (mode < 1.5) {
		// the Eye: white-gold sclera disk, gold iris ring, dark pupil that narrows on focus
		float disk = smoothstep(R + 0.015, R, r);
		float iris = smoothstep(0.02, 0.0, abs(r - R * 0.62)) + smoothstep(R * 0.62, R * 0.4, r) * 0.6;
		float pupil = smoothstep(R * mix(0.3, 0.1, charge) + 0.01, R * mix(0.3, 0.1, charge), r);
		vec3 inner = mix(vec3(1.0, 0.93, 0.75) * 3.0, gold * 2.2, iris);
		inner = mix(inner, vec3(0.05, 0.02, 0.02), pupil);
		float lid = smoothstep(0.03, 0.0, abs(abs(p.y) - (1.0 - pow(abs(p.x) / 0.95, 2.0)) * 0.42)) * step(abs(p.x), 0.95);
		c = mix(gold * glow * 1.6, inner, disk) + gold * lid * 2.0;
		m = max(disk, max(glow * 0.6, lid));
	} else {
		float core = smoothstep(R + 0.01, R, r);
		float corona = exp(-max(r - R, 0.0) * 9.0) * step(R - 0.005, r);
		float flare = pow(0.5 + 0.5 * cos(a * 7.0 + spin * 0.7), 3.0) * exp(-max(r - R, 0.0) * 4.0) * step(R, r);
		c = mix(gold * (corona * (2.5 + charge * 4.0) + flare * 2.0), vec3(0.08, 0.04, 0.05), core);
		c += vec3(1.0, 0.9, 0.7) * smoothstep(0.02, 0.0, abs(r - R)) * 4.0;
		m = max(core, max(corona, flare * 0.8));
	}
	ALBEDO = c;
	ALPHA = clamp(m, 0.0, 1.0) * alpha;
}
