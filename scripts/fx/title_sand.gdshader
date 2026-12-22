shader_type canvas_item;
render_mode unshaded;
// Wind-blown grains: one MultiMesh, one draw call, positions computed here (nothing per frame on the CPU).
// INSTANCE_CUSTOM: x lane phase, y height, z density threshold, w speed/size variation. COLOR.a = front flag.
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 rect_size = vec2(720.0, 1280.0);
uniform vec2 art_size = vec2(941.0, 1672.0);
uniform float travel = 0.0;       // integral of the wind speed, in screen widths
uniform float t = 0.0;
uniform float gust_age = 100.0;   // seconds since the gust entered the frame
uniform float calm = 0.22;        // share of the grains in the air between gusts
varying vec4 v_col;
varying float v_front;
varying vec2 v_px;
varying float v_seed;

float env(float a) { return smoothstep(0.0, 1.5, a) * (1.0 - smoothstep(2.3, 4.7, a)); }

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float sp = mix(0.72, 1.35, c.w);
	float xn = fract(c.x - travel * sp);
	float x = xn * (rect_size.x + 80.0) - 40.0;
	float slope = 0.30;                                   // falls to the left, with the ribbons and the capes
	float fall = (1.0 - xn) * (rect_size.x + 80.0) * slope;
	float y = c.y * (rect_size.y * 1.02) - 60.0 + fall;
	float g = env(gust_age - (1.0 - xn) * 0.8);           // the gust enters from the right
	y += (sin(x * 0.011 + c.y * 40.0 + t * 0.7) * 13.0 + sin(x * 0.027 + c.x * 31.0 - t * 1.1) * 5.0) * (1.0 - 0.45 * g);
	float seen = smoothstep(0.0, 0.10, mix(calm, 1.0, g) - c.z);
	float size = mix(1.9, 3.9, c.w * c.w) * (COLOR.a > 0.5 ? 1.25 : 1.0);
	vec2 e = vec2(size * mix(1.3, 3.4, g), size);
	vec2 dir = normalize(vec2(-1.0, slope));
	vec2 q = VERTEX * e;
	VERTEX = vec2(x, y) + dir * q.x + vec2(-dir.y, dir.x) * q.y;
	v_px = VERTEX;
	v_front = COLOR.a;
	v_seed = c.y * 17.0 + c.x * 5.0;
	float edge = smoothstep(0.0, 0.06, xn) * smoothstep(1.0, 0.94, xn);
	v_col = vec4(COLOR.rgb, seen * edge * mix(0.62, 0.86, g) * mix(0.7, 1.0, c.w));
}

void fragment() {
	vec2 d = UV - 0.5;
	float a = atan(d.y, d.x);
	float rim = 0.40 + 0.055 * sin(a * 3.0 + v_seed) + 0.035 * sin(a * 5.0 - v_seed * 2.0);   // uneven, like a brush speck
	float body = 1.0 - smoothstep(rim - 0.16, rim, length(d));
	float s = max(rect_size.x / art_size.x, rect_size.y / art_size.y);
	vec3 m = texture(mask, ((v_px - rect_size * 0.5) / s + art_size * 0.5) / art_size).rgb;
	float occ = m.g > 0.004 ? 0.0 : m.b;
	COLOR = vec4(v_col.rgb, v_col.a * body * (v_front > 0.5 ? 1.0 : 1.0 - occ));
}
