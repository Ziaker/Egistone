// A block of the game under a curse of Sobek: the same carving, the same paint.
//   mode 0  melts: the front of the water (k_front, in the height of the block) eats it from below or from above
//   mode 1  rolls with the current: its corners wear round (k_wear) and the limestone shows at the rim, wet (k_wet)
instance uniform float k_front : instance_index(0) = -9.0;
instance uniform float k_way : instance_index(1) = 1.0;       // 1 the water climbs, -1 it comes down
instance uniform float k_wet : instance_index(2) = 0.0;
instance uniform float k_wear : instance_index(3) = 0.0;
instance uniform float k_seed : instance_index(4) = 0.0;
instance uniform float k_dim : instance_index(5) = 0.0;
uniform int mode = 0;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec3 opos;
varying float rim;
float vn(vec2 p) { return texture(noise_tex, p * 0.125).r; }

// the square of the block pressed into a worn oval, as in the approved film
vec3 worn(vec3 v, float k, float sd) {
	vec2 q = clamp(v.xy / 0.485, vec2(-1.0), vec2(1.0));
	vec2 u = vec2(q.x * sqrt(1.0 - q.y * q.y * 0.5), q.y * sqrt(1.0 - q.x * q.x * 0.5));
	float r = min(length(u), 1.0);
	float th = atan(u.y, u.x);
	float w = clamp(v.z / 0.23, -1.0, 1.0);
	float R = r * (0.86 + 0.14 * sqrt(max(0.0, 1.0 - w * w)));
	float lump = 1.0 + 0.020 * sin(2.0 * th + sd) + 0.022 * sin(3.0 * th + sd * 2.3) + 0.010 * sin(5.0 * th + sd * 4.1);
	vec3 o = vec3(cos(th) * R * 0.445 * lump, sin(th) * R * (0.395 + 0.015 * sin(sd * 3.0)) * lump, sign(w) * pow(max(0.0, 1.0 - pow(R, 2.7)), 0.476) * 0.27);
	return mix(v, o, k);
}

float melt_at(vec2 p, float t) {
	return (k_front - p.y) * k_way + (vn(vec2(p.x * 3.0, k_seed + t * 2.0)) - 0.5) * 0.30 + sin(p.x * 9.0 + t * 14.0) * 0.022;
}
