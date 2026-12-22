shader_type canvas_item;
render_mode unshaded;
// Behind the results: the night-blue halftone of HUD B laid over the scene, with rays printed in dots round the god's sun. After a
// defeat (grim) the night turns wine, the rays go out and the sand heaps up from the foot.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 size = vec2(720.0, 1280.0);
uniform vec2 origin = vec2(0.0);             // the 720 x 1280 layout inside the quad
uniform float show = 0.0;                    // 0..1: the sheet is laid down
uniform float grim = 0.0;
uniform float crest = 3000.0;                // height of the sand, layout px
uniform float t = 0.0;
uniform vec4 accent : source_color = vec4(0.87, 0.42, 0.24, 1.0);
const vec2 SUN = vec2(360.0, 90.0);
const float CELL = 10.0;

void fragment() {
	vec2 px = UV * size;
	vec2 p = px - origin;
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / CELL;
	float dd = length(fract(q) - 0.5);
	const float aa = 1.2 / CELL;
	vec3 night = mix(vec3(0.067, 0.161, 0.22), vec3(0.17, 0.05, 0.075), grim);
	vec3 lit = mix(night, accent.rgb, 0.36);
	// the rays shrink into smaller dots away from the sun
	vec2 d = p - SUN;
	float r = length(d);
	float edge = sin(atan(d.y, d.x) * 12.0 + t * 0.10);
	float ray = smoothstep(-0.03, 0.03, edge) * (1.0 - grim);
	float rr = 0.72 * sqrt(smoothstep(980.0, 120.0, r)) * ray;
	vec3 col = mix(night, lit, 1.0 - smoothstep(rr - aa, rr + aa, dd));
	col *= 0.93 + 0.10 * texture(noise_tex, p / 90.0).g;
	// the sand: two inks, the darker one in dots that grow with the depth
	float top = crest + 20.0 * sin(p.x * 0.0078 + 0.6) + 9.0 * sin(p.x * 0.021 + 2.0);
	float deep = p.y - top;
	float sand = smoothstep(-0.8, 0.8, deep);
	float ds = 0.72 * sqrt(clamp(deep / 330.0, 0.0, 1.0));
	vec3 heap = mix(vec3(0.62, 0.33, 0.22), vec3(0.36, 0.15, 0.13), 1.0 - smoothstep(ds - aa, ds + aa, dd));
	heap = mix(heap, vec3(0.86, 0.52, 0.33), smoothstep(5.0, 3.0, deep));
	heap *= 0.93 + 0.10 * texture(noise_tex, p / 90.0).g;
	// the sheet comes down in growing dots; at the foot the scene still shows between them
	float down = clamp((show * (size.y - origin.y + 420.0) - p.y) / 420.0, 0.0, 1.0);
	float cover = min(down, mix(1.0, 0.80, smoothstep(980.0, 1280.0, p.y)));
	float rc = 0.80 * sqrt(cover);
	float a = 1.0 - smoothstep(rc - aa, rc + aa, dd);
	vec3 dim = texture(screen_tex, SCREEN_UV).rgb * mix(1.0, 0.24, clamp(show * 1.6, 0.0, 1.0));
	COLOR = vec4(mix(mix(dim, col, a), heap, sand), 1.0);
}
