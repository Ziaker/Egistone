// Shared by the four clocks. Waves instead of a hash: the Mobile renderer turns hash noise into blocks.
uniform float frac = 1.0;    // time left
uniform float vis = 1.0;     // 0: no sequence
uniform float pop = 0.0;     // 1 right after a match
uniform float power = 0.0;   // 0 at x1, 1 at x32
uniform float t = 0.0;

float waves(vec2 p) {        // about -1..1
	return 0.36 * sin(p.x + 1.7 * sin(p.y * 0.61)) + 0.30 * sin(p.y * 1.31 + 1.9 * sin(p.x * 0.73 + 1.3))
		+ 0.20 * sin(p.x * 2.17 - p.y * 1.63 + 0.7) + 0.14 * sin(p.x * 3.3 + p.y * 2.9 + 2.1);
}

float low() {                // the last 30% beats
	return (1.0 - smoothstep(0.26, 0.32, frac)) * (0.6 + 0.4 * sin(t * 17.0));
}
