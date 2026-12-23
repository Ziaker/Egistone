shader_type canvas_item;
render_mode unshaded;
// The night sheet of the card choice (scripts/ui/choice_board.gd), the one of the results (results_back.gdshader) with two more tricks:
// the rays can whirl, and the ink of the chosen card floods the sheet in growing dots. Same night, same 10 px dots at 45 degrees.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 size = vec2(720.0, 1280.0);
uniform vec2 origin = vec2(0.0);             // the 720 x 1280 layout inside the quad
uniform float show = 0.0;                    // 0..1: the sheet is laid down, from the top
uniform float dusk = 0.0;                    // 0..1: the scene behind darkens, before the sheet arrives
uniform float lift = 0.0;                    // 0..1: the sheet goes away, from the foot up
uniform float spin = 0.0;                    // radians
uniform vec4 night : source_color = vec4(0.067, 0.161, 0.22, 1.0);
uniform vec4 accent : source_color = vec4(0.87, 0.42, 0.24, 1.0);
uniform float flood = 0.0;                   // 0..1: the ink of the chosen card, spreading from flood_at
uniform vec2 flood_at = vec2(360.0, 640.0);
uniform vec4 flood_col : source_color = vec4(0.87, 0.42, 0.24, 1.0);
uniform float bottom = 1280.0;               // the foot of the screen, below the layout on a tall phone
uniform float t = 0.0;
const float CELL = 10.0;
const vec2 SUN = vec2(360.0, 150.0);

void fragment() {
	vec2 px = UV * size;
	vec2 p = px - origin;
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / CELL;
	float dd = length(fract(q) - 0.5);
	const float aa = 1.2 / CELL;
	// the ink of the chosen card arrives in dots that grow behind its front
	float ink = clamp((flood * 1700.0 - length(p - flood_at)) / 260.0, 0.0, 1.0);
	float ri = 0.80 * sqrt(ink);
	float inked = ink >= 1.0 ? 1.0 : 1.0 - smoothstep(ri - aa, ri + aa, dd);
	vec3 dark = mix(night.rgb, flood_col.rgb * 0.40, inked);
	vec3 lit = mix(mix(night.rgb, accent.rgb, 0.36), flood_col.rgb * 0.78, inked);
	// the rays shrink into smaller dots away from the sun
	vec2 d = p - SUN;
	float r = length(d);
	float edge = sin(atan(d.y, d.x) * 12.0 + spin + t * 0.10);
	float ray = smoothstep(-0.03, 0.03, edge);
	float rr = 0.72 * sqrt(smoothstep(980.0, 120.0, r)) * ray;
	vec3 col = mix(dark, lit, 1.0 - smoothstep(rr - aa, rr + aa, dd));
	col *= 0.93 + 0.10 * texture(noise_tex, p / 90.0).g;
	float down = clamp((show * (size.y - origin.y + 900.0) - p.y) / 900.0, 0.0, 1.0);   // a long, soft front
	float up = clamp((bottom + 420.0 - lift * (bottom * 2.0 - 860.0) - p.y) / 420.0, 0.0, 1.0);
	float cover = min(min(down, up), mix(1.0, 0.80, smoothstep(1040.0, 1340.0, p.y)));   // the scene shows between the dots of the foot
	float rc = 0.80 * sqrt(cover);
	float a = 1.0 - smoothstep(rc - aa, rc + aa, dd);
	vec3 dim = texture(screen_tex, SCREEN_UV).rgb * mix(1.0, 0.24, dusk * (1.0 - lift));
	COLOR = vec4(mix(dim, col, a), COLOR.a);   // the alpha: with reduced motion the whole screen fades
}
