shader_type canvas_item;
// The painted head and jaw of the same serpent, in the light of the hour; or the shadow they throw on the stone.
uniform vec3 tint : source_color = vec3(1.0);
uniform float cast = 0.0;
uniform vec3 cast_col : source_color = vec3(0.24, 0.09, 0.16);
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = COLOR;
	if (cast > 0.5) {
		float ln = abs(fract((at.x + at.y) / 7.0) - 0.5) * 2.0;
		float aa = fwidth((at.x + at.y) / 7.0) * 2.0;
		COLOR = vec4(cast_col, c.a * (0.34 + 0.30 * smoothstep(0.42 - aa, 0.42 + aa, ln)));
	} else {
		COLOR = vec4(c.rgb * tint, c.a);
	}
}
