shader_type canvas_item;
render_mode blend_mul;
// The storm dims the tops of the two pillars, from above, through the grain of the crayon. The field of the stones keeps its light.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 box = vec2(720.0, 530.0);
uniform float brim = 270.0;
uniform float amount = 0.0;
uniform vec2 tops = vec2(0.0);

void fragment() {
	vec2 p = UV * box;
	// the pillars, and the sides of the well down to the first stone of the column
	float side = max(1.0 - step(p.y < tops.x ? 137.0 : 116.0, p.x), step(p.y < tops.y ? 583.0 : 604.0, p.x));
	float g = texture(grain, p / 150.0).g - 0.5;
	float k = (1.0 - smoothstep(brim - 60.0, brim + 230.0, p.y)) * amount * side;
	float strokes = abs(fract((p.x * 0.72 + p.y) / 4.4) - 0.5) * 2.0;
	vec3 c = mix(vec3(1.0), vec3(0.58, 0.36, 0.40), clamp(k + g * 0.5 * k, 0.0, 1.0));
	c *= 1.0 - 0.28 * (1.0 - smoothstep(k * 0.8 - 0.3, k * 0.8 + 0.3, strokes)) * step(0.02, k);
	COLOR = vec4(c, 1.0);
}
