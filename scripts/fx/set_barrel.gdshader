// A block that is a drum of Set, whole (set_barrel.gdshaderinc).
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://scripts/fx/set_barrel.gdshaderinc"
#include "res://scripts/fx/set_barrel_paint.gdshaderinc"

void vertex() {
	part = vec4(CUSTOM1.x, CUSTOM0.w, 0.0, 0.0);
	barrel(VERTEX, NORMAL, UV, CUSTOM0, CUSTOM1);
	at = VERTEX;
	at_n = NORMAL;
}

void fragment() {
	bool is_skin = part.x > -0.5;
	vec3 c = is_skin ? texture(skin_tex, UV).rgb : texture(body_tex, UV).rgb;
	vec3 light = vec3(0.0);
	if (boss > 0.5) {
		c = is_skin ? boss_skin(c, UV, light) : boss_body(c, UV, light);
	} else {
		c *= 1.0 + 0.42 * bt_lit;
	}
	// the paint of the stone turns into the paint of the drum, from the foot to the skin
	float n = texture(noise_tex, at.xy * 0.62 + seed).r;
	float turned = clamp((bt_turn * 1.6 - 0.25 - part.y - (n - 0.5) * 0.45) / 0.05, 0.0, 1.0);
	if (turned < 1.0) {
		vec3 old = texture(stone_tex, UV2).rgb;
		float seam = turned * (1.0 - turned) * 4.0;
		c = mix(old, c, turned);
		light = light * turned + (boss > 0.5 ? EMBER : vec3(1.0, 0.80, 0.50)) * seam * 0.9;
	}
	Cracks k = set_cracks(at.xy, crack);
	float cracked = step(0.001, crack - floor(crack * 0.1 + 0.0001) * 10.0) * (is_skin ? 0.0 : 1.0);
	c = mix(c, crack_paint(c, k, n), cracked);
	c = mix(c, c + own_color * 0.12, heat);
	c *= 1.0 - dim * 0.55;
	ALBEDO = c;
	ROUGHNESS = is_skin ? 0.72 : 0.82;
	SPECULAR = 0.25;
	NORMAL = normalize(NORMAL + vec3(k.lean * cracked * 0.8, 0.0));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float sky = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5) * smoothstep(0.2, 0.8, wn.y);
	EMISSION = light * (1.0 - dim * 0.6) + sky_rim * sky * 0.30 + vec3(1.0, 0.78, 0.36) * 1.4 * rim * hover + vec3(1.0, 0.92, 0.75) * flash * 0.45
		+ c * (glow * 0.35 + heat * 0.35) + vec3(1.0, 0.18, 0.08) * rim * alarm * (0.6 + 0.4 * sin(TIME * 9.0)) + EMBER * k.fresh * cracked;
}
