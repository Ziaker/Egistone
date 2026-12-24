shader_type canvas_item;
render_mode unshaded, blend_mul;
// The light of the stopped board follows the dial: it comes in from the side of the sun, warm, and leaves the other side in its shade.
uniform vec2 size;
uniform vec2 origin;
uniform float angle = 0.0;
uniform float k = 0.0;
uniform float night = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
void fragment() {
	vec2 p = UV * size - origin;
	float low = abs(angle) / 1.5708;
	vec2 to_sun = -vec2(sin(angle), cos(angle));
	float side = dot((p - vec2(360.0, 420.0)) / vec2(360.0, 640.0), to_sun);
	float shaft = 0.5 + 0.5 * sin(dot(p, vec2(to_sun.y, -to_sun.x)) * 0.021 + 1.3 * sin(dot(p, vec2(to_sun.y, -to_sun.x)) * 0.0083 + t * 0.10));
	vec3 noon = vec3(0.80, 0.78, 0.86);
	vec3 warm = mix(noon, vec3(1.12, 0.80, 0.58), low);
	vec3 shade = mix(noon * 0.80, vec3(0.34, 0.28, 0.52), low);
	vec3 c = mix(shade, warm, smoothstep(-0.85, 0.75, side + 0.16 * (shaft - 0.5) * low));
	c = mix(c, c * vec3(0.80, 0.82, 1.0), night);
	COLOR = vec4(mix(vec3(1.0), c, k), 1.0);
}
