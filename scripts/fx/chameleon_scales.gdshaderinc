// Chameleon block (creator, 2026-12-22): a coat of real overlapping scales over the carved stone. Included by
// stone_common.gdshaderinc only when CHAMELEON is defined (scripts/fx/chameleon_piece.gdshader), so no other stone pays for it.
// Each scale is a shingle hinged at its root: it hangs down over the row below, catches the light on its raised tip and throws a
// shadow under it. When the block changes, every scale swings open on its hinge and closes in the new colour, from the centre of
// the face outwards. Instance uniforms reused here (this material never uses their other meaning):
//   wrap_white = changes already made 0..3 (each one bares a corner of the stone); + 8 = the coat comes off (a tap)
//   sand_wear  = 0..1 progress of the change (0 = at rest)
uniform sampler2D prev_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D prev_fx : hint_default_black, filter_linear_mipmap_anisotropic;
uniform sampler2D prev_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color = vec3(0.3, 0.5, 0.3);        // colour of the painted field of this symbol
uniform vec3 prev_paint : source_color = vec3(0.3, 0.5, 0.3);   // and of the symbol it is leaving
uniform float look = 0.0;    // 0 A chameleon tubercles, 1 B rishi feathers, 2 C crocodile armour (--chameleon-look=A|B|C)
uniform float coat_ripple = 1.0;  // idle wave of lifting scales; 0 with "reduce motion"

varying vec3 obj_nrm;

struct Coat {
	float on;        // 1 a scale covers this pixel, 0 bare stone
	float turned;    // 1 this pixel already belongs to the new symbol
	vec2 tilt;       // slope of the scale
	float shade;     // shadow thrown by the scale above
	float rim;       // lit lip of the raised tip
	float tone;      // random tone of this scale
	float lift;      // how open it is (idle wave or change)
	float rib;       // carved line along the scale
	float socket;    // bare stone: the rim of the socket a scale left behind
};

const float BRISTLE = 0.16;   // chameleon_fx.gd BRISTLE

// Bare stone: change k bares one corner. Four corners, four matches: the corners that still have scales are the matches left, and
// the symbol in the middle keeps its coat.
float coat_gone(vec2 c, float k) {
	float n = mod(floor(seed) + k * (mod(floor(seed), 2.0) < 0.5 ? 1.0 : 3.0), 4.0);
	vec2 at = n < 0.5 ? vec2(0.47, 0.47) : (n < 1.5 ? vec2(0.47, -0.47) : (n < 2.5 ? vec2(-0.47, -0.47) : vec2(-0.47, 0.47)));
	return step(length(clamp(c, vec2(-0.5), vec2(0.5)) - at), 0.40 + 0.03 * sin(c.x * 23.0 + seed) * cos(c.y * 19.0 - seed));
}

Coat coat(vec2 p) {
	// cell width, row height, length of a scale, roundness of the tip
	vec4 g = look < 0.5 ? vec4(0.158, 0.098, 0.205, 1.0) : (look < 1.5 ? vec4(0.205, 0.150, 0.330, 1.25) : vec4(0.262, 0.212, 0.330, 0.42));
	Coat o = Coat(0.0, 0.0, vec2(0.0), 0.0, 0.0, 0.5, 0.0, 0.0, 0.0);
	float made = wrap_white > 7.5 ? wrap_white - 8.0 : wrap_white;
	float shed = step(7.5, wrap_white);
	float moving = step(0.0001, sand_wear);
	float pr = clamp((sand_wear - BRISTLE) / (1.0 - BRISTLE), 0.0, 1.0);   // the turn itself, after the scales stood up
	float stand = moving * smoothstep(0.0, BRISTLE * 0.8, sand_wear);
	bool found = false;
	float shadow = 0.0;
	float top = floor((p.y + g.z) / g.y);
	o.turned = 1.0;
	for (int i = 0; i < 4; i++) {
		float j = top - float(i);
		float drop = j * g.y - p.y;                     // distance below the root of this row
		if (drop < 0.0) { break; }
		float odd = mod(abs(j), 2.0) * 0.5;
		float ci = floor(p.x / g.x + odd);
		vec2 root = vec2((ci + 0.5 - odd) * g.x, j * g.y);
		vec2 mid = root - vec2(0.0, g.z * 0.62);        // middle of the visible part
		float h1 = ink_hash(vec2(ci + 40.0, j + 40.0), 31.0 + floor(seed * 7.0));
		float h2 = ink_hash(vec2(ci + 40.0, j + 40.0), 57.0 + floor(seed * 7.0));
		// the change: a wave from the centre; C goes scale by scale instead of flowing
		float far = clamp(length(mid) / 0.72, 0.0, 1.0);
		float at = look < 1.5 ? far : clamp(floor(far * 5.0) / 5.0 + h1 * 0.14, 0.0, 1.0);
		float dur = look < 0.5 ? 0.40 : (look < 1.5 ? 0.52 : 0.30);
		float q = moving * clamp((pr - at * (1.0 - dur)) / dur, 0.0, 1.0);
		float open = max(sin(q * 3.14159), stand * 0.62 * (1.0 - step(0.5, q)));
		// bare stone: the last patch loses its scales as the wave crosses it
		float gone = 0.0;
		for (float k = 0.0; k < made - 0.5; k += 1.0) {
			float g1 = coat_gone(mid, k);
			gone = max(gone, (moving > 0.5 && shed < 0.5 && k > made - 1.5) ? g1 * step(0.5, q) : g1);
		}
		gone = max(gone, shed * step(0.5, q));
		if (gone > 0.5) {
			// the socket it left: a shallow scallop in the stone
			float gu = abs((p.x - root.x) / g.x * 2.0);
			float gt = look > 1.5 ? pow(gu, 5.0) : (look > 0.5 ? gu * gu * 0.72 + pow(gu, 6.0) * 0.4 : 1.0 - sqrt(max(0.0, 1.0 - gu * gu)));
			float ge = g.z - gt * g.x * 0.5 * g.w - drop;
			if (!found && ge > 0.0) {
				found = true;
				o.socket = 1.0 - smoothstep(0.004, 0.022, ge);
				o.tilt = vec2(0.0, 0.5) * (1.0 - smoothstep(0.0, 0.045, ge));
			}
			continue;
		}
		// idle: a ripple of lifting scales crosses the coat
		vec2 rd = look < 0.5 ? vec2(3.6, 2.6) : (look < 1.5 ? vec2(0.6, 5.0) : vec2(4.6, -1.4));
		float w = coat_ripple * pow(max(0.0, sin(dot(mid, rd) - TIME * 2.1 + seed * 5.0)), 5.0);
		float jit = 1.0 + (h1 - 0.5) * (look < 0.5 ? 0.20 : 0.08);
		float u = (p.x - root.x) / g.x * 2.0;           // -1 .. 1 across
		float au = abs(u);
		float tip = look > 1.5 ? pow(au, 5.0) : (look > 0.5 ? au * au * 0.72 + pow(au, 6.0) * 0.4 : 1.0 - sqrt(max(0.0, 1.0 - au * au)));
		float len = (g.z * jit - tip * g.x * 0.5 * g.w) * abs(cos(q * 3.14159)) * (1.0 - 0.13 * w);
		float e = len - drop;                           // > 0 inside, 0 at the tip
		float cap = max(0.0, 1.0 - drop / (g.z * (look > 1.5 ? 0.15 : 0.29)));   // rounded at the root too: seen only where the scale above is gone
		if (au > sqrt(max(0.0, 1.0 - cap * cap))) { continue; }
		float reach = 0.030 + 0.050 * max(w, open);
		if (e < 0.0) {
			shadow = max(shadow, (1.0 - smoothstep(0.0, reach, -e)) * (0.80 + 0.20 * w));
			continue;
		}
		float s = drop / g.z;                           // 0 root .. 1 tip
		o.on = 1.0;
		o.turned = moving < 0.5 ? 1.0 : step(0.5, q);
		o.shade = shadow;
		o.tone = h1;
		o.lift = max(w, open);
		// a shingle leans back from its raised tip, is round across and rolls over at the lip
		float lip = 1.0 - smoothstep(0.0, look > 1.5 ? 0.040 : 0.028, e);
		float side = look > 1.5 ? pow(au, 4.0) * sign(u) : u * au;
		o.tilt = vec2(side * (look > 1.5 ? 0.85 : 0.75), 0.42 + 0.55 * w + 1.5 * open - lip * 1.15);
		o.rim = (1.0 - smoothstep(0.006, 0.026, abs(e - 0.017))) * (0.55 + 0.75 * o.lift) * (1.0 - 0.6 * smoothstep(0.75, 1.0, au));
		if (look > 1.5) {
			// a keel with pits beside it, as on the back of a crocodile
			float keel = 1.0 - smoothstep(0.0, 0.34, au);
			o.tilt.x += sign(u) * keel * 0.75 * smoothstep(0.30, 0.65, s);
			o.rib = (1.0 - smoothstep(0.10, 0.26, length(vec2(au - 0.62, (s - 0.66) * 1.7)))) * step(0.35, h2);
		} else if (look > 0.5) {
			// a feather: the shaft and its barbs
			float shaft = 1.0 - smoothstep(0.05, 0.13, au);
			float barb = smoothstep(0.62, 0.95, abs(sin((drop + au * g.x * 0.36) * 118.0)));
			o.rib = max(shaft * 0.55, barb * 0.30 * smoothstep(0.12, 0.3, au));
		} else {
			// a chameleon: one scale in six is a tall pale tubercle
			float bead = step(0.83, h2);
			vec2 bd = vec2(u, (e - 0.055) / 0.055);
			o.tilt += bead * vec2(bd.x, -bd.y) * 0.55;
			o.tone += bead * (1.0 - smoothstep(0.0, 0.75, length(bd))) * 1.1;
		}
		break;
	}
	if (o.on < 0.5) {
		o.shade = shadow;
		// where no scale is left the symbol itself turns as the wave passes
		float far0 = clamp(length(p) / 0.72, 0.0, 1.0);
		o.turned = moving < 0.5 ? 1.0 : step(far0 * 0.55 + 0.22, pr);
	}
	return o;
}
