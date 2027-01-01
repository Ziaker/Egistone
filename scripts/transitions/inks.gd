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

## Set, the drummer (creator, 2026-12-23): only the colours read from full_set.webp (docs/decisions.md §23), placed as the creator described
## him: terracotta ground, coral sun, violet shadows, touches of turquoise.
const SET := {
	"ink_night": Color("593d37"), "ink_line": Color("593d37"), "ink_paper": Color("fde3be"),      # tip of the ear, mallet
	"ink_1": Color("d35b3b"), "ink_2": Color("f1946b"), "ink_3": Color("6fa698"), "ink_4": Color("6f6795"), "ink_5": Color("fadab0"),      # zigzag, skin, sash, shorts, drum skin
	"words": [Color("fadab0"), Color("fde3be"), Color("fde3be"), Color("fadab0")],
	"words_page": [Color("723d33"), Color("593d37"), Color("593d37"), Color("723d33")],
}
const SET_BY := {
	"desert": {
		"sand_hot": Color("fde3be"), "sand_lit": Color("fadab0"), "sand_mid": Color("f1946b"), "sand_dark": Color("6f6795"),
		"sky_0": Color("fadab0"), "sky_1": Color("f1946b"), "sky_2": Color("c8795a"), "sky_3": Color("6f6795"), "sky_4": Color("6fa698"),
		"star": Color("d35b3b"), "star_r": 84.0,
	},
	"suns": {"deep": Color("593d37")},
	"grains": {
		"ground": Color("593d37"),
		"lobes": [[Color("d35b3b"), Color("f1946b")], [Color("6f6795"), Color("c8795a")], [Color("6fa698"), Color("d35b3b")],
			[Color("f1946b"), Color("6f6795")], [Color("c8795a"), Color("6fa698")], [Color("d35b3b"), Color("6f6795")]],
	},
}


static func of(god: String, kind: String) -> Dictionary:
	if god == "set":
		var s: Dictionary = SET.duplicate()
		s.merge(SET_BY.get(kind, {}), true)
		return s
	if god == "horus":
		var h: Dictionary = HORUS.duplicate()
		h.merge(HORUS_BY.get(kind, {}), true)
		return h
	if god != "anubis":
		return {}
	var d: Dictionary = NIGHT.duplicate()
	d.merge(NIGHT_BY.get(kind, {}))
	return d
