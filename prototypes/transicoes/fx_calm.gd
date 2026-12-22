extends "res://prototypes/transicoes/fx_base.gd"
## Reduced motion (setting "Reduzir movimento", or the system's own): the same photograph and curiosity, with fades only.


func _init() -> void:
	in_len = 0.22
	out_len = 0.30
	short_lag = 0.0
	card_from = 0.22
	card_len = 0.35


func _build() -> void:
	_full_rect(_mat("res://prototypes/transicoes/calm.gdshader"))
	put("long_trip", 1.0 if long_trip else 0.0)
