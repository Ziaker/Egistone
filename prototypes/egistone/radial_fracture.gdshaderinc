// Shared Option C ("Mosaico Radial") vertex displacement used by stone_common.gdshaderinc and ink_outline.gdshader.
// Zero new instance uniforms: reuses wrap_anim = -4.0, wrap_white = frac (0..1), sand_wear = kick (0..1 normal, >1 chisel).
// Vertex color from tools/art/export_radial_stones.py:
//   col.r/g = radial direction XY encoded as dir * 0.5 + 0.5 (0.5,0.5 = centre crater / eye hub)
//   col.b   = role / drop fraction: 0.05 tilt+, 0.25 tilt-, 0.45..0.78 droppable chunk threshold, >0.90 intact eye hub
//   col.a   = 0.0 outer textured stone face, 1.0 freshly cut interior fracture face
vec3 radial_fracture_vertex(vec3 v, vec4 col, float frac_in, float kick_raw, out float dead) {
	dead = 0.0;
	float frac = clamp(frac_in, 0.0, 1.0);
	float is_chisel = step(1.001, kick_raw);
	float kick = clamp(kick_raw - is_chisel, 0.0, 1.0);
	vec2 dir = col.rg * 2.0 - 1.0;
	float role = col.b;

	// Intact mummy eye hub: keeps the two yellow slit eyes sharp and centered, only a tiny punch settle on impact.
	if (role > 0.90) {
		float p = 1.0 - 0.03 * kick;
		v.xy *= p;
		v.z -= 0.04 * kick;
		return v;
	}

	// Droppable chunk (stone crater chips 0.45 / 0.72, mummy wedges 0.58 / 0.78).
	if (role > 0.35 && frac >= role - 0.005) {
		dead = 1.0;
		return vec3(0.0);
	}

	// Central stone crater chips sink back into the stone as damage builds, before dropping out to leave a real hole.
	float dlen = length(dir);
	if (role > 0.35 && dlen < 0.25) {
		float sc = 0.94 - 0.12 * frac;
		v.xy *= sc;
		v.z -= 0.055 + 0.12 * frac + 0.03 * kick;
		return v;
	}

	// Outer radial wedges: splay outward inside 1 tile width, step in depth, and tilt in a crisp starburst.
	float sgn = (role < 0.15 || (role > 0.50 && role < 0.65)) ? 1.0 : -1.0;
	float gap = 0.017 + 0.048 * pow(max(frac, 0.001), 0.92) + (0.016 + 0.012 * is_chisel) * kick;
	float psc = 0.95 - 0.125 * frac;
	float ang = sgn * 0.26 * (0.16 + 0.54 * frac + 0.12 * kick);
	float ca = cos(ang);
	float sa = sin(ang);
	vec2 q = v.xy * psc;
	v.xy = vec2(q.x * ca - q.y * sa, q.x * sa + q.y * ca) + dir * gap;
	v.z += sgn * 0.022 * frac - 0.025 * kick;
	return v;
}
