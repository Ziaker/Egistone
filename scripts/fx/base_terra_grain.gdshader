shader_type spatial;
render_mode cull_disabled, unshaded;
// 04 Terra Vermelha: grains thrown by each strike. They leave the head, cross the pit in an arc, tumble and slide back.
// VERTEX x, z = where the grain lands; y = -11.9 + how flat its arc is. UV.x = corner + 3 * pigment + 9 * pit + 18 * grain,
// UV.y = size, UV2 = delay and flight in frames.

#include "res://scripts/fx/base_revisao.gdshaderinc"

uniform float wind = 1.0;
uniform float dusk = 0.0;
uniform float use_manual_t = 0.0;
uniform float manual_t = 0.0;

// Pigments of the reviewed Blender materials (C_<sRGB hex>), already linear.
const vec3 C_ee9851 = vec3(0.85499, 0.31399, 0.08228);
const vec3 C_ad4632 = vec3(0.41789, 0.06125, 0.03190);
const vec3 C_ffd58b = vec3(1.00000, 0.66539, 0.25818);

varying float v_mat;

void vertex() {
	float sec = mix(TIME * wind, manual_t, use_manual_t);
	float frame = mod(sec, BASE_PERIOD) * 30.0;
	float code = floor(UV.x + 0.5);
	float grain = floor(code / 18.0);
	float side = floor(mod(code, 18.0) / 9.0);
	v_mat = floor(mod(code, 9.0) / 3.0);
	float corner = mod(code, 3.0);
	vec4 p = side > 0.5 ? PIT_R : PIT_L;
	float age = mod(frame - (side > 0.5 ? 89.0 : 31.0) + 60.0, 120.0) - 60.0;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 land = vec2(w.x, -w.z) - p.xy;
	float apex = w.y + 11.9;
	float u = clamp((age + 3.0 - UV2.x) / UV2.y, 0.0, 1.0);
	float z = -11.974 + (0.464 - apex * 0.39) * 4.0 * u * (1.0 - u);
	float back = bs_falling(51.0, 25.0, age);   // slides back to the bottom before the loop closes
	vec2 b = p.xy + land * u * back;
	float a = u * back * 11.0 + grain + corner * 2.0943951;
	float s = UV.y;
	w = vec3(b.x + s * cos(a) * 1.2, z + s * sin(a), -(b.y + s * 0.54 * sin(a)));
	w.y = min(w.y, BASE_SEAM_Y);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec3 c = v_mat > 1.5 ? C_ee9851 : (v_mat > 0.5 ? C_ad4632 : C_ffd58b);
	ALBEDO = mix(c, c * vec3(0.74, 0.66, 0.95), smoothstep(0.0, 1.0, dusk) * 0.52);
}
