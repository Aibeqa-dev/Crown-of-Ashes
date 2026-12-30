extends RefCounted
## The village stands while its main council yard stands. When enemies break it, the world stops for everybody.
## The record lies in the saved world, so a finished game stays finished after loading.

const KEY := "game_over"

static func record(sim: RefCounted) -> Dictionary:
	return sim.data.get(KEY, {})

static func is_over(sim: RefCounted) -> bool:
	return not record(sim).is_empty()

static func declare(sim: RefCounted, owner: String) -> void:
	if is_over(sim):
		return
	var raid: Dictionary = sim.data.get("first_raid", {})
	var under_raid := raid_runs(sim, owner)
	var totals: Dictionary = sim.data.get("td_records", {}).get(owner, {})
	var fight: Dictionary = raid.get("td_stats", {}) if under_raid else {}
	sim.data[KEY] = {
		"day": floori(sim.Calendar.minutes(sim.calendar_time()) / float(sim.Calendar.MINUTES_PER_DAY)) + 1,
		"wave": int(raid.get("wave", 0)) if under_raid else 0,
		"repelled": int(sim.data.raids_repelled.get(owner, 0)),
		"kills": int(totals.get("kills", 0)) + int(fight.get("kills", 0)),
	}

static func raid_runs(sim: RefCounted, owner: String) -> bool:
	var raid: Dictionary = sim.data.get("first_raid", {})
	return raid.get("state") == "active" and raid.get("owner") == owner
