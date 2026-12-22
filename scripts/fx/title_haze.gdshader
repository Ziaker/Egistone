shader_type canvas_item;
render_mode unshaded;
// Heat haze over Ra's menu ribbons while the sun's wave crosses them: the air bends what is behind it. Only inside the
// ribbons: the boat and the god under them are painted still and stay still.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 boxes[4];                        // ribbons on the screen: x, y, w, h
uniform int count = 0;
uniform vec2 sun = vec2(360.0, 273.0);
uniform float px_scale = 0.766;
uniform float star_r = 75.0;
uniform float pulse = 0.0;
uniform float pulse_age = 100.0;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float inside = 0.0;
	for (int i = 0; i < count; i++) {
		vec2 d = min(at - boxes[i].xy, boxes[i].xy + boxes[i].zw - at);
		inside = max(inside, smoothstep(0.0, 9.0, min(d.x, d.y)));
	}
	vec2 v = at - sun;
	float r = length(v) / px_scale;
	float front = star_r + 20.0 + pulse_age * 250.0;
	float wave = exp(-pow((r - front) / 95.0, 2.0)) * pulse;
	float trail = smoothstep(front + 40.0, front - 60.0, r) * smoothstep(front - 460.0, front - 120.0, r) * pulse * 0.30;
	vec2 bend = normalize(v) * sin((r - front) * 0.060) * wave * 7.0;
	bend += vec2(sin(at.y * 0.115 + pulse_age * 9.0), 0.5 * sin(at.x * 0.085 + pulse_age * 7.0)) * (wave * 1.8 + trail * 3.0);
	bend *= inside;
	COLOR = vec4(texture(screen_tex, SCREEN_UV + bend * SCREEN_PIXEL_SIZE).rgb, step(0.02, length(bend)));
}
