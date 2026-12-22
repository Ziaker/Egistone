shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Anubis's lantern drawn over the menu: the painted lantern and its fire, plus the blue light it throws on whatever is
// behind it. Same painting, same place, same fire as the background's.
uniform sampler2D art : filter_linear, repeat_disable;
uniform sampler2D cut : filter_linear, repeat_disable;
#include "title_flame.gdshaderinc"
uniform vec2 art_size = vec2(1125.0, 2000.0);
uniform vec4 box = vec4(70.0, 1080.0, 680.0, 640.0);        // this node's rectangle, art px (x, y, w, h)
uniform vec4 cut_box = vec4(230.0, 1180.0, 280.0, 340.0);
uniform vec2 heart = vec2(374.0, 1408.0);                   // where the fire burns
uniform float glow = 1.0;

void fragment() {
	vec2 p = box.xy + UV * box.zw;
	vec2 c = (p - cut_box.xy) / cut_box.zw;
	float a = c.x > 0.0 && c.y > 0.0 && c.x < 1.0 && c.y < 1.0 ? texture(cut, c).r : 0.0;
	vec4 f = flame_at(p);
	vec3 lamp = texture(art, p / art_size).rgb;
	if (f.a > 0.0) {
		lamp = mix(lamp, texture(flame_clean, (p - flame_box.xy) / (flame_box.zw - flame_box.xy)).rgb + f.rgb, f.a);
	}
	float r = length((p - heart) * vec2(1.0, 0.92));
	float wob = texture(noise_tex, p / 300.0 + vec2(0.0, t * 0.10)).r;
	float g = exp(-r / 105.0) * smoothstep(300.0, 170.0, r) * (0.62 + 0.76 * wob) * flame_flick() * glow;
	vec3 light = vec3(0.20, 0.34, 1.0) * g * 0.95 + f.rgb * f.a * 1.5;
	COLOR = vec4(lamp * a + light * (1.0 - a), a + g * 0.42 * (1.0 - a));
}
