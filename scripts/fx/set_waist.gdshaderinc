// The block squeezed at the waist as a talking drum (break 5): shared by the block and by its ink line.
// pinch 0 = the block, 1 = a thread of a waist, below 0 = a belly; part = how far the two halves went apart, 0..1.
float set_waist_width(float y, float pinch, float part) {
	y = clamp(y * 2.0, -1.0, 1.0);
	return max(0.0, 1.0 - pinch * 0.94 * pow(max(0.0, 1.0 - y * y), 1.3) - step(0.0001, part) * step(abs(y), 0.2) * 9.0);
}

vec3 set_waist(vec3 v, float pinch, float part) {
	v.xz *= set_waist_width(v.y, pinch, part);
	v.y *= 1.0 + 0.10 * pinch;
	float side = v.y < 0.0 ? -1.0 : 1.0;
	float shut = 1.0 - smoothstep(0.15, 1.0, part);
	// each half springs back to its rim as a cup, then closes on itself
	float high = max(abs(v.y), mix(0.0, 0.34, smoothstep(0.0, 0.35, part)));
	v.y = side * mix(0.44, high, shut);
	v.xz *= shut;
	return v;
}
