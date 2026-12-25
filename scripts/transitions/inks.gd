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
## Horus, the Puppeteer (creator, 2026-12-25): every colour is a flat patch of full_horus.webp or portrait_horus.png (docs/decisions.md §51).
## `words` (kicker, title, body, credits) go on the dark grounds, `words_page` on the ivory ones; `lobes` are the halves of the wave of the sand.
const HORUS := {
	"ink_night": Color("3f1d44"), "ink_line": Color("411e38"), "ink_paper": Color("feead0"),      # fold of the cloak, its shadow, ball of the crown
	"ink_1": Color("f74b2b"), "ink_2": Color("fda842"), "ink_3": Color("855464"), "ink_4": Color("744482"), "ink_5": Color("fe684c"),      # crown, trim, beak, lit cloak, backdrop
	"words": [Color("fda842"), Color("feead0"), Color("feead0"), Color("f0ad88")],
	"words_page": [Color("a22a1d"), Color("411e38"), Color("411e38"), Color("6a404b")],
}
const HORUS_BY := {
	"desert": {
		"sand_hot": Color("feead0"), "sand_lit": Color("f0ad88"), "sand_mid": Color("855464"), "sand_dark": Color("411e38"),
		"sky_0": Color("fe684c"), "sky_1": Color("c84b38"), "sky_2": Color("744482"), "sky_3": Color("5c3763"), "sky_4": Color("3f1d44"),
		"star": Color("feeaca"), "star_r": 84.0,
	},
	"marble": {"ink_3": Color("4a274f"), "ink_5": Color("f0ad88")},      # the inks lie side by side: light, dark, light
	"suns": {"deep": Color("3f1d44")},
	"grains": {
		"ground": Color("3f1d44"),
		"lobes": [[Color("744482"), Color("c84b38")], [Color("a22a1d"), Color("855464")], [Color("855464"), Color("744482")],
			[Color("744482"), Color("d58758")], [Color("c84b38"), Color("744482")], [Color("6a404b"), Color("c84b38")]],
	},
}


static func of(god: String, kind: String) -> Dictionary:
	if god == "horus":
		var h: Dictionary = HORUS.duplicate()
		h.merge(HORUS_BY.get(kind, {}), true)
		return h
	if god != "anubis":
		return {}
	var d: Dictionary = NIGHT.duplicate()
	d.merge(NIGHT_BY.get(kind, {}))
	return d
