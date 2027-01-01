class_name Board
extends Control
## Board: a rising stack, swaps by dragging, matches, gravity, chains, combos, Apep's scales and red mummies.

## A tile transforms itself; nothing is drawn on top of it (docs/tile-effects-rule.md).
const FX_TIME := 0.45

signal blocks_cleared(count: int, chain_level: int, from_power: bool, center: Vector2, symbol: int)
signal cells_destroyed(count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool, center: Vector2)
signal chain_finished(chain_level: int)
## A move of the player made no match: a swap settled without one, or a whole drag (press to release) ended without one.
signal move_failed
signal topped_out
signal gold_cleared(count: int)
## Coin blocks left the board (detonated): their cells (Vector2i), for the payout VFX.
signal coins_cleared(cells: Array)
## Cards: blocks turned into coins; first match of `burst_first`; a shield tap spent.
signal coined(cells: Array)
signal first_burst(cell: Vector2i)
signal shield_used(cell: Vector2i)
## Apep's scales cracked back into normal tiles. `chain_level` is the chain that cracked them.
signal scales_cracked(count: int, chain_level: int)
## A tap on Apep's rock: `hits` so far; `broken` when it reached ROCK_HITS and left the board.
signal rock_hit(cell: Vector2i, hits: int, broken: bool)
## A tap on a red mummy: `hits` so far; `broken` when it reached MUMMY_HITS and left the board.
signal mummy_hit(cell: Vector2i, hits: int, broken: bool)
## Red mummies destroyed: `cells` (Vector2i) and `reason` ("match", "tap" or "power").
signal mummies_removed(cells: Array, reason: String)
## A red mummy swapped places with an orthogonal neighbour on its own cycle (no player move).
signal mummy_moved(from: Vector2i, to: Vector2i)
## A red mummy entered the last MUMMY_THROW seconds of its cycle and locked the orthogonal partner it
## is lashing with its bandages (the same partner it swaps with at MUMMY_CYCLE when still valid).
signal mummy_throw_started(cell: Vector2i, target: Vector2i)
## Negative sand block: worn by a player swap (moves 1..SAND_MOVES) and crumbled when the third swap ends, when a
## falling block lands on it, or when a power/spell destroys it. `reason`: "moves", "fall" or "power".
signal sand_worn(cell: Vector2i, moves: int)
signal sand_crumbled(cells: Array, reason: String)

## Negative seal block (universal: no figure, no symbol colour): broken by seal_hits taps; while one is on the board the
## player cannot cast any spell. `seal_hit` fires on every tap (broken on the last), `seal_broken` when it leaves the board.
signal seal_hit(cell: Vector2i, hits: int, broken: bool)
signal seal_broken(cells: Array, reason: String)
## Special ink block (universal: matches any symbol): every INK_PULSE s (one global clock) it paints its 8 neighbours.
## `ink_charging` fires in the last INK_CHARGE s; `ink_fired` at the pulse (origins, lateral cells, diagonal cells);
## `ink_painted` for each neighbour when it changes (laterals at once, diagonals INK_DIAG_DELAY later);
## `ink_cleared` when an ink block leaves the board ("match" or "power").
signal ink_charging(cells: Array)
signal ink_fired(origins: Array, lateral: Array, diagonal: Array)
signal ink_painted(cell: Vector2i, from_t: int, from_sp: String, to_t: int)
signal ink_cleared(cells: Array, reason: String)
## Negative metal block (heavy): `metal_crushed` when it falls onto the block below and destroys it (`victim` is that
## block; it just vanishes: no points, no tally); `metal_landed` when it comes to rest (`crushed` = it crushed a block in
## this fall); `metal_cleared` when a metal block leaves the board ("match" or "power").
signal metal_crushed(cell: Vector2i, victim: Dictionary)
signal metal_landed(cell: Vector2i, crushed: bool)
signal metal_cleared(cells: Array, reason: String)
## Special chameleon block (creator, 2026-12-22): `chameleon_changed` when a match it took part in made it another symbol
## (`made` = changes so far, 1..CHAMELEON_LIVES); `chameleon_tapped` when a tap spent it into a plain block; `chameleon_cleared`
## when it leaves the board ("match" or "power").
signal chameleon_changed(cell: Vector2i, from_t: int, to_t: int, made: int)
signal chameleon_tapped(cell: Vector2i, from_t: int, to_t: int)
signal chameleon_cleared(cells: Array, reason: String)
## Blocks of the Feira do Nilo cards (SHOP_SPS): `shop_matched` when a match takes one (the clear animation starts),
## `shop_cleared` when it leaves the board; `sp` says which one, `t` its symbol, `reason` "match" or "power".
signal shop_matched(cell: Vector2i, sp: String, t: int)
signal shop_cleared(cell: Vector2i, sp: String, t: int, reason: String)
## A special, negative or interaction block was destroyed, by any means (`sp`; "mummyblue" is a boss's mummy on fire): the
## lifetime counters of scripts/modes/run_tally.gd. A rock of Apep counts whether it was broken or cracked open.
signal special_gone(sp: String)
## Anubis spell 1: a wrapped block finished its 1.5 s bandaging animation and is now a walking mummy.
signal walker_ready(cell: Vector2i, white: bool)
## Daily modifier 9: the crimson linen closed and the block is a red mummy now.
signal mummy_wrapped(cell: Vector2i)
## Set spell 3: drums cleared by a match gave `points` extra; `cells` are their cells.
signal drums_matched(points: int, cells: Array)
## Anubis spell 1: a walking mummy starts one step (grid swap begins) while the rise is stopped.
signal walker_stepped(cell: Vector2i, white: bool)
## Boss curses (creator, 2026-12-21). `scorch_done`: a burning block became metal; `bind_refused`: the player pressed a
## block of the wrapped row; `bind_ended`: the linen let go of these cells; `doom_triggered`: the player's match called
## `count` red mummies; `doom_dropped`: `count` of them just entered from the sky.
signal scorch_done(cell: Vector2i)
signal bind_refused(cell: Vector2i)
signal bind_ended(cells: Array)
signal doom_triggered(count: int, center: Vector2)
signal doom_dropped(count: int)
## Curses of Ra. `zenith_fell`: the noon beam came down on `col` and turned `cells` to sand (empty = every marked stone got
## away); `sunrise_ended`: the stack rose one row (or the sun gave up, the top was taken); `eye_struck`: a move without a match
## under the open Eye turned this block into Apep's rock.
signal zenith_fell(col: int, cells: Array)
signal sunrise_ended(rose: bool)
signal eye_struck(cell: Vector2i)
## Curses of Set (GDD §8.4, creator 2026-12-24). The rules live here; the look listens to these and reads the block fields
## `weak`, `war_drum`, `war_drum_t`, `signal_t`, `order_lit`, `order_bonus`.
signal set_drumbeat_started(cell: Vector2i)
signal set_drum_beat(cell: Vector2i, cells: Array)
signal set_drum_ended(cell: Vector2i, reason: String)
signal set_signal_started(cell: Vector2i)
signal set_signal_safe(cell: Vector2i)
signal set_signal_skipped(cell: Vector2i)
signal set_signal_turned(cell: Vector2i)
signal set_mallet_started(col: int)
signal set_mallet_rise(col: int, step: int)
signal set_mallet_ended(col: int)
signal set_order_started(cells: Array)
signal set_order_lit(cell: Vector2i, order: int)
signal set_order_done(ok: bool, cells: Array, reason: String)
signal puppet_broken(cell: Vector2i, broken: Array)
signal puppet_matched(cell: Vector2i)
signal string_snapped(ends: Array, cells: Array)
signal horus_crossbar_started(cells: Array)
signal horus_crossbar_moved(cell: Vector2i, partner_from: Vector2i, partner_to: Vector2i)
signal horus_crossbar_cut(cells: Array, reason: String)
signal horus_string_yank_started(pairs: Array)
signal horus_string_yank_safe(cells: Array)
signal horus_string_yank_swapped(pair: Array)
signal horus_set_doll_started(cell: Vector2i, strings: int)
signal horus_set_doll_tapped(cell: Vector2i, strings: int)
signal horus_set_doll_shuffled(cells: Array)
signal horus_set_doll_dropped(cell: Vector2i, reason: String)
signal horus_snare_started(ends: Array, cells: Array)
signal horus_snare_snapped(ends: Array)
signal horus_snare_turned(cells: Array)


const COLS := 6
const ROWS := 12
const CELL := 80.0
const SWAP_TIME := 0.08
const CLEAR_TIME := 0.45
const CLEAR_STAGGER := 0.05
const FALL_STEP := 0.05
const HANG_TIME := 0.25          # a block hangs before falling (tunable)
const GRACE_TIME := 2.0
const REVIVE_ROWS := 4           # Heavy Heart and the continue: rows cleared from the top of the stack
const REVIVE_STOP := 3.0         # s the rise stays frozen after it
const MAX_STOP := 4.0
const DRAG_LEAN := 0.3           # how much the dragged block follows the finger (fraction of a cell)
const POP_TIME := 0.22           # squash & stretch when clearing (tunable)
const PUSH_TIME := 0.2           # smooth manual raise (tunable)
const CRACK_TIME := 0.5          # a scale breaking open
const ROCK_HITS := 10            # taps that break Apep's rock (creator, 2026-12-12: "10 toques por ora")
const MUMMY_HITS := 5            # taps that break a red mummy
const MUMMY_CYCLE := 4.0         # s: red mummy self-move cycle
const MUMMY_WARN := 2.0          # s: from here to MUMMY_CYCLE the mummy shakes as a warning
const MUMMY_THROW := 0.45        # s: last window before the self-swap in which it locks the partner
## Negative sand block: self-destructs after this many player swaps (and when a block falls on top of it).
const SAND_MOVES := 3

## Negative seal block: taps that break it (creator: "destruido tocando 6 vezes").
const SEAL_HITS := 6
## Special ink block (creator, 2026-12-21): one global 8 s clock paints the 8 neighbours of every ink block.
const INK_PULSE := 8.0
const INK_CHARGE := 0.4          # s: the ink blocks charge before the pulse (video: ~0.4 s)
const INK_DIAG_DELAY := 0.125    # s: diagonal neighbours change 3 frames (24 fps) after the lateral ones
## Negative metal block (creator, 2026-12-21): it hangs only 0.10 s before falling ("por ser um bloco pesado") and sinks
## through the block it crushes in 0.125 s (the squash of the approved Blender drop: 3 frames at 24 fps).
const METAL_HANG := 0.10
const METAL_CRUSH_TIME := 0.125
## Special chameleon block (creator, 2026-12-22): it changes symbol in its first 3 matches ("isso pode ocorrer mais duas vezes")
## and clears in the 4th. Changes made are counted in `hits`. A tap spends it: the plain block it becomes only matches after
## CHAMELEON_TAP_TIME, so the change is seen before the line goes. In the same way the new symbol of a match only counts after
## CHAMELEON_TURN_TIME (as long as the stones beside it take to clear): what the stone shows is always what it matches with.
const CHAMELEON_LIVES := 3
const CHAMELEON_TAP_TIME := 0.35
const CHAMELEON_TURN_TIME := CLEAR_TIME
## Orthogonal neighbours only: a red mummy never moves diagonally.
## Boss curses (creator, 2026-12-21): a burning block turns to metal after SCORCH_TIME; a wrapped row holds for BIND_TIME; the
## called mummies leave the sky DOOM_DELAY after the match (its blocks are gone by then), one per column at a time.
const SCORCH_TIME := 2.0
const BIND_TIME := 4.0
const DOOM_DELAY := 0.55
const FIRE_MUMMY_SPEED := 2.0    # blue mummies on fire move this many times faster than the red ones
const MUMMY_BURST_Y := 150.0   # px below the mouth of the well where the boss's comets burst
const ZENITH_TIME := 2.0         # s between the light on the column and the beam
const ZENITH_COUNT := 3          # the highest plain stones of the column, marked when the light comes
const SUNRISE_TIME := 1.5        # s of growing light before the stack rises
const SUNRISE_WAIT := 3.0        # s it waits for room at the top before it gives up
const EYE_TIME := 4.0
const EYE_ROCKS := 3             # rocks that one opening of the Eye can make
## Curses of Set (creator, 2026-12-24). A weakened block loses WEAK_STEP of its share of the match points per unit (never below 0).
const WEAK_BASE := 10.0
const WEAK_STEP := 0.15
const DRUM_BEATS := 3            # beats left of the war drum
const DRUM_EVERY := 4.0          # s of board time between beats
const SIGNAL_TIME := 3.0         # s each signal block waits for its tap
const ORDER_GAP := 0.6           # s between two blocks lighting up, constant
const ORDER_TIME := 6.0          # s to tap the three in order
const ORDER_COUNT := 3
const ORDER_BONUS := 200         # extra points of an order_bonus block cleared in a match
const MALLET_LIFTS := 2          # rises of the mallet's column
const MALLET_STEP := 0.5         # s between them
const CROSS_BAR_TIME := 5.0
const CROSS_TIME := CROSS_BAR_TIME
const STRING_YANK_TIME := 2.0
const YANK_TIME := STRING_YANK_TIME
const SET_DOLL_TIME := 3.0
const DOLL_TIME := SET_DOLL_TIME
const SET_DOLL_STRINGS := 3
const SNARE_STRING_TIME := 4.0
const SNARE_TIME := SNARE_STRING_TIME
const SNARE_BONUS := 200
const PUPPET_BONUS := 150
const PULL_BONUS := 0.5
const YANK_PAIRS := 2
const MUMMY_DIRS := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
## Anubis spell 1 (walking mummies). A chosen block is bandaged for WRAP_TIME (1.5 s) before becoming a mummy;
## after that the mummies only walk while the rise is stopped by the player's match (rise_pause > 0), marching
## several steps per stop (WALK_STEP seconds per cell, each step taking WALK_ANIM) to the nearest match/combo.
## Creator correction 2026-12-20: they must not stop after a single step; cadence fits 3 steps in a 0.4 s 4-match stop.
const WRAP_TIME := 1.5
const WALK_STEP := 0.15
const WALK_ANIM := 0.12
const WALK_FIRST := 0.05
## Walking mummies march for this long from the moment of ANY match (even a plain 3-match, which gives no rise stop) without
## freezing the rise (creator, 2026-12-21: "é pra se moverem durante o meio tempo de qualquer tipo de match").
const WALK_MATCH_WINDOW := 0.4
## Anubis spell 3 (Ankh): how many destroyed blocks the history keeps.
const HISTORY_MAX := 24
const RADIANT_RATE := 0.08
## Blocks of the shop cards. They match with their own symbol, swap and fall like a normal block.
const SHOP_SPS := ["eclipse", "vessel", "livingink"]
const SobekRules = preload("res://scripts/spells/sobek_rules.gd")

enum S { IDLE, SWAP, FALL, CLEAR }

var grid: Array = []
var next_row: Array = []
var next_seeds: Array = []
var types := 5
var rise_offset := 0.0
var push_active := false
var push_t := 0.0
var push_from := 0.0
var rise_speed := 10.0
var rise_mult := 1.0
var rise_pause := 0.0
var freeze_rise := false         # daily modifier 19: the stack never rises on its own (does not touch walk_active)
var rise_held := false           # the stack waits (a phase banner being read): no rise and no top-out clock
var freeze_mult := 1.0           # Still Water relic: combos and chains freeze the rise longer
var no_stop := false             # Restless Sands: combos and chains give no stop time
var rock_hits := ROCK_HITS       # taps that break Apep's rock (Mason's Chisel sets 6; the shop's Obsidian Chisel lowers it)
var mummy_hits := MUMMY_HITS     # taps that break a red mummy (Mason's Chisel sets 3; the shop's Obsidian Chisel lowers it)
var seal_hits := SEAL_HITS       # taps that break a seal block (Mason's Chisel sets 4)
var hang_time := HANG_TIME
var grace_time := GRACE_TIME
var running := true
var input_locked := false     # boss notice over: no new drag or swap until the cutscene
var over := false
var grace := 0.0
var chain := 1
## True while the clear being emitted was closed by the player's own swap (also on a chain-flagged line); never a natural cascade or a power.
var last_clear_from_move := false
## True while that clear is a further match of a drag that already had one: still the player's, but not a new move.
var last_clear_same_move := false
var _pending_move := false
var _pending_cols: Array = []
## A whole drag of one stone, from press to release, is ONE move, judged when the finger lets go.
var _pending_held := false       # the swaps that are settling include steps of the drag still held
var _pending_closed := false     # ... and swaps of a move that is over: they fail as soon as they settle without a match
var _pending_spent := false      # ... and only steps of a drag that already had its match: they cannot fail
var _drag_miss := false          # the held drag had a step that settled without a match
var _drag_matched := false       # the held drag had its match
var _drag_counted := false       # the held drag is already in move_serial
const PART_LOOK := -1             # parts of a row that are not a column (see _row_dice)
const PART_COIN := -2
const PART_RADIANT := -3
const PART_NO_LOTUS := -10         # -10 - column: what stands where the lotus is not in play yet
var row_seed := -1               # daily event: the rows come from this seed and their number alone
var row_no := 0                  # rows made so far
var drawn_rows: Array = []       # the last two of them, see _seeded_row
var _drag_stone = null           # the stone the finger grabbed: another one under the finger is another move
var rng := RandomNumberGenerator.new()
const INPUT_BUFFER := 0.12       # s: short tap buffer when grabbing a stone right before it finishes falling
var drag_active := false
var drag_cell := Vector2i(-1, -1)
var drag_px := 0.0
var drag_py := 0.0
var drag_start := Vector2.ZERO
var ink_clock := 0.0             # s since the first ink block landed (global for all ink blocks)
var _ink_charged := false
var _ink_pending: Array = []     # diagonal paints waiting: [{cell, to_t, delay}]
var _seal_tap_cell := Vector2i(-1, -1)   # tappable block pressed (seal, chameleon, drum, rock, mummy): a release without dragging counts as a tap
var _seal_tap_pos := Vector2.ZERO
var _seal_tap_moved := false
var _buf_active := false
var _buf_pos := Vector2.ZERO
var _buf_t := 0.0
## Up/down swaps are off: blocks only move left and right (creator, 2026-12-12). Kept for a character that may
## use them later; turn this on for that character.
var allow_vertical_swap := false
## Daily modifier 10: a block also trades places with the ones on its diagonals.
var allow_diagonal_swap := false
## Daily modifiers 13 / 14: the red mummies act this many times faster.
var mummy_speed := 1.0
## Moves the player made so far (the daily modifiers count one match per move).
var move_serial := 0
var radiant_enabled := false
var radiant_rate := RADIANT_RATE # chance of a radiant stone per row (Blessing of Ra doubles it)
## Coin block: one coin rises in the incoming row about every `coin_every` rows (0 = off). Decided when the
## row is generated, so the coin is already visible coming up from below before it enters the board.
var coin_every := 0
var next_coin_col := -1
var coin_gap := -1
## Cards: next real match bursts its colours; next tap breaks a stone, mummy or seal.
var burst_first := false
var shield_ready := false
## Shop blocks coming up in the incoming row (column -> sp), filled by `row_hook` when the row is generated, like the coin.
var next_specials := {}
var row_hook := Callable()
var rows_in := 0                 # rows that already entered from below
## Eclipse (shop card): the rise, the top-out grace and every block clock stand still; swaps, matches and falls go on.
var time_stop := false
var sobek: SobekRules = null
## Anubis spell 2 (linen wrap): while true the rise locks at the top and reaching it never tops out.
var top_wrap := false
## Set spell 2 (drumming): while true every match holds the rise 1.0 s more.
var drumming_active := false
## Anubis spell 3 (Ankh): recent destroyed blocks [{t, sp}], oldest first.
var destroyed_history: Array = []
## Seconds left of the walking-mummy window opened by a match; counts down from the moment of the match.
var walk_window := 0.0
## Restless Sands: the stop the relic took away. The stack keeps rising, but the walking mummies march for as long as that
## stop would have lasted (same amounts, cap and clock as rise_pause). Always 0 without the relic.
var walk_stop := 0.0
## Boss curse: the player's next match calls as many red mummies as the blocks it destroys.
var doom_armed := false
var doom_left := 0
var doom_t := 0.0
var zenith_col := -1             # column under the noon sun (-1 = none)
var zenith_t := 0.0
var sunrise_t := 0.0             # s of light left before the stack rises
var sunrise_wait := 0.0          # s it still waits for room at the top
var eye_left := 0.0              # s the Eye of Ra stays open
var eye_rocks := 0               # rocks it has already made
## Curses of Set: mallet, signal queue and order at work (rules here, look in the artist's script).
var mallet_col := -1
var mallet_left := 0
var mallet_t := 0.0
var mallet_rises := 0            # rises already made (debug and tests)
var signal_queue: Array = []     # blocks still to signal
var signal_cur := Vector2i(-1, -1)
var signal_t := 0.0              # s left of the current signal
var signal_block = null          # the block in box, in memory
var order_cells: Array = []
var order_blocks: Array = []
var order_stage := 0             # 0 none, 1 lighting, 2 tapping window
var order_t := 0.0
var order_lit_n := 0
var order_taps := 0
var last_match_weak_share := 0.0 # share of the last match's points taken by `weak`
var last_match_order_points := 0 # points added to the last match by `order_bonus`
var last_match_puppet_points := 0
var last_match_snare_points := 0
var last_match_pull_mult := 1.0
var pull_bonus_pending := false
var cross_a = null
var cross_b = null
var cross_t := 0.0
var yank_pairs: Array = []
var yank_t := 0.0
var doll_block = null
var doll_cell := Vector2i(-1, -1)
var doll_strings := 0
var doll_t := 0.0
var doll_taps := 0
var snare_a = null
var snare_b = null
var snare_mid: Array = []
var snare_t := 0.0
var taut_strings: Array = []
var cross_bar_a:
	get:
		return cross_a
	set(v):
		cross_a = v
var cross_bar_b:
	get:
		return cross_b
	set(v):
		cross_b = v
var cross_bar_t:
	get:
		return cross_t
	set(v):
		cross_t = v
var string_yank_t:
	get:
		return yank_t
	set(v):
		yank_t = v



func _init() -> void:
	sobek = SobekRules.new(self)
	custom_minimum_size = Vector2(COLS * CELL, ROWS * CELL)
	size = custom_minimum_size
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_empty_grid()
	move_failed.connect(_eye_judges)
	for c in COLS:
		next_row.append(c % types)
		next_seeds.append(c * 7919)


var _clear_causes := {}          # cell -> clear reason for sand blocks on removal ("match" / "power")


func _empty_grid() -> void:
	_clear_causes.clear()
	clear_set_state()
	clear_horus_state()
	sobek.reset()
	allow_vertical_swap = false
	allow_diagonal_swap = false
	ink_clock = 0.0
	_ink_charged = false
	_ink_pending.clear()
	grid.clear()
	for r in ROWS:
		var row := []
		row.resize(COLS)
		grid.append(row)


func new_block(t: int, seed_value: int = -1) -> Dictionary:
	if seed_value < 0:
		seed_value = rng.randi()
	return {"t": t, "s": S.IDLE, "timer": 0.0, "chain": false, "sx": 0.0, "sx0": 0.0,
		"fy": 0.0, "fall": 0.0, "sy": 0.0, "sy0": 0.0,
		"seed": seed_value, "pop": 0.0, "sp": "",
		"mode": "", "fx_t": 0.0, "fx_total": FX_TIME, "crack_t": 0.0, "hits": 0,
		"mummy_t": 0.0, "mummy_cause": "", "mummy_target": Vector2i(-1, -1), "throw_armed": false,
		"walk": 0, "walk_t": 0.0, "burn": false, "wrap_to": 0, "wrap_t": 0.0, "sw_dur": SWAP_TIME,
		"sand_moves": 0, "morph": 0.0, "metal_spent": false, "scorch": 0.0, "bound": 0.0, "fire": false, "lit": false,
		"drum": 0, "drum_lv": 0, "sky": false, "music": 0.0,
		"weak": 0, "war_drum": 0, "war_drum_t": 0.0, "signal_t": 0.0, "order_lit": 0, "order_bonus": 0,
		"puppet": 0, "puppet_lv": 0, "mimics": 0, "pulled": false, "doll": 0, "doll_taps": 0, "doll_t": 0.0,
		"cross_bar": 0, "yank": 0, "snare": 0, "scaly": 0, "coin": false}


## Starting stack with uneven heights, no ready-made matches and at least one possible move.
func setup(seed_value: int = -1, start_height: int = 6) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	_restart_stack(start_height)


## A new starting stack of the default height for the same run: a boss fight starts the stones over while the score,
## phase, cards, coins and spells stay (creator, 2026-12-28). The dice, row_seed and the rules of the daily rows are kept.
func restart_stack() -> void:
	_restart_stack(6)


func _restart_stack(start_height: int) -> void:
	row_no = 0
	over = false
	grace = 0.0
	chain = 1
	_clear_pending()
	_drag_miss = false
	_drag_matched = false
	_drag_counted = false
	last_clear_from_move = false
	last_clear_same_move = false
	walk_window = 0.0
	walk_stop = 0.0
	rise_offset = 0.0
	push_active = false
	push_t = 0.0
	push_from = 0.0
	drag_active = false
	drag_cell = Vector2i(-1, -1)
	_drag_stone = null
	_seal_tap_cell = Vector2i(-1, -1)
	_seal_tap_moved = false
	_buf_active = false
	_buf_t = 0.0
	for attempt in 12:
		_generate_stack(start_height)
		if has_productive_swap():
			return
	# Rare: keep the last generation even without an obvious swap.


func _generate_stack(start_height: int) -> void:
	_empty_grid()
	var max_h := start_height + 1
	for r in range(ROWS - 1, ROWS - 1 - max_h, -1):
		for c in COLS:
			grid[r][c] = new_block(_pick_type(r, c))
	for c in COLS:
		var h := rng.randi_range(start_height - 2, max_h)
		for r in range(0, ROWS - h):
			grid[r][c] = null
	coin_gap = -1
	start_drawn_rows()
	_new_next_row()


## Is there a horizontal swap that would make a match? Tests idle blocks without changing the final grid.
func has_productive_swap() -> bool:
	var hidden := _hide_arriving()
	var found := false
	for r in ROWS:
		for c in range(COLS - 1):
			if not _is_idle(r, c) or not _is_idle(r, c + 1):
				continue
			var a = grid[r][c]
			var b = grid[r][c + 1]
			if _heavy(a) or _heavy(b):
				continue
			grid[r][c] = b
			grid[r][c + 1] = a
			var ok := not find_matches().is_empty()
			grid[r][c] = a
			grid[r][c + 1] = b
			if ok:
				found = true
				break
		if found:
			break
	_restore_arriving(hidden)
	return found


func _type_at(r: int, c: int) -> int:
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return -1
	var b = grid[r][c]
	return -1 if b == null else b.t


func _pick_type(r: int, c: int) -> int:
	var t := 0
	for i in 40:
		t = rng.randi_range(0, types - 1)
		if c >= 2 and _type_at(r, c - 1) == t and _type_at(r, c - 2) == t:
			continue
		if _type_at(r + 1, c) == t and _type_at(r + 2, c) == t:
			continue
		break
	return t


## The dice of the row that comes up next: with `row_seed` (daily event) each part of it (a column, or PART_*) has its own,
## made from the number of the row, so nothing the player does to the board changes the rows of another player.
func _row_dice(part: int) -> RandomNumberGenerator:
	if row_seed < 0:
		return rng
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([row_seed, row_no, part])
	return dice


## Row of the daily event: only its number decides it, not the blocks the player left at the foot of the stack nor the phase.
## `drawn_rows` keeps the last two as they were drawn, each with the six symbols and as it is while the lotus is not in play.
func _seeded_row() -> Array:
	var full := []
	for c in COLS:
		var dice := _row_dice(c)
		var t := 0
		for i in 40:
			t = dice.randi_range(0, 5)
			if not (c >= 2 and full[c - 1] == t and full[c - 2] == t) and not (drawn_rows[0][0][c] == t and drawn_rows[1][0][c] == t):
				break
		full.append(t)
	var five := full.duplicate()
	for c in COLS:
		if five[c] < 5:
			continue
		var dice := _row_dice(PART_NO_LOTUS - c)
		for i in 40:
			var t := dice.randi_range(0, 4)
			five[c] = t
			var line: bool = drawn_rows[0][1][c] == t and drawn_rows[1][1][c] == t
			for from in range(maxi(0, c - 2), mini(c, COLS - 3) + 1):
				line = line or (five[from] == t and five[from + 1] == t and five[from + 2] == t)
			if not line:
				break
	drawn_rows = [[full, five], drawn_rows[0]]
	return (full if types > 5 else five).duplicate()


func _gen_next_row() -> Array:
	if row_seed >= 0:
		return _seeded_row()
	var row := []
	for c in COLS:
		var t := 0
		for i in 40:
			t = rng.randi_range(0, types - 1)
			if c >= 2 and row[c - 1] == t and row[c - 2] == t:
				continue
			if _type_at(ROWS - 1, c) == t and _type_at(ROWS - 2, c) == t:
				continue
			break
		row.append(t)
	return row


## The foot of the stack as the two rows before the next one: at the start, and in a run saved without them.
func start_drawn_rows() -> void:
	drawn_rows = []
	for r in [ROWS - 1, ROWS - 2]:
		var row := range(COLS).map(func(c): return _type_at(r, c))
		drawn_rows.append([row, row])


func _new_next_row() -> void:
	row_no += 1
	next_row = _gen_next_row()
	next_seeds.clear()
	var dice := _row_dice(PART_LOOK)
	for c in COLS:
		next_seeds.append(dice.randi())
	_roll_next_coin()
	next_specials.clear()
	if row_hook.is_valid():
		row_hook.call()


## Average gap of `coin_every` rows with a small jitter, so the coin does not tick like a metronome.
func _coin_gap_roll(dice: RandomNumberGenerator) -> int:
	return dice.randi_range(maxi(2, coin_every - 2), coin_every + 2)


func _roll_next_coin() -> void:
	next_coin_col = -1
	if coin_every <= 0:
		return
	var dice := _row_dice(PART_COIN)
	if coin_gap < 0:
		coin_gap = _coin_gap_roll(dice)
	coin_gap -= 1
	if coin_gap <= 0:
		next_coin_col = dice.randi_range(0, COLS - 1)
		coin_gap = _coin_gap_roll(dice)


func _process(delta: float) -> void:
	if running and not over:
		step(delta)
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.pop > 0.0:
				b.pop = maxf(0.0, b.pop - delta)
			if b != null and b.crack_t > 0.0:
				b.crack_t = maxf(0.0, b.crack_t - delta)
			if b != null and b.fx_t > 0.0:
				b.fx_t = maxf(0.0, b.fx_t - delta)
				if b.fx_t <= 0.0:
					b.mode = ""


func time_stopped() -> bool:
	return time_stop or not sobek.crocs.is_empty()


func step(delta: float) -> void:
	if over:
		return
	if not time_stopped() and not rise_held:
		_update_push(delta)
	_update_swaps(delta)
	_update_clears(delta)
	_update_gravity(delta)
	_update_input_buffer(delta)
	_resolve_wildcards()
	_start_matches()
	_resolve_pending_move()
	sobek.step(delta)
	if time_stopped():
		_update_chain_flags()
		_update_morphs(delta)   # a tapped chameleon is the player's own move: it goes on
		sobek._step_slow()
		return
	# Runs after _start_matches so newly matched blocks are already CLEAR (not candidates) and no stale
	# match makes every swap simulation look unsafe. It is called from step(), so paused boards (running=false
	# skip step in _process, and _update_mummies also guards running) do not advance or move.
	_update_mummies(delta)
	_update_walk_mummies(delta)
	_update_chain_flags()
	# After the chain flags: blocks painted by the ink keep `chain` until the next step's _start_matches reads it.
	_update_ink(delta)
	_update_morphs(delta)
	_update_curses(delta)
	_update_rise(delta)
	sobek._step_slow()


## Manual raise with slow in/out and a slight follow-through ("back" curve) before settling.
func _update_push(delta: float) -> void:
	if not push_active:
		return
	push_t += delta
	var k: float = clampf(push_t / PUSH_TIME, 0.0, 1.0)
	var m := k - 1.0
	var c1 := 1.2
	var c3 := c1 + 1.0
	var e := 1.0 + c3 * m * m * m + c1 * m * m
	rise_offset = push_from + CELL * e
	if rise_offset >= CELL and row_occupied(1) and not row_occupied(0):
		push_active = false   # the first stone meets the brim: the push stops there, instead of going through it and jumping back
		_shift_up()
		return
	if k >= 1.0:
		if row_occupied(0):
			push_active = false
			rise_offset = push_from
			return
		push_active = false
		_shift_up()


func _update_swaps(delta: float) -> void:
	var crumbled := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s != S.SWAP:
				continue
			b.timer -= delta
			if b.timer <= 0.0:
				b.s = S.IDLE
				b.sx = 0.0
				b.sy = 0.0
				b.sx0 = 0.0
				b.sy0 = 0.0
				b.sw_dur = SWAP_TIME
				# negative sand block: the third swap is its last — it crumbles as soon as the swap settles
				if b.sp == "sand" and int(b.get("sand_moves", 0)) >= SAND_MOVES:
					crumbled.append(Vector2i(c, r))
			else:
				var swd: float = maxf(0.001, float(b.get("sw_dur", SWAP_TIME)))
				b.sx = b.sx0 * (b.timer / swd)
				b.sy = b.sy0 * (b.timer / swd)
	for cell in crumbled:
		var sb = grid[cell.y][cell.x]
		if sb == null or sb.sp != "sand":
			continue
		_remember_destroyed(sb)
		grid[cell.y][cell.x] = null
		# blocks above drop into the gap and can chain, like after any cleared stone
		var rr: int = cell.y - 1
		while rr >= 0:
			var ab = grid[rr][cell.x]
			if ab == null or ab.s == S.CLEAR:
				break
			ab.chain = true
			rr -= 1
		sand_crumbled.emit([cell], "moves")


func _update_clears(delta: float) -> void:
	var removed := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.CLEAR:
				b.timer -= delta
				if b.timer <= 0.0:
					removed.append(Vector2i(c, r))
	var gold_count := 0
	var coin_cells := []
	var cracked := 0
	var mummies_out := {}
	var sand_out := {}
	var seal_out := []
	var ink_out := {}
	var metal_out := {}
	var cham_out := {}
	var shop_out := []
	for p in removed:
		var b = grid[p.y][p.x]
		_remember_destroyed(b)
		var clear_cause := String(_clear_causes.get(p, "power"))
		_clear_causes.erase(p)
		if b.sp == "mummy":
			var cause := String(b.get("mummy_cause", ""))
			if cause == "":
				cause = "power"
			if not mummies_out.has(cause):
				mummies_out[cause] = []
			mummies_out[cause].append(p)
		elif b.sp == "sand":
			if not sand_out.has(clear_cause):
				sand_out[clear_cause] = []
			sand_out[clear_cause].append(p)
		elif b.sp == "seal":
			seal_out.append(p)
		elif b.sp == "ink":
			if not ink_out.has(clear_cause):
				ink_out[clear_cause] = []
			ink_out[clear_cause].append(p)
		elif b.sp == "metal":
			if not metal_out.has(clear_cause):
				metal_out[clear_cause] = []
			metal_out[clear_cause].append(p)
		elif b.sp == "chameleon":
			if not cham_out.has(clear_cause):
				cham_out[clear_cause] = []
			cham_out[clear_cause].append(p)
		elif b.sp == "gold":
			gold_count += 1
		elif b.sp == "coin" or (b.sp == "wild" and bool(b.get("coin", false))):
			coin_cells.append(p)
		elif b.sp in SHOP_SPS:
			shop_out.append([p, b.sp, int(b.t), clear_cause])
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if q.x >= 0 and q.x < COLS and q.y >= 0 and q.y < ROWS:
				var nb = grid[q.y][q.x]
				if nb != null and nb.sp == "scale" and nb.s == S.IDLE and not removed.has(q):
					cracked += _crack(nb)
		grid[p.y][p.x] = null
	if gold_count > 0:
		gold_cleared.emit(gold_count)
	if not coin_cells.is_empty():
		coins_cleared.emit(coin_cells)
	if cracked > 0:
		scales_cracked.emit(cracked, chain)
	for cause in mummies_out:
		mummies_removed.emit(mummies_out[cause], cause)
	for cause in sand_out:
		sand_crumbled.emit(sand_out[cause], cause)
	if not seal_out.is_empty():
		seal_broken.emit(seal_out, "power")
	for cause in ink_out:
		ink_cleared.emit(ink_out[cause], cause)
	for cause in metal_out:
		metal_cleared.emit(metal_out[cause], cause)
	for cause in cham_out:
		chameleon_cleared.emit(cham_out[cause], cause)
	for rec in shop_out:
		shop_cleared.emit(rec[0], rec[1], rec[2], rec[3])
	# Blocks above a removed block can make a chain when they fall.
	for p in removed:
		var r: int = p.y - 1
		while r >= 0:
			var b = grid[r][p.x]
			if b == null or b.s == S.CLEAR:
				break
			b.chain = true
			r -= 1


func _update_gravity(delta: float) -> void:
	var crushed := []
	var metal_hits := []
	var metal_lands := []
	for r in range(ROWS - 2, -1, -1):
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s == S.SWAP or b.s == S.CLEAR:
				continue
			var below = grid[r + 1][c]
			var is_metal: bool = b.sp == "metal"
			if is_metal and b.s == S.FALL and below != null and below.s != S.FALL:
				if b.fy < 0.0:
					continue   # still dropping into this cell: it only hits what is below when it gets there
				if below.sp != "metal" and not bool(b.metal_spent):
					# Negative metal block: it crushes the ONE block right below and stops in its cell. Any block but another
					# metal block; also the block it was resting on when both fell together (creator, 2026-12-21).
					if below.s == S.SWAP or (below.s == S.IDLE and below.fy < 0.0):
						b.fall = 0.0
						continue
					if below.s == S.IDLE:
						metal_hits.append([Vector2i(c, r + 1), below])
						grid[r + 1][c] = null
						below = null
						b.metal_spent = true
						b.fall = FALL_STEP   # it sinks at once into the crushed cell (METAL_CRUSH_TIME)
			# Negative sand block: a block falling onto it crushes it; the falling block drops into the gap.
			if not is_metal and below != null and below.sp == "sand" and below.s == S.IDLE and b.s == S.FALL:
				crushed.append([Vector2i(c, r + 1), below])
				grid[r + 1][c] = null
				below = null
			var below_falling: bool = below != null and below.s == S.FALL
			if below == null or below_falling:
				if b.s != S.FALL:
					b.s = S.FALL
					if bool(b.get("sky", false)):
						b.fall = FALL_STEP
					else:
						# Starts hanging; if the one below is already falling, follow its rhythm.
						b.fall = below.fall if below_falling else (-METAL_HANG if is_metal else -hang_time)
					b.metal_spent = false
				b.fall += delta
				if is_metal and below_falling:
					b.fall = minf(b.fall, below.fall)
				if below == null and b.fall >= FALL_STEP:
					b.fall = 0.0 if is_metal and bool(b.metal_spent) else b.fall - FALL_STEP
					grid[r + 1][c] = b
					grid[r][c] = null
					b.fy = b.fy - CELL if (is_metal or bool(b.get("sky", false))) else -CELL
			elif b.s == S.FALL:
				b.s = S.IDLE
				b.fall = 0.0
				b.pop = POP_TIME * 0.5
				if is_metal:
					metal_lands.append([Vector2i(c, r), bool(b.metal_spent)])
					b.metal_spent = false
	if not crushed.is_empty():
		var cells := []
		for rec in crushed:
			var cell: Vector2i = rec[0]
			_remember_destroyed(rec[1])
			cells.append(cell)
			var rr: int = cell.y - 1
			while rr >= 0:
				var ab = grid[rr][cell.x]
				if ab == null or ab.s == S.CLEAR:
					break
				ab.chain = true
				rr -= 1
		sand_crumbled.emit(cells, "fall")
	for rec in metal_hits:
		var hit: Vector2i = rec[0]
		if drag_active and drag_cell == hit:
			drag_active = false   # the block under the finger is gone; the metal must not inherit the drag
			_seal_tap_cell = Vector2i(-1, -1)
		# the metal block and everything above it drop one cell: a line they form is a chain (creator, 2026-12-21)
		var mr: int = hit.y
		if grid[mr][hit.x] == null:
			mr -= 1
		while mr >= 0:
			var mb = grid[mr][hit.x]
			if mb == null or mb.s == S.CLEAR:
				break
			mb.chain = true
			mr -= 1
		metal_crushed.emit(hit, rec[1])
	for c in COLS:
		var b = grid[ROWS - 1][c]
		if b != null and b.s == S.FALL:
			if b.sp == "metal":
				if b.fy < 0.0:
					continue
				metal_lands.append([Vector2i(c, ROWS - 1), bool(b.metal_spent)])
				b.metal_spent = false
			b.s = S.IDLE
			b.fall = 0.0
			b.pop = POP_TIME * 0.5
	var fy_speed := CELL / FALL_STEP
	for c in COLS:
		var lag := 0.0   # a metal block sinking through what it crushes holds back the blocks riding on it
		for r in range(ROWS - 1, -1, -1):
			var b = grid[r][c]
			if b == null:
				lag = 0.0
				continue
			if b.fy < 0.0:
				var sinking: bool = b.sp == "metal" and b.s == S.FALL and bool(b.metal_spent)
				b.fy = minf(0.0, b.fy + (CELL / METAL_CRUSH_TIME if sinking else fy_speed) * delta)
				if bool(b.get("sky", false)) and b.fy >= -CELL:
					b.sky = false
				if sinking:
					lag = b.fy
				elif lag < 0.0:
					b.fy = minf(b.fy, lag)
	for rec in metal_lands:
		metal_landed.emit(rec[0], rec[1])


## A block that is still changing symbol does not match yet; while a chameleon picks its next symbol it counts with the new one.
var _see_morphs := false


func _idle_type(r: int, c: int) -> int:
	var b = grid[r][c]
	if b == null or b.s != S.IDLE or b.sp == "scale" or b.sp == "mummy" or b.sp == "seal" or b.sp == "ink":
		return -1
	if _metal_dooms(r, c) or (float(b.morph) > 0.0 and not _see_morphs):
		return -1
	return b.t


## True while a metal block is falling its last cell onto the block at (r, c): that block is about to be crushed, so it no
## longer matches (the crush always wins over a line it would form on landing).
func _metal_dooms(r: int, c: int) -> bool:
	if r <= 0:
		return false
	var a = grid[r - 1][c]
	return a != null and a.sp == "metal" and a.s == S.FALL and not bool(a.metal_spent) and a.fy >= -CELL \
		and grid[r][c].sp != "metal"


const INK_WILD := -2


## Line key of a cell for matching: -1 blocked, INK_WILD for an idle ink block (universal), else the symbol.
func _line_key(r: int, c: int) -> int:
	var b = grid[r][c]
	if b != null and b.s == S.IDLE and b.sp == "ink" and not _metal_dooms(r, c):
		return INK_WILD
	return _idle_type(r, c)


## Marks every run of 3+ in `keys` (a row or column): blocks of one symbol, where ink blocks (INK_WILD) stand for
## that symbol. A run needs at least one real block; an ink block between two runs can complete either of them.
func _mark_line_runs(keys: Array, cells: Array, mark: Dictionary, touch: Dictionary = {}, only_touch: bool = false) -> void:
	var n := keys.size()
	var i := 0
	while i < n:
		if keys[i] == -1:
			i += 1
			continue
		var k := i
		while k < n and keys[k] == INK_WILD:
			k += 1
		if k >= n or keys[k] < 0:
			i = k
			continue
		var t: int = keys[k]
		var e := k + 1
		while e < n and (keys[e] == INK_WILD or keys[e] == t):
			e += 1
		if e - i >= 3:
			var take := not only_touch
			if only_touch:
				for j in range(i, e):
					if touch.has(cells[j]):
						take = true
						break
			if take:
				for j in range(i, e):
					mark[cells[j]] = true
		var trailing := 0
		while e - 1 - trailing >= i and keys[e - 1 - trailing] == INK_WILD:
			trailing += 1
		i = maxi(i + 1, e - trailing)


## Cells (Vector2i) that form lines of 3+ equal idle blocks. Apep's scales, red mummies and seal never match;
## sand blocks match with their own symbol like normal blocks (creator, 2026-12-20); ink blocks match with any
## symbol (creator, 2026-12-21: "universal = match com qualquer um").
func find_matches() -> Dictionary:
	var mark := {}
	for r in ROWS:
		var keys := []
		var cells := []
		for c in COLS:
			keys.append(_line_key(r, c))
			cells.append(Vector2i(c, r))
		_mark_line_runs(keys, cells, mark)
	for c in COLS:
		var keys := []
		var cells := []
		for r in ROWS:
			keys.append(_line_key(r, c))
			cells.append(Vector2i(c, r))
		_mark_line_runs(keys, cells, mark)
	return mark


var _row_cells := range(ROWS).map(func(r): return range(COLS).map(func(c): return Vector2i(c, r)))
var _col_cells := range(COLS).map(func(c): return range(ROWS).map(func(r): return Vector2i(c, r)))


## The line key of every cell, for `swap_closes`: read once for a whole search.
func line_keys() -> Array:
	var keys := []
	for r in ROWS:
		var row := []
		for c in COLS:
			row.append(_line_key(r, c))
		keys.append(row)
	return keys


## Whether trading these two cells puts one of them in a line. It looks only at their rows and columns: a search that tried
## every swap with find_matches() read the whole board each time and held the frame. `mark` receives the cells of the lines,
## as they are after the swap; the board and `keys` are left as they were.
func swap_closes(p: Vector2i, q: Vector2i, keys: Array, mark := {}) -> bool:
	var a = grid[p.y][p.x]
	var b = grid[q.y][q.x]
	var kp: int = keys[p.y][p.x]
	var kq: int = keys[q.y][q.x]
	grid[p.y][p.x] = b
	grid[q.y][q.x] = a
	keys[p.y][p.x] = _line_key(p.y, p.x)
	keys[q.y][q.x] = _line_key(q.y, q.x)
	for r: int in ([p.y] if p.y == q.y else [p.y, q.y]):
		_mark_line_runs(keys[r], _row_cells[r], mark)
	for c: int in ([p.x] if p.x == q.x else [p.x, q.x]):
		_mark_line_runs(keys.map(func(row): return row[c]), _col_cells[c], mark)
	grid[p.y][p.x] = a
	grid[q.y][q.x] = b
	keys[p.y][p.x] = kp
	keys[q.y][q.x] = kq
	return not mark.is_empty()


## Kinds a wildcard can pair with: the ones that match with their own symbol like a normal block.
const PAIR_SPS := ["", "sand", "metal", "chameleon", "coin", "radiant", "gold", "eclipse", "vessel", "livingink"]


## Symbol a wildcard takes to close a trio with these two blocks, -1 when they do not pair. Another universal block (ink or
## a second wildcard) stands for the symbol of its partner.
func _pair_type(b1, b2) -> int:
	if b1 == null or b2 == null or b1.s != S.IDLE or b2.s != S.IDLE:
		return -1
	var u1: bool = b1.sp == "ink" or b1.sp == "wild"
	var u2: bool = b2.sp == "ink" or b2.sp == "wild"
	if (not u1 and not (b1.sp in PAIR_SPS)) or (not u2 and not (b2.sp in PAIR_SPS)) or (u1 and u2):
		return -1
	if u1:
		return int(b2.t)
	return int(b1.t) if u2 or b1.t == b2.t else -1


## Wild tile: completes a trio in any position (A W A, A A W or W A A).
func _resolve_wildcards() -> void:
	var at := func(p: Vector2i):
		if p.x < 0 or p.x >= COLS or p.y < 0 or p.y >= ROWS:
			return null
		return grid[p.y][p.x]
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s != S.IDLE or b.sp != "wild":
				continue
			var here := Vector2i(c, r)
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var pairs := []
				pairs.append([Vector2i(here.x - d.x, here.y - d.y), Vector2i(here.x + d.x, here.y + d.y)])
				pairs.append([Vector2i(here.x - d.x, here.y - d.y), Vector2i(here.x - d.x * 2, here.y - d.y * 2)])
				pairs.append([Vector2i(here.x + d.x, here.y + d.y), Vector2i(here.x + d.x * 2, here.y + d.y * 2)])
				for pair in pairs:
					var b1 = at.call(pair[0])
					var b2 = at.call(pair[1])
					var ok: bool = b1 != null and b2 != null and b1.s == S.IDLE and b2.s == S.IDLE and float(b1.morph) <= 0.0 and float(b2.morph) <= 0.0
					# Plain, sand (creator's correction, 2026-12-20) and metal blocks: they match with their own symbol.
					var pt := _pair_type(b1, b2) if ok else -1
					if pt >= 0:
						b.t = pt
						if bool(b.get("coin", false)):
							b.sp = "coin"
							b.coin = false
						else:
							b.sp = ""
							special_gone.emit("scaly" if int(b.get("scaly", 0)) > 0 else "wild")
						break
				if b.sp == "" or b.sp == "coin":
					break


## Anubis spell 4 (Duat Flames): true while the current blocks_cleared emit came from a burned block detonating its
## symbol (set at the start of _start_matches, cleared at the next _start_matches / destroy_cells emit).
var last_duat_blast := false
## Set rhythm: multiplier of the match being emitted (1 + the highest `music` bonus among its cells).
var last_match_music_mult := 1.0


func _start_matches(extra_mark: Dictionary = {}) -> void:
	last_duat_blast = false
	last_match_weak_share = 0.0
	last_match_order_points = 0
	last_match_puppet_points = 0
	last_match_snare_points = 0
	last_match_pull_mult = 1.0
	var mark := find_matches()
	for p in extra_mark:
		mark[p] = true
	if mark.is_empty():
		return
	# Anubis spell 4 (Chamas do Duat): a burned block caught in a match detonates every normal block of the
	# same symbol on the whole board (special blocks stay intact). The detonated blocks clear with the match.
	var burn_types := {}
	for p in mark:
		var mb = grid[p.y][p.x]
		if mb != null and bool(mb.get("burn", false)):
			burn_types[int(mb.t)] = true
	if burst_first and extra_mark.is_empty():
		burst_first = false
		first_burst.emit(mark.keys()[0])
		for p in mark:
			var wb = grid[p.y][p.x]
			if wb != null and String(wb.sp) != "wild" and String(wb.sp) != "ink":
				burn_types[int(wb.t)] = true
	if not burn_types.is_empty():
		last_duat_blast = true
		for dr in ROWS:
			for dc in COLS:
				var db = grid[dr][dc]
				if db != null and db.s == S.IDLE and db.fy >= 0.0 and String(db.sp) == "" and burn_types.has(int(db.t)):
					mark[Vector2i(dc, dr)] = true
	var horus_after := _horus_on_match(mark)
	var is_chain := false
	var in_move_cols := false
	for p in mark:
		if grid[p.y][p.x].chain:
			is_chain = true
		if _pending_cols.has(p.x):
			in_move_cols = true
	var from_move := _pending_move and ((not is_chain) or in_move_cols)
	last_clear_same_move = from_move and _pending_spent
	if from_move:
		if _pending_held and not _pending_closed:
			_drag_matched = true
			_drag_miss = false
		_clear_pending()
	last_clear_from_move = from_move
	if is_chain:
		chain += 1
	var n: int = mark.size()
	# A chameleon with changes left is part of the match (size, points, charge) but stays: it changes symbol instead.
	var staying := []
	for p in mark:
		if chameleon_lives(grid[p.y][p.x]) > 0:
			staying.append(p)
	var weak_sum := 0.0
	for p in mark:
		var mbs = grid[p.y][p.x]
		if mbs == null:
			continue
		if int(mbs.get("war_drum", 0)) > 0:
			mbs.war_drum = 0
			mbs.war_drum_t = 0.0
			set_drum_ended.emit(p, "match")
		var w := int(mbs.get("weak", 0))
		if w > 0:
			weak_sum += minf(1.0, WEAK_STEP * float(w))
		if staying.has(p):
			continue
		if int(mbs.get("order_bonus", 0)) > 0:
			last_match_order_points += ORDER_BONUS
	last_match_weak_share = weak_sum / float(n)
	var drum_cells := []
	var drum_points := 0
	for p in mark:
		if staying.has(p):
			continue
		var dmb = grid[p.y][p.x]
		if dmb != null and int(dmb.get("drum", 0)) > 0:
			drum_cells.append(p)
			drum_points += 50 * clampi(int(dmb.get("drum_lv", 1)), 1, 3)
	if not drum_cells.is_empty():
		drum_cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
		drums_matched.emit(drum_points, drum_cells)
	var doomed := doom_armed and from_move
	if doomed:
		doom_armed = false
		doom_left += n - staying.size()
		doom_t = DOOM_DELAY
	walk_window = maxf(walk_window, WALK_MATCH_WINDOW)
	var symbol := -1
	for p in mark:
		var b0 = grid[p.y][p.x]
		if b0 != null and b0.sp != "ink":
			symbol = int(b0.t)
			break
	if symbol < 0:
		symbol = 0
	var match_cells: Array = mark.keys()
	last_match_music_mult = music_score_mult(match_cells)
	# Red mummies orthogonally next to any matched cell are destroyed too; they never enter the symbol tally,
	# score count or the player-move credit (the match keeps counting as its normal symbols only).
	var mummy_cells: Array = _adjacent_mummies(match_cells)
	var tally := _tally_clear(match_cells)
	var center := Vector2.ZERO
	if staying.is_empty():
		center = _mark_clear(match_cells, symbol, n, "match")
	else:
		for p in match_cells:
			center += cell_center(p) / float(n)
		_mark_clear(match_cells.filter(func(p): return not staying.has(p)), symbol, n - staying.size(), "match")
	if not mummy_cells.is_empty():
		_mark_mummy_clear(mummy_cells, "match")
	for p in staying:
		_chameleon_change(p)
	var lvl := chain if is_chain else 1
	# Original time stop: +0.4 s per tile above 3, +1 s per chain, cap 4 s x freeze_mult (no danger multiplier).
	var stop := (0.4 * maxi(0, n - 3) + (1.0 if lvl > 1 else 0.0)) * freeze_mult
	if drumming_active:
		stop += 1.0 * freeze_mult
	if stop > 0.0:
		if no_stop:
			walk_stop = minf(MAX_STOP * freeze_mult, walk_stop + stop)
		else:
			rise_pause = minf(MAX_STOP * freeze_mult, rise_pause + stop)
	blocks_cleared.emit(n, lvl, false, center, symbol)
	cells_destroyed.emit(n, tally.symbol_counts, tally.radiant_counts, "", true, center)
	for p in match_cells:
		if grid[p.y][p.x].sp in SHOP_SPS:
			shop_matched.emit(p, String(grid[p.y][p.x].sp), int(grid[p.y][p.x].t))
	if doomed:
		doom_triggered.emit(n - staying.size(), center)
	_horus_after_match(horus_after)
	sobek.on_match(match_cells)
	if not tally.diag_bursts.is_empty():
		last_bursts = tally.bursts
		destroy_cells(tally.diag_bursts, "light_burst", false)


## Multiplier a match earns from its musical blocks (Set rhythm): 1 + the HIGHEST `music` bonus among its
## cells, once, never added up. Kept in this one small function: the rule may change.
func music_score_mult(cells: Array) -> float:
	var best := 0.0
	for p in cells:
		var b = grid[p.y][p.x]
		if b != null:
			best = maxf(best, float(b.get("music", 0.0)))
	return 1.0 + best


func music_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and float(b.get("music", 0.0)) > 0.0:
				n += 1
	return n


## A player swap is tracked until it settles: only a match that happens meanwhile is credited to the move.
func _note_player_move(cols: Array) -> void:
	_pending_spent = drag_active and _drag_matched and (not _pending_move or _pending_spent)
	if drag_active:
		_pending_held = true
	else:
		_pending_closed = true
	_pending_move = true
	if not (drag_active and _drag_counted):   # one drag is one move, however many steps it takes
		move_serial += 1
	_drag_counted = drag_active
	for col in cols:
		if not _pending_cols.has(col):
			_pending_cols.append(col)


func _clear_pending() -> void:
	_pending_move = false
	_pending_cols.clear()
	_pending_held = false
	_pending_closed = false
	_pending_spent = false


## The finger let go of the stone (or holds another one now): the whole drag is judged here, unless its last step is still
## settling, and then as soon as it rests.
func _close_drag() -> void:
	var missed := _drag_miss
	_drag_miss = false
	_drag_matched = false
	_drag_counted = false
	if _pending_move and _pending_held:
		_pending_held = false
		_pending_closed = _pending_closed or not _pending_spent
	elif missed:
		move_failed.emit()


## Once the swapped columns rest without a match, the move failed (the next step reports it). A step of a drag still held
## never fails by itself: it waits for the release.
func _resolve_pending_move() -> void:
	if not _pending_move:
		return
	for col in _pending_cols:
		for r in ROWS:
			var b = grid[r][col]
			if b != null and (b.s == S.SWAP or b.s == S.FALL):
				return
	if _morph_pending():
		return   # the move may be waiting for a chameleon to finish changing
	var closed := _pending_closed
	if _pending_held and not _pending_spent and not closed:
		_drag_miss = true
	_clear_pending()
	if closed:
		move_failed.emit()


## True while a chameleon within reach of the player's move is still changing symbol.
func _morph_pending() -> bool:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and float(b.morph) > 0.0 and b.s != S.CLEAR and _pending_cols.any(func(k): return absi(k - c) <= 2):
				return true
	return false


func move_pending() -> bool:
	return _pending_move


## True when the swaps that are settling are further steps of a drag that already had a step judged: the Sequence clock
## keeps running through them, so carrying a stone back and forth never holds the window open.
func drag_carrying() -> bool:
	return _pending_move and (_pending_spent or (_drag_miss and _pending_held))


## Light Burst breaks every stone around the marked one (the whole 3x3 ring, creator 2026-12-16).
const LIGHT_BURST_RING := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]


## The light bursts of the clear being resolved: [{origin, cells}] (read by the game's VFX on `cells_destroyed`).
var last_bursts := []


func _tally_clear(cells: Array) -> Dictionary:
	var symbol_counts := {}
	var radiant_counts := {}
	var diag_bursts := []
	var bursts := []
	var seen_diag := {}
	for p in cells:
		var b = grid[p.y][p.x]
		if b == null:
			continue
		if b.sp == "mummy" or b.sp == "seal" or b.sp == "ink":
			continue
		var sym := int(b.t)
		symbol_counts[sym] = int(symbol_counts.get(sym, 0)) + 1
		if b.sp == "radiant":
			radiant_counts[sym] = int(radiant_counts.get(sym, 0)) + 1
		elif b.sp == "light_burst":
			var arms := []
			for d in LIGHT_BURST_RING:
				var q: Vector2i = p + d
				if q.x >= 0 and q.x < COLS and q.y >= 0 and q.y < ROWS:
					arms.append(q)
					if not seen_diag.has(q):
						seen_diag[q] = true
						diag_bursts.append(q)
			bursts.append({"origin": p, "cells": arms})
	return {"symbol_counts": symbol_counts, "radiant_counts": radiant_counts, "diag_bursts": diag_bursts, "bursts": bursts}


func _mark_clear(cells: Array, symbol: int = -1, count: int = 0, cause: String = "power") -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var center := Vector2.ZERO
	var cracked := 0
	for p in cells:
		_clear_causes[p] = cause
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if q.x >= 0 and q.x < COLS and q.y >= 0 and q.y < ROWS and not cells.has(q):
				var nb = grid[q.y][q.x]
				if nb != null and nb.sp == "scale" and nb.s == S.IDLE:
					cracked += _crack(nb)
	if cracked > 0:
		scales_cracked.emit(cracked, chain)
	var i := 0
	for p in cells:
		var b = grid[p.y][p.x]
		b.s = S.CLEAR
		var delay := mini(i, 12) * CLEAR_STAGGER
		b.timer = CLEAR_TIME + delay
		b.fx_total = FX_TIME + delay
		b.fx_t = FX_TIME + delay
		b.chain = false
		b.fall = 0.0
		b.sx = 0.0
		b.pop = POP_TIME
		center += cell_center(p)
		i += 1
	return center / cells.size()


func _update_chain_flags() -> void:
	var active := false
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null:
				continue
			if b.s == S.CLEAR:
				active = true
				continue
			if not b.chain:
				continue
			if b.s == S.IDLE:
				var supported := r == ROWS - 1
				if not supported:
					var below = grid[r + 1][c]
					supported = below != null and below.s != S.CLEAR and below.s != S.FALL
				if supported:
					b.chain = false
					continue
			active = true
	if not active and chain > 1:
		var finished := chain
		chain = 1
		chain_finished.emit(finished)


func any_clearing() -> bool:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.CLEAR:
				return true
	return false


## True while any block is still animating a swap, clear or fall (or dropping in from above with negative fy).
## Used to hold the stop-time clock and the walking mummies until the match resolution has finished.
func _board_settling() -> bool:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and (b.s != S.IDLE or b.fy < 0.0):
				return true
	return false


func row_occupied(r: int) -> bool:
	for c in COLS:
		if grid[r][c] != null:
			return true
	return false


func in_danger() -> bool:
	for r in 3:
		if row_occupied(r):
			return true
	return false


func _update_rise(delta: float) -> void:
	# Restart the top-row timer whenever the top is wrapped or empty, even on early returns.
	if top_wrap or not row_occupied(0):
		grace = 0.0
	if push_active:
		return
	if walk_stop > 0.0 and not _board_settling():
		walk_stop = maxf(0.0, walk_stop - delta)
	if rise_pause > 0.0:
		# The stop-time clock only runs once the board has settled: the clear/fall/swap animation of the match
		# must not eat the stop time (otherwise a 0.4 s 4-match stop is gone before walking mummies can move).
		if not _board_settling():
			rise_pause = maxf(0.0, rise_pause - delta)
		return
	if any_clearing() or rise_held:
		return
	if row_occupied(0):
		if top_wrap:
			grace = 0.0   # Anubis's linen wrap: the rise stays locked at the top and never tops out while it lasts
			return
		grace += delta
		if grace >= grace_time:
			over = true
			drag_active = false
			topped_out.emit()
		return
	grace = 0.0
	if freeze_rise:
		return
	rise_offset += rise_speed * rise_mult * delta
	if rise_offset >= CELL:
		_shift_up()


func _shift_up() -> void:
	for r in range(0, ROWS - 1):
		grid[r] = grid[r + 1]
	var row := []
	for c in COLS:
		row.append(new_block(next_row[c], next_seeds[c]))
	if next_coin_col >= 0 and next_coin_col < COLS:
		row[next_coin_col].sp = "coin"
	for sc in next_specials:
		row[sc].sp = String(next_specials[sc])
	var dice := _row_dice(PART_RADIANT)
	if radiant_enabled and dice.randf() < radiant_rate:
		var rc := dice.randi_range(0, COLS - 1)
		for k in COLS:   # a coin or a shop block in the way: the next free column, so the chance stays the one on the card
			var fc := (rc + k) % COLS
			if row[fc].sp == "":
				row[fc].sp = "radiant"
				break
	rows_in += 1
	grid[ROWS - 1] = row
	rise_offset = maxf(0.0, rise_offset - CELL)
	if row_occupied(0):
		rise_offset = 0.0
	if drag_active:
		drag_cell.y -= 1
		if drag_cell.y < 0:
			drag_active = false
		if _seal_tap_cell.x >= 0:
			_seal_tap_cell.y -= 1   # the pressed block went up with its row: the tap still finds it
	_new_next_row()


## Manual raise (swipe on a pillar): starts a smooth one-row transition. If the previous row is still
## sliding when a raise is requested, that push is landed first so a held pillar can chain rows.
func raise_now() -> bool:
	if over or not running or time_stopped() or rise_held or row_occupied(0) or any_clearing():
		return false
	if push_active:
		_update_push(PUSH_TIME)
		if over or row_occupied(0) or any_clearing():
			return false
	rise_pause = 0.0
	walk_stop = 0.0
	push_from = rise_offset
	push_t = 0.0
	push_active = true
	return true


## True while grid[r][c] holds a block still falling from the sky whose drawing is above the cell.
func _arriving(r: int, c: int) -> bool:
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return false
	var b = grid[r][c]
	return b != null and bool(b.get("sky", false)) and float(b.fy) <= -CELL


func _move_block(r: int, c: int):
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return null
	return null if _arriving(r, c) else grid[r][c]


func _hide_arriving() -> Array:
	var hidden := []
	for r in ROWS:
		for c in COLS:
			if _arriving(r, c):
				hidden.append([r, c, grid[r][c]])
				grid[r][c] = null
	return hidden


func _restore_arriving(hidden: Array) -> void:
	for rec in hidden:
		grid[rec[0]][rec[1]] = rec[2]


## Where the arriving blocks of column c go when a stone enters (r, c); refuses when there is no room above.
func _arriving_plan(c: int, r: int, vacated: Array = []) -> Dictionary:
	var moving := []
	for rr in range(r, ROWS):
		var b = grid[rr][c]
		if b != null and bool(b.get("sky", false)) and float(b.fy) <= -CELL \
				and rr * CELL + float(b.fy) <= (r - 1) * CELL:
			moving.append([rr, c, b])
	if moving.is_empty():
		return {"ok": true, "taken": [], "places": []}
	var existing := []
	var top := r - moving.size()
	var scan := r - 1
	while scan >= 0 and scan >= top:
		if vacated.has(Vector2i(c, scan)):
			scan -= 1
			continue
		var b = grid[scan][c]
		if b == null:
			scan -= 1
			continue
		if bool(b.get("sky", false)) and float(b.fy) <= -CELL:
			existing.append([scan, c, b])
			top -= 1
			scan -= 1
			continue
		return {"ok": false}
	if top < 0:
		return {"ok": false}
	var taken := []
	for rec in moving:
		taken.append(rec)
	for rec in existing:
		taken.append(rec)
	var places := []
	var row := r - 1
	for i in range(moving.size() - 1, -1, -1):
		var rec = moving[i]
		var b = rec[2]
		places.append([row, c, b, float(rec[0]) * CELL + float(b.fy) - float(row) * CELL])
		row -= 1
	for rec in existing:
		var b = rec[2]
		places.append([row, c, b, float(rec[0]) * CELL + float(b.fy) - float(row) * CELL])
		row -= 1
	return {"ok": true, "taken": taken, "places": places}


func _apply_arriving_plan(plan: Dictionary) -> void:
	var taken: Array = plan.get("taken", [])
	if taken.is_empty():
		return
	for rec in taken:
		if is_same(grid[rec[0]][rec[1]], rec[2]):
			grid[rec[0]][rec[1]] = null
	for rec in plan.get("places", []):
		var b = rec[2]
		b.fy = rec[3]
		if bool(b.get("sky", false)) and float(b.fy) >= -CELL:
			b.sky = false
		grid[rec[0]][rec[1]] = b


func _plan_player_swap(p: Vector2i, q: Vector2i) -> Dictionary:
	var a = _move_block(p.y, p.x)
	var b = _move_block(q.y, q.x)
	var vacated := []
	if a != null and b == null:
		vacated.append(p)
	if b != null and a == null:
		vacated.append(q)
	var plans := []
	if a != null:
		var pa := _arriving_plan(q.x, q.y, vacated)
		if not bool(pa.get("ok", false)):
			return {"ok": false}
		plans.append(pa)
	if b != null:
		var pb := _arriving_plan(p.x, p.y, vacated)
		if not bool(pb.get("ok", false)):
			return {"ok": false}
		plans.append(pb)
	return {"ok": true, "a": a, "b": b, "plans": plans}


func _player_swap(p: Vector2i, q: Vector2i) -> bool:
	var plan := _plan_player_swap(p, q)
	if not bool(plan.get("ok", false)):
		return false
	var a = plan["a"]
	var b = plan["b"]
	if a != null:
		grid[p.y][p.x] = null
	if b != null:
		grid[q.y][q.x] = null
	for sub in plan.get("plans", []):
		_apply_arriving_plan(sub)
	if a != null:
		grid[q.y][q.x] = a
	if b != null:
		grid[p.y][p.x] = b
	var dx := float(q.x - p.x)
	var dy := float(q.y - p.y)
	var st: float = sobek.swap_time(p, q)
	if a != null:
		a.s = S.SWAP
		a.timer = st
		a.sw_dur = st
		a.sx0 = -CELL * dx
		a.sx = a.sx0
		a.sy0 = -CELL * dy
		a.sy = a.sy0
	if b != null:
		b.s = S.SWAP
		b.timer = st
		b.sw_dur = st
		b.sx0 = CELL * dx
		b.sx = b.sx0
		b.sy0 = CELL * dy
		b.sy = b.sy0
	if st > SWAP_TIME + 0.0001:
		if a != null:
			sobek.slow.append(a)
		if b != null:
			sobek.slow.append(b)
		var vacated := Vector2i(-1, -1)
		if a != null and b == null:
			vacated = p
		elif b != null and a == null:
			vacated = q
		if vacated.y > 0:
			var ab = grid[vacated.y - 1][vacated.x]
			if ab != null and ab.s != S.SWAP and ab.s != S.CLEAR and not _arriving(vacated.y - 1, vacated.x):
				ab.s = S.FALL
				ab.fall = -st
				ab.metal_spent = false
	_cross_bar_follow_swap(p, q, a, b)
	return true


## Heavy blocks (metal, stone and mummy) only slide sideways into an empty cell, whatever stands on their other side;
## they never trade places with another block.
const HEAVY_SPS := ["metal", "scale", "mummy"]


func _heavy(b) -> bool:
	return b != null and String(b.sp) in HEAVY_SPS


## A block the hand can move: not still dropping in from the sky, not tied, not the doll, idle or settling a swap.
## `null` (an empty cell) counts.
func _at_rest_free(b) -> bool:
	if b != null and bool(b.get("sky", false)) and float(b.fy) <= -CELL:
		return false
	if b != null and (float(b.bound) > 0.0 or _is_doll_block(b)):
		return false
	if sobek.is_slow(b):
		return false
	return b == null or b.s == S.IDLE or b.s == S.SWAP


func _swappable(b) -> bool:
	if b != null and (b.sp == "scale" or b.sp == "mummy"):
		return false
	return _at_rest_free(b)


## Whether the player can swap (r, c) with (r, c + 1) right now. A heavy block only slides into the empty cell beside
## it; whatever stands on its other side does not matter, and it never trades places with a block.
func can_swap(r: int, c: int) -> bool:
	if r < 0 or r >= ROWS or c < 0 or c + 1 >= COLS:
		return false
	var a = _move_block(r, c)
	var b = _move_block(r, c + 1)
	if a == null and b == null:
		return false
	if _heavy(a) or _heavy(b):
		if a != null and b != null:
			return false
		if not _at_rest_free(a) or not _at_rest_free(b):
			return false
	elif not _swappable(a) or not _swappable(b):
		return false
	return bool(_plan_player_swap(Vector2i(c, r), Vector2i(c + 1, r)).get("ok", false))


## Swaps (r, c) with (r, c + 1). Swapping next to falling blocks is allowed, including putting a block
## under one that is hanging.
func try_swap(r: int, c: int) -> bool:
	if over or input_locked or not can_swap(r, c):
		return false
	var a = _move_block(r, c)
	var b = _move_block(r, c + 1)
	if not _player_swap(Vector2i(c, r), Vector2i(c + 1, r)):
		return false
	_wear_sand(a, Vector2i(c + 1, r))
	_wear_sand(b, Vector2i(c, r))
	_note_player_move([c, c + 1])
	return true


## Vertical swap (r, c) with (r + dir, c). Same rule as the horizontal swap. Only used when allow_vertical_swap.
func try_swap_vertical(r: int, c: int, dir: int) -> bool:
	var other := r + dir
	if over or input_locked or c < 0 or c >= COLS or r < 0 or r >= ROWS or other < 0 or other >= ROWS:
		return false
	var a = _move_block(r, c)
	var b = _move_block(other, c)
	if a == null and b == null:
		return false
	if _heavy(a) or _heavy(b):
		return false   # heavy blocks only slide sideways into an empty cell
	if not _swappable(a) or not _swappable(b):
		return false
	if not _player_swap(Vector2i(c, r), Vector2i(c, other)):
		return false
	_wear_sand(a, Vector2i(c, other))
	_wear_sand(b, Vector2i(c, r))
	_note_player_move([c])
	return true


## Whether the player can swap the block at `cell` with the one on its diagonal `d` (both parts +1 or -1) right now.
## One of the two cells may be empty, as in a horizontal swap; a heavy block never moves on the diagonal.
func can_swap_diagonal(cell: Vector2i, d: Vector2i) -> bool:
	var q := cell + d
	if absi(d.x) != 1 or absi(d.y) != 1 or mini(cell.x, q.x) < 0 or maxi(cell.x, q.x) >= COLS \
			or mini(cell.y, q.y) < 0 or maxi(cell.y, q.y) >= ROWS:
		return false
	var a = _move_block(cell.y, cell.x)
	var b = _move_block(q.y, q.x)
	if a == null and b == null:
		return false
	if _heavy(a) or _heavy(b):
		return false
	return _swappable(a) and _swappable(b) and bool(_plan_player_swap(cell, q).get("ok", false))


## Diagonal swap (daily modifier 10). Same rule and same animation as the horizontal one.
func try_swap_diagonal(cell: Vector2i, d: Vector2i) -> bool:
	if over or input_locked or not can_swap_diagonal(cell, d):
		return false
	var q := cell + d
	var a = _move_block(cell.y, cell.x)
	var b = _move_block(q.y, q.x)
	if not _player_swap(cell, q):
		return false
	_wear_sand(a, q)
	_wear_sand(b, cell)
	_note_player_move([cell.x, q.x])
	return true


## A swap the player can make right now that closes a line, [from, to], with the extra directions that are switched on
## (empty when there is none). `still`: only blocks that neither walk nor are being wrapped, for the hint.
func find_player_move(still := false) -> Array:
	var hidden := _hide_arriving()
	var out := _find_player_move_hidden(still)
	_restore_arriving(hidden)
	return out


func _find_player_move_hidden(still := false) -> Array:
	var keys := line_keys()
	# a line that is already there, or a wildcard, makes the whole board count
	var whole := _has_wild() or not find_matches().is_empty()
	if still and whole and (_wildcard_ready() or not find_matches().is_empty()):
		whole = false   # with a line already there every swap would pass: the hint wants two blocks that make one
	var ok := func(p: Vector2i, q: Vector2i) -> bool:
		if still and (_walks(grid[p.y][p.x]) or _walks(grid[q.y][q.x])):
			return false
		return _swap_would_match(p, q) if whole else swap_closes(p, q, keys)
	for r in ROWS:
		for c in COLS:
			var p := Vector2i(c, r)
			if grid[r][c] == null:
				continue
			if c + 1 < COLS and grid[r][c + 1] != null and can_swap(r, c) and ok.call(p, p + Vector2i(1, 0)):
				return [p, p + Vector2i(1, 0)]
			if r + 1 >= ROWS:
				continue
			if allow_vertical_swap and vertical_ok(p) and ok.call(p, p + Vector2i(0, 1)):
				return [p, p + Vector2i(0, 1)]
			if allow_diagonal_swap:
				for dx: int in [-1, 1]:
					var d := Vector2i(dx, 1)
					if can_swap_diagonal(p, d) and grid[r + 1][c + dx] != null and ok.call(p, p + d):
						return [p, p + d]
	return []


func _walks(b) -> bool:
	return int(b.walk) != 0 or int(b.wrap_to) != 0


func _has_wild() -> bool:
	return grid.any(func(row): return row.any(func(b): return b != null and b.sp == "wild"))


## True when the block at `p` and the one below it can trade places.
func vertical_ok(p: Vector2i) -> bool:
	if p.y < 0 or p.y + 1 >= ROWS or p.x < 0 or p.x >= COLS:
		return false
	var a = _move_block(p.y, p.x)
	var b = _move_block(p.y + 1, p.x)
	return a != null and b != null and not _heavy(a) and not _heavy(b) and _swappable(a) and _swappable(b)


## Negative sand block: every player swap involving it wears the filter one step (0..SAND_MOVES); the third swap
## crumbles it once the swap animation settles (see _update_swaps).
func _wear_sand(b, cell: Vector2i) -> void:
	if b == null or b.sp != "sand":
		return
	b.sand_moves = int(b.get("sand_moves", 0)) + 1
	sand_worn.emit(cell, int(b.sand_moves))


func idle_counts() -> Array:
	var counts := []
	counts.resize(6)
	counts.fill(0)
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.sp != "scale" and b.sp != "mummy" and b.sp != "seal" and b.sp != "ink":
				counts[b.t] += 1
	return counts


func _cells_of_type(t: int) -> Array:
	var cells := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.t == t and b.sp != "scale" and b.sp != "mummy" and b.sp != "seal" and b.sp != "ink":
				cells.append(Vector2i(c, r))
	return cells


func _is_idle(r: int, c: int) -> bool:
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return false
	var b = grid[r][c]
	return b != null and b.s == S.IDLE


## Destroys the given cells (idle blocks only) as a power/spell/item effect. Scales in the area crack instead.
## Supports both legacy signature (cells, silent: bool, mode: String) and spell signature (cells, source_spell: String, is_true_match: bool).
func destroy_cells(cells: Array, arg2 = false, arg3 = "") -> int:
	var silent := false
	var mode := ""
	var source_spell := ""
	var is_true_match := false
	if arg2 is String:
		source_spell = arg2
		is_true_match = bool(arg3) if arg3 is bool else false
	else:
		silent = bool(arg2)
		mode = String(arg3)
	var valid := []
	var cracked := 0
	for p in cells:
		if _is_idle(p.y, p.x) and grid[p.y][p.x].sp == "scale":
			cracked += _crack(grid[p.y][p.x])
		elif _is_idle(p.y, p.x) and not valid.has(p):
			valid.append(p)
	if cracked > 0:
		scales_cracked.emit(cracked, 1)
	if valid.is_empty():
		return 0
	if mode != "":
		for p in valid:
			grid[p.y][p.x].mode = mode
			grid[p.y][p.x].fx_t = FX_TIME
	var tally := _tally_clear(valid)
	var sym := -1
	for p in valid:
		if grid[p.y][p.x].sp != "mummy" and grid[p.y][p.x].sp != "seal" and grid[p.y][p.x].sp != "ink":
			sym = int(grid[p.y][p.x].t)
			break
	if sym < 0:
		sym = int(grid[valid[0].y][valid[0].x].t)
	var center := _mark_clear(valid, sym, valid.size())
	for p in valid:
		var vb = grid[p.y][p.x]
		if vb.sp == "mummy":
			vb.mummy_cause = "power"
	if not silent:
		last_clear_from_move = false
		last_duat_blast = false
		last_match_music_mult = 1.0
		last_match_weak_share = 0.0
		last_match_order_points = 0
		last_match_puppet_points = 0
		last_match_snare_points = 0
		last_match_pull_mult = 1.0
		blocks_cleared.emit(valid.size(), 1, not is_true_match, center, sym)
		cells_destroyed.emit(valid.size(), tally.symbol_counts, tally.radiant_counts, source_spell, is_true_match, center)
	if not tally.diag_bursts.is_empty():
		if silent:
			destroy_cells(tally.diag_bursts, true, "")
		else:
			last_bursts = tally.bursts
			destroy_cells(tally.diag_bursts, "light_burst", false)
	return valid.size()


## Returns deduplicated cells on the board that can participate in a match-3 in one swap.
func find_matchable_cells() -> Array:
	var hidden := _hide_arriving()
	var found := find_matches()      # a line that is already there stays lit until it goes
	var keys := line_keys()
	for r in ROWS:
		for c in COLS:
			var p := Vector2i(c, r)
			if not _swappable(grid[r][c]):
				continue
			var ends := []
			if c + 1 < COLS and can_swap(r, c):
				ends.append(p + Vector2i(1, 0))
			if allow_vertical_swap and r + 1 < ROWS:
				var a = grid[r][c]
				var d = grid[r + 1][c]
				if _swappable(d) and (a != null or d != null) and not _heavy(a) and not _heavy(d):
					ends.append(p + Vector2i(0, 1))
			if allow_diagonal_swap:
				for dx: int in [-1, 1]:
					if can_swap_diagonal(p, Vector2i(dx, 1)):
						ends.append(p + Vector2i(dx, 1))
			for q: Vector2i in ends:
				var mark := {}
				swap_closes(p, q, keys, mark)
				for m: Vector2i in mark:
					var orig: Vector2i = q if m == p else (p if m == q else m)
					if grid[orig.y][orig.x] != null:
						found[orig] = true
	_restore_arriving(hidden)
	return found.keys()


## Marks up to `count` random idle normal blocks in the bottom 3 rows as `light_burst`.
func mark_light_burst(count: int) -> Array:
	var pool := []
	for r in range(maxi(0, ROWS - 3), ROWS):
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.sp == "":
				pool.append(Vector2i(c, r))
	if pool.size() < count:
		for r in range(0, maxi(0, ROWS - 3)):
			for c in COLS:
				var b = grid[r][c]
				if b != null and b.s == S.IDLE and b.sp == "":
					pool.append(Vector2i(c, r))
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var marked := []
	for i in mini(count, pool.size()):
		var p: Vector2i = pool[i]
		grid[p.y][p.x].sp = "light_burst"
		grid[p.y][p.x].pop = POP_TIME
		marked.append(p)
	return marked


## Marks `count` idle normal blocks as `radiant` (gives 1.5x base spell charge on clear; see SpellController).
func spawn_radiant(count: int = 1) -> int:
	var pool := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.sp == "":
				pool.append(Vector2i(c, r))
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var made := 0
	for i in mini(count, pool.size()):
		var p: Vector2i = pool[i]
		grid[p.y][p.x].sp = "radiant"
		grid[p.y][p.x].pop = POP_TIME
		made += 1
	return made


func is_empty() -> bool:
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != null:
				return false
	return true


func top_idle_row() -> int:
	for r in ROWS:
		for c in COLS:
			if _is_idle(r, c):
				return r
	return -1


## Revive (ad continue / Heavy Heart): clears the n highest rows that hold idle blocks.
func power_clear_top(n: int, silent: bool = false, mode: String = "") -> int:
	var top := top_idle_row()
	if top < 0:
		return 0
	var cells := []
	for r in range(top, mini(ROWS, top + n)):
		for c in COLS:
			cells.append(Vector2i(c, r))
	return destroy_cells(cells, silent, mode)


# ---------------- Apep's scales ----------------

## A scale turns back into the normal tile it hides (its symbol `t`), with a crack animation.
func _crack(b) -> int:
	if b == null or b.sp != "scale":
		return 0
	b.sp = ""
	special_gone.emit("scale")
	b.crack_t = CRACK_TIME
	b.pop = POP_TIME
	return 1


## Apep's rock (the old scale) is a grey boulder that the finger breaks: every tap chips it, the tenth removes it
## and the stones above fall into the gap. Matches next to it still crack it open (_crack).
func tap_rock(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.sp != "scale" or b.s != S.IDLE or (bool(b.get("sky", false)) and b.fy < 0.0) or _arriving(cell.y, cell.x):
		return false
	_shield_spend(cell, b, rock_hits)
	b.hits = int(b.get("hits", 0)) + 1
	b.pop = POP_TIME * 0.7
	if b.hits >= rock_hits:
		grid[cell.y][cell.x] = null
		special_gone.emit("scale")
		rock_hit.emit(cell, b.hits, true)
	else:
		rock_hit.emit(cell, b.hits, false)
	return true


## True when a chisel (Mason's Chisel and/or Obsidian Chisel) reduced the tap count required for this block type.
func chisel_active_for(sp: String) -> bool:
	if sp == "scale":
		return rock_hits < ROCK_HITS
	if sp == "mummy":
		return mummy_hits < MUMMY_HITS
	if sp == "seal":
		return seal_hits < SEAL_HITS
	return false


func scale_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "scale":
				n += 1
	return n


## Apep drops `count` scales on top of random columns (never on a full column). Returns how many fell.
func drop_scales(count: int, only: Array = []) -> int:
	var cols := []
	for c in COLS:
		if not only.is_empty() and not only.has(c):
			continue
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "scale"
		b.sky = true
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		grid[r][c] = b
		made += 1
	return made


# ---------------- Boss curses (creator, 2026-12-21) ----------------

## Plain blocks that a curse can set on fire: idle, settled, no special / negative / Anubis state, not burning yet.
func _scorchable(b) -> bool:
	return b != null and b.s == S.IDLE and b.fy >= 0.0 and b.sp == "" and float(b.scorch) <= 0.0 \
		and int(b.walk) == 0 and int(b.wrap_to) == 0 and not bool(b.burn) and float(b.morph) <= 0.0


func pick_scorch(count: int) -> Array:
	var pool := []
	for r in ROWS:
		for c in COLS:
			if _scorchable(grid[r][c]):
				pool.append(Vector2i(c, r))
	var out := []
	while out.size() < count and not pool.is_empty():
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return out


## The block starts to burn: after SCORCH_TIME it is metal, unless a match (or a spell) takes it first.
func scorch(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS or not _scorchable(grid[cell.y][cell.x]):
		return false
	grid[cell.y][cell.x].scorch = SCORCH_TIME
	return true


## A random complete row; without one, the row with the most blocks (-1 on an empty board).
func pick_bind_row() -> int:
	var full := []
	var best := -1
	var best_n := 0
	for r in ROWS:
		var n := 0
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s != S.CLEAR and float(b.bound) <= 0.0:
				n += 1
		if n == COLS:
			full.append(r)
		if n >= best_n and n > 0:
			best_n = n
			best = r
	return best if full.is_empty() else int(full[rng.randi_range(0, full.size() - 1)])


## Wraps every block of the row: the player can neither move nor tap them for BIND_TIME; they still match and fall.
func bind_row(r: int) -> Array:
	var cells := []
	if r < 0 or r >= ROWS:
		return cells
	for c in COLS:
		var b = grid[r][c]
		if b != null and b.s != S.CLEAR:
			b.bound = BIND_TIME
			cells.append(Vector2i(c, r))
			if drag_active and drag_cell == Vector2i(c, r):
				_drop_drag()
	return cells


func _drop_drag() -> void:
	drag_active = false
	_seal_tap_cell = Vector2i(-1, -1)


func bound_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and float(b.bound) > 0.0:
				n += 1
	return n


func _update_curses(delta: float) -> void:
	if not running:
		return
	var freed := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s == S.CLEAR:
				continue
			if float(b.bound) > 0.0:
				b.bound = maxf(0.0, float(b.bound) - delta)
				if b.bound <= 0.0:
					freed.append(Vector2i(c, r))
			if float(b.scorch) > 0.0:
				# a block caught in the air or by the finger waits until it rests to become metal
				var rests: bool = b.s == S.IDLE and b.fy >= 0.0
				b.scorch = maxf(0.0 if rests else 0.001, float(b.scorch) - delta)
				if b.scorch <= 0.0 and b.sp == "":
					b.sp = "metal"
					b.pop = POP_TIME
					if drag_active and drag_cell == Vector2i(c, r):
						_drop_drag()
					scorch_done.emit(Vector2i(c, r))
	if not freed.is_empty():
		bind_ended.emit(freed)
	if doom_left > 0:
		doom_t -= delta
		if doom_t <= 0.0:
			var made := drop_mummies(doom_left)
			doom_left = doom_left - made if made > 0 else 0   # no free column: the rest is lost
			doom_t = DOOM_DELAY
			if made > 0:
				doom_dropped.emit(made)
	_update_ra(delta)
	_update_set(delta)
	_update_horus(delta)
	sobek.step_curses(delta)


# ---------------- Curses of Ra (2026-12-22) ----------------

## The highest plain stones of a column, top first, at most ZENITH_COUNT.
func _zenith_cells(c: int) -> Array:
	var out := []
	for r in ROWS:
		if out.size() < ZENITH_COUNT and _scorchable(grid[r][c]) and not bool(grid[r][c].lit):
			out.append(Vector2i(c, r))
	return out


## The column that the noon sun picks: a random one with ZENITH_COUNT plain stones, else the one with the most (-1 = no stones).
func pick_zenith_col() -> int:
	var full := []
	var best := -1
	var best_n := 0
	for c in COLS:
		var n := _zenith_cells(c).size()
		if n == ZENITH_COUNT:
			full.append(c)
		if n > best_n:
			best_n = n
			best = c
	return best if full.is_empty() else int(full[rng.randi_range(0, full.size() - 1)])


## The noon sun lights the column and marks its highest stones: in ZENITH_TIME s the beam falls on the ones still in it.
func zenith(c: int) -> Array:
	if c < 0 or c >= COLS or zenith_col >= 0:
		return []
	var cells := _zenith_cells(c)
	if cells.is_empty():
		return []
	for p in cells:
		grid[p.y][p.x].lit = true
	zenith_col = c
	zenith_t = ZENITH_TIME
	return cells


## The light grows at the foot of the well; SUNRISE_TIME s later the whole stack rises one row.
func sunrise() -> void:
	sunrise_t = SUNRISE_TIME
	sunrise_wait = 0.0


## Ra never puts a stone in the top row: the stack only rises while the two highest rows are free.
func can_sunrise() -> bool:
	return running and not over and not push_active and not row_occupied(0) and not row_occupied(1) and not any_clearing()


## The Eye opens: for EYE_TIME s a move without a match costs a stone.
func open_eye() -> void:
	eye_left = EYE_TIME
	eye_rocks = 0


## A move without a match (`move_failed`: a long drag is one move, judged when the finger lets go).
func _eye_judges() -> void:
	if eye_left <= 0.0 or eye_rocks >= EYE_ROCKS or not running:
		return
	var pool := []
	for r in ROWS:
		for c in COLS:
			if _scorchable(grid[r][c]) and not bool(grid[r][c].lit) and float(grid[r][c].bound) <= 0.0 					and not (drag_active and Vector2i(c, r) == drag_cell):
				pool.append(Vector2i(c, r))
	# the rock never takes the last match that the board offers
	var had := _has_match_swap()
	while not pool.is_empty():
		var cell: Vector2i = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		var b = grid[cell.y][cell.x]
		b.sp = "scale"
		if had and not _has_match_swap():
			b.sp = ""
			continue
		b.hits = 0
		b.pop = POP_TIME
		eye_rocks += 1
		eye_struck.emit(cell)
		return


## Whether one swap that the player can do now would make a match (has_productive_swap also moves rocks and tied stones).
func _has_match_swap() -> bool:
	var hidden := _hide_arriving()
	var found := false
	for r in range(ROWS - 1, -1, -1):
		for c in COLS - 1:
			if not can_swap(r, c):
				continue
			var a = grid[r][c]
			var b = grid[r][c + 1]
			grid[r][c] = b
			grid[r][c + 1] = a
			var hit := not find_matches().is_empty()
			grid[r][c] = a
			grid[r][c + 1] = b
			if hit:
				found = true
				break
		if found:
			break
	_restore_arriving(hidden)
	return found


func _update_ra(delta: float) -> void:
	eye_left = maxf(0.0, eye_left - delta)
	if zenith_col >= 0:
		_update_zenith(delta)
	if sunrise_t > 0.0:
		sunrise_t = maxf(0.0, sunrise_t - delta)
		if sunrise_t <= 0.0:
			sunrise_wait = SUNRISE_WAIT
	if sunrise_wait <= 0.0:
		return
	if can_sunrise():
		sunrise_wait = 0.0
		var stop := rise_pause   # the stop time that the player earned is not lost (nor the march of the mummies)
		var march := walk_stop
		raise_now()
		rise_pause = stop
		walk_stop = march
		sunrise_ended.emit(true)
		return
	sunrise_wait = maxf(0.0, sunrise_wait - delta)
	if sunrise_wait <= 0.0:
		sunrise_ended.emit(false)


func _update_zenith(delta: float) -> void:
	zenith_t -= delta
	var fell := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or not bool(b.lit):
				continue
			if c != zenith_col:
				b.lit = false   # carried to another column: it walks out of the light for good
			elif zenith_t <= 0.0:
				b.lit = false
				if b.s == S.CLEAR or b.sp != "" or int(b.walk) != 0 or int(b.wrap_to) != 0 or bool(b.burn):
					continue   # matched in time, or already something else (a mummy of Anubis, a burned block)
				b.sp = "sand"
				b.sand_moves = 0
				b.pop = POP_TIME
				fell.append(Vector2i(c, r))
	if zenith_t <= 0.0:
		var col := zenith_col
		zenith_col = -1
		zenith_fell.emit(col, fell)


# ---------------- Curses of Set (creator, 2026-12-24) ----------------

## Plain resting block: idle, settled, no special / negative / interaction state and not already under a Set curse.
func _set_plain(b) -> bool:
	return b != null and b.s == S.IDLE and b.fy >= 0.0 and b.sp == "" \
		and int(b.get("drum", 0)) <= 0 and int(b.get("war_drum", 0)) <= 0 \
		and float(b.get("signal_t", 0.0)) <= 0.0 and int(b.get("order_lit", 0)) <= 0 \
		and float(b.get("scorch", 0.0)) <= 0.0 and float(b.get("bound", 0.0)) <= 0.0 \
		and int(b.get("walk", 0)) == 0 and int(b.get("wrap_to", 0)) == 0 \
		and not bool(b.get("burn", false)) and float(b.get("morph", 0.0)) <= 0.0


func _set_reserved(b) -> bool:
	for i in order_blocks.size():
		if order_blocks[i] != null and is_same(order_blocks[i], b):
			return true
	return false


func _count_set_plain() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and not _arriving(r, c) and _set_plain(b) and not _set_reserved(b):
				n += 1
	return n


func _pick_set_plain(count: int) -> Array:
	var pool := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and not _arriving(r, c) and _set_plain(b) and not _set_reserved(b):
				pool.append(Vector2i(c, r))
	var out := []
	while out.size() < count and not pool.is_empty():
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return out


## Whether a curse of Set has something to act on now.
func can_cast_set(curse: String) -> bool:
	if not running or over:
		return false
	match curse:
		"drumbeat":
			return _count_set_plain() >= 1
		"signal":
			return _count_set_plain() >= 3
		"mallet":
			if mallet_col >= 0:
				return false
			for c in COLS:
				if column_height(c) < ROWS - 1:
					return true
			return false
		"order":
			return order_stage == 0 and _count_set_plain() >= 3
	return true


func set_block_cell(b) -> Vector2i:
	if b == null:
		return Vector2i(-1, -1)
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != null and is_same(grid[r][c], b):
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func cast_drumbeat() -> bool:
	var cells := _pick_set_plain(1)
	if cells.is_empty():
		return false
	var p: Vector2i = cells[0]
	var b = grid[p.y][p.x]
	b.war_drum = DRUM_BEATS
	b.war_drum_t = DRUM_EVERY
	set_drumbeat_started.emit(p)
	return true


func tap_war_drum(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or int(b.get("war_drum", 0)) <= 0:
		return false
	b.war_drum = 0
	b.war_drum_t = 0.0
	b.pop = POP_TIME * 0.7
	set_drum_ended.emit(cell, "tap")
	return true


func cast_signal() -> bool:
	var cells := _pick_set_plain(3)
	if cells.size() < 3:
		return false
	for p in cells:
		signal_queue.append(grid[p.y][p.x])
	if signal_block == null and signal_t <= 0.0:
		_signal_begin_next()
	return true


func _signal_begin_next() -> void:
	while not signal_queue.is_empty():
		var b = signal_queue[0]
		if b == null:
			signal_queue.pop_front()
			continue
		var p := set_block_cell(b)
		if p.x < 0 or b.s == S.CLEAR:
			signal_queue.pop_front()
			continue
		if b.s == S.SWAP or b.s == S.FALL or b.fy < 0.0:
			return   # only moving: its turn waits at its block until it rests
		if not _set_plain(b):
			signal_queue.pop_front()
			continue
		signal_queue.pop_front()
		signal_cur = p
		signal_block = b
		signal_t = SIGNAL_TIME
		b.signal_t = SIGNAL_TIME
		set_signal_started.emit(p)
		return
	signal_cur = Vector2i(-1, -1)
	signal_block = null
	signal_t = 0.0


func tap_set_signal(cell: Vector2i) -> bool:
	if signal_block == null or signal_t <= 0.0:
		return false
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	if not is_same(grid[cell.y][cell.x], signal_block):
		return false
	signal_block.signal_t = 0.0
	set_signal_safe.emit(cell)
	signal_block = null
	signal_cur = Vector2i(-1, -1)
	signal_t = 0.0
	_signal_begin_next()
	return true


func cast_order() -> bool:
	var cells := _pick_set_plain(3)
	if cells.size() < 3:
		return false
	order_cells = cells
	order_blocks = []
	for p in cells:
		order_blocks.append(grid[p.y][p.x])
	order_stage = 1
	order_t = ORDER_GAP
	order_lit_n = 1
	order_taps = 0
	order_blocks[0].order_lit = 1
	set_order_started.emit(order_cells.duplicate())
	set_order_lit.emit(order_cells[0], 1)
	return true


func _order_index_of(b) -> int:
	for i in order_blocks.size():
		if order_blocks[i] != null and is_same(order_blocks[i], b):
			return i
	return -1


func _order_lost() -> bool:
	for b in order_blocks:
		if b == null:
			return true
		if set_block_cell(b).x < 0 or b.s == S.CLEAR:
			return true
	return false


## Keeps `order_cells` on the cells where the chosen blocks are now (a rise or a swap moves them).
func _refresh_order_cells() -> void:
	if order_blocks.is_empty():
		return
	var cells := []
	for b in order_blocks:
		cells.append(set_block_cell(b) if b != null else Vector2i(-1, -1))
	order_cells = cells


func _order_done_ok() -> void:
	_refresh_order_cells()
	var cells := order_cells.duplicate()
	for b in order_blocks:
		if b != null:
			b.order_lit = 0
			b.order_bonus = 1
	set_order_done.emit(true, cells, "done")
	order_stage = 0
	order_t = 0.0
	order_lit_n = 0
	order_taps = 0
	order_cells = []
	order_blocks = []


func _order_done_bad(reason: String) -> void:
	_refresh_order_cells()
	var cells := order_cells.duplicate()
	for b in order_blocks:
		if b != null:
			b.order_lit = 0
			if reason == "wrong":
				b.weak = int(b.weak) + 1
	set_order_done.emit(false, cells, reason)
	order_stage = 0
	order_t = 0.0
	order_lit_n = 0
	order_taps = 0
	order_cells = []
	order_blocks = []


func tap_set_order(b) -> bool:
	if order_stage != 2:
		return false
	var idx := _order_index_of(b)
	if idx < 0:
		return false
	if idx != order_taps:
		_order_done_bad("wrong")
		return true
	b.order_lit = 0
	order_taps += 1
	if order_taps >= order_lit_n:
		_order_done_ok()
	return true


func _pick_mallet_col() -> int:
	var low := ROWS + 1
	for c in COLS:
		low = mini(low, column_height(c))
	if low >= ROWS - 1:
		return -1
	var ties := []
	for c in COLS:
		if column_height(c) == low:
			ties.append(c)
	return int(ties[rng.randi_range(0, ties.size() - 1)])


func cast_mallet() -> bool:
	if mallet_col >= 0:
		return false
	var col := _pick_mallet_col()
	if col < 0:
		return false
	mallet_col = col
	mallet_left = MALLET_LIFTS
	mallet_t = 0.0
	set_mallet_started.emit(col)
	return true


## New active-symbol block at the bottom of column `c`, avoiding a ready match when any active symbol avoids it.
func _mallet_fill(c: int) -> void:
	var r := ROWS - 1
	var n := maxi(1, types)
	var order := []
	for t in n:
		order.append(t)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = order[i]
		order[i] = order[j]
		order[j] = tmp
	var cell := Vector2i(c, r)
	for t in order:
		grid[r][c] = new_block(int(t))
		if not find_matches().has(cell):
			return


func _mallet_step(c: int) -> bool:
	if c < 0 or c >= COLS or grid[0][c] != null or grid[1][c] != null:
		return false
	for r in ROWS:
		var b = grid[r][c]
		if b != null and (b.s != S.IDLE or b.fy < 0.0):
			return false
	for r in range(0, ROWS - 1):
		grid[r][c] = grid[r + 1][c]
	grid[ROWS - 1][c] = null
	_mallet_fill(c)
	if drag_active and drag_cell.x == c:
		drag_cell.y -= 1
		if drag_cell.y < 0:
			drag_active = false
	if _seal_tap_cell.x == c:
		_seal_tap_cell.y -= 1
	mallet_rises += 1
	return true


func _update_set(delta: float) -> void:
	# drumbeat: each war drum beats every 4 s of board time, 3 times
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null:
				continue
			if int(b.get("war_drum", 0)) > 0:
				if b.s == S.CLEAR:
					b.war_drum = 0
					b.war_drum_t = 0.0
					set_drum_ended.emit(Vector2i(c, r), "clear")
				else:
					b.war_drum_t = float(b.war_drum_t) - delta
					if b.war_drum_t <= 0.0:
						var beat_cells := []
						for dx in [-1, 0, 1]:
							for dy in [-1, 0, 1]:
								if dx == 0 and dy == 0:
									continue
								var q := Vector2i(c + dx, r + dy)
								if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
									continue
								var nb = grid[q.y][q.x]
								if nb != null:
									nb.weak = int(nb.weak) + 1
									beat_cells.append(q)
						b.war_drum = int(b.war_drum) - 1
						b.war_drum_t = DRUM_EVERY if int(b.war_drum) > 0 else 0.0
						set_drum_beat.emit(Vector2i(c, r), beat_cells)
						if int(b.war_drum) <= 0:
							set_drum_ended.emit(Vector2i(c, r), "done")
	# signal: 3 seconds per block, one after another
	if signal_block == null and signal_t > 0.0:
		if signal_cur.x >= 0 and signal_cur.x < COLS and signal_cur.y >= 0 and signal_cur.y < ROWS:
			var rb = grid[signal_cur.y][signal_cur.x]
			if rb != null and rb.s != S.CLEAR and rb.sp == "":
				signal_block = rb
				rb.signal_t = signal_t
			else:
				signal_t = 0.0
				signal_cur = Vector2i(-1, -1)
				_signal_begin_next()
		else:
			signal_t = 0.0
			signal_cur = Vector2i(-1, -1)
			_signal_begin_next()
	if signal_block != null:
		var cell_now := set_block_cell(signal_block)
		if cell_now.x < 0 or signal_block.s == S.CLEAR or signal_block.sp != "" \
				or int(signal_block.get("walk", 0)) != 0 or int(signal_block.get("wrap_to", 0)) != 0:
			var skipped := signal_cur
			signal_block.signal_t = 0.0
			signal_block = null
			signal_cur = Vector2i(-1, -1)
			signal_t = 0.0
			set_signal_skipped.emit(skipped)
			_signal_begin_next()
		elif signal_block.s == S.SWAP or signal_block.s == S.FALL or signal_block.fy < 0.0:
			signal_cur = cell_now   # only moving: it waits at its new cell until it rests
		else:
			signal_cur = cell_now
			signal_t = maxf(0.0, signal_t - delta)
			signal_block.signal_t = signal_t
			if signal_t <= 0.0:
				var turned = signal_block
				turned.sp = "scale"
				turned.hits = 0
				turned.pop = POP_TIME
				turned.signal_t = 0.0
				set_signal_turned.emit(cell_now)
				signal_block = null
				signal_cur = Vector2i(-1, -1)
				signal_t = 0.0
				_signal_begin_next()
	elif not signal_queue.is_empty() and signal_t <= 0.0:
		_signal_begin_next()
	# order: light up 0.6 s apart, then 6 s to tap them in the same order
	if order_stage != 0:
		if order_blocks.is_empty() and not order_cells.is_empty():
			for p in order_cells:
				if p.x >= 0 and p.x < COLS and p.y >= 0 and p.y < ROWS:
					order_blocks.append(grid[p.y][p.x])
				else:
					order_blocks.append(null)
		_refresh_order_cells()
		if _order_lost():
			_order_done_bad("gone")
		elif order_stage == 1:
			order_t = maxf(0.0, order_t - delta)
			if order_t <= 0.0:
				var i := order_lit_n
				if i < order_cells.size() and i < order_blocks.size() and order_blocks[i] != null:
					order_blocks[i].order_lit = i + 1
					set_order_lit.emit(order_cells[i], i + 1)
					order_lit_n = i + 1
				if order_lit_n >= ORDER_COUNT:
					order_stage = 2
					order_t = ORDER_TIME
				else:
					order_t = ORDER_GAP
		elif order_stage == 2:
			order_t = maxf(0.0, order_t - delta)
			if order_t <= 0.0:
				_order_done_bad("timeout")
	# mallet: that column alone rises twice, one cell at a time
	if mallet_col >= 0:
		var busy := false
		for r in ROWS:
			var mb = grid[r][mallet_col]
			if mb != null and (mb.s != S.IDLE or mb.fy < 0.0):
				busy = true
				break
		if not busy:
			mallet_t = maxf(0.0, mallet_t - delta)
			if mallet_t <= 0.0:
				var mc := mallet_col
				if _mallet_step(mc):
					mallet_left -= 1
					set_mallet_rise.emit(mc, MALLET_LIFTS - mallet_left)
					if mallet_left <= 0:
						mallet_col = -1
						mallet_left = 0
						mallet_t = 0.0
						set_mallet_ended.emit(mc)
					else:
						mallet_t = MALLET_STEP
				else:
					mallet_col = -1
					mallet_left = 0
					mallet_t = 0.0
					set_mallet_ended.emit(mc)


## Points of a match after curses and Horus's spells: weak takes 15 % of a cell's share, order_bonus adds 200,
## a puppet match adds 150, a snapped snare adds 200 and Horus's first pulled match multiplies by x1.5.
func apply_match_bonuses(pts: float) -> float:
	var out := pts * (1.0 - last_match_weak_share) + float(last_match_order_points) \
		+ float(last_match_puppet_points) + float(last_match_snare_points)
	return out * last_match_pull_mult


func clear_set_state() -> void:
	mallet_col = -1
	mallet_left = 0
	mallet_t = 0.0
	mallet_rises = 0
	signal_queue.clear()
	signal_cur = Vector2i(-1, -1)
	signal_t = 0.0
	signal_block = null
	order_cells.clear()
	order_blocks.clear()
	order_stage = 0
	order_t = 0.0
	order_lit_n = 0
	order_taps = 0
	last_match_weak_share = 0.0
	last_match_order_points = 0


func reacquire_set_blocks() -> void:
	signal_block = null
	if signal_cur.x >= 0 and signal_cur.x < COLS and signal_cur.y >= 0 and signal_cur.y < ROWS:
		signal_block = grid[signal_cur.y][signal_cur.x]
	var queued := []
	for v in signal_queue:
		if v is Vector2i:
			if v.x >= 0 and v.x < COLS and v.y >= 0 and v.y < ROWS:
				queued.append(grid[v.y][v.x])
		else:
			queued.append(v)
	signal_queue = queued
	order_blocks = []
	for p in order_cells:
		if p is Vector2i and p.x >= 0 and p.x < COLS and p.y >= 0 and p.y < ROWS:
			order_blocks.append(grid[p.y][p.x])
		else:
			order_blocks.append(null)


func _set_tappable(b) -> bool:
	if b == null:
		return false
	if int(b.get("war_drum", 0)) > 0:
		return true
	if signal_t > 0.0 and signal_block != null and is_same(b, signal_block):
		return true
	return order_stage == 2 and _order_index_of(b) >= 0


func war_drum_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("war_drum", 0)) > 0:
				n += 1
	return n


func war_drum_beats() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null:
				n += int(b.get("war_drum", 0))
	return n


func weak_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("weak", 0)) > 0:
				n += 1
	return n


func weak_total() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null:
				n += int(b.get("weak", 0))
	return n


func set_scale_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "scale":
				n += 1
	return n


func signal_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and float(b.get("signal_t", 0.0)) > 0.0:
				n += 1
	return n


func order_lit_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("order_lit", 0)) > 0:
				n += 1
	return n


func order_bonus_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("order_bonus", 0)) > 0:
				n += 1
	return n


# ---------------- Red mummies ----------------
# A red mummy is a fully wrapped block (sp == "mummy") that never matches normal symbols and only slides sideways into an
# empty cell like the other heavy blocks; a press without dragging counts as one tap.
# It is destroyed by 5 taps (reuses `hits`, same as Apep's rock), by any match orthogonally next to it, or by
# powers/spells. Every MUMMY_CYCLE seconds of board time an idle mummy shakes from MUMMY_WARN on and then swaps
# with a safe orthogonal neighbour, never creating a match and never counting as a player move.

## True while a red mummy is in the warning half of its cycle (elapsed >= MUMMY_WARN, before its self-move).
func mummy_shake(b) -> bool:
	return b != null and b.sp == "mummy" and b.s == S.IDLE and float(b.get("mummy_t", 0.0)) >= mummy_cycle(b) * MUMMY_WARN / MUMMY_CYCLE


## Seconds between two moves of this mummy: MUMMY_CYCLE, or half of it for the blue ones on fire.
## `mummy_speed` (daily modifiers 13 / 14) speeds up the red ones; the blue ones only follow when it passes their own speed.
func mummy_cycle(b) -> float:
	return MUMMY_CYCLE / (maxf(FIRE_MUMMY_SPEED, mummy_speed) if bool(b.get("fire", false)) else mummy_speed)


func mummy_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "mummy":
				n += 1
	return n


## Draws the columns of `count` mummies that are still to fall.
func pick_mummy_cols(count: int) -> Array:
	var cols := range(COLS).filter(func(c): return column_top(c) != 0)
	var out := []
	while out.size() < count and not cols.is_empty():
		out.append(cols.pop_at(rng.randi_range(0, cols.size() - 1)))
	return out


## Where a mummy starts, in board px, when a comet burst over its column: in the burst, or right above a pile that reaches it.
func _mummy_burst_start(c: int) -> float:
	var top := column_top(c)
	return minf(MUMMY_BURST_Y, CELL * (float(ROWS if top < 0 else top) - 1.5))


## Red mummies fall from the sky on top of random non-full columns, entering above the well with a negative `fy`
## and settling by the normal gravity/visual path. Returns how many were created. `at`: columns drawn before with
## pick_mummy_cols (the boss's comets fly to them); those mummies come out of the burst, and a column that filled up
## meanwhile is drawn again.
func drop_mummies(count: int, fire := false, at: Array = [], only: Array = []) -> int:
	var cols := []
	for c in COLS:
		if not only.is_empty() and not only.has(c):
			continue
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	var marked := at.filter(func(c): return cols.has(c))
	while made < count and not cols.is_empty():
		var burst := not marked.is_empty()
		var c: int = marked.pop_front() if burst else cols[rng.randi_range(0, cols.size() - 1)]
		cols.erase(c)
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "mummy"
		b.fire = fire
		b.sky = true
		b.fy = _mummy_burst_start(c) - CELL * (float(r) + 0.5) if burst else -CELL * float(r + 2)
		b.pop = POP_TIME
		b.mummy_t = 0.0
		grid[r][c] = b
		made += 1
	return made


## Negative sand blocks fall from the sky on top of random non-full columns, entering above the well with a negative
## `fy` like the mummies. They are swappable and match with their own symbol like normal blocks (creator's correction,
## 2026-12-20); each player swap wears them (3 swaps crumble them) and a falling block landing on one crushes it.
## Returns how many were created.
func drop_sand(count: int, only: Array = []) -> int:
	var cols := []
	for c in COLS:
		if not only.is_empty() and not only.has(c):
			continue
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "sand"
		b.sky = true
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		b.sand_moves = 0
		grid[r][c] = b
		made += 1
	return made


func sand_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "sand":
				n += 1
	return n


## Drops negative seal blocks from the sky on top of random non-full columns (own wave): universal grey stone
## blocks with no figure and no symbol colour. They fall like any block and stay until tapped 6 times.
func drop_seal(count: int, only: Array = []) -> int:
	var cols := []
	for c in COLS:
		if not only.is_empty() and not only.has(c):
			continue
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "seal"
		b.hits = 0
		b.sky = true
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		grid[r][c] = b
		made += 1
	return made


func seal_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "seal":
				n += 1
	return n


## Drops special ink blocks from the sky on top of random non-full columns (own wave, like sand and seal).
## Returns how many were created. They are swappable, match with any symbol and are destroyed by spells/powers.
func drop_ink(count: int) -> int:
	var cols := []
	for c in COLS:
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "ink"
		b.sky = true
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		grid[r][c] = b
		made += 1
	return made


func ink_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "ink":
				n += 1
	return n


## Drops negative metal blocks from the sky on top of random non-full columns (own wave). They come in FALLING, so each
## one crushes the block on top of its column when it arrives. Returns how many were created.
func drop_metal(count: int, only: Array = []) -> int:
	var cols := []
	for c in COLS:
		if not only.is_empty() and not only.has(c):
			continue
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "metal"
		b.s = S.FALL
		b.sky = true
		b.fy = -CELL * float(r + 2)
		grid[r][c] = b
		made += 1
	return made


func metal_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "metal":
				n += 1
	return n


# ---------------- Special chameleon block (creator, 2026-12-22) ----------------

## Drops chameleon blocks from the sky on top of random non-full columns (own wave, like the ink). Each one has its own symbol,
## is dragged like a normal stone and matches with that symbol. Returns how many were created.
func drop_chameleon(count: int) -> int:
	var cols := range(COLS).filter(func(c): return column_top(c) != 0)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "chameleon"
		b.sky = true
		grid[r][c] = b
		if find_matches().has(Vector2i(c, r)) or _wildcard_ready():
			b.t = _chameleon_symbol(Vector2i(c, r))   # it never lands as a ready match
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		made += 1
	return made


func chameleon_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "chameleon":
				n += 1
	return n


## Matches this block can still survive (0 for every other kind).
func chameleon_lives(b) -> int:
	return maxi(0, CHAMELEON_LIVES - int(b.hits)) if b != null and b.sp == "chameleon" else 0


## The next symbol of the chameleon at `cell`: never the one it has, never one that makes a ready match where it stands. In the
## very rare corner where every other symbol would, any of them.
func _chameleon_symbol(cell: Vector2i) -> int:
	var b = grid[cell.y][cell.x]
	var old := int(b.t)
	var pool := range(types).filter(func(t): return t != old)
	var safe := []
	_see_morphs = true
	for t in pool:
		b.t = t
		if not find_matches().has(cell) and not _wildcard_ready():
			safe.append(t)
	_see_morphs = false
	b.t = old
	var from: Array = safe if not safe.is_empty() else pool
	return int(from[rng.randi_range(0, from.size() - 1)])


func _chameleon_change(cell: Vector2i) -> void:
	var b = grid[cell.y][cell.x]
	var from_t := int(b.t)
	b.t = _chameleon_symbol(cell)
	b.hits = int(b.hits) + 1
	b.pop = POP_TIME
	b.morph = CHAMELEON_TURN_TIME
	if _seal_tap_cell == cell:
		_seal_tap_cell = Vector2i(-1, -1)   # the finger went down on the symbol it had: letting go does not spend the new one
	var cracked := 0   # it is part of the match: it cracks Apep's rocks next to it like the stones that left
	for d in MUMMY_DIRS:
		var q: Vector2i = cell + d
		if q.x >= 0 and q.x < COLS and q.y >= 0 and q.y < ROWS and grid[q.y][q.x] != null and grid[q.y][q.x].s == S.IDLE:
			cracked += _crack(grid[q.y][q.x])
	if cracked > 0:
		scales_cracked.emit(cracked, chain)
	chameleon_changed.emit(cell, from_t, int(b.t), int(b.hits))


## A tap (press and release without dragging) spends the chameleon: it becomes a plain block of another symbol. If that closes a
## line, the line clears as a chain.
func tap_chameleon(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.sp != "chameleon" or b.s != S.IDLE or b.fy < 0.0 or float(b.morph) > 0.0 or float(b.bound) > 0.0:
		return false
	var from_t := int(b.t)
	b.t = (from_t + rng.randi_range(1, types - 1)) % types
	b.sp = ""
	b.hits = 0
	b.pop = POP_TIME
	b.morph = CHAMELEON_TAP_TIME
	chameleon_tapped.emit(cell, from_t, int(b.t))
	return true


## Chameleons finish changing: from then on the new symbol matches. A line closed by a tapped one (now a plain block) is a chain.
func _update_morphs(delta: float) -> void:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and float(b.morph) > 0.0:
				b.morph = maxf(0.0, float(b.morph) - delta)
				if b.morph <= 0.0 and b.s != S.CLEAR and b.sp == "":
					b.chain = true


## Idle settled ink blocks (the ones that paint), row-major.
func ink_origins() -> Array:
	var out := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "ink" and b.s == S.IDLE and b.fy >= 0.0:
				out.append(Vector2i(c, r))
	return out


## A neighbour the ink can paint: idle, settled, not empty, not negative (mummy, rock, sand, seal, metal), not another
## ink block and not an Anubis walker/wrap. Special blocks (gold, coin, wild, radiant, light burst) are valid:
## they become plain blocks (creator, 2026-12-21).
func _ink_paintable(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.s != S.IDLE or b.fy < 0.0:
		return false
	if String(b.sp) in ["mummy", "scale", "sand", "seal", "ink", "metal"]:
		return false
	if int(b.get("walk", 0)) != 0 or int(b.get("wrap_to", 0)) != 0:
		return false
	return true


## Global ink clock: starts when the first ink block lands, pulses every INK_PULSE s, stops when none is left.
func _update_ink(delta: float) -> void:
	if not running:
		return
	var origins := ink_origins()
	if ink_count() == 0:
		ink_clock = 0.0
		_ink_charged = false
	elif not origins.is_empty():
		ink_clock += delta
		if not _ink_charged and ink_clock >= INK_PULSE - INK_CHARGE:
			_ink_charged = true
			ink_charging.emit(origins)
		if ink_clock >= INK_PULSE:
			ink_clock = 0.0
			_ink_charged = false
			_ink_fire(origins)
	var keep := []
	for rec in _ink_pending:
		rec.delay = float(rec.delay) - delta
		if float(rec.delay) <= 0.0:
			_ink_apply(rec.cell, int(rec.to_t))
		else:
			keep.append(rec)
	_ink_pending = keep


func _ink_fire(origins: Array) -> void:
	var lateral := {}
	var diagonal := {}
	for o in origins:
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var q: Vector2i = o + Vector2i(dx, dy)
				if not _ink_paintable(q):
					continue
				if dx == 0 or dy == 0:
					lateral[q] = true
				else:
					diagonal[q] = true
	for q in lateral:
		diagonal.erase(q)
	ink_fired.emit(origins, lateral.keys(), diagonal.keys())
	for q in lateral:
		_ink_apply(q, rng.randi_range(0, types - 1))
	for q in diagonal:
		_ink_pending.append({"cell": q, "to_t": rng.randi_range(0, types - 1), "delay": INK_DIAG_DELAY})


## Paints one neighbour: a random symbol (it may repeat the old one) and a plain block (no special type).
func _ink_apply(cell: Vector2i, to_t: int) -> void:
	if not _ink_paintable(cell):
		return
	var b = grid[cell.y][cell.x]
	var from_t := int(b.t)
	var from_sp := String(b.sp)
	b.t = to_t
	b.sp = ""
	b.coin = false
	b.hits = 0
	b.pop = POP_TIME
	b.chain = true
	ink_painted.emit(cell, from_t, from_sp, to_t)


## Taps a seal block (only while idle and settled). Each tap emits seal_hit(cell, hits, false); the last tap (seal_hits)
## removes it from the grid, emits seal_hit(cell, hits, true) and seal_broken([cell], "tap"), and the blocks above fall.
func tap_seal(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.sp != "seal" or b.s != S.IDLE or b.fy < 0.0:
		return false
	_shield_spend(cell, b, seal_hits)
	b.hits = int(b.get("hits", 0)) + 1
	b.pop = POP_TIME * 0.7
	if b.hits >= seal_hits:
		_remember_destroyed(b)
		grid[cell.y][cell.x] = null
		b.pop = 0.0
		seal_hit.emit(cell, b.hits, true)
		seal_broken.emit([cell], "tap")
	else:
		seal_hit.emit(cell, b.hits, false)
	return true


## Taps a red mummy: only while idle. The last tap (mummy_hits) removes it from the grid (`grid[r][c] = null`), the blocks
## above fall, and both mummy_hit and mummies_removed ("tap") are emitted.
func tap_mummy(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.sp != "mummy" or b.s != S.IDLE or (bool(b.get("sky", false)) and b.fy < 0.0) or _arriving(cell.y, cell.x):
		return false
	_shield_spend(cell, b, mummy_hits)
	b.hits = int(b.get("hits", 0)) + 1
	b.pop = POP_TIME * 0.7
	if b.hits >= mummy_hits:
		_remember_destroyed(b)
		grid[cell.y][cell.x] = null
		b.mummy_t = 0.0
		mummy_hit.emit(cell, b.hits, true)
		mummies_removed.emit([cell], "tap")
	else:
		mummy_hit.emit(cell, b.hits, false)
	return true


## Advances the self-move cycle of every red mummy. Called from step(delta), the same time path tests use
## (`run_for` calls step). The timer only advances while the board is running and the mummy is idle and settled
## (`fy >= 0`), and resets on landing, on entering/leaving a swap, and whenever the mummy is not idle.
func _update_mummies(delta: float) -> void:
	if not running:
		return
	var due := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.sp != "mummy":
				continue
			if b.s != S.IDLE or b.fy < 0.0:
				b.mummy_t = 0.0
				b.throw_armed = false
				b.mummy_target = Vector2i(-1, -1)
				continue
			b.mummy_t = float(b.get("mummy_t", 0.0)) + delta
			var cell := Vector2i(c, r)
			var armed := bool(b.get("throw_armed", false))
			if armed and not _mummy_target_ok(cell, b.mummy_target):
				# the partner stopped being safe during the throw window: drop the lock (no swap with it)
				b.throw_armed = false
				b.mummy_target = Vector2i(-1, -1)
				armed = false
			if not armed and b.mummy_t >= mummy_cycle(b) - MUMMY_THROW:
				var safe := _mummy_safe_targets(cell)
				if not safe.is_empty():
					var pick: Vector2i = safe[rng.randi_range(0, safe.size() - 1)]
					b.mummy_target = pick
					b.throw_armed = true
					mummy_throw_started.emit(cell, pick)
			if b.mummy_t >= mummy_cycle(b):
				due.append(cell)
	for cell in due:
		var b = grid[cell.y][cell.x]
		if b == null or b.sp != "mummy" or b.s != S.IDLE:
			continue
		var preferred := Vector2i(-1, -1)
		if bool(b.get("throw_armed", false)):
			preferred = b.mummy_target
		b.mummy_t = 0.0
		b.throw_armed = false
		b.mummy_target = Vector2i(-1, -1)
		_mummy_auto_move(cell, preferred)


## A swap partner for a red mummy must be an idle, settled, matchable block: not empty, not a scale, not
## another mummy, not a sand block, not a falling/swapping/clearing block, and not still dropping in from the sky (`fy < 0`).
func _mummy_partner_ok(b) -> bool:
	if b == null or b.s != S.IDLE:
		return false
	if b.sp == "scale" or b.sp == "mummy" or b.sp == "sand" or b.sp == "seal" or b.sp == "ink" or b.sp == "metal":
		return false
	if b.fy < 0.0:
		return false
	return true


## Safe orthogonal partners for the mummy at `cell`: idle, settled, matchable neighbours whose swap would
## not create a match (including a wildcard completing a pair).
func _mummy_safe_targets(cell: Vector2i) -> Array:
	var safe := []
	for d in MUMMY_DIRS:
		var q: Vector2i = cell + d
		if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
			continue
		if not _mummy_partner_ok(grid[q.y][q.x]):
			continue
		if _swap_would_match(cell, q):
			continue
		safe.append(q)
	return safe


## True while `target` is still an orthogonal safe partner of the mummy at `cell` (lock validation).
func _mummy_target_ok(cell: Vector2i, target: Vector2i) -> bool:
	if target.x < 0 or target.x >= COLS or target.y < 0 or target.y >= ROWS:
		return false
	var d := target - cell
	if absi(d.x) + absi(d.y) != 1:
		return false
	if not _mummy_partner_ok(grid[target.y][target.x]):
		return false
	return not _swap_would_match(cell, target)


## Tries the automatic orthogonal swap for the mummy at `cell`; if no neighbour is safe the mummy stays put
## (the caller already reset its timer, so the next cycle warns again). `preferred` is the partner locked
## when the bandage throw started; it is used when it is still a safe orthogonal partner, otherwise a safe
## neighbour is picked now. Returns true when it moved. A finger holding this mummy counts the tap first (when
## it has not moved yet), lets the mummy go and never ends up holding the neighbour.
func _mummy_auto_move(cell: Vector2i, preferred := Vector2i(-1, -1)) -> bool:
	var target := Vector2i(-1, -1)
	if preferred.x >= 0 and _mummy_target_ok(cell, preferred):
		target = preferred
	else:
		var safe := _mummy_safe_targets(cell)
		if safe.is_empty():
			return false
		target = safe[rng.randi_range(0, safe.size() - 1)]
	if drag_active and drag_cell == cell:
		if _seal_tap_cell == cell and not _seal_tap_moved:
			tap_mummy(cell)
			if grid[cell.y][cell.x] == null:
				_drop_drag()
				_seal_tap_moved = false
				_close_drag()
				return false
		_drop_drag()
		_seal_tap_moved = false
		_close_drag()
	_swap_blocks_animated(cell, target)
	mummy_moved.emit(cell, target)
	return true


## Simulates swapping the blocks at two cells and reports whether the result would form a match (lines of 3+,
## including one created by a wildcard completing a pair). Restores the grid before returning.
func _swap_would_match(a_cell: Vector2i, b_cell: Vector2i) -> bool:
	var a = grid[a_cell.y][a_cell.x]
	var b = grid[b_cell.y][b_cell.x]
	grid[a_cell.y][a_cell.x] = b
	grid[b_cell.y][b_cell.x] = a
	var risky := not find_matches().is_empty() or _wildcard_ready()
	grid[a_cell.y][a_cell.x] = a
	grid[b_cell.y][b_cell.x] = b
	return risky


## True when some idle wildcard would complete a same-symbol pair on the current grid (read-only twin of
## _resolve_wildcards, used to keep mummy swaps from creating a match on the next step).
func _wildcard_ready() -> bool:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s != S.IDLE or b.sp != "wild":
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var pairs := [
					[Vector2i(c - d.x, r - d.y), Vector2i(c + d.x, r + d.y)],
					[Vector2i(c - d.x, r - d.y), Vector2i(c - d.x * 2, r - d.y * 2)],
					[Vector2i(c + d.x, r + d.y), Vector2i(c + d.x * 2, r + d.y * 2)],
				]
				for pair in pairs:
					var p1: Vector2i = pair[0]
					var p2: Vector2i = pair[1]
					if p1.x < 0 or p1.x >= COLS or p1.y < 0 or p1.y >= ROWS:
						continue
					if p2.x < 0 or p2.x >= COLS or p2.y < 0 or p2.y >= ROWS:
						continue
					if _pair_type(grid[p1.y][p1.x], grid[p2.y][p2.x]) >= 0:
						return true
	return false


## Swaps two blocks with the existing SWAP animation (sx/sx0 for horizontal, sy/sy0 for vertical) and WITHOUT
## registering a player move: no _note_player_move, no move_failed, no sequence/last_clear_from_move credit.
func _swap_blocks_animated(from: Vector2i, to: Vector2i, dur: float = SWAP_TIME) -> void:
	var a = grid[from.y][from.x]
	var b = grid[to.y][to.x]
	grid[from.y][from.x] = b
	grid[to.y][to.x] = a
	var dx := float(to.x - from.x)
	var dy := float(to.y - from.y)
	if a != null:
		a.s = S.SWAP
		a.timer = dur
		a.sw_dur = dur
		a.sx0 = -CELL * dx
		a.sx = a.sx0
		a.sy0 = -CELL * dy
		a.sy = a.sy0
	if b != null:
		b.s = S.SWAP
		b.timer = dur
		b.sw_dur = dur
		b.sx0 = CELL * dx
		b.sx = b.sx0
		b.sy0 = CELL * dy
		b.sy = b.sy0


## Unique red mummy cells orthogonally adjacent (4 neighbours, never diagonal) to any cell in `cells`.
func _adjacent_mummies(cells: Array) -> Array:
	var out := []
	var seen := {}
	for p in cells:
		for d in MUMMY_DIRS:
			var q: Vector2i = p + d
			if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
				continue
			if seen.has(q):
				continue
			var nb = grid[q.y][q.x]
			if nb != null and nb.sp == "mummy" and nb.s != S.CLEAR:
				seen[q] = true
				out.append(q)
	return out


## Marks red mummies as CLEAR with `cause` ("match"/"power") so _update_clears removes them, emits
## mummies_removed and lets the blocks above fall (marking their chain flags) just like normal cleared blocks.
func _mark_mummy_clear(cells: Array, cause: String) -> void:
	for p in cells:
		var b = grid[p.y][p.x]
		if b == null or b.sp != "mummy":
			continue
		# Same timer for every mummy in the batch so they are removed in the same _update_clears pass and
		# reported together in one mummies_removed(cells, cause) signal.
		b.s = S.CLEAR
		b.timer = CLEAR_TIME
		b.fx_total = FX_TIME
		b.fx_t = FX_TIME
		b.mode = ""
		b.chain = false
		b.fall = 0.0
		b.sx = 0.0
		b.sx0 = 0.0
		b.sy = 0.0
		b.sy0 = 0.0
		b.pop = POP_TIME
		b.mummy_cause = cause


# =====================================================================================================
# Anubis spell mechanics (creator, 2026-12-19)
# =====================================================================================================

## Records a block that left the board (for Anubis spell 3, Ankh do Retorno).
func _remember_destroyed(b) -> void:
	if b == null:
		return
	if b.sp != "":
		special_gone.emit("mummyblue" if b.sp == "mummy" and bool(b.get("fire", false)) else String(b.sp))
	destroyed_history.append({"t": int(b.t), "sp": String(b.sp)})
	while destroyed_history.size() > HISTORY_MAX:
		destroyed_history.pop_front()


## Last `n` destroyed blocks, oldest -> newest. Special blocks (sp != "") only when `include_specials`.
func recent_destroyed(n: int, include_specials: bool) -> Array:
	var out := []
	for i in range(destroyed_history.size() - 1, -1, -1):
		var rec: Dictionary = destroyed_history[i]
		if String(rec.get("sp", "")) != "" and not include_specials:
			continue
		out.append({"t": int(rec.get("t", 0)), "sp": String(rec.get("sp", ""))})
		if out.size() >= n:
			break
	out.reverse()
	return out


## Replaces an idle settled block with a fresh block built from `rec` ({t, sp}) - Anubis spell 3 (Ankh).
func replace_block_with(cell: Vector2i, rec: Dictionary) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var old = grid[cell.y][cell.x]
	if old == null or old.s != S.IDLE or old.fy < 0.0:
		return false
	var nb = new_block(int(rec.get("t", 0)))
	nb.sp = String(rec.get("sp", ""))
	if nb.sp == "mummy":
		nb.mummy_t = 0.0
	nb.pop = POP_TIME
	grid[cell.y][cell.x] = nb
	return true


# ---------------- Anubis spell 1: walking mummies ----------------

## True while `cell` holds a block spell 1 (Múmia Viajante) can target: idle settled blocks except coins, chameleons and
## red mummies, Apep rocks, sand, seals, ink and metal blocks. Wildcards, radiant and gold are allowed; metal and sand are
## allowed and stay metal/sand walking mummies (they keep their symbol).
func can_mummy_target(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.s != S.IDLE or b.fy < 0.0:
		return false
	if int(b.get("walk", 0)) != 0 or int(b.get("wrap_to", 0)) != 0:
		return false
	return not (String(b.sp) in ["coin", "mummy", "scale", "seal", "ink", "chameleon"] or b.sp in SHOP_SPS)


## Idle negative blocks on the board (red mummies, Apep rocks, sand, seal and metal blocks), row-major, for Lv.3 conversion.
func negative_cells() -> Array:
	var out := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.fy >= 0.0 and (b.sp == "mummy" or b.sp == "scale" or b.sp == "sand" or b.sp == "seal" or b.sp == "metal"):
				out.append(Vector2i(c, r))
	return out


## Starts Anubis spell 1 on a block: it is wrapped in bandages for WRAP_TIME (1.5 s) and only then becomes a
## walking mummy. Colored target: bands in its own colour, walks to close a match of its colour (sp "").
## Wildcard target or a negative block (`white`): wrapped for a white universal mummy (sp becomes "wild" at the
## end of the wrap so the wildcard resolution closes any pair when it arrives).
func make_walk_mummy(cell: Vector2i, white: bool = false) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.s != S.IDLE or b.fy < 0.0:
		return false
	if int(b.get("wrap_to", 0)) != 0 or int(b.get("walk", 0)) != 0:
		return false
	var to := 0
	if white:
		if not (b.sp == "mummy" or b.sp == "scale" or b.sp == "sand" or b.sp == "seal" or b.sp == "metal"):
			return false
		to = 2
	elif b.sp == "wild":
		to = 2
	else:
		if not can_mummy_target(cell):
			return false
		to = 1
	b.wrap_to = to
	b.scorch = 0.0   # the linen puts out the burn of the boss: a mummy that walks never hardens
	b.wrap_t = WRAP_TIME
	b.mode = ""
	b.pop = POP_TIME
	return true


## Daily modifier 9: crimson linen closes over a plain block for WRAP_TIME and it becomes a red mummy, unless a match takes
## it first.
func make_red_mummy(cell: Vector2i) -> bool:
	var b = grid[cell.y][cell.x]
	if not _scorchable(b):
		return false
	b.wrap_to = 3
	b.wrap_t = WRAP_TIME
	b.mode = ""
	b.pop = POP_TIME
	return true


## Finishes the bandaging animation: the block becomes the walking mummy (white universal if wrap_to == 2) or a red mummy
## (wrap_to == 3).
func _finish_wrap(cell: Vector2i, b) -> void:
	var to := int(b.get("wrap_to", 0))
	b.wrap_to = 0
	b.wrap_t = 0.0
	b.coin = false
	if to == 3:
		b.sp = "mummy"
		b.hits = 0
		b.mummy_t = 0.0
		b.throw_armed = false
		b.mummy_target = Vector2i(-1, -1)
		b.pop = POP_TIME
		if drag_active and drag_cell == cell:
			_drop_drag()
		mummy_wrapped.emit(cell)
		return
	if to == 2:
		b.sp = "wild"
		b.hits = 0
		b.crack_t = 0.0
		b.mummy_t = 0.0
		b.throw_armed = false
		b.mummy_target = Vector2i(-1, -1)
		b.walk = 2
	else:
		if not (String(b.sp) in ["metal", "sand"]):
			b.sp = ""
		if String(b.sp) == "sand":
			b.sand_moves = 0
		elif String(b.sp) == "metal":
			b.metal_spent = false
		b.walk = 1
	b.walk_t = WALK_FIRST
	b.pop = POP_TIME
	walker_ready.emit(cell, to == 2)


## True while walking mummies may march: a rise stop (or the one Restless Sands took away), or the walk window of a recent
## match. The only question the board, the pose of the pieces and the sounds ask about it.
func walk_active() -> bool:
	return rise_pause > 0.0 or walk_stop > 0.0 or walk_window > 0.0


func walk_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("walk", 0)) != 0:
				n += 1
	return n


func wrap_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("wrap_to", 0)) != 0:
				n += 1
	return n


func _update_walk_mummies(delta: float) -> void:
	if not running:
		return
	# 1) bandaging animation: an independent 1.5 s beat right after the cast, before the mummy exists
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or int(b.get("wrap_to", 0)) == 0:
				continue
			b.wrap_t = maxf(0.0, float(b.get("wrap_t", 0.0)) - delta)
			if b.wrap_t <= 0.0:
				_finish_wrap(Vector2i(c, r), b)
	# 2) walking only happens during the rise stop (time stop) or the short walk window opened by a match
	if not walk_active():
		for r in ROWS:
			for c in COLS:
				var b2 = grid[r][c]
				if b2 != null and int(b2.get("walk", 0)) != 0:
					b2.walk_t = WALK_FIRST
		return
	# Walking starts the moment the match happens and runs DURING its clear/fall animation (creator, 2026-12-21: "é pra
	# se moverem DURANTE o meio tempo do match, não depois"). Only idle, settled cells are walkable (walk_next_cell).
	if rise_pause <= 0.0 and walk_stop <= 0.0:
		walk_window = maxf(0.0, walk_window - delta)
	for r in ROWS:
		for c in COLS:
			var b3 = grid[r][c]
			if b3 == null or int(b3.get("walk", 0)) == 0:
				continue
			# The step clock keeps running while the previous swap animates, so steps chain every WALK_STEP
			# (several cells inside one time stop; creator's correction 2026-12-20: never just one step).
			b3.walk_t = float(b3.get("walk_t", WALK_FIRST)) - delta
			if b3.s != S.IDLE or b3.fy < 0.0:
				continue
			if b3.walk_t > 0.0:
				continue
			var cell := Vector2i(c, r)
			var nxt := walk_next_cell(cell, b3)
			b3.walk_t = WALK_STEP
			if nxt.x < 0:
				continue
			if String(b3.sp) == "sand":
				_wear_sand(b3, nxt)
			walker_stepped.emit(cell, int(b3.get("walk", 0)) == 2)
			_swap_blocks_animated(cell, nxt, WALK_ANIM)


## Next cell of the walking mummy's path to the nearest spot where it closes a match (BFS by path length;
## the final grid of each candidate path is simulated through the wildcard resolution + line check).
## Returns the first step, or (-1, -1) when no reachable block position matches.
func walk_next_cell(cell: Vector2i, mummy) -> Vector2i:
	var types := {}
	var sps := {}
	var idle := {}
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null:
				var p := Vector2i(c, r)
				types[p] = int(b.t)
				sps[p] = String(b.sp)
				idle[p] = b.s == S.IDLE and b.fy >= 0.0
	var queue := [cell]
	var paths := {cell: [cell]}
	var head := 0
	while head < queue.size():
		var p2: Vector2i = queue[head]
		head += 1
		var path: Array = paths[p2]
		if p2 != cell and _walk_path_matches(path, mummy, types, sps, idle):
			return path[1]
		for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var q: Vector2i = p2 + d
			if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS or paths.has(q):
				continue
			var nb = grid[q.y][q.x]
			if nb == null or nb.s != S.IDLE or nb.fy < 0.0 or int(nb.get("walk", 0)) != 0:
				continue
			if nb.sp == "scale" or nb.sp == "mummy" or nb.sp == "sand" or nb.sp == "seal" or nb.sp == "ink" or nb.sp == "metal":
				continue
			paths[q] = path + [q]
			queue.append(q)
	return Vector2i(-1, -1)


## Simulates walking `path` (swapping forward cell by cell) and reports whether the mummy's colour then forms
## a line of 3+ at the destination once wildcards resolve.
func _walk_path_matches(path: Array, mummy, types: Dictionary, sps: Dictionary, idle: Dictionary) -> bool:
	var sim_types := types.duplicate()
	var sim_sps := sps.duplicate()
	var sim_idle := idle.duplicate()
	for i in range(path.size() - 1):
		var a: Vector2i = path[i]
		var b: Vector2i = path[i + 1]
		sim_types[a] = types[b]
		sim_sps[a] = sps[b]
		sim_idle[a] = idle[b]
	var dst: Vector2i = path[path.size() - 1]
	sim_types[dst] = int(mummy.t)
	sim_sps[dst] = String(mummy.sp)
	sim_idle[dst] = true
	# mirror the board pipeline on the simulated grid: resolve wildcards, then look for a line of 3+ at dst
	var changed := true
	while changed:
		changed = false
		for p in sim_types.keys():
			if not bool(sim_idle.get(p, false)) or String(sim_sps.get(p, "")) != "wild":
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var pairs := [[p - d, p + d], [p - d, p - d * 2], [p + d, p + d * 2]]
				for pair in pairs:
					var p1: Vector2i = pair[0]
					var p2: Vector2i = pair[1]
					if not (sim_types.has(p1) and sim_types.has(p2)):
						continue
					if not (bool(sim_idle.get(p1, false)) and bool(sim_idle.get(p2, false))):
						continue
					var p1_sp := String(sim_sps.get(p1, ""))
					var p2_sp := String(sim_sps.get(p2, ""))
					if p1_sp in PAIR_SPS and p2_sp in PAIR_SPS and int(sim_types[p1]) == int(sim_types[p2]):
						sim_types[p] = int(sim_types[p1])
						sim_sps[p] = ""
						changed = true
						break
				if String(sim_sps.get(p, "")) == "":
					break
	var dt: int = int(sim_types.get(dst, -1))
	var run := 1
	for step in [Vector2i(1, 0), Vector2i(-1, 0)]:
		var q1: Vector2i = dst + step
		while _walk_sim_type(q1, sim_types, sim_sps, sim_idle) == dt:
			run += 1
			q1 += step
	if run >= 3:
		return true
	run = 1
	for step in [Vector2i(0, 1), Vector2i(0, -1)]:
		var q2: Vector2i = dst + step
		while _walk_sim_type(q2, sim_types, sim_sps, sim_idle) == dt:
			run += 1
			q2 += step
	return run >= 3


func _walk_sim_type(p: Vector2i, sim_types: Dictionary, sim_sps: Dictionary, sim_idle: Dictionary) -> int:
	if not sim_types.has(p) or not bool(sim_idle.get(p, false)):
		return -1
	var sp := String(sim_sps.get(p, ""))
	if sp == "scale" or sp == "mummy" or sp == "seal" or sp == "ink":
		return -1
	return int(sim_types[p])


# ---------------- Anubis spell 4: Duat flames ----------------

## Marks up to `count` random bottom blocks (the lowest block of random columns) as burned. Returns the cells.
func mark_duat_blocks(count: int) -> Array:
	var bottoms := []
	for c in COLS:
		for r in range(ROWS - 1, -1, -1):
			var b = grid[r][c]
			if b != null:
				if b.s == S.IDLE and b.fy >= 0.0 and String(b.sp) == "" and int(b.get("walk", 0)) == 0 and not bool(b.get("burn", false)):
					bottoms.append(Vector2i(c, r))
				break
	for i in range(bottoms.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = bottoms[i]
		bottoms[i] = bottoms[j]
		bottoms[j] = tmp
	var out := []
	for i in mini(count, bottoms.size()):
		var p: Vector2i = bottoms[i]
		var b2 = grid[p.y][p.x]
		b2.burn = true
		b2.pop = POP_TIME
		out.append(p)
	return out


func burn_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and bool(b.get("burn", false)):
				n += 1
	return n


# =====================================================================================================
# Set spells (creator, 2026-12-24)
# =====================================================================================================

const NEGATIVE_SPS := ["mummy", "scale", "sand", "seal", "metal"]


func _is_negative_block(b) -> bool:
	return b != null and String(b.sp) in NEGATIVE_SPS

## Card rule: turns up to n idle settled plain or negative blocks into coins; returns their cells.
func turn_to_coins(n: int, dice: RandomNumberGenerator, only_negative: bool) -> Array:
	var pool := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s != S.IDLE or b.fy < 0.0 or _arriving(r, c) or (drag_active and drag_cell == Vector2i(c, r)):
				continue
			if _is_negative_block(b):
				pool.append(Vector2i(c, r))
			elif not only_negative and _horus_plain(b):
				pool.append(Vector2i(c, r))
	var out := []
	while out.size() < n and not pool.is_empty():
		var p: Vector2i = pool.pop_at(dice.randi_range(0, pool.size() - 1))
		var b = grid[p.y][p.x]
		var keeps_colour: bool = String(b.sp) in ["", "sand", "metal"]
		_reset_turned_block(b)
		if keeps_colour:
			b.sp = "coin"
			b.coin = false
		else:
			b.sp = "wild"
			b.coin = true
			b.t = dice.randi_range(0, types - 1)
		b.pop = POP_TIME
		out.append(p)
	if not out.is_empty():
		coined.emit(out)
	return out

func _reset_turned_block(b) -> void:
	b.hits = 0; b.sand_moves = 0; b.metal_spent = false; b.mummy_t = 0.0; b.mummy_cause = ""
	b.mummy_target = Vector2i(-1, -1); b.throw_armed = false; b.scorch = 0.0; b.bound = 0.0
	b.burn = false; b.fire = false; b.lit = false; b.crack_t = 0.0; b.walk = 0
	b.walk_t = 0.0; b.wrap_to = 0; b.wrap_t = 0.0

func _shield_spend(cell: Vector2i, b, hits_max: int) -> void:
	if shield_ready:
		shield_ready = false
		shield_used.emit(cell)
		b.hits = hits_max - 1


## True while `cell` holds a resting block Set spell 1 can pick: not negative, not falling/swapping/clearing.
func can_copy_beat_target(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.s != S.IDLE or float(b.fy) < 0.0 or _arriving(cell.y, cell.x):
		return false
	return not _is_negative_block(b)


func _copy_beat_source(b) -> Dictionary:
	return {"t": int(b.t), "sp": String(b.sp), "drum": int(b.get("drum", 0)), "drum_lv": int(b.get("drum_lv", 1)), "music": float(b.get("music", 0.0)), "scaly": int(b.get("scaly", 0))}


## A fresh exact copy: same symbol and special kind, without the source's half-spent state.
func _fresh_copy(src: Dictionary) -> Dictionary:
	var nb: Dictionary = new_block(int(src.get("t", 0)))
	nb.sp = String(src.get("sp", ""))
	if int(src.get("drum", 0)) > 0:
		nb.drum = 1
		nb.drum_lv = clampi(int(src.get("drum_lv", 1)), 1, 3)
	nb.music = float(src.get("music", 0.0))
	nb.scaly = int(src.get("scaly", 0))
	return nb


## Set spell 1: each picked block copies onto its 4 resting diagonal neighbours. Nothing is destroyed, scored or
## tallied by the copies; at Lv.3 diagonal runs of 3+ containing a copy or its picked block are real matches.
func copy_beat(cells: Array, lvl: int) -> Dictionary:
	var picked: Array = []
	for p in cells:
		var c: Vector2i = p
		if can_copy_beat_target(c) and not picked.has(c):
			picked.append(c)
	if picked.is_empty():
		return {"picked": [], "copied": [], "diagonal": []}
	var sources: Dictionary = {}
	for c in picked:
		sources[c] = _copy_beat_source(grid[c.y][c.x])
	var copied: Array = []
	var touched: Dictionary = {}
	for c in picked:
		touched[c] = true
	for c in picked:
		for d in [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]:
			var q: Vector2i = c + d
			if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS or picked.has(q):
				continue
			var tb = grid[q.y][q.x]
			if tb == null or tb.s != S.IDLE or float(tb.fy) < 0.0 or _arriving(q.y, q.x):
				continue
			grid[q.y][q.x] = _fresh_copy(sources[c])
			copied.append(q)
			touched[q] = true
	var diag: Dictionary = {}
	if lvl >= 3:
		_mark_diagonal_runs(touched, diag)
		_start_matches(diag)
	return {"picked": picked, "copied": copied, "diagonal": diag.keys()}


## Marks every diagonal run of 3+ (both slopes, same matching rules as rows/columns) that contains a touched cell.
func _mark_diagonal_runs(touched: Dictionary, mark: Dictionary) -> void:
	for start_c in COLS:
		var keys := []
		var cells := []
		var r := 0
		var c := start_c
		while r < ROWS and c < COLS:
			keys.append(_line_key(r, c))
			cells.append(Vector2i(c, r))
			r += 1
			c += 1
		_mark_line_runs(keys, cells, mark, touched, true)
	for start_r in range(1, ROWS):
		var keys2 := []
		var cells2 := []
		var r2 := start_r
		var c2 := 0
		while r2 < ROWS and c2 < COLS:
			keys2.append(_line_key(r2, c2))
			cells2.append(Vector2i(c2, r2))
			r2 += 1
			c2 += 1
		_mark_line_runs(keys2, cells2, mark, touched, true)
	for start_c in COLS:
		var keys3 := []
		var cells3 := []
		var r3 := 0
		var c3 := start_c
		while r3 < ROWS and c3 >= 0:
			keys3.append(_line_key(r3, c3))
			cells3.append(Vector2i(c3, r3))
			r3 += 1
			c3 -= 1
		_mark_line_runs(keys3, cells3, mark, touched, true)
	for start_r in range(1, ROWS):
		var keys4 := []
		var cells4 := []
		var r4 := start_r
		var c4 := COLS - 1
		while r4 < ROWS and c4 >= 0:
			keys4.append(_line_key(r4, c4))
			cells4.append(Vector2i(c4, r4))
			r4 += 1
			c4 -= 1
		_mark_line_runs(keys4, cells4, mark, touched, true)


## Plain, resting, unmarked idle blocks that Set spell 3 can turn into drums.
func _drum_candidate(b) -> bool:
	if b == null or b.s != S.IDLE or float(b.fy) < 0.0:
		return false
	return String(b.sp) == "" and int(b.get("walk", 0)) == 0 and int(b.get("wrap_to", 0)) == 0 \
		and not bool(b.get("burn", false)) and not bool(b.get("lit", false)) \
		and float(b.get("morph", 0.0)) <= 0.0 and float(b.get("scorch", 0.0)) <= 0.0 \
		and float(b.get("bound", 0.0)) <= 0.0 and int(b.get("drum", 0)) == 0


## Set spell 3: marks up to `count` random plain resting blocks as whole drums of cast level `lvl`.
func mark_drum_blocks(count: int, lvl: int = 1) -> Array:
	var pool := []
	for r in ROWS:
		for c in COLS:
			if _drum_candidate(grid[r][c]):
				pool.append(Vector2i(c, r))
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var out := []
	var drum_level := clampi(lvl, 1, 3)
	for i in mini(count, pool.size()):
		var p: Vector2i = pool[i]
		var b = grid[p.y][p.x]
		b.drum = 1
		b.drum_lv = drum_level
		b.pop = POP_TIME
		out.append(p)
	return out


func drum_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("drum", 0)) > 0:
				n += 1
	return n


## Set spell 3 tap: only a whole drum answers. It destroys the negative blocks among its 8 neighbours (as a
## destructive spell does) and becomes torn; the drum itself stays.
func tap_drum(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or int(b.get("drum", 0)) != 1 or b.s != S.IDLE or float(b.fy) < 0.0 or _arriving(cell.y, cell.x):
		return false
	b.drum = 2
	b.pop = POP_TIME * 0.7
	var neg := []
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var q: Vector2i = cell + Vector2i(dx, dy)
			if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
				continue
			var nb = grid[q.y][q.x]
			if _is_negative_block(nb) and nb.s == S.IDLE and float(nb.fy) >= 0.0:
				neg.append(q)
	if not neg.is_empty():
		destroy_cells(neg, "drum_block", false)
	return true


## Continue after losing: clears the top and freezes the rise.
func revive() -> void:
	revive_rows(REVIVE_ROWS)

## Same as revive(), clearing n rows of the stack.
func revive_rows(n: int) -> void:
	over = false
	grace = 0.0
	power_clear_top(n, true)
	rise_pause = REVIVE_STOP


func column_top(c: int) -> int:
	for r in ROWS:
		if grid[r][c] != null:
			return r
	return -1


func column_height(c: int) -> int:
	var t := column_top(c)
	return 0 if t < 0 else ROWS - t


# =====================================================================================================
# Horus spells and curses (creator, 2026-12-25)
# =====================================================================================================

var _cross_follow_busy := false


func _horus_cell(v) -> Vector2i:
	if v is Vector2i:
		return v
	if v is Array and v.size() >= 2 and (v[0] is int or v[0] is float) and (v[1] is int or v[1] is float):
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(-1, -1)


func _is_cell_value(v) -> bool:
	return v is Vector2i or (v is Array and v.size() >= 2 and (v[0] is int or v[0] is float) and (v[1] is int or v[1] is float))


func _horus_pairs(v: Array) -> Array:
	var out := []
	if v.is_empty():
		return out
	if v.size() == 2 and _is_cell_value(v[0]) and _is_cell_value(v[1]):
		return [[_horus_cell(v[0]), _horus_cell(v[1])]]
	var nested := true
	for e in v:
		if not (e is Array and e.size() == 2 and _is_cell_value(e[0]) and _is_cell_value(e[1])):
			nested = false
			break
	if nested:
		for e in v:
			out.append([_horus_cell(e[0]), _horus_cell(e[1])])
		return out
	var flat := []
	for e in v:
		if _is_cell_value(e):
			flat.append(_horus_cell(e))
	for i in range(0, flat.size() - 1, 2):
		out.append([flat[i], flat[i + 1]])
	return out


func _horus_plain(b) -> bool:
	if b == null or b.s != S.IDLE or b.fy < 0.0:
		return false
	return String(b.sp) == "" and int(b.get("walk", 0)) == 0 and int(b.get("wrap_to", 0)) == 0 \
		and not bool(b.get("burn", false)) and not bool(b.get("lit", false)) \
		and float(b.get("morph", 0.0)) <= 0.0 and float(b.get("scorch", 0.0)) <= 0.0 and float(b.get("bound", 0.0)) <= 0.0 \
		and int(b.get("drum", 0)) == 0 and int(b.get("puppet", 0)) == 0 and float(b.get("music", 0.0)) <= 0.0 \
		and int(b.get("war_drum", 0)) <= 0 and float(b.get("signal_t", 0.0)) <= 0.0 and int(b.get("order_lit", 0)) <= 0 \
		and int(b.get("cross_bar", 0)) == 0 and int(b.get("yank", 0)) == 0 and int(b.get("snare", 0)) == 0 and int(b.get("doll", 0)) == 0


func can_horus_nonneg_target(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.s != S.IDLE or float(b.fy) < 0.0 or _arriving(cell.y, cell.x):
		return false
	return not _is_negative_block(b)


func can_taut_string_target(cell: Vector2i) -> bool:
	return can_horus_nonneg_target(cell)


func can_pull_strings_target(cell: Vector2i, allow_negative := false) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.s != S.IDLE or float(b.fy) < 0.0 or _arriving(cell.y, cell.x):
		return false
	return allow_negative or not _is_negative_block(b)


func _horus_nonneg_cells() -> Array:
	var out := []
	for r in ROWS:
		for c in COLS:
			if can_horus_nonneg_target(Vector2i(c, r)):
				out.append(Vector2i(c, r))
	return out


func _horus_plain_cells() -> Array:
	var out := []
	for r in ROWS:
		for c in COLS:
			if not _arriving(r, c) and _horus_plain(grid[r][c]):
				out.append(Vector2i(c, r))
	return out


func _shuffle_cells(pool: Array, dice: RandomNumberGenerator) -> void:
	for i in range(pool.size() - 1, 0, -1):
		var j := dice.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp


func _set_block_field(b, field: String, value) -> void:
	if b != null and b is Dictionary and b.has(field):
		b[field] = value


func _is_cross_bar_block(b) -> bool:
	return b != null and (is_same(b, cross_a) or is_same(b, cross_b))


func _cross_bar_active() -> bool:
	return cross_a != null and cross_b != null and cross_t > 0.0


func cross_bar_count() -> int:
	return 1 if _cross_bar_active() else 0


func cross_bar_cells() -> Array:
	if cross_a == null or cross_b == null:
		return []
	return [set_block_cell(cross_a), set_block_cell(cross_b)]


func cross_bar_blocks() -> Array:
	return [cross_a, cross_b]


func _pick_cross_bar_pair() -> Array:
	var pool := _horus_plain_cells()
	if pool.size() < 2:
		return []
	_shuffle_cells(pool, rng)
	for i in pool.size():
		for j in range(i + 1, pool.size()):
			var d: Vector2i = (pool[j] as Vector2i) - (pool[i] as Vector2i)
			if maxi(absi(d.x), absi(d.y)) >= 2:
				return [pool[i], pool[j]]
	return [pool[0], pool[1]]


func _end_cross_bar(reason: String) -> void:
	var cells := cross_bar_cells()
	_set_block_field(cross_a, "cross_bar", 0)
	_set_block_field(cross_b, "cross_bar", 0)
	cross_a = null
	cross_b = null
	cross_t = 0.0
	horus_crossbar_cut.emit(cells, reason)


## Horus curse 1 (Na Mesma Cruzeta): ties 2 distant plain blocks for 5 s.
func cast_cross_bar() -> bool:
	if cross_a != null or cross_t > 0.0:
		return false
	var pair := _pick_cross_bar_pair()
	if pair.size() < 2:
		return false
	cross_a = grid[pair[0].y][pair[0].x]
	cross_b = grid[pair[1].y][pair[1].x]
	cross_t = CROSS_BAR_TIME
	_set_block_field(cross_a, "cross_bar", 1)
	_set_block_field(cross_b, "cross_bar", 1)
	horus_crossbar_started.emit([pair[0], pair[1]])
	return true


func _update_cross_bar(delta: float) -> void:
	if cross_a == null and cross_b == null:
		return
	var ca := set_block_cell(cross_a)
	var cb := set_block_cell(cross_b)
	if ca.x < 0 or cb.x < 0 or cross_a.s == S.CLEAR or cross_b.s == S.CLEAR:
		_end_cross_bar("gone")
		return
	cross_t = maxf(0.0, cross_t - delta)
	if cross_t <= 0.0:
		_end_cross_bar("timeout")


func _cross_bar_follow_swap(p: Vector2i, q: Vector2i, a, b) -> void:
	if _cross_follow_busy or not _cross_bar_active():
		return
	var a_pair: bool = is_same(a, cross_a) or is_same(a, cross_b)
	var b_pair: bool = is_same(b, cross_a) or is_same(b, cross_b)
	if a_pair and b_pair:
		return   # the two ends traded places with each other: the string goes with them
	if a_pair:
		_cross_bar_move_partner(a, q - p, q)
	elif b_pair:
		_cross_bar_move_partner(b, p - q, p)


func _cross_bar_move_partner(moved, delta: Vector2i, moved_to: Vector2i) -> void:
	if delta == Vector2i.ZERO:
		return
	var partner = cross_b if is_same(moved, cross_a) else cross_a
	if partner == null:
		return
	var from_cell := set_block_cell(partner)
	if from_cell.x < 0:
		return
	var to_cell := from_cell + delta
	if to_cell.x < 0 or to_cell.x >= COLS or to_cell.y < 0 or to_cell.y >= ROWS or to_cell == moved_to:
		return
	var tb = grid[to_cell.y][to_cell.x]
	if not _swappable(partner) or not _swappable(tb):
		return
	if not bool(_plan_player_swap(from_cell, to_cell).get("ok", false)):
		return
	_cross_follow_busy = true
	var ok := _player_swap(from_cell, to_cell)
	_cross_follow_busy = false
	if not ok:
		return
	_wear_sand(partner, to_cell)
	_wear_sand(tb, from_cell)
	horus_crossbar_moved.emit(moved_to, from_cell, to_cell)


func _string_yank_active() -> bool:
	return not yank_pairs.is_empty() and yank_t > 0.0


func string_yank_count() -> int:
	return yank_pairs.size() if _string_yank_active() else 0


func _yank_cells_pair(pair: Array) -> Array:
	return [set_block_cell(pair[0]), set_block_cell(pair[1])]


func _yank_pair_alive(pair: Array) -> bool:
	var ca: Vector2i = set_block_cell(pair[0])
	var cb: Vector2i = set_block_cell(pair[1])
	return ca.x >= 0 and cb.x >= 0 and pair[0].s != S.CLEAR and pair[1].s != S.CLEAR


func _end_yank_pair(pair: Array) -> void:
	_set_block_field(pair[0], "yank", 0)
	_set_block_field(pair[1], "yank", 0)
	yank_pairs.erase(pair)


func cast_string_yank() -> bool:
	if not yank_pairs.is_empty() or yank_t > 0.0:
		return false
	var pool := _horus_nonneg_cells()
	if pool.size() < YANK_PAIRS * 2:
		return false
	_shuffle_cells(pool, rng)
	var blocks := []
	for i in YANK_PAIRS * 2:
		var p: Vector2i = pool[i]
		blocks.append(grid[p.y][p.x])
	var layouts := [[[0, 1], [2, 3]], [[0, 2], [1, 3]], [[0, 3], [1, 2]]]
	var chosen: Array = layouts[0]
	for layout in layouts:
		var safe := true
		for one in layout:
			var c0 := set_block_cell(blocks[one[0]])
			var c1 := set_block_cell(blocks[one[1]])
			if c0.x < 0 or c1.x < 0 or _swap_would_match(c0, c1):
				safe = false
				break
		if safe:
			chosen = layout
			break
	yank_pairs = []
	var cells := []
	for one in chosen:
		var pair := [blocks[one[0]], blocks[one[1]]]
		yank_pairs.append(pair)
		_set_block_field(pair[0], "yank", 1)
		_set_block_field(pair[1], "yank", 1)
		cells.append(_yank_cells_pair(pair))
	yank_t = YANK_TIME
	horus_string_yank_started.emit(cells)
	return true


func _update_string_yank(delta: float) -> void:
	if yank_pairs.is_empty():
		yank_t = 0.0
		return
	for pair in yank_pairs.duplicate():
		if not _yank_pair_alive(pair):
			var cells := _yank_cells_pair(pair)
			_end_yank_pair(pair)
			horus_string_yank_safe.emit(cells)
	if yank_pairs.is_empty():
		yank_t = 0.0
		return
	yank_t = maxf(0.0, yank_t - delta)
	if yank_t > 0.0:
		return
	for pair in yank_pairs.duplicate():
		if _yank_pair_alive(pair):
			var c0: Vector2i = set_block_cell(pair[0])
			var c1: Vector2i = set_block_cell(pair[1])
			_swap_blocks_animated(c0, c1)
			horus_string_yank_swapped.emit([c0, c1])
		_end_yank_pair(pair)
	yank_t = 0.0


func _is_doll_block(b) -> bool:
	return b != null and is_same(b, doll_block)


func _horus_tappable(b) -> bool:
	return _is_doll_block(b) and doll_strings > 0


func _set_doll_active() -> bool:
	return doll_block != null and doll_strings > 0


func set_doll_count() -> int:
	return 1 if _set_doll_active() else 0


func doll_strings_left() -> int:
	return doll_strings if _set_doll_active() else 0


func _drop_set_doll(reason: String) -> void:
	var cell := set_block_cell(doll_block)
	if cell.x < 0:
		cell = doll_cell
	_set_block_field(doll_block, "doll", 0)
	_set_block_field(doll_block, "doll_t", 0.0)
	_set_block_field(doll_block, "doll_taps", 0)
	doll_block = null
	doll_cell = Vector2i(-1, -1)
	doll_strings = 0
	doll_t = 0.0
	doll_taps = 0
	if reason != "":
		horus_set_doll_dropped.emit(cell, reason)


## Horus curse 3 (Boneco de Set): descends hung by 3 strings on 1 non-negative block.
func cast_set_doll() -> bool:
	if doll_block != null or doll_strings > 0:
		return false
	var pool := _horus_nonneg_cells()
	if pool.is_empty():
		return false
	_shuffle_cells(pool, rng)
	var p: Vector2i = pool[0]
	var b = grid[p.y][p.x]
	doll_block = b
	doll_cell = p
	doll_strings = SET_DOLL_STRINGS
	doll_t = SET_DOLL_TIME
	doll_taps = 0
	_set_block_field(b, "doll", doll_strings)
	_set_block_field(b, "doll_t", doll_t)
	_set_block_field(b, "doll_taps", 0)
	b.pop = POP_TIME
	horus_set_doll_started.emit(p, doll_strings)
	return true


func tap_set_doll(cell: Vector2i) -> bool:
	if not _set_doll_active():
		return false
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	if not is_same(grid[cell.y][cell.x], doll_block):
		return false
	doll_strings -= 1
	doll_taps += 1
	_set_block_field(doll_block, "doll", doll_strings)
	_set_block_field(doll_block, "doll_taps", doll_taps)
	if doll_block != null:
		doll_block.pop = POP_TIME * 0.7
	horus_set_doll_tapped.emit(cell, doll_strings)
	if doll_strings <= 0:
		_drop_set_doll("taps")
	return true


func _doll_try_order(blocks: Array, order: Array) -> bool:
	for i in blocks.size():
		blocks[i].t = int(order[i])
	return find_matches().is_empty() and not _wildcard_ready()


func _shuffle_doll_neighbours(cell: Vector2i) -> Array:
	var cells := []
	var blocks := []
	var vals := []
	for d in MUMMY_DIRS:
		var q: Vector2i = cell + d
		if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
			continue
		var b = grid[q.y][q.x]
		if _horus_plain(b):
			cells.append(q)
			blocks.append(b)
			vals.append(int(b.t))
	if blocks.size() < 1:
		return []
	var orig := vals.duplicate()
	var all_same: bool = vals.all(func(v): return int(v) == int(vals[0]))
	var chosen := []
	for attempt in 24:
		var order := orig.duplicate()
		_shuffle_cells(order, rng)
		if not all_same and order == orig and attempt < 20:
			continue
		if _doll_try_order(blocks, order):
			chosen = order
			break
	if chosen.is_empty() and not all_same:
		for i in blocks.size():
			for j in range(i + 1, blocks.size()):
				if int(orig[i]) == int(orig[j]):
					continue
				var order2 := orig.duplicate()
				order2[i] = orig[j]
				order2[j] = orig[i]
				if _doll_try_order(blocks, order2):
					chosen = order2
					break
			if not chosen.is_empty():
				break
	if chosen.is_empty():
		for i in blocks.size():
			blocks[i].t = int(orig[i])
		return []
	for i in blocks.size():
		blocks[i].t = int(chosen[i])
		if int(chosen[i]) != int(orig[i]):
			blocks[i].pop = POP_TIME
	horus_set_doll_shuffled.emit(cells)
	return cells


func _update_set_doll(delta: float) -> void:
	if doll_block == null:
		doll_t = 0.0
		return
	var cell := set_block_cell(doll_block)
	if cell.x < 0 or doll_block.s == S.CLEAR:
		_drop_set_doll("gone")
		return
	doll_cell = cell
	if doll_block.s != S.IDLE or doll_block.fy < 0.0:
		return
	doll_t = maxf(0.0, doll_t - delta)
	_set_block_field(doll_block, "doll_t", doll_t)
	if doll_t > 0.0:
		return
	_shuffle_doll_neighbours(cell)
	doll_t = SET_DOLL_TIME
	_set_block_field(doll_block, "doll_t", doll_t)


func _snare_active() -> bool:
	return snare_a != null and snare_b != null and snare_t > 0.0


func snare_string_count() -> int:
	return 1 if _snare_active() else 0


func snare_ends() -> Array:
	if snare_a == null or snare_b == null:
		return []
	return [set_block_cell(snare_a), set_block_cell(snare_b)]


func _snare_mid_cells() -> Array:
	var out := []
	for b in snare_mid:
		var c := set_block_cell(b)
		if c.x >= 0:
			out.append(c)
	return out


func _clear_snare_state() -> void:
	_set_block_field(snare_a, "snare", 0)
	_set_block_field(snare_b, "snare", 0)
	for b in snare_mid:
		_set_block_field(b, "snare", 0)
	snare_a = null
	snare_b = null
	snare_mid = []
	snare_t = 0.0


func _find_snare_candidates() -> Array:
	var dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
	var out := []
	for r in ROWS:
		for c in COLS:
			var a := Vector2i(c, r)
			if not can_horus_nonneg_target(a):
				continue
			for dir in dirs:
				for gap in [2, 3]:
					var bcell: Vector2i = a + dir * (gap + 1)
					if bcell.x < 0 or bcell.x >= COLS or bcell.y < 0 or bcell.y >= ROWS or not can_horus_nonneg_target(bcell):
						continue
					var mid := []
					var ok := true
					for k in range(1, gap + 1):
						var q: Vector2i = a + dir * k
						if not _horus_plain(grid[q.y][q.x]):
							ok = false
							break
						mid.append(q)
					if ok:
						out.append({"a": a, "b": bcell, "mid": mid})
	return out


func snare_mid_cells() -> Array:
	return _snare_mid_cells()


func cast_snare_string() -> bool:
	if _snare_active():
		return false
	var cands := _find_snare_candidates()
	if cands.is_empty():
		return false
	var pick: Dictionary = cands[rng.randi_range(0, cands.size() - 1)]
	var a_cell: Vector2i = pick.a
	var b_cell: Vector2i = pick.b
	snare_a = grid[a_cell.y][a_cell.x]
	snare_b = grid[b_cell.y][b_cell.x]
	snare_mid = []
	for p in pick.mid:
		snare_mid.append(grid[p.y][p.x])
	snare_t = SNARE_STRING_TIME
	_set_block_field(snare_a, "snare", 1)
	_set_block_field(snare_b, "snare", 1)
	for p in pick.mid:
		_set_block_field(grid[p.y][p.x], "snare", 2)
	horus_snare_started.emit([a_cell, b_cell], pick.mid.duplicate())
	return true


func _update_snare_string(delta: float) -> void:
	if snare_a == null and snare_b == null:
		snare_t = 0.0
		return
	var ca := set_block_cell(snare_a)
	var cb := set_block_cell(snare_b)
	if ca.x < 0 or cb.x < 0 or snare_a.s == S.CLEAR or snare_b.s == S.CLEAR:
		_clear_snare_state()
		return
	snare_t = maxf(0.0, snare_t - delta)
	if snare_t > 0.0:
		return
	var turned := []
	for b in snare_mid:
		if b == null:
			continue
		var c := set_block_cell(b)
		if c.x < 0 or b.s != S.IDLE:
			continue
		b.sp = "scale"
		b.hits = 0
		b.pop = POP_TIME
		turned.append(c)
	horus_snare_turned.emit(turned)
	_clear_snare_state()


func _taut_line_cells(a: Vector2i, b: Vector2i) -> Array:
	var out := []
	if a.x < 0 or b.x < 0:
		return out
	var dx := absi(b.x - a.x)
	var dy := absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx - dy
	var x := a.x
	var y := a.y
	var guard := 0
	while guard < ROWS * COLS:
		guard += 1
		out.append(Vector2i(x, y))
		if x == b.x and y == b.y:
			break
		var e2 := 2 * err
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
	return out


func _clear_pulled_flags() -> void:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null:
				b.pulled = false


func _puppet_break_target(cell: Vector2i, mark: Dictionary, taken: Dictionary) -> Vector2i:
	var neg := []
	var any := []
	for d in MUMMY_DIRS:
		var q: Vector2i = cell + d
		if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS or mark.has(q) or taken.has(q):
			continue
		var nb = grid[q.y][q.x]
		if nb == null or nb.s != S.IDLE or nb.fy < 0.0:
			continue
		if _is_negative_block(nb):
			neg.append(q)
		else:
			any.append(q)
	if not neg.is_empty():
		return neg[0]
	if not any.is_empty():
		return any[0]
	return Vector2i(-1, -1)


func _horus_on_match(mark: Dictionary) -> Dictionary:
	var out := {"puppet_breaks": [], "snap_lines": []}
	if cross_a != null or cross_b != null:
		var ca := set_block_cell(cross_a)
		var cb := set_block_cell(cross_b)
		if ca.x < 0 or cb.x < 0 or cross_a.s == S.CLEAR or cross_b.s == S.CLEAR:
			_end_cross_bar("gone")
		elif mark.has(ca) or mark.has(cb):
			_end_cross_bar("match")
	for pair in yank_pairs.duplicate():
		var ya := set_block_cell(pair[0])
		var yb := set_block_cell(pair[1])
		if ya.x < 0 or yb.x < 0 or pair[0].s == S.CLEAR or pair[1].s == S.CLEAR or mark.has(ya) or mark.has(yb):
			_end_yank_pair(pair)
			horus_string_yank_safe.emit([ya, yb])
	if yank_pairs.is_empty():
		yank_t = 0.0
	if doll_block != null:
		var dc := set_block_cell(doll_block)
		var hit: bool = dc.x < 0 or doll_block.s == S.CLEAR or mark.has(dc)
		if not hit:
			for d in MUMMY_DIRS:
				if mark.has(dc + d):
					hit = true
					break
		if hit:
			_drop_set_doll("match" if doll_block.s == S.CLEAR or mark.has(dc) else "gone")
	if snare_a != null or snare_b != null:
		var sa := set_block_cell(snare_a)
		var sb := set_block_cell(snare_b)
		if sa.x < 0 or sb.x < 0 or snare_a.s == S.CLEAR or snare_b.s == S.CLEAR:
			_clear_snare_state()
		elif mark.has(sa) or mark.has(sb):
			last_match_snare_points += SNARE_BONUS
			_clear_snare_state()
			horus_snare_snapped.emit([sa, sb])
	if pull_bonus_pending:
		var found := false
		for p in mark:
			var mb = grid[p.y][p.x]
			if mb != null and bool(mb.get("pulled", false)):
				found = true
				break
		if found:
			last_match_pull_mult = 1.0 + PULL_BONUS
			pull_bonus_pending = false
			_clear_pulled_flags()
	_horus_match_puppets(mark, out)
	_horus_match_strings(mark, out)
	return out


func _horus_match_puppets(mark: Dictionary, out: Dictionary) -> void:
	var breaks: Array = out.puppet_breaks
	var taken := {}
	for p in mark:
		var mb = grid[p.y][p.x]
		if mb == null or int(mb.get("puppet", 0)) <= 0:
			continue
		puppet_matched.emit(p)
		if int(mb.get("puppet_lv", 0)) >= 3:
			last_match_puppet_points += PUPPET_BONUS
			for d in MUMMY_DIRS:
				var q: Vector2i = p + d
				if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS or mark.has(q) or taken.has(q):
					continue
				var nb = grid[q.y][q.x]
				if nb != null and nb.s == S.IDLE and nb.fy >= 0.0:
					taken[q] = true
					breaks.append(q)
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			var p2 := Vector2i(c, r)
			if b == null or int(b.get("puppet", 0)) <= 0 or mark.has(p2):
				continue
			if int(b.get("mimics", 0)) <= 0:
				continue
			var target := _puppet_break_target(p2, mark, taken)
			if target.x < 0:
				continue
			b.mimics = int(b.mimics) - 1
			taken[target] = true
			breaks.append(target)
			puppet_broken.emit(p2, [target])


func _horus_match_strings(mark: Dictionary, out: Dictionary) -> void:
	if taut_strings.is_empty():
		return
	var snapped := []
	for s in taut_strings.duplicate():
		var ca := set_block_cell(s.a)
		var cb := set_block_cell(s.b)
		if ca.x < 0 or cb.x < 0 or s.a.s == S.CLEAR or s.b.s == S.CLEAR:
			taut_strings.erase(s)
			continue
		if mark.has(ca) or mark.has(cb):
			snapped.append(s)
	if snapped.is_empty():
		return
	var cascade := false
	for s in taut_strings:
		if int(s.get("lvl", 1)) >= 3:
			cascade = true
			break
	if cascade:
		for s in taut_strings:
			if not snapped.has(s):
				snapped.append(s)
	var lines: Array = out.snap_lines
	for s in snapped:
		var ca := set_block_cell(s.a)
		var cb := set_block_cell(s.b)
		var line := _taut_line_cells(ca, cb) if ca.x >= 0 and cb.x >= 0 else []
		lines.append(line)
		taut_strings.erase(s)
		string_snapped.emit([ca, cb], line)


func _horus_after_match(info: Dictionary) -> void:
	var saved := {
		"weak": last_match_weak_share, "order": last_match_order_points, "puppet": last_match_puppet_points,
		"snare": last_match_snare_points, "pull": last_match_pull_mult, "music": last_match_music_mult,
		"from_move": last_clear_from_move, "duat": last_duat_blast,
	}
	var lines: Array = info.get("snap_lines", [])
	if not lines.is_empty():
		_clear_snap_lines(lines)
	var breaks: Array = info.get("puppet_breaks", [])
	if not breaks.is_empty():
		destroy_cells(breaks, "set_puppet", false)
	last_match_weak_share = saved.weak
	last_match_order_points = saved.order
	last_match_puppet_points = saved.puppet
	last_match_snare_points = saved.snare
	last_match_pull_mult = saved.pull
	last_match_music_mult = saved.music
	last_clear_from_move = saved.from_move
	last_duat_blast = saved.duat


func _clear_snap_lines(lines: Array) -> void:
	var valid := []
	var seen := {}
	var cracked := 0
	for line in lines:
		for p in line:
			if seen.has(p):
				continue
			var q: Vector2i = p
			if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
				continue
			seen[q] = true
			var b = grid[q.y][q.x]
			if b == null or b.s == S.CLEAR or b.s != S.IDLE:
				continue
			if b.sp == "scale":
				cracked += _crack(b)
				continue
			valid.append(q)
	if cracked > 0:
		scales_cracked.emit(cracked, chain)
	if valid.is_empty():
		return
	chain += 1
	var lvl := chain
	var tally := _tally_clear(valid)
	var sym := -1
	for p in valid:
		var vb = grid[p.y][p.x]
		if vb != null and vb.sp != "mummy" and vb.sp != "seal" and vb.sp != "ink":
			sym = int(vb.t)
			break
	if sym < 0:
		sym = int(grid[valid[0].y][valid[0].x].t)
	var center := _mark_clear(valid, sym, valid.size(), "match")
	for p in valid:
		var vb = grid[p.y][p.x]
		if vb != null and vb.sp == "mummy":
			vb.mummy_cause = "power"
	var mummies := _adjacent_mummies(valid)
	if not mummies.is_empty():
		_mark_mummy_clear(mummies, "match")
	blocks_cleared.emit(valid.size(), lvl, false, center, sym)
	cells_destroyed.emit(valid.size(), tally.symbol_counts, tally.radiant_counts, "taut_string", true, center)
	if not tally.diag_bursts.is_empty():
		last_bursts = tally.bursts
		destroy_cells(tally.diag_bursts, "light_burst", false)


func _update_horus(delta: float) -> void:
	_update_cross_bar(delta)
	_update_string_yank(delta)
	_update_set_doll(delta)
	_update_snare_string(delta)
	for s in taut_strings.duplicate():
		var ca := set_block_cell(s.a)
		var cb := set_block_cell(s.b)
		if ca.x < 0 or cb.x < 0 or s.a.s == S.CLEAR or s.b.s == S.CLEAR:
			taut_strings.erase(s)
	if pull_bonus_pending:
		var any := false
		for r in ROWS:
			for c in COLS:
				var b = grid[r][c]
				if b != null and bool(b.get("pulled", false)):
					any = true
					break
			if any:
				break
		if not any:
			pull_bonus_pending = false


func can_cast_horus(curse: String) -> bool:
	if not running or over:
		return false
	match curse:
		"cross_bar":
			return cross_a == null and cross_b == null and _horus_plain_cells().size() >= 2
		"string_yank":
			return yank_pairs.is_empty() and _horus_nonneg_cells().size() >= YANK_PAIRS * 2
		"set_doll":
			return doll_block == null and doll_strings <= 0 and _horus_nonneg_cells().size() >= 1
		"snare_string":
			return snare_a == null and snare_b == null and not _find_snare_candidates().is_empty()
	return true


func _puppet_candidate(b) -> bool:
	return _horus_plain(b)


func mark_puppet_blocks(count: int, mimics: int = 3, lvl: int = 1) -> Array:
	var pool := _horus_plain_cells()
	_shuffle_cells(pool, rng)
	var out := []
	for i in mini(count, pool.size()):
		var p: Vector2i = pool[i]
		var b = grid[p.y][p.x]
		b.puppet = 1
		b.puppet_lv = clampi(lvl, 1, 3)
		b.mimics = maxi(0, mimics)
		b.pop = POP_TIME
		out.append(p)
	return out


func puppet_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("puppet", 0)) > 0:
				n += 1
	return n


func puppet_mimics_total() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("puppet", 0)) > 0:
				n += int(b.get("mimics", 0))
	return n


func taut_string_count() -> int:
	return taut_strings.size()


func taut_string_cells() -> Array:
	var out := []
	for s in taut_strings:
		out.append([set_block_cell(s.a), set_block_cell(s.b)])
	return out


## Horus spell 4: ties strings between pairs of distinct non-negative resting blocks.
func tie_taut_strings(pairs: Array, lvl: int = 1) -> Dictionary:
	var limit := 1 if lvl <= 1 else 2
	var made := []
	var seen := {}
	for pair in _horus_pairs(pairs):
		if made.size() >= limit:
			break
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[1]
		if a == b or not can_taut_string_target(a) or not can_taut_string_target(b):
			continue
		var key := [mini(a.x * 100 + a.y, b.x * 100 + b.y), maxi(a.x * 100 + a.y, b.x * 100 + b.y)]
		if seen.has(key):
			continue
		seen[key] = true
		var ba = grid[a.y][a.x]
		var bb = grid[b.y][b.x]
		taut_strings.append({"a": ba, "b": bb, "lvl": clampi(lvl, 1, 3)})
		made.append([a, b])
	return {"strings": made}


## Horus spell 1: one remote swap between two resting blocks (negative ones only from Lv.2).
func pull_swap(a: Vector2i, b: Vector2i, lvl: int = 1) -> bool:
	if a == b or not can_pull_strings_target(a, lvl >= 2) or not can_pull_strings_target(b, lvl >= 2):
		return false
	var ba = grid[a.y][a.x]
	var bb = grid[b.y][b.x]
	if not _player_swap(a, b):
		return false
	_wear_sand(ba, b)
	_wear_sand(bb, a)
	_note_player_move([a.x, b.x])
	if lvl >= 3:
		ba.pulled = true
		bb.pulled = true
		pull_bonus_pending = true
	return true


func pull_strings(pairs: Array, lvl: int = 1) -> Dictionary:
	var applied := []
	for pair in _horus_pairs(pairs):
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[1]
		if pull_swap(a, b, lvl):
			applied.append([a, b])
	if lvl >= 3 and not applied.is_empty():
		pull_bonus_pending = true
	return {"swapped": applied}


func pull_bonus_mult() -> float:
	return last_match_pull_mult


func _reset_horus_refs() -> void:
	cross_a = null
	cross_b = null
	cross_t = 0.0
	yank_pairs = []
	yank_t = 0.0
	doll_block = null
	doll_cell = Vector2i(-1, -1)
	doll_strings = 0
	doll_t = 0.0
	doll_taps = 0
	snare_a = null
	snare_b = null
	snare_mid = []
	snare_t = 0.0
	taut_strings = []
	pull_bonus_pending = false
	last_match_puppet_points = 0
	last_match_snare_points = 0
	last_match_pull_mult = 1.0
	_cross_follow_busy = false


func _clear_horus_block_fields(include_spells: bool) -> void:
	if grid.size() < ROWS:
		return
	for r in ROWS:
		for c in COLS:
			if grid[r].size() < COLS:
				continue
			var b = grid[r][c]
			if b == null or b is not Dictionary:
				continue
			b["cross_bar"] = 0
			b["yank"] = 0
			b["snare"] = 0
			b["doll"] = 0
			b["doll_taps"] = 0
			b["doll_t"] = 0.0
			if include_spells:
				b["puppet"] = 0
				b["puppet_lv"] = 0
				b["mimics"] = 0
				b["pulled"] = false


func clear_horus_state() -> void:
	_reset_horus_refs()
	_clear_horus_block_fields(true)
	allow_vertical_swap = false
	allow_diagonal_swap = false


func clear_horus_curses() -> void:
	cross_a = null
	cross_b = null
	cross_t = 0.0
	yank_pairs = []
	yank_t = 0.0
	doll_block = null
	doll_cell = Vector2i(-1, -1)
	doll_strings = 0
	doll_t = 0.0
	doll_taps = 0
	snare_a = null
	snare_b = null
	snare_mid = []
	snare_t = 0.0
	_cross_follow_busy = false
	_clear_horus_block_fields(false)


func _pair_of_cells(v) -> Array:
	if v is Array and v.size() >= 2:
		return [_horus_cell(v[0]), _horus_cell(v[1])]
	return []


func _block_at_cell(c: Vector2i):
	if c.x < 0 or c.x >= COLS or c.y < 0 or c.y >= ROWS:
		return null
	return grid[c.y][c.x]


func _cell_arr(c: Vector2i) -> Array:
	return [c.x, c.y]


func horus_save_state() -> Dictionary:
	var cross_cells := []
	if cross_a != null or cross_b != null:
		cross_cells = [_cell_arr(set_block_cell(cross_a)), _cell_arr(set_block_cell(cross_b))]
	var yank_cells := []
	for pair in yank_pairs:
		if pair.size() >= 2:
			yank_cells.append([_cell_arr(set_block_cell(pair[0])), _cell_arr(set_block_cell(pair[1]))])
	var doll_arr := _cell_arr(set_block_cell(doll_block) if doll_block != null else doll_cell)
	var snare_ends_arr := []
	if snare_a != null or snare_b != null:
		snare_ends_arr = [_cell_arr(set_block_cell(snare_a)), _cell_arr(set_block_cell(snare_b))]
	var snare_mid_arr := []
	for b in snare_mid:
		snare_mid_arr.append(_cell_arr(set_block_cell(b)))
	var taut_arr := []
	for s in taut_strings:
		taut_arr.append([_cell_arr(set_block_cell(s.a)), _cell_arr(set_block_cell(s.b)), int(s.get("lvl", 1))])
	return {
		"cross_cells": cross_cells, "cross_t": cross_t,
		"yank_pairs": yank_cells, "yank_t": yank_t,
		"doll_cell": doll_arr, "doll_t": doll_t, "doll_strings": doll_strings, "doll_taps": doll_taps,
		"snare_ends": snare_ends_arr, "snare_mid": snare_mid_arr, "snare_t": snare_t,
		"taut_pairs": taut_arr, "pull_bonus_pending": pull_bonus_pending,
	}


func horus_restore_state(d: Dictionary) -> void:
	_reset_horus_refs()
	if d.is_empty():
		return
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b is Dictionary:
				b["cross_bar"] = 0
				b["yank"] = 0
				b["snare"] = 0
				b["doll"] = 0
				b["doll_taps"] = 0
				b["doll_t"] = 0.0
	cross_t = float(d.get("cross_t", d.get("horus_cross_t", 0.0)))
	yank_t = float(d.get("yank_t", d.get("horus_yank_t", 0.0)))
	doll_t = float(d.get("doll_t", d.get("horus_doll_t", 0.0)))
	doll_strings = int(d.get("doll_strings", d.get("horus_doll_strings", 0)))
	doll_taps = int(d.get("doll_taps", d.get("horus_doll_taps", 0)))
	snare_t = float(d.get("snare_t", d.get("horus_snare_t", 0.0)))
	pull_bonus_pending = bool(d.get("pull_bonus_pending", d.get("horus_pull_bonus_pending", false)))
	var cc = d.get("cross_cells", d.get("horus_cross_bar", d.get("horus_cross_cells", d.get("cross_bar", []))))
	if cc is Array and cc.size() >= 2:
		var ba = _block_at_cell(_horus_cell(cc[0]))
		var bb = _block_at_cell(_horus_cell(cc[1]))
		if ba != null and bb != null:
			cross_a = ba
			cross_b = bb
			_set_block_field(cross_a, "cross_bar", 1)
			_set_block_field(cross_b, "cross_bar", 1)
	var yp = d.get("yank_pairs", d.get("horus_yank_pairs", d.get("string_yank", [])))
	if yp is Array:
		for entry in yp:
			var pair := _pair_of_cells(entry)
			if pair.size() < 2:
				continue
			var ba2 = _block_at_cell(pair[0])
			var bb2 = _block_at_cell(pair[1])
			if ba2 != null and bb2 != null:
				yank_pairs.append([ba2, bb2])
				_set_block_field(ba2, "yank", 1)
				_set_block_field(bb2, "yank", 1)
	var dc = d.get("doll_cell", d.get("horus_doll_cell", d.get("set_doll", d.get("horus_set_doll", [-1, -1]))))
	var dcell := _horus_cell(dc)
	var dblk = _block_at_cell(dcell)
	if dblk != null and dcell.x >= 0:
		doll_block = dblk
		doll_cell = dcell
		_set_block_field(dblk, "doll", doll_strings)
		_set_block_field(dblk, "doll_t", doll_t)
		_set_block_field(dblk, "doll_taps", doll_taps)
	_horus_restore_snare_taut(d)


func _horus_restore_snare_taut(d: Dictionary) -> void:
	var se = d.get("snare_ends", d.get("horus_snare_ends", []))
	if se is Array and se.size() >= 2:
		var sa = _block_at_cell(_horus_cell(se[0]))
		var sb = _block_at_cell(_horus_cell(se[1]))
		if sa != null and sb != null:
			snare_a = sa
			snare_b = sb
			_set_block_field(sa, "snare", 1)
			_set_block_field(sb, "snare", 1)
			snare_mid = []
			var sm = d.get("snare_mid", d.get("horus_snare_mid", []))
			if sm is Array:
				for mc in sm:
					var mb = _block_at_cell(_horus_cell(mc))
					if mb != null:
						snare_mid.append(mb)
						_set_block_field(mb, "snare", 2)
	var tp = d.get("taut_pairs", d.get("horus_taut_pairs", []))
	if tp is Array:
		for entry in tp:
			if not (entry is Array) or entry.size() < 2:
				continue
			var ta = _block_at_cell(_horus_cell(entry[0]))
			var tb = _block_at_cell(_horus_cell(entry[1]))
			if ta != null and tb != null:
				var lvl := int(entry[2]) if entry.size() >= 3 else 1
				taut_strings.append({"a": ta, "b": tb, "lvl": lvl})


# ---------------- Input (dragging) ----------------

func cell_center(p: Vector2i) -> Vector2:
	return Vector2(p.x * CELL + CELL * 0.5, p.y * CELL - rise_offset + CELL * 0.5)


func pos_to_cell(pos: Vector2) -> Vector2i:
	var c := int(floor(pos.x / CELL))
	var r := int(floor((pos.y + rise_offset) / CELL))
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return Vector2i(-1, -1)
	return Vector2i(c, r)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press(event.position)
		else:
			release()
		accept_event()
	elif event is InputEventMouseMotion:
		if drag_active:
			drag(event.position)
			accept_event()
		elif _buf_active:
			_buf_pos = event.position
			accept_event()


func _update_input_buffer(delta: float) -> void:
	if not _buf_active:
		return
	_buf_t -= delta
	if _buf_t <= 0.0 or not running or over:
		_buf_active = false
		return
	var cell := pos_to_cell(_buf_pos)
	if cell.x < 0:
		return
	var b = grid[cell.y][cell.x]
	if b != null and b.s == S.IDLE and not _arriving(cell.y, cell.x):
		_buf_active = false
		press(_buf_pos)


func press(pos: Vector2) -> void:
	if not running or over or input_locked:
		return
	if sobek.press(pos):
		return
	var cell := pos_to_cell(pos)
	if cell.x < 0:
		return
	var b = grid[cell.y][cell.x]
	if b == null or b.s == S.CLEAR:
		return
	if _arriving(cell.y, cell.x):
		return
	if b.s == S.FALL or (bool(b.get("sky", false)) and b.fy < 0.0):
		_buf_active = true
		_buf_pos = pos
		_buf_t = INPUT_BUFFER
		return
	_buf_active = false
	if float(b.bound) > 0.0:
		bind_refused.emit(cell)
		return
	# Negative seal block: swappable like a normal block (never matches), but a press without dragging counts as a tap.
	# The chameleon works the same way: dragging moves it, a tap spends it. A whole drum, Apep's rock and the red mummy
	# are pressed the same way: dragged they slide like a heavy block, let go without dragging they take one tap.
	_seal_tap_cell = Vector2i(-1, -1)
	if b.sp == "seal" or b.sp == "chameleon" or b.sp == "scale" or b.sp == "mummy" or int(b.get("drum", 0)) == 1 or _set_tappable(b) or _horus_tappable(b) or sobek.is_wave_target(cell):
		_seal_tap_cell = cell
		_seal_tap_pos = pos
		_seal_tap_moved = false
	_close_drag()   # a drag whose release never came
	_drag_stone = b
	drag_active = true
	drag_cell = cell
	drag_px = pos.x
	drag_py = pos.y
	drag_start = pos


## Release of the pointer: a block tapped without dragging takes one tap (seal, drum, rock, mummy) or a chameleon is spent.
func release() -> void:
	var was_drag := drag_active
	drag_active = false
	_buf_active = false
	if was_drag and _seal_tap_cell.x >= 0 and not _seal_tap_moved and running and not over:
		var tapped = grid[_seal_tap_cell.y][_seal_tap_cell.x] if _seal_tap_cell.y >= 0 and _seal_tap_cell.y < ROWS else null
		if sobek.tap(_seal_tap_cell):
			pass
		elif tapped != null and int(tapped.get("drum", 0)) == 1:
			tap_drum(_seal_tap_cell)
		elif tapped != null and int(tapped.get("war_drum", 0)) > 0:
			tap_war_drum(_seal_tap_cell)
		elif tapped != null and signal_t > 0.0 and signal_block != null and is_same(tapped, signal_block):
			tap_set_signal(_seal_tap_cell)
		elif tapped != null and order_stage == 2 and _order_index_of(tapped) >= 0:
			tap_set_order(tapped)
		elif tapped != null and _is_doll_block(tapped):
			tap_set_doll(_seal_tap_cell)
		elif tapped != null and tapped.sp == "scale":
			tap_rock(_seal_tap_cell)
		elif tapped != null and tapped.sp == "mummy":
			tap_mummy(_seal_tap_cell)
		elif not tap_seal(_seal_tap_cell):
			tap_chameleon(_seal_tap_cell)
	_seal_tap_cell = Vector2i(-1, -1)
	_seal_tap_moved = false
	_close_drag()


## The cell under the finger may hold another stone by now (the first one matched or fell): from here on it is another move.
func _check_drag_stone() -> void:
	var held = grid[drag_cell.y][drag_cell.x]
	if not is_same(held, _drag_stone):
		_close_drag()
		_drag_stone = held


func drag(pos: Vector2) -> void:
	if not running or over:
		drag_active = false
		return
	if input_locked:
		return
	drag_px = pos.x
	if _seal_tap_cell.x >= 0 and (absf(pos.x - _seal_tap_pos.x) > 14.0 or absf(pos.y - _seal_tap_pos.y) > 14.0):
		_seal_tap_moved = true
	if allow_vertical_swap or allow_diagonal_swap:
		_drag_free(pos)
		return
	var target := clampi(int(floor(pos.x / CELL)), 0, COLS - 1)
	var guard := 0
	while target != drag_cell.x and guard < COLS:
		guard += 1
		if drag_cell.y < 0 or _move_block(drag_cell.y, drag_cell.x) == null:
			drag_active = false
			return
		_check_drag_stone()
		var dir := 1 if target > drag_cell.x else -1
		var left := mini(drag_cell.x, drag_cell.x + dir)
		if try_swap(drag_cell.y, left):
			_seal_tap_moved = true
			drag_cell.x += dir
		else:
			break


## Dragging when the block can also leave its row (daily modifiers 10 and 11). The block follows the finger to the cell it is
## over: across a side, the usual horizontal swap; past a corner, the diagonal one; up or down, the vertical one. A finger
## heading for a corner crosses a side first, so near a corner the step waits until the finger shows which one it wants. The
## height only counts after the finger moved DRAG_RISE cells up or down: the stack rises under a finger that is still.
const DRAG_RISE := 0.3
const DRAG_STRAIGHT := 0.8       # cells from the centre where a slanted drag settles for the straight step


func _drag_free(pos: Vector2) -> void:
	drag_py = pos.y
	for guard in COLS:
		if drag_cell.y < 0 or _move_block(drag_cell.y, drag_cell.x) == null:
			drag_active = false
			return
		var step := drag_step(pos)
		if step == Vector2i.ZERO:
			return
		_check_drag_stone()
		var ok := false
		if step.y == 0:
			ok = drag_cell.x + step.x >= 0 and try_swap(drag_cell.y, mini(drag_cell.x, drag_cell.x + step.x))
		elif step.x == 0:
			ok = vertical_ok(Vector2i(drag_cell.x, mini(drag_cell.y, drag_cell.y + step.y))) \
				and try_swap_vertical(drag_cell.y, drag_cell.x, step.y)
		else:
			ok = try_swap_diagonal(drag_cell, step)
		if not ok:
			return
		_seal_tap_moved = true
		drag_cell += step
		if step.y != 0:
			drag_start = pos


## The step the finger at `pos` asks of the held block (ZERO: none yet).
func drag_step(pos: Vector2) -> Vector2i:
	var off := (pos - cell_center(drag_cell)) / CELL
	var ax := absf(off.x)
	var ay := absf(off.y) if absf(pos.y - drag_start.y) >= CELL * DRAG_RISE else 0.0
	var sx := 1 if off.x > 0.0 else -1
	var sy := 1 if off.y > 0.0 else -1
	if allow_diagonal_swap and ax > 0.5 and ay > 0.5:
		return Vector2i(sx, sy)
	if ax > 0.5 and ax >= ay and (not allow_diagonal_swap or ay <= DRAG_RISE or ax > DRAG_STRAIGHT):
		return Vector2i(sx, 0)
	if allow_vertical_swap and ay > 0.5 and ay > ax and (not allow_diagonal_swap or ax <= DRAG_RISE or ay > DRAG_STRAIGHT):
		return Vector2i(0, sy)
	return Vector2i.ZERO
