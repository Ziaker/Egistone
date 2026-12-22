extends RefCounted
## Inks of each god, sampled from the paintings. Ra is the default of the shaders.

const NIGHT := {
	"ink_night": Color("0b0e24"), "ink_line": Color("190f2e"), "ink_paper": Color("efe7f4"),
	"ink_1": Color("4f8dff"), "ink_2": Color("cbb8ea"), "ink_3": Color("2f7fd0"), "ink_4": Color("4a2a78"), "ink_5": Color("8f4f94"),
}
const NIGHT_BY := {
	"desert": {
		"sand_hot": Color("e3d9f6"), "sand_lit": Color("a998d6"), "sand_mid": Color("6a57a4"), "sand_dark": Color("241a48"),
		"sky_0": Color("171a45"), "sky_1": Color("2d2a6e"), "sky_2": Color("5a3b8c"), "sky_3": Color("9a63a6"), "sky_4": Color("2a63a8"),
		"star": Color("f6f1ff"), "star_r": 92.0,
	},
	"grains": {"ground": Color("080a1c")},
}


static func of(god: String, kind: String) -> Dictionary:
	if god != "anubis":
		return {}
	var d: Dictionary = NIGHT.duplicate()
	d.merge(NIGHT_BY.get(kind, {}))
	return d
