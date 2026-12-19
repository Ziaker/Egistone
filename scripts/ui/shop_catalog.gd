class_name ShopCatalog
extends RefCounted
## Shop-exclusive cards (prototype, 2026-12-19): 11 effects in three colours.
##   laranja = FORJA  (combate / pedras / dourado)
##   verde   = NILO   (blocos especiais / colheita)
##   roxo    = ARCANO (tempo / magias)
## Prices are the creator-approved recommendation: high shop-coin prices (Save.shop_coins); reroll costs 40.
## Each card has `prices`: one entry per level; buying advances `owned[id]` by one. `tiers` lists the per-level
## rate (rows between special blocks) or effect values, used by the card's tier pips.

const REROLL_COST := 40

const COLORS := {
	"orange": {"base": Color("e07a2f"), "deep": Color("7a2f10"), "light": Color("ffd08a"), "ink": Color("3a1505"), "tag": "FORJA"},
	"green": {"base": Color("2f9f86"), "deep": Color("0f4a42"), "light": Color("aff0d8"), "ink": Color("06241e"), "tag": "NILO"},
	"purple": {"base": Color("8d63d6"), "deep": Color("36225e"), "light": Color("e0c8ff"), "ink": Color("170c2e"), "tag": "ARCANO"},
}

const CARDS := [
	{
		"id": "chisel", "cat": "orange", "icon": "chisel", "title": "Cinzel de Obsidiana",
		"desc": "Rochas e múmias precisam de 2 toques a menos para quebrar. Acumula até 2 vezes.",
		"prices": [70, 105], "tiers": ["−2 toques", "−4 toques"], "tier_label": "",
	},
	{
		"id": "rainbow", "cat": "green", "icon": "rainbow", "title": "Arco-Íris",
		"desc": "Bloco de arco-íris que sobe de tempos em tempos: coringa universal que fecha qualquer match.",
		"prices": [90, 110, 130, 150], "tiers": ["10", "8", "6", "4"], "tier_label": "1 a cada %s fileiras",
	},
	{
		"id": "eclipse", "cat": "purple", "icon": "eclipse", "title": "Eclipse",
		"desc": "Bloco preto que sobe de tempos em tempos: ao casar com o símbolo dele, o tempo para por 3 s (inclusive combos).",
		"prices": [100, 120, 140, 160], "tiers": ["15", "13", "10", "8"], "tier_label": "1 a cada %s fileiras",
	},
	{
		"id": "vessel", "cat": "purple", "icon": "vessel", "title": "Vaso da Magia",
		"desc": "Bloco com o selo de uma magia que sobe de tempos em tempos: detone-o para restaurá-la por completo.",
		"prices": [95, 115, 135, 155], "tiers": ["13", "10", "7", "5"], "tier_label": "1 a cada %s fileiras",
	},
	{
		"id": "ink", "cat": "green", "icon": "ink", "title": "Tinta Viva",
		"desc": "Bloco de tinta que sobe de tempos em tempos: ao detonar, troca os símbolos abaixo com a coluna vizinha (toque no lado; na borda é automático).",
		"prices": [85, 100, 115, 130, 145], "tiers": ["15", "13", "10", "7", "5"], "tier_label": "1 a cada %s fileiras",
	},
	{
		"id": "offering", "cat": "green", "icon": "pouch", "title": "Oferenda do Nilo",
		"desc": "Blocos de moeda pagam +50% de moedas da loja (arredonda para cima).",
		"prices": [80], "tiers": ["+50%"], "tier_label": "",
	},
	{
		"id": "ra_blessing", "cat": "orange", "icon": "sun", "title": "Bênção de Rá",
		"desc": "Pedras radiantes aparecem com o dobro da frequência (16% por fileira).",
		"prices": [90], "tiers": ["2×"], "tier_label": "",
	},
	{
		"id": "radiant_heart", "cat": "purple", "icon": "sun", "title": "Coração Radiante",
		"desc": "Cada cópia soma +1× à carga das pedras radiantes (base do jogo: 1,5×; máx. 3 cópias).",
		"prices": [95, 120, 145], "tiers": ["2,5×", "3,5×", "4,5×"], "tier_label": "carga %s",
	},
	{
		"id": "isis_echo", "cat": "purple", "icon": "star", "title": "Eco de Ísis",
		"desc": "Magias de desenho com nota PERFEITO devolvem 25% da carga.",
		"prices": [105], "tiers": ["+25%"], "tier_label": "",
	},
	{
		"id": "blacksmith", "cat": "orange", "icon": "anvil", "title": "Golpe do Ferreiro",
		"desc": "Rochas e múmias destruídas dão +10 de ouro e +250 pontos.",
		"prices": [85], "tiers": ["+10 ouro"], "tier_label": "",
	},
	{
		"id": "spell_level", "cat": "purple", "icon": "star", "title": "Nível de Magia",
		"desc": "Sobe 1 nível de uma magia ainda não maximizada.",
		"prices": [115, 115, 115, 115, 115, 115, 115, 115], "tiers": ["+1 nível"], "tier_label": "",
	},
]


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
	var label := String(c.get("tier_label", ""))
	if label == "":
		return val
	if label.contains("%s"):
		return label % val
	return label
