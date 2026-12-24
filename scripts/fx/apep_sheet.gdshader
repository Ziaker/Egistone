shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A 2D picture standing in the scene, between the map and the stones (apep_alarm.gd). The picture comes with its colours already multiplied by alpha.
uniform sampler2D pic : filter_linear;
uniform float opacity = 1.0;

void fragment() {
	vec4 c = texture(pic, UV);
	vec3 s = c.rgb / max(c.a, 0.0001);
	ALBEDO = mix(pow((s + 0.055) / 1.055, vec3(2.4)), s / 12.92, vec3(lessThan(s, vec3(0.04045))));
	ALPHA = c.a * opacity;
}
