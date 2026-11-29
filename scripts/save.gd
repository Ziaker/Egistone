extends Node
## Progresso persistente: moedas, recorde e relíquias desbloqueadas.

var path := "user://save.json"
var coins := 0
var best := 0
var unlocked: Array = []


func _ready() -> void:
	coins = Data.STARTING_COINS
	unlocked = Data.STARTING_RELICS.duplicate()
	if "--fresh" in OS.get_cmdline_user_args():
		path = "user://test_save.json"
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	load_data()


func load_data() -> void:
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		coins = int(d.get("coins", coins))
		best = int(d.get("best", best))
		var u = d.get("unlocked", unlocked)
		if u is Array:
			unlocked = u


func save_data() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"coins": coins, "best": best, "unlocked": unlocked}))


## Gira o altar: cobra moedas, sorteia raridade e desbloqueia uma relíquia ainda bloqueada.
func spin_altar(rng: RandomNumberGenerator) -> Dictionary:
	if coins < Data.ALTAR_COST:
		return {"ok": false}
	coins -= Data.ALTAR_COST
	var rarity := Data.roll_rarity(rng)
	var locked := []
	for r in Data.RELICS:
		if r.rarity == rarity and not (r.id in unlocked):
			locked.append(r.id)
	var res := {"ok": true, "rarity": rarity, "repeat": false, "id": ""}
	if locked.is_empty():
		coins += Data.ALTAR_REFUND
		res["repeat"] = true
	else:
		var id: String = locked[rng.randi_range(0, locked.size() - 1)]
		unlocked.append(id)
		res["id"] = id
	save_data()
	return res
