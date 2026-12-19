// River / pool water for the 3D maps (creator 2026-12-18: "o mar do Nilo"). Two scrolling noise normal maps (textures,
// not hashed noise: the Mobile renderer turns sin-hash noise blocky), a shallow-to-deep tint with distance, the sky
// colour on the fresnel, a tight sun glint, and a fade with distance so the Nile map's water melts into the painted
// river of the backdrop.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform sampler2D wave_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 shallow : source_color = vec4(0.27, 0.56, 0.57, 1.0);
uniform vec4 deep : source_color = vec4(0.15, 0.39, 0.45, 1.0);
uniform vec4 sky : source_color = vec4(0.98, 0.72, 0.52, 1.0);
uniform float fade_start = 1000.0;      // distance behind the board (world -z) where the water starts to fade
uniform float fade_end = 1001.0;
uniform float depth_span = 40.0;
uniform float wave_scale = 0.14;
uniform float wave_speed = 0.025;
uniform float dusk = 0.0;
uniform float fres_mix = 0.18;     // the camera looks almost level: full fresnel would paint the whole water sky-coloured

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * wave_scale;
	vec3 na = texture(wave_a, uv + vec2(TIME * wave_speed, TIME * wave_speed * 0.6)).rgb;
	vec3 nb = texture(wave_b, uv * 1.7 - vec2(TIME * wave_speed * 0.8, -TIME * wave_speed * 0.3)).rgb;
	NORMAL_MAP = normalize(mix(na, nb, 0.5));
	NORMAL_MAP_DEPTH = 0.55;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 base = mix(shallow.rgb, deep.rgb, clamp(-wpos.z / depth_span, 0.0, 1.0));
	base = mix(base, sky.rgb, fres * fres_mix);
	base *= mix(vec3(1.0), vec3(0.52, 0.46, 0.7), dusk);
	// water carries its own colour: the purple ambient of the sunset scene otherwise greys it out
	ALBEDO = base * 0.45;
	EMISSION = base * 0.6;
	ROUGHNESS = 0.14;
	SPECULAR = 0.65;
	ALPHA = 1.0 - smoothstep(fade_start, fade_end, -wpos.z);
}
