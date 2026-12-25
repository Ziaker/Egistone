// Fragment side of the War Barrel, for the whole drum and for the torn one (set_barrel.gdshaderinc).
#include "res://scripts/fx/set_cracks.gdshaderinc"
const vec3 INK = vec3(0.023, 0.007, 0.006);
const vec3 WOOD_IN = vec3(0.069, 0.020, 0.014);      // #4a2720
const vec3 EMBER = vec3(1.0, 0.155, 0.022);

vec3 toned(vec3 c, float sat, float val) {
	return max(vec3(0.0), mix(vec3(dot(c, vec3(0.30, 0.59, 0.11))), c, sat)) * val;
}

// The barrel of the curse: the hide is burnt and the zigzag is a fuse. It burns from both sides to the middle of the front and meets there
// at the beat. uv.x goes round the drum (0.5 = front), uv.y from the skin (0) to the foot (1).
vec3 boss_body(vec3 c, vec2 uv, out vec3 light) {
	float h = 1.0 - uv.y;
	float aa = 0.006;
	float band = smoothstep(0.772 - aa, 0.772 + aa, h) * (1.0 - smoothstep(0.945 - aa, 0.945 + aa, h));
	float wood = 1.0 - smoothstep(0.079, 0.085, h) + smoothstep(0.945 - aa, 0.945 + aa, h);
	float zig = (1.0 - smoothstep(0.20, 0.42, c.g)) * smoothstep(0.10, 0.25, c.r) * band;
	float away = abs(uv.x - 0.5) * 2.0;                                     // 0 front, 1 back
	float reach = mix(0.60, -0.03, bt_lit);
	float lit = smoothstep(reach - 0.012, reach + 0.012, away) * step(0.001, bt_lit);
	float spark = exp(-pow((away - reach) * 30.0, 2.0)) * step(0.001, bt_lit) * step(bt_lit, 0.995);
	vec3 hide = mix(vec3(0.016, 0.006, 0.010), vec3(0.060, 0.022, 0.026), smoothstep(0.3, 0.9, c.g));
	vec3 dead = vec3(0.155, 0.020, 0.012);
	vec3 burnt = mix(hide, mix(dead, EMBER, lit), zig);
	light = EMBER * zig * lit * (0.75 + 0.5 * bt_lit) + vec3(1.0, 0.62, 0.20) * spark * (zig * 2.2 + band * 0.35);
	c = mix(c, burnt, band);
	return mix(c, c * vec3(0.30, 0.22, 0.26), wood);
}

// The skin of the curse: burnt, with one ember for each beat left; the next one to go swells before it.
vec3 boss_skin(vec3 c, vec2 uv, out vec3 light) {
	vec2 q = vec2(uv.x - 0.5, 0.5 - uv.y) / 0.47;
	float r = length(q);
	float ring = 1.0 - smoothstep(0.030, 0.055, abs(r - 0.86));
	float rim = smoothstep(0.955, 0.975, r);
	vec3 hide = mix(vec3(0.105, 0.030, 0.030), vec3(0.030, 0.010, 0.014), smoothstep(0.1, 0.9, r)) * (0.6 + 0.6 * c.b);
	light = EMBER * ring * bt_lit * 0.9;
	c = mix(hide, mix(vec3(0.155, 0.020, 0.012), EMBER, bt_lit), ring);
	for (int i = 0; i < 3; i++) {
		float on = clamp(bt_left - float(i), 0.0, 1.0);
		float next = step(float(i) + 0.5, bt_left) * step(bt_left, float(i) + 1.5);
		vec2 d = (q - vec2(float(i) * 0.50 - 0.50, 0.0)) * vec2(1.0, 0.50);      // the skin is seen from low: tall here is round there
		float size = 0.175 + 0.045 * next * bt_lit;
		float w = max(fwidth(d.x), 0.01);
		float dot_ = 1.0 - smoothstep(size - w, size + w, length(d));
		float edge = 1.0 - smoothstep(size + 0.05 - w, size + 0.05 + w, length(d));
		c = mix(c, vec3(0.010, 0.003, 0.005), edge);
		c = mix(c, mix(vec3(0.060, 0.022, 0.022), vec3(1.0, 0.30, 0.05), on), dot_);
		light = mix(light, EMBER * on * (0.85 + 0.9 * next * bt_lit), edge) + vec3(1.0, 0.55, 0.18) * dot_ * on * 0.18;
	}
	return mix(c, vec3(0.020, 0.008, 0.010), rim);
}
