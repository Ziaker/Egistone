shader_type canvas_item;
// Well of the board (review 2026-12-21, VISUAL_DESIGN.md §2/§3: "always dimmed behind the board",
// "board well: translucent violet shadow"). Drawn on a canvas layer between the painted backdrop (-10) and the
// 3D world, on a rect that covers the 6 x 12 block field; the stones and the HUD are never touched.
//   mode 0 (A) "Sombra violeta"  : translucent violet shadow over the painting, deeper at the rims.
//   mode 1 (B) "Pintura esmaecida": the painting behind the well is blurred, desaturated and dimmed.
//   mode 2 (C) "Parede do poço"  : a dark stippled sandstone wall with ink joints between the columns.

uniform int mode = 0;
uniform vec2 rect_size = vec2(480.0, 960.0);
uniform float cell = 80.0;
uniform float feather = 26.0;
uniform vec4 shadow_color : source_color = vec4(0.231, 0.184, 0.353, 1.0);   // violet shade
uniform vec4 ink : source_color = vec4(0.165, 0.122, 0.102, 1.0);            // #2a1f1a
uniform vec4 stone_a : source_color = vec4(0.400, 0.255, 0.200, 1.0);
uniform vec4 stone_b : source_color = vec4(0.262, 0.172, 0.157, 1.0);
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 px = UV * rect_size;
	// distance to the nearest side edge and to the top (the bottom is under the sand dune)
	float side = min(px.x, rect_size.x - px.x);
	float top = px.y;
	float edge = min(side, top);
	float a_edge = smoothstep(0.0, feather, edge);
	// inner rim shade: darker close to the walls, like a hollow well
	float rim = 1.0 - smoothstep(0.0, 90.0, side);
	float rim_top = 1.0 - smoothstep(0.0, 70.0, top);
	vec3 bg = texture(screen_tex, SCREEN_UV).rgb;
	vec3 col = bg;
	float alpha = 1.0;
	if (mode == 0) {
		col = mix(bg, bg * shadow_color.rgb * 1.6, 0.62);
		col = mix(col, shadow_color.rgb * 0.55, 0.30 * max(rim, rim_top));
	} else if (mode == 1) {
		vec3 blur = textureLod(screen_tex, SCREEN_UV, 3.5).rgb;
		float lum = dot(blur, vec3(0.299, 0.587, 0.114));
		vec3 desat = mix(blur, vec3(lum), 0.45);
		col = desat * vec3(0.46, 0.43, 0.52);
		col = mix(col, ink.rgb, 0.25 * max(rim, rim_top));
	} else {
		float n = vnoise(px / 46.0) * 0.6 + vnoise(px / 13.0) * 0.4;
		vec3 stone = mix(stone_b.rgb, stone_a.rgb, n);
		// ink stipple: sparse dots, denser toward the walls
		float dots = step(0.965 - 0.03 * rim, hash(floor(px / 3.0)));
		stone = mix(stone, ink.rgb, dots * 0.55);
		// joints between the columns and the stone courses (staggered by half a cell every other course)
		float cx = abs(fract(px.x / cell + 0.5) - 0.5) * cell;
		float course = floor(px.y / cell);
		float cy = abs(fract(px.y / cell + 0.5) - 0.5) * cell;
		float joint_v = 1.0 - smoothstep(0.6, 1.8, cx);
		float joint_h = (1.0 - smoothstep(0.6, 1.6, cy)) * 0.6;
		stone = mix(stone, ink.rgb, max(joint_v * 0.75, joint_h));
		// soft light from the top of the well
		stone *= mix(0.78, 1.12, 1.0 - smoothstep(0.0, rect_size.y, px.y));
		stone = mix(stone, ink.rgb, 0.35 * rim);
		col = stone;
		// the wall fades into the sky above the stack
		alpha = smoothstep(0.0, 120.0, top);
	}
	COLOR = vec4(col, alpha * a_edge);
}
