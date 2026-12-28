extends RefCounted
## Rules of the run's rewards: the ribbon of relics and spell upgrades, the fair ribbon and the single reward screen.
## Pure rules (no view); scripts/ui/reward_ribbon.gd and scripts/ui/reward_board.gd listen to the signals and read the state.

const REWARD_TIME := 8.0
const FAIR_TIME := 15.0
const DRAWN_TIME := 1.5          # s each drawn card stays on screen
const GAP := 0.45                # s between two ribbons
const LUCK_SALT := 90173

signal ribbon(kind: String)      # "reward" or "fair" comes in
signal grew(count: int)          # another reward joined the ribbon that is up
signal drawn(prizes: Array)      # time over: [{"kind", "id"}], already applied
signal gone(kind: String)        # the ribbon leaves
signal added(item: Dictionary)   # a reward joined the queue (the view announces it on the board)

var game
var items: Array = []            # {"kind": "relic"|"spell", "n": int, "ids": Array of String, "cursed": String}
var showing := ""                # "", "reward", "drawn", "fair"
var left := 0.0
var prizes: Array = []
var luck := RandomNumberGenerator.new()
var _gap := 0.0
var arriving := 0.0              # s until the notice reaches the ribbon
var announced := false           # the next reward ribbon was announced on the board
var early := false               # the ribbon came in during the phase banner


func setup(p_game) -> void:
	game = p_game
	items = []
	showing = ""
	left = 0.0
	prizes = []
	_gap = 0.0
	arriving = 0.0
	announced = false
	early = false
	luck.seed = hash([game.board_seed, LUCK_SALT])


## Length of the current clock.
func total() -> float:
	match showing:
		"reward":
			return REWARD_TIME
		"fair":
			return FAIR_TIME
		"drawn":
			return DRAWN_TIME * float(prizes.size())
	return 0.0


## Something is due or on screen: items, a ribbon, a gap, or a stop waiting in the run.
func busy() -> bool:
	if not items.is_empty() or showing != "" or _gap > 0.0:
		return true
	return game.relic_offers_pending > 0 or game.upgrade_due or game.shop_pending


## Appends a reward; a reward that joins the ribbon that is up restarts its clock.
func add(item: Dictionary) -> void:
	items.append(item)
	if showing == "reward":
		left = REWARD_TIME
		emit_signal("grew", items.size())
	emit_signal("added", item)


## The view announced the next reward on the board: the ribbon waits `s` s for the notice and may come in under the phase banner.
func announce(s: float) -> void:
	if showing == "reward":
		return
	arriving = maxf(arriving, s)
	announced = true


func _could_tap() -> bool:
	if game.counting or game.intro_active:
		return false
	if game.spells.aiming_spell != "" or game.spells.ankh_phase != "":
		return false
	if game.rhythm_game != null or not game.shop.ink_choice.is_empty():
		return false
	return true


## Called every frame by game_3d: starts the next ribbon (rewards first, then the fair), counts, ends.
func tick(dt: float) -> void:
	arriving = maxf(0.0, arriving - dt)
	if not _could_tap():
		return
	match showing:
		"reward":
			if early:
				if game.phase_hold > 0.0 or game.phase_banner_due:
					return
				early = false
			if game.boss_notice != null:
				return
			left = maxf(0.0, left - dt)
			if left <= 0.0:
				_draw_all()
			return
		"drawn":
			left = maxf(0.0, left - dt)
			if left <= 0.0:
				showing = ""
				_gap = GAP
				emit_signal("gone", "reward")
			return
		"fair":
			left = maxf(0.0, left - dt)
			if left <= 0.0:
				showing = ""
				_gap = GAP
				game.shop_pending = false   # 15 s without a tap: the visit is lost
				emit_signal("gone", "fair")
			return
	if _gap > 0.0:
		_gap = maxf(0.0, _gap - dt)
		if _gap > 0.0:
			return
	if arriving > 0.0:
		return
	if game.phase_hold > 0.0 or game.phase_banner_due:
		if not (announced and not items.is_empty()):
			return
	if not items.is_empty():
		prizes = []
		showing = "reward"
		left = REWARD_TIME
		early = game.phase_hold > 0.0 or game.phase_banner_due or game.boss_notice != null
		announced = false
		emit_signal("ribbon", "reward")
		return
	if not game.shop_pending:
		return
	if not game.shop.visit.is_empty():
		game._open_shop()   # the app was closed inside the fair: open it at once, without a ribbon
		return
	if not game.shop.any_offer():
		game.shop_pending = false
		return
	prizes = []
	showing = "fair"
	left = FAIR_TIME
	emit_signal("ribbon", "fair")


## The boss cutscene opens: the ribbon leaves and comes in again, in the fight's size, after the cutscene; the items stay.
func reset_for_boss() -> void:
	showing = ""
	left = 0.0
	prizes = []
	_gap = GAP
	early = false
	emit_signal("gone", "reward")


## The player tapped the ribbon: opens the single reward screen or the fair. Returns whether it opened.
func tap() -> bool:
	if showing != "reward" and showing != "fair":
		return false
	if not _could_tap() or game.paused or game.game_over or game.choosing_upgrade:
		return false
	if showing == "reward":
		game._open_rewards()
		return true
	showing = ""
	_gap = GAP
	emit_signal("gone", "fair")
	game._open_shop()
	return true


func options(row: int) -> Array:
	if row < 0 or row >= items.size():
		return []
	return _options_of(items[row])


func _options_of(item: Dictionary) -> Array:
	var out: Array = []
	for id in item.get("ids", []):
		out.append(String(id))
	var cursed := String(item.get("cursed", ""))
	if cursed != "":
		out.append(cursed)
	return out


## Given what is picked in the OTHER rows.
func can_take(row: int, id: String, picks: Array) -> bool:
	if row < 0 or row >= items.size():
		return false
	return _can_take_item(items[row], row, id, picks)


func _can_take_item(item: Dictionary, row: int, id: String, picks: Array) -> bool:
	if not _options_of(item).has(id):
		return false
	var kind := String(item.get("kind", ""))
	if kind == "spell":
		var used_spell := 0
		for j in picks.size():
			if j != row and String(picks[j]) == id:
				used_spell += 1
		return game.spells.get_level(id) + used_spell < int(Data.spell_def(id).max_level)
	if kind == "relic":
		if not game._relic_usable(id):
			return false
		var r: Dictionary = Data.relic(id)
		var used := 0
		for j in picks.size():
			if j != row and String(picks[j]) == id:
				used += 1
		var owned: int = game.relics.count(id)
		var cap := int(r.get("max_copies", 0))
		if cap > 0 and owned + used >= cap:
			return false
		if not bool(r.get("stack", false)) and (owned > 0 or used > 0):
			return false
		return true
	return false


## Current level + times id is picked in the rows BEFORE this one.
func spell_level(row: int, id: String, picks: Array) -> int:
	var lv: int = game.spells.get_level(id)
	for j in maxi(0, mini(row, picks.size())):
		if String(picks[j]) == id:
			lv += 1
	return lv


func row_open(row: int, picks: Array) -> bool:
	for id in options(row):
		if can_take(row, String(id), picks):
			return true
	return false


## Applies row by row in order (skips "" and what cannot be taken any more), empties items and closes the ribbon.
func take_all(picks: Array) -> void:
	var rows := items.duplicate()
	items = []
	showing = ""
	_gap = GAP
	for i in rows.size():
		var id := String(picks[i]) if i < picks.size() else ""
		if id == "":
			continue
		var item: Dictionary = rows[i]
		if not _can_take_item(item, i, id, []):
			continue
		_apply(item, id)
	emit_signal("gone", "reward")


func _apply(item: Dictionary, id: String) -> void:
	if String(item.get("kind", "")) == "spell":
		game._take_spell(id)
	else:
		game._take_relic(id)


## Time over: one random normal card (never the cursed one) per row, applied at once; the ribbon shows them.
func _draw_all() -> void:
	var rows := items
	items = []
	var won: Array = []
	for item in rows:
		var d: Dictionary = item
		var choices: Array = []
		for id in d.get("ids", []):
			var sid := String(id)
			if _can_take_item(d, 0, sid, []):
				choices.append(sid)
		if choices.is_empty():
			continue
		var pick: String = String(choices[luck.randi_range(0, choices.size() - 1)])
		_apply(d, pick)
		var lv := 0
		if String(d.get("kind", "")) == "spell":
			lv = game.spells.get_level(pick)
		won.append({"kind": String(d.get("kind", "")), "id": pick, "lv": lv})
	if won.is_empty():
		prizes = []
		showing = ""
		_gap = GAP
		emit_signal("gone", "reward")
		return
	prizes = won
	showing = "drawn"
	left = DRAWN_TIME * float(prizes.size())
	emit_signal("drawn", prizes)


func to_dict() -> Dictionary:
	return {"items": items.duplicate(true), "luck": [str(luck.seed), str(luck.state)]}


func from_dict(d: Dictionary) -> void:
	items = []
	showing = ""
	left = 0.0
	prizes = []
	_gap = 0.0
	arriving = 0.0
	announced = false
	early = false
	if d.is_empty():
		return
	for raw in d.get("items", []):
		if not (raw is Dictionary):
			continue
		var kind := String(raw.get("kind", ""))
		if kind != "relic" and kind != "spell":
			continue
		var ids: Array = []
		for id in raw.get("ids", []):
			var sid := String(id)
			if kind == "relic":
				if Data.relic(sid).is_empty():
					continue
			elif not (sid in game.spells.order):
				continue
			ids.append(sid)
		if ids.is_empty():
			continue
		var cursed := ""
		if kind == "relic":
			var c := String(raw.get("cursed", ""))
			if c != "" and not Data.relic(c).is_empty():
				cursed = c
		items.append({"kind": kind, "n": int(raw.get("n", 0)), "ids": ids, "cursed": cursed})
	var pair = d.get("luck", [])
	if pair is Array and pair.size() >= 2:
		luck.seed = String(pair[0]).to_int()
		luck.state = String(pair[1]).to_int()
