shader_type spatial;
// Fragment of a shattered relic: toon-lit flat triangle with an ink edge, coloured per instance.
render_mode unshaded, cull_disabled;

global uniform vec3 sun_dir;
global uniform vec4 sun_color : source_color;
global uniform vec4 shade_color : source_color;
global uniform vec4 ink_color : source_color;

void fragment() {
	vec3 L = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz);
	float lit = step(0.3, abs(dot(NORMAL, L)));
	vec3 c = COLOR.rgb * mix(shade_color.rgb, sun_color.rgb, lit);
	float e = min(min(UV.x, UV.y), 1.0 - UV.x - UV.y);
	float w = fwidth(e) * 1.6;
	c = mix(c, ink_color.rgb, 1.0 - smoothstep(w * 0.5, w, e));
	ALBEDO = c;
}
