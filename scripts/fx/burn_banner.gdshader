shader_type canvas_item;
// The banner of the blue mummies burns with the fire of Anubis's title (creator, 2026-12-22). It comes in from both sides while
// the words can be read, then eats strips and words until nothing is left. Measured on the banner, not on the screen: the
// fire stays on its cloth while the banner moves.
#include "title_burn.gdshaderinc"
uniform float width = 900.0;     // the banner, px
uniform float front = -40.0;     // how far the fire came from each side, px
uniform float ragged = 1.0;      // 1: a rim as torn as in the title; more: tongues run ahead and scraps stay behind
instance uniform vec2 origin;    // where this piece lies on the banner, px
instance uniform vec2 weave;     // its own place in the noise, so that no two strips burn alike
instance uniform vec2 lag;       // px: it burns later (+) or sooner (-) than the others, from the left and from the right
instance uniform float shade;    // 1: the shadow of a strip, which goes with the cloth but never glows
varying vec2 at;

void vertex() {
	at = VERTEX + origin;
}

void fragment() {
	vec2 q = at + weave;
	vec2 up = burn_crawl(q);
	vec2 rag = burn_rag(q, up);
	float d = (min(at.x + lag.x, width - at.x + lag.y) - front) / ragged - 58.0 * rag.x - 9.0 * rag.y;
	if (shade > 0.5) {
		COLOR.a *= smoothstep(-0.6, 0.9, d);
	} else {
		COLOR = burn_cloth(COLOR, q, up, d, rag.y);
	}
}
