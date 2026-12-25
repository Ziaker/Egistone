shader_type canvas_item;
// The words of the band of Set, cut by the same tear as the band (set_banner_tear.gdshaderinc): each half of the band keeps its half of them.
#include "res://scripts/fx/set_banner_tear.gdshaderinc"
uniform vec2 from = vec2(0.0);          // corner of the words on the band, in px of the band
varying vec2 at;

void vertex() {
	at = VERTEX + from;
}

void fragment() {
	COLOR.a *= kept(at);
}
