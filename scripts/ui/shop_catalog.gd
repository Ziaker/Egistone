class_name ShopCatalog
extends RefCounted
## Shop-exclusive cards (2026-12-19): 11 effects in three colours.
##   laranja = FORJA  (combate / pedras / dourado)
##   verde   = NILO   (blocos especiais / colheita)
##   roxo    = ARCANO (tempo / magias)
## Prices are the creator-approved recommendation: high shop-coin prices (Save.shop_coins); reroll costs 40.
## Each card has `prices`: one entry per level; buying advances `owned[id]` by one. `tiers` lists the per-level
## rate (rows between special blocks) or effect values, used by the card's tier pips.

const REROLL_COST := 40

const COLORS := {
	"orange": {"base": Color("e07a2f"), "deep": Color("7a2f10"), "light": Color("ffd08a"), "ink": Color("3a1505")},
	"green": {"base": Color("2f9f86"), "deep": Color("0f4a42"), "light": Color("aff0d8"), "ink": Color("06241e")},
	"purple": {"base": Color("8d63d6"), "deep": Color("36225e"), "light": Color("e0c8ff"), "ink": Color("170c2e")},
}

## Texts live in locale/strings.csv: SHOP_TAG_<cat>, SHOP_<ID>_NAME, SHOP_<ID>_DESC and `tier`, the caption key that takes
## the value of the level on offer. The effects read `tiers` too (scripts/modes/shop_effects.gd).
const CARDS := [
	{"id": "chisel", "cat": "orange", "icon": "chisel", "prices": [70, 105], "tiers": ["2", "4"], "tier": "SHOP_TIER_TAPS"},
	{"id": "rainbow", "cat": "green", "icon": "rainbow", "prices": [90, 110, 130, 150], "tiers": ["10", "8", "6", "4"], "tier": "SHOP_TIER_ROWS"},
	{"id": "eclipse", "cat": "purple", "icon": "eclipse", "prices": [100, 120, 140, 160], "tiers": ["15", "13", "10", "8"], "tier": "SHOP_TIER_ROWS"},
	{"id": "vessel", "cat": "purple", "icon": "vessel", "prices": [95, 115, 135, 155], "tiers": ["13", "10", "7", "5"], "tier": "SHOP_TIER_ROWS"},
	{"id": "ink", "cat": "green", "icon": "ink", "prices": [85, 100, 115, 130, 145], "tiers": ["15", "13", "10", "7", "5"], "tier": "SHOP_TIER_ROWS"},
	{"id": "offering", "cat": "green", "icon": "pouch", "prices": [80], "tiers": ["+50%"], "tier": ""},
	{"id": "ra_blessing", "cat": "orange", "icon": "sun", "prices": [90], "tiers": ["2×"], "tier": ""},
	{"id": "radiant_heart", "cat": "purple", "icon": "sun", "prices": [95, 120, 145], "tiers": ["2.5×", "3.5×", "4.5×"], "tier": "SHOP_TIER_CHARGE"},
	{"id": "isis_echo", "cat": "purple", "icon": "star", "prices": [105], "tiers": ["+25%"], "tier": ""},
	{"id": "blacksmith", "cat": "orange", "icon": "anvil", "prices": [85], "tiers": ["10"], "tier": "SHOP_TIER_GOLD"},
	{"id": "spell_level", "cat": "purple", "icon": "star", "prices": [115, 115, 115, 115, 115, 115, 115, 115], "tiers": ["1"], "tier": "SHOP_TIER_LEVEL"},
]


static func title(c: Dictionary) -> String:
	return TranslationServer.translate("SHOP_%s_NAME" % String(c.id).to_upper())


static func desc(c: Dictionary) -> String:
	return TranslationServer.translate("SHOP_%s_DESC" % String(c.id).to_upper())


static func tag(c: Dictionary) -> String:
	return TranslationServer.translate("SHOP_TAG_" + String(c.get("cat", "orange")).to_upper())


static func card(id: String) -> Dictionary:
	for c in CARDS:
		if c.id == id:
			return c
	return {}


static func color_of(c: Dictionary) -> Dictionary:
	return COLORS.get(String(c.get("cat", "orange")), COLORS.orange)


static func next_price(c: Dictionary, owned: int) -> int:
	var prices: Array = c.get("prices", [])
	if owned < 0 or owned >= prices.size():
		return -1
	return int(prices[owned])


static func max_tier(c: Dictionary) -> int:
	return (c.get("prices", []) as Array).size()


## Caption shown under the card's pips: ONLY the value of the level being offered (no "10/8/6/4" list).
static func tier_text(c: Dictionary, owned: int) -> String:
	var tiers: Array = c.get("tiers", [])
	if tiers.is_empty():
		return ""
	var idx := clampi(owned, 0, tiers.size() - 1)
	var val := String(tiers[idx])
	if TranslationServer.get_locale().begins_with("pt"):
		val = val.replace(".", ",")
	var label := String(c.get("tier", ""))
	return val if label == "" else String(TranslationServer.translate(label)) % val
