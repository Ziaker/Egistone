// Inked blue fire of Anubis: three flat tones inside a night-blue outline, so that it reads on the orange of the sunset.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float t = 0.0;
uniform float glare = 1.0;       // the player's flash setting: at 0 the heart of the fire is no longer white

#ifdef SUN_FIRE
// The gold fire of Ra: the same inks over an ember outline.
const vec3 NIGHT = vec3(0.150, 0.020, 0.012);
const vec3 DEEP = vec3(0.760, 0.150, 0.015);
const vec3 BLUE = vec3(1.000, 0.560, 0.070);
const vec3 HOT = vec3(1.000, 0.955, 0.660);
#else
const vec3 NIGHT = vec3(0.010, 0.020, 0.115);
const vec3 DEEP = vec3(0.020, 0.130, 0.720);
const vec3 BLUE = vec3(0.070, 0.440, 1.000);
const vec3 HOT = vec3(0.800, 0.960, 1.000);
#endif

// f: 0 at the edge of the fire, 1 in its heart
vec4 fire_tones(float f, float aa) {
	vec3 c = mix(NIGHT, DEEP, smoothstep(0.16 - aa, 0.16 + aa, f));
	c = mix(c, BLUE, smoothstep(0.38 - aa, 0.38 + aa, f));
	c = mix(c, mix(BLUE, HOT, 0.35 + 0.65 * glare), smoothstep(0.70 - aa, 0.70 + aa, f));
	return vec4(c, smoothstep(-aa, aa, f));
}
