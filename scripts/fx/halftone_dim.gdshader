shader_type canvas_item;
// Anubis Ankh of Return: dark halftone veil over the environment while the player chooses one of the destroyed
// blocks (drawn on a layer below the HUD so cards and the picker stay readable).
uniform vec4 ink : source_color = vec4(0.032, 0.028, 0.062, 0.92);
uniform float strength = 0.0;
uniform float cell = 10.5;
uniform float dot_radius = 0.455;

void fragment() {
	vec2 px = UV * vec2(720.0, 1280.0);
	vec2 q = mat2(vec2(0.70710678, 0.70710678), vec2(-0.70710678, 0.70710678)) * px / cell;
	vec2 f = fract(q) - 0.5;
	float d = length(f);
	float aa = fwidth(d) * 1.15;
	float dot_a = 1.0 - smoothstep(dot_radius - aa, dot_radius + aa, d);
	float alpha = (dot_a * 0.88 + 0.12) * clamp(strength, 0.0, 1.0);
	COLOR = vec4(ink.rgb, ink.a * alpha);
}
