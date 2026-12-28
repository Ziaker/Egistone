extends RefCounted
## The rewarded ads of a run (GDD §4.1 and §10): one continue in Endless, offered before the run is paid, and the gold of the
## run once more on the final poster. Optional, never timed. Static helpers over game_3d; the Journey uses watch() too.

const RunState = preload("res://scripts/run_state.gd")

const TOP_AT := Rect2(96, 1004, 528, 112)        # the buttons of a lost stage (approved, 2026-12-22)
const LEFT_AT := Rect2(18, 1140, 336, 100)
const RIGHT_AT := Rect2(366, 1140, 336, 100)
const ALONE_AT := Rect2(192, 1140, 336, 100)


## The only door to an ad: the reward is paid when it was watched to the end, and only if the run is still on screen.
static func watch(game: Node, on_reward: Callable) -> void:
	Ads.show_rewarded(func() -> void:
		if is_instance_valid(game) and game.is_inside_tree() and on_reward.is_valid():
			on_reward.call())


# ---------------- one continue per run ----------------

static func can_continue(game) -> bool:
	return game.stage.is_empty() and not game.daily and not game.ad_continue_used


## The stack fell and the run is not over yet: nothing is paid or recorded until the player gives up or falls again. The run is
## saved as it stands, so an app closed here comes back to this same choice.
static func offer(game) -> void:
	game.game_over = true
	game.continue_offer = true
	Engine.time_scale = 1.0
	game.spells.cancel_ankh()
	game._update_ankh_overlay()
	game._drop_aim()
	game.board.running = false
	game._portrait_trigger_emotion("defeat", 0.0, true)
	if not game.probe_lock:
		Save.save_run(RunState.serialize(game))
	game._clear_boss_notice()
	Settings.set_playing(false)
	game._impact(4, 0.6)
	_show_offer(game)


## A run closed on the offer opens on it again (called at the end of game_3d._ready).
static func reopen(game) -> void:
	game.game_over = true
	Settings.set_playing(false)
	var open := func() -> void:
		if is_instance_valid(game):
			game.skip_intro()
			_show_offer(game)
	open.call_deferred()


static func _show_offer(game) -> void:
	game._open_results()
	game._clear_ach_toasts()
	var from: int = Data.phase_start_points(game.phase)
	var to: int = Data.phase_start_points(game.phase + 1)
	var poster = game._poster("lost", {"title": game.tr("CONTINUE_TITLE"),
		"goal": game.tr("CONTINUE_WHERE") % [game._roman(game.phase), StoneUi.group(game.score)],
		"progress": float(game.score - from) / float(maxi(1, to - from)),
		"progress_text": game.tr("CONTINUE_NEXT") % [StoneUi.group(maxi(0, to - game.score)), game._roman(game.phase + 1)],
		"note": game.tr("CONTINUE_NOTE") % [(preload("res://scripts/modes/card_effects.gd").VAULT_ROWS if (not can_continue(game)) and game.cards.can_vault() else Board.REVIVE_ROWS), int(Board.REVIVE_STOP)]})
	var ad_button: bool = can_continue(game)
	var vault_button: bool = game.cards.can_vault()
	if ad_button:
		game._result_button(poster, game.tr("CONTINUE_AD"), "gold", 36, TOP_AT, func() -> void: watch(game, game._stage_continue))
	if vault_button:
		game._result_button(poster, game.tr("VAULT_PAY") % preload("res://scripts/modes/card_effects.gd").VAULT_COST, "emerald", 28 if ad_button else 36, LEFT_AT if ad_button else TOP_AT, game._vault_continue)
	game._result_button(poster, game.tr("CONTINUE_GIVE_UP"), "sand", 34, RIGHT_AT if ad_button and vault_button else ALONE_AT, func() -> void: _give_up(game))


static func _give_up(game) -> void:
	if not game.continue_offer or Ads.busy:
		return
	game.continue_offer = false
	game._close_results()
	game._free_run_over()


# ---------------- the gold once more ----------------

static func can_double(game) -> bool:
	return game.stage.is_empty() and not game.daily and game.run_gold > 0 and not game.gold_doubled


## The final poster with the offer: the same three buttons, in the same places, as a lost stage.
static func over_buttons(game, poster) -> void:
	game._result_button(poster, game.tr("DOUBLE_GOLD_AD"), "gold", 36, TOP_AT, func() -> void:
		watch(game, func() -> void: _double(game, poster)))
	game.results.get_child(-1).name = "DoubleGold"
	game._result_button(poster, game.tr("OVER_AGAIN"), "lapis", 34, LEFT_AT, func() -> void: game.play_again.emit(game.god_id, game.daily))
	game._result_button(poster, game.tr("OVER_MENU"), "sand", 34, RIGHT_AT, func() -> void: game.back_to_menu.emit())


static func _double(game, poster) -> void:
	if not can_double(game):
		return
	game.gold_doubled = true
	var b: Node = game.results.get_node_or_null("DoubleGold")
	if b != null:
		b.queue_free()
	Save.add_gold(game.run_gold)
	game.run_gold *= 2
	Save.save_data()
	Achievements.check()
	Settings.haptic(40, 0.5)
	poster.climb(poster.d.stats.size() - 1, game.run_gold)
