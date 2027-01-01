// The shadow of Tocaia on everything that is there: a soft edge and a wide penumbra, as in the approved film (cenas/sombra.py).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D shape : source_color, filter_linear, repeat_disable;
uniform vec2 texel = vec2(0.003);
uniform float strength = 1.0;

float at(vec2 u) { return texture(shape, u).r; }

void fragment() {
	float c = at(UV) * 2.0;
	float w = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = 0.7854 * float(i);
		vec2 d = vec2(cos(a), sin(a));
		c += at(UV + d * texel * 1.1) * 0.75;
		w += at(UV + d * texel * 3.0) + at(UV + d.yx * texel * 5.5) * 0.6;
	}
	float s = clamp(c / 8.0 * 0.60 + w / 12.8 * 0.16, 0.0, 0.74) * strength;
	if (s < 0.004) { discard; }
	ALPHA = 1.0 - pow(1.0 - s * 0.795, 2.2);        // what the film did with a product; a product is not the same in every renderer
	ALBEDO = vec3(0.001, 0.001, 0.016);
}
