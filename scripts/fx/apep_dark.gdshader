shader_type canvas_item;
#include "res://scripts/fx/apep_dusk.gdshaderinc"
// The dark Apep brings down with it: the halftone of the top of the screen reaching further down.
uniform vec4 ink : source_color = vec4(0.067, 0.161, 0.22, 1.0);
uniform vec2 box = vec2(720.0, 700.0);
uniform float reach = 230.0;

void fragment() {
	COLOR = vec4(ink.rgb, ink.a * dusk(UV * box, reach));
}
