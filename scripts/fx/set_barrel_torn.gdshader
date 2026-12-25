// A block that is a drum of Set, torn or flying apart (set_barrel.gdshaderinc).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#define TORN
#include "res://scripts/fx/set_barrel.gdshaderinc"
#include "res://scripts/fx/set_barrel_paint.gdshaderinc"

void vertex() {
	part = vec4(UV2, CUSTOM1.w, CUSTOM0.w);
	barrel(VERTEX, NORMAL, UV2, CUSTOM0, CUSTOM1);
	at = VERTEX;
	at_n = NORMAL;
}

void fragment() {
	float n = texture(noise_tex, UV * 2.6 + part.w * 3.0).r;
	vec3 light = vec3(0.0);
	vec3 c;
	float cracked = 0.0;
	if (part.x < 0.5) {
		c = texture(body_tex, UV).rgb;
		c = boss > 0.5 ? boss_body(c * 1.35, UV, light) : c * 1.12;
		cracked = step(0.001, crack - floor(crack * 0.1 + 0.0001) * 10.0) * step(bt_fly, 0.001);
	} else if (part.x < 1.5) {
		c = WOOD_IN * (0.65 + 0.7 * n) * mix(vec3(1.0), vec3(0.75, 0.60, 0.66), boss);
	} else if (part.x < 2.5) {
		vec3 cream = mix(vec3(0.760, 0.462, 0.212), vec3(0.982, 0.768, 0.515), n);        // the inside of the hide
		c = FRONT_FACING ? toned(texture(skin_tex, UV).rgb, 0.86, 0.80) : cream;
		if (boss > 0.5) { c = c * vec3(0.30, 0.17, 0.16) + vec3(0.012, 0.004, 0.005); }
		c = mix(c, INK, clamp(part.y, 0.0, 1.0));
	} else {
		c = vec3(0.069, 0.021, 0.014) * (0.65 + 0.7 * n) * mix(1.0, 0.45, boss);
	}
	Cracks k = set_cracks(at.xy, crack);
	c = mix(c, crack_paint(c, k, n), cracked);
	c = mix(c, c + own_color * 0.12, heat);
	c *= 1.0 - dim * 0.55;
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	NORMAL = normalize(NORMAL + vec3(k.lean * cracked * 0.8, 0.0));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float sky = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5) * smoothstep(0.2, 0.8, wn.y);
	EMISSION = light * (1.0 - dim * 0.6) + sky_rim * sky * 0.22 + vec3(1.0, 0.78, 0.36) * 1.4 * rim * hover * step(part.x, 1.5) + vec3(1.0, 0.92, 0.75) * flash * 0.45
		+ c * (glow * 0.35 + heat * 0.35) + vec3(1.0, 0.18, 0.08) * rim * alarm * (0.6 + 0.4 * sin(TIME * 9.0));
}
