#include "res://prototypes/transicoes/trans_common.gdshaderinc"
#include "res://prototypes/transicoes/card_common.gdshaderinc"
// "Travessia": one height field seen from the camera, in rows from the horizon to the feet.
uniform float tilt = 0.0;           // 0 the panel stands (flat picture), 1 it lies on the ground
uniform float scroll = 0.0;         // how far the camera has flown, in world pixels
uniform float horizon = 470.0;      // screen y of the horizon
uniform float buried = 0.0;         // how much of the picture the sand has swallowed
uniform float use_b = 0.0;          // which panel is painted on the ground
uniform float pulse = -1.0;         // short trip: a single dune that passes under the picture, 0..1 (negative: off)
uniform vec2 sun_at = vec2(360.0, 330.0);
uniform vec3 sand_hot : source_color = vec3(1.000, 0.890, 0.620);
uniform vec3 sand_lit : source_color = vec3(0.976, 0.725, 0.380);
uniform vec3 sand_mid : source_color = vec3(0.890, 0.455, 0.255);
uniform vec3 sand_dark : source_color = vec3(0.380, 0.190, 0.390);

uniform float rise = 0.0;           // the monument out of the sand, 0..1
uniform float leave = 0.0;          // and back into it, 0..1
uniform float foot = 850.0;         // screen y of its foot
uniform float page_y = 850.0;       // crest of the smooth dune that carries the words

// the crest of the page dune at x
float page_crest(float x) {
	return page_y + 26.0 * sin(x * 0.0058 + 0.5) + 9.0 * sin(x * 0.021 + 1.9) + (vnoise(vec2(x * 0.03, 8.0)) - 0.5) * 8.0;
}

float ridge(float x) {              // slow climb, sharp fall: the profile of a dune
	x = fract(x);
	return x < 0.74 ? sin(x / 0.74 * 1.5707963) : 1.0 - pow((x - 0.74) / 0.26, 0.62);
}
float dune(vec2 p) {
	vec2 q = p / 1000.0;
	float w = vnoise(q * 1.1) + 0.5 * vnoise(q * 2.3 + 5.0);
	float a = ridge(q.y * 0.62 + q.x * 0.26 + w * 0.95) * (0.30 + 0.70 * vnoise(q * 0.55 + 9.0));
	float b = ridge(q.y * 1.35 - q.x * 0.55 + w * 0.8 + 3.0) * 0.26;
	return a + b;
}
