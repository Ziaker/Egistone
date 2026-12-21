extends RefCounted
## Shared easing curves (were copied into game_3d, card_choice_fx, elastic_button, shop_feira_fx, shop_ui and
## mummy_band_fx). Input is clamped to 0..1.
##
## Use through a preload (no class_name on purpose, so a stale global class cache never breaks a launch):
##     const Easing = preload("res://scripts/util/easing.gd")
##     var k := Easing.out_back(t, 1.5)


static func out_cubic(k: float) -> float:
	var f := 1.0 - clampf(k, 0.0, 1.0)
	return 1.0 - f * f * f


## Overshoots past 1 then settles; `s` sets the overshoot (1.70158 is the classic Penner value).
static func out_back(k: float, s := 1.70158) -> float:
	var u := clampf(k, 0.0, 1.0) - 1.0
	return 1.0 + (s + 1.0) * u * u * u + s * u * u
