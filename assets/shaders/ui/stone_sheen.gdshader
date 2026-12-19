// A light sheen sweeping across a carved stone slab (menu screens, option B "Pedra Viva"). The band runs on the
// slab's own local coordinates, so it works on a 9-slice StyleBoxTexture; only the lit face gets it (not the
// extruded side or the cast shadow below `face_h`).
shader_type canvas_item;

uniform vec2 size = vec2(400.0, 120.0);   // the control's size in local pixels
uniform float phase = -1.0;               // band position: -0.4 before the slab, 1.4 past it
uniform float strength = 0.38;
uniform float tilt_light = 0.0;           // -1..1: the finger leans the slab, its lit side brightens

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec4 c = COLOR;   // in Godot 4 COLOR already holds the texture sample: sampling again squared it (darker, redder)
	vec2 q = lp / max(size, vec2(1.0));
	float face = step(q.y, 1.0) * step(0.0, q.y);
	float x = q.x + q.y * 0.35;
	float band = smoothstep(phase - 0.16, phase, x) * (1.0 - smoothstep(phase, phase + 0.16, x));
	float side = clamp(0.5 + tilt_light * (q.x - 0.5), 0.0, 1.0);
	c.rgb += vec3(1.0, 0.92, 0.78) * band * strength * face * c.a;
	c.rgb *= mix(1.0, 0.92 + 0.16 * side, abs(tilt_light) * face);
	COLOR = c;
}
