shader_type canvas_item;
// Elastic band feedback for Egistone ribbon/slab buttons: OPTION B "Tensão elástica" (elastic deformation by column)
// + OPTION C "Tinta por contato" (contact ink spreading with wavy fronts) of Egistone-Botoes.html, on one surface.
// The captured button surface is sampled through the inverse of the B warp; the C ink is painted in the undeformed
// surface space (so the warp carries it along), exactly like painting the sprite first and warping it after.
// Every parameter default mirrors scripts/ui/elastic_button.gd (single source of truth pushed as uniforms).

uniform sampler2D surface : filter_linear, repeat_disable;
uniform vec2 surface_px = vec2(1.0);        // capture texture size, physical pixels
uniform vec2 px_per_unit = vec2(1.0);       // physical pixels per 720x1280 canvas unit
uniform vec2 origin = vec2(0.0);            // button-local (logical) position of texel (0,0)
uniform vec2 grid_phase = vec2(0.0);        // subpixel phase of the capture grid (logical units)
uniform vec2 face = vec2(100.0, 100.0);     // W, H of the button face (logical units)
uniform float light_ribbon = 0.0;           // 1 = light ribbons (sand/gold): teal ground, cream ink

// applied state
uniform float u = 0.5;                      // contact position, 0..1 across W
uniform float b_v = 0.0;                    // B value: press / rebound (signed) / cancel fade
uniform float b_amp = 0.0;                  // B residual hold oscillation
uniform float ink_r = 0.0;                  // C ink front (0..1); release/cancel retreats it
uniform float ink_edge = 0.0;               // C original-colour front returning from the touch during release

// B parameters
uniform float spatial_falloff = 15.0;
uniform float deformation_amp = 41.0;
uniform float edge_lift = 10.0;
uniform float local_compression = 0.22;
// C parameters
uniform float ink_edge_base = 36.0;
uniform float wave_a1 = 6.0;
uniform float wave_a2 = 3.0;
uniform float wave_tilt = 11.0;
uniform float wave_mid = 0.5;

const vec3 LIGHT_INK = vec3(255.0, 241.0, 204.0) / 255.0;
const vec3 LIGHT_GROUND = vec3(27.0, 83.0, 82.0) / 255.0;
const vec3 DARK_INK = vec3(59.0, 31.0, 36.0) / 255.0;
const vec3 DARK_GROUND = vec3(245.0, 185.0, 72.0) / 255.0;

void fragment() {
	vec2 texel = UV * surface_px;
	vec2 p = texel / px_per_unit - origin - grid_phase;   // output point, button-local logical coordinates
	// --- OPTION B: per-column elastic deformation (gaussian around the contact) ---
	float dx = p.x / face.x - u;
	float z = exp(-spatial_falloff * dx * dx);
	float dy = b_v * (deformation_amp * z - edge_lift) + b_amp * z;
	float sy = 1.0 - local_compression * b_v * z;
	// inverse warp: the surface only moves vertically per column
	float y_src = face.y * 0.5 + (p.y - face.y * 0.5 - dy) / sy;
	vec2 src_px = (vec2(p.x, y_src) + origin + grid_phase) * px_per_unit;
	vec4 raw = vec4(0.0);
	if (src_px.x >= 0.0 && src_px.y >= 0.0 && src_px.x <= surface_px.x && src_px.y <= surface_px.y) {
		// the transparent capture viewport stores premultiplied pixels: back to straight RGBA for the mix
		raw = texture(surface, src_px / surface_px);
	}
	float base_a = raw.a;
	vec3 base_rgb = base_a > 0.002 ? raw.rgb / base_a : vec3(0.0);
	// --- OPTION C: alternate palette computed from the surface luminance ---
	float lum = dot(base_rgb, vec3(0.3, 0.59, 0.11));
	float k;
	vec3 ink_col;
	vec3 ground_col;
	if (light_ribbon > 0.5) {
		k = clamp((225.0 / 255.0 - lum) / (154.0 / 255.0), 0.0, 1.0);
		ink_col = LIGHT_INK;
		ground_col = LIGHT_GROUND;
	} else {
		k = clamp((lum * 255.0 - 111.0) / 115.0, 0.0, 1.0);
		ink_col = DARK_INK;
		ground_col = DARK_GROUND;
	}
	vec3 alt = mix(ground_col, ink_col, k);
	// wavy clip fronts centred on the contact (source-surface space, carried by the warp)
	float yj = y_src;
	float tilt = wave_tilt * (wave_mid - yj / face.y);
	float a_left = wave_a1 * sin(yj * 0.14) + wave_a2 * sin(yj * 0.43) + tilt;
	float a_right = wave_a1 * sin(yj * 0.12) + wave_a2 * sin(yj * 0.54) + tilt;
	float span = max(u, 1.0 - u) * face.x + ink_edge_base;
	float cov_ink = 0.0;
	float cov_orig = 0.0;
	if (ink_r > 0.0) {
		float size_r = ink_r * span;
		float l = u * face.x - size_r + a_left;
		float r = u * face.x + size_r + a_right;
		cov_ink = clamp(p.x - l + 0.5, 0.0, 1.0) * clamp(r - p.x + 0.5, 0.0, 1.0);
	}
	if (ink_edge > 0.0) {
		float size_e = ink_edge * span;
		float l = u * face.x - size_e + a_left;
		float r = u * face.x + size_e + a_right;
		cov_orig = clamp(p.x - l + 0.5, 0.0, 1.0) * clamp(r - p.x + 0.5, 0.0, 1.0);
	}
	vec3 rgb = mix(base_rgb, alt, cov_ink);
	rgb = mix(rgb, base_rgb, cov_orig);
	COLOR = vec4(rgb, base_a);
}
