// Shared helpers of the 1-bit woodcut filter options (docs/art-references.md §13).
// All marks are drawn in virtual pixels of the 720 x 1280 portrait screen so they scale with the resolution.
const vec2 VIRTUAL = vec2(720.0, 1280.0);

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// Integer hash (no sin-hash: it is blocky on the Mobile renderer). Constant per cell, so it only breaks lines per block.
uint hash_u(uvec2 v) {
	uint h = v.x * 374761393u + v.y * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return h ^ (h >> 16u);
}

float h01(ivec2 c) {
	return float(hash_u(uvec2(c)) & 0xffffu) / 65535.0;
}

float screen_luma(sampler2D tex, vec2 uv) {
	return luma(texture(tex, uv).rgb);
}

// Edge strength from a 3-tap cross, in `r` screen pixels.
float edge_at(sampler2D tex, vec2 uv, vec2 px, float r) {
	float n = screen_luma(tex, uv + vec2(0.0, -px.y) * r);
	float s = screen_luma(tex, uv + vec2(0.0, px.y) * r);
	float e = screen_luma(tex, uv + vec2(px.x, 0.0) * r);
	float w = screen_luma(tex, uv + vec2(-px.x, 0.0) * r);
	return clamp(abs(n - s) + abs(e - w), 0.0, 1.0);
}

// Distance along the stroke normal for a hatch of angle `a` and period `per` (virtual px); returns the fract.
float hatch_phase(vec2 p, float a, float per, float offset) {
	return fract((dot(p, vec2(cos(a), -sin(a))) + offset) / per);
}
