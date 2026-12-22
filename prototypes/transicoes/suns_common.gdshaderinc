#include "res://prototypes/transicoes/trans_common.gdshaderinc"
// "Mil sóis": the dots of the screen sit on a logarithmic sunflower (golden angle). Scaling it by one step is the same as
// turning it by one step, so the camera can fall into it for ever.
uniform float growth = 0.0125;      // e-folds per dot
uniform float count = 440.0;
uniform float travel = 0.0;         // dots that have come out of the middle so far
uniform vec2 centre = vec2(360.0, 640.0);
uniform vec2 centre_out = vec2(360.0, 640.0);
uniform float hole_k = 1.0;         // how much of it the suns have made room for
uniform float hole = 0.0;           // radius of the opening where the next panel already shows
uniform float long_trip = 1.0;
uniform float load_k = 0.0;
const float GOLDEN = 2.39996323;
const float R0 = 3.6;
