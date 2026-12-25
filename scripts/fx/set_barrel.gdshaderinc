// The War Barrel (creator's choice, 2026-12-24; model and paint of tools/art/drum_block_blender.py, packed by tools/art/set_barrel_game.py).
// The block itself is the drum: every point of it has its place on the stone (bt_turn 0) and on the drum (bt_turn 1), and the paint of the
// stone turns into the paint of the drum from the foot up. TORN: the same drum in pieces; it springs open (bt_open) and flies apart (bt_fly).
// boss = 1 is the drum of the curse: burnt hide and black wood, an ember that runs along the zigzag and arrives with the next beat
// (bt_lit 0..1), and one ember on the skin for each beat left (bt_left).
uniform sampler2D body_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D skin_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 own_color : source_color = vec3(1.0, 0.6, 0.3);
uniform vec3 sky_rim : source_color = vec3(0.66, 0.75, 1.0);
uniform float boss = 0.0;

instance uniform float flash : instance_index(0) = 0.0;
instance uniform float heat : instance_index(1) = 0.0;
instance uniform float glow : instance_index(2) = 0.0;
instance uniform float hover : instance_index(3) = 0.0;
instance uniform float dim : instance_index(4) = 0.0;
instance uniform float crack : instance_index(7) = 0.0;
instance uniform float alarm : instance_index(9) = 0.0;
instance uniform float seed : instance_index(10) = 0.0;
#ifdef TORN
instance uniform float bt_open : instance_index(11) = 1.0;
instance uniform float bt_fly : instance_index(12) = 0.0;
#else
instance uniform float bt_turn : instance_index(11) = 1.0;
instance uniform float bt_skin : instance_index(12) = 0.0;   // -1 pressed into the barrel, 1 swollen
#endif
instance uniform float bt_lit : instance_index(13) = 0.0;
instance uniform float bt_left : instance_index(14) = 0.0;

varying vec3 at;
varying vec3 at_n;
varying vec4 part;      // whole: skin way, order of the paint; torn: what it is, edge of the rag, number

const vec3 AXIS = vec3(0.0, 0.891, 0.454);       // the drum is tipped 27 degrees to the camera
const vec3 BACKWARD = vec3(0.0, 0.454, -0.891);

#ifdef TORN
vec3 turned(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void barrel(inout vec3 v, inout vec3 n, vec2 uv2, vec4 shut, vec4 mid) {
	v = mix(shut.xyz, v, bt_open);
	if (bt_fly > 0.0) {
		float d = shut.w;
		float e = fract(d * 7.31);
		if (uv2.x > 2.5) {
			v = mid.xyz + (v - mid.xyz) * max(0.0, 1.0 - bt_fly * 2.4);
		} else {
			// it opens like a flower from its foot, then every piece goes its own way
			vec3 way = vec3(mid.x + (d - 0.5) * 0.22, mid.y * 0.8 + 0.10 + 0.22 * e, 0.35 + 0.4 * d);
			vec3 axis = normalize(vec3(-mid.y + (e - 0.5), mid.x + (d - 0.5) * 0.8, (d - 0.5) * 1.6));
			float small = 1.0 - smoothstep(0.52, 1.0, bt_fly);
			float spin = bt_fly * (2.2 + 3.4 * e) * (d > 0.5 ? 1.0 : -1.0);
			v = mid.xyz + turned(v - mid.xyz, axis, spin) * small
				+ vec3(way.x * 2.3, way.y * 1.7 + 0.42, way.z * 1.2) * bt_fly - vec3(0.0, 1.7, 0.0) * bt_fly * bt_fly;
			n = turned(n, axis, spin);
		}
	}
}
#else
void barrel(inout vec3 v, inout vec3 n, vec2 uv, vec4 stone, vec4 more) {
	float push = 0.17 * bt_skin;
	float way = max(more.x, 0.0);
	v = mix(stone.xyz, v + AXIS * push * way, bt_turn);
	if (more.x > -0.5) {
		vec2 q = vec2(uv.x - 0.5, 0.5 - uv.y) / 0.47;
		n = normalize(AXIS + (vec3(q.x, 0.0, 0.0) + BACKWARD * q.y) * 5.5 * push);
	}
	n = normalize(mix(more.yzw, n, clamp(bt_turn * 1.6, 0.0, 1.0)));
}
#endif
