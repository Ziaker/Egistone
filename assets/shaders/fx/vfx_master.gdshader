// Master VFX shader (stylised real-time VFX, docs/art-references.md §11): a grayscale mask (R) scrolled over the
// mesh, multiplied by a second scrolled mask, coloured through a 4-stop gradient map (dark → hot), eaten away by an
// erosion texture as the effect dissipates. Additive by default (light); the same code runs for every element.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D mask : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask2 : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D erosion_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 pan = vec2(0.0);
uniform vec2 uv2_scale = vec2(1.0);
uniform vec2 pan2 = vec2(0.0);
uniform float mask2_amount = 0.0;
uniform vec3 g0 : source_color = vec3(0.35, 0.08, 0.02);   // gradient map, dark → hot
uniform vec3 g1 : source_color = vec3(0.95, 0.42, 0.08);
uniform vec3 g2 : source_color = vec3(1.0, 0.78, 0.32);
uniform vec3 g3 : source_color = vec3(1.0, 0.97, 0.86);
uniform float bands = 0.0;          // > 0 posterizes the gradient into that many steps (stylised)
uniform float fresnel_power = 0.0;  // > 0 fades the edges of round meshes (beams)
uniform float edge_fade_v = 0.0;    // fades both ends along V
uniform float fade_top = 0.0;       // fades only the start (V = 0): a beam born soft out of its source
uniform float erosion_soft = 0.12;
uniform float mask_boost = 1.0;    // multiplies the combined mask (ribbons need > 1: a ribbon is only half as bright as a tube)
uniform float across_pow = 0.0;     // > 0 tapers a ribbon toward its edges (UV.x is across the ribbon)
uniform float wave_amp = 0.0;       // whip: the ribbon snakes along its length (vertex colour carries the across direction)
uniform float wave_freq = 9.0;
uniform float wave_speed = 14.0;
uniform bool billboard = false;
instance uniform float intensity : instance_index(0) = 1.0;
instance uniform float alpha : instance_index(1) = 1.0;
instance uniform float erode : instance_index(2) = 0.0;     // 0 whole → 1 gone
instance uniform float time_off : instance_index(3) = 0.0;
instance uniform float clip_a : instance_index(4) = -1.0;   // visible window along V: [clip_a, clip_b]
instance uniform float clip_b : instance_index(5) = 2.0;    // (a beam's tail and head)
instance uniform float wave : instance_index(6) = 1.0;      // scales wave_amp over time

void vertex() {
	if (wave_amp != 0.0) {
		vec2 d = COLOR.rg * 2.0 - 1.0;
		float ph = UV.y * wave_freq - TIME * wave_speed;
		VERTEX.xy += d * wave_amp * wave * sin(ph) * (0.25 + UV.y);
	}
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	}
}

vec3 gradient(float v) {
	if (bands > 0.0) {
		v = floor(v * bands + 0.5) / bands;
	}
	vec3 c = mix(g0, g1, smoothstep(0.0, 0.33, v));
	c = mix(c, g2, smoothstep(0.33, 0.66, v));
	return mix(c, g3, smoothstep(0.66, 1.0, v));
}

void fragment() {
	float t = TIME + time_off;
	float m = texture(mask, UV * uv_scale + pan * t).r;
	if (mask2_amount > 0.0) {
		m *= mix(1.0, texture(mask2, UV * uv2_scale + pan2 * t).r * 1.6, mask2_amount);
	}
	m = clamp(m * mask_boost, 0.0, 1.0);
	if (fresnel_power > 0.0) {
		m *= pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), fresnel_power);
	}
	if (edge_fade_v > 0.0) {
		m *= smoothstep(0.0, edge_fade_v, UV.y) * smoothstep(1.0, 1.0 - edge_fade_v, UV.y);
	}
	if (across_pow > 0.0) {
		m *= pow(clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0), across_pow);
	}
	if (fade_top > 0.0) {
		m *= smoothstep(0.0, fade_top, UV.y);
	}
	m *= smoothstep(clip_a, clip_a + 0.025, UV.y) * smoothstep(clip_b, clip_b - 0.012, UV.y);
	float e = texture(erosion_tex, UV * vec2(1.0, 2.0) + vec2(0.0, t * 0.1)).r;
	float keep = smoothstep(erode, erode + erosion_soft, e * 0.85 + m * 0.15 + 0.001);
	float v = clamp(m, 0.0, 1.0);
	ALBEDO = gradient(v) * v * intensity * alpha * keep;
}
