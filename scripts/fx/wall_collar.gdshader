shader_type canvas_item;
render_mode unshaded;
// Djed: a jewelled band of carnelian, held by rows of beads like the broad collars of the kings, winds round the column
// with the name on it, and winds off on the other side at the end. The picture lies on a cylinder and turns with it.
#include "wall_common.gdshaderinc"

const vec3 CARNELIAN = vec3(0.66, 0.135, 0.060);
const vec3 TURQUOISE = vec3(0.16, 0.66, 0.64);
const vec3 LAPIS = vec3(0.10, 0.20, 0.52);

void fragment() {
	vec2 px = UV * size;
	float nx = UV.x * 2.0 - 1.0;
	float round_z = sqrt(max(1.0 - nx * nx * 0.94, 0.0));
	float ang = asin(clamp(nx * 0.97, -1.0, 1.0)) / 1.5708;              // -1..1 across the visible half
	float turn = (1.0 - carve) * 2.3 - heal * 2.3;                        // how far round the column the name still is
	float u = ang + turn;                                                 // place on the band, the name is centred on 0
	float on = step(-1.25, u) * step(u, 1.25);
	// the band has a rounded front end, so it is seen arriving
	float vis = smoothstep(-1.22, -1.18, u) * smoothstep(1.22, 1.18, u);
	float bow = 5.0 * (1.0 - nx * nx);                                    // seen a little from above, as the discs are
	float y = px.y - bow + 2.5;
	float h = size.y - 5.0;
	float a = vis * smoothstep(0.0, 1.0, y) * smoothstep(h, h - 1.0, y);

	vec2 muv = vec2(0.5 + u * 0.78, y / size.y);                           // letters keep their width at the front
	bool inside = muv.x > 0.0 && muv.x < 1.0;
	vec2 m = inside ? texture(mask, muv).rg : vec2(0.0);
	vec2 e = vec2(1.5, 1.7) / size;
	float up = inside ? blur(muv - e, 1.2 / size).r : 0.0, dn = inside ? blur(muv + e, 1.2 / size).r : 0.0;

	float d = min(y, h - y);
	float bx = u * size.x * 0.5;
	vec3 col = CARNELIAN * (0.78 + 0.45 * fbm(vec2(bx, y) * 0.09 + 2.0));     // cloudy stone
	float gem = 0.0;
	float row_y = 0.0;
	if (d < 25.0) {
		// three rows: small gold balls, long turquoise beads, lapis drops, set in gold
		vec3 c;
		float w;
		float r0;
		float r1;
		if (d < 7.0) { c = vec3(1.0, 0.76, 0.30); w = 6.5; r0 = 0.5; r1 = 6.5; }
		else if (d < 17.0) { c = TURQUOISE; w = 7.5; r0 = 7.5; r1 = 16.5; }
		else { c = LAPIS; w = 7.5; r0 = 17.5; r1 = 24.5; }
		float bead = fract(bx / w) - 0.5;
		row_y = (d - (r0 + r1) * 0.5) / ((r1 - r0) * 0.5);
		float body = (1.0 - pow(abs(bead) * 2.0, 2.6)) * (1.0 - pow(abs(row_y), 3.0));
		col = mix(vec3(0.42, 0.22, 0.05), c * (0.52 + 0.75 * sqrt(max(body, 0.0))), smoothstep(0.04, 0.22, body));
		gem = smoothstep(0.55, 0.95, body) * smoothstep(0.30, 0.05, length(vec2(bead + 0.14, row_y * 0.35 + 0.18)));
	} else if (d < 28.0) {
		col = vec3(0.96, 0.70, 0.26) * (0.75 + 0.4 * sin((d - 25.0) / 3.0 * 3.1416));
	}
	vec3 word = gild(vec2(bx, y), clamp(m.r - up, 0.0, 1.0), clamp(m.r - dn, 0.0, 1.0)) * mix(0.55, 1.0, gold);
	col = mix(col * (1.0 - 0.45 * clamp(up - m.r, 0.0, 1.0)), word, m.r);

	// polished stone on a cylinder: falls into shade at the sides, one long window of light that stays put as it turns
	col *= 0.26 + 0.82 * pow(round_z, 0.75);
	float window = exp(-pow((nx + 0.42) / 0.085, 2.0)) * 0.34 + exp(-pow((nx - 0.60) / 0.05, 2.0)) * 0.10;
	col += vec3(1.0, 0.90, 0.80) * window * (0.55 + 0.45 * vn(vec2(px.y * 0.05, 3.0)));
	col += vec3(1.0) * gem * 0.55 * round_z;
	col += vec3(0.9, 0.7, 0.45) * exp(-pow((px.x * 0.55 + px.y - glint * (size.y + 126.0)) / 14.0, 2.0)) * 0.30;

	// contact shadow on the column under the band
	float sh = vis * (1.0 - a) * smoothstep(10.0, 0.0, abs(y - h * 0.5) - h * 0.5) * 0.45;
	COLOR = vec4(mix(vec3(0.02, 0.05, 0.08), col, a / max(a + sh, 0.001)), (a + sh) * on * show);
}
