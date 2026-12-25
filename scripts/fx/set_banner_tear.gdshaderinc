// The tear of the band of Set (set_banner.gdshader, set_banner_words.gdshader). It runs down the middle with uneven teeth, as hide does, and opens
// from the top. half 0: the whole band; -1 / 1: what stays on the left / right of the tear.
uniform sampler2D tear_noise : filter_linear_mipmap, repeat_enable;
uniform float half_ = 0.0;
uniform float mid = 430.0;

// px from the tear, positive on the right
float tear(vec2 q) {
	float teeth = (texture(tear_noise, vec2(q.y / 520.0, 0.37)).r - 0.5) * 95.0 + (texture(tear_noise, vec2(q.y / 170.0, 0.71)).r - 0.5) * 26.0;
	return q.x - mid - teeth - (q.y - 86.0) * 0.30;
}

float kept(vec2 q) {
	return half_ == 0.0 ? 1.0 : smoothstep(-0.8, 0.8, tear(q) * half_);
}
