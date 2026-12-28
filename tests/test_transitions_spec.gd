extends SceneTree
## Verifies every requirement in docs/decisions.md §23 (transitions, Altar 20k unlocks, 102 curiosities,
## history locking, infinite loading default, chosen audio files, countdown and UI screens).

const TransData = preload("res://scripts/transitions/trans_data.gd")
const FactsData = preload("res://scripts/transitions/facts_data.gd")

var fails := 0
var checks := 0


func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		printerr("FAIL: " + msg)
	else:
		print("OK: " + msg)


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	var menu_script = load("res://scripts/menu.gd")
	var host_script = load("res://scripts/transitions/transition_host.gd")
	var ctrl_script = load("res://scripts/transitions/loading_controls.gd")
	var card_script = load("res://scripts/transitions/curiosity_overlay.gd")
	var cd_script = load("res://scripts/ui/start_countdown.gd")

	# 1. Transition catalog & pricing
	ok(TransData.ALL.size() == 4, "4 transitions registered")
	ok(TransData.BASE_ID == "desert", "Travessia (desert) is base")
	ok(save.has_transition("desert"), "Travessia unlocked by default")
	for tid in ["grains", "marble", "suns"]:
		var td := TransData.by_id(tid)
		ok(int(td.cost) == 20000, tid + " costs 20,000 coins")
		ok(not save.has_transition(tid), tid + " locked initially")

	# 2. Chosen audio files exist and load
	for td in TransData.ALL:
		ok(ResourceLoader.exists(String(td.audio)), "audio exists: " + String(td.audio))
	ok(ResourceLoader.exists(TransData.COUNTDOWN_AUDIO), "countdown audio exists: " + TransData.COUNTDOWN_AUDIO)

	# 3. 102 curiosities (44 exact photos + 58 text-only)
	ok(FactsData.ALL.size() == 102, "102 curiosities total (got %d)" % FactsData.ALL.size())
	var with_ph := 0
	var bad_ph := 0
	var bad_meta := 0
	for e in FactsData.ALL:
		if String(e.pt_title) == "" or String(e.en_title) == "" or String(e.pt_body) == "" or String(e.en_body) == "" or (e.links as Array).is_empty():
			bad_meta += 1
		var pp := String(e.photo)
		if pp != "":
			with_ph += 1
			if not FileAccess.file_exists(pp):
				bad_ph += 1
	ok(with_ph == 44, "44 curiosities with exact photos (got %d)" % with_ph)
	ok(bad_ph == 0, "all 44 photo files exist on disk (missing %d)" % bad_ph)
	ok(bad_meta == 0, "all 102 curiosities have PT/EN text and source links (bad %d)" % bad_meta)
	var dup_ids: Array = []
	var seen_ids: Dictionary = {}
	for e in FactsData.ALL:
		var dup_id: String = String(e.id)
		if seen_ids.has(dup_id):
			if not dup_ids.has(dup_id):
				dup_ids.append(dup_id)
		else:
			seen_ids[dup_id] = true
	ok(dup_ids.is_empty(), "curiosity ids must be unique; duplicates: " + str(dup_ids))
	var bad_ids: Array = []
	for e in FactsData.ALL:
		var entry_id: String = String(e.id)
		if not entry_id.begins_with("eg_"):
			continue
		var num: int = entry_id.substr(3).to_int()
		if num < 46:
			continue
		var non_img_links: int = 0
		for l in (e.links as Array):
			if String(l.label) != "Imagem":
				non_img_links += 1
		if String(e.pt_body).length() > 245 or String(e.en_body).length() > 245 or non_img_links < 3:
			bad_ids.append(entry_id)
	ok(bad_ids.is_empty(), "eg_46+ entries need PT/EN body <= 245 chars and >= 3 non-Imagem links; bad ids: " + str(bad_ids))

	# 4. Buying, persistence & locked-curiosity hiding
	save.coins = 19999
	ok(not save.buy_transition("grains", 20000), "cannot buy with 19,999 coins")
	ok(not save.has_transition("grains"), "grains still locked after failed buy")
	var locked_fact := ""
	for e in FactsData.ALL:
		if String(e.owner) == "grains":
			locked_fact = String(e.id)
			break
	save.mark_curiosity_seen(locked_fact)
	save.mark_curiosity_seen("eg_01")
	var seen_now := FactsData.seen_unlocked()
	var ids_now: Array = []
	for s in seen_now:
		ids_now.append(String(s.id))
	ok("eg_01" in ids_now, "unlocked seen curiosity visible in history")
	ok(not (locked_fact in ids_now), "locked-transition curiosity hidden in history")

	save.coins = 25000
	ok(save.buy_transition("grains", 20000), "can buy grains with 25,000 coins")
	ok(save.coins == 5000, "exact 20,000 deducted (left %d)" % save.coins)
	ok(save.active_transition == "grains", "grains equipped on unlock")
	save.load_data()
	ok(save.has_transition("grains") and save.active_transition == "grains", "unlock & equip persisted")
	var seen_after := FactsData.seen_unlocked()
	var found_after := false
	for s in seen_after:
		if String(s.id) == locked_fact:
			found_after = true
	ok(found_after, "curiosity visible once its transition unlocks")

	# 5. Infinite loading defaults to false
	ok(bool(settings.get_value("infinite_loading")) == false, "infinite_loading defaults to false")

	# 6. Core UI & transition scripts instantiate cleanly
	ok(host_script != null, "TransitionHost compiled")
	ok(ctrl_script != null, "LoadingControls compiled")
	ok(card_script != null, "CuriosityOverlay compiled")
	ok(cd_script != null, "StartCountdown compiled")
	ok(menu_script != null, "Menu compiled")
	if host_script != null:
		var host = host_script.new()
		root.add_child(host)
		ok(host != null, "TransitionHost instantiated")
	if ctrl_script != null:
		var ctrl = ctrl_script.new()
		ctrl.setup("desert", Vector2(720, 1280))
		root.add_child(ctrl)
		ok(ctrl != null, "LoadingControls instantiated")
	if card_script != null:
		var card = card_script.new()
		card.setup(FactsData.by_id("eg_01"), "desert", true)
		root.add_child(card)
		ok(card != null, "CuriosityOverlay instantiated")
	if cd_script != null:
		var cd = cd_script.new()
		root.add_child(cd)
		ok(cd != null, "StartCountdown instantiated")
	if menu_script != null and menu_script.can_instantiate():
		var menu = menu_script.new()
		root.add_child(menu)
		for scr in ["title", "altar", "settings", "curiosities"]:
			var node = menu._build(scr)
			ok(node != null, "menu builds screen: " + scr)
			node.free()
	else:
		ok(false, "menu_script cannot instantiate")

	await process_frame
	print("RESULT: %d checks, %d fails" % [checks, fails])
	quit(1 if fails > 0 else 0)
