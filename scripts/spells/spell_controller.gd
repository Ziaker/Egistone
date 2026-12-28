class_name SpellController
extends RefCounted

## A spell was really cast (its charge is spent now).
signal spent(spell_id: String)

## Core state machine for the gods' 4 spells: symbol-driven charging, radiant bonuses, 4s slow-mo aiming,
## 10s fail cooldown (preserving 100% charge) for gestures left empty, levels 1-3, and 5,000-point guaranteed
## upgrades. A stencil drawing spell is never refused and never gets a cooldown: it casts and a miss costs
## GRADE_MISS_PENALTY points (creator, 2026-12-24).
## Ra (default) and Anubis share this state machine; each god has its own spell list in data.gd.

const DataScript = preload("res://scripts/data.gd")
const SPELL_ORDER := ["line_cut", "sun_beam", "divine_light", "light_burst"]   # Ra (kept as the default order)
const ANUBIS_SPELL_ORDER := ["mummy_path", "linen_wrap", "ankh_return", "duat_flames"]
const SET_SPELL_ORDER := ["copy_beat", "drumming", "drum_block", "rhythm"]
const HORUS_SPELL_ORDER := ["pull_strings", "free_strings", "set_puppet", "taut_string"]
const SOBEK_SPELL_ORDER := ["high_tide", "hungry_wave", "scaly_block", "open_jaws"]
const ANKH_CHOOSE_TIME := 3.0
const BASE_CHARGE_PER_BLOCK := 10.0
const UNIVERSAL_SHARE := 0.4
## Radiant stones (creator, 2026-12-19): base charge 1.5x (was 3x). Shop card "Coração Radiante" stacks up to
## 3 times; each copy adds +1x (1.5x base -> 2.5x -> 3.5x -> 4.5x at 3 copies).
const RADIANT_BASE_MULT := 1.5
const RADIANT_HEART_MAX_STACKS := 3
const RADIANT_HEART_STACK_BONUS := 1.0
## Drawing spells (divine_light triangle, light_burst X): the stencil is also the grading guide. A wrong or
## incomplete drawing still casts the spell; the drawing earns a grade and adds bonus points (creator, 2026-12-16).
## A missed drawing is never refused and never gets a cooldown: it casts and costs GRADE_MISS_PENALTY points (creator, 2026-12-24).
const STENCIL_TOL := 30.0          # px (720x1280 layout) a stroke may stray from the stencil and still count
const STENCIL_TRIANGLE := [Vector2(0, -110), Vector2(110, 90), Vector2(-110, 90)]   # relative to the board center
const STENCIL_X := [[Vector2(-95, -95), Vector2(95, 95)], [Vector2(95, -95), Vector2(-95, 95)]]
const GRADE_NICE := "nice"
const GRADE_GOOD := "good"
const GRADE_PERFECT := "perfect"
const GRADE_TRY_AGAIN := "try_again"
## Correctness bands (creator, 2026-12-16): NICE ~25%, GOOD ~50%, PERFECT ~100% of the stencil; below NICE is a miss.
const GRADE_NICE_MIN := 0.25
const GRADE_GOOD_MIN := 0.5
const GRADE_PERFECT_MIN := 0.9
const GRADE_POINTS := {"nice": 100, "good": 500, "perfect": 1000}
const GRADE_MISS_PENALTY := 250    # points lost on a missed drawing (TRY_AGAIN): the spell still casts, no cooldown
const DRAW_STROKE_MIN := 24.0      # px: shorter strokes are taps and ignored
const DRAW_CAST_MIN := 90.0        # px of drawing needed before a drawing spell casts (same threshold as before)
const DRAW_PAUSE_CAST := 0.9       # s: after the first stroke of the 2-stroke X, wait this long for the second

var god_id := "ra"
var defs: Array = []
var order: Array = []
var spells := {}
var aiming_spell := ""
var aim_time_left := 0.0
var _paid := {}            # spells paid by commit_aim whose cast has not landed yet
var ink_budget := 0.0
var ink_used := 0.0
var strokes_allowed := 1
var ink_bonus := 0.0
var beam_extra_cols := 0   # run relic (Sun Lens): +1 column on the Sun Beam
var divine_light_left := 0.0
var divine_light_level := 1  # of the cast that is shining: the card may leave the hand meanwhile (daily modifier 3)
var next_upgrade_score := DataScript.SPELL_UPGRADE_SCORE_STEP
var charge_mult := 1.0   # run relics (Djed Pillar, Ankh Amulet, Double Crown)
var radiant_heart_stacks := 0   # shop card "Coração Radiante": 0..3 extra +1x on the radiant multiplier
# ---- Anubis spell state (2026-12-19) ----
var wrap_left := 0.0          # linen_wrap: seconds the top stays locked; no recharge while > 0
var wrap_total := 0.0
# ---- Set spell state (2026-12-24) ----
var drum_left := 0.0          # drumming: seconds the score/drum-stop effect lasts; no recharge while > 0
var drum_total := 0.0
# ---- Horus spell state (2026-12-25) ----
var free_left := 0.0          # free_strings: seconds of vertical (and Lv.3 diagonal) swaps; no recharge while > 0
var free_total := 0.0
var free_level := 1
# ---- Sobek spell state (creator, 2026-12-26) ----
var wave_left := 0.0          # hungry_wave: seconds the wave lasts; no recharge while > 0
var wave_total := 0.0
var jaws_left := 0.0          # open_jaws: seconds the jaws stay open; no recharge while > 0
var jaws_total := 0.0
var jaws_level := 1
var ankh_phase := ""          # "" | "choose" (3s pick of a destroyed block) | "place" (click a board block) | "scaly"
var ankh_choose_left := 0.0
var ankh_choices: Array = []  # [{t, sp}] oldest -> newest among the offered destroyed blocks
var ankh_pick := -1


func _init(p_god_id: String = "ra") -> void:
	god_id = p_god_id if p_god_id in ["ra", "anubis", "set", "horus", "sobek"] else "ra"
	defs = DataScript.spell_list(god_id)
	order = DataScript.spell_order(god_id)
	reset()


static func _spell_def(id: String) -> Dictionary:
	for sp in DataScript.RA_SPELLS:
		if sp.id == id:
			return sp
	for sp in DataScript.ANUBIS_SPELLS:
		if sp.id == id:
			return sp
	for sp in DataScript.SET_SPELLS:
		if sp.id == id:
			return sp
	for sp in DataScript.HORUS_SPELLS:
		if sp.id == id:
			return sp
	for sp in DataScript.SOBEK_SPELLS:
		if sp.id == id:
			return sp
	return {}


static func _ellipse_segments(center: Vector2, rx: float, ry: float, n: int = 16) -> Array:
	var segs := []
	var prev := center + Vector2(rx, 0.0)
	for k in range(1, n + 1):
		var a := TAU * float(k) / float(n)
		var p := center + Vector2(cos(a) * rx, sin(a) * ry)
		segs.append([prev, p])
		prev = p
	return segs


## Segments of the drawing stencil shown while aiming (relative to the board center). Empty for spells without one.
## Ra: divine_light triangle, light_burst X. Anubis: linen_wrap infinity loop, ankh_return compact ankh, duat_flames angular scales.
static func stencil_segments(spell_id: String) -> Array:
	if spell_id == "divine_light":
		return [[STENCIL_TRIANGLE[0], STENCIL_TRIANGLE[1]], [STENCIL_TRIANGLE[1], STENCIL_TRIANGLE[2]], [STENCIL_TRIANGLE[2], STENCIL_TRIANGLE[0]]]
	if spell_id == "light_burst":
		return [[STENCIL_X[0][0], STENCIL_X[0][1]], [STENCIL_X[1][0], STENCIL_X[1][1]]]
	if spell_id == "linen_wrap":
		# infinity loop (lemniscate, creator pick 2026-12-21): one continuous finger stroke, ~240 x 92 px
		var segs := []
		var n := 48
		var prev := Vector2.ZERO
		for i in range(n + 1):
			var t := PI * 0.5 + TAU * float(i) / float(n)
			var denom := 1.0 + sin(t) * sin(t)
			var p := Vector2(cos(t) * 120.0 / denom, sin(t) * cos(t) * 130.0 / denom)
			if i > 0:
				segs.append([prev, p])
			prev = p
		return segs
	if spell_id == "ankh_return":
		# compact ankh (creator pick 2026-12-21): ~176 x 252 px, 2 strokes (stem + loop continuous, then crossbar)
		var segs := [[Vector2(0, 120), Vector2(0, -20)]]
		var n := 22
		var prev := Vector2(0, -20)
		for k in range(1, n + 1):
			var a := PI * 0.5 + TAU * float(k) / float(n)
			var p := Vector2(cos(a) * 48.0, -76.0 + sin(a) * 56.0)
			segs.append([prev, p])
			prev = p
		segs.append([Vector2(-88, -12), Vector2(88, -12)])
		return segs
	if spell_id == "duat_flames":
		# simplified angular scales (creator pick 2026-12-21): ~252 x 196 px, 2 strokes (post, then beam + V-pans)
		return [
			[Vector2(0, -96), Vector2(0, 100)],
			[Vector2(-126, -62), Vector2(-94, -14)],
			[Vector2(-94, -14), Vector2(-62, -62)],
			[Vector2(-62, -62), Vector2(62, -62)],
			[Vector2(62, -62), Vector2(94, -14)],
			[Vector2(94, -14), Vector2(126, -62)],
		]
	if spell_id == "drumming":
		# Set drumming: narrow upright rectangle (the handle) with a circle on top
		var segs := _ellipse_segments(Vector2(0, -64), 46, 46, 20)
		segs.append_array([[Vector2(-13, -18), Vector2(-13, 118)], [Vector2(-13, 118), Vector2(13, 118)],
			[Vector2(13, 118), Vector2(13, -18)], [Vector2(13, -18), Vector2(-13, -18)]])
		return segs
	if spell_id == "free_strings":
		return [[Vector2(0, -104), Vector2(0, 104)], [Vector2(-104, 0), Vector2(104, 0)]]
	if spell_id == "set_puppet":
		var head := _ellipse_segments(Vector2(0, -72), 32, 32, 18)
		head.append_array([[Vector2(-36, -32), Vector2(-42, 38)], [Vector2(-42, 38), Vector2(42, 38)],
			[Vector2(42, 38), Vector2(36, -32)], [Vector2(36, -32), Vector2(-36, -32)]])
		var limbs := [[Vector2(-78, -8), Vector2(-38, -8)], [Vector2(38, -8), Vector2(78, -8)],
			[Vector2(-18, 38), Vector2(-28, 112)], [Vector2(18, 38), Vector2(28, 112)],
			[Vector2(-78, -8), Vector2(-86, -56)], [Vector2(78, -8), Vector2(86, -56)],
			[Vector2(-86, -56), Vector2(86, -56)]]
		return head + limbs
	if spell_id == "drum_block":
		# Set drum_block: 3 circles side by side
		var segs2 := []
		for cx in [-96.0, 0.0, 96.0]:
			segs2.append_array(_ellipse_segments(Vector2(cx, 0), 40, 40, 18))
		return segs2
	if spell_id == "high_tide":
		# Sobek high_tide: two waves, 24 steps across 240 px, 34 px amplitude
		var segs3 := []
		for y0 in [-56.0, 56.0]:
			var prev := Vector2(-120.0, y0 + 34.0 * sin(TAU * -120.0 / 160.0))
			for i in range(1, 25):
				var x := -120.0 + 10.0 * float(i)
				var p := Vector2(x, y0 + 34.0 * sin(TAU * x / 160.0))
				segs3.append([prev, p])
				prev = p
		return segs3
	if spell_id == "scaly_block":
		# Sobek scaly_block: a crocodile in profile, 2 strokes
		var polys: Array = [
			[Vector2(-134, -26), Vector2(-78, -4), Vector2(-56, -30), Vector2(-34, -6), Vector2(-12, -32),
				Vector2(10, -8), Vector2(30, -36), Vector2(58, -36), Vector2(74, -12), Vector2(134, -12)],
			[Vector2(134, -12), Vector2(64, 6), Vector2(126, 26), Vector2(56, 26), Vector2(46, 50), Vector2(22, 26),
				Vector2(-34, 26), Vector2(-46, 50), Vector2(-70, 22), Vector2(-134, -26)],
		]
		var segs4 := []
		for poly in polys:
			for i in range(1, poly.size()):
				segs4.append([poly[i - 1], poly[i]])
		return segs4
	if spell_id == "open_jaws":
		# Sobek open_jaws: a V lying on its side, 1 stroke
		return [[Vector2(110, -86), Vector2(-110, 0)], [Vector2(-110, 0), Vector2(110, 86)]]
	return []


## How many strokes the drawing takes: the triangle is one continuous outline, the X is two diagonals.
## Anubis: infinity = 1 continuous stroke, compact ankh = 2 (stem+loop, crossbar), angular scales = 2 (post, beam+pans).
static func stencil_strokes(spell_id: String) -> int:
	if spell_id == "high_tide" or spell_id == "scaly_block":
		return 2
	if spell_id == "light_burst" or spell_id == "ankh_return" or spell_id == "duat_flames" or spell_id == "drumming" or spell_id == "free_strings" or spell_id == "set_puppet":
		return 2
	if spell_id == "drum_block":
		return 3
	return 1


## How correct a freehand drawing is (0..1): stencil coverage × stroke precision against the stencil
## (screen-space strokes, stencil center `mid`). A drawing that ignores the stencil scores near 0.
static func drawing_correctness(spell_id: String, strokes: Array, mid: Vector2) -> float:
	var segs := stencil_segments(spell_id)
	if segs.is_empty():
		return 0.0
	var stencil: Array = []
	for seg in segs:
		var a: Vector2 = mid + seg[0]
		var b: Vector2 = mid + seg[1]
		var n := maxi(2, int(ceil(a.distance_to(b) / 8.0)))
		for i in n + 1:
			stencil.append(a.lerp(b, float(i) / n))
	var drawn: Array = []
	for st in strokes:
		if st.size() < 2:
			continue
		for i in range(1, st.size()):
			var a: Vector2 = st[i - 1]
			var b: Vector2 = st[i]
			var d := a.distance_to(b)
			if d <= 0.0:
				continue
			var n := maxi(1, int(ceil(d / 8.0)))
			for k in n:
				drawn.append(a.lerp(b, float(k) / n))
		drawn.append(st.back())
	if drawn.is_empty():
		return 0.0
	var covered := 0
	for sp in stencil:
		var p: Vector2 = sp
		for dq in drawn:
			if p.distance_to(dq) <= STENCIL_TOL:
				covered += 1
				break
	var near := 0
	for dq in drawn:
		var q: Vector2 = dq
		for sp in stencil:
			if q.distance_to(sp) <= STENCIL_TOL:
				near += 1
				break
	var coverage := float(covered) / float(stencil.size())
	var precision := float(near) / float(drawn.size())
	return coverage * precision


## Grades a drawing: PERFECT (~100% correct), GOOD (~50%), NICE (~25%), or TRY_AGAIN when the drawing did not
## attempt the stencil (< 25% correct). Every grade still lets the spell cast with no cooldown; TRY_AGAIN loses
## GRADE_MISS_PENALTY points instead of earning bonus points (creator, 2026-12-24).
static func grade_drawing(spell_id: String, strokes: Array, mid: Vector2) -> String:
	if stencil_segments(spell_id).is_empty():
		return GRADE_TRY_AGAIN
	var correct := drawing_correctness(spell_id, strokes, mid)
	if correct >= GRADE_PERFECT_MIN:
		return GRADE_PERFECT
	if correct >= GRADE_GOOD_MIN:
		return GRADE_GOOD
	if correct >= GRADE_NICE_MIN:
		return GRADE_NICE
	return GRADE_TRY_AGAIN


## Multiplier applied to a radiant stone's charge: 1.5x base + 1x per Coração Radiante stack (max 3).
func radiant_charge_mult() -> float:
	return RADIANT_BASE_MULT + float(clampi(radiant_heart_stacks, 0, RADIANT_HEART_MAX_STACKS)) * RADIANT_HEART_STACK_BONUS


func set_radiant_heart_stacks(stacks: int) -> void:
	radiant_heart_stacks = clampi(stacks, 0, RADIANT_HEART_MAX_STACKS)


func reset() -> void:
	spells.clear()
	for sp in defs:
		spells[sp.id] = {
			"id": sp.id,
			"symbol": int(sp.symbol),
			"charge": 0.0,
			"level": 1,
			"cooldown": 0.0,
		}
	aiming_spell = ""
	aim_time_left = 0.0
	_paid.clear()
	ink_budget = 0.0
	ink_used = 0.0
	strokes_allowed = 1
	ink_bonus = 0.0
	divine_light_left = 0.0
	divine_light_level = 1
	next_upgrade_score = DataScript.SPELL_UPGRADE_SCORE_STEP
	radiant_heart_stacks = 0
	wrap_left = 0.0
	wrap_total = 0.0
	drum_left = 0.0
	drum_total = 0.0
	free_left = 0.0
	free_total = 0.0
	free_level = 1
	wave_left = 0.0
	wave_total = 0.0
	jaws_left = 0.0
	jaws_total = 0.0
	jaws_level = 1
	ankh_phase = ""
	ankh_choose_left = 0.0
	ankh_choices = []
	ankh_pick = -1


## Daily modifier 3: the four slots get other spells. Each slot keeps its charge, level and cooldown.
func set_order(ids: Array) -> void:
	var slots := {}
	var new_defs := []
	for i in ids.size():
		var def := _spell_def(String(ids[i]))
		var st: Dictionary = spells[order[i]]
		slots[def.id] = {"id": def.id, "symbol": int(def.symbol), "charge": st.charge, "level": st.level, "cooldown": st.cooldown}
		new_defs.append(def)
	defs = new_defs
	order = ids.duplicate()
	spells = slots


func spell_for_symbol(symbol: int) -> String:
	for sp in defs:
		if int(sp.symbol) == symbol:
			return String(sp.id)
	return ""


func spell_targets_for_symbol(symbol: int) -> Array:
	var direct := spell_for_symbol(symbol)
	if direct != "":
		return [direct]
	return order.duplicate()


func is_ready(spell_id: String) -> bool:
	if not spells.has(spell_id):
		return false
	var st: Dictionary = spells[spell_id]
	return float(st.charge) >= 100.0 and float(st.cooldown) <= 0.0


func get_level(spell_id: String) -> int:
	return int(spells.get(spell_id, {}).get("level", 1))


func get_charge(spell_id: String) -> float:
	return float(spells.get(spell_id, {}).get("charge", 0.0))


func get_cooldown(spell_id: String) -> float:
	return float(spells.get(spell_id, {}).get("cooldown", 0.0))


func is_divine_gilded() -> bool:
	return divine_light_left > 0.0 and _light_level() >= 3


## Level of the light that is shining; a level won meanwhile counts at once.
func _light_level() -> int:
	return maxi(divine_light_level, get_level("divine_light"))


## Routes cleared symbols & radiant tiles to matching spells.
## Unit destructions (is_true_match == false) grant reduced charge and never recharge `source_spell`.
func add_charge_from_clear(symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool) -> Dictionary:
	var gained := {}
	if divine_light_left > 0.0 and is_true_match and _light_level() >= 2:
		var dl_def: Dictionary = _spell_def("divine_light")
		var reset_sym := int(dl_def.reset_symbol[_light_level() - 1])
		if reset_sym >= 0 and int(symbol_counts.get(reset_sym, 0)) > 0:
			divine_light_left = float(dl_def.duration)
	var mult := 1.0 if is_true_match else DataScript.UNIT_DESTROY_CHARGE_MULT
	if is_divine_gilded():
		mult *= 1.5
	mult *= charge_mult
	for sym_key in symbol_counts:
		var sym := int(sym_key)
		var count := int(symbol_counts[sym_key])
		var rad := mini(count, int(radiant_counts.get(sym_key, 0)))
		var units := float(count - rad) + float(rad) * radiant_charge_mult()
		var targets := spell_targets_for_symbol(sym)
		var share := 1.0 if targets.size() == 1 else UNIVERSAL_SHARE
		var raw_amount := units * BASE_CHARGE_PER_BLOCK * share * mult
		for sid in targets:
			if not is_true_match and sid == source_spell:
				continue
			if sid == "linen_wrap" and wrap_left > 0.0:
				continue   # the bandage spell only recharges after its effect ends (creator, 2026-12-19)
			if sid == "drumming" and drum_left > 0.0:
				continue   # Set's drumming spell only recharges after its effect ends
			if sid == "free_strings" and free_left > 0.0:
				continue   # Horus's free strings only recharges after its effect ends
			if sid == "hungry_wave" and wave_left > 0.0:
				continue   # Sobek's hungry wave only recharges when it ends
			if sid == "open_jaws" and jaws_left > 0.0:
				continue   # Sobek's open jaws only recharges when it ends
			var st: Dictionary = spells[sid]
			var before := float(st.charge)
			st.charge = minf(100.0, before + raw_amount)
			gained[sid] = float(gained.get(sid, 0.0)) + raw_amount
	return gained


func begin_aim(spell_id: String) -> bool:
	if aiming_spell != "" or not is_ready(spell_id):
		return false
	aiming_spell = spell_id
	aim_time_left = DataScript.SPELL_SLOWMO_TIME
	if spell_id == "line_cut":
		var def: Dictionary = _spell_def("line_cut")
		var lvl := get_level("line_cut")
		ink_budget = float(def.ink_base) * float(def.ink_mult[lvl - 1]) * (1.0 + ink_bonus)
		ink_used = 0.0
		strokes_allowed = int(def.strokes[lvl - 1])
	return true


func tick(real_delta: float, game_delta: float) -> String:
	for sid in order:
		var st: Dictionary = spells[sid]
		if float(st.cooldown) > 0.0:
			st.cooldown = maxf(0.0, float(st.cooldown) - game_delta)
	if divine_light_left > 0.0:
		divine_light_left = maxf(0.0, divine_light_left - game_delta)
	if wrap_left > 0.0:
		wrap_left = maxf(0.0, wrap_left - game_delta)
	if drum_left > 0.0:
		drum_left = maxf(0.0, drum_left - game_delta)
	if free_left > 0.0:
		free_left = maxf(0.0, free_left - game_delta)
	if wave_left > 0.0:
		wave_left = maxf(0.0, wave_left - game_delta)
	if jaws_left > 0.0:
		jaws_left = maxf(0.0, jaws_left - game_delta)
	if ankh_phase == "choose":
		ankh_choose_left = maxf(0.0, ankh_choose_left - real_delta)
		if ankh_choose_left <= 0.0:
			ankh_phase = ""
			ankh_choices = []
			ankh_pick = -1
			return "ankh_expired"
	if ankh_phase == "scaly":
		ankh_choose_left = maxf(0.0, ankh_choose_left - real_delta)
		if ankh_choose_left <= 0.0:
			ankh_phase = ""
			ankh_choose_left = 0.0
			return "scaly_expired"
	if aiming_spell != "":
		aim_time_left -= real_delta
		if aim_time_left <= 0.0:
			if aiming_spell == "copy_beat":
				aim_time_left = 0.0
				return "copy_beat_timeout"   # the game casts with the picks already made, if any
			if aiming_spell == "mummy_path":
				aim_time_left = 0.0
				return "mummy_path_timeout"  # the game casts with the picks already made, if any
			fail_aim()
			return "aim_failed"
	return ""


## Fails an aim that drew nothing (or a spell without a drawing stencil): keeps 100% charge intact and starts the
## 10-second cooldown. A stencil drawing spell with something drawn always casts, so it never gets here (creator, 2026-12-24).
func fail_aim() -> String:
	if aiming_spell == "":
		return ""
	var failed := aiming_spell
	aiming_spell = ""
	aim_time_left = 0.0
	spells[failed].charge = 100.0
	spells[failed].cooldown = DataScript.SPELL_FAIL_COOLDOWN
	return failed


## The gesture succeeded: the charge is spent now and the aim clock stops, while the spell's FX plays its
## anticipation; the cast_* call lands on the board at the FX's impact frame.
func commit_aim(spell_id: String) -> void:
	_consume(spell_id)
	_paid[spell_id] = true


func _consume(spell_id: String) -> void:
	spent.emit(spell_id)
	spells[spell_id].charge = 0.0
	aiming_spell = ""
	aim_time_left = 0.0


## A cast that lands after commit_aim is already paid: by then the player may be aiming another spell.
func _pay(spell_id: String) -> void:
	if not _paid.erase(spell_id):
		_consume(spell_id)


## A cast that never reached the board (the target changed while its FX played): the paid charge comes back.
func refund_paid(spell_id: String) -> void:
	if _paid.erase(spell_id) and spells.has(spell_id):
		spells[spell_id].charge = 100.0


func cast_line_cut(board, cells: Array) -> Dictionary:
	if cells.is_empty():
		var failed := fail_aim()
		return {"ok": false, "failed": failed}
	var lvl := get_level("line_cut")
	_pay("line_cut")
	var destroyed: int = board.destroy_cells(cells, "line_cut", false)
	return {"ok": true, "destroyed": destroyed, "level": lvl, "bonus_mult": 1.35 if lvl >= 3 else 1.0}


## Columns a Sun Beam aimed at `col` will hit (for the FX, before the cast).
func sun_beam_cols(col: int, extra_cols: int = 0) -> Dictionary:
	var def: Dictionary = _spell_def("sun_beam")
	var lvl := get_level("sun_beam")
	var col_count := int(def.cols[lvl - 1]) + extra_cols + beam_extra_cols
	var start_col := clampi(col, 0, maxi(0, Board.COLS - col_count))
	var hit_cols := []
	for c in range(start_col, mini(Board.COLS, start_col + col_count)):
		hit_cols.append(c)
	return {"cols": hit_cols, "bottom_row": bool(def.bottom_row[lvl - 1])}


func cast_sun_beam(board, col: int, extra_cols: int = 0) -> Dictionary:
	var def: Dictionary = _spell_def("sun_beam")
	var lvl := get_level("sun_beam")
	var col_count := int(def.cols[lvl - 1]) + extra_cols + beam_extra_cols
	var start_col := clampi(col, 0, maxi(0, Board.COLS - col_count))
	var hit_cols := []
	var cells := []
	for c in range(start_col, mini(Board.COLS, start_col + col_count)):
		hit_cols.append(c)
		for r in Board.ROWS:
			cells.append(Vector2i(c, r))
	var hit_bottom := bool(def.bottom_row[lvl - 1])
	if hit_bottom:
		for c in Board.COLS:
			var p := Vector2i(c, Board.ROWS - 1)
			if not (p in cells):
				cells.append(p)
	_pay("sun_beam")
	var destroyed: int = board.destroy_cells(cells, "sun_beam", false)
	return {"ok": true, "destroyed": destroyed, "cols": hit_cols, "bottom_row": hit_bottom, "level": lvl}


func cast_divine_light(board) -> Dictionary:
	var def: Dictionary = _spell_def("divine_light")
	var lvl := get_level("divine_light")
	_consume("divine_light")
	divine_light_left = float(def.duration)
	divine_light_level = lvl
	var matchable: Array = board.find_matchable_cells()
	return {"ok": true, "duration": divine_light_left, "level": lvl, "matchable": matchable}


func cast_light_burst(board) -> Dictionary:
	var def: Dictionary = _spell_def("light_burst")
	var lvl := get_level("light_burst")
	var count := int(def.marks[lvl - 1])
	_consume("light_burst")
	var marked: Array = board.mark_light_burst(count)
	return {"ok": true, "marked": marked, "level": lvl}


func eligible_upgrades() -> Array:
	var out := []
	for sid in order:
		if get_level(sid) < int(_spell_def(sid).max_level):
			out.append(sid)
	return out


# =====================================================================================================
# Anubis spells (creator, 2026-12-19)
# =====================================================================================================

## Spell 1 targets at the current level: 1 / 2 / 3 blocks.
func mummy_target_count() -> int:
	var def: Dictionary = _spell_def("mummy_path")
	var lvl := clampi(get_level("mummy_path"), 1, int(def.max_level))
	return int(def.targets[lvl - 1])


## Spell 1 (Múmia Viajante): turns the chosen blocks into walking mummies of their own colour (a universal
## wildcard becomes a white universal mummy). At Lv.3 it also converts up to 3 negative blocks on the board
## (red mummies and Apep rocks) into white universal mummies.
func cast_mummy_path(board, cells: Array) -> Dictionary:
	var def: Dictionary = _spell_def("mummy_path")
	var lvl := get_level("mummy_path")
	if cells.is_empty():
		var failed := fail_aim()
		return {"ok": false, "failed": failed}
	_consume("mummy_path")
	var made := []
	var white := []
	var neg_made := 0
	for p in cells:
		var c: Vector2i = p
		if board.make_walk_mummy(c):
			made.append(c)
			if int(board.grid[c.y][c.x].get("walk", 0)) == 2:
				white.append(c)
	var neg_limit := int(def.negatives[lvl - 1])
	if neg_limit > 0:
		for p in board.negative_cells():
			if neg_made >= neg_limit:
				break
			var nc: Vector2i = p
			if board.make_walk_mummy(nc, true):
				white.append(nc)
				neg_made += 1
	return {"ok": true, "made": made, "white": white, "level": lvl}


## Spell 2 (Amarras de Linho): locks the rise at the top for 5 / 10 / 15 s. While wrap_left > 0 the spell
## does not recharge (see add_charge_from_clear).
func cast_linen_wrap(board) -> Dictionary:
	var def: Dictionary = _spell_def("linen_wrap")
	var lvl := get_level("linen_wrap")
	_consume("linen_wrap")
	wrap_total = float(def.duration[lvl - 1])
	wrap_left = wrap_total
	return {"ok": true, "duration": wrap_left, "level": lvl}


func is_wrap_active() -> bool:
	return wrap_left > 0.0


## Spell 4 (Chamas do Duat): burns 1 / 2 / 3 random bottom blocks; matching one detonates every block of its
## symbol across the board.
func cast_duat_flames(board) -> Dictionary:
	var def: Dictionary = _spell_def("duat_flames")
	var lvl := get_level("duat_flames")
	_consume("duat_flames")
	var marked: Array = board.mark_duat_blocks(int(def.marks[lvl - 1]))
	return {"ok": true, "marked": marked, "level": lvl}


## Spell 3 (Ankh do Retorno): after the glyph is drawn, offers the last 3 / 5 / 5 eligible destroyed blocks
## (specials only from Lv.3) for 3 seconds. Picking one enters the "place" phase (click a board block to
## replace it). If the 3 seconds run out the charge is lost.
func begin_ankh_choose(board) -> Array:
	var def: Dictionary = _spell_def("ankh_return")
	var lvl := get_level("ankh_return")
	_consume("ankh_return")
	ankh_phase = "choose"
	ankh_choose_left = float(def.get("choose_time", ANKH_CHOOSE_TIME))
	ankh_choices = board.recent_destroyed(int(def.history[lvl - 1]), bool(def.specials[lvl - 1]))
	ankh_pick = -1
	if ankh_choices.is_empty():
		ankh_phase = ""
		ankh_choose_left = 0.0
	return ankh_choices


func ankh_pick_choice(i: int) -> bool:
	if ankh_phase != "choose" or i < 0 or i >= ankh_choices.size():
		return false
	ankh_pick = i
	ankh_phase = "place"
	return true


func ankh_place(board, cell: Vector2i) -> bool:
	if ankh_phase != "place" or ankh_pick < 0 or ankh_pick >= ankh_choices.size():
		return false
	if not board.replace_block_with(cell, ankh_choices[ankh_pick]):
		return false
	ankh_phase = ""
	ankh_choices = []
	ankh_pick = -1
	return true


func cancel_ankh() -> void:
	ankh_phase = ""
	ankh_choices = []
	ankh_pick = -1
	ankh_choose_left = 0.0


# =====================================================================================================
# Set spells (creator, 2026-12-24)
# =====================================================================================================

## Set spell 1 targets at the current level: 1 block at Lv.1, 2 at Lv.2 and Lv.3.
func copy_beat_target_count() -> int:
	var def: Dictionary = _spell_def("copy_beat")
	var lvl := clampi(get_level("copy_beat"), 1, int(def.max_level))
	return int(def.targets[lvl - 1])


## Set spell 1 (copy_beat): each picked block becomes the fresh source of exact copies on its 4 diagonal neighbours
## (special kind included; negatives on the diagonal become copies too). At Lv.3 it also closes diagonal runs of 3+
## that contain a copy or its picked block as a real match, together with any normal line.
func cast_copy_beat(board, cells: Array) -> Dictionary:
	var def: Dictionary = _spell_def("copy_beat")
	var lvl := clampi(get_level("copy_beat"), 1, int(def.max_level))
	if cells.is_empty():
		var failed: String = fail_aim()
		return {"ok": false, "failed": failed}
	var count := int(def.targets[lvl - 1])
	var picked: Array = []
	for p in cells:
		if picked.size() >= count:
			break
		var c: Vector2i = p
		if board.can_copy_beat_target(c) and not picked.has(c):
			picked.append(c)
	if picked.is_empty():
		var failed2: String = fail_aim()
		return {"ok": false, "failed": failed2}
	_pay("copy_beat")
	var res: Dictionary = board.copy_beat(picked, lvl)
	return {"ok": true, "picked": picked, "copied": res.get("copied", []),
		"diagonal": res.get("diagonal", []), "level": lvl}


## Set spell 2 (drumming): every match holds the rise 1.0 s more for 5 / 7 / 10 s and scores x1.25.
## It does not recharge while active (see add_charge_from_clear).
func cast_drumming(board) -> Dictionary:
	var def: Dictionary = _spell_def("drumming")
	var lvl := clampi(get_level("drumming"), 1, int(def.max_level))
	_consume("drumming")
	drum_total = float(def.duration[lvl - 1])
	drum_left = drum_total
	if board != null:
		board.drumming_active = true
	return {"ok": true, "duration": drum_left, "level": lvl}


func is_drumming_active() -> bool:
	return drum_left > 0.0


## Score multiplier of Set spell 2: 1.25 while drumming is active, 1.0 otherwise.
func drumming_mult() -> float:
	return 1.25 if drum_left > 0.0 else 1.0


## Set spell 3 (drum_block): turns 1 / 2 / 3 random plain resting blocks into whole drums of this cast's level.
func cast_drum_block(board) -> Dictionary:
	var def: Dictionary = _spell_def("drum_block")
	var lvl := clampi(get_level("drum_block"), 1, int(def.max_level))
	_consume("drum_block")
	var marked: Array = board.mark_drum_blocks(int(def.marks[lvl - 1]), lvl)
	return {"ok": true, "marked": marked, "level": lvl}


## Set spell 4 (rhythm): the card starts it at once; the mini-game lights 3 / 4 / 5 plain resting blocks and
## each hit block becomes musical with the level's bonus (0.20 / 0.35 / 0.50).
func cast_rhythm(board) -> Dictionary:
	var def: Dictionary = _spell_def("rhythm")
	var lvl := clampi(get_level("rhythm"), 1, int(def.max_level))
	if not is_ready("rhythm"):
		return {"ok": false}
	_consume("rhythm")
	return {"ok": true, "marks": int(def.targets[lvl - 1]), "bonus": float(def.bonus[lvl - 1]), "level": lvl}


# =====================================================================================================
# Horus spells (creator, 2026-12-25)
# =====================================================================================================

static func _is_cell_value(v) -> bool:
	if v is Vector2i:
		return true
	return v is Array and v.size() >= 2 and (v[0] is int or v[0] is float) and (v[1] is int or v[1] is float)


static func _cell_value(v) -> Vector2i:
	if v is Vector2i:
		return v
	if v is Array and v.size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(-1, -1)


## Reads the cells of Horus's pair spells: [a, b], [[a, b], [c, d]] or a flat list [a, b, c, d].
static func cell_pairs(cells: Array) -> Array:
	var out := []
	if cells.is_empty():
		return out
	if cells.size() == 2 and _is_cell_value(cells[0]) and _is_cell_value(cells[1]):
		return [[_cell_value(cells[0]), _cell_value(cells[1])]]
	if cells.all(func(v): return v is Array and v.size() == 2 and _is_cell_value(v[0]) and _is_cell_value(v[1])):
		for v in cells:
			out.append([_cell_value(v[0]), _cell_value(v[1])])
		return out
	var flat := []
	for v in cells:
		if _is_cell_value(v):
			flat.append(_cell_value(v))
	for i in range(0, flat.size() - 1, 2):
		out.append([flat[i], flat[i + 1]])
	return out


## Horus spell 1: 1 / 2 / 3 remote swaps per cast (2 / 4 / 6 blocks picked).
func pull_strings_swap_count() -> int:
	var def: Dictionary = _spell_def("pull_strings")
	return int(def.swaps[clampi(get_level("pull_strings"), 1, int(def.max_level)) - 1])


func pull_strings_count() -> int:
	return pull_strings_swap_count()


func pull_strings_swaps() -> int:
	return pull_strings_swap_count()


func pull_strings_pick_count() -> int:
	return pull_strings_swap_count() * 2


func pull_strings_target_count() -> int:
	return pull_strings_swap_count() * 2


func pull_strings_allow_negative() -> bool:
	var def: Dictionary = _spell_def("pull_strings")
	return bool(def.negatives[clampi(get_level("pull_strings"), 1, int(def.max_level)) - 1])


func pull_strings_bonus() -> float:
	var def: Dictionary = _spell_def("pull_strings")
	return float(def.bonus[clampi(get_level("pull_strings"), 1, int(def.max_level)) - 1])


## Horus spell 1 (Puxar os Fios): swaps chosen pairs of blocks from anywhere on the board.
func cast_pull_strings(board, cells: Array) -> Dictionary:
	var def: Dictionary = _spell_def("pull_strings")
	var lvl := clampi(get_level("pull_strings"), 1, int(def.max_level))
	var limit := int(def.swaps[lvl - 1])
	var allow_neg := bool(def.negatives[lvl - 1])
	var pairs := []
	for pair in cell_pairs(cells):
		if pairs.size() >= limit:
			break
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[1]
		if a == b:
			continue
		if board.can_pull_strings_target(a, allow_neg) and board.can_pull_strings_target(b, allow_neg):
			pairs.append([a, b])
	if pairs.is_empty():
		var failed: String = fail_aim()
		return {"ok": false, "failed": failed}
	_pay("pull_strings")
	var res: Dictionary = board.pull_strings(pairs, lvl)
	return {"ok": true, "pairs": pairs, "swapped": res.get("swapped", []), "bonus": float(def.bonus[lvl - 1]), "level": lvl}


## Horus spell 2 (Fios Livres): vertical swaps for 5 / 7 / 10 s; Lv.2+ scores +25 %, Lv.3 adds diagonal swaps.
func free_strings_duration() -> float:
	var def: Dictionary = _spell_def("free_strings")
	return float(def.duration[clampi(get_level("free_strings"), 1, int(def.max_level)) - 1])


func free_strings_bonus() -> float:
	var def: Dictionary = _spell_def("free_strings")
	return float(def.bonus[clampi(get_level("free_strings"), 1, int(def.max_level)) - 1])


func free_strings_diagonal() -> bool:
	var def: Dictionary = _spell_def("free_strings")
	return bool(def.diagonal[clampi(get_level("free_strings"), 1, int(def.max_level)) - 1])


func cast_free_strings(board) -> Dictionary:
	var def: Dictionary = _spell_def("free_strings")
	var lvl := clampi(get_level("free_strings"), 1, int(def.max_level))
	_consume("free_strings")
	free_level = lvl
	free_total = float(def.duration[lvl - 1])
	free_left = free_total
	if board != null:
		board.allow_vertical_swap = true
		board.allow_diagonal_swap = bool(def.diagonal[lvl - 1])
	return {"ok": true, "duration": free_left, "level": lvl, "diagonal": bool(def.diagonal[lvl - 1])}


func is_free_strings_active() -> bool:
	return free_left > 0.0


func free_strings_mult() -> float:
	if free_left <= 0.0:
		return 1.0
	var def: Dictionary = _spell_def("free_strings")
	var lvl := clampi(maxi(free_level, get_level("free_strings")), 1, int(def.max_level))
	return 1.0 + float(def.bonus[lvl - 1])


## Horus spell 3 (Boneco de Set): 1 / 2 / 2 plain resting blocks become puppet blocks with 3 / 4 / 5 mimics.
func set_puppet_count() -> int:
	var def: Dictionary = _spell_def("set_puppet")
	return int(def.puppets[clampi(get_level("set_puppet"), 1, int(def.max_level)) - 1])


func set_puppet_mimics() -> int:
	var def: Dictionary = _spell_def("set_puppet")
	return int(def.mimics[clampi(get_level("set_puppet"), 1, int(def.max_level)) - 1])


func set_puppet_bonus() -> int:
	var def: Dictionary = _spell_def("set_puppet")
	return int(def.bonus[clampi(get_level("set_puppet"), 1, int(def.max_level)) - 1])


func cast_set_puppet(board) -> Dictionary:
	var def: Dictionary = _spell_def("set_puppet")
	var lvl := clampi(get_level("set_puppet"), 1, int(def.max_level))
	_consume("set_puppet")
	var puppets: Array = board.mark_puppet_blocks(int(def.puppets[lvl - 1]), int(def.mimics[lvl - 1]), lvl)
	return {"ok": true, "puppets": puppets, "mimics": int(def.mimics[lvl - 1]), "bonus": int(def.bonus[lvl - 1]), "level": lvl}


## Horus spell 4 (Fio Esticado): ties 1 / 2 / 2 strings between pairs of non-negative blocks.
func taut_string_count() -> int:
	var def: Dictionary = _spell_def("taut_string")
	return int(def.strings[clampi(get_level("taut_string"), 1, int(def.max_level)) - 1])


func taut_string_cascade() -> bool:
	var def: Dictionary = _spell_def("taut_string")
	return bool(def.cascade[clampi(get_level("taut_string"), 1, int(def.max_level)) - 1])


func cast_taut_string(board, cells: Array) -> Dictionary:
	var def: Dictionary = _spell_def("taut_string")
	var lvl := clampi(get_level("taut_string"), 1, int(def.max_level))
	var limit := int(def.strings[lvl - 1])
	var pairs := []
	for pair in cell_pairs(cells):
		if pairs.size() >= limit:
			break
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[1]
		if a == b:
			continue
		if board.can_taut_string_target(a) and board.can_taut_string_target(b):
			pairs.append([a, b])
	if pairs.is_empty():
		var failed: String = fail_aim()
		return {"ok": false, "failed": failed}
	_pay("taut_string")
	var res: Dictionary = board.tie_taut_strings(pairs, lvl)
	return {"ok": true, "pairs": pairs, "strings": res.get("strings", []), "level": lvl, "cascade": bool(def.cascade[lvl - 1])}


# =====================================================================================================
# Sobek spells (creator, 2026-12-26)
# =====================================================================================================

## Sobek spell 1 (Maré Alta): rows 2 / 3 / 4, points 100 / 200 / 300.
func high_tide_rows() -> int:
	var def: Dictionary = _spell_def("high_tide")
	var lvl := clampi(get_level("high_tide"), 1, int(def.max_level))
	return int(def.rows[lvl - 1])


func high_tide_points() -> int:
	var def: Dictionary = _spell_def("high_tide")
	var lvl := clampi(get_level("high_tide"), 1, int(def.max_level))
	return int(def.points[lvl - 1])


func can_cast_high_tide(board) -> bool:
	if board == null or board.sobek == null:
		return false
	var rows: int = high_tide_rows()
	return not board.sobek.tide_targets(rows).is_empty()


func cast_high_tide(board) -> Dictionary:
	var lvl := clampi(get_level("high_tide"), 1, int(_spell_def("high_tide").max_level))
	if not can_cast_high_tide(board):
		return {"ok": false, "level": lvl}
	var rows: int = high_tide_rows()
	var points: int = high_tide_points()
	_pay("high_tide")
	board.sobek.start_tide(rows, points)
	return {"ok": true, "rows": rows, "points": points, "level": lvl}


## Sobek spell 2 (Onda Faminta): bites 2 / 3 / 4 down the column for 10 s.
func hungry_wave_bites() -> int:
	var def: Dictionary = _spell_def("hungry_wave")
	var lvl := clampi(get_level("hungry_wave"), 1, int(def.max_level))
	return int(def.bites[lvl - 1])


func hungry_wave_duration() -> float:
	var def: Dictionary = _spell_def("hungry_wave")
	return float(def.duration)


func cast_hungry_wave(board, col: int) -> Dictionary:
	var def: Dictionary = _spell_def("hungry_wave")
	var lvl := clampi(get_level("hungry_wave"), 1, int(def.max_level))
	if board == null or col < 0 or col >= Board.COLS or board.sobek == null:
		return {"ok": false, "level": lvl}
	if board.sobek.deepest(col).x < 0:
		return {"ok": false, "level": lvl}
	var bites: int = hungry_wave_bites()
	if not board.sobek.start_wave(col, bites):
		return {"ok": false, "level": lvl}
	_pay("hungry_wave")
	wave_total = hungry_wave_duration()
	wave_left = wave_total
	return {"ok": true, "col": col, "bites": bites, "duration": wave_left, "level": lvl}


func is_hungry_wave_active() -> bool:
	return wave_left > 0.0


func end_hungry_wave() -> void:
	wave_left = 0.0


## Sobek spell 3 (Bloco Escamoso): pays to enter the Ankh pause ("scaly"); a block picked within pick_time becomes
## scaly at the spell's level. If the pick time runs out the charge is lost (tick returns "scaly_expired").
func scaly_pick_time() -> float:
	var def: Dictionary = _spell_def("scaly_block")
	return float(def.get("pick_time", ANKH_CHOOSE_TIME))


func begin_scaly_pick(board) -> bool:
	if board == null or board.sobek == null or not board.sobek.any_scaly_target():
		return false
	_pay("scaly_block")
	ankh_phase = "scaly"
	ankh_choose_left = scaly_pick_time()
	ankh_choices = []
	ankh_pick = -1
	return true


func scaly_place(board, cell: Vector2i) -> bool:
	if ankh_phase != "scaly" or board == null or board.sobek == null:
		return false
	var def: Dictionary = _spell_def("scaly_block")
	var lvl := clampi(get_level("scaly_block"), 1, int(def.max_level))
	if not board.sobek.make_scaly(cell, lvl):
		return false
	ankh_phase = ""
	ankh_choose_left = 0.0
	ankh_choices = []
	ankh_pick = -1
	return true


## Sobek spell 4 (Boca Aberta): 7 / 11 / 15 s open, points 100 / 200 / 300.
func open_jaws_points() -> int:
	var def: Dictionary = _spell_def("open_jaws")
	var lvl := clampi(jaws_level, 1, int(def.max_level))
	return int(def.points[lvl - 1])


func is_open_jaws_active() -> bool:
	return jaws_left > 0.0


func cast_open_jaws(board) -> Dictionary:
	var def: Dictionary = _spell_def("open_jaws")
	var lvl := clampi(get_level("open_jaws"), 1, int(def.max_level))
	_pay("open_jaws")
	jaws_level = lvl
	jaws_total = float(def.duration[lvl - 1])
	jaws_left = jaws_total
	return {"ok": true, "duration": jaws_left, "points": int(def.points[lvl - 1]), "level": lvl}


func check_upgrade_milestone(score: int) -> Array:
	if score < next_upgrade_score:
		return []
	next_upgrade_score += DataScript.SPELL_UPGRADE_SCORE_STEP
	return eligible_upgrades()


func upgrade_spell(spell_id: String) -> int:
	if not spells.has(spell_id):
		return 1
	var max_lv := int(_spell_def(spell_id).max_level)
	spells[spell_id].level = mini(max_lv, int(spells[spell_id].level) + 1)
	return int(spells[spell_id].level)


func to_dict() -> Dictionary:
	return {
		"god_id": god_id,
		"order": order.duplicate(),
		"spells": spells.duplicate(true),
		"divine_light_left": divine_light_left,
		"divine_light_level": divine_light_level,
		"next_upgrade_score": next_upgrade_score,
		"ink_bonus": ink_bonus,
		"radiant_heart_stacks": radiant_heart_stacks,
		"wrap_left": wrap_left,
		"wrap_total": wrap_total,
		"drum_left": drum_left,
		"drum_total": drum_total,
		"free_left": free_left,
		"free_total": free_total,
		"free_level": free_level,
		"wave_left": wave_left,
		"wave_total": wave_total,
		"jaws_left": jaws_left,
		"jaws_total": jaws_total,
		"jaws_level": jaws_level,
	}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	var sp = d.get("spells", {})
	var ids = d.get("order", [])
	if ids is Array and ids.size() == order.size() and ids != order and ids.all(func(id): return not _spell_def(String(id)).is_empty()):
		set_order(ids)
	if sp is Dictionary:
		for sid in order:
			if sp.has(sid):
				spells[sid].charge = float(sp[sid].get("charge", 0.0))
				spells[sid].level = int(sp[sid].get("level", 1))
				spells[sid].cooldown = float(sp[sid].get("cooldown", 0.0))
	divine_light_left = float(d.get("divine_light_left", 0.0))
	divine_light_level = clampi(int(d.get("divine_light_level", 1)), 1, int(_spell_def("divine_light").max_level))
	next_upgrade_score = int(d.get("next_upgrade_score", DataScript.SPELL_UPGRADE_SCORE_STEP))
	ink_bonus = float(d.get("ink_bonus", 0.0))
	set_radiant_heart_stacks(int(d.get("radiant_heart_stacks", 0)))
	wrap_left = maxf(0.0, float(d.get("wrap_left", 0.0)))
	wrap_total = maxf(wrap_left, float(d.get("wrap_total", wrap_left)))
	drum_left = maxf(0.0, float(d.get("drum_left", 0.0)))
	drum_total = maxf(drum_left, float(d.get("drum_total", drum_left)))
	free_left = maxf(0.0, float(d.get("free_left", 0.0)))
	free_total = maxf(free_left, float(d.get("free_total", free_left)))
	free_level = clampi(int(d.get("free_level", 1)), 1, int(_spell_def("free_strings").max_level))
	wave_left = maxf(0.0, float(d.get("wave_left", 0.0)))
	wave_total = maxf(wave_left, float(d.get("wave_total", wave_left)))
	jaws_left = maxf(0.0, float(d.get("jaws_left", 0.0)))
	jaws_total = maxf(jaws_left, float(d.get("jaws_total", jaws_left)))
	jaws_level = clampi(int(d.get("jaws_level", 1)), 1, int(_spell_def("open_jaws").max_level))
	# the ankh selection is a transient gesture, never restored mid-flight
	ankh_phase = ""
	ankh_choices = []
	ankh_pick = -1
	ankh_choose_left = 0.0
