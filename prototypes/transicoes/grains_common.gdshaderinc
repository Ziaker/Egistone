#include "res://prototypes/transicoes/trans_common.gdshaderinc"
#include "res://prototypes/transicoes/card_common.gdshaderinc"
// "Canto da areia": the wave that leaves the finger, and the figure the sand settles on.
uniform float cell = 6.0;
uniform float speed = 2300.0;       // px/s of the wave
uniform vec2 centre = vec2(360.0, 640.0);
uniform vec2 origin_out = vec2(360.0, 640.0);   // where the wave that calls the sand home starts
uniform int fold_a = 3;             // the figure the sand is on, and the next one
uniform int fold_b = 4;
uniform float wave_a = 0.048;       // wave numbers
uniform float wave_b = 0.060;
uniform float turn_a = 0.0;
uniform float turn_b = 0.0;
uniform float morph = 0.0;          // 0 on figure a, 1 on figure b
uniform float figure = 1.0;         // 0: short trip between panels, the sand only hops; 1: it settles on the figures
uniform float LAND = 0.42;           // time in the air

float t_in(vec2 c, float r) { return length(c - origin) / speed + r * 0.10; }
float t_out(vec2 c, float r) { return length(c - origin_out) / (speed * mix(1.12, 0.92, figure)) + r * 0.12; }

// the sand of the photograph lands from its foot upwards; a hand clears the place of the words from left to right
const float CARD_FLY = 0.60;
float card_delay(vec2 c, float r) { return 0.05 + (photo_box.y + photo_box.w - c.y) / 1400.0 + r * 0.24; }
float hand_k(float x, float late) { return card_t - late - x / size.x * 0.42; }
#define ROOM_AT (words_box.xy + vec2(0.0, 9.0))
#define ROOM (words_box.zw + vec2(24.0, 55.0))
// the cleared place has the uneven edge of something swept by hand, never the edge of a card
float room_sd(vec2 p) {
	float w = (vnoise(p * vec2(0.012, 0.026) + 4.0) - 0.5) * 28.0 + (vnoise(p * 0.07) - 0.5) * 8.0;
	return sd_box(p - ROOM_AT, ROOM, 60.0) + w;
}
// 1 once the wind of the run has reached a grain that was lying in the photograph
float blown(vec2 c, float r) {
	return gust_f > -90000.0 ? step(c.x + 0.72 * (size.y - c.y) - gust_f - 330.0, 30.0 + 240.0 * r * r) : 0.0;
}

// standing wave with `n` directions: hexagons (3), octagons (4), stars (5), rosettes (7)
float standing(vec2 p, int n, float k, float turn, out vec2 g) {
	float f = 0.0;
	g = vec2(0.0);
	for (int i = 0; i < n; i++) {
		float a = turn + 3.14159265 * float(i) / float(n);
		vec2 d = vec2(cos(a), sin(a));
		float ph = k * dot(p, d);
		f += cos(ph);
		g -= k * sin(ph) * d;
	}
	return f;
}
