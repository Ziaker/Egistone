shader_type canvas_item;
// Menu ribbon eaten by Anubis's blue fire: a ragged hole round the flame, a charred rim, scorched cloth beyond
// it. Once the hole is as wide as it gets it never grows again, but its rim goes on burning: it crawls upwards like a flame
// and embers run along it, blue as the fire of the lantern (creator, 2026-12-22). Works on any ribbon, words included: everything is measured on the screen, from the fire.
#include "title_burn.gdshaderinc"
uniform vec2 heart = vec2(240.0, 901.0);       // the fire, screen px
uniform float reach = 72.0;
uniform float grow = 1.0;                      // 0 whole ribbon .. 1 burnt as far as it goes
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 p = at - heart;
	p.y -= clamp(p.y, -56.0, 34.0);            // the lantern is taller than wide: a capsule, not a circle
	vec2 up = burn_crawl(at);
	vec2 rag = burn_rag(at, up);
	float d = length(p) - (reach + 58.0 * rag.x + 9.0 * rag.y) * grow - 16.0 * (grow - 1.0);
	COLOR = burn_cloth(COLOR, at, up, d, rag.y);
}
