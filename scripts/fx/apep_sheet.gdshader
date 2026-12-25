shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A 2D picture standing in the scene, between the map and the stones (apep_alarm.gd). The picture comes with its colours already multiplied by alpha.
// The scene mixes in linear light, where 80 % of a dark paint over a bright sky looks like much less than 80 % of it on a painted map. So the mix of
// the 2D is worked out here, for a map as bright as `behind`, and handed over as light to add and share of the map to keep.
uniform sampler2D pic : filter_linear;
uniform float opacity = 1.0;
uniform float behind = 0.66;

void fragment() {
	vec4 c = texture(pic, UV);
	vec3 paint = c.rgb * opacity;
	float keep = 1.0 - c.a * opacity;
	vec3 mixed = pow(paint + keep * behind, vec3(1.2));      // gamma 2.2: the value here is mixed * itself, its slope mixed / behind^1.2
	ALBEDO = mixed * paint;
	ALPHA = 1.0 - min(keep * dot(mixed, vec3(0.299, 0.587, 0.114)) / pow(behind, 1.2), 1.0);
}
