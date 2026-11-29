extends Node
## Definições estáticas: símbolos, deuses e relíquias.

var SYMBOL_NAMES := ["Sol de Rá", "Pirâmide", "Escaravelho", "Ankh", "Olho de Hórus", "Lótus"]
var SYMBOL_COLORS := [
	Color("d9452f"), # vermelho
	Color("e3b23c"), # dourado
	Color("3d9a4b"), # verde
	Color("2db3ab"), # turquesa
	Color("2f5fc8"), # azul lápis-lazúli
	Color("8e4fc2"), # roxo
]

var GODS := [
	{"id": "ra", "name": "Rá", "title": "Deus do Sol", "color": Color("e8892e"),
		"power": "Fúria Solar", "power_desc": "Destrói todos os blocos do símbolo mais comum.",
		"passive": "+15% de pontos."},
	{"id": "isis", "name": "Ísis", "title": "Senhora da Magia", "color": Color("4fa3e0"),
		"power": "Transmutação", "power_desc": "Transforma o símbolo mais raro no mais comum.",
		"passive": "Chains carregam +50% de poder."},
	{"id": "anubis", "name": "Anúbis", "title": "Guardião do Duat", "color": Color("8a6bd1"),
		"power": "Julgamento", "power_desc": "Destrói as 3 fileiras mais altas e congela a subida por 6 s.",
		"passive": "A pilha sobe 10% mais devagar."},
]

var RARITY_NAMES := {"common": "Comum", "rare": "Rara", "legendary": "Lendária"}
var RARITY_COLORS := {"common": Color("c9b48a"), "rare": Color("4fa3e0"), "legendary": Color("f0b429")}
var RARITY_WEIGHTS := {"common": 60, "rare": 30, "legendary": 10}

var RELICS := [
	{"id": "pena_maat", "name": "Pena de Maat", "rarity": "common", "stack": true,
		"desc": "+20% de pontos.", "mods": {"score_mult": 0.2}},
	{"id": "ampulheta", "name": "Ampulheta de Areia", "rarity": "common", "stack": true,
		"desc": "A pilha sobe 10% mais devagar.", "mods": {"rise_mult": 0.9}},
	{"id": "sandalias", "name": "Sandálias de Papiro", "rarity": "common", "stack": true,
		"desc": "+30% no bônus de combo (4+ blocos).", "mods": {"combo_mult": 0.3}},
	{"id": "pilar_djed", "name": "Pilar Djed", "rarity": "common", "stack": true,
		"desc": "O poder do deus carrega 25% mais rápido.", "mods": {"power_mult": 0.25}},
	{"id": "rolo_papiro", "name": "Rolo de Papiro", "rarity": "common", "stack": true,
		"desc": "+25% no bônus de chain.", "mods": {"chain_mult": 0.25}},
	{"id": "lamparina", "name": "Lamparina de Óleo", "rarity": "common", "stack": true,
		"desc": "+1 moeda a cada chain.", "mods": {"coin_chain": 1}},
	{"id": "bracelete", "name": "Bracelete de Cobre", "rarity": "common", "stack": true,
		"desc": "+20% de moedas no fim da partida.", "mods": {"coin_mult": 0.2}},
	{"id": "escaravelho_ouro", "name": "Escaravelho de Ouro", "rarity": "rare", "stack": true,
		"desc": "+50% de moedas no fim da partida.", "mods": {"coin_mult": 0.5}},
	{"id": "cetro_was", "name": "Cetro Was", "rarity": "rare", "stack": true,
		"desc": "+60% no bônus de chain.", "mods": {"chain_mult": 0.6}},
	{"id": "colar_lapis", "name": "Colar de Lápis-lazúli", "rarity": "rare", "stack": true,
		"desc": "Carrega 50% do poder na hora.", "mods": {"power_now": 50}},
	{"id": "coracao_pesado", "name": "Coração Pesado", "rarity": "legendary", "stack": false,
		"desc": "Uma vez por partida, salva você quando a pilha estoura.", "mods": {"free_retry": 1}},
	{"id": "coroa_dupla", "name": "Coroa Dupla", "rarity": "legendary", "stack": false,
		"desc": "O poder do deus age duas vezes.", "mods": {"double_power": true}},
]

var STARTING_RELICS := ["pena_maat", "ampulheta", "sandalias", "pilar_djed", "rolo_papiro"]
const ALTAR_COST := 40
const ALTAR_REFUND := 15
const STARTING_COINS := 80

## Itens que caem do céu: 3 por deus, todos agem no tabuleiro.
var ITEMS := {
	"ra": [
		{"id": "raio_solar", "name": "Raio Solar", "desc": "Destrói a coluna tocada."},
		{"id": "disco_flamejante", "name": "Disco Flamejante", "desc": "Destrói a fileira tocada."},
		{"id": "chuva_fogo", "name": "Chuva de Fogo", "desc": "Destrói 6 blocos do topo."},
	],
	"isis": [
		{"id": "no_tyet", "name": "Nó de Tyet", "desc": "Vizinhos viram o símbolo tocado."},
		{"id": "agua_nilo", "name": "Água do Nilo", "desc": "Remove a fileira de cima."},
		{"id": "asas_isis", "name": "Asas de Ísis", "desc": "Nivela a pilha."},
	],
	"anubis": [
		{"id": "mangual", "name": "Mangual", "desc": "Destrói 3x3 no ponto tocado."},
		{"id": "balanca_maat", "name": "Balança de Maat", "desc": "Destrói a coluna mais alta."},
		{"id": "jarro_canopico", "name": "Jarro Canópico", "desc": "Suga o símbolo mais comum do topo."},
	],
}
const ITEM_MIN_TIME := 25.0
const ITEM_MAX_TIME := 40.0
const FIRST_LEVEL_SCORE := 500.0
const LEVEL_SCORE_GROWTH := 1.5


func item(id: String) -> Dictionary:
	for g in ITEMS:
		for it in ITEMS[g]:
			if it.id == id:
				return it
	return {}


func relic(id: String) -> Dictionary:
	for r in RELICS:
		if r.id == id:
			return r
	return {}


func god(id: String) -> Dictionary:
	for g in GODS:
		if g.id == id:
			return g
	return GODS[0]


func roll_rarity(rng: RandomNumberGenerator) -> String:
	var total := 0
	for k in RARITY_WEIGHTS:
		total += RARITY_WEIGHTS[k]
	var x := rng.randi_range(1, total)
	for k in RARITY_WEIGHTS:
		x -= RARITY_WEIGHTS[k]
		if x <= 0:
			return k
	return "common"


## Sorteia um id da lista, ponderado pela raridade de cada relíquia.
func weighted_pick(ids: Array, rng: RandomNumberGenerator) -> String:
	var total := 0
	for id in ids:
		total += RARITY_WEIGHTS[relic(id).rarity]
	var x := rng.randi_range(1, total)
	for id in ids:
		x -= RARITY_WEIGHTS[relic(id).rarity]
		if x <= 0:
			return id
	return ids[ids.size() - 1]
