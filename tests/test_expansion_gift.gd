extends SceneTree

var save
var passes := 0
var fails := 0
func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)
func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()
func _load_dict(d: Dictionary) -> void:
	save.write_atomic(save.path, JSON.stringify(d))
	save._reset_fields()
	save.load_data()
func _run() -> void:
	await process_frame
	save = root.get_node("Save")

	# new profile owns nothing
	save.reset_progress()
	save.coins = 0
	check(save.expansion == false, "new profile: no expansion")
	check(save.modifier_coin("troca") == 0, "new profile: troca 0")
	check(save.modifier_coin("escolha") == 0, "new profile: escolha 0")
	check(save.modifier_coin("acrescimo") == 0, "new profile: acrescimo 0")

	# grant pays 1 of each coin and 1000 gold on top of existing coins
	save.coins = 250
	save.stats["gold_spent"] = 40
	var gt0: int = save.stat("gold_total")
	check(save.grant_expansion() == true, "grant returns true")
	check(save.expansion == true, "grant sets expansion")
	check(save.coins == 1250, "grant adds 1000 gold on top of 250")
	check(save.modifier_coin("troca") == 1, "grant gives troca 1")
	check(save.modifier_coin("escolha") == 1, "grant gives escolha 1")
	check(save.modifier_coin("acrescimo") == 1, "grant gives acrescimo 1")
	check(save.stat("gold_total") == gt0 + 1000, "gold_total +1000")
	check(save.stat("gold_spent") == 40, "gold_spent untouched")

	# second grant is refused and changes nothing
	check(save.grant_expansion() == false, "second grant returns false")
	check(save.coins == 1250, "second grant keeps coins")
	check(save.stat("gold_total") == gt0 + 1000, "second grant keeps gold_total")
	check(save.modifier_coin("troca") == 1, "second grant keeps troca 1")
	check(save.modifier_coin("escolha") == 1, "second grant keeps escolha 1")
	check(save.modifier_coin("acrescimo") == 1, "second grant keeps acrescimo 1")

	# coins already held are added to
	save.reset_progress()
	save.coins = 0
	save.modifier_coins = {"troca": 2}
	check(save.grant_expansion() == true, "grant with held coins returns true")
	check(save.modifier_coin("troca") == 3, "held troca 2 -> 3")
	check(save.modifier_coin("escolha") == 1, "held coins: escolha 1")
	check(save.modifier_coin("acrescimo") == 1, "held coins: acrescimo 1")
	check(save.coins == 1000, "held coins: still +1000 gold")

	# works during the first lesson (gold gift must not be lost)
	save.reset_progress()
	save.coins = 0
	var lesson_node := Node.new()
	save.lesson = lesson_node
	check(save.grant_expansion() == true, "grant during first lesson returns true")
	check(save.coins == 1000, "first lesson: gift gold not lost")
	check(save.stat("gold_total") == 0, "first lesson: stat_add skipped (existing behaviour)")
	check(save.modifier_coin("troca") == 1, "first lesson: troca 1")
	check(save.modifier_coin("escolha") == 1, "first lesson: escolha 1")
	check(save.modifier_coin("acrescimo") == 1, "first lesson: acrescimo 1")
	save.lesson = null
	lesson_node.free()

	# save + reset + load keeps everything, grant after loading is refused
	save.reset_progress()
	save.coins = 0
	check(save.grant_expansion() == true, "grant outside lesson returns true")
	save.save_data()
	save._reset_fields()
	check(save.expansion == false, "reset fields clears expansion")
	check(save.modifier_coins.is_empty(), "reset fields clears modifier coins")
	save.load_data()
	check(save.expansion == true, "load keeps expansion")
	check(save.modifier_coin("troca") == 1, "load keeps troca 1")
	check(save.modifier_coin("escolha") == 1, "load keeps escolha 1")
	check(save.modifier_coin("acrescimo") == 1, "load keeps acrescimo 1")
	check(save.coins == 1000, "load keeps 1000 gold")
	check(save.stat("gold_total") == 1000, "load keeps gold_total 1000")
	check(save.grant_expansion() == false, "grant after load refused")
	check(save.coins == 1000, "refused grant keeps 1000 gold")
	check(save.modifier_coin("troca") == 1, "refused grant keeps troca 1")

	# old profile without the new keys
	_load_dict({"version": 4, "coins": 10, "runs": 1})
	check(save.expansion == false, "old profile: no expansion")
	check(save.modifier_coins.is_empty(), "old profile: empty modifier coins")
	check(save.coins == 10, "old profile: keeps coins")

	# damaged values are ignored
	_load_dict({"version": 4, "coins": 10, "expansion": "yes", "modifier_coins": "x"})
	check(save.expansion == false, "damaged expansion ignored")
	check(save.modifier_coins.is_empty(), "damaged modifier_coins ignored")
	_load_dict({"version": 4, "coins": 10, "expansion": true, "modifier_coins": {"troca": -3, "escolha": "abc", "zzz": 5, "acrescimo": 2}})
	check(save.expansion == true, "valid expansion loaded")
	check(save.modifier_coins.size() == 1, "only known positive ids kept")
	check(save.modifier_coin("acrescimo") == 2, "acrescimo 2 kept")
	check(save.modifier_coin("troca") == 0, "negative troca dropped")
	check(save.modifier_coin("escolha") == 0, "text escolha dropped")
	check(not save.modifier_coins.has("zzz"), "unknown id zzz dropped")

	# reset_progress clears both
	save.reset_progress()
	save.coins = 0
	save.grant_expansion()
	check(save.expansion == true, "before reset: owns expansion")
	check(save.modifier_coin("troca") == 1, "before reset: has troca 1")
	save.reset_progress()
	check(save.expansion == false, "reset_progress clears expansion")
	check(save.modifier_coin("troca") == 0, "reset_progress clears troca")
	check(save.modifier_coin("escolha") == 0, "reset_progress clears escolha")
	check(save.modifier_coin("acrescimo") == 0, "reset_progress clears acrescimo")
	check(save.modifier_coins.is_empty(), "reset_progress empties modifier_coins")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
