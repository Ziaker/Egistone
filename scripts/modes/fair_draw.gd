extends RefCounted
## Draws of the run's choices that used to be always the same (creator's mandate, 2026-12-22). Static, with the run's own RNG.

const UPGRADE_CARDS := 3


## The cursed relic of an offer: any of the ones the run can still take, "" when none is left.
static func cursed(rng: RandomNumberGenerator, ids: Array) -> String:
	return "" if ids.is_empty() else String(ids[rng.randi_range(0, ids.size() - 1)])


## The cards of a spell upgrade: `owed` (left out of the last offer) are always in, luck fills the rest. The cards keep the
## order of the spell buttons. Returns {picks, owed}: `owed` now holds what this offer leaves out.
static func upgrades(rng: RandomNumberGenerator, eligible: Array, owed: Array) -> Dictionary:
	if eligible.size() <= UPGRADE_CARDS:
		return {"picks": eligible.duplicate(), "owed": []}
	var chosen: Array = eligible.filter(func(id): return id in owed).slice(0, UPGRADE_CARDS)
	var pool: Array = eligible.filter(func(id): return not (id in chosen))
	while chosen.size() < UPGRADE_CARDS:
		chosen.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return {"picks": eligible.filter(func(id): return id in chosen), "owed": eligible.filter(func(id): return not (id in chosen))}
