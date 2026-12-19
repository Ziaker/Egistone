// Shock / impact ring on a quad (additive). radius 0..1 of the quad half-size.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.8, 0.45);
uniform float intensity = 3.0;
uniform float alpha = 1.0;
uniform float radius = 0.5;
uniform float width = 0.08;

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float ring = smoothstep(width, 0.0, abs(d - radius));
	float fill = smoothstep(radius, 0.0, d) * 0.15;
	ALBEDO = color * (ring + fill) * intensity * alpha * (1.0 - smoothstep(0.95, 1.0, d));
}
